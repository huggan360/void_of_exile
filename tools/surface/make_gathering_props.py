#!/usr/bin/env python3
"""Build the seven gathering props using the Surface VOX exporter.

Run with PYTHONDONTWRITEBYTECODE=1. Writes only props/surface/gathering/.
Frames are shared between solid/glow, 1/16 m voxels, with native VOX axes.
No images or runtime lights are needed.
"""
import json
import math
from pathlib import Path

import make_world_props as kit

OUT = Path(kit.ROOT) / "props/surface/gathering"
GREEN = [(66, 111, 51), (91, 143, 59), (125, 163, 72)]
LIME = [(184, 232, 109), (218, 243, 165)]
BARK = [(79, 53, 39), (101, 69, 45), (122, 82, 49)]
TIMBER = [(181, 139, 85), (199, 157, 97), (158, 118, 70)]
STONE = [(88, 98, 102), (109, 119, 122), (129, 137, 135)]
BONE = [(194, 187, 157), (217, 211, 183), (234, 229, 208)]


def mound(m, rx, rz, height, palette):
    for x in range(-rx, rx + 1):
        for z in range(-rz, rz + 1):
            d = (x / rx) ** 2 + (z / rz) ** 2
            top = int(height * max(0, 1 - d) ** 0.5)
            if d <= 1:
                m.box(x, x, -2, top, z, z, palette, 8)


def herb():
    m = kit.Model()
    mound(m, 11, 9, 1, [(68, 61, 43), (81, 80, 48)])
    for x, z, height in [(-6, -2, 9), (0, 3, 12), (5, -4, 8), (6, 5, 6), (-4, 5, 7)]:
        m.box(x, x, 1, height, z, z, GREEN, 4)
        for y in range(3, height, 3):
            side = -1 if y % 2 else 1
            m.box(x + min(0, side * 3), x + max(0, side * 3), y, y + 1, z - 1, z + 1, GREEN, 7)
        m.box(x - 1, x + 1, height, height + 1, z - 1, z + 1, LIME, 9, True)
    return m


def mushroom():
    m = kit.Model()
    mound(m, 13, 12, 1, [(65, 60, 53), (89, 84, 64)])
    for i in range(7):
        a = i * math.tau / 7
        x, z = round(math.cos(a) * 9), round(math.sin(a) * 8)
        top = 5 + i % 3 * 2
        m.box(x - 1, x, 1, top, z - 1, z, BONE, i)
        for dy, r in [(0, 4), (1, 3), (2, 2)]:
            for dx in range(-r, r + 1):
                for dz in range(-r, r + 1):
                    if dx * dx + dz * dz <= r * r:
                        color = (72, 131, 118) if dy == 0 else (96, 169, 144)
                        m.put(x + dx, top + dy, z + dz, color)
        for dx, dz in [(-1, 1), (2, -1)]:
            m.put(x + dx, top + 2, z + dz, (175, 230, 182), True)
    return m


def wood():
    m = kit.Model()
    # Fallen trunk with bark ridges, visible growth rings and a broken branch.
    for x in range(-18, 19):
        for y in range(-2, 13):
            for z in range(-7, 8):
                d = (y - 5) ** 2 + z * z
                if d > 49 or (x > 14 and y > 8 + (x % 3)):
                    continue
                ring = int(math.sqrt(d))
                color = BARK[(x + ring) % 3]
                if x in (-18, 18):
                    color = TIMBER[ring % 3]
                m.put(x, y, z, color)
    m.box(-4, 0, 10, 16, -2, 2, BARK, 9)
    m.box(-4, 0, 17, 17, -2, 2, TIMBER, 2)
    for x in range(-11, 7):
        m.put(x, 12, -1, GREEN[x % 3])
    m.box(5, 8, 11, 12, 0, 1, LIME, 3, True)
    return m


def ore():
    m = kit.Model()
    mound(m, 13, 10, 13, STONE)
    for x, y, z in [(-7, 8, -3), (-5, 10, 0), (-2, 12, 2), (1, 13, 0), (5, 11, -1), (8, 8, 1)]:
        m.box(x - 1, x + 1, y - 1, y, z - 1, z + 1, [(168, 126, 79), (194, 150, 94)], 5)
        m.put(x, y + 1, z, (220, 184, 121), True)
    return m


def crystal():
    m = kit.Model()
    mound(m, 12, 10, 3, STONE)
    for cx, cz, height, radius in [(-5, -1, 15, 3), (2, 2, 23, 4), (8, -4, 12, 3), (-2, -6, 10, 2)]:
        for y in range(2, height + 1):
            r = min(radius, height - y)
            for x in range(-r, r + 1):
                for z in range(-r, r + 1):
                    if abs(x) + abs(z) > r + 1:
                        continue
                    glow = (x == -r and y > 6) or y >= height - 2
                    colors = [(93, 159, 147), (130, 196, 158), (176, 230, 169)]
                    m.put(cx + x, y, cz + z, colors[(x + z) % 3], glow)
    return m


def bone():
    m = kit.Model()
    mound(m, 13, 10, 1, [(83, 72, 55), (105, 88, 61)])
    m.box(-10, 9, 2, 3, -1, 1, BONE, 3)
    for x in [-10, 9]:
        m.box(x - 1, x + 1, 1, 4, -2, 2, BONE, 4)
    for x in [-6, -2, 2, 6]:
        for z in range(-5, 6):
            y = 3 + round(5 * max(0, 1 - (z / 6) ** 2))
            m.box(x, x + 1, y, y + 1, z, z, BONE, 9)
    m.box(6, 12, 1, 6, 4, 9, BONE, 2)
    m.box(7, 8, 4, 5, 9, 9, [(67, 63, 54)], 1)
    m.box(10, 11, 4, 5, 9, 9, [(67, 63, 54)], 1)
    m.box(-8, -6, 3, 4, 1, 2, LIME, 1, True)
    return m


def glimmer():
    m = kit.Model()
    mound(m, 11, 9, 10, [(68, 78, 79), (93, 106, 102), (122, 134, 121)])
    # Silver flecks and broken lime rune channels hug the stone's surface.
    for x in range(-8, 9):
        z = round(math.sin(x * 0.6) * 3)
        y = int(10 * max(0, 1 - (x / 11) ** 2 - (z / 9) ** 2) ** 0.5)
        m.put(x, y, z, LIME[x % 2], True)
        if x % 3 == 0:
            m.put(x, y, z + 2, (210, 220, 208))
    return m


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    kit.OUT = str(OUT)
    kit.FOOT = 0
    frames = {}
    for builder in [herb, mushroom, wood, ore, crystal, bone, glimmer]:
        model = builder()
        assert model.base and model.glow and not (model.base.keys() & model.glow.keys())
        frames[builder.__name__] = kit.write(builder.__name__, model)
    (OUT / "gathering_props.json").write_text(json.dumps(frames, indent=2) + "\n")
    print("Wrote seven solid/glow gathering props to", OUT)


if __name__ == "__main__":
    main()
