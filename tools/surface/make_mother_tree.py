#!/usr/bin/env python3
"""The Mother Tree as voxels (run after the baker; bake_surface.py calls it).

  python3 tools/surface/make_mother_tree.py      (SURFACE_OUT like the baker)

Reads <out>/surface.json (mother_tree: at, y, arches) and the baked heights,
and writes <out>/mother_tree/:
  tree.vox, tree_crown.vox, tree_glow.vox
                           the tree in 1 m voxels: silver-lilac bark with a few
                           glowing knots of amber sap; the crown of violet and
                           pink blossom (drawn softly self-lit); the glowing
                           flowers and sap
  tree_far.vox             the whole tree in 2 m voxels, for far away
  tree_far4.vox            and in 4 m voxels, from across the world
  arch_<i>.vox, arch_<i>_glow.vox   the root arches over the road, 0.5 m voxels
  tree.json                every model's frame (where voxel 0,0,0 sits, in
                           metres from its anchor) and capsules to collide with
MotherTree (scripts/world/mother_tree.gd) places them. Same shapes every run.
"""
import gzip
import json
import math
import os
import random
import struct

import numpy as np

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.environ.get("SURFACE_OUT", os.path.join(ROOT, "realm", "surface"))
FINE = 4
CANOPY_Y = 92.0

BARK = [(178, 166, 190), (162, 150, 176), (146, 134, 162), (196, 186, 206), (128, 118, 146)]
MOSS = [(104, 128, 82), (92, 118, 74)]
VEIN = [(255, 196, 92), (255, 222, 140), (255, 176, 70)]
DEEP = [(84, 44, 138), (98, 52, 156)]
MID = [(150, 94, 218), (166, 108, 228), (138, 84, 206)]
LIGHT = [(208, 164, 248), (222, 182, 252), (196, 150, 240)]
PINK = [(232, 150, 214), (244, 172, 226)]
BLOOM = [(255, 214, 246), (255, 236, 250)]


class Grid:
    """Voxels in a box: colour index per cell (0 empty), glow flag."""

    def __init__(self, lo, size, voxel):
        self.lo = np.array(lo, np.float64)  # metres of cell (0, 0, 0)'s corner
        self.v = voxel
        self.c = np.zeros(size, np.uint8)
        self.glow = np.zeros(size, bool)
        self.crown = np.zeros(size, bool)
        self.colors = {}
        self.index = {}

    def pal(self, rgb):
        if rgb not in self.index:
            i = 1 + len(self.index)
            assert i < 256
            self.index[rgb] = i
            self.colors[i] = rgb
        return self.index[rgb]

    def cells(self, lo, hi):
        """Index ranges and cell-centre coordinates (metres) of the box lo..hi."""
        a = np.maximum(np.floor((np.array(lo) - self.lo) / self.v).astype(int), 0)
        b = np.minimum(np.ceil((np.array(hi) - self.lo) / self.v).astype(int), self.c.shape)
        if (b <= a).any():
            return None
        xs = self.lo[0] + (np.arange(a[0], b[0]) + 0.5) * self.v
        ys = self.lo[1] + (np.arange(a[1], b[1]) + 0.5) * self.v
        zs = self.lo[2] + (np.arange(a[2], b[2]) + 0.5) * self.v
        X, Y, Z = np.meshgrid(xs, ys, zs, indexing="ij")
        return (slice(a[0], b[0]), slice(a[1], b[1]), slice(a[2], b[2])), X, Y, Z


def hash3(X, Y, Z, salt):
    n = (np.floor(X * 7.31).astype(np.int64) * 73856093) ^ (np.floor(Y * 7.31).astype(np.int64) * 19349663) \
        ^ (np.floor(Z * 7.31).astype(np.int64) * 83492791) ^ (salt * 2654435761)
    n = (n ^ (n >> 13)) * 1274126177
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def tube(g, pts, radii, veins=5, salt=0, moss=False):
    """Fills a tube along pts in bark, a rare glowing sap knot in its skin."""
    pts = [np.array(p, np.float64) for p in pts]
    along = 0.0
    normal = np.array([1.0, 0.0, 0.0])
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        seg = b - a
        ln = float(np.linalg.norm(seg)) or 1e-6
        t = seg / ln
        normal = normal - t * normal.dot(t)
        if np.linalg.norm(normal) < 0.3:
            normal = np.cross(t, [0, 1, 0] if abs(t[1]) < 0.9 else [1, 0, 0])
        normal /= np.linalg.norm(normal)
        bi = np.cross(t, normal)
        r = max(radii[i], radii[i + 1])
        box = g.cells(np.minimum(a, b) - r - 1, np.maximum(a, b) + r + 1)
        if box is None:
            along += ln
            continue
        sl, X, Y, Z = box
        P = np.stack([X - a[0], Y - a[1], Z - a[2]], -1)
        u = np.clip((P @ t) / ln, 0.0, 1.0)
        closest = P - u[..., None] * seg
        d = np.linalg.norm(closest, axis=-1)
        rad = radii[i] + (radii[i + 1] - radii[i]) * u
        ang = np.arctan2(closest @ bi, closest @ normal)
        s = along + u * ln
        crease = 1.0 + 0.07 * np.sin(ang * 5.0 + s * 0.05) + 0.04 * np.sin(ang * 11.0)
        inside = d <= rad * crease
        cell = g.c[sl]
        h = hash3(X, Y, Z, salt)
        shade = np.choose(np.clip((h * len(BARK)).astype(int), 0, len(BARK) - 1), [g.pal(c) for c in BARK])
        new = inside & (cell == 0)
        cell[new] = shade[new]
        # The wood is plain bark (the Mother's magic is drawn as spirit light, not in the wood);
        # only now and then a knot of amber sap glows in it, most often low down.
        skin = inside & (d > rad * crease - 1.3 * g.v)
        low = Y < 24.0
        vein = skin & (h > (0.994 if salt < 60 else 0.99)) & low
        cell[vein] = np.choose((h[vein] * 3).astype(int).clip(0, 2), [g.pal(c) for c in VEIN])
        g.glow[sl][vein] = True
        if moss:
            top = skin & (closest[..., 1] > rad * 0.55) & ~vein & (h > 0.55)
            cell[top] = g.pal(MOSS[0] if salt % 2 else MOSS[1])
        along += ln


def blob(g, center, axes, salt):
    """A mass of blossom: a lumpy shell of leaves, lighter on top, with flowers that glow."""
    c = np.array(center)
    ax = np.array(axes)
    box = g.cells(c - ax * 1.2, c + ax * 1.2)
    if box is None:
        return
    sl, X, Y, Z = box
    q = np.stack([(X - c[0]) / ax[0], (Y - c[1]) / ax[1], (Z - c[2]) / ax[2]], -1)
    dn = np.linalg.norm(q, axis=-1)
    lump = np.sin(X * 0.21 + Y * 0.13) * np.sin(Z * 0.19 - Y * 0.11) * 0.09 + np.sin(X * 0.6 + Z * 0.5) * 0.03
    edge = 1.0 + lump
    shell = 1.8 * g.v / float(ax.min())
    h = hash3(X, Y, Z, salt)
    inside = (dn <= edge) & (dn >= edge - shell) & ~((dn > edge - 0.5 * shell) & (h < 0.22))
    cell = g.c[sl]
    up = q[..., 1] / np.maximum(dn, 1e-3)
    k = up + (h - 0.5) * 0.5
    pick_deep = np.choose((h * 2).astype(int).clip(0, 1), [g.pal(x) for x in DEEP])
    pick_mid = np.choose((h * 3).astype(int).clip(0, 2), [g.pal(x) for x in MID])
    pick_light = np.choose((h * 3).astype(int).clip(0, 2), [g.pal(x) for x in LIGHT])
    pick_pink = np.choose((h * 2).astype(int).clip(0, 1), [g.pal(x) for x in PINK])
    col = np.where(k < -0.25, pick_deep, np.where(k < 0.3, pick_mid, pick_light))
    h2 = hash3(X + 3.1, Y, Z, salt + 7)
    col = np.where(h2 > 0.88, pick_pink, col)
    flower = inside & (h2 > 0.972)
    col = np.where(flower, np.choose((h * 2).astype(int).clip(0, 1), [g.pal(x) for x in BLOOM]), col)
    new = inside & (cell == 0)
    cell[new] = col[new]
    g.glow[sl][new & flower] = True
    g.crown[sl][new & ~flower] = True


def bezier(a, b, c, d, steps):
    a, b, c, d = map(np.array, (a, b, c, d))
    return [a * (1 - t) ** 3 + b * 3 * (1 - t) ** 2 * t + c * 3 * (1 - t) * t * t + d * t ** 3
            for t in np.linspace(0, 1, steps + 1)]


def write_vox(path, g, part):
    """g's voxels of one part ("wood": not glowing, not crown; "crown"; "glow"; "all")
    in godot_voxel's axis order (file (z, x, y))."""
    solid = g.c != 0
    sel = {"wood": solid & ~g.glow & ~g.crown, "crown": solid & g.crown & ~g.glow, "glow": solid & g.glow, "all": solid}[part]
    idx = np.argwhere(sel)
    sx, sy, sz = g.c.shape
    assert max(sx, sy, sz) <= 256, path

    def chunk(cid, content, children=b""):
        return cid + struct.pack("<ii", len(content), len(children)) + content + children

    vals = g.c[sel]
    xyzi = struct.pack("<i", len(idx)) + b"".join(struct.pack("<BBBB", z, x, y, c) for (x, y, z), c in zip(idx.tolist(), vals.tolist()))
    rgba = b"".join(struct.pack("<BBBB", *g.colors.get(i, (0, 0, 0)), 255) for i in range(1, 257))
    children = chunk(b"SIZE", struct.pack("<iii", sz, sx, sy)) + chunk(b"XYZI", xyzi) + chunk(b"RGBA", rgba)
    with open(path, "wb") as f:
        f.write(b"VOX " + struct.pack("<i", 150) + chunk(b"MAIN", b"", children))
    return int(len(idx))


def downsample(g, k):
    sx, sy, sz = (np.array(g.c.shape) + k - 1) // k
    f = Grid(g.lo, (sx, sy, sz), g.v * k)
    f.colors, f.index = g.colors, g.index
    pad = np.zeros((sx * k, sy * k, sz * k), np.uint8)
    pad[:g.c.shape[0], :g.c.shape[1], :g.c.shape[2]] = g.c
    blocks = pad.reshape(sx, k, sy, k, sz, k).transpose(0, 2, 4, 1, 3, 5).reshape(sx, sy, sz, k ** 3)
    f.c = blocks.max(axis=-1)  # any solid voxel makes the coarse one (its brightest colour index)
    for field in ("crown", "glow"):
        mask = np.zeros(pad.shape, bool)
        mask[:g.c.shape[0], :g.c.shape[1], :g.c.shape[2]] = getattr(g, field)
        cells = mask.reshape(sx, k, sy, k, sz, k).transpose(0, 2, 4, 1, 3, 5).reshape(sx, sy, sz, k ** 3)
        # A rare blossom must not turn a whole coarse canopy block into a lamp.
        setattr(f, field, cells.mean(axis=-1) > (0.25 if field == "glow" else 0.0))
    return f


def main():
    with open(os.path.join(OUT, "surface.json")) as fh:
        data = json.load(fh)
    info = data.get("mother_tree")
    if not info:
        print("no mother_tree in", OUT)
        return
    n = data["size"]
    half = data["half"]
    with gzip.open(os.path.join(OUT, "height.bin.gz"), "rb") as fh:
        hmap = np.frombuffer(fh.read(), "<u2").reshape(n, n)
    tx, tz = info["at"]
    ty = info["y"]

    def ground(x, z):
        """Ground height (m) at world x, z."""
        i = int(np.clip(round(z + half - 0.5), 0, n - 1))
        j = int(np.clip(round(x + half - 0.5), 0, n - 1))
        return hmap[i, j] / FINE

    rng = random.Random(90817)
    roots_out = []
    dest = os.path.join(OUT, "mother_tree")
    os.makedirs(dest, exist_ok=True)
    frames = {}
    capsules = []

    # --- The tree (local metres from its foot) ---
    g = Grid((-112.0, -8.0, -112.0), (224, 146, 224), 1.0)
    trunk = []
    radii = []
    for i in range(28):
        y = -3.0 + i * 2.0
        trunk.append((math.sin(y * 0.05) * 2.2, y, math.cos(y * 0.037) * 1.4 - 1.4))
        radii.append(10.0 + 9.0 * math.exp(-max(y, 0.0) / 6.0) + 1.8 * math.exp(-((y - 46.0) / 6.0) ** 2))
    tube(g, trunk, radii, veins=7, salt=1)
    capsules.append([tx, ty - 2, tz, tx, ty + 40, tz, 11.0])
    top = np.array(trunk[-4])
    for k in range(6):
        a = k * math.tau / 6 + rng.uniform(-0.25, 0.25)
        d = np.array([math.cos(a), 0.0, math.sin(a)])
        reach = rng.uniform(46.0, 62.0)
        start = top + d * 3.0 + np.array([0, rng.uniform(-6.0, 2.0), 0])
        end = d * reach + np.array([0, CANOPY_Y + rng.uniform(-4.0, 6.0), 0])
        pts = bezier(start, start + d * 12 + [0, 16, 0], start + d * reach * 0.6 + [0, 34, 0], end, 22)
        tube(g, pts, [5.6 + (1.4 - 5.6) * (i / 22) ** 0.8 for i in range(23)], veins=5, salt=10 + k)
        for side in (-1, 1):
            frm = pts[14]
            ra = side * rng.uniform(0.5, 0.8)
            bd = np.array([d[0] * math.cos(ra) - d[2] * math.sin(ra), 0, d[0] * math.sin(ra) + d[2] * math.cos(ra)])
            bend = frm + bd * rng.uniform(22, 30) + [0, rng.uniform(2, 10), 0]
            sub = bezier(frm, frm + bd * 8 + [0, 7, 0], bend - bd * 6 + [0, 4, 0], bend, 12)
            tube(g, sub, [2.3 + (0.6 - 2.3) * (i / 12) ** 0.8 for i in range(13)], veins=3, salt=30 + k * 2 + (side > 0))
    for k in range(11):
        a = k * math.tau / 11 + rng.uniform(-0.15, 0.15)
        length = rng.uniform(34.0, 62.0)
        bend = rng.uniform(-0.35, 0.35)
        pts, rr = [], []
        for i in range(26):
            t = 1.0 - i / 25.0
            aa = a + bend * t * t
            flat = np.array([math.cos(aa), 0, math.sin(aa)]) * (11.0 + t * length)
            r = 5.4 + (0.6 - 5.4) * t ** 0.75
            gy = ground(tx + flat[0], tz + flat[2]) - ty
            s = min(max(t / 0.35, 0.0), 1.0)
            s = s * s * (3 - 2 * s)
            y = 7.0 + (gy + r * 0.45 - 7.0) * s
            pts.append((flat[0], y, flat[2]))
            rr.append(r)
        tube(g, pts, rr, veins=4, salt=60 + k, moss=True)
        # Each root's crest from its tip to the trunk (local metres), for the spirit light.
        roots_out.append([[round(p[0], 2), round(p[1] + r_ * 0.9, 2), round(p[2], 2)] for p, r_ in list(zip(pts, rr))[::3]])
        for i in range(0, 20, 4):
            p, q = pts[i], pts[i + 4]
            capsules.append([tx + p[0], ty + p[1], tz + p[2], tx + q[0], ty + q[1], tz + q[2], rr[i] * 0.9])
    for i in range(58):
        ring = math.sqrt(rng.random()) * 78.0
        a = rng.random() * math.tau
        y = CANOPY_Y + 16.0 * (1.0 - (ring / 78.0) ** 2) + rng.uniform(-5.0, 7.0)
        r = (24.0 + (14.0 - 24.0) * ring / 78.0) * rng.uniform(0.8, 1.15)
        axes = (r * rng.uniform(1.0, 1.35), r * rng.uniform(0.6, 0.8), r * rng.uniform(1.0, 1.35))
        rng.random()
        blob(g, (math.cos(a) * ring, y, math.sin(a) * ring), axes, 100 + i)
    base = write_vox(os.path.join(dest, "tree.vox"), g, "wood")
    base += write_vox(os.path.join(dest, "tree_crown.vox"), g, "crown")
    glow = write_vox(os.path.join(dest, "tree_glow.vox"), g, "glow")
    far = downsample(g, 2)
    for part, suffix in (("wood", ""), ("crown", "_crown"), ("glow", "_glow")):
        write_vox(os.path.join(dest, "tree_far%s.vox" % suffix), far, part)
    farther = downsample(g, 4)
    for part, suffix in (("wood", ""), ("crown", "_crown"), ("glow", "_glow")):
        write_vox(os.path.join(dest, "tree_far4%s.vox" % suffix), farther, part)
    frames["tree_far4"] = {"lo": farther.lo.tolist(), "voxel": farther.v}
    frames["tree"] = {"lo": g.lo.tolist(), "voxel": g.v}
    frames["tree_far"] = {"lo": far.lo.tolist(), "voxel": far.v}
    print("tree: %d voxels, %d glowing, %d colours" % (base, glow, len(g.colors)))

    # --- Root arches over the road (local metres from each arch's anchor) ---
    arches = []
    for k, arch in enumerate(info.get("arches", [])):
        ax, az = arch["at"]
        ay = arch["y"]
        yaw = arch["yaw"]
        across = np.array([math.cos(yaw), 0.0, -math.sin(yaw)])
        along_road = np.array([math.sin(yaw), 0.0, math.cos(yaw)])
        half_span = arch["span"] * 0.5 + 2.0
        a = Grid((-18.0, -10.0, -18.0), (72, 52, 72), 0.5)
        for strand in range(2):
            lift = 10.0 if strand == 0 else 8.2
            shift = along_road * (0.0 if strand == 0 else 1.6)
            pts, rr = [], []
            for i in range(25):
                t = i / 24.0
                flat = across * (-half_span - 4.0 + (2 * half_span + 8.0) * t) + shift + np.array([math.sin(t * 7.0) * 0.4, 0, 0])
                foot = min(ground(ax + flat[0], az + flat[2]) - ay, 0.0) - 0.8
                arc = math.sin(min(max((t - 0.08) / 0.84, 0.0), 1.0) * math.pi)
                pts.append((flat[0], foot + (lift - foot) * arc, flat[2]))
                rr.append((2.0 + (1.15 - 2.0) * math.sin(t * math.pi)) * (1.0 if strand == 0 else 0.6))
            tube(a, pts, rr, veins=3, salt=200 + k * 2 + strand, moss=True)
            for i in (0, 24):
                p = pts[i]
                capsules.append([ax + p[0], ay + p[1] - 2.0, az + p[2], ax + p[0], ay + p[1] + 2.0, az + p[2], rr[i]])
        write_vox(os.path.join(dest, "arch_%d.vox" % k), a, "wood")
        write_vox(os.path.join(dest, "arch_%d_glow.vox" % k), a, "glow")
        arches.append({"lo": a.lo.tolist(), "voxel": a.v, "at": [ax, ay, az]})
    frames["arches"] = arches
    with open(os.path.join(dest, "tree.json"), "w") as fh:
        json.dump({"frames": frames, "capsules": [[round(v, 2) for v in c] for c in capsules], "roots": roots_out,
                   "trunk": [[round(p[0], 2), round(p[1], 2), round(p[2], 2), round(r, 2)] for p, r in zip(trunk, radii)]}, fh)
    print("wrote", dest)


if __name__ == "__main__":
    main()
