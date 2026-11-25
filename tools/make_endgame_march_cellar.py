#!/usr/bin/env python3
"""The Ashwood March and the Reliquary, original voxel sculpts in meters.

    python3 tools/make_endgame_march_cellar.py
    python3 tools/make_endgame_march_cellar.py --sheet tmp_review/endgame/march_cellar.png

Writes only the nine named creature folders and the requested preview. Reruns
may update this generator's own output; unrelated existing folders are refused.
No engine, imports, project files, or gameplay registration are needed.
"""
import argparse
import itertools
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, hood, ring
from make_common_batch_01 import export
from preview_voxel_batch import ROOT, assemble, read_vox, render


SOURCE = 'tools/make_endgame_march_cellar.py'
MARCH = {
    'iron': (57, 61, 67), 'edge': (105, 107, 108),
    'soot': (27, 25, 30), 'leather': (82, 51, 39),
    'plum': (83, 38, 67), 'bone': (209, 196, 166),
    'glow_ember': (255, 111, 29), 'smoke': (87, 81, 83),
}
CELLAR = {
    'oak': (112, 68, 38), 'grain': (62, 38, 29),
    'iron': (49, 47, 57), 'silver': (174, 178, 193),
    'plum': (86, 39, 75), 'wine': (38, 12, 29),
    'sheen': (107, 39, 65), 'skin': (170, 165, 171),
    'ivory': (228, 217, 192), 'gold': (195, 148, 66),
    'glow_wine': (238, 57, 72), 'glow_flame': (255, 197, 87),
}


class DungeonModel(Model):
    """Workshop parts with exact occupied heights, grounded feet, no cleanup.

    Fit all parts in world space, then restore joint-relative coordinates. This
    keeps pivot rounding from changing the requested height by one voxel and
    retains the standard meter-based Model, part, joint, shade and export APIs.
    These ordinary creatures have no nested limbs or phase parts.
    """

    def __init__(self, name, vs, palette, height, length=None, rough=()):
        super().__init__(name, vs, palette, rough)
        self.height, self.length = height, length

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            rig_path = folder / 'rig.json'
            if not rig_path.exists() or json.loads(rig_path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated existing folder: {folder}')
        raw = {n: p.voxels(hollow_above=6000) for n, p in self.parts.items()}
        assert all(raw.values()), f'{self.name}: empty part'
        pivots = {'body': (0, 0, 0)}
        for spec in self.limbs.values():
            assert not spec.get('parent_limb') and not spec.get('yaw')
            pivots[spec['part']] = tuple(spec['pivot'])
        full = [tuple(pos[i] + pivots[n][i] for i in range(3))
                for n, vox in raw.items() for pos in vox]
        limits = {1: (min(p[1] for p in full), max(p[1] for p in full),
                      round(self.height / self.vs))}
        if self.length:
            limits[2] = (min(p[2] for p in full), max(p[2] for p in full),
                         round(self.length / self.vs))

        def mapped(value, axis):
            if axis not in limits:
                return value
            low, high, count = limits[axis]
            return round((value - low) * (count - 1) / (high - low)) + (
                -count // 2 if axis == 2 else 0)

        def occupied_cells(value, axis):
            # Map voxel volumes rather than just centers: a slightly taller
            # fit must not open an empty row across a continuous liquid trail.
            if axis not in limits:
                return (value,)
            low, high, count = limits[axis]
            offset = -count // 2 if axis == 2 else 0
            start = math.floor((value - low) * count / (high - low + 1))
            stop = math.ceil((value - low + 1) * count / (high - low + 1))
            return range(start + offset, stop + offset)

        painted = {}
        for name, vox in raw.items():
            pivot = pivots[name]
            new_pivot = (0, 0, 0) if name == 'body' else tuple(mapped(pivot[i], i) for i in range(3))
            fitted = {}
            for pos, color in vox.items():
                cells = [occupied_cells(pos[i] + pivot[i], i) for i in range(3)]
                for cell in itertools.product(*cells):
                    fitted[tuple(cell[i] - new_pivot[i] for i in range(3))] = color
            painted[name] = self._shade(fitted)
            for spec in self.limbs.values():
                if spec['part'] == name:
                    spec['pivot'] = list(new_pivot)
        hand = [mapped(round(c / self.vs), i) for i, c in enumerate(self.hand)]
        if self.extra.get('hand_limb'):
            spec = self.limbs[self.extra['hand_limb']]
            old = pivots[spec['part']]
            hand = [mapped(round(c / self.vs) + old[i], i) - spec['pivot'][i]
                    for i, c in enumerate(self.hand)]
        rig = dict(voxel_size=self.vs, limbs=self.limbs, hand=hand,
                   art_source=SOURCE, **self.extra)
        _, full = export(folder, painted, self._full_palette(), rig)
        assert math.isclose((max(p[1] for p in full) - min(p[1] for p in full) + 1) * self.vs,
                            self.height)
        if self.length:
            assert math.isclose((max(p[2] for p in full) - min(p[2] for p in full) + 1) * self.vs,
                                self.length)
        return folder


def crown(p, x, y, z, size, color='edge'):
    """An open three-point iron crown, never a filled royal head silhouette."""
    p.box((x - size, y - size * .55, z), (x + size, y - size * .28, z + .045), color)
    for offset in (-1, 0, 1):
        xx = x + offset * size * .83
        p.box((xx - size * .14, y - size * .32, z),
              (xx + size * .14, y + size * (.60 if offset else .85), z + .045), color)


def goblet(p, at, r=.09, metal='silver', filled=True):
    x, y, z = at
    p.ellipsoid((x, y, z), (r, r * .18, r), metal)
    p.capsule((x, y, z), (x, y + r * 1.20, z), r * .20, r * .20, metal)
    p.capsule((x, y + r * 1.05, z), (x, y + r * 2.1, z), r * .48, r, metal)
    if filled:
        p.ellipsoid((x, y + r * 2.12, z), (r * .78, r * .15, r * .78), 'wine')
        p.ellipsoid((x + r * .30, y + r * 2.19, z - r * .22),
                    (r * .25, r * .12, r * .25), 'glow_wine')


def boots(m, hip, spread, radius, color='iron'):
    for s, side in ((-1, 'l'), (1, 'r')):
        name = 'leg_' + side
        p = m.part(name)
        p.capsule((0, 0, 0), (0, -hip + radius * .6, .01), radius, radius * .85, color)
        p.box((-radius, -hip, -radius * 1.8), (radius, -hip + radius, radius * .8), color)
        m.joint(name, name, (s * spread, hip, 0), 'leg', -s)


def arm(m, side, shoulder, length, radius, cloth, glove):
    s = -1 if side == 'l' else 1
    name = 'arm_' + side
    p = m.part(name)
    p.chain([(0, 0, 0), (s * .045, -length * .50, -.02),
             (s * .025, -length, -.14)], radius, radius * .70, cloth)
    p.ellipsoid((s * .025, -length, -.14), (radius * .9, radius, radius * .9), glove)
    m.joint(name, name, (s * shoulder[0], shoulder[1], shoulder[2]), 'arm', -s, throws=side == 'r')
    return p


def torso(m, bottom, top, width, depth, cloth):
    p = m.part('body')
    p.capsule((0, bottom, 0), (0, top, 0), width * .75, width, cloth)
    # Overpaint the rounded volume with a broad readable breastplate or coat.
    p.box((-width * .8, bottom, -depth), (width * .8, top + .07, depth), cloth)
    return p


def helm(m, at, r, metal='iron', rim='edge', eye='glow_ember'):
    h = m.part('head')
    h.box((-r, -.17, -r * .8), (r, .16, r * .75), metal)
    h.ellipsoid((0, .12, 0), (r, r * .62, r * .85), metal)
    h.box((-r * .86, -.025, -r), (r * .86, .045, -r * .78), 'soot' if metal == 'iron' else 'iron')
    h.box((-r * .65, -.005, -r * 1.06), (r * .65, .025, -r * .98), eye)
    h.box((-.025, -.16, -r * 1.11), (.025, .12, -r * .93), rim)
    m.joint('head', 'head', at, 'head')
    return h


def ash_footman():
    m = DungeonModel('ash_footman', .05, MARCH, 1.9)
    b = torso(m, .77, 1.40, .26, .18, 'iron')
    b.box((-.27, .80, -.23), (.27, .91, -.18), 'soot')
    for s in (-1, 1):
        b.box((s * .19 - .025, 1.0, -.205), (s * .19 + .025, 1.38, -.18), 'glow_ember')
        b.ellipsoid((s * .32, 1.42, 0), (.19, .13, .23), 'iron')
    helm(m, (0, 1.68, -.025), .22)
    boots(m, .80, .17, .105)
    a = arm(m, 'l', (.34, 1.40, 0), .47, .095, 'iron', 'soot')
    a.box((-.32, -.93, -.32), (.21, .19, -.20), 'edge')
    a.box((-.27, -.87, -.36), (.16, .13, -.31), 'plum')
    crown(a, -.055, -.26, -.405, .16)
    for y in (-.75, .02):
        for x in (-.21, .10):
            a.ellipsoid((x, y, -.405), (.025, .025, .025), 'bone')
    a = arm(m, 'r', (.34, 1.40, 0), .47, .095, 'iron', 'soot')
    a.capsule((.025, -1.11, -.14), (.025, .20, -.14), .035, .035, 'leather')
    a.triangle((-.09, .14, -.14), (.025, .44, -.14), (.14, .14, -.14), .07, 'edge')
    m.hand = (.025, .44, -.14)
    m.extra = dict(hand_limb='arm_r', waddle=.10, bob=0)
    return m


def ember_archer():
    m = DungeonModel('ember_archer', .05, MARCH, 1.8, rough=('leather',))
    b = torso(m, .76, 1.31, .20, .13, 'leather')
    b.box((-.23, .83, -.16), (.23, .91, .18), 'soot')
    b.capsule((-.18, 1.34, -.17), (.17, .94, -.18), .037, .037, 'bone')
    h = m.part('head')
    hood(h, (0, 0, 0), .20, 'soot', 'leather', point=.10)
    for x in (-.075, .075):
        h.box((x - .025, -.005, -.227), (x + .025, .025, -.195), 'glow_ember')
    m.joint('head', 'head', (0, 1.56, -.02), 'head')
    boots(m, .78, .15, .075, 'soot')
    c = m.part('cloak')
    c.triangle((-.23, 0, 0), (.23, 0, 0), (.26, -.82, .19), .075, 'plum')
    c.triangle((-.23, 0, 0), (.26, -.82, .19), (-.27, -.71, .15), .075, 'plum')
    for x, drop in ((-.21, .91), (-.06, .80), (.12, .96)):
        c.triangle((x - .075, -.61, .14), (x + .08, -.60, .14), (x, -drop, .20), .06, 'plum')
    m.joint('cloak', 'cloak', (0, 1.39, .16), 'cloth')
    b.capsule((.13, .95, .27), (.13, 1.44, .27), .11, .12, 'leather')
    for i in range(3):
        x = .045 + i * .075
        b.capsule((x, 1.27, .27), (x, 1.64, .27), .018, .018, 'bone')
        b.capsule((x, 1.58, .27), (x + .025, 1.74 - i * .025, .27), .045, .007, 'glow_ember')
    arm(m, 'l', (.24, 1.32, 0), .43, .07, 'leather', 'soot')
    a = arm(m, 'r', (.24, 1.32, 0), .43, .07, 'leather', 'soot')
    a.chain([(.02, .35, -.13), (.26, .07, -.20), (.32, -.36, -.23),
             (.26, -.77, -.20), (.02, -1.05, -.13)], .04, .04, 'leather')
    a.capsule((.02, .35, -.13), (.02, -1.05, -.13), .012, .012, 'glow_ember')
    a.capsule((.02, -.39, -.13), (.32, -.39, -.23), .025, .025, 'bone')
    m.hand = (.32, -.39, -.23)
    m.extra = dict(hand_limb='arm_r', waddle=.06, bob=0)
    return m


def cinder_hound():
    m = DungeonModel('cinder_hound', .04, MARCH, 1.2, length=1.8, rough=('soot',))
    b = m.part('body')
    b.ellipsoid((0, .65, .05), (.25, .27, .49), 'soot')
    b.ellipsoid((0, .76, -.28), (.28, .30, .28), 'iron')
    for s in (-1, 1):
        b.chain([(s * .23, .74, -.35), (s * .27, .64, -.14),
                 (s * .23, .72, .08), (s * .23, .63, .28)], .024, .018, 'glow_ember')
        b.chain([(s * .13, .91, -.14), (s * .23, .81, -.05),
                 (s * .24, .82, .13)], .02, .016, 'glow_ember')
    for i in range(5):
        z = -.34 + i * .13
        b.capsule((0, .90 - i * .025, z), (.025 * (i % 2), 1.09 - i * .04, z + .09),
                  .11, .015, 'smoke' if i % 2 else 'iron')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.20, .20, .21), 'iron')
    h.box((-.12, -.14, -.36), (.12, -.02, -.10), 'soot')
    h.ellipsoid((0, -.055, -.34), (.09, .06, .06), 'iron')
    for s in (-1, 1):
        h.capsule((s * .12, .12, .015), (s * .15, .33, .04), .072, .01, 'soot')
        h.ellipsoid((s * .13, .035, -.18), (.06, .05, .04), 'glow_ember')
        h.capsule((s * .085, -.08, -.26), (s * .085, -.19, -.26), .025, .007, 'bone')
    m.joint('head', 'head', (0, .87, -.48), 'head')
    for i, z in enumerate((-.28, .36)):
        for s, side in ((-1, 'l'), (1, 'r')):
            name = f'leg_{side}_{i}'
            p = m.part(name)
            p.chain([(0, 0, 0), (s * .02, -.20, .075 if i else -.015),
                     (0, -.47, -.025)], .08, .05, 'soot')
            p.box((-.07, -.55, -.14), (.07, -.45, .055), 'iron')
            p.capsule((s * .06, -.10, 0), (s * .05, -.31, .01), .018, .013, 'glow_ember')
            m.joint(name, name, (s * .20, .55, z), 'leg', -s * (1 if i else -1))
    t = m.part('tail')
    t.chain([(0, 0, 0), (.06, .07, .20), (.10, .03, .40), (.12, -.05, .50)], .10, .018, 'soot')
    t.capsule((.10, .03, .39), (.12, -.05, .50), .035, .015, 'glow_ember')
    m.joint('tail', 'tail', (0, .66, .45), 'tail')
    m.hand = (0, .81, -.83)
    m.extra = dict(waddle=.06, bob=0)
    return m


def march_standard():
    m = DungeonModel('march_standard', .065, MARCH, 2.6)
    b = torso(m, .79, 1.47, .32, .22, 'iron')
    b.box((-.20, .64, -.27), (.20, 1.45, -.22), 'plum')
    crown(b, 0, 1.18, -.32, .15)
    for s in (-1, 1):
        b.ellipsoid((s * .36, 1.48, 0), (.22, .15, .26), 'edge')
    helm(m, (0, 1.74, -.03), .24)
    boots(m, .83, .19, .13)
    arm(m, 'l', (.39, 1.43, 0), .46, .12, 'iron', 'soot')
    a = arm(m, 'r', (.39, 1.43, 0), .46, .12, 'iron', 'soot')
    x, z = .20, -.14
    a.capsule((x, -1.35, z), (x, .98, z), .045, .045, 'edge')
    a.capsule((x - .58, .76, z), (x + .58, .76, z), .045, .045, 'iron')
    a.box((x - .39, -.04, z + .04), (x + .39, .72, z + .10), 'plum')
    for dx in (-.26, 0, .26):
        a.triangle((x + dx - .13, -.02, z + .04), (x + dx + .13, -.02, z + .04),
                   (x + dx, -.23 - (.04 if dx == 0 else 0), z + .04), .065, 'plum')
    crown(a, x, .36, z - .02, .23, 'edge')
    crown(a, x, .96, z - .01, .22, 'edge')
    for s in (-1, 1):
        bx = x + s * .53
        a.capsule((bx, .75, z), (bx, .37, z), .022, .022, 'iron')
        a.capsule((bx, .23, z), (bx, .39, z), .08, .14, 'iron')
        a.capsule((bx, .40, z), (bx + s * .025, .62, z), .10, .008, 'glow_ember')
    m.hand = (x, .76, z)
    m.extra = dict(hand_limb='arm_r', waddle=.04, bob=0)
    return m


def cask_mimic():
    m = DungeonModel('cask_mimic', .04, CELLAR, 1.2, rough=('oak',))
    b = m.part('body')
    b.capsule((0, .48, 0), (0, .79, 0), .30, .35, 'oak')
    b.ellipsoid((0, .69, 0), (.39, .36, .37), 'oak')
    for y, r in ((.43, .31), (.63, .39), (.89, .34)):
        ring(b, (0, y, 0), r, .036, 'iron', n=24)
    for i in range(12):
        a = i * math.tau / 12
        b.capsule((math.cos(a) * .34, .48, math.sin(a) * .34),
                  (math.cos(a) * .35, .87, math.sin(a) * .35), .012, .012, 'grain')
    # A broad dark mouth separates the raised lid from the lower staves.
    b.ellipsoid((0, .99, -.035), (.33, .09, .31), 'wine')
    b.ellipsoid((0, .77, -.36), (.075, .075, .03), 'grain')
    b.capsule((0, .76, -.39), (.035, .52, -.42), .045, .02, 'wine')
    b.capsule((.025, .65, -.43), (.045, .45, -.43), .018, .012, 'sheen')
    for x in (-.23, -.08, .08, .23):
        b.capsule((x, .93, -.25), (x, 1.02, -.26), .043, .008, 'ivory')
    h = m.part('head')
    h.ellipsoid((0, 0, .035), (.35, .06, .32), 'iron')
    h.ellipsoid((0, .025, .035), (.30, .05, .28), 'oak')
    for x in (-.23, -.08, .08, .23):
        h.capsule((x, -.015, -.23), (x, -.13, -.25), .045, .008, 'ivory')
    for x in (-.16, .16):
        h.box((x - .045, -.015, -.30), (x + .045, .03, -.27), 'glow_wine')
    m.joint('head', 'head', (0, 1.10, .015), 'head')
    for i, z in enumerate((-.22, .22)):
        for s, side in ((-1, 'l'), (1, 'r')):
            name = f'leg_{side}_{i}'
            p = m.part(name)
            p.chain([(0, 0, 0), (s * .27, .05, -.06 if i == 0 else .06),
                     (s * .35, -.33, -.13 if i == 0 else .13)], .065, .035, 'iron')
            p.capsule((s * .35, -.31, -.13 if i == 0 else .13),
                      (s * .43, -.37, -.19 if i == 0 else .19), .045, .01, 'silver')
            m.joint(name, name, (s * .27, .40, z), 'leg', -s * (1 if i else -1), amount=.25)
    m.hand = (0, .99, -.35)
    m.extra = dict(waddle=.09, bob=0)
    return m


def wine_wraith():
    m = DungeonModel('wine_wraith', .05, CELLAR, 2.0)
    b = m.part('body')
    b.ellipsoid((0, 1.30, .04), (.29, .36, .21), 'wine')
    b.chain([(0, 1.26, .04), (-.12, .85, .08), (.07, .50, .12),
             (.25, .18, .14)], .24, .03, 'wine')
    for s in (-1, 1):
        b.chain([(s * .20, 1.37, -.03), (s * .25, 1.03, -.07),
                 (s * .15, .65, .03)], .055, .015, 'sheen')
    goblet(b, (0, 1.09, -.255), .12, 'silver')
    b.ellipsoid((0, 1.30, -.335), (.075, .085, .025), 'glow_wine')
    b.chain([(-.065, 1.39, -.33), (-.025, 1.32, -.38), (.015, 1.26, -.36)], .017, .013, 'wine')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.20, .25, .17), 'wine')
    h.ellipsoid((0, -.015, -.13), (.14, .20, .075), 'skin')
    for x in (-.06, .06):
        h.ellipsoid((x, .025, -.197), (.04, .035, .02), 'wine')
        h.capsule((x, -.02, -.20), (x * 1.15, -.15, -.185), .018, .01, 'sheen')
    h.ellipsoid((0, -.12, -.19), (.035, .045, .025), 'wine')
    h.chain([(-.18, .08, 0), (-.14, .25, .035), (.08, .28, .015), (.17, .12, 0)], .055, .035, 'sheen')
    m.joint('head', 'head', (0, 1.72, -.025), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = m.part('arm_' + side)
        a.chain([(0, 0, 0), (s * .19, -.13, -.03), (s * .28, -.44, -.15)], .105, .03, 'wine')
        for i in range(3):
            a.capsule((s * (.25 + i * .035), -.36, -.14),
                      (s * (.26 + i * .05), -.58 + i * .04, -.18), .026, .009, 'sheen')
        m.joint('arm_' + side, 'arm_' + side, (s * .23, 1.42, .02), 'arm', -s, throws=s > 0)
        c = m.part('drip_' + side)
        c.chain([(0, 0, 0), (s * .035, -.25, .02), (-s * .06, -.53, .05)], .065, .014, 'wine')
        c.capsule((s * .02, -.11, -.04), (-s * .02, -.38, -.005), .018, .012, 'sheen')
        m.joint('drip_' + side, 'drip_' + side, (s * .15, .64, .10), 'cloth', -s)
    m.hand = (.28, -.44, -.15)
    m.extra = dict(hand_limb='arm_r', hover=.12, bob=.045, waddle=0)
    return m


def tasting_steward():
    m = DungeonModel('tasting_steward', .05, CELLAR, 1.9)
    b = torso(m, .77, 1.38, .205, .14, 'plum')
    b.triangle((-.13, 1.44, -.17), (.13, 1.44, -.17), (0, 1.03, -.19), .055, 'ivory')
    for s in (-1, 1):
        b.triangle((s * .18, 1.43, -.19), (s * .025, 1.25, -.22),
                   (s * .15, 1.11, -.19), .05, 'iron')
    for y in (1.03, 1.16):
        b.ellipsoid((0, y, -.20), (.024, .025, .025), 'gold')
    b.box((-.09, .72, -.08), (.09, .84, .10), 'iron')
    boots(m, .79, .16, .075, 'iron')
    for s, side in ((-1, 'l'), (1, 'r')):
        c = m.part('tailcoat_' + side)
        c.triangle((-.10, 0, 0), (.10, 0, 0), (s * .07, -.54, .12), .08, 'plum')
        m.joint('tailcoat_' + side, 'tailcoat_' + side, (s * .13, .94, .15), 'cloth', -s)
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.14, .24, .13), 'skin')
    h.box((-.12, .10, -.02), (.12, .22, .12), 'iron')
    for x in (-.057, .057):
        h.box((x - .027, .025, -.151), (x + .027, .055, -.12), 'wine')
        h.capsule((x * 1.5, -.04, -.125), (x * 1.4, -.12, -.10), .018, .018, 'silver')
    h.capsule((0, -.015, -.12), (0, -.015, -.27), .052, .045, 'oak')
    h.box((-.055, -.14, -.125), (.055, -.115, -.105), 'wine')
    m.joint('head', 'head', (0, 1.65, -.02), 'head')
    arm(m, 'l', (.24, 1.35, 0), .48, .065, 'plum', 'ivory')
    a = m.part('arm_r')
    a.chain([(0, 0, 0), (.06, -.25, 0), (.10, -.29, -.33)], .075, .055, 'plum')
    a.ellipsoid((.10, -.27, -.34), (.085, .05, .07), 'ivory')
    a.ellipsoid((.10, -.20, -.36), (.38, .035, .22), 'silver')
    for x, z in ((-.11, -.40), (.12, -.47), (.30, -.29)):
        goblet(a, (x, -.16, z), .07)
    m.joint('arm_r', 'arm_r', (.24, 1.35, 0), 'arm', -1, throws=True)
    m.hand = (.10, -.05, -.40)
    m.extra = dict(hand_limb='arm_r', waddle=.04, bob=0)
    return m


def vintner():
    m = DungeonModel('vintner', .06, CELLAR, 2.4, rough=('oak',))
    b = torso(m, .84, 1.74, .43, .27, 'skin')
    b.box((-.34, .68, -.34), (.34, 1.66, -.28), 'oak')
    b.box((-.39, .65, -.35), (.39, .85, -.28), 'oak')
    b.ellipsoid((.09, 1.11, -.36), (.21, .26, .035), 'wine')
    b.capsule((-.12, 1.40, -.36), (.12, 1.26, -.37), .07, .045, 'sheen')
    for s in (-1, 1):
        b.capsule((s * .27, 1.75, -.24), (s * .23, 1.40, -.34), .045, .045, 'grain')
        b.capsule((s * .28, 1.72, -.20), (s * .30, 1.33, .35), .055, .055, 'grain')
    # A vertical strapped cask extends behind the shoulders, clear in side view.
    b.capsule((0, 1.12, .42), (0, 1.62, .42), .29, .29, 'oak')
    for y in (1.10, 1.37, 1.67):
        ring(b, (0, y, .42), .28, .045, 'iron', n=22)
    boots(m, .89, .25, .15, 'grain')
    h = m.part('head')
    h.ellipsoid((0, -.025, -.01), (.24, .27, .21), 'skin')
    h.ellipsoid((0, .18, .015), (.245, .11, .22), 'grain')
    h.box((-.22, -.22, -.17), (.22, -.08, .04), 'skin')
    for x in (-.09, .09):
        h.box((x - .024, .015, -.23), (x + .024, .05, -.20), 'glow_wine')
    h.ellipsoid((0, -.05, -.23), (.08, .075, .07), 'skin')
    h.box((-.09, -.17, -.22), (.09, -.14, -.18), 'wine')
    m.joint('head', 'head', (0, 2.02, -.09), 'head')
    arm(m, 'l', (.49, 1.70, 0), .61, .16, 'skin', 'skin')
    a = arm(m, 'r', (.49, 1.70, 0), .61, .16, 'skin', 'skin')
    for side in ('l', 'r'):
        p = m.parts['arm_' + side]
        p.capsule((0, -.08, -.01), (.02 if side == 'r' else -.02, -.21, -.02), .18, .17, 'ivory')
    a.capsule((.025, -1.20, -.16), (.025, .20, -.16), .055, .055, 'grain')
    a.box((-.28, .03, -.33), (.33, .41, .01), 'oak')
    for x in (-.22, .25):
        a.box((x - .035, .025, -.36), (x + .035, .42, .045), 'iron')
    a.ellipsoid((.33, .23, -.16), (.035, .14, .14), 'wine')
    m.hand = (.025, .23, -.16)
    m.extra = dict(hand_limb='arm_r', waddle=.14, bob=0)
    return m


def reliquary_knight():
    m = DungeonModel('reliquary_knight', .07, CELLAR, 2.8)
    b = torso(m, 1.04, 1.96, .34, .23, 'silver')
    b.box((-.22, .73, -.30), (.22, 1.95, -.245), 'plum')
    for s in (-1, 1):
        b.box((s * .22 - .025, .75, -.32), (s * .22 + .025, 1.94, -.27), 'gold')
        b.ellipsoid((s * .41, 1.97, 0), (.23, .17, .27), 'silver')
    # Gold embroidered goblet in front relief, large enough for a distant read.
    b.triangle((-.15, 1.66, -.34), (.15, 1.66, -.34), (0, 1.41, -.34), .045, 'gold')
    b.box((-.025, 1.24, -.36), (.025, 1.46, -.30), 'gold')
    b.box((-.11, 1.22, -.36), (.11, 1.27, -.30), 'gold')
    boots(m, 1.05, .22, .13, 'silver')
    h = helm(m, (0, 2.26, -.025), .25, 'silver', 'gold', 'glow_flame')
    h.capsule((0, .20, .035), (0, .37, .035), .095, .075, 'gold')
    h.chain([(0, .31, .035), (.02, .48, .04), (.06, .55, .09)], .10, .01, 'glow_flame')
    arm(m, 'l', (.44, 1.93, 0), .61, .12, 'silver', 'iron')
    a = arm(m, 'r', (.44, 1.93, 0), .61, .12, 'silver', 'iron')
    x, z = .16, -.15
    a.capsule((x, -1.87, z), (x, .56, z), .044, .044, 'oak')
    a.triangle((x - .10, .29, z), (x, .80, z), (x + .10, .29, z), .10, 'silver')
    a.triangle((x, .37, z), (x + .36, .34, z), (x + .31, -.14, z), .11, 'silver')
    a.triangle((x, .37, z), (x + .31, -.14, z), (x, -.04, z), .11, 'silver')
    a.capsule((x + .35, .31, z - .07), (x + .31, -.13, z - .07), .025, .025, 'gold')
    a.capsule((x, .17, z), (x - .23, .02, z), .07, .008, 'silver')
    m.hand = (x, .42, z)
    m.extra = dict(hand_limb='arm_r', waddle=.05, bob=0)
    return m


BUILDERS = {f.__name__: f for f in (
    ash_footman, ember_archer, cinder_hound, march_standard, cask_mimic,
    wine_wraith, tasting_steward, vintner, reliquary_knight,
)}


def sheet(names, out):
    """Four views per row, plus a common meter-scale lineup, in Bree Serif."""
    font = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 24)
    small = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 18)
    result = Image.new('RGB', (1440, 380 * len(names) + 390), '#161b23')
    d = ImageDraw.Draw(result)
    for row, name in enumerate(names):
        vox, rig = assemble(ROOT / 'creatures' / name)
        vs = rig['voxel_size']
        height = (max(p[1] for p in vox) - min(p[1] for p in vox) + 1) * vs
        title = name.replace('_', ' ').title() + f' - {height:g} m'
        if name == 'cinder_hound':
            title += ' tall, 1.8 m long'
        d.text((16, row * 380 + 7), title, font=font, fill='#ece1cb', stroke_width=1)
        for col, yaw in enumerate((0, 35, 90, 200)):
            result.paste(render(vox, 356, 330, yaw=yaw), (col * 360, row * 380 + 43))
    y = len(names) * 380
    d.text((16, y + 8), 'March and Reliquary - shared meter scale', font=font,
           fill='#ece1cb', stroke_width=1)
    for i, name in enumerate(names):
        vox, rig = assemble(ROOT / 'creatures' / name)
        result.paste(render(vox, 158, 290, yaw=30, scale=rig['voxel_size'] * 72),
                     (i * 160, y + 43))
        d.text((i * 160 + 6, y + 340), name.replace('_', '\n', 1), font=small, fill='#cbbec9')
    out.parent.mkdir(parents=True, exist_ok=True)
    result.save(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', help='Creature ids; all nine when omitted')
    parser.add_argument('--sheet', type=Path, help='Four-view sheet with common-scale lineup')
    args = parser.parse_args()
    names = args.names or list(BUILDERS)
    if set(names) - BUILDERS.keys():
        parser.error('Unknown creature ids: ' + ', '.join(sorted(set(names) - BUILDERS.keys())))
    for name in names:
        m = BUILDERS[name]()
        folder = m.save()
        vox, rig = assemble(folder)
        # Every part must be instantiated; all feet must reach the ground.
        assert set(m.parts) == {'body'} | {s['part'] for s in rig['limbs'].values()}
        assert min(p[1] for p in vox) == 0
        assert any(info.get('glow') for info in rig['parts'].values())
        for info in rig['parts'].values():
            assert len(info['frame_min']) == 3
        combined = read_vox(folder / 'model.vox')
        assert len(combined) == len(vox), f'{name}: combined preview mismatch'
        print(f'{name}: {m.height:g} m, {len(vox)} voxels, {len(m.limbs)} limbs', flush=True)
    if args.sheet:
        sheet(names, args.sheet)
        print(f'Preview: {args.sheet}', flush=True)


if __name__ == '__main__':
    main()
