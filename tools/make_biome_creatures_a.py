#!/usr/bin/env python3
"""Original Moonmoor, Emberleaf and Pale Ruins creature workshop sculpts.

    python3 tools/make_biome_creatures_a.py
    python3 tools/make_biome_creatures_a.py --sheet tmp_review/biomes/creatures_a.png

Only this generator's eighteen creature folders and the requested sheet are
written. Existing unrelated folders are refused. All dimensions are meters at
model_scale 1. Phase swaps share frames, and child jaws use head-relative joints.
"""
import argparse
import json
import math
from pathlib import Path
import sys

sys.dont_write_bytecode = True

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, hood, ring
from make_creatures import fit_frame, write_vox
from preview_voxel_batch import ROOT, read_vox, render


SOURCE = 'tools/make_biome_creatures_a.py'
MOON = {
    'silver': (193, 209, 221), 'frost': (231, 239, 235),
    'indigo': (49, 51, 94), 'stone': (102, 119, 139),
    'bone': (217, 216, 187), 'wood': (81, 72, 98), 'dark': (23, 30, 52),
    'gold': (205, 181, 105), 'glow_blue': (113, 215, 255),
    'glow_moon': (227, 244, 255), 'glow_blood': (255, 87, 118),
    'glow_gold': (255, 223, 147),
}
EMBER = {
    'wood': (114, 68, 40), 'bark': (65, 40, 31),
    'straw': (210, 164, 71), 'red': (171, 57, 36),
    'orange': (228, 110, 35), 'gold': (237, 183, 56),
    'cream': (240, 217, 167), 'iron': (95, 100, 97),
    'ash': (137, 130, 124), 'dark': (35, 27, 28),
    'glow_ember': (255, 161, 43), 'glow_heart': (255, 225, 114),
}
PALE = {
    'marble': (222, 222, 207), 'ivory': (244, 235, 208),
    'shadow': (144, 155, 158), 'sand': (193, 171, 124),
    'gold': (191, 159, 88), 'violet': (91, 57, 125),
    'blue': (65, 113, 153), 'dark': (39, 35, 58),
    'glow_violet': (198, 123, 255), 'glow_gold': (255, 224, 143),
}


class BiomeModel(Model):
    """Use the workshop API, with exact height fitting and safe owned exports.

    Fit occupied voxel volumes vertically, including pivots and their children,
    to avoid opening holes while fitting. Every phase uses the same transform.
    Direct export follows Model.save without its deletion of old VOX files.
    """

    def __init__(self, name, height, palette, vs=None, rough=()):
        vs = height / round(height / (vs or height / 36))
        super().__init__(name, vs, palette, rough)
        self.height = height

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        check_owned(folder)
        raw = {n: p.voxels(hollow_above=6000) for n, p in self.parts.items()}
        assert all(raw.values()), f'{self.name}: empty part'
        origins = {}

        def origin(name):
            if name not in origins:
                spec = self.limbs[name]
                parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
                origins[name] = tuple(parent[i] + spec['pivot'][i] for i in range(3))
            return origins[name]

        pivots = {'body': (0, 0, 0)}
        for name, spec in self.limbs.items():
            assert not spec.get('yaw')
            pivots[spec['part']] = origin(name)
        for swaps in self.extra.get('variants', {}).values():
            for base, alternate in swaps.items():
                pivots[alternate] = pivots[base]
        assert set(pivots) == set(raw), f'{self.name}: uninstantiated part'
        low = min(pos[1] + pivots[n][1] for n, v in raw.items() for pos in v)
        high = max(pos[1] + pivots[n][1] for n, v in raw.items() for pos in v)
        count = round(self.height / self.vs)

        def ymap(y):
            return round((y - low) * (count - 1) / (high - low))

        fitted_origins = {n: (p[0], ymap(p[1]), p[2]) for n, p in origins.items()}
        painted = {}
        for name, data in raw.items():
            pivot = pivots[name]
            new_y = 0 if name.startswith('body') else ymap(pivot[1])
            fitted = {}
            for (x, y, z), color in data.items():
                start = math.floor((y + pivot[1] - low) * count / (high - low + 1))
                stop = math.ceil((y + pivot[1] - low + 1) * count / (high - low + 1))
                for yy in range(start, stop):
                    fitted[x, yy - new_y, z] = color
            painted[name] = self._shade(fitted)
        limbs = json.loads(json.dumps(self.limbs))
        for name, spec in limbs.items():
            parent = fitted_origins[spec['parent_limb']] if spec.get('parent_limb') else (0, 0, 0)
            spec['pivot'] = [fitted_origins[name][i] - parent[i] for i in range(3)]
        hand = [round(c / self.vs) for c in self.hand]
        if self.extra.get('hand_limb'):
            limb = self.extra['hand_limb']
            hand[1] = ymap(hand[1] + origins[limb][1]) - fitted_origins[limb][1]
        else:
            hand[1] = ymap(hand[1])
        rig = dict(voxel_size=self.vs, parts={}, limbs=limbs, hand=hand,
                   art_source=SOURCE, model_height=self.height,
                   pixel_art=True, material_jitter=0, **self.extra)
        families = {name: {name} for name in painted}
        for swaps in self.extra.get('variants', {}).values():
            for base, alternate in swaps.items():
                families[base].add(alternate)
        frames = {}
        for base, family in families.items():
            if len(family) < 2:
                continue
            minimum, size = fit_frame({p: c for n in family for p, c in painted[n].items()})
            for name in family:
                frames[name] = (minimum, size)
        folder.mkdir(parents=True, exist_ok=True)
        palette = self._full_palette()
        for name, data in painted.items():
            minimum, size = frames.get(name, fit_frame(data))
            minimum = tuple(c - 1 for c in minimum)
            size = tuple(c + 2 for c in size)
            assert max(size) <= 256
            info = {'frame_min': list(minimum), 'frame_size': list(size)}
            for suffix, glow in (('', False), ('_glow', True)):
                subset = {p: c for p, c in data.items() if c.startswith('glow') == glow}
                if subset:
                    write_vox(str(folder / (name + suffix + '.vox')), subset, palette, minimum, size)
                if glow and subset:
                    info['glow'] = True
                elif not glow and not subset:
                    info['solid'] = False
            rig['parts'][name] = info
        full = dict(painted['body'])
        for name, spec in limbs.items():
            at = fitted_origins[name]
            for pos, color in painted[spec['part']].items():
                full[tuple(pos[i] + at[i] for i in range(3))] = color
        minimum, size = fit_frame(full)
        assert max(size) <= 256
        write_vox(str(folder / 'model.vox'), full, palette, minimum, size)
        (folder / 'rig.json').write_text(json.dumps(rig, indent=2) + '\n')
        return folder


def check_owned(folder):
    if folder.exists():
        path = folder / 'rig.json'
        if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
            raise FileExistsError(f'Refusing unrelated existing folder: {folder}')


def leaf(p, at, size, color, lean=1):
    x, y, z = at
    p.triangle((x - size * .60, y, z), (x + size * .50, y + size * .13, z),
               (x + lean * size * .34, y + size * 1.5, z + size * .15), size * .34, color)


def rune(p, at, size, glow):
    x, y, z = at
    p.chain([(x, y + size, z), (x, y - size, z)], size * .12, size * .12, glow)
    p.chain([(x - size * .6, y + size * .65, z), (x + size * .6, y, z),
             (x - size * .6, y - size * .65, z)], size * .12, size * .12, glow)


def crescent(p, at, radius, color):
    """A thick upward-facing open crescent, with long tapered horns."""
    x, y, z = at
    points = []
    for i in range(21):
        a = math.radians(145 + 250 * i / 20)
        points.append((x + math.cos(a) * radius, y + math.sin(a) * radius, z))
    for i, (a, b) in enumerate(zip(points, points[1:])):
        width = radius * (.055 + .16 * math.sin(math.pi * (i + .5) / 20))
        p.capsule(a, b, width, width, color)


def walker_legs(m, hip, spread, radius, color, foot=None):
    for s, side in ((-1, 'l'), (1, 'r')):
        p = m.part('leg_' + side)
        p.chain([(0, 0, 0), (s * .02, -hip * .52, .025), (0, -hip + radius, 0)],
                radius, radius * .77, color)
        p.box((-radius, -hip, -radius * 1.6), (radius, -hip + radius * .8, radius), foot or color)
        m.joint('leg_' + side, 'leg_' + side, (s * spread, hip, 0), 'leg', -s)


def arm(m, side, at, length, radius, color, hand):
    s = -1 if side == 'l' else 1
    name = 'arm_' + side
    p = m.part(name)
    p.chain([(0, 0, 0), (s * radius * .4, -length * .48, 0),
             (s * radius * .3, -length, -.055)], radius, radius * .74, color)
    p.ellipsoid((s * radius * .3, -length, -.055), (radius * .85, radius, radius * .85), hand)
    m.joint(name, name, (s * at[0], at[1], at[2]), 'arm', -s, throws=s > 0)
    return p


def cloak(m, at, width, drop, color, trim=None):
    p = m.part('cloth')
    p.triangle((-width, 0, 0), (width, 0, 0), (-width * 1.1, -drop * .84, .18), .10, color)
    p.triangle((width, 0, 0), (width * 1.1, -drop * .84, .18),
               (-width * 1.1, -drop * .84, .18), .10, color)
    for i in range(5):
        x = width * (-.9 + i * .45)
        p.triangle((x - width * .23, -drop * .76, .17),
                   (x + width * .23, -drop * .76, .17),
                   (x + width * .06, -drop * (1 - .12 * (i % 2)), .24), .10, color)
    if trim:
        for x in (-width * .76, width * .76):
            p.capsule((x, -.04, -.06), (x * 1.1, -drop * .83, .11), .025, .025, trim)
    m.joint('cloth', 'cloth', at, 'cloth')


def animal_legs(m, hip, spread, front, back, radius, color, foot=None, hare=False):
    for i, z in enumerate((front, back)):
        for s, side in ((-1, 'l'), (1, 'r')):
            name = f'leg_{side}_{i}'
            p = m.part(name)
            rr = radius * (1.6 if hare and i else 1)
            p.chain([(0, 0, 0), (s * radius * .25, -hip * .38, hip * (.3 if i else -.10)),
                     (0, -hip + radius * .6, 0)], rr, radius * .58, color)
            p.ellipsoid((0, -hip + radius * .44, -radius * (.9 if not hare else 1.5)),
                        (radius, radius * .5, radius * (1.8 if not hare else 2.4)), foot or color)
            m.joint(name, name, (s * spread, hip, z), 'leg', -s * (1 if i else -1))


def wolf_head(p, size, fur='silver', eye='glow_blue', mane=False):
    q = size
    p.ellipsoid((0, 0, 0), (.22 * q, .23 * q, .25 * q), fur)
    p.capsule((0, -.07 * q, -.15 * q), (0, -.10 * q, -.43 * q), .15 * q, .095 * q, fur)
    p.ellipsoid((0, -.09 * q, -.46 * q), (.105 * q, .07 * q, .06 * q), 'dark')
    for s in (-1, 1):
        p.triangle((s * .07 * q, .13 * q, -.02 * q), (s * .24 * q, .13 * q, .05 * q),
                   (s * .22 * q, .43 * q, .03 * q), .12 * q, fur)
        p.capsule((s * .17 * q, .19 * q, -.04 * q), (s * .21 * q, .31 * q, -.025 * q),
                  .032 * q, .015 * q, 'indigo')
        p.ellipsoid((s * .155 * q, .035 * q, -.225 * q), (.063 * q, .050 * q, .04 * q), 'indigo')
        p.ellipsoid((s * .16 * q, .04 * q, -.258 * q), (.041 * q, .027 * q, .024 * q), eye)
        if mane:
            for j in range(3):
                p.capsule((s * .16 * q, (.06 - j * .09) * q, .08 * q),
                          (s * (.34 - j * .025) * q, (-.03 - j * .14) * q, .16 * q),
                          .10 * q, .015 * q, 'frost')


def moor_wolf():
    m = BiomeModel('moor_wolf', 1.3, MOON, .04)
    b = m.part('body')
    b.ellipsoid((0, .71, .10), (.24, .27, .53), 'silver')
    b.capsule((0, .74, -.31), (0, .97, -.43), .28, .23, 'silver')
    b.ellipsoid((0, .58, -.27), (.19, .20, .23), 'indigo')
    for s in (-1, 1):
        for i in range(4):
            b.capsule((s * .17, .89 - i * .03, -.38 + i * .12),
                      (s * .25, 1.06 - i * .065, -.27 + i * .12), .09, .012, 'frost')
    wolf_head(m.part('head'), 1, mane=True)
    m.joint('head', 'head', (0, .93, -.51), 'head')
    animal_legs(m, .59, .18, -.29, .46, .075, 'silver', 'indigo')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.04, -.06, .27), (.06, -.25, .47)], .115, .035, 'silver')
    t.capsule((.055, -.17, .39), (.06, -.25, .47), .075, .012, 'frost')
    m.joint('tail', 'tail', (0, .74, .54), 'tail')
    m.hand = (0, .85, -.99)
    m.extra = dict(waddle=.055, bob=0, glow_strength=1.1)
    return m


def moon_wisp():
    m = BiomeModel('moon_wisp', 1, MOON, .035)
    b = m.part('body')
    b.ellipsoid((0, .48, 0), (.25, .28, .20), 'silver')
    b.chain([(0, .56, 0), (.08, .79, .02), (-.06, .98, .03)], .21, .012, 'glow_blue')
    b.ellipsoid((0, .43, -.15), (.17, .21, .09), 'frost')
    for x in (-.075, .075):
        b.capsule((x, .46, -.229), (x * 1.15, .39, -.23), .025, .016, 'indigo')
        b.capsule((x * .65, .51, -.23), (x * 1.35, .49, -.23), .017, .017, 'indigo')
    b.chain([(-.045, .31, -.23), (0, .34, -.245), (.045, .31, -.23)], .015, .015, 'indigo')
    t = m.part('trail')
    t.chain([(0, 0, 0), (.11, -.10, .10), (.19, -.25, .16)], .11, .01, 'glow_blue')
    m.joint('trail', 'trail', (0, .26, .05), 'cloth')
    for i, (x, y, z) in enumerate(((-.28, .22, .03), (.30, .37, .09), (.16, .07, .25))):
        p = m.part('spark_' + str(i))
        p.ellipsoid((0, 0, 0), (.035, .055, .035), 'glow_moon')
        m.joint('spark_' + str(i), 'spark_' + str(i), (x, y, z), 'sway', (-1) ** i)
    m.hand = (0, .45, -.25)
    m.extra = dict(hover=.24, bob=.065, waddle=0)
    return m


def heath_stalker():
    m = BiomeModel('heath_stalker', 2.6, MOON, .065)
    b = m.part('body')
    b.capsule((0, .91, 0), (0, 1.67, 0), .17, .22, 'indigo')
    b.ellipsoid((0, 1.72, .01), (.35, .12, .20), 'indigo')
    b.capsule((-.16, 1.72, -.17), (.13, 1.05, -.16), .045, .04, 'wood')
    walker_legs(m, 1.0, .14, .075, 'dark', 'wood')
    cloak(m, (0, 1.75, .16), .33, 1.35, 'indigo', 'silver')
    h = m.part('head')
    h.ellipsoid((0, .02, 0), (.19, .24, .17), 'bone')
    h.capsule((0, -.04, -.08), (0, -.22, -.25), .13, .065, 'bone')
    for s in (-1, 1):
        h.ellipsoid((s * .10, .025, -.155), (.07, .08, .045), 'dark')
        h.ellipsoid((s * .10, .02, -.193), (.028, .038, .02), 'glow_blue')
        h.chain([(s * .13, .17, .04), (s * .28, .35, .08), (s * .42, .57, .06),
                 (s * .40, .74, .03)], .055, .015, 'bone')
        h.capsule((s * .30, .40, .07), (s * .17, .64, .02), .033, .01, 'bone')
        h.capsule((s * .39, .54, .05), (s * .58, .60, .05), .033, .01, 'bone')
    m.joint('head', 'head', (0, 1.91, -.08), 'head')
    arm(m, 'l', (.32, 1.67, 0), .62, .07, 'indigo', 'bone')
    a = arm(m, 'r', (.32, 1.67, 0), .62, .07, 'indigo', 'bone')
    a.chain([(.02, .37, -.12), (.29, .08, -.17), (.37, -.48, -.20),
             (.27, -1.03, -.17), (.02, -1.32, -.12)], .044, .035, 'wood')
    a.capsule((.02, .37, -.12), (.02, -1.32, -.12), .012, .012, 'silver')
    a.capsule((.03, -.58, -.13), (.37, -.58, -.20), .026, .026, 'bone')
    m.hand = (.37, -.58, -.20)
    m.extra = dict(hand_limb='arm_r', waddle=.035, bob=0)
    return m


def menhir_golem():
    m = BiomeModel('menhir_golem', 3, MOON, .075, rough=('stone',))
    b = m.part('body')
    b.box((-.43, .83, -.26), (.43, 2.20, .30), 'stone')
    b.box((-.32, 1.20, -.33), (.30, 2.20, -.24), 'stone')
    b.box((-.39, 2.18, -.23), (.28, 2.48, .25), 'stone')
    b.chain([(-.20, 2.40, -.31), (-.08, 2.06, -.37), (-.22, 1.80, -.37),
             (.04, 1.52, -.37), (.04, .99, -.31)], .035, .035, 'glow_blue')
    rune(b, (.17, 1.77, -.365), .18, 'glow_blue')
    h = m.part('head')
    h.box((-.30, -.18, -.23), (.30, .32, .24), 'stone')
    h.box((-.23, .31, -.16), (.17, .48, .21), 'silver')
    h.box((-.22, .08, -.28), (.22, .145, -.22), 'dark')
    for x in (-.13, .13):
        h.box((x - .05, .09, -.30), (x + .05, .135, -.26), 'glow_blue')
    m.joint('head', 'head', (0, 2.54, -.015), 'head')
    walker_legs(m, .97, .25, .18, 'stone')
    for side in ('l', 'r'):
        a = arm(m, side, (.53, 2.13, .02), .87, .20, 'stone', 'stone')
        a.box((-.23, -.99, -.27), (.23, -.61, .16), 'stone')
        rune(a, (0, -.78, -.30), .11, 'glow_blue')
    m.hand = (0, -.85, -.30)
    m.extra = dict(hand_limb='arm_r', waddle=.075, bob=0)
    return m


def moon_hare():
    m = BiomeModel('moon_hare', 1, MOON, .03)
    b = m.part('body')
    b.ellipsoid((0, .35, .08), (.24, .26, .36), 'frost')
    b.ellipsoid((0, .38, .38), (.13, .13, .13), 'silver')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.18, .18, .18), 'frost')
    h.ellipsoid((0, -.065, -.16), (.12, .08, .095), 'silver')
    for s in (-1, 1):
        h.capsule((s * .085, .12, .01), (s * .14, .49, .065), .072, .038, 'frost')
        h.capsule((s * .09, .19, -.039), (s * .14, .43, .017), .026, .017, 'indigo')
        h.ellipsoid((s * .125, .01, -.16), (.038, .045, .027), 'indigo')
        h.ellipsoid((s * .13, .025, -.185), (.019, .026, .015), 'glow_blue')
    h.ellipsoid((0, -.05, -.245), (.027, .025, .02), 'indigo')
    crescent(h, (0, .14, -.175), .095, 'indigo')
    crescent(h, (0, .14, -.205), .075, 'glow_gold')
    m.joint('head', 'head', (0, .52, -.26), 'head')
    animal_legs(m, .23, .16, -.17, .25, .065, 'frost', 'silver', hare=True)
    m.hand = (0, .46, -.51)
    m.extra = dict(waddle=.035, bob=.012)
    return m


def howlmother():
    m = BiomeModel('howlmother', 6, MOON, .12)
    for form in ('base', 'eclipse', 'blood_moon'):
        suffix = '' if form == 'base' else '_' + form
        fur = 'indigo' if form == 'eclipse' else 'frost'
        light = 'glow_blood' if form == 'blood_moon' else 'glow_moon'
        b = m.part('body' + suffix)
        b.ellipsoid((0, 2.83, .40), (1.02, 1.13, 2.05), fur)
        b.capsule((0, 2.95, -1.11), (0, 4.20, -1.39), 1.07, .88, fur)
        b.ellipsoid((0, 2.73, -1.21), (.71, .91, .63), 'indigo')
        # Open crescent mane rises behind the ears, with readable sky between its horns.
        crescent(b, (0, 4.23, -1.09), 1.53, 'silver')
        crescent(b, (0, 4.23, -1.28), 1.36, light)
        for s in (-1, 1):
            for i in range(4):
                b.capsule((s * .64, 3.72 - i * .16, -.90 + i * .44),
                          (s * 1.12, 3.58 - i * .20, -.72 + i * .44), .28, .035, fur)
            b.chain([(s * .72, 3.03, -.5), (s * .93, 3.24, .07),
                     (s * .90, 2.95, .63), (s * .66, 3.11, 1.38)], .045, .035, light)
        h = m.part('head' + suffix)
        wolf_head(h, 3.1, fur, light, mane=True)
        if form == 'blood_moon':
            crescent(h, (0, .38, -.69), .23, light)
        mpart = m.part('jaw' + suffix)
        mpart.ellipsoid((0, -.12, -.31), (.40, .20, .62), fur)
        for s in (-1, 1):
            mpart.capsule((s * .28, .05, -.67), (s * .28, .32, -.67), .08, .02, 'bone')
    m.joint('head', 'head', (0, 4.12, -1.85), 'head')
    m.joint('jaw', 'jaw', (0, -.30, -.53), 'jaw', parent_limb='head')
    animal_legs(m, 2.32, .74, -1.05, 1.70, .31, 'silver', 'indigo')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.35, .15, .80), (.71, -.31, 1.49), (.83, -.77, 1.66)], .43, .08, 'frost')
    m.joint('tail', 'tail', (0, 2.89, 2.11), 'tail')
    for i, (x, y, z) in enumerate(((-1.81, 1.20, -.16), (1.66, 1.62, .71), (-1.48, 2.0, 1.68))):
        p = m.part('cub_' + str(i))
        p.ellipsoid((0, 0, 0), (.28, .29, .33), 'glow_blue')
        p.chain([(0, -.12, .09), (.06, -.37, .32), (.17, -.48, .46)], .20, .018, 'silver')
        for s in (-1, 1):
            p.capsule((s * .16, .14, 0), (s * .21, .37, .035), .09, .015, 'glow_blue')
            p.ellipsoid((s * .10, .045, -.30), (.045, .05, .03), 'indigo')
        p.ellipsoid((0, -.055, -.31), (.10, .075, .08), 'glow_moon')
        m.joint('cub_' + str(i), 'cub_' + str(i), (x, y, z), 'sway', (-1) ** i)
    m.hand = (0, 3.78, -3.32)
    m.extra = dict(waddle=.065, bob=.012, glow_strength=1.25,
                   variants={form: {base: base + '_' + form for base in ('body', 'head', 'jaw')}
                             for form in ('eclipse', 'blood_moon')})
    return m


def harvest_scarecrow():
    m = BiomeModel('harvest_scarecrow', 2.2, EMBER, .055)
    b = m.part('body')
    b.capsule((0, .78, 0), (0, 1.47, 0), .18, .27, 'wood')
    b.box((-.19, .82, -.17), (.19, 1.43, -.10), 'red')
    b.capsule((-.32, 1.44, .09), (.32, 1.44, .09), .07, .07, 'bark')
    ring(b, (0, .94, 0), .21, .035, 'straw', n=16)
    for s in (-1, 1):
        for i in range(3):
            b.capsule((s * .18, 1.35, -.03), (s * (.30 + i * .03), 1.18 - i * .14, -.01),
                      .035, .012, 'straw')
    walker_legs(m, .84, .15, .075, 'wood', 'bark')
    cloak(m, (0, 1.42, .15), .27, .70, 'red')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.28, .26, .24), 'orange')
    for x in (-.15, 0, .15):
        h.capsule((x, -.18, -.14), (x, .19, -.14), .055, .055, 'gold' if x else 'orange')
    for s in (-1, 1):
        h.triangle((s * .04, .02, -.26), (s * .20, .02, -.235),
                   (s * .14, .13, -.24), .07, 'dark')
        h.ellipsoid((s * .12, .065, -.265), (.075, .066, .045), 'dark')
        h.ellipsoid((s * .12, .065, -.307), (.035, .030, .021), 'glow_ember')
    h.chain([(-.18, -.10, -.23), (-.08, -.17, -.26), (.03, -.13, -.27),
             (.10, -.17, -.25), (.18, -.09, -.23)], .025, .025, 'glow_heart')
    h.chain([(0, .21, .02), (.025, .36, .02), (.11, .40, .06)], .065, .025, 'bark')
    m.joint('head', 'head', (0, 1.78, -.02), 'head')
    arm(m, 'l', (.30, 1.42, 0), .55, .075, 'wood', 'straw')
    a = arm(m, 'r', (.30, 1.42, 0), .55, .075, 'wood', 'straw')
    a.capsule((.025, -.83, -.12), (.025, -.27, -.12), .036, .036, 'bark')
    a.chain([(.025, -.29, -.12), (.32, -.22, -.12), (.44, -.02, -.12),
             (.30, .13, -.12), (.17, .12, -.12)], .065, .012, 'iron')
    for side in ('l', 'r'):
        s = -1 if side == 'l' else 1
        p = m.parts['arm_' + side]
        for i in range(3):
            p.capsule((s * .03, -.46, 0), (s * (.10 + i * .045), -.63 - i * .035, .03),
                      .025, .01, 'straw')
    m.hand = (.31, -.02, -.12)
    m.extra = dict(hand_limb='arm_r', waddle=.08, bob=0)
    return m


def ember_fox():
    m = BiomeModel('ember_fox', 1, EMBER, .03)
    b = m.part('body')
    b.ellipsoid((0, .43, .03), (.18, .20, .39), 'red')
    b.capsule((0, .44, -.23), (0, .61, -.31), .19, .16, 'orange')
    b.ellipsoid((0, .40, -.29), (.14, .15, .14), 'cream')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.18, .18, .18), 'orange')
    h.capsule((0, -.055, -.12), (0, -.10, -.32), .12, .045, 'cream')
    h.ellipsoid((0, -.09, -.34), (.05, .04, .035), 'dark')
    for s in (-1, 1):
        h.triangle((s * .055, .10, .025), (s * .20, .07, .03),
                   (s * .17, .34, .035), .09, 'red')
        h.capsule((s * .12, .14, -.02), (s * .16, .27, -.005), .034, .012, 'dark')
        h.ellipsoid((s * .125, .025, -.15), (.040, .029, .025), 'dark')
        h.ellipsoid((s * .13, .032, -.175), (.018, .016, .013), 'glow_ember')
    m.joint('head', 'head', (0, .65, -.40), 'head')
    animal_legs(m, .35, .14, -.22, .29, .053, 'red', 'dark')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.15, .12, .25), (.31, .30, .46), (.40, .49, .56)], .12, .075, 'red')
    for i in range(9):
        x, y, z = .04 + .045 * i, .005 + .047 * i, .08 + .055 * i
        leaf(t, (x + (-.08 if i % 2 else .07), y, z), .14 if i < 6 else .10,
             ('red', 'orange', 'gold')[i % 3], -1 if i % 2 else 1)
    for x, y, z in ((.32, .45, .50), (.44, .50, .56), (.24, .38, .42)):
        t.capsule((x, y, z), (x + .025, y + .12, z + .03), .03, .007, 'glow_ember')
    m.joint('tail', 'tail', (0, .44, .34), 'tail')
    m.hand = (0, .55, -.73)
    m.extra = dict(waddle=.045, bob=0)
    return m


def acorn_knight():
    m = BiomeModel('acorn_knight', 1.4, EMBER, .04)
    b = m.part('body')
    b.ellipsoid((0, .63, 0), (.25, .31, .20), 'straw')
    b.box((-.20, .39, -.23), (.20, .82, -.17), 'wood')
    b.capsule((-.18, .90, -.17), (.14, .45, -.23), .033, .033, 'gold')
    walker_legs(m, .43, .15, .08, 'bark', 'wood')
    h = m.part('head')
    h.ellipsoid((0, -.02, -.015), (.22, .22, .20), 'cream')
    h.ellipsoid((0, .14, 0), (.31, .13, .26), 'bark')
    h.ellipsoid((0, .22, .01), (.26, .18, .23), 'wood')
    for i in range(7):
        x = -.24 + i * .08
        h.capsule((x, .15, -.205), (x, .22 + .10 * (1 - abs(x) / .25), -.17), .024, .024, 'straw')
    h.capsule((0, .34, .02), (.06, .48, .06), .055, .03, 'bark')
    for x in (-.085, .085):
        h.box((x - .03, -.01, -.23), (x + .03, .04, -.195), 'dark')
        h.box((x - .014, .006, -.25), (x + .014, .028, -.22), 'glow_ember')
    m.joint('head', 'head', (0, 1.02, -.025), 'head')
    a = arm(m, 'l', (.26, .85, 0), .34, .08, 'wood', 'cream')
    a.triangle((-.25, -.12, -.22), (.17, -.12, -.22), (-.03, -.69, -.24), .10, 'red')
    a.triangle((-.25, -.12, -.22), (-.03, -.69, -.24), (-.32, -.40, -.23), .10, 'red')
    a.chain([(-.04, -.15, -.29), (-.08, -.40, -.30), (-.03, -.62, -.30)], .025, .02, 'gold')
    for s in (-1, 1):
        a.capsule((-.08, -.36, -.30), (-.08 + s * .13, -.27, -.30), .018, .012, 'gold')
    a = arm(m, 'r', (.26, .85, 0), .34, .08, 'wood', 'cream')
    a.chain([(.02, -.58, -.11), (.04, -.12, -.11), (.11, .25, -.11)], .038, .013, 'bark')
    a.capsule((.05, -.07, -.11), (.22, .04, -.11), .027, .01, 'wood')
    a.capsule((-.07, -.27, -.11), (.16, -.27, -.11), .029, .025, 'gold')
    m.hand = (.11, .25, -.11)
    m.extra = dict(hand_limb='arm_r', waddle=.09, bob=0)
    return m


def leafling():
    m = BiomeModel('leafling', 1.3, EMBER, .04)
    b = m.part('body')
    b.chain([(0, .25, .05), (.10, .54, .03), (-.04, .84, .03)], .075, .11, 'bark')
    for i in range(16):
        a = math.tau * i / 7
        y = .05 + i * .066
        r = .18 + .10 * math.sin(math.pi * i / 15)
        leaf(b, (math.cos(a) * r, y, math.sin(a) * r), .16,
             ('red', 'orange', 'gold')[i % 3], -1 if i % 2 else 1)
    b.ellipsoid((0, .73, -.16), (.19, .14, .09), 'dark')
    for x in (-.085, .085):
        b.ellipsoid((x, .75, -.245), (.039, .048, .025), 'glow_heart')
    for i in range(3):
        p = m.part('leaf_' + str(i))
        leaf(p, (0, -.07, 0), .14, ('red', 'gold', 'orange')[i], (-1) ** i)
        m.joint('leaf_' + str(i), 'leaf_' + str(i),
                ((-.34, .27, .08), (.35, .64, .10), (-.21, 1.12, .03))[i], 'sway', (-1) ** i)
    m.hand = (0, .76, -.26)
    m.extra = dict(hover=.20, bob=.06, waddle=0, spin=.50)
    return m


def bramble_boar():
    m = BiomeModel('bramble_boar', 1.6, EMBER, .05, rough=('wood',))
    b = m.part('body')
    b.ellipsoid((0, .78, .10), (.40, .46, .64), 'wood')
    b.ellipsoid((0, .92, -.25), (.43, .44, .39), 'bark')
    for i in range(5):
        z = -.30 + i * .24
        b.chain([(-.29, 1.02, z), (-.19, 1.31, z + .08),
                 (.15, 1.32, z + .10), (.36, 1.02, z + .04)], .055, .045, 'bark')
        for s in (-1, 1):
            b.capsule((s * .20, 1.24, z + .06), (s * .33, 1.51 - .07 * (i % 2), z + .08),
                      .045, .007, 'cream')
            leaf(b, (s * .24, 1.19, z), .16, 'red' if i % 2 else 'gold', s)
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.29, .31, .29), 'wood')
    h.capsule((0, -.10, -.12), (0, -.15, -.47), .22, .17, 'wood')
    h.ellipsoid((0, -.14, -.48), (.19, .115, .06), 'bark')
    for s in (-1, 1):
        h.ellipsoid((s * .075, -.135, -.54), (.035, .045, .025), 'dark')
        h.triangle((s * .17, .15, .02), (s * .40, .30, .04), (s * .28, .02, -.03), .10, 'bark')
        h.ellipsoid((s * .22, .07, -.23), (.055, .045, .035), 'glow_ember')
        h.chain([(s * .17, -.20, -.32), (s * .34, -.18, -.42),
                 (s * .39, .02, -.44), (s * .33, .18, -.44)], .08, .01, 'cream')
    m.joint('head', 'head', (0, .85, -.57), 'head')
    animal_legs(m, .46, .29, -.31, .48, .105, 'wood', 'dark')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.17, .08, .14), (.23, .22, .08), (.13, .25, .04)], .038, .018, 'bark')
    m.joint('tail', 'tail', (0, .80, .71), 'tail')
    m.hand = (0, .70, -1.12)
    m.extra = dict(waddle=.10, bob=0)
    return m


def wickerfell():
    m = BiomeModel('wickerfell', 7, EMBER, .14, rough=('wood',))
    for form in ('base', 'kindled', 'ashen'):
        suffix = '' if form == 'base' else '_' + form
        wood = 'ash' if form == 'ashen' else 'wood'
        light = 'glow_heart' if form == 'kindled' else 'glow_ember'
        b = m.part('body' + suffix)
        b.capsule((0, 2.0, .21), (0, 4.88, .13), .32, .36, 'bark')
        b.ellipsoid((0, 4.03, -.17), (.49, .77, .39), light)
        b.ellipsoid((0, 4.13, -.40), (.25, .44, .16),
                    'glow_heart' if form == 'kindled' else 'glow_ember')
        # A real open wicker ribcage surrounds the small glowing heart.
        for s in (-1, 1):
            b.chain([(s * .44, 2.10, .06), (s * .71, 3.23, .02),
                     (s * .86, 4.49, .07), (s * .53, 4.97, .12)], .13, .11, wood)
            for i, y in enumerate((3.12, 3.48, 3.84, 4.20, 4.56)):
                b.chain([(s * .61, y + .12, .21), (s * .82, y, -.03),
                         (s * .52, y - .12, -.49), (s * .19, y - .18, -.60)], .095, .075, wood)
            b.capsule((s * .43, 2.11, -.05), (s * 1.06, 4.92, .17), .10, .13, wood)
            b.capsule((0, 4.85, .15), (s * 1.14, 4.89, .07), .18, .22, wood)
            for i in range(3):
                leaf(b, (s * (.38 + i * .18), 2.25 + i * .13, -.11), .27,
                     'red' if form != 'ashen' else 'bark', s)
        ring(b, (0, 2.65, .06), .58, .10, 'straw', n=16)
        if form == 'kindled':
            for i, x in enumerate((-.54, -.26, .05, .35, .60)):
                b.capsule((x, 4.56, .14), (x + .09, 5.29 + .23 * (i % 2), .21),
                          .16, .015, light)
            for s in (-1, 1):
                b.chain([(s * .73, 4.38, .04), (s * 1.02, 4.93, .04),
                         (s * .89, 5.58, .12)], .22, .02, 'glow_ember')
                b.capsule((s * .79, 4.62, -.13), (s * .98, 5.20, -.05),
                          .13, .015, 'glow_heart')
        if form == 'ashen':
            b.chain([(-.49, 3.40, -.42), (-.33, 3.60, -.58),
                     (-.12, 3.45, -.62), (.08, 3.70, -.62)], .05, .04, 'glow_ember')
        h = m.part('head' + suffix)
        h.ellipsoid((0, -.03, .02), (.43, .59, .34), wood)
        h.triangle((-.37, .19, -.25), (.37, .19, -.25), (0, -.58, -.39), .16, 'straw' if form != 'ashen' else 'ash')
        for s in (-1, 1):
            h.chain([(s * .29, .28, .05), (s * .64, .58, .12),
                     (s * .83, .94, .11), (s * .69, 1.24, .04)], .16, .025, wood)
            h.capsule((s * .65, .61, .12), (s * 1.02, .79, .10), .085, .015, wood)
            h.ellipsoid((s * .18, .035, -.36), (.11, .085, .06), 'dark')
            h.ellipsoid((s * .18, .035, -.41), (.065, .045, .035), light)
        if form == 'kindled':
            for s in (-1, 1):
                h.capsule((s * .68, .70, .10), (s * .70, 1.23, .04),
                          .10, .018, 'glow_ember')
        h.capsule((0, -.05, -.33), (0, -.34, -.45), .06, .025, 'bark')
    m.joint('head', 'head', (0, 5.75, -.05), 'head')
    j = m.part('jaw')
    j.chain([(-.25, .05, 0), (0, -.15, -.09), (.25, .05, 0)], .11, .09, 'bark')
    for x in (-.16, 0, .16):
        j.capsule((x, 0, -.10), (x, .14, -.10), .045, .02, 'straw')
    m.joint('jaw', 'jaw', (0, -.37, -.23), 'jaw', parent_limb='head')
    walker_legs(m, 2.30, .45, .24, 'wood', 'bark')
    for side in ('l', 'r'):
        s = -1 if side == 'l' else 1
        a = arm(m, side, (1.10, 4.85, .04), 1.70, .22, 'wood', 'bark')
        for dx in (-.13, .13):
            a.capsule((dx, -.04, .10), (dx + s * .08, -1.68, -.03), .06, .045, 'straw')
        for i in range(3):
            a.capsule((s * .05 + (i - 1) * .13, -1.60, -.08),
                      (s * .10 + (i - 1) * .20, -2.01 + .12 * (i % 2), -.12), .07, .025, 'bark')
        if side == 'r':
            a.capsule((.12, -4.48, -.21), (.12, .98, -.21), .09, .085, 'bark')
            a.chain([(.12, .83, -.21), (.70, 1.06, -.21), (1.45, .87, -.21),
                     (1.94, .43, -.21), (2.12, -.10, -.21)], .25, .018, 'iron')
            a.chain([(.22, .74, -.37), (.75, .87, -.37), (1.44, .65, -.37),
                     (1.99, .10, -.30)], .045, .025, 'gold')
    for s, side in ((-1, 'l'), (1, 'r')):
        c = m.part('cloth_' + side)
        c.chain([(0, 0, 0), (s * .19, -.80, .08), (-s * .03, -1.76, .18)], .13, .07, 'red')
        c.capsule((0, -.02, -.09), (s * .05, -1.55, .08), .03, .025, 'gold')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .54, 2.72, .19), 'cloth', -s)
    m.hand = (1.46, .70, -.21)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', waddle=.055, bob=0,
                   glow_strength=1.3,
                   variants={f: {p: p + '_' + f for p in ('body', 'head')}
                             for f in ('kindled', 'ashen')})
    return m


def marble_sentinel():
    m = BiomeModel('marble_sentinel', 2.8, PALE, .07)
    b = m.part('body')
    b.box((-.30, .95, -.20), (.30, 2.01, .22), 'marble')
    b.ellipsoid((0, 1.91, 0), (.42, .20, .25), 'ivory')
    for s in (-1, 1):
        b.capsule((s * .22, 1.96, -.24), (s * .20, 1.03, -.25), .038, .03, 'gold')
    b.chain([(-.23, 1.76, -.25), (-.06, 1.60, -.26), (-.15, 1.36, -.26),
             (.03, 1.20, -.26)], .027, .025, 'gold')
    walker_legs(m, 1.02, .21, .13, 'marble', 'shadow')
    cloak(m, (0, 2.03, .17), .36, 1.20, 'ivory', 'gold')
    h = m.part('head')
    h.ellipsoid((0, .01, .01), (.23, .35, .22), 'marble')
    h.box((-.21, -.20, -.23), (.21, .20, -.17), 'ivory')
    for x in (-.14, 0, .14):
        h.capsule((x, .19, -.215), (x * 1.05, -.27, -.25), .026, .022, 'shadow')
    h.box((-.17, .055, -.28), (.17, .10, -.23), 'gold')
    h.capsule((0, -.15, -.25), (.03, -.40, -.23), .12, .06, 'ivory')
    m.joint('head', 'head', (0, 2.39, -.04), 'head')
    arm(m, 'l', (.39, 1.97, 0), .69, .12, 'marble', 'ivory')
    a = arm(m, 'r', (.39, 1.97, 0), .69, .12, 'marble', 'ivory')
    a.capsule((.07, -1.80, -.12), (.07, .41, -.12), .045, .045, 'gold')
    a.triangle((-.045, .37, -.12), (.04, .70, -.12), (.19, .40, -.12), .095, 'marble')
    a.box((-.08, .35, -.19), (.17, .45, -.07), 'shadow')
    m.hand = (.07, .52, -.12)
    m.extra = dict(hand_limb='arm_r', waddle=.035, bob=0)
    return m


def pale_cultist():
    m = BiomeModel('pale_cultist', 1.9, PALE, .05)
    b = m.part('body')
    b.capsule((0, .67, .01), (0, 1.30, 0), .25, .22, 'ivory')
    b.ellipsoid((0, .65, .02), (.32, .23, .25), 'ivory')
    for s in (-1, 1):
        b.capsule((s * .13, 1.35, -.14), (s * .21, .44, -.17), .045, .045, 'violet')
    b.box((-.25, .88, -.20), (.25, .98, .18), 'violet')
    walker_legs(m, .48, .16, .075, 'ivory', 'shadow')
    cloak(m, (0, 1.36, .15), .26, .96, 'ivory', 'violet')
    h = m.part('head')
    hood(h, (0, 0, 0), .23, 'ivory', 'dark', point=.08)
    for s in (-1, 1):
        h.capsule((s * .16, .12, -.11), (s * .15, -.15, -.15), .025, .024, 'violet')
        h.ellipsoid((s * .072, .018, -.235), (.028, .025, .022), 'glow_violet')
    m.joint('head', 'head', (0, 1.62, -.03), 'head')
    arm(m, 'l', (.25, 1.31, 0), .47, .085, 'ivory', 'shadow')
    a = m.part('arm_r')
    a.chain([(0, 0, 0), (.10, -.28, -.04), (.10, -.29, -.28)], .095, .075, 'ivory')
    a.ellipsoid((.10, -.28, -.28), (.085, .06, .085), 'shadow')
    a.ellipsoid((.10, -.20, -.30), (.16, .025, .13), 'gold')
    a.capsule((.10, -.18, -.30), (.10, .13, -.30), .065, .06, 'violet')
    a.capsule((.10, .15, -.30), (.12, .33, -.29), .072, .01, 'glow_violet')
    a.capsule((.105, .19, -.34), (.11, .26, -.33), .027, .008, 'glow_gold')
    m.joint('arm_r', 'arm_r', (.25, 1.31, 0), 'arm', -1, throws=True)
    m.hand = (.10, .27, -.30)
    m.extra = dict(hand_limb='arm_r', waddle=.03, bob=0)
    return m


def bone_jackal():
    m = BiomeModel('bone_jackal', 1.1, PALE, .035)
    b = m.part('body')
    b.chain([(0, .56, .42), (0, .64, .10), (0, .68, -.27)], .065, .09, 'ivory')
    b.ellipsoid((0, .56, .37), (.16, .14, .14), 'marble')
    for z in (-.20, .02, .24):
        for s in (-1, 1):
            b.chain([(0, .64, z), (s * .17, .57, z), (s * .18, .43, z),
                     (s * .08, .36, z - .03)], .026, .020, 'ivory')
    b.capsule((0, .58, -.25), (0, .79, -.36), .14, .13, 'marble')
    ring(b, (0, .72, -.33), .16, .045, 'gold', n=18)
    b.ellipsoid((0, .69, -.49), (.055, .07, .03), 'glow_violet')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.17, .16, .18), 'ivory')
    h.capsule((0, -.07, -.12), (0, -.08, -.38), .11, .055, 'ivory')
    h.ellipsoid((0, -.07, -.40), (.055, .045, .04), 'dark')
    for s in (-1, 1):
        h.capsule((s * .105, .08, .025), (s * .16, .36, .06), .07, .02, 'ivory')
        h.ellipsoid((s * .12, .015, -.14), (.066, .063, .035), 'dark')
        h.ellipsoid((s * .13, .015, -.171), (.028, .032, .02), 'glow_violet')
        h.capsule((s * .07, -.09, -.25), (s * .07, -.18, -.25), .025, .008, 'ivory')
    m.joint('head', 'head', (0, .78, -.43), 'head')
    animal_legs(m, .46, .14, -.22, .35, .045, 'ivory', 'marble')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.05, -.07, .22), (.10, -.21, .40)], .045, .015, 'ivory')
    for i in range(3):
        t.ellipsoid((i * .03, -.02 - i * .055, .08 + i * .10), (.055, .055, .055), 'gold')
    m.joint('tail', 'tail', (0, .59, .45), 'tail')
    m.hand = (0, .70, -.84)
    m.extra = dict(waddle=.05, bob=0)
    return m


def dust_shade():
    m = BiomeModel('dust_shade', 2, PALE, .055)
    b = m.part('body')
    b.chain([(0, 1.24, .05), (-.11, .91, .09), (.14, .52, .11),
             (-.14, .19, .20)], .28, .025, 'sand')
    for s in (-1, 1):
        b.chain([(s * .17, 1.27, -.05), (s * .28, .91, .01), (s * .11, .57, .09)],
                .07, .025, 'shadow')
    h = m.part('head')
    h.ellipsoid((0, 0, .035), (.23, .32, .20), 'sand')
    h.ellipsoid((0, -.015, -.12), (.20, .28, .10), 'marble')
    for s in (-1, 1):
        h.ellipsoid((s * .08, .04, -.214), (.043, .065, .025), 'dark')
        h.ellipsoid((s * .08, .045, -.238), (.021, .035, .015), 'glow_violet')
    h.capsule((0, .02, -.22), (0, -.09, -.24), .035, .02, 'ivory')
    h.ellipsoid((0, -.16, -.20), (.032, .05, .025), 'violet')
    h.chain([(-.12, .20, -.19), (-.02, .08, -.23), (-.06, -.04, -.23)], .017, .014, 'gold')
    m.joint('head', 'head', (0, 1.65, -.01), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = m.part('arm_' + side)
        a.chain([(0, 0, 0), (s * .23, -.12, -.04), (s * .32, -.39, -.13),
                 (s * .21, -.58, -.19)], .12, .025, 'sand')
        for i in range(3):
            a.capsule((s * .28 + (i - 1) * .045, -.40, -.15),
                      (s * .25 + (i - 1) * .07, -.65 + i * .035, -.21), .025, .008, 'ivory')
        m.joint('arm_' + side, 'arm_' + side, (s * .22, 1.29, .02), 'arm', -s, throws=s > 0)
    for i, (x, y, z) in enumerate(((-.25, .15, .07), (.31, .34, .04), (-.34, .69, .09), (.28, 1.05, .13))):
        p = m.part('dust_' + str(i))
        p.ellipsoid((0, 0, 0), (.05, .04, .04), 'sand')
        m.joint('dust_' + str(i), 'dust_' + str(i), (x, y, z), 'sway', (-1) ** i)
    m.hand = (.26, -.53, -.18)
    m.extra = dict(hand_limb='arm_r', hover=.18, waddle=0, bob=.06)
    return m


def mosaic_crawler():
    m = BiomeModel('mosaic_crawler', .9, PALE, .03)
    b = m.part('body')
    b.ellipsoid((0, .40, .06), (.32, .20, .45), 'dark')
    for s in (-1, 1):
        b.ellipsoid((s * .15, .54, .09), (.22, .28, .43), 'gold')
        # Broad inset tiles sit on the curved shell; fine dark grout stays visible.
        for i, z in enumerate((-.17, .02, .21, .36)):
            for j in range(2):
                x = s * (.10 + j * .17)
                inside = 1 - ((abs(x) - .15) / .22) ** 2 - ((z - .09) / .43) ** 2
                y = .54 + .28 * math.sqrt(max(.02, inside))
                b.box((x - .063, y - .045, z - .071), (x + .063, y + .046, z + .071),
                      'blue' if (i + j) % 4 else 'ivory')
    b.chain([(-.18, .80, -.19), (-.07, .79, -.06), (-.16, .81, .08),
             (-.06, .80, .21)], .015, .014, 'dark')
    b.capsule((0, .72, -.30), (0, .79, .41), .024, .022, 'gold')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.22, .16, .18), 'gold')
    for s in (-1, 1):
        h.ellipsoid((s * .14, .045, -.14), (.043, .041, .03), 'glow_violet')
        h.chain([(s * .08, -.03, -.13), (s * .18, -.07, -.28),
                 (s * .06, -.065, -.32)], .04, .018, 'ivory')
        h.chain([(s * .12, .10, -.03), (s * .22, .27, -.12),
                 (s * .31, .29, -.18)], .025, .014, 'gold')
    m.joint('head', 'head', (0, .39, -.42), 'head')
    for i, z in enumerate((-.25, .05, .32)):
        for s, side in ((-1, 'l'), (1, 'r')):
            name = f'leg_{side}_{i}'
            p = m.part(name)
            p.chain([(0, 0, 0), (s * .22, .025, .04 * (i - 1)),
                     (s * .32, -.25, .07 * (i - 1))], .05, .023, 'gold')
            m.joint(name, name, (s * .26, .28, z), 'leg', (-1) ** (i + (s > 0)), amount=.4)
    m.hand = (0, .38, -.75)
    m.extra = dict(waddle=.045, bob=0)
    return m


def aldamar():
    m = BiomeModel('aldamar', 8, PALE, .16)
    for form in ('base', 'awakened', 'shattered'):
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        # A stepped throne-like silhouette grows out of his back and hips.
        b.box((-1.17, 1.15, .23), (1.17, 4.90, .86), 'shadow')
        for s in (-1, 1):
            b.box((s * 1.05 - .23, 1.02, .12), (s * 1.05 + .23, 5.52, .83), 'marble')
            b.ellipsoid((s * 1.05, 5.53, .47), (.29, .22, .37), 'gold')
        b.box((-.85, 2.34, -.49), (.85, 5.53, .49), 'marble')
        b.ellipsoid((0, 5.49, .04), (1.33, .38, .71), 'marble')
        b.box((-.60, 1.46, -.64), (.60, 4.92, -.46), 'ivory')
        for s in (-1, 1):
            b.capsule((s * .56, 5.44, -.55), (s * .47, 1.52, -.69), .09, .075, 'gold')
        paths = [[(-.51, 5.20, -.61), (-.16, 4.67, -.68), (-.33, 4.12, -.69),
                  (.16, 3.72, -.69), (.02, 3.13, -.70)],
                 [(.72, 4.82, -.54), (.39, 4.40, -.66), (.56, 4.02, -.66)],
                 [(-.48, 2.95, -.69), (-.12, 2.49, -.72), (-.28, 2.06, -.72)]]
        for path in paths[:1 if form == 'base' else 3]:
            b.chain(path, .065 if form != 'shattered' else .11, .055, 'violet')
            b.chain([(x, y, z - .05) for x, y, z in path], .035 if form != 'shattered' else .07,
                    .025 if form != 'shattered' else .05, 'glow_violet')
        if form != 'base':
            b.ellipsoid((0, 4.49, -.74), (.23, .31, .09), 'glow_violet')
        if form == 'shattered':
            for s in (-1, 1):
                for i in range(3):
                    x = s * (1.04 + .20 * (i % 2))
                    b.box((x - .13, 3.0 + i * .58, -.36),
                          (x + .13, 3.27 + i * .58, -.12), 'ivory')
        h = m.part('head' + suffix)
        h.ellipsoid((0, .08, .02), (.57, .78, .49), 'marble')
        h.ellipsoid((0, -.08, -.32), (.46, .61, .24), 'ivory')
        # Long stone veil covers the face; narrow lit eyes show through its folds.
        for x in (-.33, -.11, .11, .33):
            h.capsule((x, .51, -.42), (x * 1.11, -.58, -.48), .065, .055, 'marble')
        h.capsule((0, .35, -.57), (0, -.30, -.61), .075, .045, 'ivory')
        for s in (-1, 1):
            h.box((s * .19 - .095, .05, -.60), (s * .19 + .095, .135, -.51), 'violet')
            if form != 'base':
                h.box((s * .19 - .065, .068, -.635), (s * .19 + .065, .11, -.57), 'glow_violet')
        ring(h, (0, .58, .03), .56, .085, 'gold', n=24)
        for x, height in ((-.45, .88), (-.23, 1.03), (0, 1.15), (.23, 1.03), (.45, .88)):
            h.box((x - .065, .57, -.13), (x + .065, height, .03), 'gold')
        if form == 'shattered':
            h.chain([(-.37, .45, -.50), (-.18, .23, -.61), (-.31, -.06, -.61),
                     (-.07, -.34, -.63)], .055, .045, 'glow_violet')
    m.joint('head', 'head', (0, 6.35, -.10), 'head')
    j = m.part('jaw')
    j.ellipsoid((0, -.12, -.04), (.34, .22, .22), 'ivory')
    for x in (-.21, 0, .21):
        j.capsule((x, -.11, -.14), (x * .8, -.52, -.03), .09, .025, 'marble')
    m.joint('jaw', 'jaw', (0, -.44, -.34), 'jaw', parent_limb='head')
    for s, side in ((-1, 'l'), (1, 'r')):
        p = m.part('leg_' + side)
        p.chain([(0, 0, 0), (s * .10, -.75, -.67),
                 (s * .10, -1.98, -.77)], .38, .28, 'marble')
        p.ellipsoid((s * .10, -.78, -.72), (.40, .36, .33), 'ivory')
        p.box((-.30, -2.24, -1.31), (.50, -2.02, -.37), 'shadow')
        p.capsule((s * .10, -.66, -1.01), (s * .10, -1.02, -1.04), .09, .06, 'gold')
        m.joint('leg_' + side, 'leg_' + side, (s * .67, 2.24, .01), 'leg', -s, amount=.55)
    for side in ('l', 'r'):
        s = -1 if side == 'l' else 1
        a = arm(m, side, (1.38, 5.34, .03), 2.02, .37, 'marble', 'ivory')
        a.box((-.39, -1.69, -.39), (.39, -1.31, .30), 'gold')
        a.chain([(s * .10, -.24, -.34), (-s * .08, -.65, -.40),
                 (s * .12, -1.04, -.40)], .05, .035, 'glow_violet')
        for i in range(3):
            a.capsule(((i - 1) * .19, -1.93, -.24),
                      ((i - 1) * .23, -2.38 + .08 * (i % 2), -.26), .09, .055, 'ivory')
    c = m.part('cloth')
    c.box((-.48, -.11, -.04), (.48, 0, .04), 'ivory')
    # Separate royal tabard articulates below the gold belt.
    c.triangle((-.48, 0, 0), (.48, 0, 0), (-.54, -1.73, .15), .16, 'ivory')
    c.triangle((.48, 0, 0), (.54, -1.73, .15), (-.54, -1.73, .15), .16, 'ivory')
    c.capsule((0, -.15, -.10), (0, -1.69, .06), .06, .045, 'gold')
    m.joint('cloth', 'cloth', (0, 2.10, -.74), 'cloth')
    halo = m.part('halo')
    for i in range(11):
        a = math.radians(-25 + 230 * i / 10)
        x, y = math.cos(a) * 1.86, math.sin(a) * 1.58
        halo.capsule((x * .95, y * .95, 0), (x * 1.10, y * 1.10, .04), .14, .11,
                     'marble' if i % 2 else 'ivory')
        halo.ellipsoid((x, y, -.15), (.075, .075, .035), 'glow_violet')
    m.joint('halo', 'halo', (0, 6.36, .33), 'sway')
    m.hand = (.10, -2.17, -.31)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', waddle=.025, bob=0,
                   glow_strength=1.2,
                   variants={f: {p: p + '_' + f for p in ('body', 'head')}
                             for f in ('awakened', 'shattered')})
    return m


BUILDERS = {f.__name__: f for f in (
    moor_wolf, moon_wisp, heath_stalker, menhir_golem, moon_hare, howlmother,
    harvest_scarecrow, ember_fox, acorn_knight, leafling, bramble_boar, wickerfell,
    marble_sentinel, pale_cultist, bone_jackal, dust_shade, mosaic_crawler, aldamar,
)}
LOOKS = {
    'moor_wolf': 'Silver fur, frost mane, blue eyes',
    'moon_wisp': 'Sad moonflame and drifting sparks',
    'heath_stalker': 'Antlered skull, indigo cloak, longbow',
    'menhir_golem': 'Walking menhir with blue rune seams',
    'moon_hare': 'Pale long-eared hare, crescent brow',
    'howlmother': 'Crescent mane and ghost cubs',
    'harvest_scarecrow': 'Pumpkin grin, straw cuffs, sickle',
    'ember_fox': 'Red fox with a fiery leaf plume',
    'acorn_knight': 'Acorn cap, twig blade, leaf shield',
    'leafling': 'Red and gold spiral, luminous eyes',
    'bramble_boar': 'Curved tusks and thorny leaf thicket',
    'wickerfell': 'Horned wicker cage, heart, scythe',
    'marble_sentinel': 'Veiled statue, gold seams, broken spear',
    'pale_cultist': 'Ivory hood, violet trim and candle',
    'bone_jackal': 'Open ribcage and pale gold collar',
    'dust_shade': 'Drifting sand, cracked marble mask',
    'mosaic_crawler': 'Blue and gold tiled shell, six legs',
    'aldamar': 'Veiled marble king and shard halo',
}


def assemble(folder, phase=None):
    """Runtime rest pose, including child jaws and actual phase mesh swaps."""
    rig = json.loads((folder / 'rig.json').read_text())
    swaps = rig.get('variants', {}).get(phase, {})

    def origin(name):
        spec = rig['limbs'][name]
        parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
        return tuple(spec['pivot'][i] + parent[i] for i in range(3))

    data = {}
    for base, at in [('body', (0, 0, 0))] + [(s['part'], origin(n)) for n, s in rig['limbs'].items()]:
        name = swaps.get(base, base)
        info = rig['parts'][name]
        for suffix, glow in (('', False), ('_glow', True)):
            if (glow and not info.get('glow')) or (not glow and info.get('solid') is False):
                continue
            for pos, rgb in read_vox(folder / (name + suffix + '.vox')).items():
                data[tuple(pos[i] + info['frame_min'][i] + at[i] for i in range(3))] = (rgb, glow)
    return data, rig


def validate(folder):
    data, rig = assemble(folder)
    expected = round(rig['model_height'] / rig['voxel_size'])
    for phase in (None, *rig.get('variants', {})):
        vox, _ = assemble(folder, phase)
        assert min(p[1] for p in vox) == 0, f'{folder.name} {phase}: floor'
        assert max(p[1] for p in vox) + 1 == expected, f'{folder.name} {phase}: height'
        assert len({rgb for rgb, _ in vox.values()}) >= 6
    for swaps in rig.get('variants', {}).values():
        for base, alternate in swaps.items():
            for field in ('frame_min', 'frame_size'):
                assert rig['parts'][base][field] == rig['parts'][alternate][field]
    combined = read_vox(folder / 'model.vox')
    minimum = tuple(min(p[i] for p in data) for i in range(3))
    normalized = {tuple(p[i] - minimum[i] for i in range(3)): rgb for p, (rgb, _) in data.items()}
    assert combined == normalized, f'{folder.name}: combined rest pose mismatch'
    roles = [s['role'] for s in rig['limbs'].values()]
    if folder.name in ('moon_wisp', 'leafling', 'dust_shade'):
        assert 'leg' not in roles
    else:
        assert roles.count('leg') in (2, 4, 6)
    if rig.get('animation_style') == 'cantor':
        assert {'head', 'jaw', 'arm', 'cloth', 'leg'} <= set(roles)
    return len(data)


def sheet(names, path):
    font = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 23)
    small = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 15)
    title = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 32)
    cards = [(name, None) for name in names]
    cards += [(name, phase) for name in names
              for phase in json.loads((ROOT / 'creatures' / name / 'rig.json').read_text()).get('variants', {})]
    columns, cw, ch = 6, 360, 455
    rows = math.ceil(len(cards) / columns)
    result = Image.new('RGB', (columns * cw, rows * ch + 70), '#151b24')
    d = ImageDraw.Draw(result)
    d.text((18, 12), 'Moonmoor / Emberleaf / The Pale Ruins', font=title, fill='#eee5cf', stroke_width=1)
    for i, (name, phase) in enumerate(cards):
        x, y = i % columns * cw, i // columns * ch + 70
        data, rig = assemble(ROOT / 'creatures' / name, phase)
        label = name.replace('_', ' ').title() if phase is None else name.title() + ' - ' + phase.replace('_', ' ')
        d.text((x + 10, y + 3), label, font=font, fill='#eee5cf', stroke_width=1)
        d.text((x + 11, y + 35), f"{rig['model_height']:g} m" + (' / phase' if phase else ''), font=small, fill='#a6b8ca')
        result.paste(render(data, 354, 270, yaw=35), (x + 3, y + 60))
        for yaw, dx in ((0, 3), (105, 180)):
            # The renderer's default margins leave a tiny figure in a short
            # view. Fit these front/side checks with a smaller fixed margin.
            a, tilt = math.radians(yaw), math.radians(28)
            right = (math.cos(a), 0, math.sin(a))
            up = (-math.sin(a) * math.sin(tilt), math.cos(tilt), math.cos(a) * math.sin(tilt))
            px = [sum(p[k] * right[k] for k in range(3)) for p in data]
            py = [sum(p[k] * up[k] for k in range(3)) for p in data]
            scale = min(154 / (max(px) - min(px) + 3), 86 / (max(py) - min(py) + 3))
            result.paste(render(data, 174, 100, yaw=yaw, scale=scale), (x + dx, y + 333))
        d.text((x + 8, y + 435), LOOKS[name], font=small, fill='#d0c4ad')
    path.parent.mkdir(parents=True, exist_ok=True)
    result.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', help='Creature ids, or all eighteen')
    parser.add_argument('--sheet', type=Path, help='Render creatures and all boss phases')
    args = parser.parse_args()
    names = args.names or list(BUILDERS)
    if set(names) - BUILDERS.keys():
        parser.error('Unknown creature ids: ' + ', '.join(sorted(set(names) - BUILDERS.keys())))
    # Check every target before writing the first file.
    for name in names:
        check_owned(ROOT / 'creatures' / name)
    for name in names:
        model = BUILDERS[name]()
        folder = model.save()
        count = validate(folder)
        print(f'{name}: {model.height:g} m, {count} voxels, {len(model.limbs)} limbs', flush=True)
    if args.sheet:
        sheet(names, args.sheet)
        print(f'Preview: {args.sheet}', flush=True)


if __name__ == '__main__':
    main()
