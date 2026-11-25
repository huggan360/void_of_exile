#!/usr/bin/env python3
"""Shatterpeaks and Goldsteppe workshop sculpts, in meters.

    python3 tools/make_biome_creatures_b.py
    python3 tools/make_biome_creatures_b.py --sheet tmp_review/biomes/creatures_b.png

Only this generator's twelve creature folders and the requested sheet are
written. Existing unrelated output is refused. No cleanup or engine required.
"""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from monster_studio import Model, ring
from make_creatures import fit_frame, write_vox
from preview_voxel_batch import ROOT, read_vox, render


SOURCE = 'tools/make_biome_creatures_b.py'
PEAK = {
    'slate': (65, 75, 96), 'edge': (117, 135, 158),
    'dark': (28, 30, 48), 'violet': (121, 77, 184),
    'ice': (131, 198, 224), 'wool': (161, 171, 183),
    'glow_violet': (197, 126, 255), 'glow_ice': (169, 237, 255),
}
STEPPE = {
    'gold': (201, 145, 49), 'sand': (226, 187, 104),
    'mane': (76, 43, 30), 'rust': (158, 76, 35),
    'bone': (226, 209, 160), 'bronze': (146, 104, 53),
    'olive': (95, 114, 56), 'dark': (32, 29, 25),
    'frill': (222, 112, 43), 'glow_flare': (255, 242, 177),
    'glow_sun': (255, 220, 101), 'glow_ember': (255, 135, 52),
}
HEIGHTS = dict(shard_golem=2.8, crystal_ram=1.6, shatter_bat=1.0,
               prism_drake=1.8, sundered_knight=2.4, kaldrith=8.0,
               mane_lion=1.5, hyena_raider=2.0, dust_vulture=1.2,
               steppe_rhino=2.2, kopje_lizard=1.0, asharu=7.0)


def limb_origin(limbs, name):
    spec = limbs[name]
    parent = limb_origin(limbs, spec['parent_limb']) if spec.get('parent_limb') else (0, 0, 0)
    return tuple(parent[i] + spec['pivot'][i] for i in range(3))


class BiomeModel(Model):
    """Model's sculpting/painter API, exact heights and safe phase export.

    Fit occupied voxel volumes in world Y before restoring local coordinates.
    Nested jaws retain their head-relative pivots. Variant families share both
    VOX SIZE and frame_min, including their separate emissive meshes. Unlike
    Model.save, this exporter never removes files.
    """

    def __init__(self, name, palette, rows=40, rough=()):
        self.height = HEIGHTS[name]
        super().__init__(name, self.height / rows, palette, rough)
        self.extra = dict(pixel_art=True, material_jitter=0, waddle=.08,
                          bob=0, glow_strength=.85)

    def save(self, keep=None):
        folder = ROOT / 'creatures' / self.name
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated output: {folder}')
        raw = {n: p.voxels(hollow_above=6000) for n, p in self.parts.items()}
        assert all(raw.values()), f'{self.name}: empty sculpt'
        origins = {'body': (0, 0, 0)}
        for name, spec in self.limbs.items():
            assert not spec.get('yaw')
            origins[spec['part']] = limb_origin(self.limbs, name)
        families = {}
        for swaps in self.extra.get('variants', {}).values():
            for base, alt in swaps.items():
                origins[alt] = origins[base]
                families.setdefault(base, {base}).add(alt)
        assert set(origins) == set(raw), 'Every sculpt needs a joint or variant entry'
        # Eliminate the SDF tolerance's sub-sole row before fitting the rest pose.
        for spec in self.limbs.values():
            if spec['role'] == 'leg':
                n = spec['part']
                raw[n] = {p: c for p, c in raw[n].items() if p[1] + origins[n][1] >= 0}
        ys = [p[1] + origins[n][1] for n, vox in raw.items() for p in vox]
        low, high = min(ys), max(ys)
        count = round(self.height / self.vs)

        def map_y(y):
            return round((y - low) * (count - 1) / (high - low))

        new_origins = {n: (p[0], map_y(p[1]), p[2]) for n, p in origins.items()}
        new_origins['body'] = (0, 0, 0)
        for alt in families.get('body', set()):
            new_origins[alt] = (0, 0, 0)
        painted = {}
        for n, vox in raw.items():
            old, new = origins[n], new_origins[n]
            fitted = {}
            for (x, y, z), c in vox.items():
                start = math.floor((y + old[1] - low) * count / (high - low + 1))
                stop = math.ceil((y + old[1] - low + 1) * count / (high - low + 1))
                for yy in range(start, stop):
                    fitted[(x, yy - new[1], z)] = c
            painted[n] = self._shade(fitted)
        old_limbs = {n: dict(s) for n, s in self.limbs.items()}
        for n, spec in self.limbs.items():
            at = new_origins[spec['part']]
            parent = new_origins[old_limbs[spec['parent_limb']]['part']] if spec.get('parent_limb') else (0, 0, 0)
            spec['pivot'] = [at[i] - parent[i] for i in range(3)]
        hand = [round(c / self.vs) for c in self.hand]
        if self.extra.get('hand_limb'):
            part = self.limbs[self.extra['hand_limb']]['part']
            hand[1] = map_y(hand[1] + origins[part][1]) - new_origins[part][1]
        else:
            hand[1] = map_y(hand[1])
        rig = dict(voxel_size=self.vs, parts={}, limbs=self.limbs, hand=hand,
                   art_source=SOURCE, height_m=self.height, **self.extra)
        palette = self._full_palette()
        frames = {}
        for family in families.values():
            union = {p: c for n in family for p, c in painted[n].items()}
            lo, size = fit_frame(union)
            for n in family:
                frames[n] = (lo, size)
        folder.mkdir(parents=True, exist_ok=True)
        for n, vox in painted.items():
            lo, size = frames[n] if n in frames else fit_frame(vox)
            lo, size = tuple(c - 1 for c in lo), tuple(c + 2 for c in size)
            assert max(size) <= 256
            info = dict(frame_min=list(lo), frame_size=list(size))
            for glow, suffix in ((False, ''), (True, '_glow')):
                data = {p: c for p, c in vox.items() if c.startswith('glow') == glow}
                if data:
                    write_vox(str(folder / (n + suffix + '.vox')), data, palette, lo, size)
                if glow and data:
                    info['glow'] = True
                if not glow and not data:
                    info['solid'] = False
            rig['parts'][n] = info
        full = dict(painted['body'])
        for n, spec in self.limbs.items():
            at = limb_origin(self.limbs, n)
            for p, c in painted[spec['part']].items():
                full[tuple(p[i] + at[i] for i in range(3))] = c
        lo, size = fit_frame(full)
        assert max(size) <= 256
        write_vox(str(folder / 'model.vox'), full, palette, lo, size)
        (folder / 'rig.json').write_text(json.dumps(rig, indent=2) + '\n')
        assert min(p[1] for p in full) == 0
        assert max(p[1] for p in full) + 1 == count
        return folder


def crystal(p, at, radius, height, color='violet', facet='ice', glow=None):
    """Solid angular four-facet shard, with a small luminous edge."""
    x, y, z = at
    top, bot = (x, y + height * .5, z), (x, y - height * .5, z)
    corners = [(x - radius, y, z), (x, y, z - radius),
               (x + radius, y, z), (x, y, z + radius)]
    p.capsule(bot, (x, y + height * .18, z), radius * .55, radius * .65, color)
    for i in range(4):
        a, b = corners[i], corners[(i + 1) % 4]
        p.triangle(top, a, b, radius * .32, facet if i == 0 else color)
        p.triangle(bot, a, b, radius * .32, color)
    if glow:
        p.capsule(corners[1], top, radius * .13, radius * .09, glow)


def eyes(p, spread, y, z, size, glow, dark='dark'):
    for s in (-1, 1):
        p.ellipsoid((s * spread, y, z + size * .3), (size * 1.55, size * 1.3, size), dark)
        p.box((s * spread - size, y - size * .35, z - size * .65),
              (s * spread + size, y + size * .45, z), glow)


def quadruped_legs(m, spread, hip, front, back, radius, color, foot, plated=False):
    for i, z in enumerate((front, back)):
        for s, side in ((-1, 'l'), (1, 'r')):
            n = f'leg_{side}_{i}'
            p = m.part(n)
            p.chain([(0, 0, 0), (s * radius * .12, -hip * .48, radius * (.5 if i else -.2)),
                     (0, -hip + radius * .58, 0)], radius * (1.3 if i else 1), radius * .73, color)
            p.box((-radius, -hip, -radius * 1.8), (radius, -hip + radius * .9, radius * .8), foot)
            if plated:
                p.ellipsoid((s * radius * .45, -hip * .25, -radius * .3),
                            (radius * 1.2, radius * 1.4, radius * 1.1), foot)
            m.joint(n, n, (s * spread, hip, z), 'leg', -s * (1 if i else -1), amount=.7)


def biped_legs(m, hip, spread, radius, color, foot):
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'leg_' + side
        p = m.part(n)
        p.capsule((0, 0, 0), (0, -hip + radius * .6, 0), radius, radius * .8, color)
        p.box((-radius, -hip, -radius * 1.8), (radius, -hip + radius, radius), foot)
        m.joint(n, n, (s * spread, hip, 0), 'leg', -s)


def tail(m, at, points, radius, color, tuft=None):
    p = m.part('tail')
    p.chain(points, radius, radius * .4, color)
    if tuft:
        p.ellipsoid(points[-1], (radius * 1.5, radius * 1.7, radius * 2), tuft)
    m.joint('tail', 'tail', at, 'tail')


def shard_golem():
    m = BiomeModel('shard_golem', PEAK, rough=('slate',))
    b = m.part('body')
    b.box((-.49, .85, -.30), (.49, 2.05, .32), 'slate')
    b.ellipsoid((0, 1.85, .04), (.66, .39, .42), 'slate')
    for s in (-1, 1):
        b.box((s * .25 - .15, 1.25, -.37), (s * .25 + .15, 1.87, -.28), 'edge')
        b.chain([(s * .4, 1.95, -.36), (s * .18, 1.67, -.38),
                 (s * .28, 1.42, -.38)], .038, .035, 'glow_violet')
        crystal(b, (s * .41, 2.22, .25), .23, .85, glow='glow_violet')
        crystal(b, (s * .22, 1.78, .47), .23, .82)
    h = m.part('head')
    h.box((-.28, -.15, -.24), (.28, .30, .21), 'slate')
    h.box((-.28, .18, -.29), (.28, .31, .14), 'edge')
    eyes(h, .13, .06, -.28, .06, 'glow_violet')
    m.joint('head', 'head', (0, 2.32, -.10), 'head')
    biped_legs(m, .90, .31, .22, 'slate', 'dark')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        a = m.part(n)
        a.chain([(0, 0, 0), (s * .17, -.45, .01), (s * .12, -.96, -.11)], .25, .22, 'slate')
        a.box((s * .12 - .28, -1.13, -.38), (s * .12 + .28, -.70, .17), 'slate')
        for dx in (-.13, .13):
            crystal(a, (s * .12 + dx, -.83, -.30), .13, .51, glow='glow_violet')
        m.joint(n, n, (s * .67, 1.98, .01), 'arm', -s, throws=s > 0)
    m.hand = (.12, -.95, -.4)
    m.extra.update(hand_limb='arm_r', waddle=.10)
    return m


def crystal_ram():
    m = BiomeModel('crystal_ram', PEAK, rows=36, rough=('wool',))
    b = m.part('body')
    b.ellipsoid((0, .84, .09), (.38, .43, .67), 'wool')
    for i in range(5):
        z = -.40 + i * .24
        for s in (-1, 1):
            b.ellipsoid((s * .25, .79, z), (.20, .30, .21), 'wool')
            b.capsule((s * .28, .73, z), (s * .31, .44, z + .04), .12, .025, 'edge')
    h = m.part('head')
    h.ellipsoid((0, 0, 0), (.21, .25, .26), 'slate')
    h.ellipsoid((0, -.14, -.23), (.16, .18, .23), 'slate')
    h.box((-.12, -.22, -.42), (.12, -.11, -.31), 'dark')
    eyes(h, .14, .035, -.23, .035, 'glow_ice')
    for s in (-1, 1):
        # A thick 300-degree curl lies in the side plane, with a free inner tip.
        points = []
        for i in range(14):
            a = math.radians(155 + i * 300 / 13)
            r = .36 - .15 * i / 13
            points.append((s * (.22 + .045 * i / 13), .02 + math.sin(a) * r,
                           .02 + math.cos(a) * r))
        h.chain(points, .11, .035, 'ice')
        h.chain(points[:8], .026, .02, 'glow_ice')
        h.capsule((s * .16, .10, .02), (s * .39, .04, -.03), .08, .025, 'wool')
    m.joint('head', 'head', (0, 1.20, -.63), 'head')
    quadruped_legs(m, .25, .56, -.35, .51, .095, 'slate', 'dark')
    tail(m, (0, .91, .66), [(0, 0, 0), (0, -.12, .13), (0, -.24, .12)], .09, 'wool')
    m.hand = (0, 1.1, -1.04)
    return m


def shatter_bat():
    m = BiomeModel('shatter_bat', PEAK, rows=28)
    b = m.part('body')
    b.ellipsoid((0, .44, .02), (.19, .30, .14), 'slate')
    crystal(b, (0, .37, -.12), .10, .38, glow='glow_violet')
    h = m.part('head')
    h.ellipsoid((0, .02, 0), (.20, .16, .15), 'dark')
    for s in (-1, 1):
        crystal(h, (s * .14, .22, .01), .08, .31, 'violet', 'violet')
    eyes(h, .09, .04, -.17, .042, 'glow_violet')
    m.joint('head', 'head', (0, .64, -.03), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        p = m.part(n)
        root = (0, 0, 0)
        elbow = (s * .40, .22, .035)
        tip = (s * 1.12, .12, .10)
        p.chain([root, elbow, tip], .065, .025, 'slate')
        for xx, yy in ((.35, -.34), (.65, -.25), (1.12, .12)):
            p.triangle(root, elbow, (s * xx, yy, .08), .055, 'violet')
            p.triangle(elbow, tip, (s * xx, yy, .08), .045, 'violet') if xx < 1 else None
            p.capsule(elbow, (s * xx, yy, .08), .045, .018, 'ice')
        p.chain([root, elbow, tip], .024, .012, 'glow_violet')
        m.joint(n, n, (s * .15, .56, .02), 'arm', -s, throws=False)
    m.hand = (0, .54, -.24)
    m.extra.update(hover=.25, bob=.035, waddle=0, flap_rate=5.0)
    return m


def prism_drake():
    m = BiomeModel('prism_drake', PEAK, rows=38)
    b = m.part('body')
    b.ellipsoid((0, .77, .12), (.39, .37, .79), 'slate')
    b.ellipsoid((0, .85, -.42), (.37, .42, .36), 'slate')
    for i in range(7):
        z = -.51 + i * .21
        crystal(b, (0, 1.29 - i * .034, z), .17, .65 - i * .035,
                'violet' if i % 2 else 'ice', 'ice', 'glow_violet' if i % 2 else 'glow_ice')
    for s in (-1, 1):
        for i in range(4):
            b.ellipsoid((s * .33, .83, -.27 + i * .26), (.10, .16, .15), 'violet')
    h = m.part('head')
    h.ellipsoid((0, .05, 0), (.25, .24, .30), 'slate')
    h.box((-.20, -.14, -.47), (.20, .04, -.09), 'edge')
    h.box((-.19, -.12, -.49), (.19, -.07, -.30), 'dark')
    eyes(h, .18, .12, -.24, .05, 'glow_ice')
    for s in (-1, 1):
        h.capsule((s * .18, .20, .08), (s * .29, .44, .29), .10, .01, 'ice')
    m.joint('head', 'head', (0, 1.07, -.77), 'head')
    j = m.part('jaw')
    j.box((-.18, -.09, -.31), (.18, .025, .02), 'slate')
    for s in (-1, 1):
        j.capsule((s * .12, 0, -.22), (s * .12, .09, -.22), .027, .01, 'ice')
    m.joint('jaw', 'jaw', (0, -.15, -.15), 'jaw', parent_limb='head')
    quadruped_legs(m, .31, .63, -.45, .63, .125, 'slate', 'dark')
    tail(m, (0, .78, .79), [(0, 0, 0), (.05, -.04, .45), (.19, .02, .86),
                           (.28, .18, 1.13)], .18, 'slate')
    t = m.parts['tail']
    for i in range(3):
        crystal(t, (.05 + i * .08, .13, .28 + i * .29), .09, .34, glow='glow_ice')
    m.hand = (0, 1.0, -1.34)
    return m


def sundered_knight():
    m = BiomeModel('sundered_knight', PEAK, rough=('slate',))
    b = m.part('body')
    b.box((-.34, .83, -.24), (.34, 1.84, .23), 'slate')
    for s in (-1, 1):
        b.ellipsoid((s * .40, 1.77, 0), (.24, .20, .28), 'edge')
        crystal(b, (s * .45, 1.93, .09), .13, .47, glow='glow_violet')
    b.chain([(-.26, 1.85, -.27), (-.08, 1.53, -.28), (.09, 1.42, -.28),
             (-.04, 1.13, -.28)], .035, .035, 'glow_violet')
    b.box((-.36, .90, -.27), (.36, 1.02, .25), 'dark')
    h = m.part('head')
    h.box((-.23, -.18, -.22), (.23, .25, .19), 'slate')
    h.triangle((-.27, .21, -.15), (.27, .21, -.15), (0, .43, .02), .10, 'ice')
    eyes(h, .10, .045, -.25, .042, 'glow_violet')
    h.chain([(.12, .25, -.24), (.02, .08, -.25), (.08, -.13, -.25)], .025, .025, 'glow_violet')
    m.joint('head', 'head', (0, 2.02, -.01), 'head')
    biped_legs(m, .90, .22, .13, 'slate', 'edge')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        a = m.part(n)
        a.chain([(0, 0, 0), (s * .05, -.37, -.02), (s * .09, -.63, -.17)], .135, .105, 'slate')
        a.ellipsoid((s * .08, -.48, -.11), (.15, .18, .15), 'ice')
        if s > 0:
            a.capsule((.09, -.61, -.17), (.09, -.95, -.17), .06, .06, 'dark')
            a.box((-.17, -.80, -.22), (.35, -.72, -.12), 'edge')
            a.triangle((-.10, -.79, -.18), (.30, -.79, -.18), (.30, -1.37, -.18), .10, 'ice')
            a.triangle((-.10, -.79, -.18), (.30, -1.37, -.18), (.02, -1.24, -.18), .10, 'violet')
            a.capsule((.12, -.83, -.25), (.12, -1.25, -.25), .025, .015, 'glow_violet')
        else:
            a.box((-.21, -.72, -.24), (.09, -.45, .07), 'edge')
        m.joint(n, n, (s * .48, 1.73, 0), 'arm', -s, throws=s > 0)
    c = m.part('cloth')
    c.triangle((-.31, 0, 0), (.31, 0, 0), (.21, -.66, .10), .07, 'dark')
    c.triangle((-.31, 0, 0), (.21, -.66, .10), (-.27, -.57, .10), .07, 'violet')
    m.joint('cloth', 'cloth', (0, .97, .25), 'cloth')
    m.hand = (.10, -.80, -.25)
    m.extra.update(hand_limb='arm_r')
    return m


def kaldrith():
    m = BiomeModel('kaldrith', PEAK, rows=56, rough=('slate',))
    for phase in ('base', 'fractured', 'shattered'):
        suffix = '' if phase == 'base' else '_' + phase
        shattered = phase == 'shattered'
        rock = 'dark' if shattered else 'slate'
        b = m.part('body' + suffix)
        b.box((-1.02, 2.00, -.56), (1.02, 5.43, .61), rock)
        b.ellipsoid((0, 4.94, .05), (1.55, .65, .76), rock)
        b.box((-.88, 3.42, -.71), (.88, 5.04, -.46), 'edge' if not shattered else 'slate')
        b.box((-1.05, 2.52, -.65), (1.05, 2.79, .63), 'dark')
        crystal(b, (0, 4.25, -.74), .40, 1.21, 'violet', 'ice', 'glow_violet')
        for s in (-1, 1):
            crystal(b, (s * 1.25, 5.40, .18), .43, 1.55, glow='glow_violet')
            crystal(b, (s * .88, 3.28, .38), .32, 1.35)
            b.chain([(s * .65, 5.14, -.79), (s * .43, 4.75, -.80),
                     (s * .66, 4.38, -.80), (s * .44, 3.77, -.80)],
                    .07 if phase == 'base' else .12, .07, 'glow_violet')
            if phase != 'base':
                crystal(b, (s * 1.02, 4.10, -.15), .32, 1.56,
                        'ice' if shattered else 'violet', 'ice', 'glow_violet')
                b.chain([(s * .77, 3.5, -.72), (s * .30, 3.13, -.76),
                         (s * .55, 2.87, -.75)], .095, .08, 'glow_violet')
            if shattered:
                crystal(b, (s * 1.48, 4.22, -.04), .39, 1.94,
                        'ice', 'ice', 'glow_violet')
                b.chain([(s * .92, 4.12, -.84), (s * .55, 4.01, -.85),
                         (s * .26, 4.17, -.86)], .14, .12, 'dark')
        h = m.part('head' + suffix)
        h.box((-.63, -.36, -.50), (.63, .66, .45), rock)
        h.box((-.68, .47, -.56), (.68, .69, .35), 'edge')
        eyes(h, .29, .16, -.58, .13, 'glow_violet')
        h.box((-.12, -.25, -.65), (.12, .36, -.48), 'ice')
        h.chain([(.40, .65, -.59), (.20, .36, -.62), (.32, -.15, -.62)],
                .055 if phase == 'base' else .10, .06, 'glow_violet')
        # Separate crown fragments have deliberate air below and between them.
        for i in range(7):
            a = i * math.tau / 7
            x, z = math.cos(a) * .83, math.sin(a) * .65
            y = 1.26 + (.10 if i % 2 else 0)
            if shattered:
                x *= 1.20
                z *= 1.12
                y -= .18 if i in (1, 5) else 0
            h.box((x - .21, y - .14, z - .12), (x + .21, y + .04, z + .12), 'edge')
            crystal(h, (x, y + .27, z), .15, .62, 'violet', 'ice', 'glow_violet')
        if shattered:
            crystal(h, (-.70, .29, .02), .33, 1.12, 'ice', 'ice', 'glow_violet')
        j = m.part('jaw' + suffix)
        j.box((-.44, -.24, -.31), (.44, .03, .18), rock)
        j.box((-.32, -.03, -.35), (.32, .07, -.28), 'glow_violet' if shattered else 'dark')
    m.joint('head', 'head', (0, 6.12, -.02), 'head')
    m.joint('jaw', 'jaw', (0, -.32, -.25), 'jaw', parent_limb='head')
    biped_legs(m, 2.30, .64, .40, 'slate', 'edge')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        a = m.part(n)
        a.chain([(0, 0, 0), (s * .25, -1.02, .0), (s * .22, -1.92, -.35)], .40, .31, 'slate')
        a.ellipsoid((s * .20, -1.43, -.20), (.49, .48, .44), 'edge')
        crystal(a, (s * .44, -.90, .09), .32, 1.15, glow='glow_violet')
        if s > 0:
            # Low-held sword, outboard of the right leg, with an asymmetric tip.
            a.capsule((.22, -1.75, -.39), (.22, -2.48, -.39), .14, .14, 'dark')
            a.box((-.40, -2.30, -.55), (.85, -2.12, -.24), 'edge')
            a.triangle((-.25, -2.27, -.39), (.83, -2.27, -.39),
                       (.83, -4.62, -.39), .32, 'violet')
            a.triangle((-.25, -2.27, -.39), (.83, -4.62, -.39),
                       (-.15, -3.97, -.39), .32, 'ice')
            a.chain([(.83, -2.27, -.60), (.83, -4.62, -.60)], .07, .035, 'glow_violet')
        else:
            a.box((-.55, -2.20, -.72), (.13, -1.68, -.03), 'slate')
            crystal(a, (-.21, -1.90, -.69), .22, .67, glow='glow_violet')
        m.joint(n, n, (s * 1.60, 5.16, .02), 'arm', -s, throws=s > 0)
        c = m.part('cloth_' + side)
        c.triangle((-.36, 0, 0), (.36, 0, 0), (s * .52, -2.07, .30), .17, 'dark')
        c.triangle((-.36, 0, 0), (s * .52, -2.07, .30), (-s * .12, -1.86, .30), .17, 'violet')
        m.joint('cloth_' + side, 'cloth_' + side, (s * .56, 2.67, .51), 'cloth', -s)
    m.hand = (.22, -2.24, -.60)
    m.extra.update(animation_style='cantor', hand_limb='arm_r', glow_strength=1.15,
                   variants={p: {n: n + '_' + p for n in ('body', 'head', 'jaw')}
                             for p in ('fractured', 'shattered')})
    return m


def lion_head(m, name, size=1, phase='base', lord=False):
    p = m.part(name)
    def v(t):
        return tuple(c * size for c in t)
    mane = 'dark' if phase == 'eclipsed' else 'rust' if phase == 'blazing' else 'mane'
    p.ellipsoid(v((0, .02, .10)), v((.40, .43, .25)), mane)
    for i in range(12):
        a = math.tau * i / 12
        x, y = math.cos(a), math.sin(a)
        p.capsule(v((x * .25, y * .28, .06)), v((x * .44, y * .47, .10)),
                  size * .13, size * .07, mane)
    if lord:
        # Thick disc behind the mane, partly visible as a ring around the rays.
        p.ellipsoid(v((0, .06, .31)), v((.61, .61, .065)),
                    'dark' if phase == 'eclipsed' else 'bronze')
        ring(p, v((0, .06, .235)), size * .57, size * .034,
             'glow_ember' if phase == 'eclipsed' else 'gold', axis='z', n=32)
        if phase == 'blazing':
            ring(p, v((0, .04, -.16)), size * .37, size * .04,
                 'glow_sun', axis='z', n=28)
        for i in range(12):
            a = math.tau * i / 12
            x, y = math.cos(a), math.sin(a)
            root = v((x * .35, .04 + y * .36, .10))
            tip = v((x * .73, .04 + y * .73, .10))
            tangent = v((-y * (.12 if phase == 'blazing' else .095),
                         x * (.12 if phase == 'blazing' else .095), 0))
            p.triangle(tuple(root[j] + tangent[j] for j in range(3)),
                       tuple(root[j] - tangent[j] for j in range(3)), tip, size * .09,
                       'glow_ember' if phase == 'eclipsed' else
                       'glow_flare' if phase == 'blazing' else 'glow_sun')
    p.ellipsoid(v((0, .07, -.10)), v((.26, .28, .24)), 'gold')
    p.ellipsoid(v((0, -.08, -.32)), v((.22, .13, .17)), 'sand')
    p.ellipsoid(v((0, -.03, -.46)), v((.10, .075, .045)), 'dark')
    eyes(p, .145 * size, .14 * size, -.30 * size, .045 * size,
         'glow_ember' if phase == 'eclipsed' else 'glow_sun')
    for s in (-1, 1):
        p.ellipsoid(v((s * .245, .26, -.02)), v((.10, .11, .07)), 'gold')
        p.ellipsoid(v((s * .245, .27, -.075)), v((.052, .06, .025)), mane)
        p.capsule(v((s * .13, -.14, -.33)), v((s * .13, -.23, -.34)),
                  .035 * size, .008 * size, 'bone')
    if lord:
        p.box(v((-.25, .24, -.29)), v((.25, .29, -.23)), 'bronze')
        crystal(p, v((0, .28, -.31)), .065 * size, .20 * size, 'gold', 'sand', 'glow_sun')
    return p


def mane_lion():
    m = BiomeModel('mane_lion', STEPPE, rows=36)
    b = m.part('body')
    b.ellipsoid((0, .77, .20), (.30, .31, .72), 'gold')
    b.ellipsoid((0, .89, -.37), (.36, .40, .34), 'mane')
    lion_head(m, 'head')
    m.joint('head', 'head', (0, 1.02, -.67), 'head')
    j = m.part('jaw')
    j.ellipsoid((0, -.03, -.05), (.17, .085, .14), 'sand')
    m.joint('jaw', 'jaw', (0, -.18, -.28), 'jaw', parent_limb='head')
    quadruped_legs(m, .23, .63, -.38, .70, .10, 'gold', 'sand')
    tail(m, (0, .86, .83), [(0, 0, 0), (.08, .03, .32), (.19, .18, .56),
                           (.21, .37, .62)], .045, 'gold', 'mane')
    m.hand = (0, .90, -1.12)
    return m


def hyena_raider():
    m = BiomeModel('hyena_raider', STEPPE, rough=('mane',))
    b = m.part('body')
    b.ellipsoid((0, 1.09, .03), (.31, .48, .26), 'gold')
    b.ellipsoid((0, 1.44, .16), (.38, .30, .34), 'mane')
    b.box((-.32, .73, -.24), (.32, .93, .24), 'rust')
    for s in (-1, 1):
        for y, z in ((1.04, -.17), (1.23, -.16), (1.36, .12)):
            b.ellipsoid((s * .28, y, z), (.08, .075, .07), 'mane')
    h = m.part('head')
    h.ellipsoid((0, .01, .0), (.23, .24, .24), 'gold')
    h.ellipsoid((0, -.10, -.24), (.17, .125, .25), 'sand')
    h.ellipsoid((0, -.08, -.45), (.105, .08, .055), 'dark')
    for s in (-1, 1):
        h.ellipsoid((s * .18, .21, .02), (.10, .14, .07), 'mane')
        h.ellipsoid((s * .18, .23, -.04), (.055, .085, .03), 'rust')
        h.capsule((s * .10, -.17, -.32), (s * .10, -.26, -.33), .028, .008, 'bone')
    eyes(h, .14, .075, -.21, .035, 'glow_sun')
    m.joint('head', 'head', (0, 1.70, -.25), 'head')
    biped_legs(m, .78, .20, .115, 'gold', 'mane')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        a = m.part(n)
        a.chain([(0, 0, 0), (s * .09, -.31, -.08), (s * .08, -.58, -.26)], .12, .08, 'gold')
        a.ellipsoid((s * .08, -.58, -.26), (.11, .10, .1), 'mane')
        if s > 0:
            a.chain([(.08, -.70, -.27), (.10, -.37, -.29), (.18, .08, -.32)], .06, .065, 'bone')
            a.ellipsoid((.18, .12, -.32), (.17, .22, .15), 'bone')
            for dx in (-.12, .12):
                a.ellipsoid((.18 + dx, .18, -.32), (.08, .09, .10), 'bone')
        else:
            a.ellipsoid((-.10, -.43, -.42), (.30, .40, .075), 'mane')
            a.ellipsoid((-.10, -.43, -.49), (.25, .34, .04), 'rust')
            a.box((-.15, -.74, -.55), (-.06, -.12, -.49), 'bone')
            a.ellipsoid((-.10, -.43, -.56), (.075, .085, .04), 'bronze')
        m.joint(n, n, (s * .35, 1.46, -.01), 'arm', -s, throws=s > 0)
    tail(m, (0, .85, .24), [(0, 0, 0), (.08, -.17, .22), (.13, -.31, .24)], .08, 'gold', 'mane')
    m.hand = (.18, .12, -.32)
    m.extra.update(hand_limb='arm_r', waddle=.17)
    return m


def dust_vulture():
    m = BiomeModel('dust_vulture', STEPPE, rows=32)
    b = m.part('body')
    b.ellipsoid((0, .43, .08), (.24, .30, .34), 'mane')
    b.ellipsoid((0, .56, -.12), (.22, .18, .19), 'bone')
    b.capsule((0, .58, -.18), (0, .89, -.25), .09, .08, 'rust')
    b.triangle((-.22, .24, .27), (.22, .24, .27), (.10, .04, .63), .07, 'dark')
    h = m.part('head')
    h.ellipsoid((0, .02, -.01), (.15, .17, .17), 'rust')
    h.capsule((0, .02, -.13), (0, -.03, -.38), .08, .045, 'bone')
    h.capsule((0, -.03, -.36), (0, -.15, -.36), .055, .008, 'bronze')
    eyes(h, .10, .06, -.15, .032, 'glow_sun')
    m.joint('head', 'head', (0, .99, -.27), 'head')
    for s, side in ((-1, 'l'), (1, 'r')):
        n = 'arm_' + side
        w = m.part(n)
        w.chain([(0, 0, 0), (s * .51, .17, .03), (s * 1.12, .02, .06)], .11, .035, 'mane')
        w.triangle((0, 0, 0), (s * .55, .17, .03), (s * .35, -.32, .14), .07, 'mane')
        w.triangle((s * .55, .17, .03), (s * 1.12, .02, .06), (s * .35, -.32, .14), .07, 'dark')
        for i in range(6):
            x = .37 + i * .14
            y = .12 - i * .025
            w.capsule((s * x, y, .055), (s * (x + .12), y - .31 - (i % 2) * .07, .17),
                      .065, .028, 'mane' if i % 2 else 'dark')
        m.joint(n, n, (s * .19, .57, .04), 'arm', -s, throws=False)
    m.hand = (0, .96, -.67)
    m.extra.update(hover=.35, bob=.045, waddle=0, flap_rate=2.4)
    return m


def steppe_rhino():
    m = BiomeModel('steppe_rhino', STEPPE, rows=40, rough=('sand',))
    b = m.part('body')
    b.ellipsoid((0, 1.15, .18), (.59, .57, 1.10), 'sand')
    for i in range(4):
        z = -.66 + i * .50
        b.ellipsoid((0, 1.50, z), (.61, .35, .32), 'bronze')
        for s in (-1, 1):
            b.box((s * .50 - .05, .96, z - .23), (s * .50 + .05, 1.45, z + .23), 'bronze')
            b.ellipsoid((s * .58, 1.28, z), (.045, .06, .06), 'sand')
    h = m.part('head')
    h.ellipsoid((0, .01, -.07), (.38, .35, .54), 'sand')
    h.box((-.31, -.23, -.64), (.31, .09, -.18), 'sand')
    h.capsule((0, .13, -.48), (0, .79, -.66), .18, .015, 'bone')
    h.capsule((0, .25, -.17), (0, .49, -.21), .105, .015, 'bone')
    h.ellipsoid((0, .21, .07), (.40, .20, .25), 'bronze')
    for s in (-1, 1):
        h.capsule((s * .25, .23, .18), (s * .37, .48, .14), .09, .025, 'sand')
        h.ellipsoid((s * .29, .07, -.33), (.05, .045, .05), 'dark')
    m.joint('head', 'head', (0, 1.19, -1.02), 'head')
    quadruped_legs(m, .43, .76, -.67, .91, .20, 'sand', 'bronze', plated=True)
    tail(m, (0, 1.17, 1.20), [(0, 0, 0), (0, -.25, .13), (0, -.45, .12)], .065, 'sand', 'mane')
    m.hand = (0, 1.44, -1.68)
    m.extra.update(waddle=.04)
    return m


def kopje_lizard():
    m = BiomeModel('kopje_lizard', STEPPE, rows=32, rough=('olive',))
    b = m.part('body')
    b.ellipsoid((0, .37, .15), (.28, .22, .59), 'olive')
    b.ellipsoid((0, .30, -.22), (.22, .15, .30), 'sand')
    for i in range(6):
        b.ellipsoid((0, .57, -.19 + i * .14), (.085, .055, .08), 'bronze')
    h = m.part('head')
    # A broad radial frill stands perpendicular to the body, behind the face.
    for i in range(12):
        a, b_angle = math.tau * i / 12, math.tau * (i + 1) / 12
        r = .47 if i % 2 else .43
        a_pt = (math.cos(a) * r, .03 + math.sin(a) * r, .10)
        b_pt = (math.cos(b_angle) * .47, .03 + math.sin(b_angle) * .47, .10)
        h.triangle((0, .03, .10), a_pt, b_pt, .065, 'frill')
        h.capsule((0, .03, .065), a_pt, .027, .015, 'gold')
    h.ellipsoid((0, .025, -.10), (.19, .19, .27), 'olive')
    h.ellipsoid((0, -.07, -.32), (.15, .095, .20), 'olive')
    h.box((-.13, -.11, -.49), (.13, -.07, -.28), 'dark')
    eyes(h, .135, .105, -.26, .038, 'glow_sun')
    m.joint('head', 'head', (0, .51, -.50), 'head')
    for i, z in enumerate((-.26, .50)):
        for s, side in ((-1, 'l'), (1, 'r')):
            n = f'leg_{side}_{i}'
            p = m.part(n)
            p.chain([(0, 0, 0), (s * .18, -.10, .05), (s * .23, -.25, -.02)], .075, .045, 'olive')
            p.box((s * .23 - .09, -.32, -.16), (s * .23 + .09, -.24, .03), 'sand')
            m.joint(n, n, (s * .21, .32, z), 'leg', -s * (1 if i else -1), amount=.5)
    tail(m, (0, .38, .64), [(0, 0, 0), (.09, -.03, .37), (.23, .0, .72),
                           (.36, .10, .93)], .14, 'olive')
    m.hand = (0, .5, -1.02)
    return m


def asharu():
    m = BiomeModel('asharu', STEPPE, rows=52)
    for phase in ('base', 'blazing', 'eclipsed'):
        suffix = '' if phase == 'base' else '_' + phase
        b = m.part('body' + suffix)
        b.ellipsoid((0, 2.65, .55), (1.12, 1.06, 2.65), 'gold')
        b.ellipsoid((0, 3.20, -1.48), (1.34, 1.50, 1.20), 'mane' if phase != 'eclipsed' else 'dark')
        for i in range(5):
            z = -1.50 + i * .70
            ring(b, (0, 2.74, z), 1.10, .11, 'bronze', axis='z', n=28)
        # Layered temple collar and a large clear pectoral with a sun symbol.
        b.ellipsoid((0, 2.68, -2.29), (.93, .83, .18), 'bronze')
        b.ellipsoid((0, 2.73, -2.46), (.62, .57, .09), 'gold')
        ring(b, (0, 2.74, -2.57), .38, .08,
             'glow_ember' if phase == 'eclipsed' else 'glow_sun', axis='z', n=20)
        b.ellipsoid((0, 2.74, -2.58), (.18, .18, .06), 'dark' if phase == 'eclipsed' else 'sand')
        for s in (-1, 1):
            for i in range(3):
                z = -.15 + i * .86
                b.ellipsoid((s * 1.02, 2.87, z), (.11, .24, .27), 'sand')
                if phase == 'blazing':
                    b.capsule((s * 1.11, 2.87, z - .16), (s * 1.11, 3.0, z + .16),
                              .065, .04, 'glow_sun')
                elif phase == 'eclipsed':
                    b.ellipsoid((s * 1.12, 2.86, z), (.09, .14, .17), 'dark')
        lion_head(m, 'head' + suffix, size=3.3, phase=phase, lord=True)
        j = m.part('jaw' + suffix)
        j.ellipsoid((0, -.09, -.16), (.58, .28, .47), 'sand')
        j.box((-.36, .03, -.49), (.36, .13, -.26), 'dark')
        for s in (-1, 1):
            j.capsule((s * .37, .05, -.39), (s * .37, .34, -.40), .085, .025, 'bone')
    m.joint('head', 'head', (0, 4.40, -2.24), 'head')
    m.joint('jaw', 'jaw', (0, -.59, -.92), 'jaw', parent_limb='head')
    quadruped_legs(m, .87, 2.17, -1.60, 2.29, .37, 'gold', 'sand')
    for n, spec in m.limbs.items():
        if spec['role'] == 'leg':
            p = m.parts[spec['part']]
            ring(p, (0, -1.57, 0), .34, .10, 'bronze', n=20)
            p.ellipsoid((0, -1.55, -.39), (.13, .16, .065), 'glow_sun')
    tail(m, (0, 2.92, 2.91), [(0, 0, 0), (.29, .03, .90), (.64, .55, 1.48),
                             (.69, 1.18, 1.58)], .17, 'gold', 'mane')
    m.hand = (0, 4.05, -3.85)
    # Like the workshop's large cats: a head, child jaw, four legs and tail.
    # Animal poses use the standard gait rather than humanoid cantor poses.
    m.extra.update(waddle=.055, glow_strength=1.15,
                   variants={p: {n: n + '_' + p for n in ('body', 'head', 'jaw')}
                             for p in ('blazing', 'eclipsed')})
    return m


BUILDERS = {f.__name__: f for f in (
    shard_golem, crystal_ram, shatter_bat, prism_drake, sundered_knight,
    kaldrith, mane_lion, hyena_raider, dust_vulture, steppe_rhino,
    kopje_lizard, asharu)}


def assembled(folder, phase=None):
    rig = json.loads((folder / 'rig.json').read_text())
    swaps = rig.get('variants', {}).get(phase, {})
    vox = {}
    entries = [('body', (0, 0, 0))]
    entries += [(s['part'], limb_origin(rig['limbs'], n)) for n, s in rig['limbs'].items()]
    for base, at in entries:
        n = swaps.get(base, base)
        frame = rig['parts'][n]['frame_min']
        for suffix in ('', '_glow'):
            path = folder / (n + suffix + '.vox')
            if path.exists():
                for p, color in read_vox(path).items():
                    vox[tuple(p[i] + frame[i] + at[i] for i in range(3))] = (color, bool(suffix))
    return vox


def sheet(names, output):
    entries = [(n, None) for n in names]
    for n in names:
        rig = json.loads((ROOT / 'creatures' / n / 'rig.json').read_text())
        entries.extend((n, p) for p in rig.get('variants', {}))
    width, height = 640, 336
    canvas = Image.new('RGB', (width * 2, height * math.ceil(len(entries) / 2)), '#151b22')
    font_path = str(ROOT / 'fonts' / 'BreeSerif.ttf')
    font = ImageFont.truetype(font_path, 24)
    small = ImageFont.truetype(font_path, 17)
    for i, (n, phase) in enumerate(entries):
        x, y = (i % 2) * width, (i // 2) * height
        d = ImageDraw.Draw(canvas)
        label = n + (' - ' + phase if phase else '')
        d.text((x + 14, y + 8), label, font=font, fill='#efe5ce')
        d.text((x + 14, y + 39), f'{HEIGHTS[n]:g} m', font=small, fill='#b4bcc9')
        vox = assembled(ROOT / 'creatures' / n, phase)
        for j, yaw in enumerate((32, 105)):
            canvas.paste(render(vox, 316, 265, yaw=yaw), (x + j * 320, y + 66))
    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', choices=None)
    parser.add_argument('--sheet', type=Path)
    args = parser.parse_args()
    names = args.names or list(BUILDERS)
    unknown = set(names) - BUILDERS.keys()
    if unknown:
        parser.error('Unknown creatures: ' + ', '.join(sorted(unknown)))
    # Validate all destinations before writing any model in the batch.
    for n in names:
        folder = ROOT / 'creatures' / n
        if folder.exists():
            path = folder / 'rig.json'
            if not path.exists() or json.loads(path.read_text()).get('art_source') != SOURCE:
                raise FileExistsError(f'Refusing unrelated output: {folder}')
    for n in names:
        m = BUILDERS[n]()
        m.save()
        print(f'{n}: {m.height:g} m, {m.vs:.5f} m voxels, {len(m.limbs)} limbs', flush=True)
    if args.sheet:
        sheet(names, args.sheet)
        print('Review sheet: ' + str(args.sheet), flush=True)


if __name__ == '__main__':
    main()
