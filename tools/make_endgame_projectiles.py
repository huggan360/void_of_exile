#!/usr/bin/env python3
"""Create-only endgame shots, facing -Z, using the shared exposed-face x8 writer.

    python3 tools/make_endgame_projectiles.py --sheet tmp_review/endgame/projectiles.png
    python3 tools/make_endgame_projectiles.py --preview-only --sheet /tmp/shots.png

Each shot has an independent palette. Existing folders and manifest records are
never replaced. Preview-only renders the exact coarse masters without exports.
"""
import argparse
import json
import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import redesign_pixel_bosses as a

R = Path(__file__).resolve().parents[1]
MANIFEST = R / 'creatures/boss_projectiles/manifest.json'


def pal(base, light, shade, dark, glow_eye, glow_core, bone):
    return dict(base=base, light=light, shade=shade, dark=dark, belly=light,
                bone=bone, wing=base, accent=light, glow_eye=glow_eye,
                glow_core=glow_core)


PALETTES = {
    'ember_arrow': pal((32,28,39),(92,69,70),(19,19,28),(10,12,20),(255,233,153),(255,112,31),(154,92,49)),
    'ember_spark': pal((147,47,28),(225,101,34),(66,29,35),(20,18,27),(255,240,157),(255,147,39),(202,79,31)),
    'crown_flame': pal((91,36,95),(154,68,131),(47,25,60),(20,15,31),(255,229,153),(255,124,37),(183,74,59)),
    'wine_glob': pal((63,19,42),(114,36,64),(31,17,31),(15,13,23),(255,145,139),(225,42,71),(139,38,63)),
    'goblet_spin': pal((142,157,179),(227,237,239),(74,87,113),(31,31,47),(255,178,166),(220,52,87),(190,164,104)),
    'bottle_shard': pal((27,72,54),(67,137,91),(19,42,39),(10,23,26),(255,162,147),(229,52,67),(131,47,55)),
    'black_rose': pal((54,23,42),(105,40,60),(30,18,31),(13,13,22),(255,151,153),(214,38,75),(42,78,56)),
    'cork_pop': pal((166,107,55),(228,177,105),(103,63,37),(45,29,29),(255,244,176),(255,201,94),(193,141,77)),
    'mallet_wave': pal((135,85,40),(225,174,82),(82,51,34),(36,25,28),(255,234,152),(231,175,69),(167,117,58)),
    'quill_bolt': pal((104,52,147),(185,119,222),(55,31,87),(23,20,43),(236,213,255),(171,100,244),(205,183,229)),
    'decree_glyph': pal((32,115,122),(118,215,199),(23,65,81),(15,26,43),(204,255,236),(55,232,205),(72,151,156)),
    'rift_bolt': pal((87,40,136),(163,91,220),(44,26,79),(17,19,36),(203,255,244),(53,226,210),(122,65,187)),
    'gold_coin': pal((198,139,42),(255,220,111),(115,72,29),(46,32,27),(255,250,196),(255,192,61),(225,171,69)),
    'silver_coin': pal((144,161,183),(230,242,249),(75,90,117),(29,35,52),(235,255,255),(147,224,255),(184,200,216)),
    'gem_shard': pal((164,32,57),(240,94,108),(88,24,48),(34,17,34),(255,213,205),(255,65,92),(203,51,77)),
    'dawn_orb': pal((224,199,125),(255,246,208),(141,105,46),(53,42,33),(255,255,247),(255,227,135),(245,211,112)),
    'dusk_lance': pal((39,29,64),(106,69,146),(24,22,44),(11,14,27),(222,191,255),(153,83,238),(81,51,116)),
    'halo_ring': pal((201,149,48),(255,222,117),(123,83,32),(45,34,28),(255,253,213),(255,210,91),(237,183,70)),
    'star_mace': pal((114,134,155),(211,227,230),(58,75,99),(24,30,44),(255,226,155),(221,151,62),(157,101,50)),
    'falcon_feather': pal((99,123,148),(211,230,237),(49,66,92),(20,28,45),(222,251,255),(127,213,238),(166,111,59)),
    'banner_spear': pal((141,31,49),(213,66,66),(74,26,41),(25,23,35),(255,240,185),(237,179,75),(189,153,83)),
    'exalted_blade': pal((221,187,96),(255,247,213),(131,94,40),(40,35,39),(255,255,250),(255,223,126),(242,214,145)),
    'offer_star_red': pal((168,40,60),(247,107,113),(83,28,49),(28,20,35),(255,230,210),(255,71,89),(215,72,86)),
    'offer_star_blue': pal((45,96,183),(119,182,247),(29,48,101),(17,24,47),(224,247,255),(82,175,255),(75,134,222)),
    'offer_star_green': pal((37,137,90),(124,223,154),(26,70,58),(16,29,35),(230,255,216),(69,246,133),(61,185,119)),
    'offer_star_grey': pal((130,140,159),(212,223,233),(64,74,96),(25,29,44),(255,255,249),(200,225,241),(164,177,192)),
    'offer_star_violet': pal((123,57,173),(203,130,238),(61,32,101),(24,21,43),(250,224,255),(190,98,255),(162,84,211)),
    'offer_lance': pal((205,161,67),(255,242,192),(116,78,35),(35,31,38),(255,255,249),(255,218,112),(236,194,99)),
    'splendor_bomb': pal((38,36,53),(75,68,87),(23,25,39),(12,16,29),(255,247,190),(242,183,65),(151,107,44)),
    'heaven_spark': pal((116,181,222),(222,246,255),(49,89,137),(19,32,58),(255,255,255),(160,225,255),(185,219,239)),
}
for name, palette in PALETTES.items():
    a.PAL['endgame_' + name] = palette


def plate(v, points, bottom, top, color):
    """Shared pixel polygon transposed into the XZ ground plane."""
    flat = {}
    a.polygon(flat, points, bottom, top, color)
    v.update({(x, y, z): c for (x, z, y), c in flat.items()})


def path(v, points, color, width=1):
    for p, q in zip(points, points[1:]):
        a.line(v, p, q, color, width)


def ring(v, radius, y, color, inner):
    for x in range(-math.ceil(radius), math.ceil(radius)):
        for z in range(-math.ceil(radius), math.ceil(radius)):
            if inner ** 2 <= (x + .5) ** 2 + (z + .5) ** 2 <= radius ** 2:
                v[x, y, z] = color


def core(v, at=(0, 2, 0), radius=1.7):
    a.ell(v, at, (radius, 1, radius), 'glow_core')
    v[math.floor(at[0]), round(at[1]), math.floor(at[2])] = 'glow_eye'


def ember_arrow():
    v = {}
    a.box(v, (-1,-1,-7), (1,1,8), 'base')
    plate(v, [(0,-11),(-4,-4),(-1,-5),(1,-5),(4,-4)], -1, 1, 'shade')
    plate(v, [(0,-11),(-2,-6),(0,-7),(2,-6)], 1, 2, 'glow_core')
    a.line(v, (0,2,-10), (0,2,-6), 'glow_eye')
    for s in (-1,1):
        plate(v, [(s,4),(s*4,7),(s*4,10),(s,8)], 0, 1, 'light')
    a.line(v, (0,1,-4), (0,1,5), 'light')
    return v


def ember_spark():
    v = {}
    a.ell(v, (0,0,0), (2.8,2.8,3), 'shade')
    a.ell(v, (0,1,-.5), (2.4,2,2.5), 'glow_core')
    core(v, (-1,2,-1), 1.3)
    path(v, [(1,0,2),(2,1,4),(1,2,5)], 'base')
    v[1,2,4] = 'glow_core'
    return v


def crown_flame():
    v = {}
    plate(v, [(-5,4),(-6,-4),(-3,-1),(0,-7),(3,-1),(6,-4),(5,4)], -1, 1, 'base')
    plate(v, [(-4,3),(-5,-3),(-2,0),(0,-6),(2,0),(5,-3),(4,3)], 1, 2, 'glow_core')
    a.box(v, (-4,2,2), (4,3,4), 'light')
    for x,z in [(-4,-2),(0,-5),(4,-2)]:
        a.line(v, (x,2,z), (x,3,z-1), 'glow_eye')
    core(v, (0,3,0), 1.5)
    return v


def wine_glob():
    v = {}
    a.ell(v, (0,0,-1), (4,2.8,4.2), 'base')
    for c,r in [((-3,-1,2),(2,1.5,2)),((2,0,3),(2.2,2,2.5)),((1,0,5),(1,1,2))]:
        a.ell(v, c, r, 'shade')
    a.ell(v, (-1,2,-2), (2.2,1,2.2), 'light')
    core(v, (0,2,-1), 1.8)
    return v


def goblet_spin():
    v = {}
    # A goblet tumbling on its side, open bowl toward -Z, stem trailing +Z.
    plate(v, [(-5,-6),(5,-6),(4,-2),(2,0),(-2,0),(-4,-2)], -1, 2, 'base')
    plate(v, [(-4,-5),(4,-5),(3,-2),(1,-1),(-1,-1),(-3,-2)], 2, 3, 'shade')
    a.line(v, (-4,3,-6), (4,3,-6), 'light')
    path(v, [(-4,2,-5),(-3,2,-2),(0,2,0),(3,2,-2),(4,2,-5)], 'light')
    core(v, (0,3,-3), 2)
    a.box(v, (-1,0,0), (1,2,6), 'base')
    a.line(v, (0,2,0), (0,2,5), 'light')
    plate(v, [(-4,5),(4,5),(4,7),(-4,7)], 0, 2, 'base')
    a.line(v, (-3,2,5), (3,2,5), 'light')
    return v


def bottle_shard():
    v = {}
    points = [(1,-9),(-4,-2),(-3,5),(0,3),(2,6),(4,-1)]
    plate(v, points, -1, 1, 'shade')
    plate(v, [(1,-8),(-3,-1),(-2,3),(0,1),(2,4),(3,-1)], 1, 2, 'base')
    path(v, [(1,1,-9),(-4,1,-2),(-3,1,5)], 'glow_core')
    path(v, [(1,1,-9),(4,1,-1),(2,1,6)], 'glow_core')
    a.line(v, (0,2,-5), (-2,2,-1), 'light')
    v[1,2,-7] = 'glow_eye'
    return v


def black_rose():
    v = {}
    a.ell(v, (0,0,0), (4.5,1.8,4.5), 'shade')
    for i in range(5):
        t = math.tau * i / 5 - math.pi/2
        a.ell(v, (math.cos(t)*2.5,1,math.sin(t)*2.5), (2.6,1.7,2.6), 'base')
    # Angular curling petal edges, with a lit spiral rather than an orb face.
    path(v, [(-3,2,-2),(0,2,-4),(3,2,-2),(3,2,1),(1,2,3),(-2,2,2),(-3,2,0)], 'light')
    path(v, [(-2,3,-1),(0,3,-2),(2,3,0),(0,3,1),(-1,3,0),(0,3,0)], 'glow_core')
    v[0,3,0] = 'glow_eye'
    for s in (-1,1):
        plate(v, [(s*2,3),(s*6,3),(s*4,6),(s,4)], -1, 0, 'bone')
    return v


def cork_pop():
    v = {}
    a.ell(v, (0,0,0), (2.7,2.5,4), 'base')
    a.ell(v, (0,0,-3), (3.6,3.1,1.5), 'light')
    a.ell(v, (0,0,-4), (2.6,2.2,.8), 'base')
    for x,y,z in [(-1,2,0),(1,2,2),(-2,1,2),(1,2,-3)]:
        v[x,y,z] = 'shade'
    a.line(v, (0,3,-3), (1,3,-3), 'glow_core')
    # Two short comic speed marks on the tail side.
    for s in (-1,1):
        path(v, [(s*2,0,3),(s*4,0,5),(s*5,0,5)], 'bone')
    return v


def mallet_wave():
    v = {}
    for x in range(-8,9):
        front = -4 + round(5 * (abs(x)/8) ** 2)
        a.box(v, (x,-1,front), (x+1,1,front+3), 'base')
        v[x,1,front] = 'glow_core'
        v[x,1,front+1] = 'light'
        if abs(x) < 6:
            v[x,0,front+3] = 'shade'
    for x in (-4,0,4):
        z = -4 + round(5 * (abs(x)/8) ** 2)
        v[x,1,z] = 'glow_eye'
    return v


def quill_bolt():
    v = {}
    plate(v, [(0,-9),(-3,-6),(-4,-2),(-3,2),(-1,4),(1,5),(4,0),(3,-5)], 0, 1, 'base')
    plate(v, [(0,-8),(-2,-5),(-3,-1),(-1,2),(0,3),(0,-4)], 1, 2, 'light')
    for s in (-1,1):
        for z in (-5,-2,1):
            a.line(v, (0,2,z+2), (s*3,1,z), 'shade')
    a.line(v, (0,2,-7), (0,2,8), 'bone')
    a.line(v, (0,3,-5), (0,3,2), 'glow_core')
    plate(v, [(-1,7),(1,7),(0,11)], 0, 2, 'bone')
    v[0,3,-6] = 'glow_eye'
    return {(x,y,-z):c for (x,y,z),c in v.items()}


def decree_glyph():
    v = {}
    # An original open, letter-like decree: spine, fork and two crossbars.
    strokes = [[(-3,0,5),(-3,0,-5),(0,0,-7),(3,0,-5),(3,0,-2),(-3,0,0)],
               [(-5,0,3),(2,0,3)], [(0,0,0),(4,0,6)]]
    for stroke in strokes:
        path(v, stroke, 'shade', 2)
        path(v, [(x,y+2,z) for x,y,z in stroke], 'glow_core')
    for x,z in [(-3,-5),(3,-5),(-3,3),(3,5)]:
        v[x,2,z] = 'glow_eye'
    return v


def rift_bolt():
    v = {}
    for y in (-1,0,1):
        ring(v, 5.6, y, 'shade' if y < 1 else 'base', 3.5)
    ring(v, 5.5, 2, 'light', 4.4)
    core(v, (0,0,0), 2.1)
    a.ell(v, (0,0,0), (1.3,2,1.3), 'glow_core')
    v[0,2,0] = 'glow_eye'
    for s in (-1,1):
        a.line(v, (s*4,1,2), (s*3,1,5), 'bone')
    return v


def coin():
    v = {}
    a.ell(v, (0,0,0), (4.8,1.3,5.2), 'shade')
    a.ell(v, (0,1,0), (4.7,1,5.1), 'base')
    ring(v, 4.7, 2, 'light', 3.5)
    # A raised royal diamond and split crown mark on the broad coin face.
    path(v, [(0,2,-3),(-2,2,0),(0,2,3),(2,2,0),(0,2,-3)], 'bone')
    path(v, [(-2,2,-2),(0,2,-1),(2,2,-2)], 'glow_core')
    v[0,2,0] = 'glow_eye'
    return v


def gold_coin():
    return coin()


def silver_coin():
    return coin()


def gem_shard():
    v = {}
    outline = [(0,-7),(-4,-2),(-3,3),(0,6),(4,1),(3,-4)]
    plate(v, outline, -1, 1, 'shade')
    plate(v, [(0,-7),(-4,-2),(-1,1),(1,-1)], 1, 2, 'light')
    plate(v, [(0,-7),(3,-4),(4,1),(1,-1)], 1, 2, 'base')
    plate(v, [(-1,1),(1,-1),(4,1),(0,6),(-3,3)], 1, 2, 'base')
    path(v, [(0,2,-6),(1,2,-1),(0,2,5)], 'glow_core')
    a.line(v, (-3,2,-2), (1,2,-1), 'bone')
    v[0,2,-2] = 'glow_eye'
    return v


def dawn_orb():
    v = {}
    for i in range(8):
        t = math.tau*i/8
        p = (round(3*math.cos(t)),0,round(3*math.sin(t)))
        q = (round(6*math.cos(t)),0,round(6*math.sin(t)))
        a.line(v, p, q, 'base')
        v[q] = 'glow_core'
    a.ell(v, (0,0,0), (3.3,3.3,3.3), 'light')
    a.ell(v, (0,1,-.5), (2.7,2.7,2.7), 'glow_eye')
    return v


def dusk_lance():
    v = {}
    plate(v, [(0,-12),(-3,-3),(-1,1),(-2,6),(0,4),(2,6),(1,1),(3,-3)], -1, 1, 'shade')
    plate(v, [(0,-11),(-2,-3),(0,3),(1,-3)], 1, 2, 'base')
    path(v, [(0,2,-10),(0,2,-5),(-1,2,-2),(0,2,2)], 'glow_core')
    v[0,2,-9] = 'glow_eye'
    a.line(v, (0,0,2), (0,0,10), 'bone')
    return v


def halo_ring():
    v = {}
    ring(v, 6, 0, 'base', 4.8)
    ring(v, 6, 1, 'light', 4.8)
    for x,y,z in list(v):
        if y == 1 and z < -3:
            v[x,y,z] = 'glow_core'
    v[-2,1,-6] = 'glow_eye'
    return v


def star_mace():
    v = {}
    # Eight steel flanges with a warm bronze hub, no ambiguous round orb shell.
    for i in range(8):
        t = math.tau*i/8 - math.pi/2
        dx,dz = math.cos(t),math.sin(t)
        points = [(round(dx*2-dz*1.5),round(dz*2+dx*1.5)),
                  (round(dx*7),round(dz*7)),
                  (round(dx*2+dz*1.5),round(dz*2-dx*1.5))]
        plate(v, points, -1, 2, 'base')
        a.line(v, (round(dx*2),2,round(dz*2)), (round(dx*6),2,round(dz*6)), 'light')
    a.ell(v, (0,0,0), (3.3,2.5,3.3), 'bone')
    core(v, (0,2,0), 1.8)
    return v


def falcon_feather():
    v = {}
    plate(v, [(0,-9),(-3,-6),(-4,-2),(-3,2),(-1,4),(0,8),(2,4),(4,0),(3,-5)], -1, 1, 'shade')
    for z in (-5,-2,1):
        for s in (-1,1):
            plate(v, [(0,z-2),(s*3,z-1),(s*3,z+1),(0,z+3)], 1, 2, 'base')
            a.line(v, (0,2,z+2), (s*3,2,z), 'light')
    a.line(v, (0,2,-8), (0,2,8), 'bone')
    a.line(v, (0,3,-6), (0,3,-1), 'glow_core')
    v[0,3,-7] = 'glow_eye'
    return v


def banner_spear():
    v = {}
    a.box(v, (-1,-1,-6), (1,1,10), 'shade')
    a.line(v, (0,1,-6), (0,1,10), 'bone')
    plate(v, [(0,-12),(-3,-6),(0,-7),(3,-6)], 0, 2, 'light')
    a.line(v, (0,2,-11), (0,2,-7), 'glow_eye')
    plate(v, [(1,-4),(6,-3),(5,1),(6,5),(1,3)], 0, 1, 'base')
    a.line(v, (2,1,-3), (2,1,3), 'bone')
    path(v, [(3,1,-2),(4,1,0),(3,1,2)], 'glow_core')
    return v


def exalted_blade():
    v = {}
    # A 29-cell span and 8-cell depth keep the sword swing conspicuously wide.
    for x in range(-14,15):
        front = -4 + round(6*(abs(x)/14)**2)
        thickness = 1 if abs(x) > 11 else 3
        a.box(v, (x,-1,front), (x+1,1,front+thickness), 'base')
        v[x,1,front] = 'glow_eye'
        if thickness > 1:
            v[x,1,front+1] = 'light'
            v[x,1,front+2] = 'glow_core'
    return v


def offer_star():
    v = {}
    points = []
    for i in range(10):
        t = -math.pi/2 + i*math.pi/5
        r = 7 if i % 2 == 0 else 3.1
        points.append((round(math.cos(t)*r),round(math.sin(t)*r)))
    plate(v, points, -1, 1, 'shade')
    plate(v, points, 1, 2, 'base')
    for i in range(5):
        t = -math.pi/2 + i*math.tau/5
        a.line(v, (0,2,0), (round(math.cos(t)*5),2,round(math.sin(t)*5)), 'light')
    core(v, (0,2,0), 2.1)
    return v


def offer_lance():
    v = {}
    plate(v, [(0,-15),(-3,-5),(-2,0),(0,4),(2,0),(3,-5)], -1, 1, 'base')
    plate(v, [(0,-14),(-2,-5),(0,2),(1,-5)], 1, 2, 'light')
    a.line(v, (0,2,-13), (0,2,4), 'glow_eye')
    a.line(v, (0,0,3), (0,0,14), 'bone')
    a.line(v, (0,1,4), (0,1,12), 'glow_core')
    for s in (-1,1):
        path(v, [(0,0,3),(s*4,0,5),(s*3,0,2)], 'base')
    return v


def splendor_bomb():
    v = {}
    a.ell(v, (0,0,0), (5,4.5,5), 'base')
    footprint = set(v)
    # Project cracks onto the shell itself to avoid hovering lines or panels.
    for stroke in [[(-3,-3),(-1,-2),(0,0),(-1,2),(1,4)],
                   [(-4,1),(-1,0),(0,0),(2,-1),(3,-3)],
                   [(0,0),(2,1),(4,1)]]:
        flat = {}
        path(flat, [(x,0,z) for x,z in stroke], 'glow_core')
        for x,_,z in flat:
            column = [y for px,y,pz in footprint if px == x and pz == z]
            if column:
                v[x,max(column),z] = 'glow_core'
    core_y = max(y for x,y,z in v if x == 0 and z == 0)
    v[0,core_y,0] = 'glow_eye'
    a.box(v, (-1,4,-1), (1,6,1), 'bone')
    v[0,5,-1] = 'glow_core'
    return v


def heaven_spark():
    v = {}
    # Explicit pixel tips preserve the four-point sparkle at this small size.
    for x in range(-4,5):
        for z in range(-5,6):
            if abs(x)+abs(z) <= 3 or x == 0 or z == 0:
                v[x,0,z] = 'base'
                v[x,1,z] = 'light' if abs(x)+abs(z) > 1 else 'glow_eye'
    a.line(v, (0,1,-3), (0,1,3), 'glow_eye')
    a.line(v, (-2,1,0), (2,1,0), 'glow_core')
    v[0,2,0] = 'glow_eye'
    return v


SHOTS = [
    ('ember_arrow', .009), ('ember_spark', .009), ('crown_flame', .010),
    ('wine_glob', .011), ('goblet_spin', .010), ('bottle_shard', .010),
    ('black_rose', .010), ('cork_pop', .010), ('mallet_wave', .011),
    ('quill_bolt', .009), ('decree_glyph', .011), ('rift_bolt', .011),
    ('gold_coin', .011), ('silver_coin', .011), ('gem_shard', .010),
    ('dawn_orb', .010), ('dusk_lance', .009), ('halo_ring', .011),
    ('star_mace', .011), ('falcon_feather', .009), ('banner_spear', .009),
    ('exalted_blade', .014),
    ('offer_star_red', .011), ('offer_star_blue', .011),
    ('offer_star_green', .011), ('offer_star_grey', .011),
    ('offer_star_violet', .011), ('offer_lance', .009),
    ('splendor_bomb', .012), ('heaven_spark', .009),
]


def models():
    result = []
    for name, unit in SHOTS:
        v = offer_star() if name.startswith('offer_star_') else globals()[name]()
        assert v and all(c in PALETTES[name] for c in v.values()), name
        _, size = a.bounds(v)
        assert all(s <= 32 for s in size), (name, size)
        assert all(-16 <= q < 16 for p in v for q in p), name
        assert any(c.startswith('glow') for c in v.values()), name
        result.append((name, unit, v))
    return result


def sheet(shots, out):
    from PIL import Image, ImageDraw, ImageFont
    from preview_voxel_batch import render

    font = ImageFont.truetype(str(R / 'fonts/BreeSerif.ttf'), 21)
    small = ImageFont.truetype(str(R / 'fonts/BreeSerif.ttf'), 17)
    cols, cw, ch = 5, 440, 310
    im = Image.new('RGB', (cols*cw, math.ceil(len(shots)/cols)*ch+64), '#151b25')
    draw = ImageDraw.Draw(im)
    draw.text((20,12), 'Void of Exile - Endgame projectiles', font=font, fill='#fff0d1', stroke_width=1)
    draw.text((1180,16), 'Rendered view / top view     Forward is up (-Z)', font=small, fill='#b7cbd5')
    for i,(name,unit,v) in enumerate(shots):
        x,y = i%cols*cw, i//cols*ch+64
        palette = PALETTES[name]
        vox = {p:(palette[c],c.startswith('glow')) for p,c in v.items()}
        im.paste(render(vox,260,230,yaw=25), (x,y+29))
        # Exact top view of the same coarse master, with nearest-neighbor cells.
        top = Image.new('RGB', (32,32), '#202832')
        highest = {}
        for (px,py,pz),c in v.items():
            if py >= highest.get((px,pz), -100):
                highest[px,pz] = py
                rgb = palette[c]
                top.putpixel((px+16,pz+16), tuple(min(255,round(n*1.08)) for n in rgb))
        im.paste(top.resize((160,160),Image.Resampling.NEAREST), (x+267,y+64))
        draw.text((x+12,y+3), name, font=font, fill='#f5e8d1')
        _, size = a.bounds(v)
        dims = [s*8*unit for s in size]
        label = f'{dims[0]:.3f} x {dims[1]:.3f} x {dims[2]:.3f} m (W H L)'
        draw.text((x+12,y+266), label, font=small, fill='#b7cbd5')
        draw.line((x+8,y+ch-7,x+cw-8,y+ch-7), fill='#35414e')
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out)
    print('Preview:', out)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sheet', type=Path)
    parser.add_argument('--preview-only', action='store_true')
    args = parser.parse_args()
    if args.preview_only and args.sheet is None:
        parser.error('--preview-only requires --sheet')
    shots = models()
    if not args.preview_only:
        original = MANIFEST.read_text()
        manifest = json.loads(original)
        ids = {p['id'] for p in manifest}
        existing = [name for name,_ in SHOTS if name in ids or
                    (R / 'creatures/boss_projectiles' / name).exists()]
        if existing:
            raise SystemExit('Create-only generator refuses existing outputs: ' + ', '.join(existing))
        start = len(a.PROJECTILES)
        for name,unit,v in shots:
            a.projectile(name, 'endgame_' + name, v, unit)
        additions = a.PROJECTILES[start:]
        assert [p['id'] for p in additions] == [n for n,_ in SHOTS]
        # Append new objects while preserving every byte of the old records.
        assert MANIFEST.read_text() == original, 'Manifest changed during export'
        closing = original.rfind(']')
        assert closing >= 0 and not original[closing+1:].strip()
        prefix = original[:closing].rstrip()
        records = ',\n'.join('  ' + json.dumps(p,indent=2).replace('\n','\n  ') for p in additions)
        MANIFEST.write_text(prefix + (',\n' if manifest else '\n') + records + '\n]\n')
        print('Wrote', ', '.join(p['id'] for p in additions))
    if args.sheet:
        sheet(shots, args.sheet)


if __name__ == '__main__':
    main()
