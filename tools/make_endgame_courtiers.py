#!/usr/bin/env python3
"""Sculpt the Hollow Heart courtiers and their servants, at model_scale 1.

    python3 tools/make_endgame_courtiers.py
    python3 tools/make_endgame_courtiers.py --sheet tmp_review/endgame/courtiers.png

Only this generator's eleven creature folders are written. Existing unrelated
folders are refused. Rebuilding this generator's own output never deletes files.
The review sheet includes the base models and every real rig phase swap.
"""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import ring, hood
from make_dungeon_creatures_cathedral_sepulchre import DungeonModel, gown, legs
from make_creatures import fit_frame, write_vox
from preview_voxel_batch import ROOT, read_vox, render


GENERATOR = 'make_endgame_courtiers.py'
HEIGHTS = dict(orsolt=4.2, aurik=4.2, ilvane=4.2, brannoc=4.2,
               orsolt_cranium=1.2, rift_portal=2.2, orb_of_dawn=1.4,
               orb_of_dusk=1.4, elite_brute=2.6, elite_falconer=2.0,
               elite_cutthroat=1.9)
WORDS = {'robe': (101, 48, 151), 'trim': (26, 109, 113),
         'paper': (230, 206, 153), 'skin': (151, 139, 170),
         'dark': (29, 24, 48), 'horn': (210, 200, 171),
         'glow_eye': (97, 249, 218), 'glow_magic': (191, 111, 255)}
GOLD = {'robe': (27, 28, 36), 'gold': (202, 146, 49),
        'paper': (239, 221, 172), 'skin': (171, 151, 117),
        'dark': (17, 18, 25), 'horn': (61, 53, 43),
        'glow_eye': (255, 228, 139), 'glow_magic': (255, 205, 67)}
FAITH = {'white': (227, 222, 204), 'gold': (205, 160, 68),
         'black': (31, 27, 47), 'violet': (113, 65, 159),
         'skin': (158, 146, 159), 'horn': (173, 155, 120),
         'dark': (14, 17, 31), 'glow_eye': (253, 231, 167),
         'glow_dusk': (175, 108, 249), 'glow_magic': (255, 228, 124)}
IRON = {'red': (151, 35, 53), 'steel': (122, 149, 166),
        'bronze': (178, 115, 58), 'dark': (32, 37, 49),
        'skin': (135, 120, 116), 'horn': (217, 192, 149),
        'glow_eye': (255, 79, 72), 'glow_magic': (255, 178, 80)}


def origins(limbs):
    result = {}

    def at(name):
        spec = limbs[name]
        parent = at(spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
        result[name] = tuple(parent[i] + spec['pivot'][i] for i in range(3))
        return result[name]

    for name in limbs:
        at(name)
    return result


class CourtModel(DungeonModel):
    """DungeonModel rig conventions, fixed phase frames and exact mesh heights.

    Export directly rather than Model.save's cleanup pass: all output belongs to
    this tool and nothing is unlinked. Head-relative jaws are baked correctly in
    the convenience model.vox. Runtime still loads the individual solid/glow parts.
    """
    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            rig_path = folder / 'rig.json'
            if not rig_path.exists() or json.loads(rig_path.read_text()).get('generator') != GENERATOR:
                raise FileExistsError(f'Refusing unrelated existing folder: {folder}')
        raw = {name: p.voxels(hollow_above=6000) for name, p in self.parts.items()}
        old_at = origins(self.limbs)
        anchors = {'body': (0, 0, 0)}
        anchors.update({s['part']: old_at[n] for n, s in self.limbs.items()})
        for swaps in self.extra.get('variants', {}).values():
            for base, variant in swaps.items():
                anchors[variant] = anchors[base]
        assert set(anchors) == set(raw), (self.name, set(raw) - set(anchors))
        low = min(p[1] + anchors[n][1] for n, v in raw.items() for p in v)
        high = max(p[1] + anchors[n][1] for n, v in raw.items() for p in v)
        count = round(HEIGHTS[self.name] / self.vs)
        factor = (count - 1) / (high - low)

        def remap(y):
            return round((y - low) * factor)

        # Scale joints as well as voxels so articulation remains in the mesh.
        new_at = {n: (a[0], remap(a[1]), a[2]) for n, a in old_at.items()}
        new_anchors = {'body': (0, 0, 0)}
        new_anchors.update({s['part']: new_at[n] for n, s in self.limbs.items()})
        for swaps in self.extra.get('variants', {}).values():
            for base, variant in swaps.items():
                new_anchors[variant] = new_anchors[base]
        for n, spec in self.limbs.items():
            parent = new_at[spec['parent_limb']] if spec.get('parent_limb') else (0, 0, 0)
            spec['pivot'] = [new_at[n][i] - parent[i] for i in range(3)]
        painted = {}
        for name, vox in raw.items():
            old, new = anchors[name], new_anchors[name]
            data = {(x, remap(y + old[1]) - new[1], z): c
                    for (x, y, z), c in vox.items()}
            painted[name] = self._shade(data)
        self.hand = (self.hand[0], self.hand[1] * factor, self.hand[2])
        rig = dict(voxel_size=self.vs, parts={}, limbs=self.limbs,
                   hand=[round(c / self.vs) for c in self.hand],
                   generator=GENERATOR, height_m=HEIGHTS[self.name])
        rig.update(self.extra)
        families = {name: {name} for name in painted}
        for swaps in rig.get('variants', {}).values():
            for base, variant in swaps.items():
                families[base].add(variant)
        frames = {}
        for base, names in families.items():
            if base in frames:
                continue
            union = {p: c for n in names for p, c in painted[n].items()}
            lo, size = fit_frame(union)
            lo, size = tuple(a - 1 for a in lo), tuple(a + 2 for a in size)
            for name in names:
                frames[name] = lo, size
        folder.mkdir(parents=True, exist_ok=True)
        palette = self._full_palette()
        for name, vox in painted.items():
            lo, size = frames[name]
            assert max(size) <= 256
            info = {'frame_min': list(lo)}
            for emissive, suffix in ((False, ''), (True, '_glow')):
                data = {p: c for p, c in vox.items() if c.startswith('glow') == emissive}
                if data:
                    write_vox(str(folder / (name + suffix + '.vox')), data, palette, lo, size)
                    if emissive:
                        info['glow'] = True
                elif not emissive:
                    info['solid'] = False
            rig['parts'][name] = info
        full = dict(painted['body'])
        for name, spec in self.limbs.items():
            at = new_at[name]
            for p, c in painted[spec['part']].items():
                full[tuple(p[i] + at[i] for i in range(3))] = c
        lo, size = fit_frame(full)
        assert size[1] == count, (self.name, size, count)
        write_vox(str(folder / 'model.vox'), full, palette, lo, size)
        (folder / 'rig.json').write_text(json.dumps(rig, indent=2) + '\n')
        return folder


def antelope(p, eye='glow_eye', bands=False, cracked=False, mitre=None):
    """Long paired straight horns above a narrow angular antelope muzzle."""
    p.ellipsoid((0, .02, .01), (.30, .36, .25), 'skin')
    p.ellipsoid((0, -.15, -.25), (.22, .24, .22), 'skin')
    p.box((-.15, -.27, -.47), (.15, -.15, -.36), 'dark')
    for s in (-1, 1):
        p.triangle((s * .20, .13, .015), (s * .56, .24, .04),
                   (s * .31, -.035, -.04), .12, 'skin')
        p.capsule((s * .23, .27, .03), (s * .48, 1.13, .12), .105, .018, 'horn')
        if bands:
            for t in (.15, .40, .66):
                ring(p, (s * (.23 + .25 * t), .27 + .86 * t, .03 + .09 * t),
                     .10 - .065 * t, .035, 'gold', n=12)
        p.ellipsoid((s * .145, .035, -.24), (.10, .075, .065), 'dark')
        p.box((s * .145 - .048, .02, -.315), (s * .145 + .048, .075, -.25), eye)
    if cracked:
        # A black opening painted across the crown and a detached brain-light.
        p.box((-.18, .17, -.23), (.18, .38, .18), 'dark')
        p.chain([(-.19, .18, -.25), (-.055, .08, -.29), (.03, .20, -.28),
                 (.16, .10, -.24)], .035, .025, 'glow_magic')
        for s in (-1, 1):
            p.ellipsoid((s * .105, .62, -.035), (.13, .15, .16), 'glow_magic')
        p.capsule((0, .50, -.035), (0, .24, -.03), .025, .018, 'glow_magic')
    if mitre:
        white, gold = mitre
        p.box((-.23, .18, -.18), (.23, .45, .13), white)
        p.triangle((-.25, .42, -.16), (.25, .42, -.16), (0, .94, -.10), .22, white)
        p.capsule((0, .25, -.30), (0, .77, -.22), .037, .037, gold)
        p.capsule((-.13, .48, -.28), (.13, .48, -.28), .035, .035, gold)


def boss_joints(m, shoulder=.63, head_y=3.02, coat='robe', hand='skin', boot='dark'):
    m.joint('head', 'head', (0, head_y, -.04), 'head')
    jaw = m.part('jaw')
    jaw.ellipsoid((0, -.035, -.03), (.195, .12, .14), hand)
    jaw.box((-.13, -.045, -.18), (.13, .025, -.13), 'horn')
    m.joint('jaw', 'jaw', (0, -.28, -.28), 'jaw', parent_limb='head')
    legs(m, .65, .28, .65, .17, boot, boot)
    for s, side in ((-1, 'l'), (1, 'r')):
        a = m.part('arm_' + side)
        a.chain([(0, 0, 0), (s * .16, -.38, -.04), (s * .20, -.70, -.28)],
                .21, .14, coat)
        a.ellipsoid((s * .20, -.73, -.28), (.16, .16, .15), hand)
        m.joint('arm_' + side, 'arm_' + side, (s * shoulder, 2.62, 0),
                'arm', -s, throws=s > 0)
    m.hand = (.20, -.74, -.30)
    m.extra.update(animation_style='cantor', hand_limb='arm_r',
                   hover=0, bob=.012, waddle=.08, glow_strength=1.1)


def hanging_cloth(m, name, material, trim, top=2.4, bottom=.3, width=.24, z=.43):
    p = m.part(name)
    p.box((-width, bottom - top, -.06), (width, .04, .06), material)
    for s in (-1, 1):
        p.capsule((s * width, 0, -.07), (s * width, bottom - top, -.07),
                  .035, .035, trim)
    m.joint(name, name, (0, top, z), 'cloth')
    return p


def scroll(p, c):
    x, y, z = c
    p.box((x - .29, y - .44, z - .04), (x + .29, y + .40, z + .04), 'paper')
    for dy in (-.44, .40):
        p.capsule((x - .34, y + dy, z), (x + .34, y + dy, z), .08, .08, 'paper')
        p.capsule((x - .39, y + dy, z), (x + .39, y + dy, z), .025, .025, 'trim')
    for i in range(5):
        p.box((x - .20, y + .24 - i * .12, z - .075),
              (x + .10 + .05 * (i % 2), y + .27 - i * .12, z - .04), 'trim')


def rift(p, center, radius, frame='trim'):
    x, y, z = center
    ring(p, center, radius, radius * .15, frame, axis='z', n=24)
    ring(p, (x, y, z - .035), radius * .76, radius * .10, 'glow_magic', axis='z', n=24)
    p.ellipsoid((x, y, z + .01), (radius * .60, radius * .70, radius * .13), 'dark')
    p.ellipsoid((x, y, z - .05), (radius * .18, radius * .44, radius * .12), 'glow_eye')


def orsolt():
    m = CourtModel('orsolt', .07, WORDS)
    forms = ('base', 'decree', 'unbound')
    for form in forms:
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        gown(b, 2.63, .10, .43, .72, 'robe', 'trim', folds=6)
        b.ellipsoid((0, 2.64, .01), (.72, .15, .43), 'trim')
        for s in (-1, 1):
            b.triangle((s * .22, 2.48, -.19), (s * .53, 3.09, .03),
                       (s * .64, 2.48, .25), .16, 'robe')
            b.capsule((s * .20, 2.54, -.34), (s * .42, .16, -.45), .065, .065, 'trim')
        b.ellipsoid((0, 2.33, -.37), (.13, .17, .08), 'paper')
        if form == 'decree':
            for i in range(7):
                y = .41 + i * .25
                w = .47 - i * .025
                b.box((-w, y, -.49), (w, y + .038, -.43), 'glow_eye')
                b.box((-.16 + .10 * (i % 3), y - .06, -.50),
                      (-.11 + .10 * (i % 3), y + .10, -.42), 'glow_eye')
        h = m.part('head' + suffix)
        antelope(h, cracked=form == 'unbound')
    boss_joints(m)
    hanging_cloth(m, 'cloth', 'robe', 'trim', z=.48, width=.38)
    scroll(m.parts['arm_l'], (-.23, -.67, -.55))
    a = m.parts['arm_r']
    a.capsule((.22, -2.40, -.28), (.22, .34, -.28), .045, .035, 'trim')
    a.triangle((.22, .16, -.28), (.43, .84, -.28), (.14, .56, -.28), .10, 'paper')
    a.capsule((.22, .19, -.35), (.39, .72, -.35), .025, .012, 'trim')
    rift(a, (.68, -.49, -.32), .28)
    m.extra['variants'] = {f: {'body': 'body_' + f, 'head': 'head_' + f}
                           for f in forms[1:]}
    return m


def coin(p, c, color='gold', r=.14):
    x, y, z = c
    p.ellipsoid(c, (r, r, .045), color)
    p.box((x - .025, y - r * .55, z - .06), (x + .025, y + r * .55, z - .025), 'dark')


def aurik():
    m = CourtModel('aurik', .07, GOLD)
    forms = ('base', 'hoard', 'bankrupt')
    for form in forms:
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        b.ellipsoid((0, 1.84, .03), (.87, .98, .55), 'robe')
        b.ellipsoid((0, 1.89, -.32), (.59, .70, .32), 'gold' if form == 'hoard' else 'paper')
        gown(b, 1.65, .53, .65, .76, 'robe', 'gold', folds=6)
        for s in (-1, 1):
            b.chain([(s * .44, 2.64, -.30), (s * .57, 2.11, -.51),
                     (s * .58, .63, -.39)], .065, .05, 'gold')
            b.triangle((s * .18, 2.54, -.45), (s * .46, 2.67, -.25),
                       (s * .32, 2.19, -.58), .12, 'gold')
        for i in range(4):
            b.ellipsoid((0, 1.35 + i * .26, -.65), (.055, .055, .035), 'gold')
        # A side purse hangs from the belt with a large square clasp.
        b.capsule((-.65, 1.56, -.20), (-.79, 1.29, -.30), .055, .055, 'gold')
        b.ellipsoid((-.78, 1.10, -.33), (.23, .29, .19), 'gold')
        b.box((-.87, 1.26, -.52), (-.69, 1.37, -.43), 'paper')
        for i, (x, y, z) in enumerate(((-1.12, 2.78, -.08), (-1.28, 1.88, -.06),
                                      (1.12, 2.82, -.04), (1.32, 1.14, -.10),
                                      (.83, .37, -.24))):
            coin(b, (x, y, z), 'dark' if form == 'bankrupt' else
                 'glow_magic' if form == 'hoard' else 'gold', .15 + .025 * (i % 2))
        if form == 'bankrupt':
            for s in (-1, 1):
                b.chain([(s * .65, 1.93, -.41), (s * .44, 1.65, -.58),
                         (s * .61, 1.38, -.44)], .07, .04, 'dark')
                b.triangle((s * .20, .58, -.43), (s * .50, .98, -.51),
                           (s * .69, .53, -.40), .13, 'dark')
        h = m.part('head' + suffix)
        antelope(h, bands=True)
        ring(h, (-.15, .04, -.34), .14, .032, 'gold', axis='z', n=18)
        h.chain([(-.27, .04, -.31), (-.31, -.26, -.30), (-.15, -.40, -.32)],
                .018, .018, 'gold')
    boss_joints(m, shoulder=.80)
    hanging_cloth(m, 'cloth', 'robe', 'gold', top=2.3, bottom=.53, width=.38, z=.55)
    # The open rectangular abacus has real negative space and three bead rails.
    a = m.parts['arm_r']
    x, y, z = .25, -.68, -.57
    for dx in (-.30, .30):
        a.box((x + dx - .04, y - .39, z - .04), (x + dx + .04, y + .39, z + .04), 'gold')
    for dy in (-.39, .39):
        a.box((x - .34, y + dy - .035, z - .04), (x + .34, y + dy + .035, z + .04), 'gold')
    for i in range(3):
        yy = y - .23 + .23 * i
        a.capsule((x - .28, yy, z), (x + .28, yy, z), .022, .022, 'paper')
        for j in range(3):
            a.ellipsoid((x - .20 + j * .14 + .045 * (i % 2), yy, z - .015),
                        (.065, .075, .065), 'gold')
    m.extra['variants'] = {f: {'body': 'body_' + f, 'head': 'head_' + f} for f in forms[1:]}
    return m


def faith_halo(p, form):
    color = 'gold' if form == 'dawn' else 'black' if form == 'dusk' else 'gold'
    ring(p, (0, 3.20, .42), .66, .075, color, axis='z', n=32)
    if form == 'dawn':
        for i in range(12):
            a = math.tau * i / 12
            p.capsule((.74 * math.cos(a), 3.20 + .74 * math.sin(a), .42),
                      (.88 * math.cos(a), 3.20 + .88 * math.sin(a), .42),
                      .04, .018, 'glow_magic')
    elif form == 'dusk':
        ring(p, (0, 3.20, .44), .79, .03, 'glow_dusk', axis='z', n=32)
        for s in (-1, 1):
            p.triangle((s * .57, 3.01, .43), (s * .80, 2.77, .43),
                       (s * .46, 2.66, .43), .10, 'black')


def ilvane():
    m = CourtModel('ilvane', .07, FAITH)
    forms = ('base', 'dawn', 'dusk')
    swaps = {}
    for form in forms:
        suffix = '' if form == 'base' else '_' + form
        cloth = 'black' if form == 'dusk' else 'white'
        trim = 'violet' if form == 'dusk' else 'gold'
        b = m.part('body' + suffix)
        gown(b, 2.65, .08, .43, .71, cloth, trim, folds=6)
        if form == 'base':
            # Exactly one half is dark; a bespoke half-skirt preserves the split.
            b.box((0, .08, -.42), (.48, 2.65, .34), 'black')
            for i in range(7):
                yy = .24 + i * .34
                w = .65 - i * .035
                b.ellipsoid((w * .50, yy, .03), (w * .50, .22, w * .64), 'black')
        for s in (-1, 1):
            material = 'violet' if form == 'dusk' or (form == 'base' and s > 0) else 'gold'
            b.capsule((s * .23, 2.65, -.37), (s * .32, .18, -.46), .10, .09, material)
        b.ellipsoid((0, 2.63, .015), (.69, .14, .42), trim)
        b.ellipsoid((0, 2.32, -.45), (.12, .18, .06),
                    'glow_dusk' if form == 'dusk' else 'glow_magic')
        faith_halo(b, form)
        h = m.part('head' + suffix)
        antelope(h, eye='glow_dusk' if form == 'dusk' else 'glow_eye', mitre=(cloth, trim))
        if form == 'base':
            h.box((0, .18, -.18), (.23, .45, .13), 'black')
            h.triangle((0, .42, -.17), (.25, .42, -.17), (0, .94, -.11), .23, 'black')
            h.capsule((0, .25, -.31), (0, .77, -.23), .03, .03, 'gold')
        if form != 'base':
            swaps[form] = {'body': 'body' + suffix, 'head': 'head' + suffix}
    boss_joints(m, coat='white')
    # Both sleeves and hanging vestments switch with dawn and dusk.
    for s, side in ((-1, 'l'), (1, 'r')):
        for form in forms:
            suffix = '' if form == 'base' else '_' + form
            cloth = 'black' if form == 'dusk' or (form == 'base' and s > 0) else 'white'
            trim = 'violet' if cloth == 'black' else 'gold'
            name = 'arm_' + side + suffix
            a = m.part(name)
            a.chain([(0, 0, 0), (s * .13, -.34, -.04), (s * .18, -.72, -.28)], .22, .16, cloth)
            a.ellipsoid((s * .18, -.73, -.28), (.16, .16, .15), 'skin')
            a.capsule((s * .18, -.50, -.35), (s * .18, -.60, -.39), .18, .18, trim)
            if s > 0:
                a.capsule((.19, -2.35, -.29), (.19, .36, -.29), .05, .045, 'gold')
                a.ellipsoid((.19, .35, -.29), (.24, .23, .24), trim)
                for q in (-1, 1):
                    a.box((.19 + q * .27 - .05, .15, -.40),
                          (.19 + q * .27 + .05, .56, -.18), trim)
                a.ellipsoid((.19, .37, -.53), (.09, .09, .045),
                            'glow_dusk' if form == 'dusk' else 'glow_magic')
            c = m.part('cloth_' + side + suffix)
            c.box((-.12, -2.06, -.05), (.12, .04, .05), cloth)
            c.box((-.12, -1.97, -.08), (.12, -1.85, -.035), trim)
            if form != 'base':
                swaps[form]['arm_' + side] = name
                swaps[form]['cloth_' + side] = 'cloth_' + side + suffix
        m.joint('cloth_' + side, 'cloth_' + side, (s * .30, 2.36, .45), 'cloth', -s)
    m.extra['variants'] = swaps
    return m


def banner(p, torn=False, bright=False):
    # The surviving spear fixes every phase height even after both horns break.
    p.capsule((.44, -.02, .56), (.44, 4.18, .56), .055, .045, 'bronze')
    p.capsule((-.12, 3.70, .56), (1.18, 3.70, .56), .055, .055, 'bronze')
    p.box((-.08, 2.47, .51), (1.13, 3.70, .61), 'red')
    for x in (-.06, 1.10):
        p.box((x - .035, 2.48, .48), (x + .035, 3.72, .64),
              'glow_gold' if bright else 'bronze')
    color = 'glow_gold' if bright else 'bronze'
    for z in (.45, .67):
        p.triangle((.18, 3.10, z), (.53, 3.49, z), (.88, 3.10, z), .10, color)
        p.box((.42, 2.74, z - .04), (.64, 3.22, z + .04), color)
        if bright:
            # Broad gold corners and crimson flames read from either side.
            p.triangle((-.06, 3.68, z), (.30, 3.68, z), (-.06, 3.26, z), .10, 'glow_gold')
            p.triangle((1.10, 3.68, z), (.75, 3.68, z), (1.10, 3.26, z), .10, 'glow_gold')
            p.capsule((.08, 2.50, z), (.08, 3.54, z), .055, .055, 'glow_eye')
            p.capsule((.98, 2.50, z), (.98, 3.54, z), .055, .055, 'glow_eye')
    if bright:
        for i in range(5):
            x = -.07 + i * .29
            p.chain([(x, 3.70, .56), (x + .08, 3.89, .56),
                     (x + .02, 4.05 - (i % 2) * .08, .56)], .08, .012, 'glow_gold')


class BattleDamage:
    """Bake actual lost banner cloth, broken horns, and a split shield."""
    def __init__(self, part, vs, area):
        self.part, self.vs, self.area = part, vs, area

    def voxels(self, hollow_above=6000):
        out = {}
        for pos, color in self.part.voxels(hollow_above=hollow_above).items():
            x, y, z = ((n + .5) * self.vs for n in pos)
            if self.area == 'body' and z > .39 and y > 2.40:
                pole = abs(x - .44) < .10
                bar = y > 3.61
                # Deep chevron cuts leave three uneven narrow hanging rags.
                bottom = 3.12 + .42 * (.5 + .5 * math.sin(x * 15))
                hole = .60 < x < .83 and 3.40 < y < 3.60
                if not pole and not bar and (y < bottom or hole):
                    continue
            elif self.area == 'head':
                # Different stump heights, jagged pale fracture surfaces.
                limit = .60 if x < 0 else .80
                if y > limit and abs(x) > .20 and z > -.10:
                    continue
                if y > limit - .10 and color == 'horn':
                    color = 'glow_crack'
            elif self.area == 'shield' and z < -.43:
                seam = -.20 + .08 * math.sin((y + .57) * 12)
                if abs(x - seam) < .067:
                    continue
                if abs(x - seam) < .14:
                    color = 'glow_crack'
                # Shift each half apart to open the silhouette of the split.
                pos = (pos[0] + (-1 if x < seam else 1),
                       pos[1] - (1 if x < seam else 0), pos[2])
            out[pos] = color
        return out


def brannoc():
    import copy

    palette = dict(IRON, glow_gold=(255, 213, 78), glow_crack=(236, 245, 255))
    m = CourtModel('brannoc', .07, palette, rough=('steel',))
    forms = ('base', 'rally', 'last_stand')
    for form in forms:
        suffix = '' if form == 'base' else '_' + form
        b = m.part('body' + suffix)
        b.ellipsoid((0, 2.06, .03), (.69, .73, .42), 'dark')
        b.box((-.65, 1.62, -.36), (.65, 2.58, .29), 'steel')
        for sign in (-1, 1):
            b.ellipsoid((sign * .74, 2.62, .015), (.40, .23, .38), 'steel')
            b.capsule((sign * .46, 2.54, -.39), (sign * .48, 1.55, -.39), .055, .055, 'bronze')
            b.box((sign * .40 - .20, .80, -.26), (sign * .40 + .20, 1.56, .26), 'steel')
        b.box((-.28, .57, -.43), (.28, 2.52, -.35), 'red')
        b.box((-.65, 1.40, -.40), (.65, 1.54, .30), 'bronze')
        b.ellipsoid((0, 1.46, -.47), (.14, .13, .07), 'dark')
        banner(b, torn=form == 'last_stand', bright=form == 'rally')
        if form == 'rally':
            for sign in (-1, 1):
                for dx in (-.15, .13):
                    b.chain([(sign * .74 + dx, 2.78, .015),
                             (sign * .82 + dx, 3.02, -.015),
                             (sign * .71 + dx, 3.25 - abs(dx), .01)],
                            .13, .018, 'glow_eye')
                    b.capsule((sign * .74 + dx, 2.79, -.04),
                              (sign * .82 + dx, 3.00, -.04), .067, .015, 'glow_gold')
        if form == 'last_stand':
            for sign in (-1, 1):
                for z in (-.43, .34):
                    b.chain([(sign * .58, 2.49, z), (sign * .39, 2.27, z),
                             (sign * .49, 2.06, z), (sign * .33, 1.84, z)], .07, .05, 'dark')
                    b.chain([(sign * .58, 2.49, z - .015), (sign * .39, 2.27, z - .015),
                             (sign * .49, 2.06, z - .015), (sign * .33, 1.84, z - .015)],
                            .038, .034, 'glow_crack')
                b.chain([(sign * .43, 2.72, -.08), (sign * .67, 2.83, .02),
                         (sign * .95, 2.70, .12)], .045, .04, 'glow_crack')
                b.chain([(sign * .33, 1.46, -.43), (sign * .44, 1.19, -.32),
                         (sign * .35, .86, -.32)], .04, .035, 'glow_crack')
            m.parts['body' + suffix] = BattleDamage(b, m.vs, 'body')
        h = m.part('head' + suffix)
        antelope(h, eye='glow_eye' if form == 'rally' else 'glow_magic')
        h.box((-.30, .13, -.23), (.30, .27, .15), 'steel')
        h.capsule((0, .27, -.27), (0, -.14, -.45), .055, .045, 'bronze')
        if form == 'last_stand':
            h.chain([(-.23, .26, -.27), (-.08, .17, -.29),
                     (.03, .25, -.29), (.18, .14, -.27)], .03, .028, 'glow_crack')
            m.parts['head' + suffix] = BattleDamage(h, m.vs, 'head')
    boss_joints(m, shoulder=.87, coat='steel')
    hanging_cloth(m, 'cloth', 'red', 'bronze', top=1.47, bottom=.35, z=-.44)
    a = m.parts['arm_r']
    a.capsule((.26, -.91, -.34), (.26, -.38, -.34), .065, .065, 'dark')
    a.box((-.03, -.43, -.40), (.56, -.34, -.27), 'bronze')
    a.box((.10, -.36, -.38), (.43, 1.03, -.28), 'steel')
    a.triangle((.10, 1.02, -.33), (.43, 1.02, -.33), (.26, 1.35, -.33), .12, 'steel')
    for i in range(6):
        y = -.26 + i * .21
        a.triangle((.40, y, -.33), (.61, y + .12, -.33), (.40, y + .20, -.33), .12, 'steel')
    a.capsule((.15, -.23, -.42), (.15, .98, -.42), .025, .025, 'bronze')
    a = m.parts['arm_l']
    a.ellipsoid((-.20, -.57, -.42), (.50, .53, .10), 'steel')
    ring(a, (-.20, -.57, -.52), .49, .055, 'bronze', axis='z', n=28)
    a.ellipsoid((-.20, -.57, -.57), (.14, .14, .09), 'bronze')
    a.box((-.27, -.95, -.56), (-.13, -.18, -.51), 'red')
    # Both phases now swap actual weapon meshes alongside the body and helmet.
    for form in forms[1:]:
        for side in ('l', 'r'):
            name = 'arm_' + side + '_' + form
            a = copy.deepcopy(m.parts['arm_' + side])
            m.parts[name] = a
            if form == 'rally' and side == 'r':
                a.chain([(.43, -.32, -.40), (.43, .96, -.40),
                         (.26, 1.35, -.40), (.10, 1.02, -.40)], .045, .035, 'glow_eye')
                for i in range(6):
                    y = -.26 + i * .21
                    a.chain([(.40, y, -.40), (.61, y + .12, -.40),
                             (.40, y + .20, -.40)], .03, .025, 'glow_eye')
            elif form == 'last_stand':
                a.chain([(-.12, -.08, -.18), (.04, -.25, -.23),
                         (-.02, -.42, -.27), (.14, -.60, -.36)], .035, .03, 'glow_crack')
                if side == 'l':
                    m.parts[name] = BattleDamage(a, m.vs, 'shield')
    m.extra['variants'] = {f: {base: base + '_' + f
                              for base in ('body', 'head', 'arm_l', 'arm_r')}
                           for f in forms[1:]}
    return m


def orsolt_cranium():
    m = CourtModel('orsolt_cranium', .05, WORDS)
    b = m.part('body')
    b.ellipsoid((0, .67, .02), (.43, .43, .31), 'robe')
    b.ellipsoid((0, .84, .025), (.29, .21, .27), 'glow_magic')
    for s in (-1, 1):
        b.ellipsoid((s * .27, .56, -.17), (.18, .21, .20), 'robe')
        b.box((s * .23 - .09, .39, -.33), (s * .23 + .09, .53, -.23), 'dark')
    b.ellipsoid((0, .68, -.31), (.22, .19, .10), 'dark')
    b.ellipsoid((0, .69, -.405), (.12, .12, .035), 'glow_eye')
    b.triangle((0, .52, -.37), (-.07, .37, -.32), (.07, .37, -.32), .05, 'dark')
    b.box((-.31, .23, -.33), (.31, .40, -.20), 'dark')
    for x in (-.28, -.14, 0, .14, .28):
        b.box((x - .020, .14 + .12 * abs(x), -.31), (x + .020, .37, -.19), 'paper')
    b.ellipsoid((0, .04, .02), (.12, .07, .13), 'glow_magic')
    m.extra = dict(hover=.20, bob=.04, waddle=0, glow_strength=1.2)
    return m


def rift_portal():
    palette = dict(WORDS, stone=(83, 79, 111))
    m = CourtModel('rift_portal', .05, palette, rough=('stone',))
    b = m.part('body')
    # Upright ellipse, with a tapering central tear and separated frame shards.
    b.ellipsoid((0, 1.10, .015), (.43, .97, .08), 'dark')
    for i in range(32):
        a = math.tau * i / 32
        u, v = math.cos(a), math.sin(a)
        q = (.46 * u, 1.10 + .96 * v, 0)
        t = (.46 * math.cos(a + math.tau / 32),
             1.10 + .96 * math.sin(a + math.tau / 32), 0)
        b.capsule(q, t, .075, .075, 'glow_magic')
    b.chain([(0, .18, -.10), (-.12, .72, -.12), (.09, 1.23, -.12),
             (-.04, 1.69, -.11), (0, 2.01, -.10)], .06, .025, 'glow_eye')
    for i in range(10):
        a = math.tau * i / 10
        u, v = math.cos(a), math.sin(a)
        b.ellipsoid((.65 * u, 1.10 + 1.02 * v, .02), (.15, .18, .16), 'stone')
        b.capsule((.64 * u, 1.10 + .98 * v, -.13),
                  (.68 * u, 1.10 + 1.06 * v, -.14), .035, .02, 'trim')
    m.extra = dict(hover=0, bob=0, waddle=0, glow_strength=1.1)
    return m


def orb(name, dawn):
    m = CourtModel(name, .05, FAITH)
    b = m.part('body')
    shell, trim, light = ('white', 'gold', 'glow_magic') if dawn else ('black', 'violet', 'glow_dusk')
    b.ellipsoid((0, .70, 0), (.38, .38, .38), shell)
    ring(b, (0, .70, 0), .57, .065, trim, axis='z', n=28)
    ring(b, (0, .70, 0), .48, .045, trim, axis='x', n=28)
    b.ellipsoid((0, .70, -.37), (.19, .19, .07), light)
    for i in range(8):
        a = math.tau * i / 8
        if dawn or i % 2 == 0:
            b.capsule((.59 * math.cos(a), .70 + .59 * math.sin(a), 0),
                      (.69 * math.cos(a), .70 + .69 * math.sin(a), 0), .05, .025, light)
    if not dawn:
        b.ellipsoid((.075, .76, -.425), (.145, .145, .035), 'black')
        # The violet crescent survives as a rim around the off-centre dark disk.
        b.ellipsoid((0, 1.37, 0), (.055, .055, .055), light)
        b.ellipsoid((0, .03, 0), (.055, .055, .055), light)
    m.extra = dict(hover=.16, bob=.035, waddle=0, glow_strength=1.15)
    return m


def orb_of_dawn():
    return orb('orb_of_dawn', True)


def orb_of_dusk():
    return orb('orb_of_dusk', False)


def soldier(name, height, broad=False, assassin=False):
    m = CourtModel(name, .05, IRON, rough=('steel',))
    width = .47 if broad else .27
    hip = height * .36
    shoulder = height * .73
    body = m.part('body')
    body.ellipsoid((0, height * .55, .025), (width, height * .23, width * .62),
                   'dark' if assassin else 'red')
    body.box((-width * .74, hip + .06, -width * .60),
             (width * .74, shoulder, -.08), 'red')
    body.box((-width, hip, -.19), (width, hip + .10, .17), 'bronze')
    for s in (-1, 1):
        body.ellipsoid((s * width, shoulder, 0),
                       (width * .43, .13, .22), 'red' if broad else 'dark')
    h = m.part('head')
    if broad:
        h.ellipsoid((0, .02, 0), (.26, .29, .24), 'steel')
        h.box((-.23, .035, -.25), (.23, .13, -.18), 'dark')
        for s in (-1, 1):
            h.box((s * .12 - .045, .055, -.28), (s * .12 + .045, .10, -.23), 'glow_eye')
        h.box((-.08, -.18, -.25), (.08, .20, -.19), 'red')
    else:
        hood(h, (0, 0, 0), .235 if assassin else .23, 'dark' if assassin else 'red',
             'dark', 'glow_eye', eye_gap=.075)
        h.box((-.16, -.14, -.25), (.16, -.025, -.19), 'red' if assassin else 'steel')
    m.joint('head', 'head', (0, height - .29, -.02), 'head')
    legs(m, hip, width * .49, hip, .14 if broad else .095, 'dark', 'steel')
    for s, side in ((-1, 'l'), (1, 'r')):
        a = m.part('arm_' + side)
        a.chain([(0, 0, 0), (s * .10, -height * .17, -.04),
                 (s * .08, -height * .29, -.22)], .16 if broad else .10,
                .12 if broad else .075, 'red' if broad else 'dark')
        a.ellipsoid((s * .08, -height * .29, -.22), (.13, .12, .12) if broad else (.09, .08, .09), 'steel')
        m.joint('arm_' + side, 'arm_' + side, (s * (width + .035), shoulder, 0),
                'arm', -s, throws=s > 0)
    m.hand = (.08, -height * .29, -.22)
    m.extra = dict(hand_limb='arm_r', hover=0, bob=0, waddle=.16)
    return m


def elite_brute():
    m = soldier('elite_brute', 2.6, broad=True)
    a = m.parts['arm_r']
    a.capsule((.09, -1.60, -.24), (.09, .20, -.24), .06, .05, 'bronze')
    a.box((-.24, .06, -.45), (.42, .53, -.03), 'steel')
    for x in (-.24, .33):
        a.box((x - .045, .03, -.48), (x + .045, .56, 0), 'red')
    a.box((-.04, .10, -.49), (.20, .50, -.43), 'dark')
    hanging_cloth(m, 'cloth', 'red', 'bronze', top=1.28, bottom=.55, width=.22, z=-.34)
    return m


def elite_falconer():
    m = soldier('elite_falconer', 2.0)
    hanging_cloth(m, 'cloth', 'red', 'bronze', top=1.58, bottom=.35, width=.36, z=.27)
    a = m.parts['arm_l']
    a.capsule((-.08, -.58, -.22), (-.40, -.43, -.40), .10, .11, 'steel')
    # A small steel falcon perches on the braced glove, head and folded wings clear.
    a.ellipsoid((-.41, -.23, -.42), (.16, .24, .15), 'steel')
    a.ellipsoid((-.41, .035, -.46), (.13, .12, .13), 'steel')
    a.capsule((-.41, .02, -.54), (-.41, -.015, -.72), .065, .012, 'bronze')
    a.ellipsoid((-.50, .06, -.53), (.035, .035, .025), 'glow_eye')
    a.triangle((-.52, -.07, -.40), (-.73, -.34, -.28), (-.48, -.43, -.37), .10, 'dark')
    a.capsule((-.39, -.39, -.32), (-.45, -.67, -.13), .08, .02, 'steel')
    for x in (-.47, -.36):
        a.capsule((x, -.39, -.45), (x, -.48, -.49), .025, .025, 'bronze')
    # A short whistle-baton in the free hand.
    a = m.parts['arm_r']
    a.capsule((.08, -.80, -.23), (.08, -.28, -.23), .04, .04, 'bronze')
    return m


def elite_cutthroat():
    m = soldier('elite_cutthroat', 1.9, assassin=True)
    hanging_cloth(m, 'cloth', 'dark', 'red', top=1.43, bottom=.44, width=.27, z=.24)
    for s, side in ((-1, 'l'), (1, 'r')):
        a = m.parts['arm_' + side]
        a.capsule((s * .08, -.46, -.25), (s * .08, -.72, -.25), .04, .04, 'bronze')
        a.capsule((s * -.04, -.68, -.25), (s * .21, -.68, -.25), .035, .035, 'bronze')
        a.chain([(s * .08, -.72, -.25), (s * .12, -.94, -.25),
                 (s * .31, -1.10, -.25), (s * .42, -1.07, -.25)], .095, .012, 'steel')
    return m


BUILDERS = {f.__name__: f for f in (orsolt, aurik, ilvane, brannoc,
            orsolt_cranium, rift_portal, orb_of_dawn, orb_of_dusk,
            elite_brute, elite_falconer, elite_cutthroat)}


def assembled(folder, form=None):
    rig = json.loads((folder / 'rig.json').read_text())
    at = origins(rig['limbs'])
    swaps = rig.get('variants', {}).get(form, {})
    vox = {}
    for base, pivot in [('body', (0, 0, 0))] + [(s['part'], at[n]) for n, s in rig['limbs'].items()]:
        name = swaps.get(base, base)
        info = rig['parts'][name]
        for glow, suffix in ((False, ''), (True, '_glow')):
            if glow and not info.get('glow') or not glow and not info.get('solid', True):
                continue
            for p, rgb in read_vox(folder / (name + suffix + '.vox')).items():
                xyz = tuple(p[i] + info['frame_min'][i] + pivot[i] for i in range(3))
                vox[xyz] = rgb, glow
    return vox, rig


def validate(names):
    """Check actual exported parts, frame alignment, heights and required roles."""
    for name in names:
        folder = ROOT / 'creatures' / name
        base, rig = assembled(folder)
        for form in [None] + list(rig.get('variants', {})):
            vox, _ = assembled(folder, form)
            height = (max(p[1] for p in vox) - min(p[1] for p in vox) + 1) * rig['voxel_size']
            assert abs(height - HEIGHTS[name]) < .001, (name, form, height)
        for swaps in rig.get('variants', {}).values():
            for source, dest in swaps.items():
                assert rig['parts'][source]['frame_min'] == rig['parts'][dest]['frame_min']
        if name in ('orsolt', 'aurik', 'ilvane', 'brannoc'):
            assert rig['animation_style'] == 'cantor'
            assert {'head', 'jaw', 'arm', 'cloth', 'leg'} <= {s['role'] for s in rig['limbs'].values()}
            assert rig['limbs']['jaw']['parent_limb'] == 'head'
        if name in ('orsolt_cranium', 'rift_portal', 'orb_of_dawn', 'orb_of_dusk'):
            assert not any(s['role'] == 'leg' for s in rig['limbs'].values())
        if name == 'rift_portal':
            assert not rig['limbs'] and rig['bob'] == rig['waddle'] == 0
        model = read_vox(folder / 'model.vox')
        # model.vox uses its own packed origin, including correct jaw parenting.
        lo = tuple(min(p[i] for p in base) for i in range(3))
        packed = {tuple(p[i] - lo[i] for i in range(3)): rgb for p, (rgb, _) in base.items()}
        assert packed == model, f'{name}: combined model disagrees with rig'
    print(f'Validated {len(names)} rigs and every phase from exported VOX files.', flush=True)


def sheet(names, path):
    entries = []
    for name in names:
        folder = ROOT / 'creatures' / name
        _, rig = assembled(folder)
        entries += [(name, form) for form in [None] + list(rig.get('variants', {}))]
    width, height, cols = 640, 410, 3
    canvas = Image.new('RGB', (width * cols, height * math.ceil(len(entries) / cols)), '#151b22')
    font = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 24)
    small = ImageFont.truetype(str(ROOT / 'fonts/BreeSerif.ttf'), 18)
    for i, (name, form) in enumerate(entries):
        card = Image.new('RGB', (width, height), '#151b22')
        d = ImageDraw.Draw(card)
        label = name.replace('_', ' ') + (' - ' + form.replace('_', ' ') if form else '')
        d.text((14, 7), label, font=font, fill='#eee4ce', stroke_width=1)
        d.text((14, 39), f'{HEIGHTS[name]:g} m', font=small, fill='#acbcca')
        vox, _ = assembled(ROOT / 'creatures' / name, form)
        card.paste(render(vox, 350, 335, yaw=32), (4, 70))
        card.paste(render(vox, 270, 167, yaw=0), (362, 65))
        card.paste(render(vox, 270, 167, yaw=205), (362, 238))
        canvas.paste(card, ((i % cols) * width, (i // cols) * height))
        print(f'Preview: {label}', flush=True)
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', help='Creature ids; all eleven when omitted')
    parser.add_argument('--sheet', type=Path, help='Render bases and all phases with the workshop renderer')
    args = parser.parse_args(argv)
    names = args.names or list(BUILDERS)
    unknown = set(names) - BUILDERS.keys()
    if unknown:
        parser.error('Unknown creature ids: ' + ', '.join(sorted(unknown)))
    # Preflight the whole request before creating anything.
    for name in names:
        folder = ROOT / 'creatures' / name
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('generator') != GENERATOR:
                parser.error(f'Refusing existing creature folder: {folder}')
    for name in names:
        m = BUILDERS[name]()
        m.save()
        print(f'{name}: {HEIGHTS[name]:g} m, {len(m.parts)} parts', flush=True)
    validate(names)
    if args.sheet:
        sheet(names, args.sheet)


if __name__ == '__main__':
    main()
