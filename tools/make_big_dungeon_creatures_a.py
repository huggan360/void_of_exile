#!/usr/bin/env python3
"""Moonhollow and Thornhall Manor: original chunky voxel creatures.

    python3 tools/make_big_dungeon_creatures_a.py
    python3 tools/make_big_dungeon_creatures_a.py --sheet tmp_review/dungeons/creatures_a.png

Only this generator's fourteen creature folders and the requested sheet are
written. Boss phase parts share frames and jaws follow their head joints.
"""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, hood, ring
from make_creatures import fit_frame, write_vox
from make_dungeon_creatures_cathedral_sepulchre import gown
from preview_voxel_batch import ROOT, read_vox, render


SOURCE = 'tools/make_big_dungeon_creatures_a.py'
MOON = {
    'silver': (193, 211, 229), 'mist': (119, 170, 207),
    'indigo': (52, 53, 98), 'night': (23, 28, 44),
    'iron': (76, 91, 116), 'brass': (168, 121, 64),
    'paper': (224, 185, 115), 'glow_moon': (179, 231, 255),
    'glow_amber': (255, 192, 83),
}
THORN = {
    'crimson': (143, 35, 48), 'wine': (68, 25, 36),
    'straw': (191, 143, 71), 'wicker': (101, 65, 35),
    'night': (29, 25, 33), 'ivory': (221, 207, 168),
    'steel': (153, 164, 171), 'wax': (229, 193, 131),
    'glow_fire': (255, 126, 38), 'glow_eye': (255, 212, 113),
}


class DungeonModel(Model):
    """Model API with exact occupied height and non-destructive workshop export.

    Fit voxel volumes, not centers, to avoid opening horizontal holes. Fit
    variants with the same transform and export each swap family in one frame.
    Existing unrelated assets are refused; no file cleanup is performed.
    """
    def __init__(self, name, height, palette, vs=.05, rough=()):
        super().__init__(name, vs, palette, rough)
        self.height = height

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated existing folder: {folder}')
        raw = {name: p.voxels(hollow_above=6000) for name, p in self.parts.items()}
        assert all(raw.values()), f'{self.name}: empty geometry'

        def origin(name):
            spec = self.limbs[name]
            parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
            assert not spec.get('yaw')
            return tuple(parent[i] + spec['pivot'][i] for i in range(3))

        origins = {name: origin(name) for name in self.limbs}
        pivots = {'body': (0, 0, 0)}
        pivots.update({s['part']: origins[n] for n, s in self.limbs.items()})
        for swaps in self.extra.get('variants', {}).values():
            for base, alternate in swaps.items():
                pivots[alternate] = pivots[base]
        assert raw.keys() == pivots.keys()
        ys = [pos[1] + pivots[name][1] for name, vox in raw.items() for pos in vox]
        low, high = min(ys), max(ys)
        count = round(self.height / self.vs)

        def fit_y(y):
            return round((y - low) * (count - 1) / (high - low))

        fitted_pivots = {name: (p[0], fit_y(p[1]), p[2]) for name, p in pivots.items()}
        fitted_pivots['body'] = (0, 0, 0)
        painted = {}
        for name, vox in raw.items():
            old, new = pivots[name], fitted_pivots[name]
            fitted = {}
            for (x, y, z), color in vox.items():
                start = math.floor((y + old[1] - low) * count / (high - low + 1))
                stop = math.ceil((y + old[1] - low + 1) * count / (high - low + 1))
                for yy in range(start, stop):
                    fitted[(x, yy - new[1], z)] = color
            painted[name] = self._shade(fitted)
        for name, spec in self.limbs.items():
            new = fitted_pivots[spec['part']]
            parent = fitted_pivots[self.limbs[spec['parent_limb']]['part']] if spec.get('parent_limb') else (0, 0, 0)
            spec['pivot'] = [new[i] - parent[i] for i in range(3)]
        if self.extra.get('hand_limb'):
            name = self.limbs[self.extra['hand_limb']]['part']
            hand = [round(self.hand[0] / self.vs),
                    fit_y(round(self.hand[1] / self.vs) + pivots[name][1]) - fitted_pivots[name][1],
                    round(self.hand[2] / self.vs)]
        else:
            hand = [round(self.hand[0] / self.vs), fit_y(round(self.hand[1] / self.vs)),
                    round(self.hand[2] / self.vs)]
        rig = dict(voxel_size=self.vs, parts={}, limbs=self.limbs, hand=hand,
                   art_source=SOURCE, art_height_m=self.height, **self.extra)
        groups = {name: {name} for name in painted}
        for swaps in rig.get('variants', {}).values():
            for base, alternate in swaps.items():
                groups[base].add(alternate)
        frames = {}
        for base, names in groups.items():
            if any(base in s.values() for s in rig.get('variants', {}).values()):
                continue
            union = {pos: c for name in names for pos, c in painted[name].items()}
            minimum, size = fit_frame(union)
            minimum, size = tuple(c - 1 for c in minimum), tuple(c + 2 for c in size)
            assert max(size) <= 256
            frames.update({name: (minimum, size) for name in names})
        folder.mkdir(parents=True, exist_ok=True)
        palette = self._full_palette()
        for name, vox in painted.items():
            minimum, size = frames[name]
            info = dict(frame_min=list(minimum))
            for glow, suffix in ((False, ''), (True, '_glow')):
                data = {p: c for p, c in vox.items() if c.startswith('glow') == glow}
                if data:
                    write_vox(str(folder / (name + suffix + '.vox')), data, palette, minimum, size)
                    if glow:
                        info['glow'] = True
                elif not glow:
                    info['solid'] = False
            rig['parts'][name] = info
        full = dict(painted['body'])
        for spec in self.limbs.values():
            name = spec['part']
            at = fitted_pivots[name]
            full.update({tuple(p[i] + at[i] for i in range(3)): c for p, c in painted[name].items()})
        minimum, size = fit_frame(full)
        assert max(size) <= 256
        write_vox(str(folder / 'model.vox'), full, palette, minimum, size)
        (folder / 'rig.json').write_text(json.dumps(rig, indent=2) + '\n')
        return folder


def eyes(p, gap, y, z, glow, radius=.035, dark='night'):
    for s in (-1, 1):
        p.ellipsoid((s * gap, y, z), (radius * 1.55, radius * 1.35, radius), dark)
        p.ellipsoid((s * gap, y, z - radius * .65), (radius, radius * .65, radius * .7), glow)


def boots(m, hip, spread, r, color):
    for s, side in ((-1, 'l'), (1, 'r')):
        p = m.part('leg_' + side)
        p.capsule((0, 0, 0), (0, -hip + r, 0), r, r * .8, color)
        p.box((-r, -hip, -r * 1.65), (r, -hip + r, r), color)
        m.joint('leg_' + side, 'leg_' + side, (s * spread, hip, 0), 'leg', -s)


def arm(m, side, shoulder, length, r, cloth, hand):
    s = -1 if side == 'l' else 1
    p = m.part('arm_' + side)
    p.chain([(0, 0, 0), (s * .06, -length * .5, -.01),
             (s * .09, -length, -.10)], r, r * .72, cloth)
    p.ellipsoid((s * .09, -length, -.10), (r * .9, r * 1.1, r), hand)
    m.joint('arm_' + side, 'arm_' + side, (s * shoulder[0], shoulder[1], shoulder[2]),
            'arm', -s, throws=s > 0)
    return p


def lantern(p, at, r, moon=False):
    x, y, z = at
    frame, paper = ('iron', 'glow_moon') if moon else ('brass', 'paper')
    light = 'glow_moon' if moon else 'glow_amber'
    p.box((x - r, y - r, z - r * .75), (x + r, y + r, z + r * .75), paper)
    for yy in (y - r, y + r):
        p.box((x - r * 1.12, yy - r * .12, z - r * .88),
              (x + r * 1.12, yy + r * .12, z + r * .88), frame)
    for xx in (-1, 1):
        p.capsule((x + xx * r, y - r, z - r * .79),
                  (x + xx * r, y + r, z - r * .79), r * .09, r * .09, frame)
    for yy in (-.55, 0, .55):
        p.box((x - r, y + yy * r - r * .04, z - r * .83),
              (x + r, y + yy * r + r * .04, z - r * .74), frame)
    p.ellipsoid((x, y, z - r * .80), (r * .38, r * .64, r * .08), light)
    ring(p, (x, y + r * 1.42, z), r * .36, r * .09, frame, axis='z', n=12)


def bell(p, at, r, metal, dark, glow):
    x, y, z = at
    p.capsule((x, y + r * .4, z), (x, y - r * .35, z), r * .38, r * .8, metal)
    p.ellipsoid((x, y - r * .4, z), (r, r * .17, r), metal)
    p.ellipsoid((x, y - r * .55, z), (r * .73, r * .09, r * .73), dark)
    p.capsule((x, y - r * .5, z), (x, y - r * .85, z), r * .12, r * .15, glow)


def flame(p, at, size):
    x, y, z = at
    p.chain([(x, y, z), (x - size * .08, y + size * .5, z),
             (x + size * .12, y + size, z)], size * .23, .01, 'glow_fire')
    p.capsule((x, y, z - size * .08), (x, y + size * .55, z - size * .08),
              size * .12, .01, 'glow_eye')


def hollow_villager():
    m = DungeonModel('hollow_villager', 1.7, MOON)
    b = m.part('body')
    gown(b, 1.13, .23, .19, .31, 'mist', 'silver', folds=5)
    for s in (-1, 1):
        b.capsule((s * .19, .40, .02), (s * .28, .04, .12), .10, .012, 'mist')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.19, .22, .16), 'mist')
    eyes(h, .07, .02, -.17, 'glow_moon')
    h.chain([(-.10, .17, .02), (-.05, .32, .04), (.13, .35, .02),
             (.25, .25, -.01)], .14, .035, 'indigo')
    h.ellipsoid((.25, .22, -.01), (.065, .07, .065), 'silver')
    h.box((-.18, .13, -.13), (.18, .19, .12), 'silver')
    m.joint('head', 'head', (0, 1.31, -.01), 'head')
    arm(m, 'l', (.24, 1.09, 0), .40, .075, 'mist', 'silver')
    a = arm(m, 'r', (.24, 1.09, 0), .35, .075, 'mist', 'silver')
    a.capsule((.09, -.34, -.10), (.13, -.43, -.15), .025, .025, 'iron')
    lantern(a, (.13, -.65, -.15), .15)
    m.hand = (.13, -.65, -.15)
    m.extra = dict(hand_limb='arm_r', hover=.17, bob=.04, waddle=0)
    return m


def lantern_ghoul():
    m = DungeonModel('lantern_ghoul', 2.0, MOON)
    b = m.part('body')
    b.chain([(0, .68, .10), (0, 1.06, .10), (0, 1.42, .18)], .17, .25, 'indigo')
    for y in (.91, 1.07, 1.23):
        b.capsule((-.18, y, -.075), (.18, y, -.075), .033, .033, 'mist')
    boots(m, .72, .14, .07, 'night')
    h = m.part('head')
    lantern(h, (0, 0, 0), .25)
    eyes(h, .10, .035, -.225, 'glow_amber', .042)
    h.box((-.08, -.13, -.23), (.08, -.08, -.19), 'night')
    m.joint('head', 'head', (0, 1.67, -.04), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = arm(m, side, (.25, 1.39, .05), .76, .055, 'mist', 'silver')
        for i in range(3):
            a.capsule((s * .09 + (i - 1) * .04, -.76, -.11),
                      (s * .12 + (i - 1) * .06, -.92, -.17), .023, .012, 'silver')
    m.extra = dict(hand_limb='arm_r', waddle=.12, bob=.01)
    m.hand = (.12, -.9, -.17)
    return m


def moon_moth():
    m = DungeonModel('moon_moth', 1.2, MOON, .04)
    b = m.part('body')
    b.ellipsoid((0, .48, 0), (.14, .32, .14), 'indigo')
    b.ellipsoid((0, .66, -.06), (.21, .18, .17), 'silver')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.14, .13, .13), 'silver')
    eyes(h, .085, .01, -.12, 'glow_moon', .033)
    for s in (-1, 1):
        h.chain([(s * .05, .10, 0), (s * .13, .27, -.02), (s * .25, .31, -.03)],
                .022, .035, 'mist')
        w = m.part('wing_' + ('l' if s < 0 else 'r'))
        w.ellipsoid((s * .40, .15, .02), (.49, .37, .065), 'indigo')
        w.ellipsoid((s * .40, .16, -.015), (.42, .31, .07), 'silver')
        w.ellipsoid((s * .34, -.27, .05), (.36, .28, .07), 'mist')
        w.ellipsoid((s * .52, .16, -.09), (.14, .16, .035), 'indigo')
        # A silver crescent ocellus instead of a butterfly's round spot.
        w.chain([(s * .56, .27, -.12), (s * .44, .23, -.13),
                 (s * .42, .10, -.13), (s * .55, .04, -.12)], .035, .015, 'glow_moon')
        w.capsule((s * .14, -.18, -.025), (s * .55, -.40, -.025), .024, .015, 'silver')
        name = 'wing_' + ('l' if s < 0 else 'r')
        m.joint(name, name, (s * .12, .58, .02), 'wing', -s)
    m.joint('head', 'head', (0, .83, -.08), 'head')
    m.extra = dict(hand_limb='head', hover=.35, bob=.055, waddle=0, flap_rate=4.5)
    m.hand = (0, 0, -.14)
    return m


def hound(name, height, wicker=False):
    palette = THORN if wicker else MOON
    m = DungeonModel(name, height, palette, .05, rough=('wicker',) if wicker else ())
    skin, trim, eye = ('wicker', 'straw', 'glow_fire') if wicker else ('night', 'iron', 'glow_moon')
    b = m.part('body')
    b.ellipsoid((0, .65, .08), (.27, .30, .60), skin)
    b.ellipsoid((0, .77, -.34), (.29, .34, .27), skin)
    if wicker:
        for z in (-.34, -.12, .10, .32, .52):
            for s in (-1, 1):
                b.chain([(0, .94, z), (s * .25, .78, z + .05),
                         (s * .24, .52, z + .09)], .035, .035, trim)
        for s in (-1, 1):
            b.capsule((s * .255, .69, -.32), (s * .255, .69, .53), .025, .025, trim)
        b.ellipsoid((0, .78, -.57), (.145, .17, .055), 'night')
        b.ellipsoid((0, .78, -.62), (.095, .12, .035), eye)
    else:
        for z in (-.20, .02, .24, .46):
            b.triangle((-.06, .89, z), (0, 1.09, z + .05), (.06, .89, z + .10), .07, 'iron')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.22, .23, .24), skin)
    h.ellipsoid((0, -.09, -.24), (.17, .13, .22), skin)
    h.box((-.095, -.075, -.45), (.095, .01, -.37), trim)
    eyes(h, .14, .055, -.19, eye, .038)
    for s in (-1, 1):
        h.triangle((s * .08, .16, -.05), (s * .22, .43, .04),
                   (s * .24, .10, .07), .10, trim)
        h.capsule((s * .12, -.14, -.30), (s * .12, -.23, -.32), .027, .008, trim)
    if wicker:
        for x in (-.09, .09):
            h.capsule((x, -.12, -.39), (x, .15, -.14), .024, .024, trim)
    m.joint('head', 'head', (0, .89, -.51), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        for rear, z in ((False, -.34), (True, .47)):
            label = 'leg_' + ('hind_' if rear else 'front_') + side
            p = m.part(label)
            p.chain([(0, 0, 0), (s * .03, -.22, .09 if rear else .02),
                     (s * .02, -.50, -.035)], .09, .055, skin)
            p.box((-.075, -.57, -.15), (.075, -.48, .04), trim)
            if wicker:
                p.capsule((-.065, -.18, -.035), (.065, -.21, -.035), .025, .025, trim)
            m.joint(label, label, (s * .21, .57, z), 'leg', s if rear else -s)
    t = m.part('tail')
    t.chain([(0, 0, 0), (.08, .12, .24), (.15, .40, .38)], .095, .02, trim)
    m.joint('tail', 'tail', (0, .72, .58), 'tail')
    m.extra = dict(hand_limb='head', waddle=.10, bob=0)
    m.hand = (0, -.1, -.43)
    return m


def grave_hound():
    return hound('grave_hound', 1.2)


def wicker_hound():
    return hound('wicker_hound', 1.3, True)


def flyer(name, crow=False):
    palette = dict(THORN, feather=(53, 49, 63)) if crow else MOON
    m = DungeonModel(name, .9, palette, .03)
    b = m.part('body')
    b.ellipsoid((0, .44, .03), (.16, .23, .15), 'night')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.17, .16, .14), 'night' if crow else 'indigo')
    eyes(h, .115 if crow else .085, .065 if crow else .025,
         -.15 if crow else -.13, 'glow_eye' if crow else 'glow_moon', .027)
    if crow:
        h.capsule((0, -.05, -.12), (0, -.07, -.35), .065, .012, 'straw')
        b.triangle((-.12, .34, .13), (.12, .34, .13), (0, .13, .46), .06, 'night')
    else:
        for s in (-1, 1):
            h.triangle((s * .07, .11, 0), (s * .19, .36, .02),
                       (s * .21, .04, .03), .07, 'indigo')
        b.capsule((0, .26, -.05), (0, .20, -.08), .03, .03, 'brass')
        bell(b, (0, .13, -.08), .12, 'brass', 'night', 'glow_amber')
    m.joint('head', 'head', (0, .65, -.05), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        w = m.part('wing_' + side)
        a, tip, low = (0, 0, 0), (s * .77, .26, .06), (s * .49, -.20, .10)
        w.triangle(a, tip, low, .06, 'feather' if crow else 'indigo')
        w.capsule(a, (s * .33, .24, .03), .055, .04, 'feather' if crow else 'iron')
        w.capsule((s * .33, .24, .03), tip, .04, .015, 'feather' if crow else 'iron')
        for i in range(4):
            if crow:
                w.capsule((s * (.26 + i * .11), .12 - i * .02, .07),
                          (s * (.45 + i * .13), -.22 + i * .09, .09), .075, .022, 'night')
            else:
                w.capsule((s * .30, .20, .02), (s * (.22 + i * .16), -.12 + i * .09, .07),
                          .022, .012, 'iron')
        m.joint('wing_' + side, 'wing_' + side, (s * .12, .53, .03), 'wing', -s)
    m.extra = dict(hand_limb='head', hover=.37, bob=.045, waddle=0, flap_rate=5.5)
    m.hand = (0, -.04, -.3)
    return m


def belfry_bat():
    return flyer('belfry_bat')


def crow_familiar():
    return flyer('crow_familiar', True)


def the_night_watch():
    m = DungeonModel('the_night_watch', 3.0, MOON, .075)
    b = m.part('body')
    gown(b, 2.13, .26, .29, .47, 'indigo', 'mist', folds=6)
    b.ellipsoid((0, 2.13, .02), (.49, .15, .30), 'iron')
    for s in (-1, 1):
        b.capsule((s * .15, 2.06, -.25), (s * .22, .42, -.31), .045, .035, 'silver')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.22, .29, .19), 'mist')
    eyes(h, .09, .02, -.20, 'glow_moon', .043)
    h.ellipsoid((0, .18, .03), (.29, .07, .24), 'iron')
    h.capsule((0, .20, .03), (0, .40, .03), .19, .12, 'indigo')
    h.ellipsoid((0, .26, -.17), (.055, .075, .03), 'silver')
    m.joint('head', 'head', (0, 2.46, -.04), 'head')
    a = arm(m, 'l', (.40, 2.08, 0), .72, .12, 'indigo', 'mist')
    a.capsule((-.10, -.72, -.10), (-.10, -.88, -.1), .035, .035, 'iron')
    lantern(a, (-.10, -1.16, -.10), .23, moon=True)
    bell(a, (-.10, -1.45, -.10), .17, 'brass', 'night', 'glow_amber')
    a = arm(m, 'r', (.40, 2.08, 0), .65, .12, 'indigo', 'mist')
    a.capsule((.17, -1.94, -.14), (.17, .54, -.14), .042, .042, 'iron')
    a.triangle((.03, .46, -.14), (.17, .94, -.14), (.31, .46, -.14), .10, 'silver')
    a.box((-.02, .36, -.19), (.36, .44, -.09), 'brass')
    m.extra = dict(hand_limb='arm_r', hover=.16, bob=.025, waddle=0)
    m.hand = (.17, .80, -.14)
    return m


def harvest_cultist():
    m = DungeonModel('harvest_cultist', 1.9, THORN)
    b = m.part('body')
    gown(b, 1.32, .34, .22, .35, 'crimson', 'wine', folds=6)
    ring(b, (0, .90, 0), .255, .035, 'straw', n=18)
    boots(m, .40, .14, .08, 'night')
    h = m.part('head')
    hood(h, (0, .02, .04), .23, 'wine', 'night')
    h.ellipsoid((0, 0, -.14), (.165, .22, .10), 'straw')
    for x in (-.11, -.055, 0, .055, .11):
        h.capsule((x, -.15, -.22), (x, .16, -.20), .012, .012, 'wicker')
    eyes(h, .065, .025, -.23, 'glow_eye', .028)
    h.box((-.06, -.12, -.25), (.06, -.09, -.20), 'night')
    m.joint('head', 'head', (0, 1.60, -.01), 'head')
    arm(m, 'l', (.29, 1.28, 0), .44, .085, 'crimson', 'straw')
    a = arm(m, 'r', (.29, 1.28, 0), .44, .085, 'crimson', 'straw')
    a.capsule((.10, -.62, -.13), (.10, -.11, -.13), .035, .035, 'wicker')
    a.chain([(.10, -.10, -.13), (.31, .04, -.13), (.48, -.07, -.13),
             (.42, -.30, -.13), (.25, -.36, -.13)], .065, .009, 'steel')
    m.extra = dict(hand_limb='arm_r', waddle=.10, bob=0)
    m.hand = (.38, -.08, -.13)
    return m


def candle_acolyte():
    m = DungeonModel('candle_acolyte', 1.7, THORN)
    b = m.part('body')
    gown(b, 1.03, .23, .19, .30, 'wine', 'crimson', folds=5)
    boots(m, .30, .12, .07, 'night')
    h = m.part('head')
    hood(h, (0, .01, .02), .205, 'crimson', 'night')
    eyes(h, .065, -.01, -.16, 'glow_eye', .028)
    for x, height in ((-.14, .20), (0, .30), (.14, .16)):
        h.capsule((x, .12, .015), (x, .12 + height, .015), .046, .04, 'wax')
        flame(h, (x, .15 + height, .015), .115)
        h.capsule((x, .16, -.08), (x + .02, -.04 - height * .20, -.11), .033, .018, 'wax')
    m.joint('head', 'head', (0, 1.22, 0), 'head')
    for side in ('l', 'r'):
        a = arm(m, side, (.24, 1.0, 0), .40, .075, 'wine', 'wax')
        ring(a, (0, -.18, 0), .08, .02, 'straw', n=12)
    m.extra = dict(hand_limb='arm_r', waddle=.08, bob=0)
    m.hand = (.09, -.4, -.1)
    return m


def straw_golem():
    m = DungeonModel('straw_golem', 2.6, THORN, .065, rough=('straw',))
    b = m.part('body')
    b.ellipsoid((0, 1.43, .02), (.57, .64, .35), 'straw')
    b.ellipsoid((0, 1.91, .02), (.66, .25, .37), 'straw')
    for y, radius in ((1.14, .47), (1.65, .54)):
        ring(b, (0, y, 0), radius, .045, 'wicker', n=24)
    for s in (-1, 1):
        b.capsule((s * .32, 1.91, -.30), (-s * .30, 1.11, -.31), .045, .045, 'wicker')
    boots(m, .92, .28, .16, 'straw')
    for p in (m.parts['leg_l'], m.parts['leg_r']):
        ring(p, (0, -.35, 0), .15, .035, 'wicker', n=16)
    h = m.part('head')
    h.box((-.25, -.20, -.18), (.25, .23, .16), 'straw')
    for x in (-.16, -.06, .07, .17):
        h.capsule((x, .15, .03), (x * 1.12, .39 - abs(x), .02), .045, .012, 'straw')
    eyes(h, .11, .05, -.20, 'glow_eye', .04)
    h.chain([(-.15, -.09, -.21), (0, -.14, -.22), (.15, -.09, -.21)], .023, .023, 'night')
    for x in (-.09, 0, .09):
        h.capsule((x, -.16, -.24), (x, -.07, -.24), .014, .014, 'wicker')
    m.joint('head', 'head', (0, 2.20, -.03), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = arm(m, side, (.62, 1.88, 0), .85, .22, 'straw', 'wicker')
        ring(a, (s * .05, -.43, -.03), .215, .04, 'wicker', n=18)
        for i in range(3):
            a.capsule((s * (.02 + .08 * i), -.81, -.1),
                      (s * (.03 + .12 * i), -1.02 + i * .02, -.15), .052, .015, 'straw')
    m.extra = dict(hand_limb='arm_r', waddle=.2, bob=.015)
    m.hand = (.12, -.94, -.15)
    return m


def the_butler():
    m = DungeonModel('the_butler', 2.6, THORN, .065)
    b = m.part('body')
    b.capsule((0, 1.00, 0), (0, 1.98, .04), .21, .28, 'night')
    b.triangle((-.18, 2.00, -.23), (.18, 2.00, -.23), (0, 1.36, -.26), .06, 'ivory')
    for s in (-1, 1):
        b.triangle((s * .25, 2.0, -.22), (0, 1.72, -.28),
                   (s * .21, 1.49, -.23), .06, 'wine')
    b.box((-.14, 1.10, -.24), (.14, 1.17, -.19), 'crimson')
    boots(m, 1.07, .16, .08, 'night')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.16, .30, .15), 'ivory')
    h.ellipsoid((0, .16, .08), (.17, .16, .12), 'night')
    eyes(h, .065, .035, -.16, 'glow_eye', .026)
    h.capsule((0, -.02, -.14), (0, -.07, -.27), .05, .025, 'ivory')
    h.box((-.065, -.17, -.16), (.065, -.14, -.13), 'night')
    m.joint('head', 'head', (0, 2.27, -.02), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        c = m.part('cloth_' + side)
        c.triangle((-.12, 0, 0), (.12, 0, 0), (s * .06, -.74, .16), .10, 'night')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .15, 1.22, .15), 'cloth', -s)
    a = arm(m, 'r', (.30, 1.94, 0), .75, .065, 'night', 'ivory')
    a.capsule((.09, -.91, -.12), (.09, -.56, -.12), .04, .04, 'wicker')
    a.triangle((.01, -.87, -.12), (.17, -.87, -.12), (.14, -1.50, -.12), .065, 'steel')
    a.triangle((.01, -.87, -.12), (.14, -1.50, -.12), (.01, -1.38, -.12), .065, 'steel')
    a = m.part('arm_l')
    a.chain([(0, 0, 0), (-.08, -.40, 0), (-.13, -.42, -.35)], .075, .05, 'night')
    a.ellipsoid((-.13, -.42, -.36), (.09, .055, .09), 'ivory')
    a.ellipsoid((-.13, -.34, -.37), (.38, .035, .29), 'steel')
    a.ellipsoid((-.13, -.20, -.37), (.30, .20, .23), 'steel')
    a.ellipsoid((-.13, .015, -.37), (.06, .045, .05), 'straw')
    m.joint('arm_l', 'arm_l', (-.30, 1.94, 0), 'arm', 1, throws=False)
    m.extra = dict(hand_limb='arm_r', waddle=.035, bob=0)
    m.hand = (.09, -1.4, -.12)
    return m


def crescent(p, center, radius, color):
    x, y, z = center
    # An open upward crescent, with broad lower arc and pointed tips.
    points = [(x + radius * math.cos(a), y + radius * math.sin(a), z)
              for a in [math.pi * (.15 + 1.70 * i / 24) for i in range(25)]]
    for i, (a, b) in enumerate(zip(points, points[1:])):
        t = math.sin(math.pi * (i + .5) / 24)
        p.capsule(a, b, .025 + .115 * t, .025 + .115 * t, color)


def vesperine():
    m = DungeonModel('vesperine', 6.0, MOON, .10)
    for form in ('base', 'waning', 'new_moon'):
        suffix = '' if form == 'base' else '_' + form
        dark = form == 'new_moon'
        cloth, edge = (('indigo', 'mist') if dark else
                       ('mist', 'silver') if form == 'waning' else ('silver', 'mist'))
        b = m.part('body' + suffix)
        gown(b, 3.96, .18, .43, 1.00, cloth, edge, folds=8)
        b.ellipsoid((0, 4.02, .05), (.68, .33, .39), cloth)
        # Three overlapping scalloped veils, leaving a dark neckline.
        for y, radius in ((3.33, .62), (2.48, .77), (1.53, .89)):
            for s in (-1, 1):
                b.chain([(0, y + .42, -.32), (s * radius * .47, y + .13, -.48),
                         (s * radius, y + .22, -.23)], .13, .08, edge)
        b.ellipsoid((0, 3.98, -.32), (.23, .21, .09), 'indigo')
        crescent(b, (0, 3.97, -.43), .16, 'glow_moon')
        if form != 'base':
            for i in range(5):
                b.ellipsoid(((-1) ** i * (.21 + .10 * (i % 2)), 2.9 - i * .47, -.57),
                            (.045, .065, .04), 'glow_moon')
        h = m.part('head' + suffix)
        h.ellipsoid((0, .02, .05), (.39, .52, .30), 'indigo' if dark else 'mist')
        h.ellipsoid((0, -.03, -.19), (.25, .37, .15), 'night' if dark else 'silver')
        for s in (-1, 1):
            h.chain([(s * .23, .42, .04), (s * .38, .08, .07),
                     (s * .43, -.60, .18)], .15, .06, edge)
            h.capsule((s * .08, .035, -.34), (s * .19, .06, -.31), .028, .02, 'glow_moon')
            if form == 'waning':
                h.capsule((s * .13, -.02, -.34), (s * .15, -.25, -.30), .022, .012, 'mist')
        h.capsule((0, .04, -.29), (0, -.10, -.38), .04, .025, 'mist')
        crescent(h, (0, .32, .23), .77, 'glow_moon' if dark else 'silver')
        if dark:
            h.ellipsoid((0, .33, .29), (.55, .55, .07), 'night')
    m.joint('head', 'head', (0, 4.92, -.05), 'head')
    j = m.part('jaw')
    j.ellipsoid((0, -.04, -.02), (.14, .12, .10), 'silver')
    m.joint('jaw', 'jaw', (0, -.28, -.20), 'jaw', parent_limb='head')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = arm(m, side, (.65, 4.04, .02), 1.30, .19, 'silver', 'mist')
        # Long sleeves flare away from the gown, then trail a line of stars.
        a.triangle((s * .01, -.24, .06), (s * .64, -1.40, .14),
                   (s * .09, -1.91, .16), .20, 'mist')
        for i in range(4):
            a.ellipsoid((s * (.23 + .05 * i), -.85 - .29 * i, -.02),
                        (.055, .065, .045), 'glow_moon')
        if s > 0:
            a.capsule((.47, -3.66, -.22), (.47, .70, -.22), .055, .055, 'iron')
            a.chain([(.47, .66, -.22), (.67, .92, -.22), (.94, .87, -.22),
                     (1.01, .61, -.22)], .06, .035, 'silver')
            lantern(a, (1.01, .23, -.22), .28, moon=True)
        c = m.part('cloth_' + side)
        c.chain([(0, 0, 0), (s * .26, -1.1, .12), (s * .48, -2.30, .32)], .16, .04, 'mist')
        c.capsule((s * .05, -.2, -.10), (s * .44, -2.20, .21), .025, .018, 'silver')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .46, 3.18, .35), 'cloth', -s)
    m.hand = (1.01, .23, -.22)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', hover=.22, bob=.025,
                   waddle=0, glow_strength=1.1,
                   variants={f: {'body': 'body_' + f, 'head': 'head_' + f}
                             for f in ('waning', 'new_moon')})
    return m


def mask(p, burning=False):
    p.ellipsoid((0, 0, 0), (.32, .46, .25), 'wicker')
    p.ellipsoid((0, -.03, -.16), (.27, .36, .14), 'straw')
    for x in (-.19, -.095, 0, .095, .19):
        p.capsule((x, -.28, -.27), (x * .85, .31, -.22), .023, .023, 'wicker')
    for y in (-.20, -.02, .16):
        p.capsule((-.23, y, -.23), (.23, y, -.23), .025, .025, 'wicker')
    eyes(p, .12, .05, -.285, 'glow_fire' if burning else 'glow_eye', .05)
    p.triangle((-.13, -.13, -.30), (.13, -.13, -.30), (0, -.33, -.29), .055, 'night')
    for s in (-1, 1):
        p.chain([(s * .21, .28, .02), (s * .50, .57, .05),
                 (s * .55, .83, -.01), (s * .39, 1.00, -.07)], .12, .025, 'wicker')
        p.capsule((s * .42, .51, -.025), (s * .51, .77, -.065), .027, .027, 'straw')
        if burning:
            flame(p, (s * .39, .43, -.02), .42)


def malverne():
    m = DungeonModel('malverne', 6.0, THORN, .10)
    for form in ('base', 'harvest', 'burning'):
        suffix = '' if form == 'base' else '_' + form
        burning = form == 'burning'
        b = m.part('body' + suffix)
        b.capsule((0, 1.90, 0), (0, 4.10, .06), .39, .57, 'wine' if burning else 'crimson')
        b.triangle((-.34, 4.24, -.49), (.34, 4.24, -.49), (0, 2.64, -.48), .10, 'ivory')
        for s in (-1, 1):
            b.triangle((s * .53, 4.22, -.42), (0, 3.62, -.57),
                       (s * .40, 3.02, -.48), .12, 'night')
            b.ellipsoid((s * .66, 4.04, .03), (.30, .19, .32), 'crimson')
            b.capsule((s * .16, 3.40, -.51), (s * .16, 2.17, -.41), .035, .035, 'straw')
        for y in (2.46, 2.90, 3.28):
            b.ellipsoid((0, y, -.48), (.055, .055, .04), 'straw')
        if burning:
            for s in (-1, 1):
                b.chain([(s * .37, 3.82, -.45), (s * .24, 3.36, -.51),
                         (s * .36, 2.98, -.48)], .04, .025, 'glow_fire')
        # A suspended harvest idol, broad and higher than his shoulders.
        # It is deliberately behind him, with clear air around both arms.
        b.capsule((0, 2.05, .88), (0, 4.31, .88), .09, .09, 'wicker')
        b.ellipsoid((0, 3.83, .88), (.58, .68, .22), 'wicker')
        b.ellipsoid((0, 4.63, .88), (.38, .40, .20), 'straw')
        for s in (-1, 1):
            b.chain([(s * .42, 4.16, .88), (s * 1.03, 4.43, .88),
                     (s * 1.40, 4.92, .88)], .12, .04, 'wicker')
            b.chain([(s * .18, 4.86, .88), (s * .40, 5.24, .88),
                     (s * .34, 5.48, .88)], .09, .015, 'straw')
        for y in (3.44, 3.71, 3.98, 4.19):
            b.capsule((-.47, y, .63), (.47, y, .63), .035, .035, 'straw')
        if form == 'harvest':
            b.ellipsoid((0, 3.84, .61), (.19, .23, .05), 'glow_eye')
        if burning:
            for x, y in ((-.98, 4.46), (.98, 4.46), (-.36, 4.94), (.36, 4.94), (0, 3.85)):
                flame(b, (x, y, .86), .43)
        h = m.part('head' + suffix)
        mask(h, burning)
    m.joint('head', 'head', (0, 4.78, -.04), 'head')
    j = m.part('jaw')
    j.ellipsoid((0, -.04, 0), (.17, .15, .10), 'wicker')
    j.capsule((-.11, -.04, -.10), (.11, -.04, -.10), .028, .028, 'straw')
    m.joint('jaw', 'jaw', (0, -.29, -.18), 'jaw', parent_limb='head')
    boots(m, 2.03, .30, .16, 'night')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = arm(m, side, (.70, 4.0, .01), 1.38, .17, 'crimson', 'ivory')
        ring(a, (s * .08, -1.18, -.08), .15, .045, 'straw', n=18)
        if s > 0:
            a.capsule((.34, -3.84, -.22), (.34, .82, -.22), .065, .065, 'wicker')
            a.chain([(.34, .70, -.22), (.65, 1.01, -.22), (1.16, 1.00, -.22),
                     (1.56, .64, -.22), (1.63, .06, -.22)], .15, .012, 'steel')
            a.chain([(.36, .74, -.34), (.69, .92, -.34), (1.16, .91, -.34)],
                    .035, .025, 'straw')
        else:
            for i in range(3):
                a.capsule((s * (.02 + i * .08), -1.4, -.11),
                          (s * (.03 + i * .12), -1.67 + i * .04, -.16), .04, .02, 'ivory')
        c = m.part('cloth_' + side)
        c.triangle((-.25, 0, 0), (.25, 0, 0), (s * .23, -1.92, .18), .19, 'crimson')
        c.capsule((s * .19, -.08, -.10), (s * .23, -1.69, .07), .035, .025, 'straw')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .34, 2.39, .23), 'cloth', -s)
    m.hand = (.34, .82, -.22)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', waddle=.04, bob=.01,
                   glow_strength=1.15,
                   variants={f: {'body': 'body_' + f, 'head': 'head_' + f}
                             for f in ('harvest', 'burning')})
    return m


BUILDERS = {f.__name__: f for f in (
    hollow_villager, lantern_ghoul, moon_moth, grave_hound, belfry_bat,
    the_night_watch, vesperine, harvest_cultist, wicker_hound, candle_acolyte,
    straw_golem, crow_familiar, the_butler, malverne,
)}


def assemble(folder, phase=None):
    rig = json.loads((folder / 'rig.json').read_text())
    swaps = rig.get('variants', {}).get(phase, {})

    def origin(name):
        spec = rig['limbs'][name]
        parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
        return tuple(parent[i] + spec['pivot'][i] for i in range(3))

    vox = {}
    for base, at in [('body', (0, 0, 0))] + [(s['part'], origin(n)) for n, s in rig['limbs'].items()]:
        part = swaps.get(base, base)
        frame = rig['parts'][part]['frame_min']
        for suffix in ('', '_glow'):
            path = folder / (part + suffix + '.vox')
            if path.exists():
                vox.update({tuple(p[i] + at[i] + frame[i] for i in range(3)): (c, bool(suffix))
                            for p, c in read_vox(path).items()})
    return vox, rig


def sheet(names, out):
    rows = []
    for name in names:
        rows.append((name, None))
        rig = json.loads((ROOT / 'creatures' / name / 'rig.json').read_text())
        rows.extend((name, phase) for phase in rig.get('variants', {}))
    font = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 23)
    small = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 18)
    result = Image.new('RGB', (1280, 320 * len(rows) + 70), '#171c27')
    draw = ImageDraw.Draw(result)
    draw.text((18, 12), 'Moonhollow and Thornhall Manor - creature workshop', font=font,
              fill='#eee5d0', stroke_width=1)
    for row, (name, phase) in enumerate(rows):
        vox, rig = assemble(ROOT / 'creatures' / name, phase)
        y = 65 + row * 320
        title = name.replace('_', ' ').title() + f" - {rig['art_height_m']:g} m"
        if phase:
            title += ' - ' + phase.replace('_', ' ')
        draw.text((16, y), title, font=small, fill='#eee5d0', stroke_width=1)
        for col, yaw in enumerate((0, 35, 90, 200)):
            result.paste(render(vox, 318, 282, yaw=yaw), (col * 320, y + 30))
    out.parent.mkdir(parents=True, exist_ok=True)
    result.save(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', choices=None)
    parser.add_argument('--sheet', type=Path)
    args = parser.parse_args()
    names = args.names or list(BUILDERS)
    if set(names) - BUILDERS.keys():
        parser.error('Unknown ids: ' + ', '.join(sorted(set(names) - BUILDERS.keys())))
    # Check every destination before making any output.
    for name in names:
        folder = ROOT / 'creatures' / name
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated existing folder: {folder}')
    for name in names:
        m = BUILDERS[name]()
        folder = m.save()
        for phase in (None, *m.extra.get('variants', {})):
            vox, rig = assemble(folder, phase)
            height = (max(p[1] for p in vox) - min(p[1] for p in vox) + 1) * m.vs
            assert min(p[1] for p in vox) == 0
            assert math.isclose(height, m.height), (name, phase, height)
            assert any(glow for _, glow in vox.values()), (name, phase, 'missing glow')
            for base, alternate in rig.get('variants', {}).get(phase, {}).items():
                assert rig['parts'][base]['frame_min'] == rig['parts'][alternate]['frame_min']
        base, _ = assemble(folder)
        assert len(read_vox(folder / 'model.vox')) == len(base), name
        print(f'{name}: {m.height:g} m, {len(base)} voxels, {len(m.limbs)} limbs', flush=True)
    if args.sheet:
        sheet(names, args.sheet)
        print(f'Preview: {args.sheet}', flush=True)


if __name__ == '__main__':
    main()
