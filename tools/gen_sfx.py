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


if __name__ == "__main__":
    rng = random.Random(7)
    write("gunshot_sks.wav", gunshot(rng))
    write("explosion.wav", explosion(rng))
    write("footstep.wav", footstep(rng))
    write("dig_soft.wav", dig(rng, 1500, False))
    write("dig_rock.wav", dig(rng, 3500, True))
    write("crickets_loop.wav", crickets(rng))
    write("wind_loop.wav", wind(rng))
    print("ok")
