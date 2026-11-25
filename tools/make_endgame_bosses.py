#!/usr/bin/env python3
"""Ysolde, Veyl and the Heart-Spire, sculpted in meters.

    python3 tools/make_endgame_bosses.py
    python3 tools/make_endgame_bosses.py --sheet tmp_review/endgame/bosses.png

Only this generator's three creature folders are written. The sheet includes
all phases, with front, three-quarter and back views of the exported parts.
No engine, registrations, imports or existing creature assets are changed.
"""
import sys

sys.dont_write_bytecode = True

import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, ring
from make_creatures import fit_frame, write_vox
from preview_voxel_batch import ROOT, read_vox, render


GENERATOR = 'tools/make_endgame_bosses.py'
HEIGHTS = {'ysolde': 5.5, 'veyl': 8.5, 'heart_spire': 6.0}


class BakedPart:
    def __init__(self, data):
        self.data = data

    def voxels(self, hollow_above=6000):
        return self.data


class EndgameModel(Model):
    """Workshop parts, shared phase frames and a hierarchical combined model.

    Like DungeonModel in the Cathedral tool, all swaps share an export frame
    and the combined rest pose includes head-relative jaws. Export directly
    to avoid Model.save's cleanup of pre-existing files. This tool never
    deletes files and refuses folders owned by another generator.
    """

    def origin(self, name):
        spec = self.limbs[name]
        parent = self.origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
        return tuple(parent[k] + spec['pivot'][k] for k in range(3))

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            rig_path = folder / 'rig.json'
            if not rig_path.exists() or json.loads(rig_path.read_text()).get('generator') != GENERATOR:
                raise RuntimeError(f'Refusing existing unrelated folder: {folder}')
        folder.mkdir(parents=True, exist_ok=True)
        # Clip the sampling tolerance at the floor and highest crown point.
        # Each phase has exactly the advertised physical height at scale 1.
        rows = round(HEIGHTS[self.name] / self.vs)
        origins = {'body': (0, 0, 0)}
        origins.update({s['part']: self.origin(n) for n, s in self.limbs.items()})
        for swaps in self.extra.get('variants', {}).values():
            for base, alternate in swaps.items():
                origins[alternate] = origins[base]
        painted = {}
        for name, part in self.parts.items():
            pivot_y = origins[name][1]
            raw = {pos: c for pos, c in part.voxels(hollow_above=6000).items()
                   if 0 <= pos[1] + pivot_y < rows}
            painted[name] = self._shade(raw)
        families = {}
        for swaps in self.extra.get('variants', {}).values():
            for base, alternate in swaps.items():
                families.setdefault(base, {base}).add(alternate)
        frames = {}
        for names in list(families.values()) + [{n} for n in painted
                                                if not any(n in f for f in families.values())]:
            union = {xyz: c for name in names for xyz, c in painted[name].items()}
            lo, size = fit_frame(union)
            lo, size = tuple(n - 1 for n in lo), tuple(n + 2 for n in size)
            assert max(size) <= 256
            for name in names:
                frames[name] = lo, size
        rig = dict(voxel_size=self.vs, parts={}, limbs=self.limbs,
                   hand=[round(c / self.vs) for c in self.hand],
                   generator=GENERATOR, **self.extra)
        palette = self._full_palette()
        for name, vox in painted.items():
            lo, size = frames[name]
            info = {'frame_min': list(lo)}
            for emissive, suffix in ((False, ''), (True, '_glow')):
                data = {xyz: c for xyz, c in vox.items() if c.startswith('glow') == emissive}
                if data:
                    write_vox(str(folder / (name + suffix + '.vox')), data, palette, lo, size)
                    if emissive:
                        info['glow'] = True
                elif not emissive:
                    info['solid'] = False
            rig['parts'][name] = info
        (folder / 'rig.json').write_text(json.dumps(rig, indent=2) + '\n')
        full = dict(painted['body'])
        for name, spec in self.limbs.items():
            pivot = self.origin(name)
            assert not spec.get('yaw'), 'Rest pose has no yaw.'
            for pos, color in painted[spec['part']].items():
                full[tuple(pos[k] + pivot[k] for k in range(3))] = color
        lo, size = fit_frame(full)
        assert max(size) <= 256
        write_vox(str(folder / 'model.vox'), full, palette, lo, size)
        return folder


def quad(p, a, b, c, d, thickness, color):
    p.triangle(a, b, c, thickness, color)
    p.triangle(a, c, d, thickness, color)


def gem(p, at, width, height, color, facet):
    x, y, z = at
    top, bottom = (x, y + height / 2, z), (x, y - height / 2, z)
    left, right = (x - width, y, z), (x + width, y, z)
    middle = (x - width * .15, y + height * .12, z - width * .34)
    for a, b in ((top, left), (left, bottom), (bottom, right), (right, top)):
        p.triangle(a, b, middle, width * .40, color if a[0] <= x else facet)


def skirt(p):
    # Closely overlapping slices form uninterrupted cloth, without ribbed pleats.
    for i in range(39):
        y = .08 + i * .08
        r = 1.27 - .88 * (y / 3.20) ** .82
        p.ellipsoid((0, y, .035), (r, .16, r * .71), 'ivory')
    p.ellipsoid((0, 3.49, .015), (.49, .59, .31), 'ivory')


def wine_gown(part, vs, form):
    """Dye the cloth in a wine tide, with long drips and dissolving shadow."""
    raw = part.voxels(hollow_above=6000)
    # Sample the bell as one continuous surface. Small ellipsoid slices can
    # exaggerate horizontal ledges at this coarse scale, especially in ivory.
    raw = {pos: color for pos, color in raw.items()
           if not (color == 'ivory' and (pos[1] + .5) * vs < 3.12)}
    for iy in range(round(3.12 / vs)):
        y = (iy + .5) * vs
        radius = 1.27 - .88 * (y / 3.20) ** .82
        for ix in range(-14, 14):
            for iz in range(-11, 11):
                x, z = (ix + .5) * vs, (iz + .5) * vs
                if (x / radius) ** 2 + ((z - .035) / (radius * .71)) ** 2 <= 1:
                    raw.setdefault((ix, iy, iz), 'ivory')
    result = {}
    for pos, color in raw.items():
        x, y, z = ((n + .5) * vs for n in pos)
        if color == 'ivory' and y < 3.12:
            angle = math.atan2(z / .71, x)
            drip = .32 * max(0, math.cos(angle * 7 + .7)) ** 10
            line = (3.08 if form == 'drunk' else 1.80) + .09 * math.sin(angle * 3) + drip
            if y < line:
                color = 'wine' if y > .52 and math.cos(angle * 5) > -.55 else 'wine_black'
                if form == 'drunk' and (abs(y - line) < .20 or
                                       (math.cos(angle * 7 + .7) > .93 and y > .55)):
                    color = 'glow_red'
            if form == 'hollow' and y < 1.18:
                # Black fingers connect to the gown, with large real air gaps.
                hem = .90 * (.5 + .5 * math.sin(angle * 9)) ** 2
                if y < hem:
                    continue
                color = 'shadow'
        result[pos] = color
    return BakedPart(result)


def ysolde():
    m = EndgameModel('ysolde', .10, {
        'ivory': (229, 218, 194), 'gold': (194, 147, 67),
        'skin': (234, 195, 182), 'hair': (29, 22, 35),
        'plum': (88, 33, 72), 'iron': (79, 78, 89), 'lips': (166, 36, 57),
        'silver': (183, 203, 213), 'wine': (103, 17, 42),
        'wine_black': (37, 15, 31), 'shadow': (15, 15, 25),
        'glow_red': (250, 45, 72), 'glow_white': (242, 246, 255),
    })
    for form in ('base', 'drunk', 'hollow'):
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        skirt(b)
        # One smooth fitted stomacher and a single gold outline, no rib pattern.
        quad(b, (-.34, 3.84, -.31), (.34, 3.84, -.31),
             (.19, 3.12, -.32), (-.19, 3.12, -.32), .17, 'plum')
        for sign in (-1, 1):
            b.capsule((sign * .34, 3.84, -.41), (sign * .19, 3.12, -.42),
                      .023, .023, 'gold')
        b.capsule((-.31, 3.85, -.41), (.31, 3.85, -.41), .020, .020, 'gold')
        ring(b, (0, 3.12, .015), .38, .042, 'gold', n=24)
        # High plum collar opens at the throat, leaving the human neck visible.
        for sign in (-1, 1):
            b.triangle((sign * .20, 3.85, -.12), (sign * .62, 4.37, .18),
                       (sign * .52, 3.70, .23), .18, 'plum')
        b.ellipsoid((0, 4.03, .27), (.46, .34, .19), 'plum')
        b.capsule((0, 3.88, 0), (0, 4.35, 0), .17, .17, 'skin')
        if form == 'drunk':
            # Wine motes form an unmistakable red aura around the broad hem.
            for i in range(18):
                angle = math.tau * i / 18
                r = 1.47 + .08 * math.sin(i * 2)
                b.ellipsoid((r * math.cos(angle), .24 + (i % 4) * .17,
                             r * .74 * math.sin(angle)), (.065, .09, .065), 'glow_red')
        m.parts['body' + suffix] = wine_gown(b, m.vs, form)

        h = m.part('head' + suffix)
        # A full oval face, small eyes and a soft chin keep her visibly human.
        h.ellipsoid((0, .08, .065), (.43, .43, .32), 'hair')
        h.ellipsoid((0, .005, -.125), (.35, .385, .285), 'skin')
        h.ellipsoid((0, -.245, -.17), (.25, .14, .18), 'skin')
        # Long connected hair covers the back, ending below the shoulder blades.
        h.ellipsoid((0, -.44, .25), (.40, .80, .20), 'hair')
        for sign in (-1, 1):
            h.chain([(sign * .33, .30, .03), (sign * .39, -.17, .08),
                     (sign * .40, -1.15, .25)], .12, .10, 'hair')
            eye = 'glow_red' if form == 'drunk' else 'glow_white' if form == 'hollow' else 'hair'
            h.box((sign * .17 - .025, .035, -.422),
                  (sign * .17 + .025, .075, -.39), eye)
            if form == 'drunk':
                h.ellipsoid((sign * .24, -.085, -.345), (.075, .055, .04), 'glow_red')
        h.capsule((0, .06, -.38), (0, -.105, -.43), .045, .042, 'skin')
        h.ellipsoid((0, -.205, -.375), (.10, .029, .035), 'lips')
        # A narrow iron circlet with sparse thorns; the hollow circlet levitates.
        crown_y = .74 if form == 'hollow' else .46
        ring(h, (0, crown_y, .045), .40, .032, 'iron', n=24)
        for i in range(9):
            angle = math.tau * i / 9
            x, z = math.cos(angle) * .40, math.sin(angle) * .40 + .045
            top = .89 if i == 4 else (.88 if form == 'hollow' else .64 + (i % 3) * .06)
            h.chain([(x, crown_y, z), (x * 1.14, (crown_y + top) / 2, z),
                     (x * .94, top, z - .035)], .029, .015, 'iron')
        if form == 'hollow':
            for pts in ([(-.23, .31, -.31), (-.12, .21, -.39),
                         (-.19, .08, -.40), (-.12, -.07, -.42)],
                        [(.24, .25, -.32), (.27, .10, -.35),
                         (.19, -.08, -.40), (.25, -.20, -.32)]):
                h.chain(pts, .029, .027, 'glow_white')

        for sign, side in ((-1, 'l'), (1, 'r')):
            a = m.part('arm_' + side + suffix)
            hand = (sign * .36, -.91, -.35)
            # Full length ivory sleeves taper into plum cuffs.
            a.chain([(0, 0, 0), (sign * .23, -.48, .005),
                     (sign * .34, -.79, -.28)], .20, .13, 'ivory')
            a.capsule((sign * .31, -.71, -.23), (sign * .35, -.83, -.30),
                      .14, .14, 'plum')
            a.ellipsoid(hand, (.13, .15, .13), 'skin')
            if side == 'r':
                cx, cz = .54, -.44
                a.ellipsoid((cx, -1.05, cz), (.23, .055, .21), 'silver')
                a.capsule((cx, -1.00, cz), (cx, -.52, cz), .055, .065, 'silver')
                a.ellipsoid((cx, -.40, cz), (.35, .29, .30), 'silver')
                a.ellipsoid((cx, -.185, cz), (.29, .065, .25), 'wine_black')
                a.ellipsoid((cx, -.15, cz), (.25, .045, .22), 'wine')
                ring(a, (cx, -.17, cz), .315, .045, 'silver', n=20)
                a.capsule(hand, (cx, -.85, cz), .105, .10, 'skin')
                if form == 'drunk':
                    a.ellipsoid((cx, -.10, cz), (.30, .08, .26), 'glow_red')
                    a.chain([(cx + .27, -.12, cz), (cx + .40, -.55, cz - .10),
                             (cx + .48, -1.28, cz - .17),
                             (cx + .46, -1.91, cz - .15)], .085, .045, 'glow_red')
            else:
                x, z = -.43, -.41
                a.capsule((x, -.71, z), (x, -1.02, z), .065, .065, 'iron')
                a.capsule((x - .20, -1.04, z), (x + .20, -1.04, z), .048, .048, 'silver')
                a.triangle((x - .075, -1.12, z), (x + .075, -1.12, z),
                           (x - .23, -3.30, z), .13, 'silver')
                a.capsule((x, -1.10, z), (x - .23, -3.30, z), .066, .042, 'silver')
            if form == 'hollow':
                a.chain([(hand[0] - .08, hand[1] + .09, hand[2] - .10),
                         (hand[0] + .04, hand[1], hand[2] - .14),
                         (hand[0] - .02, hand[1] - .10, hand[2] - .10)],
                        .035, .029, 'glow_white')

        for sign, side in ((-1, 'l'), (1, 'r')):
            c = m.part('cloth_' + side + suffix)
            # Short attached overskirt panels remain inside the bell silhouette.
            quad(c, (-.18, 0, 0), (.18, 0, 0),
                 (sign * .23 + .26, -2.60, .36),
                 (sign * .23 - .26, -2.60, .36), .12, 'wine')
            if form == 'hollow':
                raw = c.voxels(hollow_above=6000)
                m.parts['cloth_' + side + suffix] = BakedPart({
                    pos: ('shadow' if pos[1] * m.vs < -1.75 else color)
                    for pos, color in raw.items()
                    if pos[1] * m.vs > -2.60 + .42 * (.5 + .5 * math.sin(pos[0] * 1.8))})
            elif form == 'drunk':
                c.capsule((0, -.08, -.08), (sign * .20, -1.95, .24),
                          .045, .045, 'glow_red')

    m.joint('head', 'head', (0, 4.60, 0), 'head')
    jaw = m.part('jaw')
    # The animated chin overlaps the face instead of resembling a separate bone.
    jaw.ellipsoid((0, 0, 0), (.19, .09, .12), 'skin')
    m.joint('jaw', 'jaw', (0, -.30, -.16), 'jaw', parent_limb='head')
    for sign, side in ((-1, 'l'), (1, 'r')):
        m.joint('arm_' + side, 'arm_' + side, (sign * .62, 3.89, -.015),
                'arm', -sign, throws=side == 'r')
        m.joint('cloth_' + side, 'cloth_' + side, (sign * .31, 2.95, .32), 'cloth', -sign)
    m.hand = (.54, -.15, -.44)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', hover=0,
                   bob=.018, waddle=0, glow_strength=1.2,
                   variants={form: {base: base + '_' + form for base in
                                    ('body', 'head', 'arm_l', 'arm_r', 'cloth_l', 'cloth_r')}
                             for form in ('drunk', 'hollow')})
    return m


def palm(p, center, size, color='gold'):
    """An open-palm sigil with five separate fingers and a narrow wrist."""
    x, y, z = center
    p.box((x - size * .23, y - size * .17, z - .035),
          (x + size * .23, y + size * .22, z + .035), color)
    p.box((x - size * .12, y - size * .48, z - .035),
          (x + size * .12, y - size * .12, z + .035), color)
    for dx, top in ((-.27, .64), (-.09, .85), (.09, .79), (.27, .57)):
        p.capsule((x + dx * size, y + .15 * size, z),
                  (x + dx * size * 1.10, y + top * size, z), size * .038, size * .038, color)
    p.capsule((x - size * .18, y - size * .02, z),
              (x - size * .43, y + size * .25, z), size * .065, size * .053, color)


def light_sword(p, form):
    # Leaning toward the sword side leaves clear air between blade and horns.
    p.capsule((.62, -1.37, -.43), (.66, -.87, -.43), .13, .13, 'black')
    p.capsule((.10, -.83, -.43), (1.20, -.83, -.43), .115, .095, 'gold')
    p.ellipsoid((.65, -1.39, -.43), (.18, .14, .16), 'gold')
    left, right, tip = (.26, -.69, -.43), (1.03, -.69, -.43), (1.55, 2.70, -.43)
    p.triangle(left, right, tip, .26, 'gold')
    p.triangle((.40, -.60, -.60), (.89, -.60, -.60), (1.52, 2.60, -.60), .13, 'glow_white')
    p.capsule((.67, -.54, -.61), (1.51, 2.60, -.61), .10, .03, 'glow_white')
    if form == 'exalted':
        for i in range(5):
            y = -.36 + i * .43
            x = .70 + (y + .69) * .25
            p.chain([(x + .20, y, -.43), (x + .43, y + .20, -.44),
                     (x + .33, y + .53, -.44)], .12, .015, 'glow_gold')


def tower_shield(p):
    # An offset pointed rectangle, with an uninterrupted broad dark face.
    x, y, z = -.56, -1.36, -.90
    outer = [(x - .76, y + 1.47, z), (x + .76, y + 1.47, z),
             (x + .71, y - .88, z), (x, y - 1.57, z), (x - .71, y - .88, z)]
    inner = [(x + (a - x) * .83, y + (b - y) * .90, z - .16) for a, b, _ in outer]
    for i in range(1, 4):
        p.triangle(outer[0], outer[i], outer[i + 1], .25, 'gold')
        p.triangle(inner[0], inner[i], inner[i + 1], .12, 'black')
    palm(p, (x, y + .08, z - .25), 1.15)
    for s in (-1, 1):
        p.ellipsoid((x + s * .59, y + 1.24, z - .16), (.075, .075, .045), 'glow_gold')


def veyl():
    m = EndgameModel('veyl', .125, {
        'black': (27, 30, 40), 'plate': (47, 51, 63), 'helm': (18, 22, 31),
        'gold': (191, 143, 58), 'red': (142, 30, 44), 'red_fold': (77, 19, 34),
        'night': (22, 29, 62), 'night_fold': (13, 18, 39),
        'glow_gold': (255, 198, 76), 'glow_white': (248, 242, 215),
        'glow_blue': (146, 220, 255),
    })
    for form in ('base', 'exalted', 'celestial'):
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        b.ellipsoid((0, 4.70, .06), (1.02, 1.14, .57), 'black')
        quad(b, (-1.13, 5.54, -.44), (1.13, 5.54, -.44),
             (.69, 4.23, -.62), (-.69, 4.23, -.62), .30, 'plate')
        b.chain([(-1.08, 5.54, -.64), (0, 5.20, -.73), (1.08, 5.54, -.64)], .09, .09, 'gold')
        b.chain([(-.70, 4.30, -.73), (0, 4.09, -.75), (.70, 4.30, -.73)], .075, .075, 'gold')
        for y, width in ((3.60, .77), (3.92, .70), (4.22, .66)):
            b.box((-width, y - .13, -.47), (width, y + .13, .38), 'plate')
        b.box((-.89, 3.15, -.48), (.89, 3.43, .46), 'black')
        b.box((-.89, 3.22, -.57), (.89, 3.36, -.45), 'gold')
        gem(b, (0, 3.29, -.65), .20, .30, 'gold', 'glow_gold')
        for s in (-1, 1):
            quad(b, (s * .12, 3.25, -.42), (s * .80, 3.25, -.36),
                 (s * 1.04, 2.50, -.39), (s * .26, 2.57, -.56), .20, 'black')
            b.capsule((s * .25, 3.13, -.59), (s * .35, 2.60, -.64), .055, .055, 'gold')
        mantle = 'night' if form == 'celestial' else 'red'
        b.ellipsoid((0, 5.65, .23), (1.28, .31, .62), mantle)
        b.capsule((0, 5.55, .02), (0, 6.14, .02), .35, .37, 'black')
        for s in (-1, 1):
            b.ellipsoid((s * .90, 5.57, -.33), (.15, .14, .09), 'gold')
        if form == 'exalted':
            for s in (-1, 1):
                for i in range(3):
                    b.chain([(s * (1.06 + i * .18), 5.65, .10),
                             (s * (1.38 + i * .16), 6.18 + .12 * i, .17),
                             (s * (1.24 + i * .24), 6.84 - i * .13, .12)],
                            .19, .025, 'glow_gold')
                # Small feathered light wings spring from the upper back.
                for i in range(4):
                    root = (s * .57, 5.10 - i * .10, .64)
                    tip = (s * (2.15 - i * .17), 6.02 - i * .42, .95)
                    b.triangle(root, tip, (s * 1.12, 4.82 - i * .13, .81), .13, 'glow_white')
                    b.capsule(root, tip, .07, .025, 'glow_gold')
        if form == 'celestial':
            for points in ([(-.69, 5.43, -.65), (-.43, 5.08, -.76),
                            (-.57, 4.80, -.78), (-.20, 4.43, -.78)],
                           [(-.43, 5.08, -.76), (.12, 4.93, -.79),
                            (.38, 5.12, -.76), (.71, 4.89, -.72)],
                           [(.49, 4.17, -.65), (.22, 3.91, -.62), (.39, 3.65, -.63)]):
                b.chain(points, .062, .050, 'glow_blue')

        h = m.part('head' + suffix)
        h.ellipsoid((0, .13, .015), (.61, .69, .47), 'helm')
        # Polished, faceless plate. A ridge catches light without eye slits.
        quad(h, (-.48, .51, -.34), (.48, .51, -.34),
             (.39, -.29, -.44), (-.39, -.29, -.44), .16, 'black')
        h.triangle((0, .56, -.46), (0, -.39, -.55), (.29, .02, -.47), .09, 'plate')
        h.chain([(-.44, -.28, -.41), (0, -.48, -.41), (.44, -.28, -.41)], .06, .06, 'gold')
        # Five upward prongs form an open offering hand, rather than a bull helm.
        for s in (-1, 1):
            h.chain([(s * .44, .48, .04), (s * .86, .86, .04),
                     (s * 1.08, 1.45, .01), (s * .92, 2.13, -.04)], .20, .025, 'gold')
            h.chain([(s * .23, .63, .13), (s * .47, 1.13, .15),
                     (s * .46, 1.82, .12)], .135, .018, 'gold')
        h.chain([(0, .67, .25), (0, 1.26, .27), (0, 1.98, .24)], .13, .02, 'gold')
        h.ellipsoid((0, .65, -.29), (.09, .065, .05), 'glow_gold')
        if form == 'exalted':
            for s in (-1, 1):
                h.chain([(s * 1.01, 1.29, -.01), (s * 1.22, 1.68, -.02),
                         (s * 1.12, 2.11, -.03)], .15, .02, 'glow_gold')
                h.chain([(s * .46, 1.11, .09), (s * .64, 1.60, .05),
                         (s * .52, 1.96, .07)], .11, .015, 'glow_white')
        if form == 'celestial':
            ring(h, (0, .59, .68), 1.43, .075, 'gold', axis='z', n=48)
            for i in range(8):
                a = math.tau * i / 8
                h.ellipsoid((math.cos(a) * 1.43, .59 + math.sin(a) * 1.43, .65),
                            (.075, .075, .05), 'glow_gold')
            h.chain([(-.24, .48, -.46), (-.10, .15, -.54),
                     (-.22, -.04, -.53), (0, -.33, -.55)], .055, .045, 'glow_blue')

        for s, side in ((-1, 'l'), (1, 'r')):
            a = m.part('arm_' + side + suffix)
            a.chain([(0, 0, 0), (s * .37, -.65, -.08),
                     (s * .60, -1.19, -.43)], .34, .24, 'black')
            a.box((-.43, -.20, -.31), (.43, .23, .34), 'gold')
            a.box((-.39, -.13, -.39), (.39, .30, .30), 'plate')
            a.ellipsoid((s * .38, -.69, -.10), (.32, .24, .30), 'gold')
            a.capsule((s * .43, -.77, -.17), (s * .60, -1.10, -.41), .30, .28, 'plate')
            a.ellipsoid((s * .62, -1.23, -.43), (.29, .26, .24), 'black')
            if side == 'r':
                light_sword(a, form)
            else:
                tower_shield(a)
            if form == 'celestial':
                a.chain([(s * .17, .10, -.47), (s * .23, -.18, -.49),
                         (s * .36, -.48, -.35)], .055, .047, 'glow_blue')

            c = m.part('cloth_' + side + suffix)
            color = 'night' if form == 'celestial' else 'red'
            fold = 'night_fold' if form == 'celestial' else 'red_fold'
            # Two connected halves of one mantle, flaring behind the legs.
            quad(c, (-.57, 0, 0), (.57, 0, 0),
                 (s * .61 + .82, -4.86, .88), (s * .61 - .82, -4.86, .88), .22, color)
            for offset in (-.32, .33):
                c.chain([(offset, -.16, -.13), (offset + s * .30, -2.3, .19),
                         (offset * 1.4 + s * .58, -4.66, .69)], .10, .13, fold)
            c.ellipsoid((0, -.05, -.15), (.085, .085, .06), 'glow_gold')
            if form == 'celestial':
                for i in range(11):
                    y = -.45 - i * .37
                    x = ((i * 7) % 11 / 11 - .5) * .95 + s * (-y) * .12
                    z = (-y) / 4.86 * .88
                    for face in (-1, 1):
                        c.ellipsoid((x, y, z + face * .19), (.055, .06, .055),
                                    'glow_white' if i % 3 == 0 else 'glow_blue')

    m.joint('head', 'head', (0, 6.375, -.015), 'head')
    j = m.part('jaw')
    j.box((-.26, -.13, -.09), (.26, .06, .13), 'black')
    j.capsule((-.23, -.14, -.12), (.23, -.14, -.12), .047, .047, 'gold')
    m.joint('jaw', 'jaw', (0, -.46, -.28), 'jaw', parent_limb='head')
    leg = m.part('leg')
    leg.chain([(0, 0, 0), (0, -1.22, -.02), (0, -2.49, -.04)], .35, .27, 'black')
    leg.box((-.29, -.99, -.31), (.29, -.20, .26), 'plate')
    leg.ellipsoid((0, -1.34, -.24), (.34, .32, .23), 'gold')
    leg.box((-.29, -2.48, -.30), (.29, -1.55, .25), 'plate')
    leg.capsule((0, -1.65, -.37), (0, -2.42, -.37), .075, .075, 'gold')
    leg.box((-.37, -2.875, -.61), (.37, -2.49, .27), 'black')
    leg.box((-.37, -2.84, -.66), (.37, -2.72, -.55), 'gold')
    for s, side in ((-1, 'l'), (1, 'r')):
        m.joint('leg_' + side, 'leg', (s * .53, 2.875, .04), 'leg', -s)
        m.joint('arm_' + side, 'arm_' + side, (s * 1.32, 5.50, -.03), 'arm', -s, throws=side == 'r')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .56, 5.27, .61), 'cloth', -s)
    m.hand = (.67, -.77, -.43)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', hover=0,
                   bob=.014, waddle=0, glow_strength=1.3,
                   variants={form: {base: base + '_' + form for base in
                                    ('body', 'head', 'arm_l', 'arm_r', 'cloth_l', 'cloth_r')}
                             for form in ('exalted', 'celestial')})
    return m


def heart_spire():
    m = EndgameModel('heart_spire', .10, {
        'black': (25, 29, 39), 'facet': (43, 49, 61), 'gold': (182, 135, 57),
        'heart': (150, 19, 46), 'heart_shade': (86, 12, 36),
        'glow_heart': (250, 38, 69), 'glow_teal': (54, 222, 209),
    })
    b = m.part('body')
    b.box((-1.00, 0, -.84), (1.00, .25, .84), 'black')
    b.box((-.91, .25, -.75), (.91, .40, .75), 'gold')
    b.box((-.78, .40, -.65), (.78, .67, .65), 'black')
    # A solid tapered four-sided obelisk with a narrow spear point.
    for i in range(34):
        y = .64 + i * .10
        r = .68 - i / 33 * .28
        b.box((-r, y, -r * .80), (r, y + .12, r * .80), 'black')
        b.box((r * .78, y, -r * .80), (r, y + .12, r * .80), 'facet')
    for x in (-1, 1):
        for z in (-1, 1):
            b.capsule((x * .67, .67, z * .53), (x * .40, 4.02, z * .32), .065, .047, 'gold')
    for y, r in ((.76, .68), (3.77, .43)):
        b.box((-r - .06, y, -r * .80 - .06), (r + .06, y + .12, r * .80 + .06), 'gold')
    for i in range(9):
        r = .40 * (1 - i / 9)
        b.box((-r, 4.02 + i * .09, -r * .80), (r, 4.12 + i * .09, r * .80), 'black')
    # Three spare forked runes on all four sides, on the exposed surface.
    for y in (1.25, 2.21, 3.17):
        r = .68 - (y - .64) / 3.30 * .28
        for axis in ('x', 'z'):
            for s in (-1, 1):
                def at(u, v):
                    return (u, v, s * (r * .8 + .045)) if axis == 'z' else (s * (r + .045), v, u)
                b.capsule(at(0, y - .21), at(0, y + .21), .045, .045, 'glow_teal')
                for branch in (-1, 1):
                    b.capsule(at(0, y - .02), at(branch * .18, y + .13), .045, .040, 'glow_teal')
    # The claws grow from the obelisk shoulder and visibly contact the heart.
    for s in (-1, 1):
        for z in (-.22, .22):
            b.chain([(s * .36, 3.75, z), (s * .78, 4.34, z * 1.8),
                     (s * .82, 5.03, z * 1.7), (s * .55, 5.39, z)], .14, .045, 'gold')
    # Two lobes and a pointed bottom make a heart, rather than a red diamond.
    b.triangle((-.67, 5.43, 0), (.67, 5.43, 0), (0, 4.56, 0), .63, 'heart_shade')
    b.ellipsoid((-.29, 5.59, 0), (.38, .40, .32), 'heart')
    b.ellipsoid((.29, 5.59, 0), (.38, .40, .32), 'heart')
    b.triangle((-.58, 5.45, -.30), (.53, 5.45, -.30), (0, 4.62, -.18), .11, 'heart')
    b.triangle((-.45, 5.56, -.29), (-.12, 5.73, -.31), (.08, 5.04, -.31), .10, 'glow_heart')
    b.chain([(-.20, 5.45, -.36), (-.10, 5.24, -.38),
             (.12, 5.33, -.36), (.02, 4.94, -.29)], .065, .035, 'glow_heart')
    m.hand = (0, 5.30, -.40)
    m.extra = dict(hover=0, bob=0, waddle=0, glow_strength=1.15)
    return m


BUILDERS = {'ysolde': ysolde, 'veyl': veyl, 'heart_spire': heart_spire}


def assemble_phase(folder, rig, swaps):
    def origin(name):
        spec = rig['limbs'][name]
        parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
        return tuple(spec['pivot'][k] + parent[k] for k in range(3))
    full = {}
    placements = [('body', (0, 0, 0))] + [(s['part'], origin(n)) for n, s in rig['limbs'].items()]
    for base, pivot in placements:
        part = swaps.get(base, base)
        info = rig['parts'][part]
        for suffix in ('', '_glow'):
            if suffix and not info.get('glow'):
                continue
            if not suffix and not info.get('solid', True):
                continue
            for pos, rgb in read_vox(folder / (part + suffix + '.vox')).items():
                at = tuple(pos[k] + info['frame_min'][k] + pivot[k] for k in range(3))
                full[at] = rgb, bool(suffix)
    return full


def preview_sheet(names, path):
    font = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 25)
    small = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 18)
    rows = []
    for name in names:
        folder = ROOT / 'creatures' / name
        rig = json.loads((folder / 'rig.json').read_text())
        for phase, swaps in [('base', {})] + list(rig.get('variants', {}).items()):
            vox = assemble_phase(folder, rig, swaps)
            y = [p[1] for p in vox]
            height = (max(y) - min(y) + 1) * rig['voxel_size']
            assert abs(height - HEIGHTS[name]) < .001, (name, phase, height)
            row = Image.new('RGB', (1440, 478), '#161d27')
            draw = ImageDraw.Draw(row)
            draw.text((20, 8), f'{name} - {phase} - {height:g} m', font=font, fill='#eee4d2')
            for i, yaw in enumerate((0, 35, 205)):
                row.paste(render(vox, 472, 410, yaw=yaw), (8 + i * 478, 47))
                draw.text((24 + i * 478, 451), ('Front', 'Three-quarter', 'Back')[i],
                          font=small, fill='#b5c5d5')
            rows.append(row)
    sheet = Image.new('RGB', (1440, 478 * len(rows)), '#161d27')
    for i, row in enumerate(rows):
        sheet.paste(row, (0, i * 478))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', help='Creature ids, or all three when omitted')
    parser.add_argument('--sheet', type=Path, help='Render all base and phase sculpts')
    args = parser.parse_args()
    names = args.names or list(BUILDERS)
    unknown = set(names) - BUILDERS.keys()
    if unknown:
        parser.error('Unknown creature ids: ' + ', '.join(sorted(unknown)))
    for name in names:
        m = BUILDERS[name]()
        folder = m.save()
        print(f'{name}: {HEIGHTS[name]:g} m, {m.vs:g} m voxels, {len(m.parts)} parts -> {folder}', flush=True)
    if args.sheet:
        preview_sheet(names, args.sheet)
        print(f'Preview: {args.sheet}', flush=True)


if __name__ == '__main__':
    main()
