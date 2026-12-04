#!/usr/bin/env python3
"""Synthesises the game's placeholder sound effects as WAV files (no dependencies, deterministic).

Run from the project root:  python3 tools/gen_sfx.py
Writes assets/audio/sfx/*.wav. Replace any file with a recorded sound later; names stay the same.
"""
import math
import random
import struct
import wave

RATE = 22050
OUT = "assets/audio/sfx/"


def write(name, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    with wave.open(OUT + name, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.9 * 32767)) for s in samples))


def lowpass(samples, cutoff):
    a = 1.0 - math.exp(-2.0 * math.pi * cutoff / RATE)
    out, y = [], 0.0
    for s in samples:
        y += a * (s - y)
        out.append(y)
    return out


def noise(n, rng):
    return [rng.uniform(-1, 1) for _ in range(n)]


def env(n, attack, decay_rate):
    """Fast attack, exponential decay (decay_rate per second)."""
    a = max(1, int(attack * RATE))
    return [min(1.0, i / a) * math.exp(-decay_rate * i / RATE) for i in range(n)]


def gunshot(rng):
    n = int(0.9 * RATE)
    crack = [x * e for x, e in zip(noise(n, rng), env(n, 0.001, 22))]
    body = lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.002, 6))], 900)
    thump = [math.sin(2 * math.pi * 70 * i / RATE) * math.exp(-14 * i / RATE) for i in range(n)]
    return [c * 0.8 + b * 2.5 + t * 0.6 for c, b, t in zip(crack, body, thump)]


def explosion(rng):
    n = int(2.6 * RATE)
    rumble = lowpass(lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.005, 1.6))], 300), 200)
    crack = lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.001, 12))], 3000)
    return [r * 6 + c * 0.7 for r, c in zip(rumble, crack)]


def footstep(rng):
    n = int(0.18 * RATE)
    return lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.004, 40))], 700)


def dig(rng, cutoff, clink):
    n = int(0.45 * RATE)
    scrape = lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.02, 9))], cutoff)
    out = [s * 1.5 for s in scrape]
    if clink:  # metal hoe on stone
        for i in range(n):
            out[i] += math.sin(2 * math.pi * 2300 * i / RATE) * math.exp(-30 * i / RATE) * 0.4
    return out


def crickets(rng):
    """6 s seamless loop of several chirping crickets at different rates."""
    n = 6 * RATE
    out = [0.0] * n
    for c in range(5):
        freq = rng.uniform(3900, 4700)
        rate = rng.choice([2.0, 2.5, 3.0, 4.0])  # chirps per second (divides 6 s evenly-ish)
        offset = rng.uniform(0, 1)
        vol = rng.uniform(0.3, 1.0)
        for i in range(n):
            t = i / RATE
            phase = (t * rate + offset) % 1.0
            pulse = 0.0
            if phase < 0.18:  # a chirp = a few fast pulses
                pulse = max(0.0, math.sin(math.pi * (phase / 0.18) * 4)) ** 2
            out[i] += math.sin(2 * math.pi * freq * t) * pulse * vol
    hiss = lowpass(noise(n, rng), 1200)
    return [o * 0.25 + h * 0.15 for o, h in zip(out, hiss)]


def wind(rng):
    """6 s loop of soft wind: filtered noise with slow swells (cross-faded ends)."""
    n = 6 * RATE
    base = lowpass(lowpass(noise(n, rng), 500), 400)
    swell = [0.6 + 0.4 * math.sin(2 * math.pi * i / n) for i in range(n)]
    out = [b * s for b, s in zip(base, swell)]
    fade = int(0.5 * RATE)
    for i in range(fade):  # blend the tail into the head so the loop is seamless
        k = i / fade
        out[i] = out[i] * k + out[n - fade + i] * (1 - k)
    return out[: n - fade]


# --- Music and extra effects -------------------------------------------------------------------

# Pentatonic scale (Vietnamese "Bắc" flavour: D E G A B) over a drone
NOTES = {"D3": 146.8, "E3": 164.8, "G3": 196.0, "A3": 220.0, "B3": 246.9, "D4": 293.7, "E4": 329.6,
         "G4": 392.0, "A4": 440.0, "B4": 493.9, "D5": 587.3}


def pluck(buf, start, freq, length, vol, decay=1.6):
    """A plucked string (đàn tranh-like: a few decaying harmonics) mixed into a looping buffer (wraps around)."""
    n = len(buf)
    for i in range(int(length * RATE)):
        t = i / RATE
        e = math.exp(-decay * t) * min(1.0, i / (0.004 * RATE))
        v = (math.sin(2 * math.pi * freq * t) + 0.45 * math.sin(2 * math.pi * freq * 2 * t) * math.exp(-3 * t)
             + 0.2 * math.sin(2 * math.pi * freq * 3 * t) * math.exp(-5 * t))
        buf[(start + i) % n] += v * e * vol


def drone(buf, freqs, vol):
    n = len(buf)
    for f in freqs:
        for i in range(n):  # whole cycles per loop → seamless
            cycles = max(1, round(f * n / RATE))
            ff = cycles * RATE / n
            buf[i] += math.sin(2 * math.pi * ff * i / RATE) * vol * (0.75 + 0.25 * math.sin(2 * math.pi * 2 * i / n))


def theme(rng):
    """32 s calm loop: slow drone and a sparse plucked melody."""
    n = 32 * RATE
    out = [0.0] * n
    drone(out, [73.4, 110.0, 146.8], 0.22)
    melody = ["D4", "E4", "G4", "A4", "G4", "E4", "D4", "E4", "G4", "B4", "A4", "G4", "E4", "G4", "D4", "D5"]
    for k, name in enumerate(melody):
        pluck(out, int((k * 2.0 + rng.choice([0.0, 0.0, 0.25])) * RATE), NOTES[name], 3.5, 0.5)
    for k in range(8):  # low answers
        pluck(out, int((k * 4.0 + 1.0) * RATE), NOTES[rng.choice(["D3", "A3", "G3"])], 4.0, 0.35, 1.0)
    return out


def night_theme(rng):
    """32 s night loop: a deep drone, a few slow low notes far apart, a distant high note now and then."""
    n = 32 * RATE
    out = [0.0] * n
    drone(out, [55.0, 82.4], 0.3)
    for k, name in enumerate(["D3", "A3", "G3", "E3", "D3", "G3"]):
        pluck(out, int((k * 5.0 + 1.0) * RATE), NOTES[name], 6.0, 0.4, 0.7)
    for start in (9.0, 21.0, 28.0):
        pluck(out, int(start * RATE), NOTES[rng.choice(["A4", "D5", "B4"])], 5.0, 0.18, 1.1)
    return out


def tension(rng):
    """16 s loop for fights and sweeps: a dissonant drone, a slow war-drum pulse, a few high notes."""
    n = 16 * RATE
    out = [0.0] * n
    drone(out, [73.4, 77.8, 110.0], 0.25)
    for k in range(32):  # drum: a thump every half-second
        start = int(k * 0.5 * RATE)
        for i in range(int(0.35 * RATE)):
            t = i / RATE
            out[(start + i) % n] += math.sin(2 * math.pi * (60 - 25 * t) * t) * math.exp(-11 * t) * (1.0 if k % 4 == 0 else 0.55)
    for k in range(6):
        pluck(out, int(rng.uniform(0, 14) * RATE), NOTES[rng.choice(["A4", "B4", "D5"])] * rng.choice([1.0, 1.0, 1.06]), 2.0, 0.25, 2.5)
    return out


def birds(rng):
    """10 s of daytime birds: short rising / falling whistles at random times."""
    n = 10 * RATE
    out = [0.0] * n
    for _ in range(26):
        start = int(rng.uniform(0, 10) * RATE)
        f0 = rng.uniform(2200, 4200)
        sweep = rng.choice([-1.0, 1.0]) * rng.uniform(500, 1500)
        length = rng.uniform(0.08, 0.22)
        vol = rng.uniform(0.3, 1.0)
        for rep in range(rng.choice([1, 2, 3])):
            for i in range(int(length * RATE)):
                t = i / RATE
                ph = 2 * math.pi * (f0 * t + 0.5 * sweep * t * t / length)
                out[(start + int((rep * (length + 0.06)) * RATE) + i) % n] += math.sin(ph) * math.sin(math.pi * t / length) * vol
    return out


def rain(rng):
    """6 s seamless loop: hiss of drops (band-limited noise) with faint pattering."""
    n = 6 * RATE
    hiss = [a - b for a, b in zip(lowpass(noise(n, rng), 7000), lowpass(noise(n, rng), 900))]
    out = [h * 0.5 for h in hiss]
    for _ in range(220):  # individual drops on leaves
        start = rng.randrange(n)
        f = rng.uniform(1500, 3500)
        for i in range(int(0.012 * RATE)):
            out[(start + i) % n] += math.sin(2 * math.pi * f * i / RATE) * math.exp(-300 * i / RATE) * rng.uniform(0.2, 0.7)
    fade = int(0.4 * RATE)
    for i in range(fade):
        k = i / fade
        out[i] = out[i] * k + out[n - fade + i] * (1 - k)
    return out[: n - fade]


def gunshot_ak(rng):
    n = int(0.5 * RATE)
    crack = [x * e for x, e in zip(noise(n, rng), env(n, 0.001, 35))]
    body = lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.002, 14))], 1400)
    return [c * 0.9 + b * 2.0 for c, b in zip(crack, body)]


def gunshot_mosin(rng):
    n = int(1.6 * RATE)
    crack = [x * e for x, e in zip(noise(n, rng), env(n, 0.001, 16))]
    body = lowpass([x * e for x, e in zip(noise(n, rng), env(n, 0.003, 3.5))], 600)
    boom = [math.sin(2 * math.pi * 48 * i / RATE) * math.exp(-7 * i / RATE) for i in range(n)]
    return [c * 0.7 + b * 3.0 + m * 1.2 for c, b, m in zip(crack, body, boom)]


def pickup(rng):
    n = int(0.35 * RATE)
    return [(math.sin(2 * math.pi * 660 * i / RATE) * (i < n * 0.4) + math.sin(2 * math.pi * 990 * i / RATE) * (i >= n * 0.3))
            * math.exp(-9 * (i / RATE)) for i in range(n)]


def whistle(rng):
    """A bomb falling: a descending whine under noise."""
    n = int(1.8 * RATE)
    out, ph = [], 0.0
    for i in range(n):
        t = i / RATE
        ph += 2 * math.pi * (2200 - 1700 * t / 1.8) / RATE
        out.append(math.sin(ph) * min(1.0, t * 3) * (0.4 + 0.6 * t / 1.8) + rng.uniform(-1, 1) * 0.15)
    return lowpass(out, 5000)


def sting(rng, notes, vol=0.6):
    n = int(4.0 * RATE)
    out = [0.0] * n
    for k, name in enumerate(notes):
        pluck(out, int(k * 0.35 * RATE), NOTES[name], 3.0, vol, 1.3)
    return out


if __name__ == "__main__":
    rng = random.Random(7)
    write("gunshot_sks.wav", gunshot(rng))
    write("explosion.wav", explosion(rng))
    write("footstep.wav", footstep(rng))
    write("dig_soft.wav", dig(rng, 1500, False))
    write("dig_rock.wav", dig(rng, 3500, True))
    write("crickets_loop.wav", crickets(rng))
    write("wind_loop.wav", wind(rng))
    write("music_theme.wav", theme(rng))
    write("music_tension.wav", tension(rng))
    write("music_night.wav", night_theme(random.Random(23)))
    write("birds_loop.wav", birds(rng))
    write("rain_loop.wav", rain(random.Random(11)))  # own generator: the other files keep their sound
    write("gunshot_ak.wav", gunshot_ak(rng))
    write("gunshot_mosin.wav", gunshot_mosin(rng))
    write("pickup.wav", pickup(rng))
    write("bomb_whistle.wav", whistle(rng))
    write("sting_win.wav", sting(rng, ["D4", "G4", "A4", "D5"]))
    write("sting_lose.wav", sting(rng, ["A4", "G4", "E4", "D3"], 0.5))
    print("ok")
