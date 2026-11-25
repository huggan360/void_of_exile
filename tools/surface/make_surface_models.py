#!/usr/bin/env python3
"""Voxel models for the Surface: trees, bushes, stones and farm buildings.

Run:  python3 tools/surface/make_surface_models.py

Writes
  obstacles/surface/<name>.vox      flora and stones (ObstacleLibrary prefabs:
                                    0.25 m voxels, names with "fine_" 0.125 m)
  props/surface/<name>/body.vox     buildings (VillageHouse: 0.125 m voxels,
                     body_glow.vox  with rig.json), barns, sheds, tents...
                     rig.json

Colors are real colors (palette indices 9 and up are never recolored by a
biome); index 7 is the glow slot (lanterns, embers, glowing caps), which the
biome tints. Shapes are seeded, so a run always gives the same models.
"""
import json
import math
import os
import random
import struct

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GLOW = 7


class Palette:
    def __init__(self):
        self.colors = {GLOW: (255, 190, 100)}
        self.index = {}

    def __call__(self, rgb):
        rgb = tuple(int(max(0, min(255, c))) for c in rgb)
        if rgb not in self.index:
            i = 9 + len(self.index)
            assert i < 256, "palette full"
            self.index[rgb] = i
            self.colors[i] = rgb
        return self.index[rgb]


def shade(rgb, k):
    return tuple(c * k for c in rgb)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# --- Shape helpers (voxels: dict (x, y, z) -> palette index) -------------------------
# Shapes are drawn in design units; G voxels per unit (trees are drawn at 1.75
# so they stand 6 to 10 m tall in 0.25 m voxels, everything else at 1).
G = 1.0

def box(v, x0, x1, y0, y1, z0, z1, c):
    for x in range(x0, x1):
        for y in range(y0, y1):
            for z in range(z0, z1):
                v[(x, y, z)] = c(x, y, z) if callable(c) else c


def blob(v, cx, cy, cz, rx, ry, rz, c, rng, rough=0.25, min_y=0, only_empty=False):
    cx, cy, cz, rx, ry, rz = cx * G, cy * G, cz * G, rx * G, ry * G, rz * G
    for x in range(math.floor(cx - rx), math.ceil(cx + rx) + 1):
        for y in range(max(min_y, math.floor(cy - ry)), math.ceil(cy + ry) + 1):
            for z in range(math.floor(cz - rz), math.ceil(cz + rz) + 1):
                d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2
                if d <= 1.0 - rough * rng.random():
                    if only_empty and (x, y, z) in v:
                        continue
                    v[(x, y, z)] = c(x, y, z, d) if callable(c) else c


def limb(v, p0, p1, r0, r1, c):
    p0, p1, r0, r1 = [k * G for k in p0], [k * G for k in p1], r0 * G, r1 * G
    steps = int(max(abs(p1[i] - p0[i]) for i in range(3)) * 2) + 1
    for i in range(steps + 1):
        t = i / steps
        p = [p0[k] + (p1[k] - p0[k]) * t for k in range(3)]
        r = r0 + (r1 - r0) * t
        ri = math.ceil(r)
        for dx in range(-ri, ri + 1):
            for dz in range(-ri, ri + 1):
                for dy in range(-ri, ri + 1):
                    if dx * dx + dz * dz + dy * dy <= r * r + 0.3:
                        q = (round(p[0] + dx), round(p[1] + dy), round(p[2] + dz))
                        v[q] = c(*q) if callable(c) else c


def trunk(v, h, r_base, r_top, c, rng, lean=(0.0, 0.0), roots=True):
    """A tapered trunk with flared roots; returns the top point (design units)."""
    x, z = 0.0, 0.0
    h0 = h
    h, r_base, r_top = round(h * G), r_base * G, r_top * G
    lean = (lean[0] * G, lean[1] * G)
    for y in range(h):
        t = y / max(h - 1, 1)
        r = r_base + (r_top - r_base) * t
        x += lean[0] / h
        z += lean[1] / h
        ri = math.ceil(r)
        for dx in range(-ri, ri + 1):
            for dz in range(-ri, ri + 1):
                if (dx + 0.5 - (x % 1)) ** 2 + (dz + 0.5 - (z % 1)) ** 2 <= r * r + 0.25:
                    q = (math.floor(x) + dx, y, math.floor(z) + dz)
                    v[q] = c(*q) if callable(c) else c
    if roots:
        for k in range(rng.randint(3, 5)):
            a = k * math.tau / 4 + rng.uniform(-0.5, 0.5)
            ln = rng.uniform(r_base / G + 1.5, r_base / G + 3.0)
            limb(v, (0, 1, 0), (math.cos(a) * ln, 0, math.sin(a) * ln), 1.0, 0.5, c)
    return (x / G, h0, z / G)


def ground_trim(v):
    for p in list(v):
        if p[1] < 0:
            del v[p]


def leaf_color(pal, base, rng, light=(1.18, 1.0, 0.82)):
    """A leaf voxel color: lighter on top, darker deep inside, a little noise."""
    def f(x, y, z, d=0.5):
        k = light[0] if d < 0.35 and rng.random() < 0.3 else light[2] if d > 0.8 or rng.random() < 0.18 else light[1]
        k *= rng.uniform(0.94, 1.06)
        return pal(shade(base, k))
    return f


def top_light(v, pal, factor=1.15, chance=0.6, rng=None):
    tops = {}
    for (x, y, z) in v:
        if (x, z) not in tops or y > tops[(x, z)]:
            tops[(x, z)] = y
    for (x, z), y in tops.items():
        if rng is None or rng.random() < chance:
            c = pal.colors[v[(x, y, z)]]
            if v[(x, y, z)] != GLOW:
                v[(x, y, z)] = pal(shade(c, factor))


def snow_cap(v, pal, rng, chance=0.85):
    tops = {}
    for (x, y, z) in v:
        if (x, z) not in tops or y > tops[(x, z)]:
            tops[(x, z)] = y
    for (x, z), y in tops.items():
        if rng.random() < chance:
            v[(x, y, z)] = pal((236, 242, 248) if rng.random() < 0.7 else (214, 226, 238))


# --- Trees (0.25 m voxels) -----------------------------------------------------------

BARK = (96, 70, 46)
BARK_DARK = (70, 50, 34)


def bark(pal, rng, base=BARK):
    return lambda x, y, z: pal(shade(base, rng.choice((0.85, 1.0, 1.0, 1.1))))


def oak(rng, leaves=(78, 136, 52), tall=False):
    v, pal = {}, Palette()
    h = rng.randint(14, 18) if tall else rng.randint(10, 13)
    top = trunk(v, h, 1.6, 1.0, bark(pal, rng), rng, lean=(rng.uniform(-2, 2), rng.uniform(-2, 2)))
    lc = leaf_color(pal, leaves, rng)
    clusters = []
    for k in range(rng.randint(4, 5)):
        a = k * math.tau / 5 + rng.uniform(-0.4, 0.4)
        r = rng.uniform(3.5, 6.0)
        p = (top[0] + math.cos(a) * r, h + rng.uniform(-2, 3), top[2] + math.sin(a) * r)
        limb(v, (top[0], h - 3, top[2]), p, 1.0, 0.6, bark(pal, rng))
        clusters.append(p)
    clusters.append((top[0], h + 4, top[2]))
    for p in clusters:
        blob(v, p[0], p[1] + 1.5, p[2], rng.uniform(4.2, 5.8), rng.uniform(3.2, 4.2), rng.uniform(4.2, 5.8), lc, rng, rough=0.3)
    top_light(v, pal, 1.12, 0.5, rng)
    ground_trim(v)
    return v, pal


def birch(rng):
    v, pal = {}, Palette()
    h = rng.randint(15, 19)
    white = lambda x, y, z: pal((222, 218, 206) if rng.random() > 0.16 else (40, 38, 36))
    top = trunk(v, h, 1.0, 0.6, white, rng, lean=(rng.uniform(-2.5, 2.5), rng.uniform(-2.5, 2.5)), roots=False)
    lc = leaf_color(pal, (150, 186, 70), rng)
    for k in range(5):
        y = h - 6 + k * 2.2
        a = rng.uniform(0, math.tau)
        blob(v, top[0] + math.cos(a) * 1.5, y, top[2] + math.sin(a) * 1.5, rng.uniform(2.6, 3.6), 2.6, rng.uniform(2.6, 3.6), lc, rng, 0.35)
    top_light(v, pal, 1.12, 0.5, rng)
    ground_trim(v)
    return v, pal


def maple(rng, tone):
    colors = {"orange": (214, 118, 40), "red": (184, 52, 38), "gold": (226, 176, 52)}
    return oak(rng, colors[tone])


def blossom(rng):
    v, pal = {}, Palette()
    h = rng.randint(8, 10)
    top = trunk(v, h, 1.2, 0.8, bark(pal, rng, (88, 60, 52)), rng, lean=(rng.uniform(-1.5, 1.5), rng.uniform(-1.5, 1.5)))
    for k in range(4):
        a = k * math.tau / 4 + rng.uniform(-0.3, 0.3)
        p = (top[0] + math.cos(a) * 4.5, h + rng.uniform(0, 2), top[2] + math.sin(a) * 4.5)
        limb(v, (top[0], h - 2, top[2]), p, 0.8, 0.5, bark(pal, rng, (88, 60, 52)))
        pink = lambda x, y, z, d=0.5: pal(rng.choice([(244, 178, 196), (236, 150, 176), (250, 206, 216), (226, 132, 162)]))
        blob(v, p[0], p[1] + 1.5, p[2], 4.0, 3.0, 4.0, pink, rng, 0.35)
    blob(v, top[0], h + 3, top[2], 4.5, 3.2, 4.5, lambda x, y, z, d: pal((246, 190, 206)), rng, 0.35, only_empty=True)
    ground_trim(v)
    return v, pal


def orchard(rng):
    v, pal = oak(rng, (88, 146, 58))
    for p in list(v):
        if pal.colors[v[p]][1] > 120 and rng.random() < 0.06:
            v[p] = pal((200, 40, 36) if rng.random() < 0.7 else (230, 190, 60))
    return v, pal


def willow(rng):
    v, pal = {}, Palette()
    h = rng.randint(10, 12)
    top = trunk(v, h, 1.8, 1.2, bark(pal, rng, (84, 72, 52)), rng)
    lc = leaf_color(pal, (120, 160, 70), rng)
    blob(v, top[0], h + 2, top[2], 6.5, 3.5, 6.5, lc, rng, 0.3)
    # Hanging curtains.
    for k in range(70):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(3.5, 6.8)
        x, z = round((top[0] + math.cos(a) * r) * G), round((top[2] + math.sin(a) * r) * G)
        for y in range(round((h + 1) * G), round((h + 1 - rng.randint(5, 10)) * G), -1):
            if y > 0:
                v[(x, y, z)] = lc(x, y, z, 0.6)
    ground_trim(v)
    return v, pal


def fir(rng, snow=False, tall=False):
    v, pal = {}, Palette()
    h = rng.randint(22, 28) if tall else rng.randint(16, 20)
    trunk(v, h - 2, 1.0, 0.5, bark(pal, rng, (80, 56, 38)), rng, roots=False)
    dark = (38, 84, 58)
    layers = 6 if not tall else 7
    for k in range(layers):
        y0 = (3 + k * (h - 4) / layers) * G
        r = ((layers - k) * 1.1 + 1.6) * G
        for y in range(int(y0), int(y0 + 4 * G)):
            rr = r * (1.0 - (y - y0) / (4.5 * G))
            for x in range(-math.ceil(rr), math.ceil(rr) + 1):
                for z in range(-math.ceil(rr), math.ceil(rr) + 1):
                    if x * x + z * z <= rr * rr - rng.random() * 2.0:
                        v[(x, y, z)] = pal(shade(dark, rng.choice((0.85, 1.0, 1.0, 1.15))))
    for y in range(round((h - 2) * G), round((h + 1) * G)):
        v[(0, y, 0)] = pal(shade(dark, 1.1))
    if snow:
        snow_cap(v, pal, rng, 0.9)
    ground_trim(v)
    return v, pal


def pine(rng):
    """A tall Scots pine: bare trunk, a high flat crown."""
    v, pal = {}, Palette()
    h = rng.randint(20, 25)
    top = trunk(v, h, 1.0, 0.7, bark(pal, rng, (132, 82, 52)), rng, lean=(rng.uniform(-2, 2), rng.uniform(-2, 2)), roots=False)
    lc = leaf_color(pal, (52, 102, 60), rng)
    for k in range(3):
        a = rng.uniform(0, math.tau)
        blob(v, top[0] + math.cos(a) * 2.5, h - 1 + k * 1.5, top[2] + math.sin(a) * 2.5, 4.0, 1.8, 4.0, lc, rng, 0.3)
    ground_trim(v)
    return v, pal


def palm(rng):
    v, pal = {}, Palette()
    h = round(rng.randint(14, 18) * G)
    lean = rng.uniform(2, 5) * G
    a0 = rng.uniform(0, math.tau)
    x = z = 0.0
    for y in range(h):
        t = y / h
        x = math.cos(a0) * lean * t * t
        z = math.sin(a0) * lean * t * t
        c = pal((140, 104, 70) if y % 3 else (112, 82, 54))
        for dx in (0, 1):
            for dz in (0, 1):
                v[(round(x) + dx, y, round(z) + dz)] = c
    green = (74, 150, 62)
    for k in range(7):
        a = k * math.tau / 7 + rng.uniform(-0.2, 0.2)
        for s in range(round(9 * G)):
            r = s + 1
            y = h + 1.5 - (s * s) * 0.06 / G
            px, pz = x + math.cos(a) * r, z + math.sin(a) * r
            for w in (-1, 0, 1):
                q = (round(px - math.sin(a) * w * 0.8), round(y), round(pz + math.cos(a) * w * 0.8))
                v[q] = pal(shade(green, 1.0 if w == 0 else 0.85))
    for k in range(3):
        v[(round(x) + rng.randint(-1, 1), h - 1, round(z) + rng.randint(-1, 1))] = pal((120, 84, 40))
    ground_trim(v)
    return v, pal


def acacia(rng):
    v, pal = {}, Palette()
    h = rng.randint(9, 11)
    top = trunk(v, h, 1.0, 0.8, bark(pal, rng, (110, 80, 56)), rng, lean=(rng.uniform(-2, 2), rng.uniform(-2, 2)), roots=False)
    lc = leaf_color(pal, (120, 140, 60), rng)
    for k in range(3):
        a = k * math.tau / 3 + rng.uniform(-0.3, 0.3)
        p = (top[0] + math.cos(a) * 4, h + 2, top[2] + math.sin(a) * 4)
        limb(v, top, p, 0.8, 0.5, bark(pal, rng, (110, 80, 56)))
        blob(v, p[0], p[1] + 1, p[2], 4.5, 1.4, 4.5, lc, rng, 0.25)
    ground_trim(v)
    return v, pal


def jungle_giant(rng):
    v, pal = {}, Palette()
    h = rng.randint(24, 30)
    top = trunk(v, h, 2.2, 1.4, bark(pal, rng, (92, 74, 50)), rng)
    for k in range(5):  # buttress roots
        a = k * math.tau / 5 + rng.uniform(-0.3, 0.3)
        limb(v, (0, 6, 0), (math.cos(a) * 5, 0, math.sin(a) * 5), 1.2, 0.6, bark(pal, rng, (92, 74, 50)))
    lc = leaf_color(pal, (44, 120, 50), rng)
    for k in range(6):
        a = k * math.tau / 6 + rng.uniform(-0.3, 0.3)
        p = (top[0] + math.cos(a) * 6, h + rng.uniform(-3, 1), top[2] + math.sin(a) * 6)
        limb(v, (top[0], h - 5, top[2]), p, 1.1, 0.6, bark(pal, rng))
        blob(v, p[0], p[1] + 1, p[2], 5.5, 2.6, 5.5, lc, rng, 0.3)
    blob(v, top[0], h + 2, top[2], 6, 3, 6, lc, rng, 0.3)
    # Hanging vines.
    for k in range(40):
        x, z = round((top[0] + rng.uniform(-8, 8)) * G), round((top[2] + rng.uniform(-8, 8)) * G)
        for y in range(round((h - 1) * G), round((h - rng.randint(4, 12)) * G), -1):
            v.setdefault((x, y, z), pal((60, 130, 50)))
    ground_trim(v)
    return v, pal


def mushroom_giant(rng):
    v, pal = {}, Palette()
    h = rng.randint(10, 15)
    stem = lambda x, y, z: pal((210, 214, 224) if rng.random() > 0.2 else (180, 190, 210))
    top = trunk(v, h, 1.6, 1.1, stem, rng, lean=(rng.uniform(-2, 2), rng.uniform(-2, 2)), roots=False)
    r = rng.uniform(5.5, 7.0) * G
    hv = round(h * G)
    tx, tz = round(top[0] * G), round(top[2] * G)
    for x in range(-math.ceil(r), math.ceil(r) + 1):
        for z in range(-math.ceil(r), math.ceil(r) + 1):
            d = math.hypot(x, z) / r
            if d <= 1.0:
                y0 = hv + int((1 - d * d) * 3.5 * G)
                for y in range(hv - 1 + int(d * 1.5 * G), y0 + 1):
                    q = (tx + x, y, tz + z)
                    v[q] = pal((40, 70, 160)) if y < y0 else (GLOW if rng.random() < 0.18 else pal((60, 110, 210)))
    # Glowing gills underneath.
    for x in range(-math.ceil(r) + 1, math.ceil(r)):
        for z in range(-math.ceil(r) + 1, math.ceil(r)):
            if 0.3 < math.hypot(x, z) / r < 0.9 and rng.random() < 0.35:
                v[(tx + x, hv - 2, tz + z)] = GLOW
    ground_trim(v)
    return v, pal


def dead_tree(rng, burnt=False):
    v, pal = {}, Palette()
    h = rng.randint(9, 13)
    base = (34, 30, 30) if burnt else (110, 96, 82)
    c = lambda x, y, z: (GLOW if burnt and rng.random() < 0.05 else pal(shade(base, rng.choice((0.8, 1.0, 1.15)))))
    top = trunk(v, h, 1.3, 0.6, c, rng, lean=(rng.uniform(-2, 2), rng.uniform(-2, 2)))
    for k in range(rng.randint(3, 5)):
        a = rng.uniform(0, math.tau)
        y = rng.uniform(h * 0.45, h)
        p = (top[0] + math.cos(a) * rng.uniform(3, 5), y + rng.uniform(1, 4), top[2] + math.sin(a) * rng.uniform(3, 5))
        limb(v, (top[0] * y / h, y, top[2] * y / h), p, 0.6, 0.3, c)
        q = (p[0] + math.cos(a + 0.8) * 2, p[1] + 2, p[2] + math.sin(a + 0.8) * 2)
        limb(v, p, q, 0.4, 0.3, c)
    ground_trim(v)
    return v, pal


def saguaro(rng):
    v, pal = {}, Palette()
    green = lambda x, y, z: pal((70, 130, 70) if (x + z) % 2 else (58, 112, 60))
    h = round(rng.randint(10, 14) * G)
    box(v, -1, 2, 0, h, -1, 2, green)
    for side in (-1, 1):
        if rng.random() < 0.85:
            y = round(rng.randint(4, 7) * G)
            box(v, 2 if side > 0 else -4, 4 if side > 0 else -1, y, y + 2, 0, 2, green)
            x = 4 if side > 0 else -5
            box(v, x, x + 2, y, y + round(rng.randint(3, 5) * G), 0, 2, green)
    for k in range(3):
        v[(rng.randint(-1, 1), h, rng.randint(-1, 1))] = pal((236, 120, 150))
    return v, pal


def ash_spire(rng):
    """The Deep Dark's leafless black trees, thin and crooked."""
    v, pal = {}, Palette()
    h = rng.randint(14, 18)
    c = lambda x, y, z: pal(shade((30, 28, 36), rng.choice((0.8, 1.0, 1.2))))
    top = trunk(v, h, 0.9, 0.4, c, rng, lean=(rng.uniform(-3, 3), rng.uniform(-3, 3)))
    for k in range(4):
        a = rng.uniform(0, math.tau)
        y = rng.uniform(h * 0.5, h)
        limb(v, (top[0] * y / h, y, top[2] * y / h), (math.cos(a) * 4, y + 3, math.sin(a) * 4), 0.4, 0.3, c)
    ground_trim(v)
    return v, pal


# --- Bushes, stones, logs ------------------------------------------------------------

def bush(rng, color=(70, 128, 52), berries=None, size=1.0):
    v, pal = {}, Palette()
    lc = leaf_color(pal, color, rng)
    for k in range(rng.randint(2, 4)):
        blob(v, rng.uniform(-2, 2) * size, 2.4 * size, rng.uniform(-2, 2) * size, rng.uniform(2.6, 3.6) * size,
             rng.uniform(2.0, 2.8) * size, rng.uniform(2.6, 3.6) * size, lc, rng, 0.3)
    if berries:
        for p in list(v):
            if rng.random() < 0.07:
                v[p] = pal(berries)
    ground_trim(v)
    return v, pal


def stone(rng, base=(132, 130, 126), size=1.0, moss=0.0, flat=False, cracks=0.0, glow_cracks=False):
    """Faceted stone (0.125 m voxels when fine): a few overlapping chunks
    with lit tops, darker undersides, moss and cracks."""
    v, pal = {}, Palette()
    chunks = rng.randint(2, 4)
    for k in range(chunks):
        rx = rng.uniform(3.0, 5.5) * size
        ry = (rng.uniform(1.6, 2.6) if flat else rng.uniform(2.6, 4.5)) * size
        rz = rng.uniform(3.0, 5.0) * size
        cx, cz = rng.uniform(-2.5, 2.5) * size, rng.uniform(-2.5, 2.5) * size
        cy = ry * 0.55

        def col(x, y, z, d, cy=cy, ry=ry):
            t = (y - (cy - ry)) / (2 * ry)
            k = 0.78 + 0.34 * t + rng.uniform(-0.05, 0.05)
            return pal(shade(base, k))
        # Facets: clip each chunk with a couple of planes.
        planes = [(rng.uniform(-1, 1), rng.uniform(0.2, 1), rng.uniform(-1, 1), rng.uniform(0.5, 0.9)) for _ in range(2)]
        for x in range(math.floor(cx - rx), math.ceil(cx + rx) + 1):
            for y in range(0, math.ceil(cy + ry) + 1):
                for z in range(math.floor(cz - rz), math.ceil(cz + rz) + 1):
                    d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2
                    if d > 1.0 - 0.12 * rng.random():
                        continue
                    cut = False
                    for a, b, c, off in planes:
                        n = math.sqrt(a * a + b * b + c * c)
                        if ((x - cx) / rx * a + (y - cy) / ry * b + (z - cz) / rz * c) / n > off:
                            cut = True
                    if not cut:
                        v[(x, y, z)] = col(x, y, z, d)
    tops = {}
    for (x, y, z) in v:
        if (x, z) not in tops or y > tops[(x, z)]:
            tops[(x, z)] = y
    for (x, z), y in tops.items():
        if moss and rng.random() < moss:
            v[(x, y, z)] = pal(rng.choice([(86, 128, 58), (72, 112, 50), (100, 140, 66)]))
            if rng.random() < 0.4 and (x, y - 1, z) in v:
                v[(x, y - 1, z)] = pal((80, 118, 54))
    if cracks:
        for p in list(v):
            if rng.random() < cracks:
                v[p] = GLOW if glow_cracks else pal(shade(base, 0.55))
    return v, pal


def log_fallen(rng):
    v, pal = {}, Palette()
    ln = rng.randint(14, 22)
    for x in range(-ln // 2, ln // 2):
        for y in range(0, 4):
            for z in range(-2, 2):
                if (y - 1.5) ** 2 + (z + 0.5) ** 2 <= 4.2:
                    end = x in (-ln // 2, ln // 2 - 1)
                    v[(x, y, z)] = pal((168, 134, 92) if end and (y - 1.5) ** 2 + (z + 0.5) ** 2 < 2 else
                                       shade(BARK, rng.choice((0.85, 1.0, 1.1))))
    for p in list(v):
        if p[1] == 3 and rng.random() < 0.35:
            v[p] = pal((88, 128, 58))
    for k in range(rng.randint(1, 3)):  # mushrooms on the side
        x = rng.randint(-ln // 2 + 2, ln // 2 - 2)
        v[(x, 2, 2)] = pal((200, 70, 50))
    return v, pal


def stump(rng):
    v, pal = {}, Palette()
    h = rng.randint(3, 5)
    for x in range(-3, 4):
        for z in range(-3, 4):
            if x * x + z * z <= 9.5:
                for y in range(h + (1 if x * x + z * z > 6 else 0)):
                    v[(x, y, z)] = pal((168, 134, 92) if y == h - 1 and x * x + z * z < 6 else shade(BARK, rng.choice((0.85, 1.0))))
    for k in range(4):
        a = k * math.tau / 4 + rng.uniform(-0.4, 0.4)
        for r in range(3, 6):
            v[(round(math.cos(a) * r), 0, round(math.sin(a) * r))] = pal(BARK_DARK)
    return v, pal


def crystal(rng, color=(110, 200, 240)):
    v, pal = {}, Palette()
    for k in range(rng.randint(3, 6)):
        a = rng.uniform(0, math.tau)
        tilt = rng.uniform(0, 0.5)
        h = rng.randint(6, 14)
        x0, z0 = rng.randint(-2, 2), rng.randint(-2, 2)
        for y in range(h):
            r = 1.6 * (1 - y / h) + 0.4
            cx = x0 + math.cos(a) * tilt * y
            cz = z0 + math.sin(a) * tilt * y
            for dx in range(-2, 3):
                for dz in range(-2, 3):
                    if dx * dx + dz * dz <= r * r:
                        v[(round(cx + dx), y, round(cz + dz))] = GLOW if y > h * 0.6 and rng.random() < 0.5 else pal(shade(color, 0.7 + 0.5 * y / h))
    return v, pal


def reeds(rng):
    v, pal = {}, Palette()
    for k in range(rng.randint(8, 14)):
        x, z = rng.randint(-4, 4), rng.randint(-4, 4)
        h = rng.randint(6, 12)
        for y in range(h):
            v[(x, y, z)] = pal((92, 128, 60) if y < h - 2 else (110, 140, 70))
        if rng.random() < 0.6:
            v[(x, h, z)] = pal((110, 76, 44))
            v[(x, h + 1, z)] = pal((110, 76, 44))
    return v, pal


def lily_pads(rng):
    v, pal = {}, Palette()
    for k in range(rng.randint(3, 5)):
        cx, cz, r = rng.uniform(-6, 6), rng.uniform(-6, 6), rng.uniform(1.6, 2.6)
        for x in range(math.floor(cx - r), math.ceil(cx + r) + 1):
            for z in range(math.floor(cz - r), math.ceil(cz + r) + 1):
                if (x - cx) ** 2 + (z - cz) ** 2 <= r * r and not (abs(z - cz) < 0.6 and x > cx):
                    v[(x, 0, z)] = pal((70, 132, 60) if rng.random() > 0.2 else (90, 150, 70))
        if rng.random() < 0.5:
            v[(round(cx), 1, round(cz))] = pal((240, 210, 230))
    return v, pal


def mushrooms(rng, cap=(200, 60, 50)):
    v, pal = {}, Palette()
    for k in range(rng.randint(3, 6)):
        x, z = rng.randint(-4, 4), rng.randint(-4, 4)
        h = rng.randint(2, 4)
        for y in range(h):
            v[(x, y, z)] = pal((230, 222, 200))
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                v[(x + dx, h, z + dz)] = pal(cap) if (dx + dz) % 2 or rng.random() < 0.6 else pal((246, 240, 230))
    return v, pal


def campfire_ring(rng):
    v, pal = {}, Palette()
    for k in range(10):
        a = k * math.tau / 10
        x, z = round(math.cos(a) * 5), round(math.sin(a) * 5)
        g = rng.choice([(120, 118, 114), (100, 98, 96), (140, 136, 130)])
        for dx in (0, 1):
            for dz in (0, 1):
                v[(x + dx, 0, z + dz)] = pal(g)
                if rng.random() < 0.5:
                    v[(x + dx, 1, z + dz)] = pal(shade(g, 1.1))
    for k in range(4):
        a = k * math.tau / 4 + 0.4
        limb(v, (math.cos(a) * 3, 0, math.sin(a) * 3), (math.cos(a) * 0.5, 2, math.sin(a) * 0.5), 0.6, 0.5, pal((92, 64, 40)))
    for x in range(-1, 2):
        for z in range(-1, 2):
            v[(x, 0, z)] = GLOW
    return v, pal


TREES = {"oak_round", "oak_tall", "birch", "maple", "maple_red", "maple_gold", "blossom", "orchard_apple", "willow",
         "fir", "fir_tall", "fir_snow", "fir_snow_tall", "pine_tall", "palm", "acacia", "jungle_giant", "mushroom_giant",
         "dead_tree", "burnt_tree", "saguaro", "ash_spire"}
FLORA = {
    "oak_round": lambda r: oak(r), "oak_tall": lambda r: oak(r, (70, 128, 48), True), "birch": birch,
    "maple": lambda r: maple(r, "orange"), "maple_red": lambda r: maple(r, "red"), "maple_gold": lambda r: maple(r, "gold"),
    "blossom": blossom, "orchard_apple": orchard, "willow": willow, "fir": lambda r: fir(r), "fir_tall": lambda r: fir(r, tall=True),
    "fir_snow": lambda r: fir(r, snow=True), "fir_snow_tall": lambda r: fir(r, snow=True, tall=True), "pine_tall": pine,
    "palm": palm, "acacia": acacia, "jungle_giant": jungle_giant, "mushroom_giant": mushroom_giant,
    "dead_tree": lambda r: dead_tree(r), "burnt_tree": lambda r: dead_tree(r, burnt=True), "saguaro": saguaro,
    "ash_spire": ash_spire,
    "bush_green": lambda r: bush(r), "bush_berry": lambda r: bush(r, (60, 112, 52), (176, 40, 70)),
    "bush_flower": lambda r: bush(r, (74, 124, 56), (240, 220, 110)), "bush_jungle": lambda r: bush(r, (40, 112, 48), (230, 90, 120), 1.3),
    "bush_snow": lambda r: snow_bush(r), "bush_dry": lambda r: bush(r, (150, 140, 80), None, 0.8),
    "bush_blue": lambda r: bush(r, (50, 90, 150), (120, 230, 255)),
    "log": log_fallen, "stump": stump,
    "rock_mossy": lambda r: stone(r, (128, 126, 120), 1.6, moss=0.55), "rock_grey": lambda r: stone(r, (136, 134, 130), 1.5, moss=0.12),
    "rock_slab": lambda r: stone(r, (122, 120, 116), 1.9, moss=0.3, flat=True), "rock_snow": lambda r: snowy_rock(r),
    "rock_sand": lambda r: stone(r, (196, 152, 104), 1.6), "rock_lava": lambda r: stone(r, (46, 40, 42), 1.6, cracks=0.05, glow_cracks=True),
    "rock_dark": lambda r: stone(r, (52, 52, 62), 1.6), "rock_blue": lambda r: stone(r, (64, 76, 110), 1.5, moss=0.2),
    "crystal_blue": lambda r: crystal(r), "crystal_violet": lambda r: crystal(r, (170, 110, 230)),
    "fine_stone_a": lambda r: stone(r, (140, 138, 132), 0.55, moss=0.2), "fine_stone_b": lambda r: stone(r, (116, 112, 108), 0.45),
    "fine_stone_c": lambda r: stone(r, (150, 146, 136), 0.5, flat=True), "fine_stone_sand": lambda r: stone(r, (200, 160, 112), 0.5),
    "fine_stone_dark": lambda r: stone(r, (60, 58, 66), 0.5), "fine_reeds": reeds, "fine_lilies": lily_pads,
    "fine_mushrooms": lambda r: mushrooms(r), "fine_mushrooms_blue": lambda r: glow_mushrooms(r),
    "campfire_ring": campfire_ring,
}


def snow_bush(rng):
    v, pal = bush(rng, (50, 92, 70))
    snow_cap(v, pal, rng, 0.8)
    return v, pal


def snowy_rock(rng):
    v, pal = stone(rng, (120, 124, 132), 1.6)
    snow_cap(v, pal, rng, 0.9)
    return v, pal


def glow_mushrooms(rng):
    v, pal = mushrooms(rng, (60, 120, 220))
    for p in list(v):
        if pal.colors.get(v[p], (0, 0, 0)) == (60, 120, 220) and rng.random() < 0.5:
            v[p] = GLOW
    return v, pal


# --- Deep Dark: black growth with pink and lime organs --------------------------------

DEEP_PINK = (255, 72, 164)
DEEP_LIME = (174, 255, 40)
DEEP_LEAF = (13, 18, 16)
SWAMP_GREEN = (70, 255, 140)
SWAMP_TEAL = (90, 255, 210)
# The glow plants are mostly swamp green and teal, now and then pink.
DEEP_GLOWS = (SWAMP_GREEN, SWAMP_TEAL, SWAMP_GREEN, DEEP_PINK)


def deep_grass(rng, flowers=False):
    v, pal = {}, Palette()
    for k in range(5 if flowers else 7):
        x, z = rng.randint(-3, 3), rng.randint(-3, 3)
        h = rng.randint(3, 6) if flowers else rng.randint(2, 5)
        for y in range(h):
            v[(x + y // 4, y, z)] = pal(DEEP_LEAF)
        color = DEEP_GLOWS[k % len(DEEP_GLOWS)]
        v[(x + (h - 1) // 4, h - 1, z)] = pal(color)
        if flowers:
            for dx, dz in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                v[(x + (h - 1) // 4 + dx, h - 1, z + dz)] = pal(color)
    return v, pal


def deep_fungus(rng):
    v, pal = {}, Palette()
    for k in range(4):
        x, z = rng.randint(-4, 4), rng.randint(-4, 4)
        h = rng.randint(2, 5)
        box(v, x, x + 1, 0, h, z, z + 1, pal((18, 12, 22)))
        for dx in range(-2, 3):
            for dz in range(-2, 3):
                if abs(dx) + abs(dz) <= 3:
                    v[(x + dx, h, z + dz)] = pal(DEEP_LEAF)
                    if abs(dx) + abs(dz) >= 2:
                        v[(x + dx, h - 1, z + dz)] = pal(SWAMP_GREEN)
        v[(x, h + 1, z)] = pal(SWAMP_TEAL)
    return v, pal


def deep_bush(rng):
    v, pal = bush(rng, DEEP_LEAF, None, 0.7)
    for p in list(v):
        x, y, z = p
        if (x, y + 1, z) not in v and rng.random() < 0.16:
            v[p] = pal(DEEP_GLOWS[(x + z) % len(DEEP_GLOWS)])
    return v, pal


def deep_crystal(rng, color):
    v, pal = crystal(rng, color)
    for p in list(v):
        x, y, z = p
        # Dark roots, bright ridges and tips rather than a solid neon lump.
        v[p] = pal(color if y > 7 or (x + z) % 4 == 0 else (20, 15, 25))
    return v, pal


def deep_bulbs(rng, tree=False):
    v, pal = {}, Palette()
    h = 17 if tree else 4
    wood = pal((16, 12, 20))
    trunk(v, h, 0.85 if tree else 0.65, 0.4, wood, rng, roots=tree)
    for k in range(5 if tree else 3):
        a = k * math.tau / (5 if tree else 3) + rng.uniform(-0.3, 0.3)
        y = h * (0.5 + k * 0.08)
        x, z = math.cos(a) * (4 if tree else 2), math.sin(a) * (4 if tree else 2)
        limb(v, (0, y, 0), (x, y + 3, z), 0.5, 0.4, wood)
        light = pal(DEEP_PINK if k % 2 else DEEP_LIME)
        shell = pal(DEEP_LEAF)
        blob(v, x, y + 3, z, 1.6, 2.0, 1.6,
             lambda px, py, pz, d: light if py < (y + 3.5) * G and (px + pz) % 3 else shell,
             rng, 0.1)
    # A narrow vein spirals up the black stem.
    for y in range(2, round(h * G)):
        a = y * 0.32
        v[(round(math.cos(a)), y, round(math.sin(a)))] = pal(DEEP_LIME if tree else DEEP_PINK)
    ground_trim(v)
    return v, pal


TREES.add("deep_lantern_tree")
FLORA.update({
    "deep_lantern_tree": lambda r: deep_bulbs(r, tree=True),
    "deep_glow_bulbs": deep_bulbs,
    "deep_pink_spire": lambda r: deep_crystal(r, DEEP_PINK),
    "deep_lime_crystal": lambda r: deep_crystal(r, DEEP_LIME),
    "bush_deep": deep_bush,
    "fine_deep_grass": deep_grass,
    "fine_deep_flowers": lambda r: deep_grass(r, flowers=True),
    "fine_deep_fungus": deep_fungus,
})


# --- Deep Dark swamp: black willows, green crystals, graves, bog plants ---------------

SWAMP_MOSS = (40, 50, 30)
SWAMP_BARK = (20, 18, 22)


def swamp_willow(rng):
    """A black swamp willow leaning over the bog, hung with moss; a few green buds glow."""
    v, pal = {}, Palette()
    bark = lambda x, y, z: pal(shade(SWAMP_BARK, rng.choice((0.9, 1.0, 1.15))))
    lean = (rng.uniform(-2.0, 2.0), rng.uniform(-2.0, 2.0))
    top = trunk(v, 12, 1.4, 0.7, bark, rng, lean=lean)
    tips = []
    for k in range(6):
        a = k * math.tau / 6 + rng.uniform(-0.4, 0.4)
        y0 = top[1] * rng.uniform(0.6, 0.95)
        mid = (top[0] + math.cos(a) * 3.5, y0 + rng.uniform(1.5, 3.0), top[2] + math.sin(a) * 3.5)
        end = (top[0] + math.cos(a) * 6.5, y0 + rng.uniform(-0.5, 1.5), top[2] + math.sin(a) * 6.5)
        limb(v, (top[0] * y0 / top[1], y0, top[2] * y0 / top[1]), mid, 0.65, 0.45, bark)
        limb(v, mid, end, 0.45, 0.3, bark)
        tips.append(end)
    # Dark moss clumps along the limbs give the crown its drooping shape.
    for t in tips:
        blob(v, t[0], t[1] + 0.4, t[2], 2.2, 1.3, 2.2, lambda x, y, z, d: pal(shade(SWAMP_MOSS, rng.choice((0.7, 0.9, 1.1)))), rng, 0.35)
    # Moss strands hang from every branch; some end in a glowing bud.
    for p in [q for q in v if q[1] > 6 * G]:
        if (p[0], p[1] - 1, p[2]) in v or rng.random() > 0.4:
            continue
        length = rng.randint(4, 14)
        for d in range(1, length + 1):
            q = (p[0], p[1] - d, p[2])
            if q[1] < 2 or q in v:
                break
            v[q] = pal(shade(SWAMP_MOSS, rng.choice((0.8, 1.0, 1.2))))
        if rng.random() < 0.12:
            v[(p[0], p[1] - length - 1, p[2])] = pal(SWAMP_GREEN)
    ground_trim(v)
    return v, pal


def swamp_snag(rng):
    """A broken, hollow dead trunk ringed with glowing shelf fungus."""
    v, pal = {}, Palette()
    bark = lambda x, y, z: pal(shade((30, 26, 28), rng.choice((0.85, 1.0, 1.2))))
    trunk(v, 6, 1.4, 1.1, bark, rng)
    top = max(p[1] for p in v)
    for p in list(v):
        if p[1] > top - 4 * G and (rng.random() < 0.45 or abs(p[0]) + abs(p[2]) <= 1):
            del v[p]  # a jagged, hollow break
    for k in range(5):
        a = rng.uniform(0, math.tau)
        y = round(rng.uniform(1.5, 4.5) * G)
        r = 1.4 * G
        for t in range(-2, 3):
            for out in range(1, 3):
                q = (round(math.cos(a) * (r + out) - math.sin(a) * t), y, round(math.sin(a) * (r + out) + math.cos(a) * t))
                v[q] = pal(SWAMP_TEAL if out == 2 or abs(t) == 2 else (36, 60, 48))
    limb(v, (0, 3.5, 0), (2.5, 5.0, 0.5), 0.45, 0.25, bark)
    limb(v, (0, 4.0, 0), (-2.0, 5.8, -1.0), 0.4, 0.2, bark)
    ground_trim(v)
    return v, pal


def green_crystal(rng, tall=False):
    """Green crystal prisms bursting from a dark rock: bright ridges, dark cores."""
    v, pal = {}, Palette()
    rock = lambda x, y, z, d=0: pal(shade((26, 30, 28), rng.choice((0.85, 1.0, 1.15))))
    blob(v, 0, 0.5, 0, 3.2, 1.6, 3.2, rock, rng, 0.3)
    shards = [(0.0, 0.0, 15 if tall else 9, 1.8 if tall else 1.4)]
    for k in range(5 if tall else 4):
        a = k * math.tau / (5 if tall else 4) + rng.uniform(-0.4, 0.4)
        shards.append((a, rng.uniform(0.35, 0.7), rng.uniform(4, 8) if tall else rng.uniform(4, 7), rng.uniform(0.9, 1.3)))
    for a, tilt, length, r in shards:
        base = (math.cos(a) * 1.2, 1.0, math.sin(a) * 1.2)
        tip = (base[0] + math.cos(a) * math.sin(tilt) * length, base[1] + math.cos(tilt) * length, base[2] + math.sin(a) * math.sin(tilt) * length)
        top_y = tip[1] * G
        limb(v, base, tip, r, 0.25, lambda x, y, z: pal(
            SWAMP_GREEN if (x + z) % 3 == 0 or y > top_y - 2 * G else (22, 70, 46) if y % 3 else (40, 150, 96)))
    ground_trim(v)
    return v, pal


def grave_cluster(rng):
    """Crooked old graves: slabs, a cross and a rounded stone, one candle burning green."""
    v, pal = {}, Palette()
    stone_c = lambda: pal(shade((74, 74, 80), rng.choice((0.8, 0.9, 1.0, 1.1))))
    moss = pal((38, 54, 34))
    spots = [(-4, -3), (1, -4), (4, 1), (-2, 3)]
    for k, (cx, cz) in enumerate(spots):
        kind = ("slab", "cross", "round", "slab")[k]
        lean = rng.choice((-1, 0, 1))
        h = rng.randint(5, 7)
        for y in range(h):
            dx = lean if y >= h // 2 else 0
            if kind == "cross":
                v[(cx + dx, y, cz)] = stone_c()
                if y == h - 2:
                    for w in (-2, -1, 1, 2):
                        v[(cx + dx + w, y, cz)] = stone_c()
            else:
                for w in range(-1, 2):
                    if kind == "round" and y == h - 1 and w != 0:
                        continue
                    v[(cx + dx + w, y, cz)] = moss if y == 0 or (y < 2 and rng.random() < 0.5) else stone_c()
        for w in range(-1, 2):  # a sunken mound in front
            v[(cx + w, 0, cz - 1)] = pal((30, 28, 26))
            v[(cx + w, 0, cz - 2)] = pal((30, 28, 26))
    v[(0, 0, 0)] = pal((210, 200, 176))
    v[(0, 1, 0)] = pal((210, 200, 176))
    v[(0, 2, 0)] = pal(SWAMP_GREEN)
    return v, pal


def bog_reeds(rng):
    """Dark cattails for the bog between the glowing patches."""
    v, pal = {}, Palette()
    for k in range(rng.randint(9, 14)):
        x, z = rng.randint(-4, 4), rng.randint(-4, 4)
        h = rng.randint(6, 13)
        bend = rng.choice((-1, 0, 1))
        for y in range(h):
            v[(x + (bend if y > h * 0.6 else 0), y, z)] = pal(shade((34, 40, 26), 0.9 if y % 3 else 1.1))
        if rng.random() < 0.55:
            for y in (h, h + 1, h + 2):
                v[(x + bend, y, z)] = pal((52, 34, 26))
    return v, pal


def bog_moss(rng):
    """Low black-green moss mounds."""
    v, pal = {}, Palette()
    for k in range(rng.randint(3, 5)):
        cx, cz, r = rng.uniform(-4, 4), rng.uniform(-4, 4), rng.uniform(1.5, 3.0)
        for x in range(math.floor(cx - r), math.ceil(cx + r) + 1):
            for z in range(math.floor(cz - r), math.ceil(cz + r) + 1):
                d = math.hypot(x - cx, z - cz)
                if d <= r:
                    v[(x, 0, z)] = pal(shade((26, 32, 22), rng.choice((0.8, 1.0, 1.25))))
                    if d < r * 0.5:
                        v[(x, 1, z)] = pal((34, 44, 28))
    return v, pal


def deep_bells(rng):
    """Arched black stems hung with glowing bell flowers (they light up as you pass)."""
    v, pal = {}, Palette()
    for k in range(3):
        a = k * math.tau / 3 + rng.uniform(-0.4, 0.4)
        h = rng.randint(6, 9)
        x = z = 0
        for y in range(h):
            v[(round(x), y, round(z))] = pal(DEEP_LEAF)
            x += math.cos(a) * 0.35
            z += math.sin(a) * 0.35
        bx, bz = round(x + math.cos(a)), round(z + math.sin(a))
        color = SWAMP_GREEN if k % 2 == 0 else DEEP_PINK
        v[(bx, h - 1, bz)] = pal(DEEP_LEAF)
        for dx, dz in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            v[(bx + dx, h - 2, bz + dz)] = pal(color)
        v[(bx, h - 3, bz)] = pal(color)
    return v, pal


# --- Doom: obsidian, basalt ruins, old bones, braziers ----------------------------------

def obsidian_spikes(rng):
    """Glassy black spikes split from the ground, embers in the cracks at their feet."""
    v, pal = {}, Palette()
    blob(v, 0, 0.3, 0, 3.5, 1.2, 3.5, lambda x, y, z, d: GLOW if d < 0.35 and rng.random() < 0.35 else pal((40, 34, 36)), rng, 0.3)
    for k in range(6):
        a = k * math.tau / 6 + rng.uniform(-0.3, 0.3)
        tilt = rng.uniform(0.1, 0.55)
        length = rng.uniform(6, 13) if k else 14
        base = (math.cos(a) * 1.3 * (k > 0), 0.5, math.sin(a) * 1.3 * (k > 0))
        tip = (base[0] + math.cos(a) * math.sin(tilt) * length, base[1] + math.cos(tilt) * length,
               base[2] + math.sin(a) * math.sin(tilt) * length)
        limb(v, base, tip, rng.uniform(1.1, 1.6), 0.2,
             lambda x, y, z: pal((70, 56, 96) if (x - z) % 5 == 0 else (22, 18, 28) if y % 2 else (30, 24, 38)))
    ground_trim(v)
    return v, pal


def basalt_pillars(rng):
    """A ring of broken hexagonal basalt columns, glowing seams at the base."""
    v, pal = {}, Palette()
    for k in range(5):
        a = k * math.tau / 5 + rng.uniform(-0.25, 0.25)
        cx, cz = round(math.cos(a) * 4), round(math.sin(a) * 4)
        h = rng.randint(6, 16) if k != 2 else 4
        slant = rng.choice((0, 1, 2))
        for y in range(h + 2):
            for dx in range(-1, 2):
                for dz in range(-1, 2):
                    if abs(dx) + abs(dz) == 2 and y % 4 == 0:
                        continue
                    if y >= h - slant + dx + 1:
                        continue  # broken, slanted tops
                    v[(cx + dx, y, cz + dz)] = pal(shade((60, 54, 54), 0.85 if (y // 4) % 2 else 1.0))
        v[(cx, 0, cz + 2)] = GLOW
        v[(cx + 2, 0, cz)] = GLOW
    for k in range(3):  # fallen drums between them
        a = rng.uniform(0, math.tau)
        for t in range(-2, 3):
            v[(round(math.cos(a) * t), 0, round(math.sin(a) * t) - 1)] = pal((50, 46, 46))
    return v, pal


def ribcage(rng):
    """The bleached ribs of something enormous, half sunk in the ash; its skull's eyes still smoulder."""
    v, pal = {}, Palette()
    bone = lambda x, y, z: pal(shade((214, 200, 170), rng.choice((0.85, 0.95, 1.0))))
    for z in range(-12, 11):
        v[(0, 9 - abs(z) // 6, z)] = bone(0, 0, z)
        if z % 2 == 0:
            v[(0, 10 - abs(z) // 6, z)] = bone(0, 0, z)
    for z in range(-9, 10, 3):
        top = 9 - abs(z) // 6
        span = 7 - abs(z) // 4
        for side in (-1, 1):
            pts = [(side * span * math.sin(t / 8 * math.pi * 0.5), top * math.cos(t / 8 * math.pi * 0.5) ** 0.6, z + t * 0.15) for t in range(9)]
            for p0, p1 in zip(pts[:-1], pts[1:]):
                limb(v, p0, p1, 0.6, 0.55, bone)
    blob(v, 0, 3.5, -14, 2.6, 2.2, 2.8, lambda x, y, z, d: bone(x, y, z), rng, 0.15)
    for side in (-1, 1):
        v[(side, 4, -17)] = GLOW
        v[(side, 4, -16)] = pal((30, 20, 18))
    ground_trim(v)
    return v, pal


def brazier(rng):
    """A stone fire bowl on three legs."""
    v, pal = {}, Palette()
    stone_c = lambda x, y, z: pal(shade((70, 62, 58), rng.choice((0.85, 1.0, 1.1))))
    for k in range(3):
        a = k * math.tau / 3
        limb(v, (math.cos(a) * 2.2, 0, math.sin(a) * 2.2), (math.cos(a) * 1.2, 4, math.sin(a) * 1.2), 0.5, 0.5, stone_c)
    for x in range(-3, 4):
        for z in range(-3, 4):
            d = math.hypot(x, z)
            if d <= 3.3:
                v[(x, 4, z)] = stone_c(x, 4, z)
                if d > 2.3:
                    v[(x, 5, z)] = stone_c(x, 5, z)
                else:
                    v[(x, 5, z)] = GLOW
    for y, r in ((6, 1.6), (7, 1.2), (8, 0.8), (9, 0.4)):
        for x in range(-2, 3):
            for z in range(-2, 3):
                if math.hypot(x, z) <= r and rng.random() < 0.85:
                    v[(x, y, z)] = GLOW
    return v, pal


TREES.update({"swamp_willow", "swamp_snag"})
FLORA.update({
    "swamp_willow": swamp_willow,
    "swamp_snag": swamp_snag,
    "deep_green_crystal": lambda r: green_crystal(r),
    "deep_green_crystal_tall": lambda r: green_crystal(r, tall=True),
    "grave_cluster": grave_cluster,
    "fine_bog_reeds": bog_reeds,
    "fine_bog_moss": bog_moss,
    "fine_deep_bells": deep_bells,
    "doom_obsidian_spikes": obsidian_spikes,
    "doom_basalt_pillars": basalt_pillars,
    "doom_ribcage": ribcage,
    "doom_brazier": brazier,
})


# --- Outer Surface: Moonmoor, Emberleaf, Shatterpeaks, Goldsteppe, Pale Ruins -----------


def outer_foliage(pal, rng, base):
    """A small stepped palette keeps the new crowns readable from overhead."""
    return lambda x, y, z, d=0.5: pal(shade(base, rng.choice((0.78, 0.9, 1.0, 1.0, 1.12))))


def moon_birch(rng, tall=False):
    v, pal = {}, Palette()
    h = 19 if tall else 15
    def silver(x, y, z):
        band = (y + x // 2 + z // 3) % 9
        return pal((66, 75, 100) if band == 0 else (233, 237, 238) if band < 6 else (181, 197, 213))
    top = trunk(v, h, 0.95, 0.5, silver, rng, lean=(1.5, -0.8), roots=False)
    lc = outer_foliage(pal, rng, (166, 195, 220))
    for k in range(6):
        a = k * 2.4
        y = h - 7 + k * 1.8
        p = (top[0] + math.cos(a) * 2.5, y, top[2] + math.sin(a) * 2.5)
        limb(v, (top[0] * y / h, y - 2, top[2] * y / h), p, 0.45, 0.25, silver)
        blob(v, *p, 2.8 if tall else 3.3, 2.5, 2.9, lc, rng, 0.18)
    ground_trim(v)
    return v, pal


def heather_bush(rng):
    v, pal = {}, Palette()
    green, stem = pal((62, 72, 80)), pal((86, 65, 88))
    for k in range(13):
        a = k * 2.4
        x, z = round(math.cos(a) * (1 + k % 3)), round(math.sin(a) * (1 + k % 3))
        h = rng.randint(3, 5)
        for y in range(h):
            v[(x, y, z)] = green if y < 2 else stem
        for y in range(max(1, h - 2), h + 1):
            v[(x, y, z)] = pal(rng.choice(((127, 68, 156), (167, 92, 187), (199, 132, 210))))
            if y < h:
                v[(x + (1 if k % 2 else -1), y, z)] = pal((145, 77, 172))
    return v, pal


def standing_stone(rng, trilithon=False):
    v, pal = {}, Palette()
    pal.colors[GLOW] = (145, 195, 244)
    def grey(x, y, z):
        return pal(shade((108, 119, 138), (0.8, 0.95, 1.08)[(x // 2 + y // 4 + z) % 3]))
    centers = (-7, 7) if trilithon else (0,)
    for cx in centers:
        h = 17 if trilithon else 21
        for y in range(h):
            rx = 3 if y < h - 3 else 2
            for x in range(-rx, rx + 1):
                for z in range(-2, 3):
                    if abs(x) + abs(z) <= rx + 1:
                        v[(cx + x + y // 14, y, z)] = grey(x, y, z)
        # An inset broken rune, visible on both broad faces.
        for y in range(5, 12):
            for z in (-2, 2):
                v[(cx, y, z)] = pal((68, 89, 121))
                if y in (5, 8, 11):
                    v[(cx + 1, y, z)] = GLOW
        blob(v, cx, 0, 0, 4, 1.2, 3.5, pal((84, 91, 110)), rng, 0.1)
    if trilithon:
        box(v, -11, 13, 17, 21, -3, 4, grey)
        for p in list(v):
            if p[1] == 20 and (p[0] + 2 * p[2]) % 7 == 0:
                del v[p]
    return v, pal


def fine_moonflowers(rng):
    v, pal = {}, Palette()
    pal.colors[GLOW] = (177, 221, 255)
    for x, z, h in ((-2, -1, 2), (1, 1, 3), (2, -2, 2)):
        for y in range(h):
            v[(x, y, z)] = pal((80, 107, 125))
        for dx, dz in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            v[(x + dx, h, z + dz)] = GLOW if dx else pal((160, 197, 232))
        v[(x, h, z)] = pal((236, 213, 151))
    return v, pal


def harvest_tree(rng, tone):
    v, pal = {}, Palette()
    colors = {"red": (167, 43, 47), "orange": (226, 110, 37), "gold": (222, 176, 52)}
    wood = bark(pal, rng, (91, 59, 42))
    top = trunk(v, 13 if tone != "gold" else 14, 1.45, 0.8, wood, rng, lean=(0.8, 0.4))
    lc = outer_foliage(pal, rng, colors[tone])
    for k in range(5):
        a = k * math.tau / 5 + 0.3
        p = (top[0] + math.cos(a) * 4.5, top[1] + (k % 2), top[2] + math.sin(a) * 4.5)
        limb(v, (top[0], top[1] - 4, top[2]), p, 0.9, 0.45, wood)
        blob(v, p[0], p[1] + 1, p[2], 3.6, 3.3, 3.7, lc, rng, 0.18)
    blob(v, top[0], top[1] + 3.5, top[2], 4.0, 3.3, 4.0, lc, rng, 0.18)
    ground_trim(v)
    return v, pal


def bush_autumn(rng):
    v, pal = {}, Palette()
    for x, y, z, color in ((-2, 2.2, 0, (178, 57, 39)), (1, 2.6, -1, (221, 99, 35)), (2, 1.6, 2, (198, 132, 42))):
        blob(v, x, y, z, 2.6, 2.4, 2.7, outer_foliage(pal, rng, color), rng, 0.22)
    return v, pal


def hay_bale(rng):
    v, pal = {}, Palette()
    # A horizontal cylinder: concentric straw on the two circular ends.
    for x in range(-4, 5):
        for y in range(9):
            for z in range(-4, 5):
                r = math.hypot(y - 4, z)
                if r > 4.4:
                    continue
                if abs(x) == 4:
                    color = (157, 112, 46) if round(r) % 2 == 0 else (225, 184, 88)
                elif x in (-2, 2) and r > 3.3:
                    color = (113, 84, 49)
                else:
                    color = (205, 159, 64) if (x + y + z) % 3 else (232, 191, 94)
                v[(x, y, z)] = pal(color)
    return v, pal


def fine_leaf_pile(rng):
    v, pal = {}, Palette()
    colors = ((162, 52, 33), (214, 94, 30), (234, 162, 45), (126, 71, 38))
    for k in range(23):
        x, z = rng.randint(-3, 3), rng.randint(-3, 3)
        y = 1 if abs(x) + abs(z) < 3 else 0
        c = pal(rng.choice(colors))
        v[(x, y, z)] = c
        v[(x + 1, y, z)] = c
        if k % 3 == 0:
            v[(x, y + 1, z)] = pal((238, 174, 58))
    return v, pal


def fine_pumpkins(rng):
    v, pal = {}, Palette()
    for x, z, r in ((-2, 0, 1.7), (2, 1, 1.3), (1, -2, 1.1)):
        blob(v, x, 1, z, r, 1.5, r,
             lambda px, py, pz, d: pal((172, 75, 24) if (px + pz) % 2 else (233, 127, 29)), rng, 0.0)
        v[(x, 3, z)] = pal((93, 99, 45))
    return v, pal


def outer_shard(v, pal, base, h, r, color, lean=(0.0, 0.0), glow=True):
    """A broad faceted prism with a pointed cap, in design units."""
    bx, by, bz = (q * G for q in base)
    h, r = round(h * G), r * G
    for y in range(h):
        t = y / max(1, h - 1)
        radius = r * min(1.0, (1.0 - t) / 0.3)
        cx, cz = bx + lean[0] * G * t, bz + lean[1] * G * t
        for x in range(math.floor(cx - radius), math.ceil(cx + radius) + 1):
            for z in range(math.floor(cz - radius), math.ceil(cz + radius) + 1):
                if abs(x - cx) + abs(z - cz) <= radius + 0.25:
                    edge = abs(x - cx) < 0.6 or abs(z - cz) < 0.6
                    c = GLOW if glow and edge and t > 0.72 else pal(shade(color, 1.16 if x < cx else 0.72 if z > cz else 0.96))
                    v[(x, round(by) + y, z)] = c


def shard_pine(rng, snow=False):
    v, pal = {}, Palette()
    pal.colors[GLOW] = (188, 151, 255)
    wood = bark(pal, rng, (65, 63, 86))
    trunk(v, 22, 1.15, 0.45, wood, rng)
    lc = outer_foliage(pal, rng, (39, 81, 89))
    for k in range(5):
        y, r = 7 + k * 3, 6.5 - k * 1.1
        # Overlapping stepped whorls leave the slate trunk visible below.
        blob(v, 0, y, 0, r, 1.8, r, lc, rng, 0.12)
        for j in range(3):
            a = j * math.tau / 3 + k * 0.8
            x, z = math.cos(a) * r * 0.65, math.sin(a) * r * 0.65
            limb(v, (0, y - 1, 0), (x, y, z), 0.45, 0.25, wood)
    if snow:
        snow_cap(v, pal, rng, 0.73)
    # Violet crown and a few outward pointing crystal branch tips.
    outer_shard(v, pal, (0, 20, 0), 4.5, 1.0, (139, 99, 199))
    for a in (0.3, 2.4, 4.5):
        x, z = math.cos(a) * 4.6, math.sin(a) * 4.6
        outer_shard(v, pal, (x, 8, z), 2.8, 0.8, (137, 107, 204), (math.cos(a), math.sin(a)))
    ground_trim(v)
    return v, pal


def shatter_crystal(rng, fine=False):
    v, pal = {}, Palette()
    pal.colors[GLOW] = (174, 202, 255)
    if fine:
        shards = ((-2, 0, 3, 0.9), (1, 1, 4, 1.0), (2, -2, 2, 0.8))
    else:
        blob(v, 0, 0.5, 0, 6, 2, 5, pal((54, 52, 78)), rng, 0.1)
        shards = ((0, 0, 23, 3.2), (-4, 0, 15, 2.6), (4, 2, 12, 2.3), (1, -4, 17, 2.4), (-3, 4, 10, 2.0))
    for k, (x, z, h, r) in enumerate(shards):
        outer_shard(v, pal, (x, 0, z), h, r, (155, 110, 219) if k % 2 == 0 else (130, 195, 235),
                    (x * 0.45, z * 0.45))
    return v, pal


def shatter_spire(rng):
    v, pal = {}, Palette()
    pal.colors[GLOW] = (163, 164, 246)
    for y in range(24):
        r = 6 - y * 0.14
        cx = y // 10
        for x in range(-6, 9):
            for z in range(-6, 7):
                if abs(x - cx) + abs(z) > r + 1 or y > 19 + (x + 2 * z) % 5:
                    continue
                crack = (x - y // 4 == 0 and z <= 0) or (y == 10 + x // 3 and z < -1)
                if crack and (x + y + z) % 3:
                    continue
                v[(x, y, z)] = pal((37, 39, 59) if crack else (73, 75, 96) if x < cx else (51, 54, 74))
    # Deliberate clear air beneath the levitating broken cap.
    for y in range(28, 36):
        r = 3.5 * (1 - (y - 28) / 8)
        for x in range(-2, 7):
            for z in range(-4, 5):
                if abs(x - 2) + abs(z) <= r:
                    v[(x, y, z)] = GLOW if y == 28 and x == 2 else pal((82, 82, 109) if x < 2 else (48, 49, 72))
    return v, pal


def shatter_rock(rng):
    v, pal = {}, Palette()
    blob(v, 0, 2.5, 0, 7, 4, 5.5,
         lambda x, y, z, d: pal((82, 85, 105) if y > 4 else (51, 55, 75)), rng, 0.16)
    for x, y, z in list(v):
        if x == (y // 2 - z // 3) % 3 - 1 and ((x, y + 1, z) not in v or z < -2):
            del v[(x, y, z)]
    pal.colors[GLOW] = (172, 192, 255)
    outer_shard(v, pal, (2, 4, 0), 5, 1.4, (159, 115, 223), (1, 0))
    outer_shard(v, pal, (-3, 2, -2), 4, 1.2, (136, 197, 237), (-1, -1))
    return v, pal


def baobab(rng):
    v, pal = {}, Palette()
    wood = lambda x, y, z: pal(shade((151, 119, 91), 0.78 if (x + z) % 5 == 0 else 1.0 if y % 4 else 1.08))
    trunk(v, 14, 3.6, 2.0, wood, rng)
    lc = outer_foliage(pal, rng, (126, 137, 62))
    for k in range(5):
        a = k * math.tau / 5
        mid = (math.cos(a) * 4.0, 15.5, math.sin(a) * 4.0)
        tip = (math.cos(a) * 6.5, 18, math.sin(a) * 6.5)
        limb(v, (0, 10, 0), mid, 1.5, 1.0, wood)
        limb(v, mid, tip, 1.0, 0.5, wood)
        blob(v, *tip, 3.5, 1.6, 3.5, lc, rng, 0.18)
    blob(v, 0, 18.5, 0, 5, 1.8, 5, lc, rng, 0.18)
    ground_trim(v)
    return v, pal


def acacia_wide(rng):
    v, pal = {}, Palette()
    wood = bark(pal, rng, (105, 80, 57))
    top = trunk(v, 14, 1.25, 0.7, wood, rng, lean=(2.5, 0))
    lc = outer_foliage(pal, rng, (137, 143, 68))
    for k in range(6):
        a = k * math.tau / 6
        p = (top[0] + math.cos(a) * 7.5, 17 + k % 2, math.sin(a) * 6)
        limb(v, (top[0], 11, 0), p, 0.8, 0.4, wood)
        blob(v, *p, 4.8, 1.25, 4.0, lc, rng, 0.14)
    blob(v, top[0], 18, 0, 6, 1.4, 5, lc, rng, 0.16)
    ground_trim(v)
    return v, pal


def kopje(rng):
    v, pal = {}, Palette()
    for k, (x, y, z, rx, ry, rz) in enumerate(((-4, 3, 0, 5, 4, 5), (4, 3, 1, 5, 4, 4), (0, 3, -5, 5, 4, 4), (0, 8, 0, 5.5, 4, 4.5), (1, 12, 0, 3.5, 2.5, 3))):
        def granite(px, py, pz, d):
            return pal((183, 163, 139) if py > y + 1 else (137, 120, 104) if (px + py + pz) % 5 else (108, 101, 94))
        blob(v, x, y, z, rx, ry, rz, granite, rng, 0.09)
    ground_trim(v)
    return v, pal


def termite_mound(rng):
    v, pal = {}, Palette()
    clay = lambda x, y, z, d: pal((159, 78, 45) if (x + z) % 4 else (116, 57, 39) if y % 3 else (184, 101, 53))
    blob(v, 0, 2, 0, 5, 3.5, 4.5, clay, rng, 0.12)
    for x, z, h in ((0, 0, 17), (-2, 1, 11), (2, -1, 13), (1, 2, 9)):
        limb(v, (x, 1, z), (x * 0.8, h, z * 0.8), 2.3, 0.5,
             lambda px, py, pz: clay(px, py, pz, 0))
    for x, z, h in ((0, 0, 16), (-2, 1, 10), (2, -1, 12)):
        v[(x, h, z)] = pal((69, 39, 30))
    ground_trim(v)
    return v, pal


def bush_savanna(rng, pale=False):
    v, pal = {}, Palette()
    wood = pal((176, 174, 153) if pale else (118, 94, 54))
    lc = outer_foliage(pal, rng, (166, 180, 160) if pale else (122, 130, 63))
    for k in range(5):
        a = k * math.tau / 5
        p = (math.cos(a) * 2.8, 3, math.sin(a) * 2.8)
        limb(v, (0, 0, 0), p, 0.5, 0.25, wood)
        blob(v, *p, 2, 1.8, 2, lc, rng, 0.25)
    return v, pal


def fine_steppe_grass(rng):
    v, pal = {}, Palette()
    for k in range(13):
        x, z = rng.randint(-3, 3), rng.randint(-3, 3)
        h = rng.randint(2, 4)
        for y in range(h):
            v[(x + (y // 2 if k % 2 else -y // 2), y, z)] = pal((211, 174, 75) if y > 0 else (135, 132, 60))
        v[(x + ((h - 1) // 2 if k % 2 else -(h - 1) // 2), h - 1, z)] = pal((240, 207, 117))
    return v, pal


def pale_tree(rng):
    v, pal = {}, Palette()
    bone = lambda x, y, z: pal((232, 232, 218) if (x + z) % 4 else (180, 186, 179))
    top = trunk(v, 19, 1.5, 0.55, bone, rng, lean=(1.0, -1.5))
    for k in range(6):
        a = k * 2.4
        y = 8 + k * 1.5
        mid = (math.cos(a) * 4, y + 1.5, math.sin(a) * 4)
        tip = (math.cos(a) * 6, y + 5, math.sin(a) * 6)
        limb(v, (top[0] * y / 19, y, top[2] * y / 19), mid, 0.7, 0.45, bone)
        limb(v, mid, tip, 0.45, 0.2, bone)
        limb(v, mid, (mid[0] + math.cos(a + 1) * 2.8, mid[1] + 3, mid[2] + math.sin(a + 1) * 2.8), 0.35, 0.2, bone)
    ground_trim(v)
    return v, pal


def marble_column(rng, broken=False):
    v, pal = {}, Palette()
    def marble(x, y, z):
        return pal((216, 217, 208) if (x + 2 * z - y // 3) % 13 == 0 else (245, 240, 222) if z < 0 else (225, 225, 214))
    if broken:
        # Two separated horizontal drums, with jagged facing breaks.
        for x in range(-13, 13):
            if -1 <= x <= 1:
                continue
            for y in range(7):
                for z in range(-3, 4):
                    if (y - 3) ** 2 + z * z > 10 or (abs(x) < 4 and (y + z) % 3 == 0):
                        continue
                    v[(x, y, z + (1 if x > 0 else 0))] = marble(x, y, z)
        box(v, -16, -12, 0, 8, -4, 5, marble)
        box(v, 12, 15, 0, 8, -3, 6, marble)
        for x, z in ((0, 4), (3, -3), (-3, -4)):
            box(v, x, x + 2, 0, 2, z, z + 2, marble)
    else:
        box(v, -5, 6, 0, 2, -5, 6, marble)
        box(v, -4, 5, 2, 4, -4, 5, marble)
        for y in range(4, 23):
            for x in range(-3, 4):
                for z in range(-3, 4):
                    if x * x + z * z <= 10:
                        v[(x, y, z)] = pal((195, 201, 196)) if abs(x) == 1 and abs(z) == 3 else marble(x, y, z)
        box(v, -4, 5, 23, 25, -4, 5, marble)
        box(v, -5, 6, 25, 27, -5, 6, marble)
        for x in range(-4, 5):
            v[(x, 24, -5)] = pal((205, 184, 121))
    return v, pal


def marble_arch(rng):
    v, pal = {}, Palette()
    marble = lambda x, y, z: pal((243, 238, 222) if (x + z - y // 3) % 11 else (192, 198, 190))
    for cx in (-10, 10):
        box(v, cx - 4, cx + 5, 0, 2, -4, 5, marble)
        box(v, cx - 2, cx + 3, 2, 14 if cx < 0 else 12, -2, 3, marble)
        box(v, cx - 3, cx + 4, 12, 15, -3, 4, marble)
    for x in range(-12, 13):
        for y in range(14, 28):
            for z in range(-3, 4):
                r = math.hypot(x, y - 14)
                if 8 <= r <= 12.5 and not (x > 5 and y > 21):
                    v[(x, y, z)] = pal((201, 180, 123)) if z == -3 and r > 11.5 else marble(x, y, z)
    # Fallen voussoirs beneath the missing right shoulder.
    box(v, 4, 8, 0, 3, -5, -2, marble)
    box(v, 10, 13, 0, 2, 4, 7, marble)
    return v, pal


def fine_marble_rubble(rng):
    v, pal = {}, Palette()
    for x, z, w, h in ((-3, 0, 3, 2), (1, -2, 2, 3), (2, 2, 2, 2), (-2, -3, 2, 1)):
        box(v, x, x + w, 0, h, z, z + 2,
            lambda px, py, pz: pal((235, 230, 211) if (px + pz) % 3 else (187, 196, 183)))
    return v, pal


def fine_violet_candles(rng):
    v, pal = {}, Palette()
    pal.colors[GLOW] = (205, 148, 255)
    for x, z, h in ((-2, 0, 2), (1, -1, 3), (2, 2, 1)):
        v[(x, 0, z)] = pal((177, 155, 105))
        for y in range(1, h):
            v[(x, y, z)] = pal((124, 82, 166))
        v[(x, h, z)] = GLOW
        v[(x + 1, 0, z)] = pal((153, 115, 184))
    return v, pal


TREES.update({"moon_birch", "moon_birch_tall", "ember_maple", "amber_maple", "gold_oak",
              "shard_pine", "shard_pine_snow", "baobab", "acacia_wide", "pale_tree"})
FLORA.update({
    "moon_birch": moon_birch, "moon_birch_tall": lambda r: moon_birch(r, tall=True),
    "heather_bush": heather_bush, "standing_stone": standing_stone,
    "standing_trilithon": lambda r: standing_stone(r, trilithon=True), "fine_moonflowers": fine_moonflowers,
    "ember_maple": lambda r: harvest_tree(r, "red"), "amber_maple": lambda r: harvest_tree(r, "orange"),
    "gold_oak": lambda r: harvest_tree(r, "gold"), "bush_autumn": bush_autumn, "hay_bale": hay_bale,
    "fine_leaf_pile": fine_leaf_pile, "fine_pumpkins": fine_pumpkins,
    "shard_pine": shard_pine, "shard_pine_snow": lambda r: shard_pine(r, snow=True),
    "shatter_crystal": shatter_crystal, "shatter_spire": shatter_spire, "shatter_rock": shatter_rock,
    "fine_crystal_shards": lambda r: shatter_crystal(r, fine=True),
    "baobab": baobab, "acacia_wide": acacia_wide, "kopje": kopje, "termite_mound": termite_mound,
    "bush_savanna": bush_savanna, "fine_steppe_grass": fine_steppe_grass,
    "pale_tree": pale_tree, "marble_column": marble_column,
    "marble_column_broken": lambda r: marble_column(r, broken=True), "marble_arch": marble_arch,
    "pale_bush": lambda r: bush_savanna(r, pale=True), "fine_marble_rubble": fine_marble_rubble,
    "fine_violet_candles": fine_violet_candles,
})


# --- Buildings (0.125 m voxels) ------------------------------------------------------

def barn(rng, wall=(156, 52, 42), roof=(70, 64, 62)):
    v, pal = {}, Palette()
    W, D, H = 26, 36, 22  # half width, half depth (voxels), wall height
    trim = pal((236, 230, 214))
    stone_c = lambda x, y, z: pal(rng.choice([(120, 118, 112), (104, 102, 98), (136, 132, 124)]))
    box(v, -W, W + 1, 0, 4, -D, D + 1, stone_c)  # stone footing
    plank = lambda x, y, z: pal(shade(wall, 0.9 if x % 4 == 0 or z % 4 == 0 else rng.choice((0.97, 1.0, 1.03))))
    for y in range(4, H):
        for x in range(-W, W + 1):
            for z in (-D, D):
                v[(x, y, z)] = plank(x, y, z)
        for z in range(-D, D + 1):
            for x in (-W, W):
                v[(x, y, z)] = plank(x, y, z)
    # Gable ends and a pitched roof with an overhang.
    for y in range(H, H + W + 2):
        half = W + 2 - (y - H)
        for x in range(-half, half + 1):
            for z in (-D, D):
                if abs(x) < half - 1:
                    v[(x, y, z)] = plank(x, y, z)
        for z in range(-D - 3, D + 4):
            for x in (-half, half):
                v[(x, y, z)] = pal(shade(roof, 1.08 if (z // 3) % 2 else 0.94))
                v[(x, y + 1, z)] = pal(shade(roof, 1.0))
    # Big doors with white cross bracing on the front (-z), a hayloft door above.
    for x in range(-9, 10):
        for y in range(4, 20):
            edge = abs(x) == 9 or y == 19 or abs(x) == abs(y - 12) or x == 0
            v[(x, y, -D)] = trim if edge else pal(shade(wall, 0.8))
    for x in range(-4, 5):
        for y in range(24, 31):
            v[(x, y, -D)] = trim if abs(x) == 4 or y in (24, 30) else pal((60, 40, 30))
    for y in range(4, H):
        for c in ((-W, -D), (W, -D), (-W, D), (W, D)):
            v[(c[0], y, c[1])] = trim
    # Hay peeking from the loft.
    for x in range(-3, 4):
        v[(x, 25, -D - 1)] = pal((220, 190, 90))
    return v, pal, None


def shed(rng):
    v, pal = {}, Palette()
    W, D, H = 14, 12, 16
    wood = lambda x, y, z: pal(shade((128, 92, 58), 0.88 if x % 3 == 0 else rng.choice((0.96, 1.0, 1.06))))
    box(v, -W, W + 1, 0, 2, -D, D + 1, lambda x, y, z: pal((110, 106, 100)))
    for y in range(2, H):
        for x in range(-W, W + 1):
            for z in (-D, D):
                v[(x, y, z)] = wood(x, y, z)
        for z in range(-D, D + 1):
            for x in (-W, W):
                v[(x, y, z)] = wood(x, y, z)
    for y in range(H, H + 6):
        for x in range(-W - 2, W + 3):
            z0 = -D - 2 + (y - H) * 3
            for z in range(z0, z0 + 3):
                if z <= D + 2:
                    v[(x, y, z)] = pal((92, 110, 70) if (x + y) % 5 else (80, 96, 62))
        for x in range(-W - 2, W + 3):
            for z in range(-D - 2 + (y - H) * 3 + 3, D + 3):
                pass
    box(v, -W - 2, W + 3, H, H + 1, -D - 2, D + 3, lambda x, y, z: pal((92, 110, 70)))
    for x in range(-4, 5):
        for y in range(2, 13):
            v[(x, y, -D)] = pal((76, 52, 34)) if abs(x) < 4 and y < 12 else pal((150, 110, 70))
    glow = {}
    for y in range(9, 12):
        glow[(6, y, -D - 1)] = GLOW
    return v, pal, glow


def tent(rng, cloth):
    v, pal = {}, Palette()
    L, Wd, H = 18, 14, 16
    for z in range(-L, L + 1):
        for x in range(-Wd, Wd + 1):
            y = H - round(abs(x) * H / Wd)
            if y < 0:
                continue
            front = z == -L
            if front and abs(x) < Wd * 0.45 and y > 1:
                continue  # open flap
            v[(x, y, z)] = pal(shade(cloth, 0.86 if (z // 4) % 2 else 1.0))
            if z in (-L, L):
                for yy in range(0, y):
                    if not (front and abs(x) < Wd * 0.45):
                        v[(x, yy, z)] = pal(shade(cloth, 0.8))
    # Poles and pegs.
    for y in range(0, H + 3):
        v[(0, y, -L - 1)] = pal((96, 70, 44))
        v[(0, y, L + 1)] = pal((96, 70, 44))
    # The open flap folded back, a bedroll inside.
    for y in range(2, H - 2):
        for k in range(2):
            v[(-round(Wd * 0.45) - k, y, -L - 1 - k)] = pal(shade(cloth, 0.75))
    box(v, -4, 5, 0, 1, -L + 4, L - 4, lambda x, y, z: pal((150, 60, 50) if x < 0 else (120, 90, 60)))
    glow = {(3, 6, -L + 3): GLOW, (3, 7, -L + 3): GLOW}
    v[(3, 8, -L + 3)] = pal((60, 50, 40))
    return v, pal, glow


def windmill(rng):
    v, pal = {}, Palette()
    H = 72
    stone_c = lambda x, y, z: pal(rng.choice([(196, 190, 176), (180, 174, 160), (210, 204, 190)]))
    for y in range(H):
        r = 16 - y * 6 / H
        for x in range(-17, 18):
            for z in range(-17, 18):
                d = math.hypot(x, z)
                if r - 1.6 <= d <= r:
                    v[(x, y, z)] = stone_c(x, y, z)
    for y in range(H, H + 14):
        r = 12 - (y - H) * 0.9
        for x in range(-13, 14):
            for z in range(-13, 14):
                if math.hypot(x, z) <= r:
                    v[(x, y, z)] = pal((80, 52, 40) if (x + z) % 4 else (66, 44, 34))
    for x in range(-3, 4):
        for y in range(0, 12):
            v[(x, y, -16)] = pal((80, 56, 36))
    # Sails on the front.
    hub = (0, H + 2, -14)
    for k in range(4):
        a = k * math.tau / 4 + 0.35
        for r in range(2, 36):
            cx, cy = math.cos(a) * r, math.sin(a) * r
            v[(round(cx), round(hub[1] + cy), hub[2] - 2)] = pal((100, 74, 48))
            if r > 6:
                for w in range(1, 7):
                    px = cx - math.sin(a) * w
                    py = cy + math.cos(a) * w
                    v[(round(px), round(hub[1] + py), hub[2] - 2)] = pal((230, 224, 206) if (r + w) % 4 else (100, 74, 48))
    for y in range(20, 26):
        v[(0, y, -16)] = pal((60, 80, 110))
    glow = {(0, y, -17): GLOW for y in range(21, 25)}
    ground_trim(v)
    return v, pal, glow


# --- Haunted houses for the Deep Dark (0.125 m voxels, front = -z) ---------------------

GHOST_LIGHT = (120, 255, 160)


def _haunted_shell(rng, v, pal, W, D, H, wall, roof, lean, sag, holes):
    """Plank walls on a stone footing, a steep sagging gable roof with missing slates."""
    stone_c = lambda: pal(shade((56, 54, 60), rng.choice((0.8, 0.92, 1.05))))
    box(v, -W, W + 1, 0, 3, -D, D + 1, lambda x, y, z: stone_c())
    plank = lambda x, y, z: pal(shade(wall, 0.7 if x % 4 == 0 or z % 4 == 0 else rng.choice((0.85, 1.0, 1.12))))
    for y in range(3, H):
        for x in range(-W, W + 1):
            for z in (-D, D):
                if rng.random() > holes * (y / H):
                    v[(x, y, z)] = plank(x, y, z)
        for z in range(-D, D + 1):
            for x in (-W, W):
                if rng.random() > holes * (y / H):
                    v[(x, y, z)] = plank(x, y, z)
    post = pal((26, 22, 24))
    for y in range(3, H + 1):
        for c in ((-W, -D), (W, -D), (-W, D), (W, D)):
            v[(c[0], y, c[1])] = post
    for y in range(H, H + W + 3):
        half = W + 2 - (y - H)
        if half < 0:
            break
        for x in range(-half, half + 1):
            for z in (-D, D):
                if abs(x) < half - 1:
                    v[(x, y, z)] = plank(x, y, z)
        for z in range(-D - 3, D + 4):
            drop = round(sag * (1 - (z / (D + 3)) ** 2)) if half <= 2 else 0
            for x in (-half, half):
                if rng.random() < holes * 0.6 and abs(z) < D:
                    continue
                v[(x, y - drop, z)] = pal(shade(roof, 1.1 if (z // 3 + y) % 2 else 0.9))
    # Creeping black moss up the footing.
    for (x, y, z) in list(v):
        if y < 7 and rng.random() < 0.18 - y * 0.02:
            v[(x, y, z)] = pal((34, 46, 30))
    # Everything leans a little.
    shifted = {}
    for (x, y, z), c in v.items():
        shifted[(x + int(max(0, y - 3) * lean), y, z)] = c
    return shifted


def _window(v, glow, pal, x0, y0, z, w, h, lit, boarded=False, side=None):
    frame = pal((24, 20, 22))
    for x in range(x0, x0 + w):
        for y in range(y0, y0 + h):
            edge = x in (x0, x0 + w - 1) or y in (y0, y0 + h - 1)
            q = (x, y, z) if side is None else (side, y, x)
            if edge:
                v[q] = frame
            elif boarded and (y - y0 + x - x0) % 3 == 0:
                v[q] = pal((70, 58, 50))
            else:
                v.pop(q, None)
                if lit:
                    glow[q] = pal(GHOST_LIGHT)
                else:
                    v[q] = pal((8, 8, 10))


def haunted_cottage(rng):
    v, pal, glow = {}, Palette(), {}
    W, D, H = 20, 24, 20
    lean = 0.05
    v = _haunted_shell(rng, v, pal, W, D, H, (88, 78, 70), (52, 56, 68), lean, 3, 0.05)
    sh = lambda y: int(max(0, y - 3) * lean)
    # A crooked door, ajar: a sliver of green light.
    for y in range(3, 16):
        for x in range(-4, 5):
            q = (x + sh(y), y, -D)
            if abs(x) == 4 or y == 15:
                v[q] = pal((24, 20, 22))
            elif x == 3:
                v.pop(q, None)
                glow[q] = pal(GHOST_LIGHT)
            else:
                v[q] = pal((44, 34, 30))
    _window(v, glow, pal, -15 + sh(10), 8, -D, 6, 7, False, boarded=True)
    _window(v, glow, pal, 10 + sh(10), 8, -D, 6, 7, True)
    _window(v, glow, pal, -6 + sh(10), 8, 0, 6, 6, True, side=W + sh(10))
    # A leaning stone chimney.
    for y in range(H - 6, H + 18):
        for dx in range(2):
            for dz in range(3):
                v[(-W + 4 + dx + int(y * 0.08), y, 6 + dz)] = pal(shade((60, 58, 64), rng.choice((0.85, 1.0))))
    return v, pal, glow


def haunted_tall(rng):
    v, pal, glow = {}, Palette(), {}
    W, D, H = 16, 18, 34
    lean = -0.07
    v = _haunted_shell(rng, v, pal, W, D, H, (78, 76, 86), (46, 44, 58), lean, 4, 0.04)
    sh = lambda y: int(max(0, y - 3) * lean)
    # An overhanging upper floor on the front.
    for x in range(-W - 1, W + 2):
        v[(x + sh(19), 19, -D - 1)] = pal((26, 22, 24))
        for y in range(20, H):
            if (x + sh(y), y, -D - 1) not in v:
                v[(x + sh(y), y, -D - 1)] = pal(shade((78, 76, 86), 0.9 if x % 4 else 0.7))
    for y in range(3, 15):
        for x in range(-3, 4):
            v[(x + sh(y), y, -D)] = pal((24, 20, 22)) if abs(x) == 3 or y == 14 else pal((40, 30, 28))
    _window(v, glow, pal, -12 + sh(8), 6, -D, 5, 6, False, boarded=True)
    _window(v, glow, pal, 7 + sh(8), 6, -D, 5, 6, False)
    _window(v, glow, pal, -10 + sh(24), 22, -D - 1, 6, 8, True)
    _window(v, glow, pal, 4 + sh(24), 22, -D - 1, 6, 8, False, boarded=True)
    # A round attic window, glowing.
    for x in range(-3, 4):
        for y in range(H + 5, H + 12):
            d = math.hypot(x, y - (H + 8))
            q = (x + sh(y), y, -D)
            if d <= 3.4:
                if d > 2.4:
                    v[q] = pal((24, 20, 22))
                else:
                    v.pop(q, None)
                    glow[q] = pal(GHOST_LIGHT)
    return v, pal, glow


def haunted_chapel(rng):
    v, pal, glow = {}, Palette(), {}
    W, D, H = 15, 28, 26
    stone_c = lambda x, y, z: pal(shade((70, 70, 78), 0.78 if (y // 3 + x // 4 + z // 4) % 2 else rng.choice((0.92, 1.0, 1.08))))
    box(v, -W, W + 1, 0, 2, -D, D + 1, lambda x, y, z: pal((48, 46, 52)))
    for y in range(2, H):
        for x in range(-W, W + 1):
            for z in (-D, D):
                v[(x, y, z)] = stone_c(x, y, z)
        for z in range(-D, D + 1):
            for x in (-W, W):
                if not (z > D - 10 and y > H - 6 and rng.random() < 0.5):
                    v[(x, y, z)] = stone_c(x, y, z)
    # A broken roof: the back third has fallen in.
    for y in range(H, H + W + 2):
        half = W + 1 - (y - H)
        for x in range(-half, half + 1):
            if abs(x) < half - 1:
                v[(x, y, -D)] = stone_c(x, y, -D)
        for z in range(-D - 2, D - 8):
            for x in (-half, half):
                if rng.random() < 0.06:
                    continue
                v[(x, y, z)] = pal(shade((34, 34, 42), 1.1 if (z // 3) % 2 else 0.9))
    # Tall pointed windows glowing green down both sides.
    for z in range(-18, 18, 9):
        for side in (-W, W):
            for y in range(7, 21):
                for dz in range(-2, 3):
                    if y > 18 and abs(dz) > 20 - y:
                        continue
                    q = (side, y, z + dz)
                    if abs(dz) == 2 or y == 7:
                        v[q] = pal((30, 28, 34))
                    else:
                        v.pop(q, None)
                        glow[q] = pal(GHOST_LIGHT)
    # The bell tower over the door, with a pointed spire.
    T = 7
    for y in range(0, H + 22):
        for x in range(-T, T + 1):
            for z in range(-D - 2 * T, -D + 1):
                if abs(x) == T or z in (-D - 2 * T, -D):
                    v[(x, y, z)] = stone_c(x, y, z)
    for y in range(H + 12, H + 20):  # the belfry openings, a green bell inside
        for x in range(-T + 2, T - 1):
            for z in (-D - 2 * T, -D):
                v.pop((x, y, z), None)
    for y in range(H + 13, H + 18):
        for x in range(-2, 3):
            for z in range(-D - T - 2, -D - T + 3):
                if abs(x) + abs(z + D + T) <= (y - H - 12):
                    glow[(x, y, z)] = pal(GHOST_LIGHT)
    for y in range(H + 22, H + 40):
        half = max(0, round(T * (1 - (y - H - 22) / 18)))
        for x in range(-half, half + 1):
            for z in range(-D - T - half, -D - T + half + 1):
                if abs(x) == half or abs(z + D + T) == half:
                    v[(x, y, z)] = pal(shade((34, 34, 42), 1.0 if y % 2 else 0.85))
    # A pointed door at the tower's foot.
    for y in range(0, 18):
        for x in range(-4, 5):
            if y > 14 and abs(x) > 18 - y:
                continue
            q = (x, y, -D - 2 * T)
            v[q] = pal((24, 20, 22)) if abs(x) == 4 or y == 17 else pal((40, 30, 28))
    return v, pal, glow


BUILDINGS = {
    "barn_red": lambda r: barn(r), "barn_grey": lambda r: barn(r, (120, 112, 104), (60, 74, 84)), "shed": shed,
    "tent_canvas": lambda r: tent(r, (214, 200, 168)), "tent_green": lambda r: tent(r, (96, 128, 80)),
    "tent_red": lambda r: tent(r, (176, 76, 58)), "windmill": windmill,
    "haunted_cottage": haunted_cottage, "haunted_tall": haunted_tall, "haunted_chapel": haunted_chapel,
}


# --- .vox writing --------------------------------------------------------------------

def write_vox(path, vox, colors):
    """Writes vox centered on x/z (origin = base center); returns the frame
    (min corner in voxels, Godot axes) and size."""
    xs = [p[0] for p in vox]
    zs = [p[2] for p in vox]
    ys = [p[1] for p in vox]
    hx = max(-min(xs), max(xs) + 1)
    hz = max(-min(zs), max(zs) + 1)
    assert min(ys) >= 0, f"{path}: voxels below ground"
    sx, sy, sz = hx * 2, max(ys) + 1, hz * 2
    assert max(sx, sy, sz) <= 256, f"{path}: too big {sx}x{sy}x{sz}"

    def chunk(cid, content, children=b""):
        return cid + struct.pack("<ii", len(content), len(children)) + content + children

    # godot_voxel's loader maps file (a, b, c) to Godot (b, c, a): write (z, x, y).
    xyzi = struct.pack("<i", len(vox))
    for (x, y, z), c in vox.items():
        xyzi += struct.pack("<BBBB", z + hz, x + hx, y, c)
    rgba = b""
    for i in range(1, 257):
        r, g, b = colors.get(i, (0, 0, 0))
        rgba += struct.pack("<BBBB", r, g, b, 255)
    children = (chunk(b"SIZE", struct.pack("<iii", sz, sx, sy)) + chunk(b"XYZI", xyzi) + chunk(b"RGBA", rgba))
    with open(path, "wb") as f:
        f.write(b"VOX " + struct.pack("<i", 150) + chunk(b"MAIN", b"", children))
    return (-hx, 0, -hz), (sx, sy, sz)


def write_building(name, v, pal, glow):
    folder = os.path.join(ROOT, "props", "surface", name)
    os.makedirs(folder, exist_ok=True)
    # One frame for body and glow so they line up.
    allv = dict(v)
    if glow:
        allv.update(glow)
    xs = [p[0] for p in allv]
    zs = [p[2] for p in allv]
    hx = max(-min(xs), max(xs) + 1)
    hz = max(-min(zs), max(zs) + 1)
    corner_a = (-hx, 0, -hz)
    corner_b = (hx - 1, 0, hz - 1)
    for part, voxels in (("body", v), ("body_glow", glow)):
        if not voxels:
            continue
        vv = dict(voxels)
        # Pin both files to the same frame with invisible corners? .vox can't:
        # instead keep the same extents by padding with the frame corners.
        for c in (corner_a, corner_b):
            if c not in vv:
                vv[c] = None
        clean = {p: c for p, c in vv.items() if c is not None}
        frame_min, size = write_vox_framed(os.path.join(folder, part + ".vox"), clean, pal.colors, hx, hz,
                                           max(p[1] for p in allv) + 1)
    rig = {"voxel_size": 0.125, "parts": {"body": {"frame_min": [-hx, 0, -hz], "glow": bool(glow)}}, "limbs": {},
           "hand": [0, 0, 0], "waddle": 0}
    with open(os.path.join(folder, "rig.json"), "w") as f:
        json.dump(rig, f, indent=2)
    print(f"props/surface/{name}: {len(v)} voxels")


def write_vox_framed(path, vox, colors, hx, hz, sy):
    def chunk(cid, content, children=b""):
        return cid + struct.pack("<ii", len(content), len(children)) + content + children

    sx, sz = hx * 2, hz * 2
    xyzi = struct.pack("<i", len(vox))
    for (x, y, z), c in vox.items():
        xyzi += struct.pack("<BBBB", z + hz, x + hx, y, c)
    rgba = b""
    for i in range(1, 257):
        r, g, b = colors.get(i, (0, 0, 0))
        rgba += struct.pack("<BBBB", r, g, b, 255)
    children = (chunk(b"SIZE", struct.pack("<iii", sz, sx, sy)) + chunk(b"XYZI", xyzi) + chunk(b"RGBA", rgba))
    with open(path, "wb") as f:
        f.write(b"VOX " + struct.pack("<i", 150) + chunk(b"MAIN", b"", children))
    return (-hx, 0, -hz), (sx, sy, sz)


if __name__ == "__main__":
    out = os.path.join(ROOT, "obstacles", "surface")
    os.makedirs(out, exist_ok=True)
    for name, fn in FLORA.items():
        for variant in range(1):
            G = 1.75 if name in TREES else 1.0
            v, pal = fn(random.Random(name))
            frame, size = write_vox(os.path.join(out, name + ".vox"), v, pal.colors)
            print(f"obstacles/surface/{name}: {len(v)} voxels {size}")
    for name, fn in BUILDINGS.items():
        v, pal, glow = fn(random.Random(name))
        write_building(name, v, pal, glow)
