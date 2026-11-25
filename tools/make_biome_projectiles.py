#!/usr/bin/env python3
"""Create-only outer Surface biome shots, facing -Z, with the shared x8 writer.

    python3 tools/make_biome_projectiles.py --sheet tmp_review/biomes/projectiles.png
    python3 tools/make_biome_projectiles.py --preview-only --sheet /tmp/biome_shots.png

Every shot owns its palette. Existing folders and manifest records are never
replaced, except the unregistered legacy moon_shard with the explicit migration
flag (its folder is backed up first). Previews render the exact coarse masters with the shared renderer.
"""
import argparse
import json
import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import redesign_pixel_bosses as a
from make_endgame_projectiles import pal, plate, path, ring, core

R = Path(__file__).resolve().parents[1]
MANIFEST = R / 'creatures/boss_projectiles/manifest.json'


PALETTES = {
    'moon_shard': pal((151,192,225),(222,241,255),(80,111,162),(31,39,75),(249,253,255),(179,224,255),(206,184,110)),
    'wisp_flame': pal((45,95,191),(124,190,249),(36,48,110),(20,24,59),(237,252,255),(79,178,255),(104,129,203)),
    'rune_bolt': pal((62,96,164),(153,206,244),(32,46,95),(19,23,52),(232,247,255),(106,191,255),(199,179,111)),
    'howl_wave': pal((155,174,203),(227,236,246),(82,99,139),(31,37,65),(251,254,255),(192,220,250),(116,139,183)),
    'ember_leaf': pal((194,53,28),(248,133,41),(116,36,31),(52,24,29),(255,232,139),(255,165,50),(164,101,45)),
    'acorn': pal((166,103,48),(221,165,88),(99,58,33),(45,30,27),(255,233,167),(237,190,104),(114,77,43)),
    'pumpkin_bomb': pal((218,91,24),(255,165,39),(137,51,26),(46,29,30),(255,250,177),(255,201,49),(93,102,48)),
    'wicker_spark': pal((146,58,29),(229,111,37),(76,35,31),(29,22,28),(255,246,173),(255,170,48),(181,117,55)),
    'scythe_arc': pal((214,87,27),(255,175,62),(124,44,31),(43,26,33),(255,245,172),(255,196,83),(174,99,41)),
    'crystal_shard': pal((121,64,181),(200,148,239),(66,39,112),(27,24,54),(245,224,255),(173,116,255),(114,173,229)),
    'ice_prism': pal((91,174,212),(194,239,251),(45,96,147),(23,42,75),(245,255,255),(133,225,255),(155,183,228)),
    'slate_chunk': pal((55,59,76),(103,111,134),(32,37,52),(18,23,36),(203,194,248),(132,117,198),(77,79,103)),
    'crown_shard': pal((186,137,52),(250,213,111),(103,72,40),(38,30,46),(249,222,255),(176,110,242),(100,55,152)),
    'lion_fang': pal((203,155,66),(255,229,146),(128,91,40),(49,38,30),(255,251,207),(242,195,94),(177,115,44)),
    'bone_club': pal((207,191,151),(249,239,203),(136,118,85),(56,47,37),(255,251,224),(229,209,161),(163,137,94)),
    'sun_disc': pal((209,152,39),(255,221,104),(128,83,27),(51,38,28),(255,255,213),(255,202,62),(239,178,67)),
    'dust_feather': pal((62,50,44),(111,90,66),(36,31,32),(18,20,27),(237,215,162),(184,149,93),(151,119,77)),
    'marble_shard': pal((223,219,207),(255,252,237),(160,157,155),(68,61,76),(255,248,198),(225,182,88),(181,144,66)),
    'violet_candle': pal((112,54,160),(195,130,226),(61,33,100),(28,22,49),(255,224,255),(185,98,248),(223,213,187)),
    'sand_wisp': pal((204,188,152),(248,234,197),(143,128,105),(60,52,54),(255,253,225),(233,215,169),(176,155,115)),
    'mosaic_tile': pal((49,99,158),(125,183,217),(28,55,100),(22,27,49),(255,245,188),(238,192,86),(193,148,61)),
}
for name, palette in PALETTES.items():
    a.PAL['biome_' + name] = palette


def crescent(span, depth):
    """Leading edge bows toward -Z, tapering into two trailing tips."""
    v = {}
    for x in range(-span, span+1):
        front = -5 + round(depth*(abs(x)/span)**2)
        thickness = 1 if abs(x) >= span-2 else 3
        a.box(v, (x,-1,front), (x+1,1,front+thickness), 'shade')
        v[x,1,front] = 'glow_core'
        if thickness > 1:
            v[x,1,front+1] = 'light'
            v[x,1,front+2] = 'base'
        if abs(x) < span-3 and x % 4 == 0:
            v[x,1,front] = 'glow_eye'
    return v


def moon_shard():
    v = crescent(6, 8)
    path(v, [(-2,2,-4),(0,2,-5),(2,2,-4)], 'glow_eye')
    return v


def flame():
    v = {}
    plate(v, [(0,-9),(-2,-5),(-2,-2),(-5,-4),(-4,2),(-2,5),
              (1,6),(4,3),(5,-1),(2,1),(2,-4)], -1, 1, 'shade')
    plate(v, [(0,-8),(-1,-3),(-3,-2),(-3,2),(0,5),(3,2),(2,-1),(1,0)], 1, 2, 'base')
    plate(v, [(0,-5),(-1,-1),(-2,1),(0,4),(2,1),(1,-1)], 2, 3, 'glow_core')
    path(v, [(0,3,-3),(-1,3,0),(0,3,2)], 'glow_eye')
    return v


def wisp_flame():
    v = flame()
    path(v, [(1,0,5),(3,1,7),(2,1,9)], 'light')
    v[-3,1,7] = 'glow_core'
    return v


def rune_bolt():
    v = {}
    # Open, invented forked glyph with a forward chevron and a split tail.
    strokes = [[(0,0,-8),(-4,0,-4),(0,0,0),(4,0,-4),(0,0,-8)],
               [(0,0,-6),(0,0,7)], [(-4,0,1),(4,0,1)],
               [(-3,0,7),(0,0,4),(3,0,7)]]
    for stroke in strokes:
        path(v, stroke, 'shade', 2)
        path(v, [(x,y+2,z) for x,y,z in stroke], 'glow_core')
    a.line(v, (0,2,-7), (0,2,-3), 'glow_eye')
    for x in (-4,4):
        v[x,2,1] = 'bone'
    return v


def howl_wave():
    return crescent(13, 7)


def ember_leaf():
    v = {}
    # Five jagged maple lobes, a narrow stalk, and branching gold veins.
    points = [(0,-10),(-2,-5),(-4,-7),(-4,-3),(-8,-5),(-7,-1),
              (-9,0),(-4,3),(-5,5),(-1,4),(0,6),(1,4),(5,5),
              (4,3),(9,0),(7,-1),(8,-5),(4,-3),(4,-7),(2,-5)]
    plate(v, points, -1, 0, 'shade')
    plate(v, points, 0, 1, 'base')
    plate(v, [(0,-9),(0,3),(4,3),(3,1),(7,-1),(3,-1),(3,-5),(1,-4)], 1, 2, 'light')
    a.line(v, (0,1,-8), (0,1,9), 'bone')
    for side in (-1,1):
        path(v, [(0,2,3),(side*2,2,-1),(side*4,2,-4)], 'glow_core')
        a.line(v, (side*2,2,1), (side*6,2,0), 'glow_core')
    v[0,2,-6] = 'glow_eye'
    return v


def acorn():
    v = {}
    a.ell(v, (0,0,-1), (3.5,2.8,4.8), 'base')
    plate(v, [(-2,-4),(0,-7),(2,-4)], -1, 1, 'base')
    a.ell(v, (-1,1,-2), (1.8,1.4,3), 'light')
    a.ell(v, (0,0,3), (4.3,3.2,2.4), 'bone')
    for x,y,z in list(v):
        if z >= 2 and y >= 1 and (x+z) % 3 == 0:
            v[x,y,z] = 'shade'
    path(v, [(0,0,4),(0,1,6),(1,1,7)], 'bone', 2)
    a.line(v, (-1,2,-4), (-1,2,-2), 'glow_core')
    v[-1,2,-4] = 'glow_eye'
    return v


def pumpkin_bomb():
    v = {}
    a.ell(v, (0,0,0), (4.7,3.8,4.3), 'shade')
    for x in (-2,0,2):
        a.ell(v, (x,0,-.4), (2,3.8,3.9), 'base' if x else 'light')
    # Carved face on the upper forward slope, visible from the game camera.
    for x in (-2,2):
        a.line(v, (x,2,-3), (x,1,-4), 'dark')
        v[x,2,-3] = 'glow_eye'
    path(v, [(-2,0,-4),(-1,-1,-4),(1,-1,-4),(2,0,-4)], 'glow_core')
    a.box(v, (-1,3,0), (1,5,2), 'bone')
    path(v, [(0,4,1),(1,5,3),(1,5,5)], 'bone')
    core(v, (1,5,5), 1.2)
    return v


def wicker_spark():
    v = flame()
    # Charred lattice fragments crossing the glowing ember body.
    for side in (-1,1):
        path(v, [(side*3,1,3),(side,2,1),(side*2,2,-1)], 'bone')
    path(v, [(-2,2,3),(0,3,2),(2,2,3)], 'shade')
    v[0,3,1] = 'glow_eye'
    v[-2,0,8] = 'glow_core'
    v[3,1,7] = 'glow_core'
    return v


def scythe_arc():
    v = crescent(14, 8)
    for x in (-8,-4,0,4,8):
        z = -5 + round(8*(abs(x)/14)**2)
        path(v, [(x,0,z+3),(x+1,0,z+5),(x+2,0,z+6)], 'base')
    return v


def crystal_shard():
    v = {}
    plate(v, [(0,-10),(-4,-2),(-3,4),(1,7),(4,1),(3,-4)], -2, 1, 'shade')
    plate(v, [(0,-10),(-4,-2),(-1,1),(1,-2)], 1, 3, 'light')
    plate(v, [(0,-10),(3,-4),(4,1),(1,-2)], 1, 2, 'base')
    plate(v, [(-1,1),(1,-2),(4,1),(1,7),(-3,4)], 1, 2, 'base')
    path(v, [(0,3,-8),(1,3,-2),(-1,2,1),(1,2,6)], 'glow_core')
    a.line(v, (-3,2,-2), (-1,2,1), 'bone')
    v[0,3,-7] = 'glow_eye'
    return v


def ice_prism():
    v = {}
    # Long hexagonal prism with a raised central ridge and two pointed ends.
    plate(v, [(0,-11),(-4,-5),(-4,4),(0,8),(4,4),(4,-5)], -2, 1, 'shade')
    plate(v, [(0,-11),(-4,-5),(-4,4),(0,8)], 1, 2, 'light')
    plate(v, [(0,-11),(4,-5),(4,4),(0,8)], 1, 2, 'base')
    plate(v, [(0,-9),(-1,-4),(-1,3),(0,6),(1,3),(1,-4)], 2, 4, 'glow_core')
    a.line(v, (0,4,-7), (0,4,4), 'glow_eye')
    for side in (-1,1):
        path(v, [(side*3,2,-4),(side*2,2,-2),(side*3,2,0)], 'bone')
    return v


def slate_chunk():
    v = {}
    plate(v, [(-3,-6),(-6,-2),(-5,3),(0,6),(5,3),(6,-1),(2,-5)], -3, 1, 'shade')
    plate(v, [(-3,-6),(-6,-2),(-3,1),(2,0),(2,-5)], 1, 3, 'light')
    plate(v, [(-3,1),(2,0),(2,-5),(6,-1),(5,3),(0,6)], 1, 3, 'base')
    plate(v, [(-2,-3),(1,-4),(3,-1),(1,2),(-3,1)], 3, 4, 'base')
    path(v, [(-4,3,-1),(-2,4,0),(0,4,0),(1,3,2),(3,3,3)], 'dark')
    path(v, [(-2,4,0),(-1,4,-1),(0,4,-3)], 'glow_core')
    v[-1,4,-1] = 'glow_eye'
    return v


def crown_shard():
    v = {}
    plate(v, [(-6,4),(-7,-3),(-4,-1),(-2,-8),(0,-2),(3,-5),
              (4,0),(6,2),(3,3),(4,5),(-1,4),(-3,6)], -1, 1, 'shade')
    plate(v, [(-6,3),(-6,-2),(-4,0),(-2,-7),(0,0),(3,-4),(3,1),(4,2),(-2,3)], 1, 2, 'base')
    path(v, [(-6,2,2),(-2,2,1),(3,2,2)], 'light', 2)
    plate(v, [(-2,-1),(-4,1),(-2,3),(0,1)], 2, 3, 'bone')
    path(v, [(-2,3,-1),(-3,3,1),(-2,3,2),(-1,3,1),(-2,3,-1)], 'glow_core')
    v[-2,3,0] = 'glow_eye'
    a.line(v, (-2,2,-6), (-2,2,-4), 'light')
    return v


def lion_fang():
    v = {}
    plate(v, [(2,-10),(-2,-6),(-4,-1),(-4,4),(-2,6),(2,5),
              (4,2),(2,3),(-1,2),(-1,-2)], -1, 2, 'shade')
    plate(v, [(2,-10),(-1,-5),(-3,0),(-2,4),(1,5),(2,3),(-1,2),(-1,-2)], 2, 3, 'base')
    path(v, [(1,3,-8),(-1,3,-4),(-2,3,0),(-1,3,3)], 'light')
    a.line(v, (-2,3,3), (1,3,4), 'bone')
    a.line(v, (1,3,-8), (0,3,-6), 'glow_eye')
    v[-1,3,-4] = 'glow_core'
    return v


def bone_club():
    v = {}
    a.ell(v, (0,0,0), (1.8,1.6,7), 'shade')
    a.ell(v, (0,1,0), (1.4,1.4,6.5), 'base')
    for side in (-1,1):
        a.ell(v, (side*2,0,-5), (2.7,2.7,3), 'base')
        a.ell(v, (side*2,1,-5), (2.2,1.8,2.5), 'light')
        a.ell(v, (side,0,6), (1.6,1.8,2), 'bone')
    path(v, [(-2,2,-6),(-1,2,-5),(-1,2,-3)], 'shade')
    a.line(v, (0,2,-1), (0,2,4), 'light')
    v[-2,2,-7] = 'glow_eye'
    v[-3,2,-6] = 'glow_core'
    return v


def sun_disc():
    v = {}
    for i in range(12):
        t = -math.pi/2 + math.tau*i/12
        plate(v, [(round(math.cos(t-.19)*4),round(math.sin(t-.19)*4)),
                  (round(math.cos(t)*8),round(math.sin(t)*8)),
                  (round(math.cos(t+.19)*4),round(math.sin(t+.19)*4))], -1, 1, 'base')
    a.ell(v, (0,0,0), (5.2,1.5,5.2), 'shade')
    a.ell(v, (0,1,0), (4.8,1,4.8), 'base')
    ring(v, 4.8, 2, 'light', 3.4)
    core(v, (0,2,0), 2.7)
    path(v, [(-1,3,-1),(0,3,-2),(1,3,-1)], 'glow_eye')
    return v


def dust_feather():
    v = {}
    plate(v, [(0,-10),(-3,-6),(-4,-1),(-3,3),(-1,5),(0,7),
              (2,4),(4,1),(3,-4)], -1, 1, 'shade')
    for z in (-6,-3,0,3):
        for side in (-1,1):
            plate(v, [(0,z-2),(side*3,z-1),(side*3,z+1),(0,z+3)], 1, 2, 'base')
            a.line(v, (0,2,z+2), (side*3,2,z), 'light')
    a.line(v, (0,2,-9), (0,2,10), 'bone')
    for p in [(-3,1,-3),(3,1,1),(-2,1,4)]:
        v.pop(p, None)
    a.line(v, (0,3,-7), (0,3,-4), 'glow_core')
    v[0,3,-8] = 'glow_eye'
    return v


def marble_shard():
    v = {}
    plate(v, [(1,-11),(-4,-2),(-3,4),(0,7),(2,3),(4,4),(3,-3)], -2, 1, 'shade')
    plate(v, [(1,-11),(-4,-2),(-2,2),(0,7),(1,1)], 1, 3, 'light')
    plate(v, [(1,-11),(3,-3),(4,4),(2,3),(0,7),(1,1)], 1, 2, 'base')
    path(v, [(0,3,-6),(-1,3,-3),(1,3,-1),(0,3,2),(1,2,4)], 'bone')
    path(v, [(-1,3,-3),(-2,3,-2),(-3,3,-1)], 'glow_core')
    a.line(v, (1,3,-1), (2,2,-2), 'glow_core')
    v[0,3,-6] = 'glow_eye'
    return v


def violet_candle():
    v = flame()
    # Pale wax at the trailing root distinguishes it from the blue wisp.
    a.ell(v, (0,0,5), (2.8,1.8,2.2), 'bone')
    path(v, [(-2,1,5),(-2,2,4),(-1,2,3)], 'bone')
    a.line(v, (0,2,4), (0,3,2), 'dark')
    v[0,3,1] = 'glow_eye'
    return v


def sand_wisp():
    v = {}
    # An open curling gust with a forward hook, rather than a solid sand ball.
    stroke = [(0,0,-9),(-4,0,-6),(-6,0,-2),(-5,0,3),(-1,0,6),
              (4,0,4),(5,0,0),(2,0,-2),(-1,0,-1),(-1,0,2),(1,0,2)]
    path(v, stroke, 'shade', 2)
    path(v, [(x,2,z) for x,_,z in stroke], 'base')
    path(v, [(0,2,-9),(-4,2,-6),(-6,2,-2)], 'light')
    path(v, [(-1,2,-1),(-1,2,2),(1,2,2)], 'glow_core')
    v[0,2,-9] = 'glow_eye'
    for p in [(4,0,7),(6,1,6),(-3,1,8),(-6,0,6)]:
        v[p] = 'light'
    return v


def mosaic_tile():
    v = {}
    plate(v, [(-5,-6),(3,-6),(6,-3),(6,5),(-4,5),(-6,2)], -1, 1, 'shade')
    plate(v, [(-4,-5),(3,-5),(5,-3),(5,4),(-4,4),(-5,2)], 1, 2, 'bone')
    plate(v, [(-3,-4),(2,-4),(4,-2),(4,3),(-3,3),(-4,1)], 2, 3, 'base')
    path(v, [(0,3,-3),(-3,3,0),(0,3,3),(3,3,0),(0,3,-3)], 'glow_core')
    plate(v, [(0,-2),(-2,0),(0,2),(2,0)], 3, 4, 'light')
    v[0,4,-1] = 'glow_eye'
    path(v, [(-4,3,2),(-2,3,1),(-1,3,3)], 'dark')
    return v


SHOTS = [
    ('moon_shard', .010), ('wisp_flame', .009), ('rune_bolt', .010),
    ('howl_wave', .013), ('ember_leaf', .010), ('acorn', .010),
    ('pumpkin_bomb', .011), ('wicker_spark', .009), ('scythe_arc', .013),
    ('crystal_shard', .010), ('ice_prism', .010), ('slate_chunk', .011),
    ('crown_shard', .011), ('lion_fang', .010), ('bone_club', .010),
    ('sun_disc', .011), ('dust_feather', .009), ('marble_shard', .010),
    ('violet_candle', .010), ('sand_wisp', .011), ('mosaic_tile', .011),
]


def models():
    result = []
    for name, unit in SHOTS:
        v = globals()[name]()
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
    draw.text((20,12), 'Void of Exile - Surface biome projectiles', font=font, fill='#fff0d1', stroke_width=1)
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
    parser.add_argument('--replace-unregistered-moon-shard', action='store_true',
                        help='back up and replace the legacy, unregistered moon_shard folder')
    args = parser.parse_args()
    if args.preview_only and args.sheet is None:
        parser.error('--preview-only requires --sheet')
    shots = models()
    if not args.preview_only:
        original = MANIFEST.read_text()
        manifest = json.loads(original)
        ids = {p['id'] for p in manifest}
        legacy = R / 'creatures/boss_projectiles/moon_shard'
        replace_legacy = (args.replace_unregistered_moon_shard and
                          'moon_shard' not in ids and legacy.is_dir())
        existing = [name for name,_ in SHOTS if name in ids or
                    ((R / 'creatures/boss_projectiles' / name).exists() and
                     not (name == 'moon_shard' and replace_legacy))]
        if existing:
            raise SystemExit('Create-only generator refuses existing outputs: ' + ', '.join(existing))
        if replace_legacy:
            import shutil
            import tempfile
            backup = Path(tempfile.mkdtemp(prefix='biome_legacy_moon_shard_')) / 'moon_shard'
            shutil.copytree(legacy, backup)
            print('Legacy moon_shard backup:', backup)
        start = len(a.PROJECTILES)
        for name,unit,v in shots:
            a.projectile(name, 'biome_' + name, v, unit)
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
