#!/usr/bin/env python3
"""Draws the app icon (nón lá over a tunnel mouth on laterite red). Run: python3 tools/gen_icon.py"""
import struct
import zlib

S = 512


def png(path, pixels):
    raw = b"".join(b"\x00" + bytes(c for px in row for c in px) for row in pixels)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


rows = []
for y in range(S):
    row = []
    for x in range(S):
        c = mix((150, 62, 38), (70, 28, 18), y / S)  # laterite gradient
        # tunnel mouth: dark arch at the bottom
        dx, dy = x - 256, y - 470
        if dy < 0 and dx * dx / (150 * 150) + dy * dy / (190 * 190) <= 1.0 or (y >= 470 and abs(dx) <= 150):
            c = (22, 12, 8, 255)
        # nón lá: triangle with a shaded side and a rim line
        top, base_y, half = 90, 300, 200
        if top <= y <= base_y:
            w = half * (y - top) / (base_y - top)
            if abs(x - 256) <= w:
                shade = 0.82 if x > 256 else 1.0
                c = mix((235, 205, 140), (200, 165, 100), (y - top) / (base_y - top))
                c = tuple(int(v * shade) for v in c[:3]) + (255,)
                if base_y - y < 10:
                    c = (150, 115, 65, 255)
        row.append(c)
    rows.append(row)
png("assets/sprites/ui/icon.png", rows)
print("ok")
