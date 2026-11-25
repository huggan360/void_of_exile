#!/usr/bin/env python3
"""Create-only outer big dungeon shots, facing -Z, with the shared x8 writer.

    python3 tools/make_big_dungeon_projectiles.py --sheet tmp_review/dungeons/projectiles.png
    python3 tools/make_big_dungeon_projectiles.py --preview-only --sheet /tmp/dungeon_shots.png

Every new shot owns its palette. Existing folders and manifest records are never
replaced. void_orb is deliberately reused from the original registered asset;
its preview is read from that asset. All other previews use the coarse masters.
"""
import argparse
from collections import Counter, defaultdict
import json
import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import redesign_pixel_bosses as a
from make_endgame_projectiles import pal, plate, path, ring, core
from make_biome_projectiles import crescent

R = Path(__file__).resolve().parents[1]
MANIFEST = R / 'creatures/boss_projectiles/manifest.json'


PALETTES = {
    'moon_lantern': pal((220,138,49),(255,207,114),(129,73,43),(38,31,52),(255,250,207),(255,181,66),(89,65,60)),
    'star_tear': pal((117,177,218),(206,237,255),(62,98,155),(28,32,67),(250,255,255),(163,224,255),(156,167,217)),
    'bell_toll': pal((154,173,199),(231,241,251),(81,100,137),(29,35,61),(253,255,255),(179,222,255),(112,130,165)),
    'moth_dust': pal((159,173,197),(226,236,249),(85,99,140),(30,32,59),(255,255,248),(203,229,255),(139,147,185)),
    'sickle': pal((166,181,192),(235,244,239),(83,99,119),(30,27,40),(255,235,192),(219,67,66),(146,31,47)),
    'candle_wax': pal((166,32,49),(239,87,80),(89,26,43),(35,22,36),(255,251,194),(255,163,48),(87,53,48)),
    'wicker_ember': pal((154,93,43),(224,157,70),(78,46,34),(28,22,28),(255,247,165),(255,134,35),(193,120,53)),
    'black_quill': pal((35,30,44),(82,67,83),(23,23,33),(12,16,25),(255,217,157),(196,65,62),(138,112,102)),
    'crystal_sword_arc': pal((126,69,189),(203,159,244),(65,40,112),(24,25,51),(243,249,255),(174,126,255),(115,209,247)),
    'slate_spike': pal((49,55,74),(106,116,144),(28,33,49),(15,20,33),(210,242,255),(125,191,245),(93,72,151)),
    'throne_shard': pal((150,36,87),(230,92,143),(77,28,74),(29,22,46),(255,216,239),(200,80,231),(134,82,186)),
    'sun_ray': pal((215,158,44),(255,227,127),(131,85,30),(49,38,33),(255,255,223),(255,203,65),(49,165,168)),
    'lapis_orb': pal((29,56,137),(80,123,204),(22,32,80),(13,23,43),(255,245,187),(239,190,74),(183,133,43)),
    'ankh_ring': pal((208,150,44),(255,224,115),(125,81,28),(45,36,30),(255,254,213),(255,198,67),(45,171,174)),
    'scarab': pal((195,139,36),(252,218,99),(113,73,28),(36,39,37),(221,255,234),(68,224,209),(38,91,142)),
    'marble_lance': pal((223,224,218),(255,255,243),(150,156,170),(50,45,66),(255,254,218),(248,207,105),(192,145,55)),
    'void_tendril': pal((81,37,124),(153,85,196),(39,25,72),(13,16,31),(243,216,255),(189,102,248),(104,60,156)),
    'choir_note': pal((228,224,230),(255,255,247),(150,142,174),(47,34,66),(255,255,255),(217,188,255),(198,160,82)),
}
for name, palette in PALETTES.items():
    a.PAL['big_dungeon_' + name] = palette


def moon_lantern():
    v = {}
    # Ribbed amber paper globe, dark wooden caps, carry loop and lit tassel.
    a.ell(v, (0,0,0), (4.8,4.6,4.2), 'base')
    a.ell(v, (-1,1,-1), (3.5,3.4,3), 'light')
    for y in (-3,-1,1,3):
        for x,py,z in list(v):
            if py == y and z < 0:
                v[x,py,z] = 'shade' if y in (-3,3) else 'base'
    a.box(v, (-3,4,-2), (3,5,2), 'bone')
    a.box(v, (-3,-5,-2), (3,-4,2), 'bone')
    path(v, [(-2,5,0),(-2,7,0),(2,7,0),(2,5,0)], 'bone')
    path(v, [(0,-5,0),(0,-7,0),(1,-9,1)], 'shade')
    v[0,-7,0] = 'glow_core'
    a.box(v, (-1,-2,-4), (1,3,-3), 'glow_core')
    v[-1,2,-4] = 'glow_eye'
    return v


def star_tear():
    v = {}
    points = [(0,-9),(-2,-3),(-7,-1),(-2,1),(0,7),(2,1),(7,-1),(2,-3)]
    plate(v, points, -1, 1, 'shade')
    plate(v, points, 1, 2, 'base')
    plate(v, [(0,-8),(-1,-2),(-6,-1),(-1,0),(0,6),(1,0),(6,-1),(1,-2)], 2, 3, 'light')
    path(v, [(0,3,-5),(0,3,3)], 'glow_core')
    a.line(v, (-3,3,-1), (3,3,-1), 'glow_eye')
    for p in [(0,0,9),(0,0,12),(-3,0,8),(3,0,8)]:
        v[p] = 'glow_core'
    return v


def bell_toll():
    v = {}
    # Mouth points forward, with a visible clapper and a loop at the crown.
    plate(v, [(-6,-5),(6,-5),(6,-3),(4,-2),(3,3),(1,5),(-1,5),(-3,3),(-4,-2),(-6,-3)], -2, 2, 'shade')
    plate(v, [(-5,-4),(5,-4),(3,-2),(2,3),(0,4),(-2,3),(-3,-2)], 2, 4, 'base')
    path(v, [(-4,4,-3),(-2,4,-1),(-1,4,3)], 'light', 2)
    a.box(v, (-6,-2,-6), (6,3,-4), 'light')
    a.box(v, (-4,-1,-7), (4,1,-6), 'dark')
    a.ell(v, (0,0,-7), (1.6,1.5,1.6), 'glow_core')
    path(v, [(-1,0,5),(-2,0,7),(0,0,9),(2,0,7),(1,0,5)], 'bone')
    v[0,1,-8] = 'glow_eye'
    return v


def moth_dust():
    v = {}
    a.ell(v, (0,0,0), (2.7,2.3,2.7), 'base')
    core(v, (-1,2,-1), 1.7)
    for x,z in [(-5,-2),(4,-4),(5,3),(-4,5),(1,7)]:
        a.ell(v, (x,0,z), (1,1,1), 'light')
        v[x,1,z] = 'glow_core'
    path(v, [(-2,1,2),(0,1,4),(2,1,3)], 'bone')
    return v


def sickle():
    v = {}
    # Open hooked silver blade attached to a long crimson wrapped grip.
    plate(v, [(-2,1),(-6,-1),(-7,-5),(-5,-9),(-1,-11),(4,-10),(7,-6),
              (5,-7),(1,-8),(-2,-7),(-3,-5),(-3,-2),(0,0)], -1, 1, 'shade')
    plate(v, [(-2,0),(-5,-2),(-6,-5),(-4,-8),(0,-10),(4,-9),(6,-7),
              (1,-8),(-2,-7),(-3,-5),(-3,-2)], 1, 2, 'base')
    path(v, [(-5,2,-3),(-5,2,-6),(-2,2,-9),(2,2,-9)], 'light')
    a.box(v, (-1,-1,-1), (2,2,10), 'bone')
    for z in (1,4,7):
        a.box(v, (-1,2,z), (2,3,z+1), 'glow_core')
    a.box(v, (-2,0,-1), (3,2,1), 'shade')
    v[-3,2,-8] = 'glow_eye'
    return v


def candle_wax():
    v = {}
    a.ell(v, (0,-1,1), (3.8,2.7,4.5), 'shade')
    a.ell(v, (-.5,0,0), (3.2,2.8,4), 'base')
    plate(v, [(0,-8),(-3,-2),(3,-2)], -1, 2, 'base')
    path(v, [(-2,2,-2),(-2,2,1),(-1,2,3)], 'light')
    a.line(v, (0,2,0), (0,4,0), 'bone')
    a.ell(v, (0,5,0), (1.8,2.8,1.7), 'glow_core')
    path(v, [(0,6,0),(1,8,-1),(1,9,-1)], 'glow_core')
    a.line(v, (0,4,-1), (0,6,-1), 'glow_eye')
    return v


def wicker_ember():
    v = {}
    a.ell(v, (0,0,0), (3.5,2.8,3.5), 'glow_core')
    # Woven loops form an irregular knot around the live ember.
    for side in (-1,1):
        path(v, [(side*4,-1,3),(side*4,2,-2),(side,4,-4),
                 (-side*3,3,-1),(-side*3,2,3),(side,3,5),(side*4,-1,3)], 'shade', 2)
        path(v, [(side*4,2,-2),(side,5,-3),(-side*2,4,-1),(-side*3,3,2)], 'bone')
    path(v, [(0,3,0),(1,6,-1),(0,9,-2),(-1,7,-2)], 'glow_core', 2)
    v[0,6,-2] = 'glow_eye'
    v[4,4,5] = 'glow_core'
    v[-4,3,6] = 'glow_eye'
    return v


def black_quill():
    v = {}
    plate(v, [(1,-11),(-3,-7),(-5,-1),(-4,4),(-1,7),(2,5),(4,0),(3,-6)], -1, 1, 'shade')
    plate(v, [(1,-10),(-2,-6),(-4,0),(-3,4),(-1,6),(0,0)], 1, 2, 'base')
    plate(v, [(1,-10),(0,0),(-1,6),(2,4),(3,-1),(2,-6)], 1, 2, 'light')
    for z in (-5,-1,3):
        a.line(v, (-3,2,z+2), (0,2,z), 'shade')
        a.line(v, (0,2,z), (2,2,z-2), 'base')
    path(v, [(1,2,-9),(0,2,-2),(-1,2,5),(-2,1,11)], 'bone')
    v[-2,2,8] = 'glow_core'
    v[-2,2,10] = 'glow_eye'
    return v


def crystal_sword_arc():
    v = crescent(15, 10)
    # Broad faceted sweep with ice-blue fracture lines and crystalline tips.
    for x in (-10,-5,0,5,10):
        z = -5 + round(10*(abs(x)/15)**2)
        path(v, [(x,2,z),(x+1,2,z+2),(x,1,z+4)], 'bone')
    for side in (-1,1):
        plate(v, [(side*11,1),(side*15,5),(side*13,0)], -1, 2, 'light')
    return v


def slate_spike():
    v = {}
    plate(v, [(0,-12),(-4,-2),(-3,5),(0,8),(4,3),(3,-3)], -2, 1, 'shade')
    plate(v, [(0,-12),(-4,-2),(-3,5),(0,2)], 1, 3, 'light')
    plate(v, [(0,-12),(3,-3),(4,3),(0,8),(0,2)], 1, 3, 'base')
    path(v, [(-2,3,3),(0,3,0),(1,3,-3),(0,3,-5)], 'dark')
    path(v, [(0,3,0),(1,3,-3),(0,3,-5)], 'glow_core')
    v[0,3,-5] = 'glow_eye'
    return v


def throne_shard():
    v = {}
    points = [(1,-11),(-5,-2),(-4,5),(-1,3),(1,8),(5,1),(3,-5)]
    plate(v, points, -2, 1, 'shade')
    plate(v, [(1,-11),(-5,-2),(-1,1),(2,-3)], 1, 3, 'light')
    plate(v, [(1,-11),(3,-5),(5,1),(1,8),(-1,1),(2,-3)], 1, 3, 'base')
    path(v, [(1,3,-8),(0,3,-3),(-1,3,1),(1,3,5)], 'glow_core')
    a.line(v, (-1,3,1), (-4,3,3), 'bone')
    v[0,3,-4] = 'glow_eye'
    return v


def sun_ray():
    v = {}
    plate(v, [(0,-15),(-3,-5),(-1,6),(-3,10),(0,8),(3,10),(1,6),(3,-5)], -1, 1, 'shade')
    plate(v, [(0,-15),(-2,-5),(0,7),(2,-5)], 1, 2, 'base')
    path(v, [(0,2,-13),(0,2,6)], 'glow_core')
    a.line(v, (0,2,-11), (0,2,-3), 'glow_eye')
    for side in (-1,1):
        plate(v, [(side,0),(side*5,4),(side*4,6),(side,3)], 0, 2, 'light')
        v[side*3,2,4] = 'bone'
    return v


def lapis_orb():
    v = {}
    a.ell(v, (0,0,0), (4.6,4.1,4.6), 'shade')
    a.ell(v, (-.5,.5,-.5), (4,3.7,4), 'base')
    a.ell(v, (-1.5,2,-1.5), (2.4,1.5,2.4), 'light')
    # Gold inclusions and a raised broken equatorial gold seam.
    path(v, [(-4,0,-2),(-3,2,-3),(-1,3,-3),(0,4,-1),(2,3,0),(3,2,2)], 'bone')
    path(v, [(-3,2,-3),(-1,3,-3),(0,4,-1)], 'glow_core')
    v[-2,3,-3] = 'glow_eye'
    v[2,2,-3] = 'bone'
    v[-3,2,1] = 'bone'
    return v


def ankh_ring():
    v = {}
    # Hollow gold ring, with an ankh's short crossbar and trailing stem.
    for y,color in [(-1,'shade'),(0,'base'),(1,'light')]:
        loop = {}
        ring(loop, 5.6, y, color, 3.5)
        v.update({(x,py,z-3):c for (x,py,z),c in loop.items()})
    a.box(v, (-1,-1,1), (1,2,10), 'base')
    a.box(v, (-5,-1,3), (5,2,5), 'base')
    a.line(v, (-4,2,3), (3,2,3), 'light')
    a.line(v, (0,2,2), (0,2,8), 'glow_core')
    path(v, [(-4,2,-5),(-2,2,-7),(1,2,-7)], 'glow_core')
    v[-2,2,-7] = 'glow_eye'
    v[0,2,4] = 'bone'
    return v


def scarab():
    v = {}
    for side in (-1,1):
        for z in (-3,0,3):
            path(v, [(side*2,-1,z),(side*5,-1,z-1),(side*6,-1,z+1)], 'shade')
            v[side*5,0,z-1] = 'light'
    a.ell(v, (0,0,1), (3.6,2.4,4.7), 'base')
    for side in (-1,1):
        a.ell(v, (side*1.5,1,1), (1.8,2,3.7), 'light' if side < 0 else 'base')
    a.line(v, (0,3,-2), (0,3,5), 'bone')
    a.ell(v, (0,0,-4), (2.3,1.7,2), 'bone')
    path(v, [(-2,0,-5),(-3,1,-7),(-1,1,-6),(0,1,-8),(1,1,-6),(3,1,-7),(2,0,-5)], 'light')
    for x in (-1,1):
        v[x,1,-6] = 'glow_core'
    v[-1,2,-4] = 'glow_eye'
    return v


def marble_lance():
    v = {}
    plate(v, [(0,-14),(-3,-7),(-2,7),(0,11),(2,7),(3,-7)], -1, 1, 'shade')
    plate(v, [(0,-13),(-2,-6),(-1,7),(0,9)], 1, 3, 'light')
    plate(v, [(0,-13),(2,-6),(1,7),(0,9)], 1, 3, 'base')
    plate(v, [(0,-14),(-3,-7),(0,-5),(3,-7)], 2, 3, 'bone')
    path(v, [(0,3,-13),(-1,3,-8),(0,3,-6)], 'glow_core')
    path(v, [(-1,3,3),(0,3,1),(1,3,0),(0,3,-1)], 'shade')
    v[0,3,-12] = 'glow_eye'
    return v


def void_tendril():
    v = {}
    stroke = [(0,0,-11),(-4,0,-8),(-6,0,-3),(-5,0,2),(-2,0,5),
              (2,0,5),(5,0,2),(5,0,-1),(3,0,-3),(1,0,-2),(1,0,0),(2,0,1)]
    path(v, stroke, 'shade', 2)
    path(v, [(x,2,z) for x,_,z in stroke], 'base')
    path(v, [(0,2,-11),(-4,2,-8),(-6,2,-3),(-5,2,2)], 'light')
    path(v, [(5,2,2),(5,2,-1),(3,2,-3),(1,2,-2),(1,2,0),(2,2,1)], 'glow_core')
    v[2,2,0] = 'glow_eye'
    path(v, [(-2,0,5),(-3,0,8),(-1,0,10),(2,0,11)], 'base')
    return v


def choir_note():
    v = {}
    # Ivory eighth note with a violet inset and a gold ferrule on its stem.
    a.ell(v, (-3,0,5), (3.5,1.8,2.7), 'shade')
    a.ell(v, (-3,1,5), (3,1.2,2.3), 'light')
    a.box(v, (-1,-1,-9), (1,2,6), 'base')
    a.line(v, (0,2,-8), (0,2,5), 'light')
    plate(v, [(0,-9),(5,-7),(7,-3),(6,1),(4,3),(5,-1),(3,-4),(0,-5)], -1, 2, 'base')
    path(v, [(1,2,-8),(4,2,-6),(5,2,-3)], 'light')
    a.box(v, (-1,2,-1), (1,3,1), 'bone')
    path(v, [(-4,2,4),(-2,2,4),(-2,2,5)], 'glow_core')
    v[-4,2,4] = 'glow_eye'
    return v


SHOTS = [
    ('moon_lantern', .010), ('star_tear', .010), ('bell_toll', .010),
    ('moth_dust', .009), ('sickle', .010), ('candle_wax', .010),
    ('wicker_ember', .010), ('black_quill', .009),
    ('crystal_sword_arc', .013), ('slate_spike', .010), ('throne_shard', .010),
    ('sun_ray', .009), ('lapis_orb', .011), ('ankh_ring', .011), ('scarab', .010),
    ('void_orb', .012), ('marble_lance', .009), ('void_tendril', .011),
    ('choir_note', .010),
]
REUSED = {'void_orb'}


def reused_model(name, unit):
    """Recover the coarse visible cells of the preserved registered x8 model."""
    from preview_voxel_batch import read_vox

    entries = [p for p in json.loads(MANIFEST.read_text()) if p['id'] == name]
    assert len(entries) == 1, (name, 'must already be registered once')
    entry = entries[0]
    assert entry['folder'] == 'creatures/boss_projectiles/' + name
    assert entry['voxel_size'] == unit
    folder = R / entry['folder']
    rig = json.loads((folder / 'rig.json').read_text())
    assert rig == dict(voxel_size=unit, design_grid=32, upscale=8)
    vox = read_vox(folder / 'model.vox')
    assert [max(p[k] for p in vox)+1 for k in range(3)] == entry['size']
    palette = dict(a.PAL['void'])
    reverse = {rgb:c for c,rgb in palette.items()}
    cells = defaultdict(Counter)
    for p,rgb in vox.items():
        cells[tuple(q//8 for q in p)][reverse[rgb]] += 1
    size = [q//8 for q in entry['size']]
    PALETTES[name] = palette
    return {tuple(p[k]-size[k]//2 for k in range(3)):counts.most_common(1)[0][0]
            for p,counts in cells.items()}


def models():
    result = []
    for name,unit in SHOTS:
        v = reused_model(name, unit) if name in REUSED else globals()[name]()
        assert v and all(c in PALETTES[name] for c in v.values()), name
        _,size = a.bounds(v)
        assert all(s <= 32 for s in size), (name, size)
        assert all(-16 <= q < 16 for p in v for q in p), name
        assert any(c.startswith('glow') for c in v.values()), name
        result.append((name,unit,v))
    return result


def sheet(shots, out):
    from PIL import Image, ImageDraw, ImageFont
    from preview_voxel_batch import render

    font = ImageFont.truetype(str(R / 'fonts/BreeSerif.ttf'), 21)
    small = ImageFont.truetype(str(R / 'fonts/BreeSerif.ttf'), 17)
    cols,cw,ch = 5,440,310
    im = Image.new('RGB', (cols*cw,math.ceil(len(shots)/cols)*ch+64), '#151b25')
    draw = ImageDraw.Draw(im)
    draw.text((20,12), 'Void of Exile - Big dungeon projectiles', font=font, fill='#fff0d1', stroke_width=1)
    draw.text((1180,16), 'Rendered view / top view     Forward is up (-Z)', font=small, fill='#b7cbd5')
    for i,(name,unit,v) in enumerate(shots):
        x,y = i%cols*cw,i//cols*ch+64
        palette = PALETTES[name]
        vox = {p:(palette[c],c.startswith('glow')) for p,c in v.items()}
        im.paste(render(vox,260,230,yaw=25), (x,y+29))
        top = Image.new('RGB', (32,32), '#202832')
        highest = {}
        for (px,py,pz),c in v.items():
            if py >= highest.get((px,pz), -100):
                highest[px,pz] = py
                top.putpixel((px+16,pz+16), tuple(min(255,round(n*1.08)) for n in palette[c]))
        im.paste(top.resize((160,160),Image.Resampling.NEAREST), (x+267,y+64))
        label = name + (' (existing)' if name in REUSED else '')
        draw.text((x+12,y+3), label, font=font, fill='#f5e8d1')
        _,size = a.bounds(v)
        dims = [s*8*unit for s in size]
        draw.text((x+12,y+266), f'{dims[0]:.3f} x {dims[1]:.3f} x {dims[2]:.3f} m (W H L)', font=small, fill='#b7cbd5')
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
        new = [(n,u,v) for n,u,v in shots if n not in REUSED]
        existing = [n for n,_,_ in new if n in ids or
                    (R / 'creatures/boss_projectiles' / n).exists()]
        if existing:
            raise SystemExit('Create-only generator refuses existing outputs: ' + ', '.join(existing))
        start = len(a.PROJECTILES)
        for name,unit,v in new:
            a.projectile(name, 'big_dungeon_' + name, v, unit)
        additions = a.PROJECTILES[start:]
        assert [p['id'] for p in additions] == [n for n,_,_ in new]
        # Append new objects while preserving every byte of the old records.
        assert MANIFEST.read_text() == original, 'Manifest changed during export'
        closing = original.rfind(']')
        assert closing >= 0 and not original[closing+1:].strip()
        prefix = original[:closing].rstrip()
        records = ',\n'.join('  ' + json.dumps(p,indent=2).replace('\n','\n  ') for p in additions)
        MANIFEST.write_text(prefix + (',\n' if manifest else '\n') + records + '\n]\n')
        print('Wrote', ', '.join(p['id'] for p in additions))
        print('Reused existing:', ', '.join(sorted(REUSED)))
    if args.sheet:
        sheet(shots, args.sheet)


if __name__ == '__main__':
    main()
