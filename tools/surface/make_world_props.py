#!/usr/bin/env python3
"""Voxel models for the built world's furniture (WorldProps), 1/16 m voxels.

Run:  python3 tools/surface/make_world_props.py

Writes props/world/<name>.vox and <name>_glow.vox (the glowing voxels, drawn
with VoxModel.glow_material) and props/world/world_props.json (each model's
frame: where voxel 0,0,0 sits in metres from the model's origin, which is on
the ground at the foot of its post; models reach FOOTING m below ground so
they never float on a slope). +Z is the side a lamp's arm reaches out to.
  lamppost         stone plinth, iron post with bronze rings, a scrolled
                   bracket and a hanging lantern with glowing panes (warm)
  lamppost_cool    the same with cool magic light
  lamppost_double  two arms and two lanterns, for plazas and wide streets
  lantern          the hanging lantern alone (archways, walls)
"""
import json
import math
import os
import struct

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "props", "world")
V = 1.0 / 16.0
FOOT = 16  # voxels below ground (1 m)

STONE = [(128, 126, 120), (114, 112, 106), (142, 140, 134), (100, 98, 94)]
MOSS = [(92, 118, 70), (104, 132, 78)]
IRON = [(44, 44, 50), (54, 54, 60), (36, 36, 42)]
BRONZE = [(168, 118, 58), (188, 138, 72), (138, 94, 46)]
WARM = [(255, 204, 116), (255, 222, 156)]
COOL = [(150, 170, 255), (186, 160, 255)]
CANDLE = (255, 244, 210)
WOOD = [(106, 69, 42), (119, 79, 47), (131, 88, 52)]
OAK = [(160, 115, 66), (173, 127, 76), (147, 101, 57)]
PAPER = [(220, 199, 144), (232, 214, 162)]
TEAL = [(48, 108, 116), (60, 127, 132)]


def h(x, y, z, salt=0):
    n = (x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (salt * 2654435761)
    n = (n ^ (n >> 13)) * 1274126177
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


class Model:
    def __init__(self):
        self.base = {}
        self.glow = {}

    def put(self, x, y, z, rgb, glow=False):
        (self.glow if glow else self.base)[(x, y, z)] = rgb
        (self.base if glow else self.glow).pop((x, y, z), None)

    def box(self, x0, x1, y0, y1, z0, z1, palette, salt=0, glow=False):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                for z in range(z0, z1 + 1):
                    self.put(x, y, z, palette[int(h(x, y, z, salt) * len(palette)) % len(palette)], glow)


def lantern(m, cx, y0, cz, light):
    """A hanging lantern whose bottom is at y0, centred on cx, cz (8 x 16 voxels)."""
    x0, x1, z0, z1 = cx - 4, cx + 3, cz - 4, cz + 3
    m.box(x0 + 3, x1 - 3, y0 - 1, y0 - 1, z0 + 3, z1 - 3, BRONZE, 5)          # drip
    m.box(x0, x1, y0, y0 + 1, z0, z1, BRONZE, 6)                           # bottom plate
    for x in (x0, x1):
        for z in (z0, z1):
            m.box(x, x, y0 + 2, y0 + 11, z, z, BRONZE, 7)                  # corner posts
    for y in range(y0 + 2, y0 + 12):                                       # glass panes
        for x in range(x0 + 1, x1):
            for z in (z0, z1):
                m.put(x, y, z, light[int(h(x, y, z, 8) * 2)], True)
        for z in range(z0 + 1, z1):
            for x in (x0, x1):
                m.put(x, y, z, light[int(h(x, y, z, 9) * 2)], True)
    m.box(cx - 1, cx, y0 + 4, y0 + 7, cz - 1, cz, [CANDLE], 0, True)        # the flame inside
    m.box(x0, x1, y0 + 12, y0 + 12, z0, z1, BRONZE, 10)                     # top plate
    m.box(x0 - 1, x1 + 1, y0 + 13, y0 + 13, z0 - 1, z1 + 1, BRONZE, 11)     # roof, stepped
    m.box(x0 + 1, x1 - 1, y0 + 14, y0 + 14, z0 + 1, z1 - 1, BRONZE, 12)
    m.box(x0 + 3, x1 - 3, y0 + 15, y0 + 16, z0 + 3, z1 - 3, BRONZE, 13)
    m.box(cx - 1, cx, y0 + 17, y0 + 17, cz - 1, cz, IRON, 14)               # ring on top


def lamppost(light, arms=(1,)):
    m = Model()
    g = FOOT
    # The plinth: carved stone sunk a metre into the ground, bevelled on top, mossy low down.
    m.box(-6, 5, 0, g + 8, -6, 5, STONE, 1)
    m.box(-5, 4, g + 9, g + 9, -5, 4, STONE, 2)
    for x in range(-6, 6):
        for z in range(-6, 6):
            if x in (-6, 5) or z in (-6, 5):
                m.put(x, g + 4, z, (88, 86, 82))                           # carved band
                if h(x, g + 1, z, 3) < 0.35:
                    m.put(x, g + 1, z, MOSS[int(h(x, g, z, 4) * 2)])
    # The post: a bronze collar, iron shaft with bronze rings, a capital and finial.
    top = g + 9 + 70
    m.box(-3, 2, g + 10, g + 12, -3, 2, BRONZE, 20)
    m.box(-2, 1, g + 13, top, -2, 1, IRON, 21)
    for ry in (g + 26, g + 46, g + 64):
        m.box(-3, 2, ry, ry, -3, 2, BRONZE, 22)
    m.box(-3, 2, top + 1, top + 3, -3, 2, IRON, 23)
    m.box(-1, 0, top + 4, top + 6, -1, 0, BRONZE, 24)
    m.box(-2, 1, top + 7, top + 9, -2, 1, BRONZE, 25)
    arm_y = top - 4
    lanterns = []
    for side in arms:
        # The arm out over the road, a brace with a scroll under it, a chain and the lantern.
        for k in range(2, 19):
            m.box(-1, 0, arm_y, arm_y + 1, side * k, side * k, IRON, 26)
        m.box(-1, 0, arm_y + 2, arm_y + 2, side * 18, side * 18, BRONZE, 27)
        for k in range(0, 11):
            m.box(-1, 0, arm_y - 10 + k, arm_y - 10 + k, side * (2 + k), side * (2 + k), IRON, 28)
        cz, cy, r = side * 7, arm_y - 4, 2.6
        for a in range(0, 360, 12):
            zz = int(round(cz + math.cos(math.radians(a)) * r))
            yy = int(round(cy + math.sin(math.radians(a)) * r))
            m.box(-1, 0, yy, yy, zz, zz, IRON, 29)
        hz = side * 16
        for y in range(arm_y - 3, arm_y):
            m.put(-1 if y % 2 else 0, y, hz, IRON[0])
        lantern(m, 0, arm_y - 3 - 18, hz, light)
        lanterns.append([0.0, (arm_y - 3 - 18 + 7) * V - FOOT * V, (hz + 0.0) * V])
    return m, lanterns


def table(m, width=48, depth=26):
    x0, x1 = -width // 2, width // 2 - 1
    z0, z1 = -depth // 2, depth // 2 - 1
    for x in (x0 + 2, x1 - 4):
        for z in (z0 + 2, z1 - 4):
            m.box(x, x + 2, FOOT, FOOT + 17, z, z + 2, WOOD)
            m.box(x - 1, x + 3, FOOT + 2, FOOT + 2, z - 1, z + 3, IRON)
    m.box(x0 + 2, x1 - 2, FOOT + 5, FOOT + 6, -1, 1, WOOD)
    for z in range(z0, z1 + 1):
        m.box(x0, x1, FOOT + 18, FOOT + 20, z, z, [OAK[(z - z0) // 5 % 3]])
    for x in (x0 + 2, x1 - 2):
        for z in (z0 + 2, z1 - 2):
            m.put(x, FOOT + 21, z, IRON[0])


def map_table():
    m = Model()
    table(m)
    y = FOOT + 21
    m.box(-15, 14, y, y, -9, 8, PAPER)
    # A hand-drawn lake, four paths and contour marks on parchment.
    for x in range(-13, 13):
        z = round(math.sin(x * 0.3) * 3)
        m.put(x, y, z, TEAL[1])
        if x % 4 == 0:
            m.put(x, y, z + 4, (143, 125, 86))
    for z in range(-7, 8):
        m.put(round(math.cos(z * 0.4) * 3), y, z, (138, 82, 53))
    for x in (-16, 15):
        m.box(x, x + 1, y, y + 1, -10, 9, PAPER)
    # Bronze compass, rolled charts, ink bottle and a feather quill.
    m.box(18, 21, y, y + 1, -7, -4, BRONZE)
    m.put(19, y + 2, -6, TEAL[0])
    m.box(-21, -19, y, y + 2, -8, 8, PAPER)
    m.box(-22, -18, y + 1, y + 1, -1, 0, BRONZE)
    m.box(18, 20, y, y + 3, 5, 7, IRON)
    for k in range(7):
        m.put(19 + k // 3, y + 4 + k, 6, PAPER[1])
    return m


def supply_stack():
    m = Model()
    def crate(cx, cz, bottom, size):
        r = size // 2
        for x in range(cx - r, cx + r):
            m.box(x, x, bottom, bottom + size - 1, cz - r, cz + r - 1, [WOOD[(x - cx) // 4 % 3]])
        for y in (bottom + 1, bottom + size - 3):
            m.box(cx - r - 1, cx + r, y, y + 1, cz - r - 1, cz + r, OAK)
        for k in range(size):
            for z in (cz - r - 1, cz + r):
                m.put(cx - r + k, bottom + k, z, OAK[0])
    crate(-11, 0, FOOT, 22)
    crate(10, -5, FOOT, 18)
    crate(-10, 0, FOOT + 22, 16)
    # A round iron-bound water barrel beside the shipping crates.
    for y in range(25):
        radius = 7 + round(math.sin(math.pi * y / 24) * 2)
        for x in range(-radius, radius + 1):
            for z in range(-radius, radius + 1):
                if x * x + z * z <= radius * radius:
                    pal = IRON if y in (3, 4, 19, 20) else OAK
                    m.put(x + 14, FOOT + y, z + 16, pal[x % 3])
    return m


def tea_table():
    m = Model()
    table(m, 36, 22)
    y = FOOT + 21
    m.box(-15, 14, y, y, -7, 6, TEAL)
    # Iron kettle with a bronze lid and handle.
    m.box(-7, 0, y + 1, y + 6, -3, 4, IRON)
    m.box(-6, -1, y + 7, y + 7, -2, 3, BRONZE)
    m.box(-4, -3, y + 8, y + 9, 0, 1, IRON)
    m.box(-11, -7, y + 5, y + 6, 0, 1, IRON)
    for yy in range(y + 4, y + 10):
        m.put(3, yy, 0, BRONZE[0])
    m.box(0, 3, y + 9, y + 9, 0, 0, BRONZE)
    for x, z in ((8, -3), (10, 4), (-11, 4)):
        m.box(x - 1, x + 1, y + 1, y + 3, z - 1, z + 1, PAPER)
        m.put(x, y + 4, z, (83, 55, 37))
    m.box(5, 12, y + 1, y + 1, -7, -6, BRONZE)
    return m


def workshop():
    m = Model()
    table(m, 44, 24)
    for x in (-20, 18):
        m.box(x, x + 1, FOOT + 19, FOOT + 43, -13, -12, WOOD)
    m.box(-20, 19, FOOT + 29, FOOT + 43, -13, -12, OAK)
    for x in (-13, -3, 8):
        m.box(x, x + 1, FOOT + 26, FOOT + 36, -11, -10, WOOD)
        m.box(x - 2, x + 3, FOOT + 35, FOOT + 38, -11, -10, IRON)
    # A saw, brass fittings and neatly stacked repair planks.
    m.box(-15, 3, FOOT + 21, FOOT + 21, -4, -1, IRON)
    m.box(-19, -15, FOOT + 21, FOOT + 23, -5, 0, WOOD)
    for y in (FOOT + 21, FOOT + 23, FOOT + 25):
        m.box(6, 19, y, y + 1, -2, 7, OAK)
    m.box(-11, -7, FOOT + 21, FOOT + 23, 5, 8, BRONZE)
    return m


def write(name, m, extra=None):
    allv = list(m.base) + list(m.glow)
    xs = [p[0] for p in allv]
    ys = [p[1] for p in allv]
    zs = [p[2] for p in allv]
    lo = (min(xs), min(ys), min(zs))
    size = (max(xs) - lo[0] + 1, max(ys) - lo[1] + 1, max(zs) - lo[2] + 1)
    assert max(size) <= 256, (name, size)
    for suffix, vox in (("", m.base), ("_glow", m.glow)):
        if not vox:
            continue
        colors = {}
        index = {}
        for rgb in vox.values():
            if rgb not in index:
                index[rgb] = len(index) + 1
                colors[index[rgb]] = rgb
        assert len(index) < 256

        def chunk(cid, content, children=b""):
            return cid + struct.pack("<ii", len(content), len(children)) + content + children

        # godot_voxel's loader maps file (a, b, c) to Godot (b, c, a): write (z, x, y).
        xyzi = struct.pack("<i", len(vox)) + b"".join(
            struct.pack("<BBBB", z - lo[2], x - lo[0], y - lo[1], index[c]) for (x, y, z), c in vox.items())
        rgba = b"".join(struct.pack("<BBBB", *colors.get(i, (0, 0, 0)), 255) for i in range(1, 257))
        children = chunk(b"SIZE", struct.pack("<iii", size[2], size[0], size[1])) + chunk(b"XYZI", xyzi) + chunk(b"RGBA", rgba)
        with open(os.path.join(OUT, name + suffix + ".vox"), "wb") as f:
            f.write(b"VOX " + struct.pack("<i", 150) + chunk(b"MAIN", b"", children))
    frame = {"lo": [lo[0] * V, (lo[1] - FOOT) * V, lo[2] * V], "voxel": V, "has_glow": bool(m.glow)}
    if extra:
        frame.update(extra)
    return frame


def main():
    os.makedirs(OUT, exist_ok=True)
    frames = {}
    for name, light, arms in (("lamppost", WARM, (1,)), ("lamppost_cool", COOL, (1,)), ("lamppost_double", WARM, (1, -1))):
        m, lights = lamppost(light, arms)
        frames[name] = write(name, m, {"lights": lights})
    m = Model()
    lantern(m, 0, FOOT, 0, WARM)
    m.box(-1, 0, FOOT + 18, FOOT + 21, -1, 0, IRON, 40)
    frames["lantern"] = write("lantern", m, {"lights": [[0.0, 7 * V, 0.0]]})
    for name, builder, center, size in (
            ("cave_map", map_table, [0, 0.65, 0], [3, 1.3, 1.65]),
            ("cave_supplies", supply_stack, [0, 1.2, 0.3], [3, 2.4, 2.6]),
            ("cave_tea", tea_table, [0, 0.65, 0], [2.25, 1.3, 1.4]),
            ("cave_workshop", workshop, [0, 1.35, 0], [2.8, 2.7, 1.6])):
        frames[name] = write(name, builder(), {"collision_center": center, "collision_size": size})
    with open(os.path.join(OUT, "world_props.json"), "w") as f:
        json.dump(frames, f, indent=1)
    print("wrote", ", ".join(frames))


if __name__ == "__main__":
    main()
