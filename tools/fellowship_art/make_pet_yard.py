#!/usr/bin/env python3
"""Fitted paddock modules on a 5 cm grid. Preserve pivots for exact assembly.

Only writes pet_fence, pet_yard_gate and yard_* props. --preview also renders
exported VOX stills and assembled level yards into /tmp/voxel_pet_yard.
"""
import argparse
from common import ROOT, PAL, box, line, ell, crystal, fit_frame, write_vox, dump, h

UNIT = 0.05


def rails(variant=0):
    v = {}
    # 1.8 m of wood between the faces of posts on 2 m centres.
    for y in [7, 17]:
        box(v, -18, 18, y, y + 2, -1, 1, 'wood_light')
    for i, x in enumerate(range(-14, 16, 7)):
        top = 20 + (i + variant) % 3
        box(v, x, x + 2, 4, top, -1, 1, 'wood')
        box(v, x, x + 2, top, top + 1, -1, 1, 'end')
        for y in [7, 17]: v[x, y, 1] = 'iron'
    # A hand-cut diagonal brace lies behind the rails, never on their faces.
    line(v, (-16, 8 if variant else 18, -2), (16, 18 if variant else 8, -2), 'wood_dark', 1)
    return v


def post(corner=False):
    v = {}
    box(v, -2, 2, 0, 23, -2, 2, 'wood_dark')
    box(v, -2, -1, 2, 22, -2, 2, 'wood')
    box(v, -3, 3, 23, 24, -3, 3, 'end')
    box(v, -3, 3, 24, 25, -3, 3, 'teal')
    box(v, -2, 2, 25, 26, -2, 2, 'teal')
    if corner:
        box(v, -1, 1, 26, 27, -1, 1, 'silver')
        crystal(v, 0, 27, 0, 1, 4, 'glow_green')
    return v


def gate():
    v = {}
    for x in [-20, 20]:
        box(v, x - 2, x + 2, 0, 34, -2, 2, 'wood_dark')
        box(v, x - 3, x + 3, 25, 27, -3, 3, 'end')
        # Warm lanterns sit inside the timber posts with silver corner hardware.
        box(v, x - 2, x + 2, 27, 32, -2, 2, 'glow_gold')
        for dx in [-2, 1]:
            for z in [-2, 1]: box(v, x + dx, x + dx + 1, 27, 32, z, z + 1, 'silver')
        box(v, x - 3, x + 3, 32, 34, -3, 3, 'teal')
        for y in [7, 17]:
            box(v, x - 2, x + 2, y, y + 2, 2, 3, 'iron')
    # Raised arch leaves headroom over the gate. Its ends meet the post tops.
    for x in range(-20, 20):
        y = 33 + round(7 * (1 - (abs(x + 0.5) / 20) ** 2))
        box(v, x, x + 1, y, y + 3, -2, 2, 'wood')
        box(v, x, x + 1, y + 3, y + 4, -3, 3, 'teal')
    crystal(v, 0, 44, 0, 2, 6, 'glow_green')
    box(v, -2, 2, 43, 45, -2, 2, 'silver')
    # Gate leaf has intentional hinge/latch clearance, arched picket tops and a brace.
    for x in range(-17, 18, 4):
        top = 20 + round(4 * (1 - (abs(x) / 18) ** 2))
        box(v, x, min(x + 3, 17), 3, top, -1, 1, 'wood_light')
        box(v, x, min(x + 3, 17), top, top + 1, -1, 1, 'end')
    for y in [7, 17]: box(v, -17, 17, y, y + 2, -2, 0, 'wood')
    line(v, (-16, 5, 1), (15, 20, 1), 'wood_dark', 2)
    for y in [7, 17]: box(v, -19, -13, y, y + 2, 2, 3, 'iron')
    box(v, 13, 19, 13, 15, 2, 3, 'silver')
    box(v, 13, 15, 12, 16, 3, 4, 'brass')
    return v


def trough():
    v = {}
    for x in [-12, 9]: box(v, x, x + 3, 0, 4, -5, 5, 'wood_dark')
    box(v, -15, 15, 3, 5, -6, 6, 'wood_dark')
    for z in [-7, 5]: box(v, -16, 16, 4, 12, z, z + 2, 'wood')
    for x in [-16, 14]: box(v, x, x + 2, 4, 12, -5, 5, 'wood')
    box(v, -14, 14, 8, 9, -5, 5, 'blue')
    for x in [-10, 9]: box(v, x, x + 1, 3, 12, -7, 7, 'iron')
    for x, z in [(-8, -1), (-2, 2), (6, -2)]: box(v, x, x + 3, 9, 10, z, z + 1, 'glass')
    return v


def pet_house():
    v = {}
    box(v, -14, 14, 0, 3, -15, 15, 'wood_dark')
    for y in range(3, 23):
        color = 'cream' if y % 4 else 'wood_light'
        box(v, -14, -12, y, y + 1, -15, 15, color)
        box(v, 12, 14, y, y + 1, -15, 15, color)
        box(v, -12, 12, y, y + 1, 13, 15, color)
        # Open doorway faces -Z towards the pet activity area.
        opening = 7 if y < 15 else max(0, 7 - (y - 14))
        box(v, -12, -opening, y, y + 1, -15, -13, color)
        box(v, opening, 12, y, y + 1, -15, -13, color)
    for x in range(-17, 17):
        y = 22 + (17 - min(abs(x), abs(x + 1))) // 2
        for z in range(-18, 18):
            box(v, x, x + 1, y, y + 2, z, z + 1,
                'teal' if (z // 4 + x // 3) % 3 else 'roof_dark')
    for x in [-13, 11]: box(v, x, x + 2, 3, 23, -16, -14, 'wood_dark')
    box(v, -8, 8, 23, 25, -16, -14, 'wood_dark')
    ell(v, (0, 3, 2), (9, 1, 10), 'gold')
    crystal(v, 0, 25, -17, 1, 4, 'glow_green')
    return v


def scratcher():
    v = {}
    box(v, -8, 8, 0, 2, -8, 8, 'wood')
    box(v, -2, 2, 2, 22, -2, 2, 'end')
    for y in range(3, 21, 2): box(v, -3, 3, y, y + 1, -3, 3, 'cream')
    box(v, -6, 6, 22, 24, -6, 6, 'teal')
    line(v, (0, 23, 0), (0, 23, -7), 'wood_dark')
    line(v, (0, 23, -7), (0, 16, -7), 'cream')
    ell(v, (0, 14, -7), (2, 2, 2), 'gold')
    return v


def ball():
    v = {}
    ell(v, (-0.5, 4.5, -0.5), (4.8, 4.8, 4.8), 'teal')
    for p in list(v):
        x, y, z = p
        if (x + y + z) % 6 < 2: v[p] = 'cream'
    return v


def export(name, v):
    # Unlike export_prop, preserve the authored origin: elevated rails must
    # retain Y=0 at ground, and post faces must remain exactly +/- 0.1 m.
    folder = ROOT / 'props/fellowship' / name
    folder.mkdir(parents=True, exist_ok=True)
    lo, size = fit_frame(v)
    assert max(size) <= 256
    for suffix in ['', '_glow']:
        points = {p: c for p, c in v.items() if c.startswith('glow') == bool(suffix)}
        write_vox(folder / ('body' + suffix + '.vox'), points, PAL, lo, size)
    dump(folder / 'rig.json', dict(voxel_size=UNIT, parts={'body': dict(frame_min=lo, glow=True)},
                                  limbs={}, hand=[0, 0, 0], waddle=0))
    dump(folder / 'building.json', dict(closed=False, solid_size=[s * UNIT for s in size],
         solid_offset=[(lo[i] + size[i] / 2) * UNIT for i in range(3)], front='-Z',
         assembly='post centres 2 m; core width 0.2 m; rail length 1.8 m; gate centres 2 m'))
    return folder


def preview(folders):
    from pathlib import Path
    from PIL import Image
    from render_previews import model, render, BG
    output = Path('/tmp/voxel_pet_yard')
    output.mkdir(exist_ok=True)
    sheet = Image.new('RGB', (4 * 420, 2 * 390), BG)
    for i, folder in enumerate(folders):
        image = render(model(folder), 840, 780, yaw=150, elevation=25, unit=UNIT, title=folder.name)
        image.save(output / (folder.name + '.png'))
        if i < 8: sheet.paste(image.resize((420, 390)), ((i % 4) * 420, (i // 4) * 390))
    sheet.save(output / 'props.png')
    # Review the actual exported modules, transformed with the client snap math.
    for level in range(1, 6):
        import math
        w = math.floor(14 * (0.5 + 0.125 * (level - 1)) / 2) * 2
        d = math.floor(24 * (0.5 + 0.125 * (level - 1)) / 2) * 2
        scene = {}
        def place(name, x, z, yaw=0, scale=1):
            source = model(ROOT / 'props/fellowship' / name)
            # Downsample the review scene onto 10 cm cells, keeping actual pivots.
            for (vx, vy, vz), rec in source.items():
                px, pz = (vx + 0.5) * UNIT * scale, (vz + 0.5) * UNIT
                at = (round((x + px * math.cos(yaw) + pz * math.sin(yaw)) * 10),
                      round((vy + 0.5) * UNIT * 10),
                      round((z - px * math.sin(yaw) + pz * math.cos(yaw)) * 10))
                scene[at] = rec
        def edge(a, b):
            length = math.dist(a, b)
            count = math.ceil(length / 2)
            dx, dz = (b[0] - a[0]) / count, (b[1] - a[1]) / count
            for i in range(count):
                place('pet_fence' if i % 2 == 0 else 'yard_rail_b',
                      a[0] + dx * (i + 0.5), a[1] + dz * (i + 0.5),
                      -math.atan2(dz, dx), (length / count - 0.2) / 1.8)
                if i: place('yard_post', a[0] + dx * i, a[1] + dz * i)
        edge((-w/2, -d/2), (w/2, -d/2))
        edge((-w/2, -d/2), (-w/2, d/2))
        edge((w/2, -d/2), (w/2, d/2))
        edge((-w/2, d/2), (-1, d/2))
        edge((1, d/2), (w/2, d/2))
        for x in [-w/2, w/2]:
            for z in [-d/2, d/2]: place('yard_corner', x, z)
        place('pet_yard_gate', 0, d/2)
        if level >= 2: place('yard_trough', -w/2 + 1.6, -d/2 + 1.1)
        if level >= 3: place('yard_pet_house', w/2 - 1.6, -d/2 + 1.6, math.pi)
        if level >= 4: place('yard_scratcher', -w/2 + 1.2, d/2 * 0.1)
        if level >= 5: place('yard_ball', w/2 * 0.3, d/2 * 0.25)
        render(scene, 1200, 900, yaw=150, elevation=48, unit=0.1,
               title=f'Pet Yard {level} - {w} x {d} m').save(output / f'yard_level_{level}.png')
    print('Python VOX stills:', output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--preview', action='store_true')
    args = parser.parse_args()
    models = dict(pet_fence=rails(), yard_rail_b=rails(1), yard_post=post(), yard_corner=post(True),
                  pet_yard_gate=gate(), yard_trough=trough(), yard_pet_house=pet_house(),
                  yard_scratcher=scratcher(), yard_ball=ball())
    for name, points in models.items():
        for p, color in list(points.items()):
            if color == 'wood' and h(*p) < 3: points[p] = 'wood_light'
    folders = [export(name, points) for name, points in models.items()]
    print('Generated', len(folders), 'paddock props')
    if args.preview: preview(folders)


if __name__ == '__main__':
    main()
