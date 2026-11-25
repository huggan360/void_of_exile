#!/usr/bin/env python3
"""Sundered Throne, Sunken Lion Temple and Lost Vaults creature sculptures.

    python3 tools/make_big_dungeon_creatures_b.py
    python3 tools/make_big_dungeon_creatures_b.py --sheet tmp_review/dungeons/creatures_b.png

Writes only the twenty-one named creature folders and requested preview sheets.
Uses the meter-based monster workshop, its material ramps and VOX axis order.
Boss phases have common frames and head-relative jaws. No engine is required.
"""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, ring
from make_creatures import fit_frame, write_vox
from preview_voxel_batch import ROOT, read_vox, render


SOURCE = 'tools/make_big_dungeon_creatures_b.py'
THRONE = {
    'slate': (69, 78, 104), 'edge': (117, 133, 162),
    'dark': (27, 28, 48), 'crystal': (143, 91, 200),
    'cape': (135, 36, 59), 'glow': (151, 224, 255),
}
TEMPLE = {
    'sand': (204, 161, 91), 'gold': (227, 181, 58),
    'lapis': (34, 69, 127), 'dark': (36, 34, 49),
    'linen': (235, 222, 181), 'glow': (117, 239, 216),
}
VAULT = {
    'marble': (219, 221, 216), 'gold': (185, 146, 69),
    'void': (23, 18, 42), 'violet': (94, 53, 138),
    'shadow': (142, 151, 167), 'glow': (202, 117, 255),
}
HEIGHTS = dict(zip((
    'shard_sentinel', 'crystal_wraith', 'slate_wyrm', 'shattered_squire',
    'prism_eye', 'the_twin_gargoyle', 'ostrael', 'temple_cat', 'jackal_priest',
    'sand_cobra', 'gilded_lioness', 'scarab_swarm', 'the_temple_guardian', 'ankhara',
    'vault_cultist', 'void_crawler', 'marble_knight', 'choir_shade', 'void_eye',
    'the_vault_keeper', 'nhul',
), (2.6, 2., 1.4, 1.6, 1.2, 3., 7., 1., 2., 1.6, 1.6, 1., 3.2, 6.5,
    1.9, 1., 2.8, 2.2, 1.3, 3.2, 8.)))


class DungeonModel(Model):
    """Fit occupied volumes in world space and export without deleting files.

    Only this generator's own folders may be regenerated. Nested joints and
    alternate meshes use the same vertical fit. Every swap family has exactly
    the same SIZE and frame_min, including its solid and emissive components.
    """
    def __init__(self, name, palette, boss=False):
        self.height = HEIGHTS[name]
        self.cells = 64 if boss else 40
        super().__init__(name, self.height / self.cells, palette)

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated folder: {folder}')
        raw = {n: p.voxels(hollow_above=6000) for n, p in self.parts.items()}
        assert all(raw.values()), f'{self.name}: empty part'

        def origin(limb):
            spec = self.limbs[limb]
            parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
            assert not spec.get('yaw')
            return tuple(parent[i] + spec['pivot'][i] for i in range(3))

        origins = {n: origin(n) for n in self.limbs}
        pivots = {'body': (0, 0, 0)}
        pivots.update({s['part']: origins[n] for n, s in self.limbs.items()})
        families = {}
        for swaps in self.extra.get('variants', {}).values():
            for base, alternate in swaps.items():
                families.setdefault(base, {base}).add(alternate)
                pivots[alternate] = pivots[base]
        assert set(pivots) == set(raw), f'{self.name}: unreferenced part'
        ys = [p[1] + pivots[n][1] for n, vox in raw.items() for p in vox]
        low, high = min(ys), max(ys)
        ratio = self.cells / (high - low + 1)

        def mapped(y):
            return round((y - low) * ratio)

        new_origins = {n: (p[0], mapped(p[1]), p[2]) for n, p in origins.items()}
        limbs = {}
        for n, spec in self.limbs.items():
            parent = new_origins.get(spec.get('parent_limb'), (0, 0, 0))
            limbs[n] = dict(spec, pivot=[new_origins[n][i] - parent[i] for i in range(3)])
        painted = {}
        for n, vox in raw.items():
            old = pivots[n]
            new = (0, 0, 0) if n == 'body' or n.startswith('body_') else (old[0], mapped(old[1]), old[2])
            fitted = {}
            for (x, y, z), color in vox.items():
                start = math.floor((y + old[1] - low) * ratio + 1e-8)
                stop = math.ceil((y + old[1] - low + 1) * ratio - 1e-8)
                for yy in range(start, stop):
                    fitted[(x, yy - new[1], z)] = color
            painted[n] = self._shade(fitted)
        palette = self._full_palette()
        frames = {}
        for names in list(families.values()) + [{n} for n in raw if not any(n in f for f in families.values())]:
            union = {p: c for n in names for p, c in painted[n].items()}
            minimum, size = fit_frame(union)
            minimum, size = tuple(c - 1 for c in minimum), tuple(c + 2 for c in size)
            assert max(size) <= 256
            for n in names:
                frames[n] = (minimum, size)
        folder.mkdir(parents=True, exist_ok=True)
        info = {}
        for n, vox in painted.items():
            minimum, size = frames[n]
            solid = {p: c for p, c in vox.items() if not c.startswith('glow')}
            glow = {p: c for p, c in vox.items() if c.startswith('glow')}
            info[n] = dict(frame_min=list(minimum))
            if solid:
                write_vox(str(folder / (n + '.vox')), solid, palette, minimum, size)
            else:
                info[n]['solid'] = False
            if glow:
                write_vox(str(folder / (n + '_glow.vox')), glow, palette, minimum, size)
                info[n]['glow'] = True
        hand = [round(c / self.vs) for c in self.hand]
        limb = self.extra.get('hand_limb')
        hand[1] = mapped(hand[1] + (origins[limb][1] if limb else 0)) - (new_origins[limb][1] if limb else 0)
        rig = dict(voxel_size=self.vs, parts=info, limbs=limbs, hand=hand,
                   art_source=SOURCE, art_height_m=self.height, **self.extra)
        (folder / 'rig.json').write_text(json.dumps(rig, indent=2) + '\n')
        full = dict(painted['body'])
        for n, spec in limbs.items():
            at = new_origins[n]
            for p, c in painted[spec['part']].items():
                full[tuple(p[i] + at[i] for i in range(3))] = c
        minimum, size = fit_frame(full)
        assert max(size) <= 256
        assert size[1] == self.cells, (self.name, size[1], self.cells)
        write_vox(str(folder / 'model.vox'), full, palette, minimum, size)
        return folder


def crystal(p, at, radius, height, color='crystal', facet='glow'):
    """A broad faceted diamond with a restrained bright front edge."""
    x, y, z = at
    p.triangle((x - radius, y, z), (x, y + height * .65, z),
               (x + radius, y, z), radius * 1.3, color)
    p.triangle((x - radius, y, z), (x + radius, y, z),
               (x, y - height * .35, z), radius * 1.3, color)
    if facet:
        p.triangle((x, y + height * .58, z - radius * .7),
                   (x + radius * .67, y, z - radius * .7),
                   (x, y - height * .24, z - radius * .7), radius * .22, facet)


def eyes(p, gap, y, z, r, dark='dark'):
    for s in (-1, 1):
        p.box((s * gap - r * 1.5, y - r, z),
              (s * gap + r * 1.5, y + r, z + r), dark)
        p.box((s * gap - r * .70, y - r * .45, z - r * .6),
              (s * gap + r * .70, y + r * .60, z + r * .15), 'glow')


def legs(m, hip, spread, r, color, boot=None):
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'leg_' + side
        p = m.part(n)
        p.capsule((0, 0, 0), (0, -hip + r, 0), r, r * .8, color)
        p.box((-r, -hip, -r * 1.8), (r, -hip + r, r * .9), boot or color)
        m.joint(n, n, (s * spread, hip, 0), 'leg', -s)


def arm(m, side, at, length, radius, color, hand=None, reach=0):
    s = -1 if side == 'l' else 1
    n = 'arm_' + side
    p = m.part(n)
    p.chain([(0, 0, 0), (s * radius * .35, -length * .52, -.06),
             (reach, -length, -.16)], radius, radius * .75, color)
    p.ellipsoid((reach, -length, -.16), (radius, radius * 1.05, radius), hand or color)
    m.joint(n, n, (s * at[0], at[1], at[2]), 'arm', -s, throws=s > 0)
    return p


def skirt(p, top, hem, upper, lower, color, trim=None):
    for i in range(8):
        t = i / 7
        y = top + (hem - top) * t
        r = upper + (lower - upper) * t
        p.ellipsoid((0, y, .04), (r, (top - hem) / 10 + .025, r * .64), color)
    if trim:
        for s in (-1, 1):
            p.capsule((s * upper * .55, top, -upper * .55),
                      (s * lower * .55, hem, -lower * .55), .045, .055, trim)


def cloth(m, side, at, width, length, color, trim=None):
    s = -1 if side == 'l' else 1
    n = 'cloth_' + side
    p = m.part(n)
    p.triangle((-width, 0, 0), (width, 0, 0), (s * width + width, -length * .83, .14), .10, color)
    p.triangle((-width, 0, 0), (s * width + width, -length * .83, .14),
               (s * width - width, -length, .18), .10, color)
    if trim:
        p.capsule((s * width - width * .7, -.08, -.06),
                  (s * width - width * .7, -length * .85, .10), .035, .035, trim)
    m.joint(n, n, (s * at[0], at[1], at[2]), 'cloth', -s)


def helm(m, at, r, metal, rim, dark='dark'):
    # Join the helmet to its breastplate even beneath a high square gorget.
    m.parts['body'].capsule((0, at[1] - r * 1.40, at[2]),
                            (0, at[1] - r * .40, at[2]), r * .44, r * .44, metal)
    h = m.part('head')
    h.box((-r, -r * .65, -r * .8), (r, r * .66, r * .7), metal)
    h.ellipsoid((0, r * .60, 0), (r, r * .48, r * .8), metal)
    eyes(h, r * .43, r * .04, -r * .94, r * .15, dark)
    h.box((-r * .09, -r * .65, -r * 1.04), (r * .09, r * .60, -r * .84), rim)
    m.joint('head', 'head', at, 'head')
    return h


def shield(p, at, width, height, base, trim):
    x, y, z = at
    p.box((x - width, y - height * .60, z), (x + width, y + height * .45, z + .10), trim)
    p.triangle((x - width, y - height * .58, z), (x + width, y - height * .58, z),
               (x, y - height, z), .12, trim)
    p.box((x - width * .76, y - height * .54, z - .035),
          (x + width * .76, y + height * .30, z), base)


def shard_sentinel():
    m = DungeonModel('shard_sentinel', THRONE)
    b = m.part('body')
    b.box((-.34, .82, -.22), (.34, 1.82, .24), 'slate')
    b.triangle((-.32, 1.78, -.27), (.32, 1.78, -.27), (0, 1.08, -.32), .12, 'edge')
    b.chain([(-.18, 1.77, -.35), (-.04, 1.52, -.36), (-.12, 1.34, -.34)], .025, .025, 'glow')
    for s in (-1, 1):
        b.box((s * .37 - .19, 1.62, -.24), (s * .37 + .19, 1.88, .25), 'slate')
    h = helm(m, (0, 2.11, 0), .27, 'slate', 'edge')
    crystal(h, (0, .28, .025), .105, .40)
    legs(m, .88, .20, .14, 'slate', 'edge')
    p = arm(m, 'l', (.47, 1.69, 0), .58, .13, 'slate')
    shield(p, (-.05, -.40, -.35), .25, .58, 'slate', 'edge')
    crystal(p, (-.05, -.34, -.41), .11, .29)
    p = arm(m, 'r', (.47, 1.69, 0), .58, .13, 'slate')
    p.capsule((.12, -1.57, -.17), (.12, .46, -.17), .045, .045, 'edge')
    crystal(p, (.12, .52, -.17), .17, .68)
    m.hand = (.12, .87, -.17)
    m.extra = dict(hand_limb='arm_r', waddle=.035, bob=0)
    return m


def crystal_wraith():
    m = DungeonModel('crystal_wraith', THRONE)
    b = m.part('body')
    b.capsule((0, .48, .08), (0, 1.22, .02), .08, .30, 'dark')
    for s in (-1, 1):
        crystal(b, (s * .21, 1.04, 0), .17, .72, facet=None)
        b.chain([(s * .18, .91, .03), (s * .27, .54, .13), (s * .13, .20, .25)], .10, .018, 'crystal')
    crystal(b, (0, .80, -.23), .13, .47, 'glow', None)
    h = m.part('head')
    crystal(h, (0, 0, 0), .27, .66, facet=None)
    h.triangle((-.22, .10, -.20), (.22, .10, -.20), (0, -.18, -.26), .10, 'dark')
    eyes(h, .11, .055, -.29, .045)
    m.joint('head', 'head', (0, 1.55, -.03), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        p = m.part(n)
        p.chain([(0, 0, 0), (s * .18, -.22, -.05), (s * .14, -.52, -.23)], .11, .035, 'crystal')
        crystal(p, (s * .14, -.52, -.23), .065, .20, 'glow', None)
        m.joint(n, n, (s * .29, 1.28, .02), 'arm', -s, throws=s > 0)
    m.extra = dict(hover=.22, bob=.045, waddle=0)
    return m


def beast_legs(m, front, back, hip, spread, r, color, foot=None):
    for row, z in enumerate((front, back)):
        for s, side in ((-1, 'l'), (1, 'r')):
            n = f'leg_{side}_{row}'
            p = m.part(n)
            p.chain([(0, 0, 0), (s * .035, -hip * .46, .07), (0, -hip + r, -.035)], r, r * .65, color)
            p.box((-r, -hip, -r * 1.8), (r, -hip + r, r), foot or color)
            m.joint(n, n, (s * spread, hip, z), 'leg', -s * (1 if row else -1))


def slate_wyrm():
    m = DungeonModel('slate_wyrm', THRONE)
    b = m.part('body')
    b.ellipsoid((0, .59, .12), (.30, .27, .90), 'slate')
    b.ellipsoid((0, .64, -.49), (.33, .27, .33), 'edge')
    for i in range(7):
        crystal(b, (0, .88 - i * .025, -.58 + i * .22), .14 - i * .008,
                .48 - i * .025, facet='glow' if i % 2 == 0 else None)
    h = m.part('head')
    h.box((-.24, -.12, -.41), (.24, .14, .14), 'slate')
    h.ellipsoid((0, .13, -.05), (.28, .17, .29), 'edge')
    eyes(h, .18, .10, -.30, .05)
    h.box((-.20, -.075, -.45), (.20, -.035, -.39), 'dark')
    for s in (-1, 1):
        crystal(h, (s * .23, .16, .14), .09, .30, facet=None)
    m.joint('head', 'head', (0, .70, -.91), 'head')
    beast_legs(m, -.44, .61, .40, .27, .10, 'slate', 'dark')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.13, -.04, .40), (.35, -.12, .72), (.49, -.12, .94)], .22, .018, 'slate')
    for i in range(3):
        crystal(t, (.10 + i * .13, .12 - i * .035, .30 + i * .22), .085, .23, facet=None)
    m.joint('tail', 'tail', (0, .58, .88), 'tail')
    m.hand = (0, .72, -1.35)
    m.extra = dict(waddle=.045, bob=0)
    return m


def shattered_squire():
    m = DungeonModel('shattered_squire', THRONE)
    b = m.part('body')
    b.box((-.22, .54, -.15), (.22, 1.08, .16), 'dark')
    for s in (-1, 1):
        b.triangle((s * .02, 1.10, -.20), (s * .25, .99, -.20),
                   (s * .15, .63, -.23), .11, 'crystal')
        crystal(b, (s * .28, 1.07, .02), .13, .32, facet=None)
    b.capsule((-.035, 1.04, -.27), (.08, .70, -.27), .025, .025, 'glow')
    h = helm(m, (0, 1.32, -.02), .21, 'crystal', 'edge')
    h.chain([(-.13, .19, -.15), (-.06, .08, -.24), (-.11, -.10, -.24)], .032, .028, 'dark')
    legs(m, .57, .14, .09, 'slate')
    p = arm(m, 'l', (.28, 1.02, 0), .36, .085, 'slate')
    shield(p, (-.02, -.22, -.26), .20, .32, 'crystal', 'edge')
    p = arm(m, 'r', (.28, 1.02, 0), .36, .085, 'slate')
    p.capsule((.02, -.47, -.17), (.02, .03, -.17), .035, .035, 'edge')
    crystal(p, (.02, .16, -.17), .10, .55)
    m.extra = dict(waddle=.055, bob=0)
    return m


def prism_eye():
    m = DungeonModel('prism_eye', THRONE)
    b = m.part('body')
    crystal(b, (0, .59, 0), .42, .96, facet=None)
    b.ellipsoid((0, .61, -.26), (.30, .23, .11), 'dark')
    b.ellipsoid((0, .61, -.36), (.18, .18, .06), 'glow')
    b.box((-.045, .47, -.43), (.045, .76, -.38), 'dark')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'wing_' + side
        p = m.part(n)
        crystal(p, (s * .19, 0, 0), .12, .33, facet=None)
        m.joint(n, n, (s * .38, .59, .04), 'wing', -s)
    m.hand = (0, .61, -.44)
    m.extra = dict(hover=.25, bob=.05, waddle=0, flap_rate=2.5)
    return m


def the_twin_gargoyle():
    m = DungeonModel('the_twin_gargoyle', THRONE)
    b = m.part('body')
    b.ellipsoid((0, 1.25, .13), (.51, .65, .34), 'slate')
    b.triangle((-.39, 1.79, -.24), (.39, 1.79, -.24), (0, .89, -.38), .15, 'edge')
    crystal(b, (0, 1.35, -.43), .15, .46)
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'head_' + side
        h = m.part(n)
        h.ellipsoid((0, 0, 0), (.27, .29, .24), 'slate')
        h.box((-.22, -.19, -.35), (.22, -.04, -.12), 'edge')
        eyes(h, .11, .055, -.245, .042)
        for ss in (-1, 1):
            crystal(h, (ss * .21, .25, .02), .09, .54)
            h.capsule((ss * .13, -.07, -.33), (ss * .12, -.26, -.32), .04, .008, 'edge')
        m.joint(n, n, (s * .30, 2.16, -.07), 'head', -s)
        p = arm(m, side, (.53, 1.74, .04), .75, .18, 'slate')
        for i in range(3):
            x = (i - 1) * .105
            p.capsule((x, -.76, -.20), (x, -.96, -.32), .045, .01, 'edge')
        w = m.part('wing_' + side)
        points = [(0, 0, 0), (s * .55, .64, .12), (s * 1.35, .41, .17),
                  (s * 1.01, -.12, .14), (s * .67, -.48, .08)]
        for i in range(1, 4):
            w.triangle(points[0], points[i], points[i + 1], .12, 'dark')
            w.capsule(points[0], points[i], .085, .05, 'edge')
        w.capsule(points[1], points[2], .085, .025, 'slate')
        crystal(w, points[1], .10, .32)
        m.joint('wing_' + side, 'wing_' + side, (s * .39, 1.85, .31), 'wing', -s)
    legs(m, .72, .32, .20, 'slate', 'edge')
    t = m.part('tail')
    t.chain([(0, 0, 0), (0, -.23, .44), (.29, -.20, .72), (.47, .01, .84)], .15, .02, 'slate')
    m.joint('tail', 'tail', (0, .92, .37), 'tail')
    m.extra = dict(waddle=.065, bob=0, flap_rate=1.8)
    return m


def ostrael():
    m = DungeonModel('ostrael', THRONE, boss=True)
    for form in ('base', 'fractured', 'forgotten'):
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        # A heavy broken seat is part of the silhouette, behind the seated king.
        b.box((-1.14, .13, -.03), (1.14, 2.30, 1.00), 'dark')
        b.box((-.95, 2.25, .53), (-.14, 5.67, 1.08), 'slate')
        b.box((-.08, 2.25, .53), (.95, 5.39, 1.08), 'slate')
        b.box((-.08, 2.25, .58), (.10, 4.86, 1.02), 'dark')
        for s in (-1, 1):
            b.box((s * 1.03 - .15, 1.74, -.57), (s * 1.03 + .15, 2.93, .83), 'slate')
            b.box((s * .84 - .16, 5.42, .57), (s * .84 + .16, 6.22 if s < 0 else 5.90, 1.05), 'edge')
        b.box((-.70, 2.45, -.47), (.70, 3.13, .52), 'slate')
        b.ellipsoid((0, 3.91, -.04), (.76, .96, .49), 'slate')
        b.capsule((0, 4.49, -.05), (0, 5.47, -.15), .27, .26, 'edge')
        b.triangle((-.72, 4.47, -.50), (.72, 4.47, -.50), (0, 3.33, -.62), .20, 'edge')
        b.box((-.68, 3.10, -.58), (.68, 3.30, .38), 'dark')
        for s in (-1, 1):
            b.ellipsoid((s * .87, 4.45, 0), (.46, .34, .50), 'slate')
            for i in range(2 + (form != 'base')):
                crystal(b, (s * (.86 + i * .18), 4.65 + i * .09, .08), .18,
                        .81 + i * .19, facet='glow' if form != 'base' else None)
        b.chain([(-.44, 4.53, -.56), (-.15, 4.17, -.64), (-.31, 3.94, -.62),
                 (.18, 3.62, -.58)], .035 if form != 'forgotten' else .075, .035, 'glow')
        if form == 'forgotten':
            b.triangle((-.46, 4.21, -.68), (.29, 4.08, -.68), (-.12, 3.68, -.66), .12, 'dark')
            crystal(b, (-.14, 3.99, -.74), .16, .48)
            for s in (-1, 1):
                crystal(b, (s * 1.22, 4.36, -.22), .23, 1.21)
        h = m.part('head' + suffix)
        h.box((-.43, -.30, -.30), (.43, .38, .32), 'slate')
        h.ellipsoid((0, .28, .02), (.47, .38, .39), 'slate')
        eyes(h, .21, .08, -.36, .075)
        h.box((-.07, -.25, -.48), (.07, .20, -.31), 'edge')
        h.box((-.48, .41, -.36), (.48, .57, .32), 'edge')
        for i in (-1, 0, 1):
            crystal(h, (i * .35, .65, -.06), .13, .89 if i == 0 else .62,
                    facet='glow' if form != 'base' else None)
        if form != 'base':
            h.chain([(-.23, .35, -.39), (-.09, .15, -.47), (-.19, -.17, -.43)], .04, .04, 'glow')
        if form == 'forgotten':
            crystal(h, (.46, .17, .03), .17, .62)
    m.joint('head', 'head', (0, 5.60, -.17), 'head')
    j = m.part('jaw')
    j.box((-.32, -.20, -.20), (.32, .06, .10), 'slate')
    j.box((-.21, -.02, -.24), (.21, .025, -.18), 'dark')
    m.joint('jaw', 'jaw', (0, -.35, -.14), 'jaw', parent_limb='head')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = m.part('arm_' + side)
        a.chain([(0, 0, 0), (s * .13, -.86, -.40), (-s * .83, -1.24, -1.08)], .27, .20, 'slate')
        a.ellipsoid((-s * .83, -1.24, -1.08), (.24, .25, .24), 'edge')
        if s > 0:
            # Hands meet a long diagonal grip; the blade clears the royal face.
            a.capsule((-1.30, -1.74, -1.10), (-.40, -.85, -1.10), .09, .09, 'dark')
            a.capsule((-.70, -.57, -1.10), (-.13, -1.14, -1.10), .10, .10, 'edge')
            a.triangle((-.50, -.52, -1.10), (.05, -1.04, -1.10),
                       (1.74, 1.18, -1.10), .23, 'crystal')
            a.triangle((-.47, -.55, -1.24), (1.74, 1.18, -1.24),
                       (-.14, -.79, -1.24), .065, 'glow')
        m.joint('arm_' + side, 'arm_' + side, (s * .87, 4.38, -.02), 'arm', -s, throws=s > 0)
        c = m.part('cloth_' + side)
        c.triangle((-.39, 0, 0), (.39, 0, 0), (s * .73, -3.51, .16), .16, 'cape')
        c.triangle((-.39, 0, 0), (s * .73, -3.51, .16), (s * .12, -3.24, .12), .16, 'cape')
        for i in range(3):
            x = s * (.16 + i * .22)
            c.triangle((x - .13, -2.87, .10), (x + .13, -2.87, .10),
                       (x + s * .12, -3.73 + i * .13, .15), .13, 'cape')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .89, 4.51, .18), 'cloth', -s)
        p = m.part('leg_' + side)
        p.chain([(0, 0, 0), (s * .12, -.24, -.72), (s * .12, -1.83, -.82)], .27, .23, 'slate')
        p.box((-.16, -2.07, -1.29), (.39, -1.72, -.55), 'edge')
        m.joint('leg_' + side, 'leg_' + side, (s * .43, 2.25, -.18), 'leg', -s)
    m.hand = (1.74, 1.18, -1.10)
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', waddle=0, bob=.012,
                   variants={f: {'body': 'body_' + f, 'head': 'head_' + f} for f in ('fractured', 'forgotten')})
    return m


def feline_head(m, at, r, armored=False):
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (r, r * .92, r * .87), 'sand')
    for s in (-1, 1):
        h.triangle((s * r * .40, r * .48, 0), (s * r * .95, r * .47, 0),
                   (s * r * .80, r * 1.25, .03), r * .5, 'gold' if armored else 'sand')
        h.ellipsoid((s * r * .33, -r * .28, -r * .78), (r * .43, r * .29, r * .37), 'linen')
    eyes(h, r * .47, r * .17, -r * .82, r * .15)
    h.ellipsoid((0, -r * .18, -r * 1.09), (r * .23, r * .17, r * .17), 'dark')
    h.box((-r * .035, -r * .48, -r * 1.09), (r * .035, -r * .25, -r), 'dark')
    if armored:
        h.triangle((-r * .42, r * .69, -r * .68), (r * .42, r * .69, -r * .68),
                   (0, -r * .06, -r * .98), r * .20, 'gold')
    m.joint('head', 'head', at, 'head')
    return h


def cat(name, lion=False):
    m = DungeonModel(name, TEMPLE)
    k = 1.6 if lion else 1.0
    b = m.part('body')
    b.ellipsoid((0, .54 * k, .07 * k), (.22 * k, .24 * k, .51 * k), 'sand')
    b.ellipsoid((0, .60 * k, -.31 * k), (.245 * k, .27 * k, .24 * k), 'sand')
    b.ellipsoid((0, .64 * k, -.43 * k), (.25 * k, .15 * k, .16 * k), 'gold')
    b.ellipsoid((0, .66 * k, -.55 * k), (.075 * k, .085 * k, .035 * k), 'glow')
    if lion:
        for s in (-1, 1):
            b.ellipsoid((s * .21 * k, .64 * k, -.25 * k), (.10 * k, .22 * k, .25 * k), 'gold')
            b.box((s * .23 * k - .04, .57 * k, -.34 * k), (s * .23 * k + .04, .68 * k, -.16 * k), 'lapis')
        b.ellipsoid((0, .74 * k, .03), (.20 * k, .07 * k, .32 * k), 'gold')
    feline_head(m, (0, .77 * k, -.52 * k), .205 * k, lion)
    beast_legs(m, -.31 * k, .39 * k, .40 * k, .17 * k, .065 * k, 'sand')
    t = m.part('tail')
    t.chain([(0, 0, 0), (.10 * k, .06 * k, .31 * k), (.20 * k, .30 * k, .57 * k),
             (.13 * k, .47 * k, .65 * k)], .065 * k, .03 * k, 'sand')
    if lion:
        t.ellipsoid((.13 * k, .47 * k, .65 * k), (.07 * k, .10 * k, .07 * k), 'lapis')
    m.joint('tail', 'tail', (0, .59 * k, .52 * k), 'tail')
    m.hand = (0, .74 * k, -.77 * k)
    m.extra = dict(waddle=.035, bob=0)
    return m


def temple_cat():
    return cat('temple_cat')


def gilded_lioness():
    return cat('gilded_lioness', True)


def sun_sceptre(p, x, y, z, length, r):
    p.capsule((x, y - length, z), (x, y - r * .85, z), r * .16, r * .16, 'gold')
    ring(p, (x, y, z), r, r * .19, 'gold', axis='z', n=20)
    # Offset double fins make our open ring sceptre its own silhouette.
    for s in (-1, 1):
        p.triangle((x + s * r * .26, y - r, z), (x + s * r * 1.25, y - r * 1.67, z),
                   (x + s * r * .20, y - r * 1.43, z), r * .30, 'lapis')
    p.ellipsoid((x, y, z), (r * .30, r * .30, r * .15), 'glow')


def jackal_priest():
    m = DungeonModel('jackal_priest', TEMPLE)
    b = m.part('body')
    skirt(b, 1.25, .27, .22, .36, 'linen', 'lapis')
    b.box((-.24, 1.14, -.18), (.24, 1.43, .18), 'lapis')
    b.triangle((-.24, 1.39, -.23), (.24, 1.39, -.23), (0, 1.11, -.28), .08, 'gold')
    h = m.part('head')
    h.ellipsoid((0, .04, 0), (.21, .24, .18), 'dark')
    h.capsule((0, -.04, -.12), (0, -.11, -.43), .13, .075, 'dark')
    for s in (-1, 1):
        h.triangle((s * .07, .16, 0), (s * .22, .15, .035), (s * .21, .57, .02), .11, 'dark')
        h.capsule((s * .18, .27, -.045), (s * .20, .45, -.04), .025, .015, 'gold')
        h.box((s * .13 - .045, .07, -.17), (s * .13 + .045, .115, -.135), 'glow')
    m.joint('head', 'head', (0, 1.61, -.025), 'head')
    legs(m, .38, .14, .075, 'dark', 'gold')
    arm(m, 'l', (.25, 1.32, 0), .48, .085, 'linen', 'dark')
    p = arm(m, 'r', (.25, 1.32, 0), .48, .085, 'linen', 'dark')
    sun_sceptre(p, .12, .24, -.18, 1.42, .17)
    m.extra = dict(waddle=.04, bob=0, hand_limb='arm_r')
    m.hand = (.12, .24, -.18)
    return m


def sand_cobra():
    m = DungeonModel('sand_cobra', TEMPLE)
    b = m.part('body')
    ring(b, (0, .16, .12), .37, .13, 'sand', n=24)
    b.chain([(.23, .19, .18), (.15, .37, .04), (0, .64, -.02), (0, 1.11, -.08)], .15, .13, 'sand')
    b.chain([(.30, .14, .30), (.57, .12, .40), (.67, .17, .30)], .12, .018, 'sand')
    h = m.part('head')
    h.ellipsoid((0, -.15, .055), (.40, .46, .12), 'lapis')
    for s in (-1, 1):
        h.chain([(s * .13, .13, -.075), (s * .31, -.05, -.075), (s * .19, -.42, -.075)], .045, .035, 'gold')
    h.ellipsoid((0, .09, -.075), (.20, .19, .22), 'sand')
    h.box((-.16, -.08, -.31), (.16, .035, -.09), 'sand')
    eyes(h, .13, .12, -.21, .04)
    h.box((-.12, -.045, -.34), (.12, -.01, -.28), 'dark')
    for s in (-1, 1):
        h.capsule((s * .08, -.035, -.32), (s * .07, -.17, -.32), .028, .006, 'linen')
    m.joint('head', 'head', (0, 1.19, -.08), 'head')
    m.hand = (0, 1.15, -.43)
    m.extra = dict(waddle=.025, bob=.015)
    return m


def scarab_swarm():
    m = DungeonModel('scarab_swarm', TEMPLE)
    centers = [(0, .51, 0, .19), (-.37, .77, .06, .13), (.34, .81, .09, .13),
               (-.31, .20, -.03, .115), (.37, .26, .08, .12), (.03, 1.0, .17, .105)]
    for i, (x, y, z, r) in enumerate(centers):
        n = 'body' if i == 0 else 'scarab_' + str(i)
        p = m.part(n)
        yy, xx, zz = (y, x, z) if i == 0 else (0, 0, 0)
        p.ellipsoid((xx, yy, zz), (r, r * .65, r * 1.30), 'gold')
        p.box((xx - r * .08, yy + r * .45, zz - r), (xx + r * .08, yy + r * .70, zz + r), 'lapis')
        p.ellipsoid((xx, yy, zz - r * 1.21), (r * .61, r * .48, r * .40), 'lapis')
        p.ellipsoid((xx, yy, zz - r * 1.49), (r * .25, r * .22, r * .15), 'glow')
        for s in (-1, 1):
            p.triangle((xx + s * r * .7, yy, zz), (xx + s * r * 1.9, yy + r * .17, zz - r * .5),
                       (xx + s * r * 1.4, yy, zz + r), r * .18, 'linen')
            for j in range(3):
                p.capsule((xx + s * r * .7, yy - r * .2, zz + (j - 1) * r * .8),
                          (xx + s * r * 1.35, yy - r * .50, zz + (j - 1) * r), r * .09, r * .07, 'lapis')
        if i:
            m.joint(n, n, (x, y, z), 'wing', (-1) ** i, amount=.25)
    m.extra = dict(hover=.30, bob=.055, waddle=0, flap_rate=5)
    m.hand = (0, .51, -.30)
    return m


def khopesh(p, x, y, z, k=1):
    p.capsule((x, y - .80 * k, z), (x, y - .35 * k, z), .06 * k, .06 * k, 'lapis')
    p.chain([(x, y - .35 * k, z), (x + .34 * k, y - .12 * k, z),
             (x + .42 * k, y + .28 * k, z), (x + .19 * k, y + .49 * k, z),
             (x - .05 * k, y + .47 * k, z)], .12 * k, .055 * k, 'gold')
    p.chain([(x + .38 * k, y - .11 * k, z - .08 * k), (x + .47 * k, y + .29 * k, z - .08 * k),
             (x + .20 * k, y + .54 * k, z - .08 * k)], .025 * k, .02 * k, 'linen')


def the_temple_guardian():
    m = DungeonModel('the_temple_guardian', TEMPLE)
    b = m.part('body')
    b.box((-.43, 1.00, -.27), (.43, 2.04, .28), 'sand')
    b.ellipsoid((0, 1.91, -.02), (.56, .30, .32), 'sand')
    b.box((-.43, 1.20, -.31), (.43, 1.34, .32), 'gold')
    skirt(b, 1.18, .73, .32, .47, 'lapis', 'gold')
    for s in (-1, 1):
        b.ellipsoid((s * .50, 2.04, 0), (.24, .19, .32), 'gold')
    h = feline_head(m, (0, 2.53, -.04), .39, True)
    # A squared stone mane, as opposed to the queen's smooth lioness face.
    for s in (-1, 1):
        h.box((s * .36 - .13, -.40, -.03), (s * .36 + .13, .27, .22), 'sand')
        h.box((s * .37 - .10, -.26, -.10), (s * .37 + .10, -.17, .03), 'gold')
    ring(h, (0, .54, .13), .30, .065, 'gold', axis='z', n=20)
    legs(m, 1.01, .25, .18, 'sand', 'gold')
    p = arm(m, 'l', (.57, 2.00, 0), .72, .16, 'sand')
    shield(p, (-.06, -.35, -.37), .30, .59, 'lapis', 'gold')
    ring(p, (-.06, -.34, -.43), .18, .04, 'gold', axis='z', n=18)
    p = arm(m, 'r', (.57, 2.00, 0), .72, .16, 'sand')
    khopesh(p, .06, -.11, -.20, 1.30)
    m.extra = dict(hand_limb='arm_r', waddle=.04, bob=0)
    m.hand = (.43, .29, -.20)
    return m


def ankhara():
    m = DungeonModel('ankhara', TEMPLE, boss=True)
    for form in ('base', 'radiant', 'eclipse'):
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        skirt(b, 3.40, .20, .64, 1.12, 'linen', 'gold')
        b.ellipsoid((0, 3.95, .07), (.68, .82, .43), 'gold')
        b.triangle((-.63, 4.44, -.34), (.63, 4.44, -.34), (0, 3.50, -.48), .19, 'lapis')
        b.box((-.68, 3.24, -.46), (.68, 3.49, .41), 'gold')
        crystal(b, (0, 3.40, -.57), .16, .41, 'glow', None)
        for s in (-1, 1):
            b.ellipsoid((s * .76, 4.49, .04), (.37, .22, .42), 'gold')
            b.triangle((s * .46, 3.17, -.48), (s * .14, 3.17, -.48),
                       (s * .62, .41, -.65), .11, 'lapis')
        if form == 'radiant':
            for y in (1.18, 1.84, 2.50):
                ring(b, (0, y, .04), .90 - y * .07, .045, 'gold', n=24)
        elif form == 'eclipse':
            b.triangle((-.53, 3.15, -.54), (.53, 3.15, -.54), (0, .41, -.77), .14, 'lapis')
            for s in (-1, 1):
                b.capsule((s * .42, 3.12, -.61), (s * .13, .69, -.81), .04, .04, 'glow')
        h = m.part('head' + suffix)
        h.ellipsoid((0, 0, 0), (.48, .52, .37), 'sand')
        for s in (-1, 1):
            h.ellipsoid((s * .40, .36, .03), (.18, .19, .14), 'gold')
            h.ellipsoid((s * .40, .37, -.09), (.09, .11, .04), 'lapis')
            h.ellipsoid((s * .17, -.18, -.34), (.24, .17, .19), 'linen')
            h.capsule((s * .36, .23, .12), (s * .51, -.53, .15), .14, .12, 'lapis')
            for y in (-.36, -.12, .12):
                h.box((s * .49 - .13, y, .0), (s * .49 + .13, y + .075, .11), 'gold')
        eyes(h, .22, .11, -.36, .075)
        h.ellipsoid((0, -.12, -.53), (.12, .10, .09), 'dark')
        # The open sun disc sits behind the ears, keeping the face readable.
        ring(h, (0, .50, .24), .67, .095, 'gold', axis='z', n=28)
        if form == 'eclipse':
            h.ellipsoid((0, .52, .24), (.53, .53, .065), 'dark')
            ring(h, (0, .52, .15), .55, .035, 'glow', axis='z', n=24)
        for i in range(9):
            a = math.pi * i / 8
            x, y = math.cos(a), math.sin(a)
            h.capsule((x * .71, .50 + y * .71, .24), (x * .90, .50 + y * .90, .24),
                      .075, .025, 'glow' if form == 'radiant' else 'gold')
    m.joint('head', 'head', (0, 5.05, -.02), 'head')
    j = m.part('jaw')
    j.ellipsoid((0, -.08, -.04), (.28, .15, .18), 'sand')
    j.box((-.16, -.02, -.23), (.16, .03, -.16), 'dark')
    m.joint('jaw', 'jaw', (0, -.31, -.21), 'jaw', parent_limb='head')
    for s, side in ((-1, 'l'), (1, 'r')):
        p = arm(m, side, (.84, 4.40, .02), 1.34, .22, 'gold', 'sand')
        p.capsule((s * .06, -.85, -.10), (s * .04, -1.08, -.14), .245, .245, 'lapis')
        if s > 0:
            sun_sceptre(p, .23, .72, -.20, 4.36, .39)
        else:
            ring(p, (0, -1.48, -.18), .23, .065, 'gold', axis='z', n=20)
        cloth(m, side, (.61, 4.41, .38), .24, 3.68, 'lapis', 'gold')
    m.extra = dict(animation_style='cantor', hand_limb='arm_r', waddle=0, bob=.015,
                   variants={f: {'body': 'body_' + f, 'head': 'head_' + f} for f in ('radiant', 'eclipse')})
    m.hand = (.23, .72, -.20)
    return m


def vault_cultist():
    m = DungeonModel('vault_cultist', VAULT)
    b = m.part('body')
    skirt(b, 1.22, .16, .24, .38, 'marble', 'shadow')
    b.box((-.25, 1.08, -.19), (.25, 1.40, .18), 'marble')
    b.capsule((-.22, 1.37, -.24), (.22, .94, -.25), .085, .075, 'violet')
    b.box((-.29, .93, -.25), (.29, 1.05, .23), 'violet')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.26, .31, .22), 'marble')
    h.triangle((-.20, .16, -.15), (.20, .16, -.15), (0, -.23, -.25), .12, 'void')
    eyes(h, .08, .02, -.245, .035, 'void')
    m.joint('head', 'head', (0, 1.60, -.015), 'head')
    legs(m, .30, .13, .075, 'shadow', 'void')
    arm(m, 'l', (.28, 1.34, 0), .48, .09, 'marble', 'shadow')
    a = arm(m, 'r', (.28, 1.34, 0), .48, .09, 'marble', 'shadow')
    a.ellipsoid((.02, -.42, -.20), (.14, .04, .13), 'gold')
    a.capsule((.02, -.42, -.20), (.02, -.13, -.20), .067, .06, 'violet')
    crystal(a, (.02, -.03, -.20), .075, .24, 'glow', None)
    m.hand = (.02, .10, -.20)
    m.extra = dict(waddle=.035, bob=0, hand_limb='arm_r')
    return m


def void_crawler():
    m = DungeonModel('void_crawler', VAULT)
    b = m.part('body')
    b.ellipsoid((0, .56, .20), (.30, .26, .37), 'void')
    b.ellipsoid((0, .52, -.26), (.24, .19, .24), 'violet')
    for s in (-1, 1):
        b.ellipsoid((s * .14, .70, .20), (.13, .15, .30), 'marble')
        for i in range(2):
            b.ellipsoid((s * (.075 + i * .095), .55 + i * .07, -.47 + i * .025), (.035, .04, .025), 'glow')
        b.chain([(s * .11, .44, -.42), (s * .20, .28, -.64), (s * .10, .25, -.71)], .06, .015, 'marble')
    for row in range(4):
        for s, side in ((-1, 'l'), (1, 'r')):
            n = f'leg_{side}_{row}'
            p = m.part(n)
            z = (row - 1.5) * .21
            p.chain([(0, 0, 0), (s * .29, .22, z * .35), (s * .58, -.40, z * .7)], .075, .025, 'void')
            p.ellipsoid((s * .29, .22, z * .35), (.10, .11, .10), 'marble')
            m.joint(n, n, (s * .20, .42, z), 'leg', -s * (-1) ** row)
    m.hand = (0, .53, -.53)
    m.extra = dict(waddle=.025, bob=0)
    return m


def marble_knight():
    m = DungeonModel('marble_knight', VAULT)
    b = m.part('body')
    b.box((-.42, .95, -.25), (.42, 1.96, .26), 'marble')
    b.triangle((-.37, 1.94, -.30), (.37, 1.94, -.30), (0, 1.16, -.35), .14, 'shadow')
    b.chain([(-.30, 1.98, -.34), (-.08, 1.76, -.40), (-.18, 1.49, -.40),
             (.22, 1.20, -.36)], .035, .035, 'gold')
    for s in (-1, 1):
        b.box((s * .46 - .22, 1.79, -.28), (s * .46 + .22, 2.07, .29), 'marble')
    h = helm(m, (0, 2.32, 0), .30, 'marble', 'gold', 'void')
    h.box((-.075, .27, -.06), (.075, .49, .10), 'gold')
    legs(m, 1.02, .24, .16, 'marble', 'shadow')
    p = arm(m, 'l', (.55, 1.94, 0), .65, .15, 'marble')
    shield(p, (-.05, -.39, -.38), .30, .63, 'marble', 'gold')
    p.chain([(-.22, -.08, -.43), (-.06, -.38, -.44), (-.17, -.62, -.44)], .027, .027, 'violet')
    p = arm(m, 'r', (.55, 1.94, 0), .65, .15, 'marble')
    p.capsule((.02, -1.35, -.18), (.02, .05, -.18), .065, .065, 'gold')
    p.box((-.21, -.05, -.30), (.25, .49, -.07), 'marble')
    p.box((-.24, .09, -.33), (.28, .20, -.04), 'gold')
    m.extra = dict(hand_limb='arm_r', waddle=.035, bob=0)
    m.hand = (.02, .49, -.18)
    return m


def choir_shade():
    m = DungeonModel('choir_shade', VAULT)
    b = m.part('body')
    skirt(b, 1.24, .32, .23, .43, 'marble', 'shadow')
    b.ellipsoid((0, 1.33, .01), (.30, .26, .20), 'marble')
    for s in (-1, 1):
        b.triangle((s * .07, .70, -.24), (s * .30, .72, -.20), (s * .37, .10, -.02), .10, 'violet')
    h = m.part('head')
    h.ellipsoid((0, .06, 0), (.25, .36, .20), 'marble')
    for s in (-1, 1):
        h.capsule((s * .07, .12, -.21), (s * .17, .16, -.18), .027, .027, 'void')
        h.chain([(s * .13, .10, -.23), (s * .13, -.09, -.24), (s * .17, -.26, -.20)], .026, .018, 'glow')
    h.ellipsoid((0, -.12, -.20), (.07, .10, .04), 'void')
    m.joint('head', 'head', (0, 1.77, -.03), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        p = arm(m, side, (.29, 1.41, .02), .52, .09, 'marble', reach=-s * .18)
        p.ellipsoid((-s * .18, -.49, -.24), (.075, .13, .045), 'marble')
        cloth(m, side, (.28, 1.31, .10), .13, .93, 'marble', 'shadow')
    m.extra = dict(hover=.28, bob=.035, waddle=0)
    return m


def void_eye():
    m = DungeonModel('void_eye', VAULT)
    b = m.part('body')
    b.ellipsoid((0, .64, 0), (.44, .35, .26), 'void')
    ring(b, (0, .64, -.13), .44, .075, 'violet', axis='z', n=24)
    b.ellipsoid((0, .64, -.25), (.23, .24, .065), 'glow')
    b.ellipsoid((0, .64, -.32), (.10, .18, .04), 'void')
    b.ellipsoid((-.065, .73, -.36), (.04, .05, .02), 'marble')
    for i in range(5):
        a = math.tau * i / 5 + .32
        crystal(b, (math.cos(a) * .58, .64 + math.sin(a) * .51, .06), .085, .19, 'marble', None)
    for s, side in ((-1, 'l'), (1, 'r')):
        p = m.part('wing_' + side)
        p.chain([(0, 0, 0), (s * .21, -.03, .12), (s * .35, -.22, .19)], .065, .01, 'violet')
        m.joint('wing_' + side, 'wing_' + side, (s * .42, .56, .04), 'wing', -s)
    m.hand = (0, .64, -.37)
    m.extra = dict(hover=.30, bob=.05, waddle=0, flap_rate=2.)
    return m


def lantern(p, x, y, z, r):
    ring(p, (x, y + r * 1.65, z), r * .44, r * .11, 'gold', axis='z', n=16)
    p.box((x - r, y - r, z - r * .70), (x + r, y + r, z + r * .70), 'violet')
    p.box((x - r * .72, y - r * .72, z - r * .81), (x + r * .72, y + r * .72, z - r * .70), 'glow')
    for s in (-1, 1):
        p.box((x + s * r * .88 - r * .12, y - r, z - r * .85),
              (x + s * r * .88 + r * .12, y + r, z + r * .70), 'gold')
    for yy in (-1, 1):
        p.box((x - r * 1.12, y + yy * r - r * .13, z - r * .85),
              (x + r * 1.12, y + yy * r + r * .13, z + r * .85), 'gold')
    p.box((x - r * .09, y - r, z - r * .92), (x + r * .09, y + r, z - r * .80), 'violet')


def key(p, at, k):
    x, y, z = at
    ring(p, (x, y, z), k * .14, k * .04, 'gold', axis='z', n=16)
    p.capsule((x, y - k * .13, z), (x, y - k * .65, z), k * .045, k * .045, 'gold')
    p.box((x, y - k * .65, z - k * .045), (x + k * .20, y - k * .56, z + k * .045), 'gold')
    p.box((x, y - k * .46, z - k * .045), (x + k * .13, y - k * .37, z + k * .045), 'gold')


def the_vault_keeper():
    m = DungeonModel('the_vault_keeper', VAULT)
    b = m.part('body')
    skirt(b, 1.84, .24, .42, .63, 'marble', 'shadow')
    b.box((-.43, 1.66, -.26), (.43, 2.45, .27), 'marble')
    b.capsule((0, 2.36, 0), (0, 2.78, -.025), .17, .17, 'shadow')
    b.box((-.48, 1.73, -.32), (.48, 1.91, .28), 'violet')
    for s in (-1, 1):
        b.ellipsoid((s * .47, 2.39, 0), (.25, .20, .31), 'marble')
        key(b, (s * .31, 1.66, -.45), .70)
    h = m.part('head')
    h.box((-.27, -.22, -.20), (.27, .31, .20), 'marble')
    h.box((-.32, .16, -.24), (.32, .30, .23), 'shadow')
    eyes(h, .13, .04, -.24, .05, 'void')
    h.box((-.15, -.15, -.25), (.15, -.10, -.20), 'violet')
    m.joint('head', 'head', (0, 2.85, -.025), 'head')
    legs(m, .48, .25, .13, 'shadow', 'marble')
    a = arm(m, 'l', (.53, 2.32, 0), .73, .15, 'marble')
    ring(a, (0, -.77, -.22), .17, .045, 'gold', axis='z', n=18)
    for i in range(3):
        key(a, ((i - 1) * .17, -.89 - (i % 2) * .11, -.23), .70)
    a = arm(m, 'r', (.53, 2.32, 0), .73, .15, 'marble')
    a.capsule((.04, -.75, -.20), (.04, -.94, -.20), .04, .04, 'gold')
    lantern(a, .04, -1.30, -.20, .25)
    m.extra = dict(hand_limb='arm_r', waddle=.035, bob=0)
    m.hand = (.04, -1.30, -.43)
    return m


def nhul():
    m = DungeonModel('nhul', VAULT, boss=True)
    for form in ('base', 'waking', 'unbound'):
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        # A tall narrow void under separated marble reliquary plates.
        skirt(b, 3.45, .23, .47, 1.01, 'void', 'violet')
        b.capsule((0, 2.80, .12), (0, 5.88, .04), .43, .69, 'void')
        for s in (-1, 1):
            b.triangle((s * .08, 5.58, -.52), (s * .69, 5.34, -.39),
                       (s * .39, 4.42, -.53), .22, 'marble')
            b.triangle((s * .16, 4.08, -.49), (s * .59, 4.15, -.34),
                       (s * .40, 3.51, -.46), .18, 'marble')
            b.ellipsoid((s * .87, 5.59, .03), (.37, .22, .45), 'marble')
            for i in range(3):
                crystal(b, (s * (.49 + i * .16), 2.88 - i * .67, -.24 - i * .08),
                        .17, .48, 'marble', None)
        b.chain([(-.16, 5.42, -.61), (.09, 5.09, -.64), (-.12, 4.80, -.62),
                 (.13, 4.42, -.58), (0, 3.71, -.56)], .045, .035, 'glow')
        if form != 'base':
            crystal(b, (0, 4.83, -.62), .21 if form == 'waking' else .32, .84, 'glow', None)
        if form == 'unbound':
            for s in (-1, 1):
                crystal(b, (s * 1.21, 4.95, .08), .21, .69, 'marble', None)
                b.chain([(s * .21, 5.57, -.65), (s * .41, 5.21, -.61), (s * .29, 4.65, -.62)], .07, .06, 'violet')
        h = m.part('head' + suffix)
        h.ellipsoid((0, .06, .08), (.49, .62, .31), 'void')
        # Two offset planes and a missing cheek give a broken mask silhouette.
        h.triangle((-.51, .55, -.25), (.07, .51, -.32), (-.35, -.41, -.36), .18, 'marble')
        h.triangle((.17, .48, -.32), (.48, .32, -.21), (.20, -.28, -.36), .18, 'marble')
        h.capsule((-.02, .20, -.37), (-.04, -.12, -.48), .075, .05, 'marble')
        eyes(h, .24, .13, -.39, .075, 'void')
        if form == 'unbound':
            h.triangle((.30, .05, -.41), (.50, -.11, -.22), (.30, -.39, -.34), .10, 'violet')
            crystal(h, (-.63, .04, -.12), .12, .40, 'marble', None)
        if form != 'base':
            h.chain([(-.29, .45, -.40), (-.18, .24, -.46), (-.31, -.09, -.45)], .035, .035, 'glow')
    m.joint('head', 'head', (0, 6.42, -.10), 'head')
    j = m.part('jaw')
    j.box((-.28, -.17, -.12), (.14, .04, .10), 'marble')
    j.box((-.18, -.02, -.17), (.10, .035, -.10), 'violet')
    m.joint('jaw', 'jaw', (0, -.42, -.22), 'jaw', parent_limb='head')
    for tier, y, reach, drop in ((0, 5.51, .45, 1.69), (1, 5.97, 1.40, .64), (2, 4.74, 1.13, 2.05)):
        for s, side in ((-1, 'l'), (1, 'r')):
            n = 'arm_' + side + (str(tier) if tier else '')
            p = m.part(n)
            p.chain([(0, 0, 0), (s * reach * .74, -drop * .50, .01),
                     (s * reach, -drop, -.31)], .14, .085, 'violet')
            p.ellipsoid((s * reach * .74, -drop * .50, .01), (.16, .18, .15), 'marble')
            p.ellipsoid((s * reach, -drop, -.31), (.16, .21, .11), 'void')
            for i in range(3):
                x = s * (reach + (i - 1) * .12)
                p.chain([(x, -drop - .10, -.33), (x + s * .05, -drop - .37, -.38),
                         (x + s * .13, -drop - .43, -.46)], .04, .018, 'marble')
            m.joint(n, n, (s * .82, y, .15 if tier else 0), 'arm', -s, throws=tier == 0 and s > 0)
    halo = m.part('halo')
    for i in range(13):
        a = math.tau * i / 13
        x, y = math.cos(a), math.sin(a)
        radius = 1.22 + (i % 3) * .10
        tangent = (-y, x)
        c = (x * radius, y * radius, 0)
        halo.triangle((c[0] - tangent[0] * .18, c[1] - tangent[1] * .18, 0),
                      (x * (radius + .32), y * (radius + .32), 0),
                      (c[0] + tangent[0] * .18, c[1] + tangent[1] * .18, 0), .16, 'marble')
        if i % 3 == 0:
            halo.capsule((x * radius, y * radius, -.11), (x * (radius + .17), y * (radius + .17), -.11), .04, .025, 'glow')
    m.joint('halo', 'halo', (0, 6.20, .55), 'sway')
    for side in ('l', 'r'):
        cloth(m, side, (.52, 3.08, .34), .20, 2.66, 'violet')
    m.extra = dict(animation_style='cantor', hover=.17, bob=.025, waddle=0,
                   hand_limb='arm_r', variants={f: {'body': 'body_' + f, 'head': 'head_' + f}
                                                 for f in ('waking', 'unbound')})
    m.hand = (.45, -1.92, -.40)
    return m


BUILDERS = {f.__name__: f for f in (
    shard_sentinel, crystal_wraith, slate_wyrm, shattered_squire, prism_eye,
    the_twin_gargoyle, ostrael, temple_cat, jackal_priest, sand_cobra,
    gilded_lioness, scarab_swarm, the_temple_guardian, ankhara,
    vault_cultist, void_crawler, marble_knight, choir_shade, void_eye,
    the_vault_keeper, nhul,
)}


def assembled(folder, form=None):
    rig = json.loads((folder / 'rig.json').read_text())
    swaps = rig.get('variants', {}).get(form, {})

    def origin(n):
        spec = rig['limbs'][n]
        parent = origin(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
        return tuple(parent[i] + spec['pivot'][i] for i in range(3))

    vox = {}
    for base, at in [('body', (0, 0, 0))] + [(s['part'], origin(n)) for n, s in rig['limbs'].items()]:
        part = swaps.get(base, base)
        frame = rig['parts'][part]['frame_min']
        for suffix in ('', '_glow'):
            path = folder / (part + suffix + '.vox')
            if path.exists() and (suffix or rig['parts'][part].get('solid', True)):
                for pos, rgb in read_vox(path).items():
                    vox[tuple(pos[i] + frame[i] + at[i] for i in range(3))] = (rgb, bool(suffix))
    return vox, rig


def sheet(names, out):
    """Three views of each sculpt and each phase, in the shared Bree Serif."""
    entries = []
    for n in names:
        rig = json.loads((ROOT / 'creatures' / n / 'rig.json').read_text())
        entries.append((n, None))
        entries.extend((n, f) for f in rig.get('variants', {}))
    w, h = 1080, 340
    im = Image.new('RGB', (w, h * len(entries)), '#161b23')
    d = ImageDraw.Draw(im)
    font = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 22)
    for row, (n, form) in enumerate(entries):
        vox, rig = assembled(ROOT / 'creatures' / n, form)
        occupied = (max(p[1] for p in vox) - min(p[1] for p in vox) + 1) * rig['voxel_size']
        assert math.isclose(occupied, HEIGHTS[n]), (n, form, occupied)
        title = n + ((' - ' + form) if form else '') + f' - {occupied:g} m'
        d.text((16, row * h + 6), title, font=font, fill='#eee2cb', stroke_width=1)
        for col, yaw in enumerate((0, 35, 125)):
            im.paste(render(vox, 356, 296, yaw=yaw), (col * 360, row * h + 39))
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out)
    print(f'Preview: {out}', flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('names', nargs='*')
    p.add_argument('--sheet', type=Path)
    args = p.parse_args()
    names = args.names or list(BUILDERS)
    unknown = set(names) - BUILDERS.keys()
    if unknown:
        p.error('Unknown creature ids: ' + ', '.join(sorted(unknown)))
    # Check the entire batch before creating anything, so a collision is clear.
    for n in names:
        folder = ROOT / 'creatures' / n
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated existing folder: {folder}')
    for n in names:
        m = BUILDERS[n]()
        m.save()
        print(f'{n}: {HEIGHTS[n]:g} m, {len(m.parts)} parts, {len(m.limbs)} joints', flush=True)
    if args.sheet:
        sheet(names, args.sheet)


if __name__ == '__main__':
    main()
