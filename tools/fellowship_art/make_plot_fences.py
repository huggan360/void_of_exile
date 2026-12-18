#!/usr/bin/env python3
"""The fellowship plot's boundary (PlotFence) in three looks, each a post, a
2 m section and a 2 m gate leaf (hinged at its origin, reaching along +X):

  picket  a white wooden picket fence, all of it painted (the "fence" colour)
  stone   a dry stone wall with a coping, a painted plank gate on iron straps
  grand   a stone base with wrought iron railings, pillars with lanterns and
          an iron gate with gilt spear tips

Parts per piece: body (as built), paint (greyscale, tinted by the fellowship's
fence colour) and glow. Also restyles the Pet Yard's fence pieces as white
pickets. Units 0.05 m, y up, the origin on the ground.
"""
from common import *

UNIT = .05


def export(name, parts):
    folder = ROOT / 'props/fellowship' / name
    folder.mkdir(parents=True, exist_ok=True)
    allv = {p: c for v in parts.values() for p, c in v.items()}
    lo, size = fit_frame(allv)
    assert max(size) <= 256, (name, size)
    for old in folder.glob('*.vox'): old.unlink()
    for part, v in parts.items():
        if v: write_vox(folder / (part + '.vox'), v, PAL, lo, size)
    dump(folder / 'rig.json', dict(voxel_size=UNIT, frame_min=lo, frame_size=size,
                                   parts={p: {'frame_min': lo, 'glow': p == 'glow'} for p, v in parts.items() if v}))


def paint(x, y, z):
    return 'n235' if h(x, y, z) > 1 else 'n220'


def stone(x, y, z):
    return 'mortar' if (y % 5 == 0) or ((x + (y // 5) * 4) % 9 == 0) else 'stone_light' if h(x, y, z) < 3 else 'stone'


# --- Picket ------------------------------------------------------------------------------------

def picket_post(height=26):
    p = {}
    for x in range(-2, 2):
        for z in range(-2, 2):
            for y in range(height): p[x, y, z] = paint(x, y, z)
    for x in range(-1, 1):
        for z in range(-1, 1): p[x, height, z] = 'n235'
    return p


def picket_run(x0, x1, height=22):
    """Pickets from x0 to x1 (exclusive) on two rails."""
    p = {}
    for x in range(x0, x1):
        for y in [5, 6, 16, 17]: p[x, y, -1] = 'n220'
    for x in range(x0 + 1, x1 - 1, 4):
        for dx in range(2):
            for y in range(height - 1): p[x + dx, y + 1, 0] = paint(x + dx, y, 0)
        p[x, height, 0] = 'n235'  # a pointed top
    return p


def picket_section():
    return {'paint': picket_run(-18, 18)}


def picket_gate():
    p = picket_run(2, 38)
    for x in [0, 1, 38, 39]:
        for y in range(1, 22): p[x, y, 0] = 'n220'
    for x in range(0, 40):
        for y in [4, 5, 17, 18]: p[x, y, -1] = 'n220'
    body = {}
    for y in [4, 17]:
        for dz in [-1, 0, 1]: body[0, y, dz] = 'iron'  # hinges
    body[38, 11, 1] = 'iron'; body[38, 12, 1] = 'iron'  # latch
    return {'paint': p, 'body': body}


# --- Stone -------------------------------------------------------------------------------------

def stone_section():
    v = {}
    for x in range(-18, 18):
        for z in range(-4, 4):
            for y in range(-1, 18): v[x, y, z] = stone(x, y, z)
            for y in [18, 19]: v[x, y, z] = 'stone_light'
        for z in [-5, 4]: v[x, 18, z] = 'stone_light'
    return {'body': v}


def stone_post(height=28):
    v = {}
    for x in range(-5, 5):
        for z in range(-5, 5):
            for y in range(-1, height): v[x, y, z] = stone(x, y, z)
    for x in range(-6, 6):
        for z in range(-6, 6):
            for y in [height, height + 1]: v[x, y, z] = 'stone_light'
    for x in range(-3, 3):
        for z in range(-3, 3): v[x, height + 2, z] = 'stone_light'
    return {'body': v}


def stone_gate():
    p, body = {}, {}
    for x in range(0, 40):
        for y in range(1, 24):
            if y > 20 + round(3 * math.sin(math.pi * x / 39)): continue  # an arched top
            p[x, y, 0] = 'n220' if x % 6 == 0 else paint(x, y, 0)
    for y in [5, 18]:
        for x in range(0, 30): body[x, y, 1] = 'iron'
        for dz in [-1, 0, 1]: body[0, y, dz] = 'iron'
    body[37, 11, 1] = 'iron'; body[37, 12, 1] = 'brass'
    return {'paint': p, 'body': body}


# --- Grand -------------------------------------------------------------------------------------

def grand_section():
    v = {}
    for x in range(-18, 18):
        for z in range(-4, 4):
            for y in range(-1, 10): v[x, y, z] = stone(x, y, z)
        for z in range(-5, 5): v[x, 10, z] = 'stone_light'
        for y in [14, 29]: v[x, y, 0] = 'iron'
    for x in range(-17, 18, 3):
        for y in range(11, 31): v[x, y, 0] = 'iron'
        v[x, 31, 0] = 'gold'
    return {'body': v}


def grand_post(height=36):
    v, glow = {}, {}
    for x in range(-6, 6):
        for z in range(-6, 6):
            for y in range(-1, height): v[x, y, z] = stone(x, y, z)
    for x in range(-7, 7):
        for z in range(-7, 7): v[x, height, z] = v[x, height + 1, z] = 'stone_light'
    # A lantern standing on the cap.
    for x in range(-3, 3):
        for z in range(-3, 3):
            v[x, height + 2, z] = 'iron'
            v[x, height + 9, z] = 'iron'
    for x in range(-2, 2):
        for z in range(-2, 2):
            for y in range(height + 3, height + 9): glow[x, y, z] = 'glow_gold'
    for a in [-3, 2]:
        for b in [-3, 2]:
            for y in range(height + 3, height + 9): v[a, y, b] = 'iron'
    v[0, height + 10, 0] = 'brass'
    return {'body': v, 'glow': glow}


def grand_gate():
    body = {}
    for x in range(0, 40):
        for y in [2, 15, 28]: body[x, y, 0] = 'iron'
    for x in range(0, 40, 3):
        top = 30 + round(4 * math.sin(math.pi * x / 39))
        for y in range(1, top): body[x, y, 0] = 'iron'
        body[x, top, 0] = 'gold'
    for x in [0, 1, 39]:
        for y in range(1, 30): body[x, y, 0] = 'iron'
    # A ring of scrollwork in the middle.
    ring(body, 20, 21, 0, 4, 'gold', axis='z')
    return {'body': body}


# --- Pet Yard pieces as pickets -----------------------------------------------------------------

def pet_yard_pieces():
    """Same names and frames as before (2 m pieces centred, posts 0.2 m), so
    PetYardFence lays them out unchanged."""
    out = {}
    out['pet_fence'] = {'paint': picket_run(-18, 18, 18)}
    out['yard_rail_b'] = {'paint': picket_run(-18, 18, 18)}
    out['yard_post'] = {'paint': picket_post(21)}
    out['yard_corner'] = {'paint': picket_post(23)}
    gate = picket_run(-14, 14, 18)
    for x in [-20, -19, 18, 19]:
        for y in range(0, 26): gate[x, y, 0] = 'n220'
    for x in range(-20, 20):
        for y in [24, 25]: gate[x, y, 0] = 'n220'
    out['pet_yard_gate'] = {'paint': gate}
    return out


def main():
    looks = {
        'picket': ({'paint': picket_post()}, picket_section(), picket_gate()),
        'stone': (stone_post(), stone_section(), stone_gate()),
        'grand': (grand_post(), grand_section(), grand_gate()),
    }
    for look, (post, section, gate) in looks.items():
        export(f'fence_{look}_post', post)
        export(f'fence_{look}_section', section)
        export(f'fence_{look}_gate', gate)
    # The Pet Yard's pieces stay one "body" part (its world loads body.vox):
    # white pickets that the fellowship yard tints with the fence colour.
    for name, parts in pet_yard_pieces().items():
        folder = ROOT / 'props/fellowship' / name
        keep = (folder / 'building.json').read_text() if (folder / 'building.json').exists() else None
        export(name, {'body': parts['paint']})
        if keep: (folder / 'building.json').write_text(keep)
    print('fences written')


if __name__ == '__main__': main()
