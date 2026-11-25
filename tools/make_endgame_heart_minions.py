#!/usr/bin/env python3
"""The twelve servants of the Hollow Heart, in the workshop's voxel style.

    python3 tools/make_endgame_heart_minions.py
    python3 tools/make_endgame_heart_minions.py heart_scribe heart_major
    python3 tools/make_endgame_heart_minions.py --sheet tmp_review/endgame/heart_minions.png

Only these twelve creature folders and an explicitly requested sheet are written.
All servants are ordinary articulated walkers except the legless floating envoy.
Coordinates are meters in a two-meter sculpting frame, facing negative z. The
finished voxel bounds determine voxel_size so each export has its stated height.
"""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, ring
from make_common_batch_01 import export
from preview_voxel_batch import ROOT, assemble, render


GENERATOR = 'tools/make_endgame_heart_minions.py'
BASE_VOXEL = .05
HEIGHTS = {
    'heart_scribe': 1.6, 'heart_envoy': 1.9, 'heart_magistrate': 2.4,
    'heart_noble': 1.8, 'heart_coinkeeper': 1.7, 'heart_patrician': 2.4,
    'heart_deacon': 1.7, 'heart_cleric': 1.9, 'heart_cardinal': 2.4,
    'heart_officer': 1.8, 'heart_sergeant': 2.0, 'heart_major': 2.5,
}
PALETTES = {
    'Words': {
        'navy': (29, 39, 65), 'wing': (113, 66, 160),
        'trim': (56, 174, 176), 'ivory': (224, 204, 160),
        'dark': (16, 21, 37), 'metal': (105, 135, 155),
        'glow_eye': (112, 246, 229), 'glow_focus': (171, 115, 255),
    },
    'Gold': {
        'navy': (26, 35, 57), 'wing': (211, 155, 54),
        'trim': (242, 216, 154), 'ivory': (230, 219, 187),
        'dark': (17, 22, 32), 'metal': (166, 110, 42),
        'glow_eye': (255, 224, 119), 'glow_focus': (101, 237, 206),
    },
    'Faith': {
        'navy': (29, 37, 58), 'wing': (224, 225, 212),
        'trim': (208, 160, 66), 'ivory': (205, 189, 151),
        'dark': (16, 21, 30), 'metal': (148, 113, 54),
        'red': (156, 40, 53), 'glow_eye': (255, 229, 145),
        'glow_focus': (255, 207, 95),
    },
    'Iron': {
        'navy': (28, 36, 56), 'wing': (161, 39, 57),
        'trim': (168, 112, 66), 'ivory': (217, 199, 163),
        'dark': (17, 23, 34), 'metal': (125, 151, 171),
        'glow_eye': (255, 132, 86), 'glow_focus': (255, 183, 103),
    },
}
WINGS = dict(zip(HEIGHTS, ['Words'] * 3 + ['Gold'] * 3 + ['Faith'] * 3 + ['Iron'] * 3))


class HeartModel(Model):
    """Use the workshop painter/export without its destructive cleanup pass."""

    def __init__(self, name):
        super().__init__(name, BASE_VOXEL, PALETTES[WINGS[name]])
        self.extra = dict(generated_by=GENERATOR, hand_limb='arm_r',
                          waddle=.12, bob=.012)

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            rig_path = folder / 'rig.json'
            if not rig_path.exists() or json.loads(rig_path.read_text()).get('generated_by') != GENERATOR:
                raise FileExistsError(f'Refusing to overwrite an unrelated creature: {folder}')
        baked = {name: p.voxels(hollow_above=6000) for name, p in self.parts.items()}
        # The sculptor's subvoxel tolerance adds a row below exact boot soles.
        for spec in self.limbs.values():
            if spec['role'] == 'leg':
                name, floor = spec['part'], -spec['pivot'][1]
                baked[name] = {p: c for p, c in baked[name].items() if p[1] >= floor}
        full = dict(baked['body'])
        for spec in self.limbs.values():
            pivot = spec['pivot']
            for p, c in baked[spec['part']].items():
                full[tuple(p[k] + pivot[k] for k in range(3))] = c
        low, high = min(p[1] for p in full), max(p[1] for p in full)
        # Rebase every root pivot and the body together, preserving articulation.
        baked['body'] = {(x, y - low, z): c for (x, y, z), c in baked['body'].items()}
        for spec in self.limbs.values():
            spec['pivot'][1] -= low
        self.vs = HEIGHTS[self.name] / (high - low + 1)
        factor = self.vs / BASE_VOXEL
        extra = dict(self.extra)
        for field in ('hover', 'bob'):
            if field in extra:
                extra[field] *= factor
        hand = [round(c / BASE_VOXEL) for c in self.hand]
        rig = dict(voxel_size=self.vs, limbs=self.limbs, hand=hand, **extra)
        rig, full = export(folder, {n: self._shade(v) for n, v in baked.items()},
                           self._full_palette(), rig)
        assert abs((max(p[1] for p in full) + 1) * self.vs - HEIGHTS[self.name]) < 1e-9
        assert min(p[1] for p in full) == 0
        assert all(baked.values()), f'{self.name}: an empty part'
        return folder


def coat(p, top=1.42, hem=.36, shoulder=.29, flare=.35, color='navy'):
    """Overlapping shallow tiers give cloth a continuous, broad surface."""
    for i in range(25):
        t = i / 24
        y = top - .08 + (hem + .08 - (top - .08)) * t
        width = shoulder + (flare - shoulder) * t
        p.ellipsoid((0, y, .035), (width, .095, width * .68), color)


def panel(p, top, hem, width, color='wing', z=-.24):
    p.box((-width, hem, z - .025), (width, top, z + .035), color)
    for s in (-1, 1):
        p.capsule((s * width, top, z - .035), (s * width, hem, z - .035), .025, .025, 'trim')


def boots(m, hip=.53, spread=.15, radius=.095, armored=False):
    p = m.part('leg')
    p.capsule((0, .03, 0), (0, -hip + .13, 0), radius, radius * .88, 'navy')
    p.box((-radius, -hip, -.19), (radius, -hip + .14, .08), 'dark')
    if armored:
        p.box((-radius, -hip + .14, -.12), (radius, -.08, -.055), 'metal')
        p.box((-radius, -.14, -.14), (radius, -.05, -.07), 'trim')
    for s, side in ((-1, 'l'), (1, 'r')):
        m.joint('leg_' + side, 'leg', (s * spread, hip, 0), 'leg', -s)


def face(m, pivot=(0, 1.55, -.025), helm=False, stern=False):
    h = m.part('head')
    h.ellipsoid((0, .025, .015), (.205, .245, .18), 'wing' if not helm else 'metal')
    h.box((-.155, -.13, -.18), (.155, .135, -.105), 'dark')
    for s in (-1, 1):
        h.box((s * .082 - .037, .012, -.21), (s * .082 + .037, .062, -.17), 'glow_eye')
        # Small backward-swept antelope horns rather than a crown or ram curl.
        h.chain([(s * .15, .18, .02), (s * .23, .34, .07),
                 (s * .19, .47, .14)], .059, .018, 'ivory' if not helm else 'trim')
        h.capsule((s * .18, -.07, -.13), (s * .11, -.21, -.15), .058, .035, 'wing' if not helm else 'metal')
    h.box((-.10, -.15, -.20), (.10, -.12, -.15), 'trim')
    if stern:
        for s in (-1, 1):
            h.capsule((s * .02, .10, -.215), (s * .15, .15, -.19), .032, .04, 'ivory')
        h.box((-.095, -.10, -.215), (.095, -.065, -.19), 'ivory')
    m.joint('head', 'head', pivot, 'head')
    return h


def arm(m, side, shoulder=(.32, 1.32, 0), wrist=None, color='wing', armored=False):
    s = -1 if side == 'l' else 1
    name = 'arm_' + side
    p = m.part(name)
    wrist = wrist or (s * .07, -.43, -.13)
    elbow = (s * .07, -.24, -.015)
    p.chain([(0, 0, 0), elbow, wrist], .12, .075, color)
    p.ellipsoid((0, -.025, .01), (.16, .12, .15), 'metal' if armored else color)
    if armored:
        p.capsule(elbow, wrist, .105, .095, 'metal')
        p.ellipsoid((0, .045, .01), (.17, .045, .155), 'trim')
    p.ellipsoid(wrist, (.085, .085, .085), 'ivory' if not armored else 'dark')
    m.joint(name, name, (s * shoulder[0], shoulder[1], shoulder[2]), 'arm', -s, throws=s > 0)
    if side == 'r':
        m.hand = wrist
    return p, wrist


def tails(m, top=.78, bottom=.27, width=.105, color='wing', z=.18):
    for s, side in ((-1, 'l'), (1, 'r')):
        p = m.part('cloth_' + side)
        p.box((-width, bottom - top, -.04), (width, .025, .045), color)
        p.box((-width, bottom - top, -.065), (width, bottom - top + .07, -.025), 'trim')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .23, top, z), 'cloth', -s)


def basic(name, hem=.35, width=.31, head_y=1.55, armored=False):
    m = HeartModel(name)
    b = m.part('body')
    coat(b, hem=hem, shoulder=width, flare=width + .06)
    b.ellipsoid((0, 1.32, .025), (width + .035, .16, .22), 'wing')
    panel(b, 1.30, hem + .03, .12)
    b.box((-width, .77, -.22), (width, .85, .19), 'trim')
    b.box((-.055, .755, -.265), (.055, .87, -.215), 'dark')
    b.ellipsoid((0, .82, -.28), (.035, .035, .025), 'glow_eye')
    boots(m, armored=armored)
    face(m, (0, head_y, -.025), helm=armored)
    return m, b


def heart_scribe():
    m, b = basic('heart_scribe', hem=.44, width=.29, head_y=1.43)
    # A bent upper back and low, forward head make a crouched silhouette.
    b.ellipsoid((0, 1.25, .15), (.31, .26, .27), 'wing')
    m.limbs['head']['pivot'][2] = -4
    for x, y, length in ((-.19, 1.17, .48), (0, 1.29, .52), (.18, 1.12, .46)):
        b.box((x - .085, y - length / 2, .25), (x + .085, y + length / 2, .42), 'ivory')
        b.capsule((x, y - length / 2, .33), (x, y + length / 2, .33), .09, .09, 'ivory')
        ring(b, (x, y, .33), .095, .024, 'trim', n=12)
        b.ellipsoid((x, y + length / 2 + .015, .33), (.045, .018, .045), 'dark')
    for s in (-1, 1):
        b.capsule((s * .23, .75, .24), (s * .23, 1.41, .24), .035, .035, 'navy')
    a, w = arm(m, 'r', shoulder=(.31, 1.25, -.04))
    # An enormous teal feather, with stepped vanes and a parchment shaft.
    a.capsule((w[0] - .07, w[1] - .17, -.16), (.28, .37, -.16), .03, .018, 'ivory')
    a.triangle((.09, -.22, -.16), (.49, .18, -.16), (.28, .51, -.16), .075, 'trim')
    a.triangle((.09, -.22, -.16), (-.035, .12, -.16), (.28, .51, -.16), .075, 'trim')
    a.capsule((.11, -.20, -.215), (.28, .45, -.215), .027, .018, 'ivory')
    for i in range(3):
        a.capsule((.16 + .04 * i, -.04 + .15 * i, -.22),
                  (.32 + .05 * i, .07 + .15 * i, -.22), .019, .019, 'wing')
    a, w = arm(m, 'l', shoulder=(.31, 1.25, -.04), wrist=(.06, -.36, -.28))
    a.box((w[0] - .13, w[1] - .045, -.43), (w[0] + .15, w[1] + .045, -.18), 'ivory')
    a.box((w[0] - .11, w[1] + .045, -.40), (w[0] + .13, w[1] + .08, -.21), 'navy')
    tails(m, top=.78, bottom=.35)
    m.extra['waddle'] = .2
    return m


def heart_envoy():
    m = HeartModel('heart_envoy')
    b = m.part('body')
    coat(b, hem=.12, shoulder=.27, flare=.36)
    b.ellipsoid((0, 1.34, .025), (.35, .14, .23), 'wing')
    panel(b, 1.28, .14, .12)
    for s in (-1, 1):
        b.capsule((s * .27, 1.28, -.08), (s * .33, .17, -.11), .07, .075, 'wing')
    face(m)
    for side, s in (('l', -1), ('r', 1)):
        arm(m, side, wrist=(-s * .19, -.30, -.42))
    b.ellipsoid((0, 1.00, -.57), (.14, .14, .14), 'glow_focus')
    ring(b, (0, 1.00, -.57), .195, .026, 'trim', axis='z', n=16)
    b.box((-.025, .91, -.725), (.025, 1.10, -.69), 'glow_eye')
    tails(m, top=.74, bottom=.03, width=.12)
    m.hand = (-.32, -.32, -.57)
    m.extra.update(hover=.18, bob=.045, waddle=0)
    return m


def heart_magistrate():
    m, b = basic('heart_magistrate', hem=.22, width=.36)
    # The front stole and square shoulder yoke make the judge tall and rigid.
    b.box((-.40, 1.28, -.17), (.40, 1.43, .16), 'wing')
    for s in (-1, 1):
        b.box((s * .21 - .06, .39, -.275), (s * .21 + .06, 1.32, -.22), 'ivory')
    h = m.parts['head']
    for s in (-1, 1):
        h.capsule((s * .02, .10, -.215), (s * .15, .15, -.19), .035, .04, 'ivory')
    h.box((-.23, .20, -.11), (.23, .27, .16), 'wing')
    h.box((-.14, .27, -.085), (.14, .35, .12), 'trim')
    a, w = arm(m, 'r', shoulder=(.40, 1.35, 0))
    a.capsule((w[0], -.73, -.14), (.16, .23, -.14), .052, .052, 'navy')
    a.box((-.07, .09, -.26), (.42, .33, -.025), 'wing')
    for x in (-.07, .32):
        a.box((x, .075, -.275), (x + .10, .345, -.01), 'trim')
    a.box((.13, .16, -.285), (.22, .26, -.245), 'glow_eye')
    a, w = arm(m, 'l', shoulder=(.40, 1.35, 0))
    a.box((w[0] - .09, w[1] - .09, -.29), (w[0] + .09, w[1] + .16, -.15), 'ivory')
    a.box((w[0] - .05, w[1] + .01, -.32), (w[0] + .05, w[1] + .06, -.28), 'trim')
    tails(m, top=.80, bottom=.18, width=.13)
    return m


def heart_noble():
    m, b = basic('heart_noble', hem=.49, width=.31)
    # The ruff is a broad cream wheel broken into individual pleats.
    for i in range(12):
        a = math.tau * i / 12
        b.ellipsoid((math.cos(a) * .25, 1.42, math.sin(a) * .19),
                    (.105, .095, .085), 'ivory')
    b.ellipsoid((0, 1.02, -.08), (.31, .24, .22), 'wing')
    for y in (.90, 1.06, 1.22):
        b.ellipsoid((0, y, -.305), (.035, .035, .025), 'trim')
    a, w = arm(m, 'r', shoulder=(.35, 1.31, 0))
    a.capsule((.10, -1.26, -.15), (.10, -.27, -.15), .036, .036, 'dark')
    ring(a, (.10, -.28, -.15), .095, .029, 'wing', axis='z', n=12)
    a.ellipsoid((.10, -.28, -.18), (.052, .068, .045), 'glow_focus')
    a.capsule((.10, -1.26, -.15), (.10, -1.15, -.15), .05, .05, 'trim')
    arm(m, 'l', shoulder=(.35, 1.31, 0), wrist=(-.09, -.32, -.19))
    tails(m, top=.80, bottom=.41, width=.12)
    return m


def heart_coinkeeper():
    m, b = basic('heart_coinkeeper', hem=.48, width=.33, head_y=1.47)
    b.ellipsoid((0, 1.04, .02), (.36, .32, .25), 'wing')
    # A black apron leaves the strongbox's gold corners easy to distinguish.
    panel(b, 1.30, .48, .19, 'dark', z=-.275)
    a, w = arm(m, 'l', shoulder=(.36, 1.27, 0), wrist=(.04, -.30, -.29))
    a.box((-.24, -.66, -.48), (.24, -.31, -.10), 'dark')
    for x in (-.24, .16):
        a.box((x, -.67, -.49), (x + .08, -.30, -.09), 'wing')
    a.box((-.25, -.37, -.50), (.25, -.29, -.09), 'trim')
    a.box((-.065, -.53, -.515), (.065, -.37, -.47), 'wing')
    a.box((-.025, -.49, -.54), (.025, -.42, -.50), 'glow_eye')
    ring(a, (0, -.27, -.29), .105, .027, 'wing', axis='z', n=12)
    a, w = arm(m, 'r', shoulder=(.36, 1.27, 0))
    ring(a, (.12, -.51, -.16), .145, .032, 'trim', axis='z', n=16)
    for i, x in enumerate((-.015, .12, .255)):
        y = -.63 + abs(i - 1) * .045
        ring(a, (x, y, -.17), .055, .024, 'wing', axis='z', n=10)
        a.capsule((x, y - .04, -.17), (x, y - .22, -.17), .025, .025, 'wing')
        a.box((x - .02, y - .23, -.20), (x + .075, y - .16, -.14), 'wing')
    tails(m, bottom=.39)
    return m


def heart_patrician():
    m, b = basic('heart_patrician', hem=.27, width=.38)
    coat(b, hem=.29, shoulder=.32, flare=.39, color='ivory')
    # One gold shoulder and a diagonal sash, over a cream toga and navy boots.
    b.ellipsoid((-.27, 1.33, -.01), (.23, .20, .26), 'wing')
    b.capsule((-.29, 1.38, -.23), (.22, .71, -.28), .11, .10, 'wing')
    for y in (.45, .60, .75):
        b.box((-.29, y, -.27), (.31, y + .035, -.22), 'wing')
    for s in (-1, 1):
        b.capsule((s * .28, .37, -.22), (s * .28, .80, -.22), .024, .024, 'wing')
    h = m.parts['head']
    # Open laurel leaves frame the forehead without hiding the family horns.
    for s in (-1, 1):
        for i in range(4):
            h.ellipsoid((s * (.19 - .033 * i), .09 + .046 * i, -.15),
                        (.055, .035, .045), 'wing')
    a, w = arm(m, 'r', shoulder=(.41, 1.32, 0), color='ivory')
    a.capsule((.10, -1.19, -.15), (.10, .20, -.15), .042, .042, 'wing')
    ring(a, (.10, .23, -.15), .13, .037, 'wing', axis='z', n=12)
    a.ellipsoid((.10, .23, -.17), (.068, .095, .052), 'glow_focus')
    a.capsule((-.03, .13, -.15), (.10, .42, -.15), .035, .012, 'trim')
    a.capsule((.23, .13, -.15), (.10, .42, -.15), .035, .012, 'trim')
    arm(m, 'l', shoulder=(.41, 1.32, 0), color='ivory')
    tails(m, top=.83, bottom=.24, width=.13, color='wing')
    return m


def heart_deacon():
    m, b = basic('heart_deacon', hem=.37, width=.29)
    for s in (-1, 1):
        b.box((s * .19 - .045, .47, -.27), (s * .19 + .045, 1.31, -.22), 'wing')
    b.ellipsoid((0, 1.16, -.285), (.08, .10, .04), 'trim')
    a, w = arm(m, 'r', shoulder=(.32, 1.32, 0))
    # The chain belongs to the throwing arm, so the whole censer can swing.
    a.chain([(w[0], w[1], -.13), (.18, -.63, -.18), (.28, -.81, -.21)], .024, .024, 'trim')
    for dx in (-.09, .09):
        a.capsule((.28, -.81, -.21), (.28 + dx, -.98, -.21), .023, .023, 'metal')
    a.ellipsoid((.28, -1.03, -.21), (.17, .12, .15), 'trim')
    ring(a, (.28, -1.01, -.21), .16, .035, 'glow_focus', n=16)
    a.ellipsoid((.28, -1.13, -.21), (.11, .055, .10), 'metal')
    a.ellipsoid((.30, -.90, -.20), (.08, .11, .08), 'wing')
    a.ellipsoid((.36, -.75, -.17), (.10, .12, .09), 'wing')
    a.ellipsoid((.41, -.59, -.11), (.08, .11, .07), 'wing')
    arm(m, 'l')
    tails(m, bottom=.31, color='wing')
    return m


def heart_cleric():
    m, b = basic('heart_cleric', hem=.31, width=.30)
    # Open pages sit ahead of the body and are supported by both visible hands.
    for side, s in (('l', -1), ('r', 1)):
        arm(m, side, wrist=(-s * .09, -.29, -.40))
    book = m.part('book')
    for s in (-1, 1):
        a, c, d = (0, -.07, .02), (s * .32, .035, .02), (s * .32, .035, -.31)
        book.triangle(a, c, d, .065, 'trim')
        book.triangle(a, d, (0, -.07, -.31), .065, 'trim')
        book.triangle((s * .025, -.045, -.015), (s * .29, .06, -.015),
                      (s * .29, .06, -.285), .048, 'wing')
        book.triangle((s * .025, -.045, -.015), (s * .29, .06, -.285),
                      (s * .025, -.045, -.285), .048, 'wing')
        for z in (-.075, -.16, -.235):
            book.capsule((s * .07, .005, z), (s * .24, .073, z), .018, .018, 'glow_focus')
    book.capsule((0, -.035, .02), (0, -.035, -.32), .027, .027, 'navy')
    m.joint('book', 'book', (0, 1.01, -.40), 'sway', amount=.1)
    b.capsule((0, 1.36, -.245), (0, 1.18, -.27), .045, .045, 'trim')
    b.box((-.10, 1.23, -.30), (.10, 1.28, -.24), 'trim')
    tails(m, bottom=.25)
    m.hand = (-.25, -.15, -.63)
    return m


def heart_cardinal():
    m, b = basic('heart_cardinal', hem=.23, width=.35, head_y=1.43)
    coat(b, hem=.25, shoulder=.31, flare=.38, color='wing')
    panel(b, 1.34, .27, .115, 'red', z=-.28)
    b.ellipsoid((0, 1.31, .03), (.41, .145, .24), 'red')
    h = m.parts['head']
    h.box((-.18, .18, -.12), (.18, .37, .13), 'wing')
    h.triangle((-.18, .30, -.10), (.18, .30, -.10), (0, .68, -.10), .20, 'wing')
    h.capsule((0, .22, -.225), (0, .57, -.225), .025, .025, 'trim')
    h.box((-.115, .32, -.24), (.115, .365, -.195), 'trim')
    a, w = arm(m, 'r', shoulder=(.38, 1.32, 0), color='red')
    a.capsule((.12, -1.20, -.15), (.12, .17, -.15), .038, .038, 'trim')
    # Open shepherd's crook, with a clear central hole and inward hook.
    a.chain([(.12, .17, -.15), (.15, .35, -.15), (.32, .42, -.15),
             (.47, .34, -.15), (.46, .18, -.15), (.35, .14, -.15)], .047, .039, 'trim')
    a.ellipsoid((.35, .14, -.15), (.05, .05, .05), 'glow_focus')
    arm(m, 'l', shoulder=(.38, 1.32, 0), color='red')
    tails(m, top=.78, bottom=.20, width=.14, color='red')
    return m


def iron_body(name, width=.33, hem=.48, head_y=1.55):
    m, b = basic(name, hem=hem, width=width, head_y=head_y, armored=True)
    b.ellipsoid((0, 1.17, -.04), (width * .86, .24, .23), 'metal')
    b.box((-.065, .96, -.30), (.065, 1.37, -.24), 'trim')
    for s in (-1, 1):
        b.box((s * .18 - .06, .48, -.255), (s * .18 + .06, .83, -.19), 'wing')
    tails(m, top=.84, bottom=.39, width=.12, color='wing')
    return m, b


def heart_officer():
    m, b = iron_body('heart_officer')
    h = m.parts['head']
    h.box((-.24, .11, -.20), (.24, .18, .14), 'trim')
    h.chain([(0, .23, .02), (0, .46, .02), (0, .49, .23),
             (0, .33, .38)], .085, .05, 'wing')
    a, w = arm(m, 'r', shoulder=(.36, 1.32, 0), armored=True)
    # Swept sabre blade, wider than its hilt, ends below the boot line.
    a.chain([(.07, -.48, -.15), (.18, -.79, -.17),
             (.35, -1.04, -.17), (.49, -1.09, -.17)], .055, .012, 'metal')
    a.chain([(.12, -.57, -.22), (.24, -.86, -.22), (.49, -1.09, -.19)], .023, .012, 'ivory')
    a.capsule((-.08, -.47, -.15), (.22, -.46, -.15), .032, .032, 'trim')
    ring(a, (.07, -.40, -.15), .10, .022, 'trim', axis='z', n=12)
    arm(m, 'l', shoulder=(.36, 1.32, 0), armored=True)
    return m


def heart_sergeant():
    m, b = iron_body('heart_sergeant', width=.35)
    h = m.parts['head']
    h.box((-.22, .12, -.20), (.22, .20, .16), 'trim')
    h.box((-.05, .21, -.05), (.05, .34, .19), 'wing')
    a, w = arm(m, 'r', shoulder=(.38, 1.32, 0), armored=True)
    a.capsule((.10, -1.27, -.15), (.10, .30, -.15), .036, .036, 'trim')
    a.capsule((.10, .25, -.15), (.10, .58, -.15), .065, .008, 'metal')
    a.triangle((.12, .29, -.15), (.41, .35, -.15), (.37, -.06, -.15), .09, 'metal')
    a.triangle((.12, .29, -.15), (.37, -.06, -.15), (.12, .02, -.15), .09, 'metal')
    a.capsule((.39, .31, -.21), (.37, -.06, -.21), .027, .018, 'ivory')
    a.capsule((.10, .16, -.15), (-.10, .08, -.15), .045, .015, 'metal')
    a, w = arm(m, 'l', shoulder=(.38, 1.32, 0), armored=True)
    # A curved bronze signal horn with a large dark bell.
    a.chain([(-.015, -.35, -.15), (-.13, -.50, -.20),
             (-.26, -.48, -.24), (-.34, -.30, -.25)], .045, .095, 'trim')
    a.ellipsoid((-.34, -.27, -.25), (.14, .06, .115), 'trim')
    a.ellipsoid((-.34, -.235, -.25), (.09, .03, .075), 'dark')
    a.capsule((-.05, -.34, -.12), (-.17, -.28, -.11), .025, .025, 'wing')
    return m


def heart_major():
    m, b = iron_body('heart_major', width=.43, hem=.43)
    b.ellipsoid((0, 1.17, -.02), (.41, .29, .28), 'metal')
    b.box((-.085, 1.00, -.33), (.085, 1.41, -.28), 'wing')
    b.ellipsoid((0, 1.20, -.345), (.055, .075, .025), 'glow_focus')
    # A heavy enclosed face, leaving two orange slit eyes exposed.
    h = m.parts['head']
    h.box((-.055, -.12, -.23), (.055, .18, -.18), 'metal')
    h.box((-.23, .14, -.20), (.23, .23, .16), 'trim')
    h.box((-.075, .25, -.02), (.075, .36, .16), 'wing')
    a, w = arm(m, 'l', shoulder=(.47, 1.33, 0), armored=True)
    # Tower shield covers the flank while the head and mace remain clear.
    a.box((-.39, -1.09, -.34), (.13, -.06, -.18), 'trim')
    a.box((-.34, -1.03, -.38), (.08, -.12, -.32), 'wing')
    a.box((-.19, -1.06, -.415), (-.07, -.09, -.37), 'metal')
    a.box((-.36, -.48, -.415), (.10, -.39, -.37), 'metal')
    for x, y in ((-.31, -.17), (.05, -.17), (-.31, -.98), (.05, -.98)):
        a.ellipsoid((x, y, -.42), (.035, .035, .025), 'trim')
    a.ellipsoid((-.13, -.44, -.44), (.075, .10, .035), 'glow_focus')
    a, w = arm(m, 'r', shoulder=(.47, 1.33, 0), armored=True)
    a.capsule((.08, -.73, -.15), (.13, .02, -.15), .045, .045, 'trim')
    a.ellipsoid((.15, .13, -.15), (.17, .19, .16), 'dark')
    for i in range(6):
        ang = math.tau * i / 6
        x, z = math.cos(ang), math.sin(ang)
        a.capsule((.15 + x * .11, .13, -.15 + z * .10),
                  (.15 + x * .25, .13, -.15 + z * .24), .07, .02, 'metal')
    a.capsule((.15, .22, -.15), (.15, .39, -.15), .07, .015, 'metal')
    ring(a, (.15, .02, -.15), .16, .028, 'trim', n=12)
    return m


BUILDERS = {f.__name__: f for f in (
    heart_scribe, heart_envoy, heart_magistrate, heart_noble, heart_coinkeeper,
    heart_patrician, heart_deacon, heart_cleric, heart_cardinal, heart_officer,
    heart_sergeant, heart_major,
)}


def sheet(names, path):
    """Four wings, three servants each; front, three-quarter and rear views."""
    font_path = str(ROOT / 'fonts/BreeSerif.ttf')
    title = ImageFont.truetype(font_path, 30)
    label = ImageFont.truetype(font_path, 22)
    small = ImageFont.truetype(font_path, 17)
    cell_w, cell_h = 620, 390
    rows = math.ceil(len(names) / 3)
    out = Image.new('RGB', (cell_w * 3, rows * cell_h + 75), '#151c2a')
    draw = ImageDraw.Draw(out)
    draw.text((22, 13), 'The Hollow Heart - servants of the four courtiers', font=title, fill='#eee5d0')
    draw.text((23, 49), 'Front / three-quarter / rear    Heights at model_scale 1', font=small, fill='#a5b9cd')
    for i, name in enumerate(names):
        x, y = i % 3 * cell_w, i // 3 * cell_h + 75
        vox, rig = assemble(ROOT / 'creatures' / name)
        accent = PALETTES[WINGS[name]]['wing']
        draw.rectangle((x + 8, y + 5, x + cell_w - 9, y + 10), fill=accent)
        draw.text((x + 16, y + 17), name, font=label, fill='#eee5d0')
        draw.text((x + 16, y + 46), f"{HEIGHTS[name]:g} m - Wing of {WINGS[name]}", font=small, fill='#afc0d1')
        # One common physical scale across the whole sheet shows their ranks.
        scale = 84 * rig['voxel_size']
        for j, yaw in enumerate((0, 35, 200)):
            view = render(vox, 200, 300, yaw=yaw, scale=scale)
            out.paste(view, (x + 9 + j * 202, y + 79))
    path.parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', help='Creature ids; all twelve when omitted')
    parser.add_argument('--sheet', type=Path, help='Render an overview sheet using the workshop renderer')
    args = parser.parse_args(argv)
    names = args.names or list(BUILDERS)
    unknown = set(names) - BUILDERS.keys()
    if unknown:
        parser.error('Unknown creature ids: ' + ', '.join(sorted(unknown)))
    # Check all destinations before writing the first creature.
    for name in names:
        folder = ROOT / 'creatures' / name
        if folder.exists():
            rig = folder / 'rig.json'
            if not rig.exists() or json.loads(rig.read_text()).get('generated_by') != GENERATOR:
                parser.error(f'Refusing to overwrite an unrelated creature: {name}')
    for name in names:
        m = BUILDERS[name]()
        m.save()
        print(f'{name}: {HEIGHTS[name]:g} m, voxel_size={m.vs:.8f}, '
              f'{len(m.parts)} parts, {len(m.limbs)} limbs', flush=True)
    if args.sheet:
        sheet(names, args.sheet)
        print(f'Preview: {args.sheet}', flush=True)


if __name__ == '__main__':
    main()
