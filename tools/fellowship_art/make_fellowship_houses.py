#!/usr/bin/env python3
"""Five walk-in fellowship houses (tiers 1-5), common-frame cosmetic parts and measured layouts.

Remade 2026-12-18 to be simple and clean. Every rule below keeps a piece from
looking generated or floating:
- walls are three voxels thick (plaster, core, wallpaper) inside a straight
  timber frame: corner posts, a sill beam, a top plate, a storey beam and posts
  between the openings. No diagonal braces.
- the gable roof starts exactly on the wall plate and never climbs more than one
  voxel per column, so it is closed everywhere; the gable ends and the eaves are
  walled up to it.
- every window is a framed pane set into the wall, with a sill and a flower box
  under it. Windows sit in a row per storey (upper ones only on two storey
  houses, each above one below); no dormers, gable or bay windows.
- decorations hang on something: door lanterns from wall brackets, banners
  from poles in the wall, vines on the wall, the chimney rises from the hearth
  through the roof, towers stand on the ground against the house.
"""
from common import *

U = .125
DIMS = [(9, 8), (12, 9), (15, 11), (19, 13), (24, 16)]  # metres: width (x), depth (z)
BASE_PARTS = ['body', 'body_glow', 'walls', 'wallpaper', 'floor', 'trim', 'door', 'windows_glow', 'roof', 'banner']
UPPER_PARTS = ['body_upper', 'body_glow_upper', 'walls_upper', 'wallpaper_upper', 'floor_upper', 'trim_upper', 'windows_glow_upper']
STOREY = 27          # voxels per storey (3.375 m)
SLOPE = .75          # roof rise per voxel of run
OVERHANG = 3         # roof past the walls on every side
WIN_W, WIN_H = 5, 6  # window half width, half height (opening 10 x 12)


class Home:
    def __init__(self, tier):
        self.tier = tier
        self.parts = {name: {} for name in BASE_PARTS + (UPPER_PARTS if tier >= 3 else [])}
        self.colliders = []

    def put(self, part, p, c):
        if part == 'body' and c.startswith('glow'): part = 'body_glow'
        if p[1] >= STOREY + 1 and self.tier >= 3 and part in ['body', 'body_glow', 'walls', 'wallpaper', 'trim', 'windows_glow']:
            part += '_upper'
        # Every coordinate has exactly one owner; hide and tint never z-fight.
        for v in self.parts.values(): v.pop(p, None)
        self.parts[part][p] = c

    def get(self, p):
        for v in self.parts.values():
            if p in v: return v[p]
        return None

    def fill(self, part, x0, x1, y0, y1, z0, z1, c):
        for x in range(x0, x1):
            for y in range(y0, y1):
                for z in range(z0, z1): self.put(part, (x, y, z), c)

    def merge(self, part, v):
        for p, c in v.items(): self.put(part, p, c)

    def carve(self, x0, x1, y0, y1, z0, z1):
        for v in self.parts.values():
            for p in list(v):
                if x0 <= p[0] < x1 and y0 <= p[1] < y1 and z0 <= p[2] < z1: del v[p]

    def solid(self, x0, x1, y0, y1, z0, z1):
        self.colliders.append([(x0+x1)*U/2, (y0+y1)*U/2, (z0+z1)*U/2, (x1-x0)*U, (y1-y0)*U, (z1-z0)*U])


def shade(x, y, z):
    """Plaster with a faint, even mottle (greyscale: the wall colour tints it)."""
    return 'n235' if h(x, y, z) > 2 else 'n220'


# --- Roof ---------------------------------------------------------------------------------------

def roof_bottom(x, x0, x1, top):
    """Underside of the roof slab over column x: on the wall plate at the walls."""
    d = min(x - (x0 - OVERHANG), (x1 - 1 + OVERHANG) - x)
    return top - math.floor(OVERHANG * SLOPE) + math.floor(d * SLOPE)


def gable_roof(b, x0, x1, z0, z1, top):
    mid = (x0 + x1 - 1) / 2
    peak = 0
    for x in range(x0 - OVERHANG, x1 + OVERHANG):
        y0 = roof_bottom(x, x0, x1, top)
        peak = max(peak, y0 + 2)
        for z in range(z0 - OVERHANG, z1 + OVERHANG):
            for y in range(y0, y0 + 3):
                # Shingle courses: a darker line every third run, staggered.
                c = 'n180' if (y - y0 == 2 and ((z + (x // 3) * 2) % 6 == 0)) else 'n200' if (x // 3) % 2 else 'n220'
                b.put('roof', (x, y, z), c)
        # Fascia boards finish the front and back edges.
        for z in [z0 - OVERHANG, z1 + OVERHANG - 1]:
            b.put('trim', (x, y0, z), 'n180')
    # Ridge cap along the top.
    for z in range(z0 - OVERHANG, z1 + OVERHANG):
        for x in [math.floor(mid), math.ceil(mid)]:
            b.put('trim', (x, roof_bottom(x, x0, x1, top) + 3, z), 'n180')
    # Gable ends, three voxels thick like the walls, up to the roof; a king post
    # and a collar beam frame each one.
    for outer, inward in [(z0, 1), (z1 - 1, -1)]:
        for k in range(3):
            z = outer + inward * k
            for x in range(x0, x1):
                for y in range(top, roof_bottom(x, x0, x1, top)):
                    if k == 2: b.put('wallpaper', (x, y, z), 'n235')
                    else: b.put('walls', (x, y, z), shade(x, y, z))
        for x in range(x0, x1):
            yb = roof_bottom(x, x0, x1, top)
            if yb > top: b.put('trim', (x, yb - 1, outer), 'n180')  # barge line under the roof
        for x in [math.floor(mid), math.ceil(mid)]:
            for y in range(top, roof_bottom(x, x0, x1, top)): b.put('trim', (x, y, outer), 'n180')
        collar = top + 10
        for x in range(x0, x1):
            if roof_bottom(x, x0, x1, top) > collar + 1: b.put('trim', (x, collar, outer), 'n180')
    # The long walls rise to meet the roof at the eaves (no slot under it).
    for x in range(x0, x1):
        edge = min(x - x0, x1 - 1 - x)
        if edge >= 3: continue
        for z in range(z0, z1):
            for y in range(top, roof_bottom(x, x0, x1, top)):
                b.put('wallpaper' if edge == 2 else 'walls', (x, y, z), shade(x, y, z))
    return peak


# --- Openings and decorations ------------------------------------------------------------------

def window(b, axis, face, side, a, cy, flower_box=True):
    """A framed pane in the wall whose outer face is at `face` (z for axis 'z',
    x for 'x'), its outside towards `side` (+1 or -1); `a` runs along the wall."""
    def at(along, y, depth):  # depth 0 = outer face, 2 = inner face
        n = face - side * depth
        return (along, y, n) if axis == 'z' else (n, y, along)
    for u in range(a - WIN_W - 1, a + WIN_W + 1):
        for y in range(cy - WIN_H - 1, cy + WIN_H + 1):
            frame = u in (a - WIN_W - 1, a + WIN_W) or y in (cy - WIN_H - 1, cy + WIN_H)
            mullion = u in (a - 1, a) or y == cy
            for depth in range(3):
                p = at(u, y, depth)
                for v in b.parts.values(): v.pop(p, None)
                if frame: b.put('trim', p, 'n180')
                elif depth == 1: b.put('trim' if mullion else 'windows_glow', p, 'n180' if mullion else 'n235')
    # Sill, one voxel proud of the wall.
    for u in range(a - WIN_W - 2, a + WIN_W + 2):
        p = at(u, cy - WIN_H - 2, -1)
        b.put('trim', p, 'n200')
        b.put('trim', at(u, cy - WIN_H - 2, 0), 'n200')
    if not flower_box: return
    # A planter box hung on the wall right under the sill, flowers in it.
    v = {}
    for u in range(a - WIN_W - 1, a + WIN_W + 1):
        for depth in range(-3, 0):
            for y in range(cy - WIN_H - 5, cy - WIN_H - 2):
                v[at(u, y, depth)] = 'wood_dark' if depth == -3 or u in (a - WIN_W - 1, a + WIN_W) or y == cy - WIN_H - 5 else 'soil'
            if -3 < depth < 0 and a - WIN_W - 1 < u < a + WIN_W:
                v[at(u, cy - WIN_H - 2, depth)] = ('flower' if (u + depth) % 3 == 0 else 'flower2' if (u + depth) % 3 == 1 else 'leaf')
    b.merge('body', v)


def lantern_bracket(b, x, y, face):
    """A wall lantern: an iron arm out of the wall at `face` (the outside, +z),
    the lantern hanging from its end."""
    v = {}
    line(v, (x, y, face), (x, y, face + 4), 'iron')
    v[x, y - 1, face] = 'iron'
    lantern(v, x, y - 6, face + 4)
    b.merge('body', v)


def banner_pole(b, x, y, face, length=10):
    """A pole out of the wall with a banner hanging from it."""
    v = {}
    line(v, (x - 3, y, face), (x - 3, y, face + 3), 'iron')
    line(v, (x + 3, y, face), (x + 3, y, face + 3), 'iron')
    b.merge('body', v)
    for xx in range(x - 3, x + 4): b.put('trim', (xx, y, face + 3), 'n200')
    for yy in range(y - length, y):
        for xx in range(x - 2, x + 3):
            # A swallowtail at the bottom.
            if yy < y - length + 2 and xx == x: continue
            b.put('banner', (xx, yy, face + 3), 'n235' if (xx + yy) % 4 else 'n220')


def vine(b, x, y0, y1, face):
    """Ivy flat on the wall face, swaying one voxel either side of a corner post."""
    for y in range(y0, y1):
        xx = x + round(math.sin(y * .35))
        b.put('body', (xx, y, face), 'leaf' if y % 2 else 'leaf_light')
        if y % 7 == 0: b.put('body', (xx + (1 if xx <= x else -1), y, face), 'flower')


def tower(b, tx, tz, height, r=9, observatory=False):
    """A round tower from the ground, against the house; a conical roof."""
    v = {}
    for y in range(-3, height):
        for a in range(-r, r + 1):
            for z in range(-r, r + 1):
                d = math.hypot(a, z)
                if y < 0 and d <= r + .5: v[tx + a, y, tz + z] = 'stone_light' if h(a, y, z) < 4 else 'stone'
                elif r - 2.6 < d <= r: b.put('trim' if y % 27 in (0, 1) else 'walls', (tx + a, y, tz + z), 'n180' if y % 27 in (0, 1) else shade(a, y, z))
    b.merge('body', v)
    # A slit window per storey, facing the front: framed, its pane set in.
    for cy in range(13, height - 8, 27):
        for x in range(tx - 2, tx + 3):
            for y in range(cy - 6, cy + 6):
                for k in range(3):
                    p = (x, y, tz + r - k)
                    for part in b.parts.values(): part.pop(p, None)
                    frame = x in (tx - 2, tx + 2) or y in (cy - 6, cy + 5)
                    if frame: b.put('trim', p, 'n180')
                    elif k == 1: b.put('windows_glow', p, 'n235')
    top = height
    cone = 26 if not observatory else 14
    for y in range(top, top + cone):
        rr = (r + 2) * (1 - (y - top) / (cone + 1))
        for a in range(-r - 2, r + 3):
            for z in range(-r - 2, r + 3):
                if math.hypot(a, z) <= rr: b.put('roof', (tx + a, y, tz + z), 'n200' if y % 3 else 'n220')
    v = {}
    if observatory:
        crystal(v, tx, top + cone, tz, 4, 12, 'glow_cyan')
        ring(v, tx, top + cone + 4, tz, 6, 'brass')
    else:
        v[tx, top + cone, tz] = 'brass'
        v[tx, top + cone + 1, tz] = 'glow_gold'
    b.merge('body', v)


def porch(b, door, z1, top):
    """A little gabled roof over the door on two posts."""
    x0, x1 = door - 11, door + 11
    for x in [x0, x1 - 2]:
        b.fill('trim', x, x + 2, 0, 22, z1 + 8, z1 + 10, 'n180')
    b.fill('trim', x0, x1, 22, 24, z1, z1 + 10, 'n180')
    mid = (x0 + x1 - 1) / 2
    for x in range(x0 - 2, x1 + 2):
        y0 = 24 + math.floor((min(x - (x0 - 2), x1 + 1 - x)) * .5)
        for z in range(z1, z1 + 12):
            for y in range(y0, y0 + 2): b.put('roof', (x, y, z), 'n200' if (x // 3) % 2 else 'n220')


# --- The house ---------------------------------------------------------------------------------

def make(tier):
    w, d = DIMS[tier - 1]
    cx = -8 if tier < 5 else -9
    x0 = round((cx - w / 2) * 8); x1 = x0 + w * 8
    z1 = 8; z0 = z1 - d * 8
    storeys = 1 if tier < 3 else 2
    top = STOREY * storeys
    door = cx * 8
    # A gentler pitch on the wide houses: the ridge never more than 5 m up.
    global SLOPE
    SLOPE = min(.75, 40 / ((x1 - x0) / 2 + OVERHANG))
    b = Home(tier)
    # Masonry footing with dressed stones; planks inside.
    for x in range(x0 - 1, x1 + 1):
        for z in range(z0 - 1, z1 + 1):
            for y in [-3, -2]:
                b.put('body', (x, y, z), 'mortar' if y == -3 and (x + z) % 8 == 0 else 'stone_light' if h(x, y, z) < 4 else 'stone')
            b.put('body', (x, -1, z), 'plank')
    for x in range(x0 + 3, x1 - 3):
        for z in range(z0 + 3, z1 - 3):
            b.put('floor', (x, -1, z), 'n180' if x % 6 == 0 or (z + (x // 6) * 7) % 31 == 0 else 'n220')
    b.solid(x0 - 1, x1 + 1, -3, 0, z0 - 1, z1 + 1)
    # Posts between the openings: every 24 voxels, symmetric about the door.
    def posts(lo, hi, centre):
        out = []
        k = centre - 12
        while k > lo + 2: out.append(k); k -= 24
        k = centre + 12
        while k < hi - 3: out.append(k); k += 24
        return out
    front_posts = posts(x0, x1, door)
    side_mid = (z0 + z1) // 2
    side_posts = posts(z0, z1, side_mid)
    # Sill beam, top plate and (two storeys) the storey beam.
    beam_rows = {0, 1, top - 2, top - 1} | ({STOREY - 2, STOREY - 1, STOREY, STOREY + 1} if storeys == 2 else set())
    for y in range(top):
        for x in range(x0, x1):
            for z in range(z0, z1):
                edge = min(x - x0, x1 - 1 - x, z - z0, z1 - 1 - z)
                if edge >= 3: continue
                on_front = z - z0 < 3 or z1 - 1 - z < 3
                on_side = x - x0 < 3 or x1 - 1 - x < 3
                corner = on_front and on_side
                post = (on_front and any(p <= x < p + 2 for p in front_posts)) or (on_side and any(p <= z < p + 2 for p in side_posts))
                beam = y in beam_rows
                frame = edge < 2 and (corner or post or beam)
                part = 'trim' if frame else 'wallpaper' if edge == 2 else 'walls'
                b.put(part, (x, y, z), 'n180' if frame else shade(x, y, z))
    # The door: an opening with a frame, its two leaves swung open along the facade.
    b.carve(door - 7, door + 7, 0, 21, z1 - 3, z1 + 1)
    for x in [door - 9, door + 7]: b.fill('trim', x, x + 2, 0, 23, z1 - 3, z1 + 1, 'n180')
    b.fill('trim', door - 9, door + 9, 21, 23, z1 - 3, z1 + 1, 'n180')
    for side in [-1, 1]:
        xx = door - 16 if side < 0 else door + 9
        b.fill('door', xx, xx + 7, 1, 20, z1, z1 + 1, 'n220')
        for y in [3, 16]: b.fill('door', xx, xx + 7, y, y + 1, z1 + 1, z1 + 2, 'n180')
    # Wall colliders (the door gap stays open).
    b.solid(x0, door - 7, 0, top, z1 - 3, z1)
    b.solid(door + 7, x1, 0, top, z1 - 3, z1)
    b.solid(door - 7, door + 7, 21, top, z1 - 3, z1)
    b.solid(x0, x1, 0, top, z0, z0 + 3)
    b.solid(x0, x0 + 3, 0, top, z0, z1)
    b.solid(x1 - 3, x1, 0, top, z0, z1)
    # Windows: a row per storey, between the posts, clear of the door.
    def bays(lo, hi, centre, skip=None):
        out = []
        for k in range(-8, 9):
            a = centre + k * 24
            if a - WIN_W - 4 < lo + 3 or a + WIN_W + 4 > hi - 3: continue
            if skip is not None and abs(a - skip) < 18: continue
            out.append(a)
        return out
    for s in range(storeys):
        cy = s * STOREY + 13
        ground = s == 0
        for a in bays(x0, x1, door, door if ground else None):
            window(b, 'z', z1 - 1, 1, a, cy)
            window(b, 'z', z0, -1, a, cy)
        for a in bays(z0, z1, side_mid):
            window(b, 'x', x0, -1, a, cy)
            # Not where a tower stands against the right wall.
            if tier >= 4 and z1 - 26 < a < z1 - 2: continue
            if tier == 5 and z0 + 2 < a < z0 + 30: continue
            window(b, 'x', x1 - 1, 1, a, cy)
    # A stone chimney built against the back gable from the ground up, on the
    # post right of the middle (clear of the windows), above the roof.
    hx = door + 12
    chimney_top = roof_bottom(hx, x0, x1, top) + 9
    for y in range(-3, chimney_top):
        wide = 1 if y < 12 else 0  # a broader hearth base
        for x in range(hx - 4 - wide, hx + 5 + wide):
            for z in range(z0 - 7 - wide, z0):
                b.put('body', (x, y, z), 'mortar' if (y + (x // 3)) % 6 == 0 else 'stone_light' if h(x, y, z) < 3 else 'stone')
    for x in range(hx - 5, hx + 6):
        for z in range(z0 - 8, z0 + 1):
            if (x, chimney_top - 1, z) in b.parts['body'] or z == z0: b.put('body', (x, chimney_top, z), 'stone_light')
    for x in range(hx - 2, hx + 3):
        for z in range(z0 - 5, z0 - 2): b.parts['body'].pop((x, chimney_top, z), None)  # the flue's mouth
    b.solid(hx - 5, hx + 6, 0, chimney_top, z0 - 8, z0)
    # The roof.
    gable_roof(b, x0, x1, z0, z1, top)
    # Upper floor and stairs (two storeys).
    stairs = []; ramp = None
    sx = x0 + 4; sz = z0 + 13
    if storeys == 2:
        for x in range(x0 + 3, x1 - 3):
            for z in range(z0 + 3, z1 - 3):
                if sx <= x < sx + 11 and sz <= z < sz + 44: continue
                b.put('floor_upper', (x, STOREY, z), 'n180' if x % 6 == 0 else 'n220')
        for k in range(28):
            z = sz + 42 - round((k + 1) * 1.5)
            b.fill('body', sx, sx + 11, k, k + 1, z, z + 2, 'wood_light')
            b.solid(sx, sx + 11, k, k + 1, z, z + 2)
            if k % 4 == 0: b.fill('body', sx, sx + 1, k, k + 8, z, z + 1, 'wood_dark')
        v = {}; line(v, (sx, 7, sz + 42), (sx, 34, sz), 'wood_dark'); b.merge('body', v)
        stairs = [[sx * U, sz * U, (sx + 11) * U, (sz + 42) * U]]
        ramp = [3.5, 0.0, 'z']
        b.solid(sx + 11, x1 - 3, STOREY, STOREY + 1, z0 + 3, z1 - 3)
        b.solid(x0 + 3, sx + 11, STOREY, STOREY + 1, z0 + 3, sz)
        b.solid(x0 + 3, sx + 11, STOREY, STOREY + 1, sz + 44, z1 - 3)
    # Shelves on the back wall, clear of the hearth and the spots.
    for y in [19, 22]: b.fill('body', door - 9, door + 8, y, y + 1, z0 + 3, z0 + 6, 'wood_dark')
    # Outside: door lanterns, banners on the posts, a porch, vines up the corners.
    for x in [door - 11, door + 11]: lantern_bracket(b, x, 21, z1)
    if tier >= 2:
        porch(b, door, z1, top)
        for x in [door - 36, door + 36]:
            if x0 + 6 < x < x1 - 7: banner_pole(b, x + 1, 24 if storeys == 1 else 50, z1)
        vine(b, x1 - 3, 2, top - 3, z1)
    if tier >= 3: vine(b, x0 + 2, 2, top - 3, z1)
    if tier >= 4:
        tower(b, x1 + 4, z1 - 14, top + 6)
        b.solid(x1, x1 + 14, 0, top + 6, z1 - 24, z1 - 4)
    if tier == 5:
        tower(b, x1 + 4, z0 + 16, top + 20, r=11, observatory=True)
        b.solid(x1, x1 + 16, 0, top + 20, z0 + 5, z0 + 27)
    allv = {p: c for part in b.parts.values() for p, c in part.items()}
    lo, size = fit_frame(allv); assert max(size) <= 256, size
    folder = ROOT / 'props/fellowship' / f'house_t{tier}'
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob('*.vox'): old.unlink()
    for name, v in b.parts.items():
        if not v: continue
        write_vox(folder / (name + '.vox'), v, PAL, lo, size)
    dump(folder / 'rig.json', dict(voxel_size=U, frame_min=lo, frame_size=size,
                                   parts={n: {'frame_min': lo, 'glow': 'glow' in n} for n in b.parts if b.parts[n]}))
    footprint = [min(p[0] for p in allv) * U, min(p[2] for p in allv) * U, (max(p[0] for p in allv) + 1) * U, (max(p[2] for p in allv) + 1) * U]
    assert footprint[0] >= -23 and footprint[2] <= 6 and footprint[1] >= -22 and footprint[3] <= 2.75, footprint
    layout = dict(footprint=footprint, door=[-8, 0, z1 * U], storeys=[0., 3.5] if storeys == 2 else [0.], roof_y=top * U,
                  inside=[[(x0 + 3) * U, (z0 + 3) * U, (x1 - 3) * U, (z1 - 3) * U, 0.]],
                  colliders=b.colliders, stairs=stairs, ramp=ramp, slots={},
                  camera={'inside': [-8, 2.4, -3.0], 'outside': [-2, 11, 12]})
    if storeys == 2:
        layout['inside'] += [
            [(sx + 11) * U, (z0 + 3) * U, (x1 - 3) * U, (z1 - 3) * U, 3.5],
            [(x0 + 3) * U, (z0 + 3) * U, (sx + 11) * U, sz * U, 3.5],
            [(x0 + 3) * U, (sz + 44) * U, (sx + 11) * U, (z1 - 3) * U, 3.5]]
    return layout


def slots(layout, tier, catalog):
    x0, z0, x1, z1, _ = layout['inside'][0]
    m = 1.15  # every spot against a wall leaves room for a medium building
    # Front props face rear (-Z), back props face front (+Z), side props face inward.
    positions = {
        'bench': [-10, 0, z1 - .65, 0], 'i1': [x1 - m, 0, -1.7, math.pi / 2],
        'i2': [x0 + m, 0, -1.5, -math.pi / 2], 'i3': [x1 - m, 0, -4.2, math.pi / 2],
        'i4': [-10.5, 0, z0 + m, math.pi], 'i5': [-5.5, 0, z0 + m, math.pi],
        'i6': [-13.5, 0, z0 + m, math.pi], 'vault': [-8, 0, z0 + 2.15, math.pi],
        'i7': [x1 - m, 0, -6.6, math.pi / 2],
        'u1': [x1 - m, 3.5, -1.6, math.pi / 2], 'u2': [-8.5, 3.5, z0 + m, math.pi],
        'u3': [-5.5, 3.5, z0 + m, math.pi], 'u4': [-11.3, 3.5, -.4, 0],
        'u5': [-11.5, 3.5, z0 + m, math.pi], 'u6': [-4, 3.5, -.4, 0],
        'u7': [x1 - m, 3.5, -5.5, math.pi / 2], 'u8': [-2.2, 3.5, z0 + m, math.pi],
        'y1': [-17, 0, 8, 0], 'y2': [-11, 0, 8, 0], 'y3': [-4.5, 0, 8, 0],
        'y4': [3, 0, 8, 0], 'y5': [-17, 0, 15, 0], 'y6': [-10, 0, 15, 0],
        'pet_yard': [15, 0, 6, 0, 14, 24]}
    if tier >= 4:
        positions['i3'] = [x1 - m, 0, -7.2, math.pi / 2]
        positions['i4'] = [x1 - m, 0, -4.5, math.pi / 2]
        positions['i5'] = [-13.2, 0, -.4, 0]
    if tier == 5:
        positions['i4'] = [x1 - m, 0, -8.5, math.pi / 2]
        positions['i3'] = [x1 - m, 0, -11, math.pi / 2]
    unlocked = [s for t in catalog['tiers'][:tier] for s in t['slots']]
    layout['slots'] = {s: positions[s] for s in unlocked if s in positions}


def main():
    catalog = json.loads((ROOT / 'scripts/fellowship/fellowship_catalog.json').read_text())
    layouts = {}
    for tier in range(1, 6):
        layout = make(tier); slots(layout, tier, catalog); layouts[str(tier)] = layout
        print('house_t' + str(tier), layout['footprint'], len(layout['slots']), 'slots')
    dump(ROOT / 'scripts/fellowship/house_layouts.json', layouts)


if __name__ == '__main__': main()
