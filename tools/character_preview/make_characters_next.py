#!/usr/bin/env python3
"""The five player characters' art (HeroModel, scripts/characters/hero_model.gd).

Writes characters/<class>/: one .vox per rig part (and a _glow.vox for the
lit voxels), rig.json (part pivots and parents), palette.json and the cloth
capes' pixel images. The preview scene (tools/character_preview/preview.tscn)
builds, rounds (HeroMesher) and animates them, holding the game's real
weapons from characters/equipment.

0.1125 m voxels, +Y up, -Z forward (the face side), +X right. Hips at Y 6,
shoulders at X +-4 / Y 11, head pivot at the neck (Y 11). Two bodies per class,
one for each cape: the yoke over both shoulders (back cape) or a drape over
the left shoulder (shoulder cape), each one mesh with the torso so no faces of
separate meshes lie on the same plane. Moving parts (head, arms, thighs, shins)
meet the body without sharing faces: the head sits on the yoke, arms hang
under it, legs are a little slimmer than the hips.
"""
import json, random, shutil, struct, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'characters'
UNIT = 1.8 / 16
HIP, NECK = 6, 11

COMMON = {
    'void': (22, 24, 30), 'void_b': (30, 32, 40),
    'boot': (78, 58, 44), 'boot_dark': (52, 40, 32),
    'pants': (70, 68, 66), 'pants_b': (62, 60, 60),
    'leather': (122, 86, 56), 'leather_dark': (90, 62, 44),
    'gold': (220, 184, 98), 'gold_dark': (158, 124, 66),
    'paper': (234, 224, 198), 'pearl': (228, 226, 214),
}
# Cloth roles keep the game's names (cloth, cloth_light, shade, accent, hood*)
# so armour recolouring keeps working once they move into the game.
CLASSES = {
    'archer': dict(title='Archer', eye=(236, 240, 200),
        hood=(112, 144, 96), hood_b=(104, 136, 88), hood_c=(124, 156, 106), hood_dark=(82, 108, 72),
        cloth=(216, 208, 184), cloth_light=(232, 226, 206), shade=(180, 172, 150),
        accent=(160, 202, 84), accent_dark=(122, 162, 64)),
    'wizard': dict(title='Wizard', eye=(255, 214, 120),
        hat=(64, 66, 126), hat_b=(72, 74, 138), hat_dark=(46, 48, 94),
        cloth=(78, 86, 156), cloth_light=(100, 110, 182), shade=(54, 58, 110),
        accent=(222, 196, 122), accent_dark=(172, 146, 86), star=(250, 232, 150)),
    'priest': dict(title='Priest', eye=(190, 226, 255),
        hood=(228, 222, 204), hood_b=(220, 214, 194), hood_c=(238, 234, 216), hood_dark=(192, 186, 166),
        cloth=(64, 68, 74), cloth_light=(82, 86, 94), shade=(48, 52, 58),
        accent=(164, 202, 106), accent_dark=(124, 160, 78)),
    'alchemist': dict(title='Alchemist', eye=(255, 198, 122),
        hood=(72, 136, 124), hood_b=(64, 126, 114), hood_c=(82, 148, 134), hood_dark=(50, 100, 92),
        cloth=(72, 136, 124), cloth_light=(94, 160, 144), shade=(50, 100, 92),
        accent=(196, 148, 72), accent_dark=(150, 110, 56), glass=(132, 198, 192), potion=(152, 222, 112)),
    'merrow': dict(title='Merrow', eye=(150, 240, 235),
        hood=(76, 142, 164), hood_b=(68, 130, 152), hood_c=(86, 156, 176), hood_dark=(54, 104, 126),
        cloth=(84, 152, 152), cloth_light=(106, 178, 174), shade=(58, 112, 118),
        accent=(228, 226, 214), accent_dark=(192, 190, 178), fin=(122, 198, 198), fin_dark=(92, 162, 168)),
}
VARIANTS = {'hood': ['hood', 'hood', 'hood_b', 'hood_c'], 'hat': ['hat', 'hat', 'hat_b'],
            'pants': ['pants', 'pants_b'], 'void': ['void', 'void', 'void_b']}
GLOW = {'eye', 'potion', 'star_glow'}


def box(v, x0, x1, y0, y1, z0, z1, c):
    """Fills the half-open box [x0,x1) x [y0,y1) x [z0,z1)."""
    for x in range(x0, x1):
        for y in range(y0, y1):
            for z in range(z0, z1):
                v[(x, y, z)] = c


def clear(v, x0, x1, y0, y1, z0, z1):
    for x in range(x0, x1):
        for y in range(y0, y1):
            for z in range(z0, z1):
                v.pop((x, y, z), None)


def blob(v, cx, cy, cz, a, b, c, colour, power=2.6, y_min=None):
    """A rounded box (superellipsoid) of voxels: hoods and caps."""
    for x in range(int(cx - a) - 1, int(cx + a) + 2):
        for y in range(int(cy - b) - 1, int(cy + b) + 2):
            for z in range(int(cz - c) - 1, int(cz + c) + 2):
                if y_min is not None and y < y_min: continue
                px, py, pz = x + 0.5 - cx, y + 0.5 - cy, z + 0.5 - cz
                if abs(px / a) ** power + abs(py / b) ** power + abs(pz / c) ** power <= 1.0:
                    v[(x, y, z)] = colour


# --- Shared pieces ----------------------------------------------------------------

def torso(v, top, belt, buckle=None):
    """Chest from the hips to the neck, with a belt at the waist."""
    box(v, -3, 3, HIP, NECK, -2, 2, top)
    box(v, -3, 3, HIP + 1, HIP + 2, -2, 2, belt)
    if buckle: box(v, -1, 1, HIP + 1, HIP + 2, -3, -2, buckle)


def tunic_hem(v, colour, trim=None):
    """A hem row round the top of the thighs (a ring: the legs show inside)."""
    box(v, -3, 3, HIP - 1, HIP, -2, 2, colour)
    clear(v, -2, 2, HIP - 1, HIP, -1, 1)
    if trim: box(v, -3, 3, HIP - 1, HIP, -2, -1, trim)


def robe(v, hem, cloth, shade, trim, panel=None):
    """A straight robe from the hips to `hem`, the torso's width: a one-voxel
    wall with the legs (a little slimmer) striding inside it."""
    for y in range(hem, HIP):
        box(v, -3, 3, y, y + 1, -2, 2, cloth)
        clear(v, -2, 2, y, y + 1, -1, 1)
        box(v, -3, -2, y, y + 1, -2, 2, shade)
        box(v, 2, 3, y, y + 1, -2, 2, shade)
        if panel: box(v, -1, 1, y, y + 1, -2, -1, panel)
    for x in range(-3, 3):
        v[(x, hem, -2)] = trim
        v[(x, hem, 1)] = trim
    v[(-3, hem, -1)] = v[(-3, hem, 0)] = v[(2, hem, -1)] = v[(2, hem, 0)] = trim


def yoke(v, colour, edge):
    """The back cape's top: over both shoulders and round the neck."""
    box(v, -5, 5, NECK - 1, NECK + 1, -3, 4, colour)
    clear(v, -2, 2, NECK, NECK + 1, -2, 2)              # the neck
    for x, z in [(-5, -3), (4, -3), (-5, 3), (4, 3)]:
        v.pop((x, NECK, z), None)
    box(v, -5, 5, NECK - 1, NECK, -3, -2, edge)


def shoulder_drape(v, colour, edge):
    """The shoulder cape's top: folded over the left shoulder, a strap across."""
    box(v, -5, -1, NECK - 2, NECK + 1, -3, 4, colour)
    for x, z in [(-5, -3), (-5, 3)]:
        v.pop((x, NECK, z), None)
    box(v, -5, -1, NECK - 2, NECK - 1, -3, -2, edge)
    for i in range(5):                                  # strap to the right hip
        v[(-1 + i, NECK - 1 - i, -3)] = 'leather_dark'
        v[(-1 + i, NECK - 1 - i, 2)] = 'leather_dark'


def hood(v, colour, rim, depth_shift=0.3):
    """A rounded hood on the head (y from the neck pivot), with a deep shadowed
    opening and two small soft eyes: no mouth or nose."""
    blob(v, 0, 3.95, depth_shift, 3.6, 3.1, 3.75, colour, power=4.0, y_min=1)
    box(v, -2, 2, 0, 1, -2, 2, colour + '_dark' if colour == 'hood' else colour)   # neck plug
    front = min(z for (x, y, z) in v if y == 3 and x == 0)
    clear(v, -2, 2, 2, 5, front, front + 2)
    box(v, -2, 2, 2, 5, front + 2, front + 3, 'void')
    v[(-2, 3, front + 2)] = 'eye'
    v[(1, 3, front + 2)] = 'eye'
    for x in range(-2, 2):                              # a soft brow over the opening
        v[(x, 5, front)] = rim
    return front


def arm_parts(sleeve, cuff):
    upper, forearm, hand = {}, {}, {}
    box(upper, -1, 1, -2, 0, -1, 1, sleeve)
    box(forearm, -1, 1, -2, 0, -1, 1, sleeve)
    box(forearm, -1, 1, -2, -1, -1, 1, cuff)
    # A mitten round an empty centre column: shafts pass through it.
    box(hand, -1, 2, -1, 1, -1, 2, 'leather_dark')
    hand.pop((0, -1, 0)); hand.pop((0, 0, 0))
    return {'upper_arm': upper, 'forearm': forearm, 'hand': hand}


def legs(pants, boot, webbed=False):
    """Thigh (hip to knee, 3) and shin with boot (knee to floor, 3)."""
    thigh, shin = {}, {}
    box(thigh, -1, 2, -3, 0, -1, 2, pants)
    box(shin, -1, 2, -1, 0, -1, 2, pants)
    box(shin, -1, 2, -3, -1, -1, 2, boot)
    box(shin, -1, 2, -3, -2, -2, -1, boot)              # toe
    box(shin, -1, 2, -3, -2, -1, 2, 'boot_dark')        # sole
    if webbed: box(shin, -2, 3, -3, -2, -3, -1, boot)
    return thigh, shin


def cape_pixels(width, length, colour, edge, tail=0, loop=False):
    """The cloth cape as a pixel grid (rows top down, one pixel per voxel):
    `width` wide at the top, a pixel wider each side below row 3, with a
    stepped hem. None where it is cut away."""
    w = width + 2
    rows = [[None] * w for _ in range(length + 3)]
    for x in range(w):
        inner = loop or 1 <= x <= width   # a mantle round the neck has no cut-away corners
        drop = (1 if w // 3 <= x < w * 2 // 3 else 0) + (tail if x in (w // 2 - 1, w // 2) else 0) + (x % 3 == 1)
        if not inner: drop = min(drop, 1) - 1
        bottom = length + drop
        for y in range(bottom):
            if not inner and y < 3: continue
            rows[y][x] = edge if y == bottom - 1 else colour
    return rows


# --- The five ----------------------------------------------------------------------

def archer():
    body, head, quiver = {}, {}, {}
    torso(body, 'cloth', 'leather', 'gold')
    tunic_hem(body, 'shade')
    # The quiver, flat on the right of the back: its own part, so space gear
    # (the jetpack) can take it off.
    box(quiver, 1, 3, HIP - 1, NECK - 1, 2, 4, 'leather')
    box(quiver, 1, 3, HIP - 1, HIP, 2, 4, 'leather_dark')
    box(quiver, 1, 3, NECK - 1, NECK + 1, 2, 4, 'paper')  # fletching, below the hood
    quiver[(1, NECK, 3)] = 'accent'
    front = hood(head, 'hood', 'hood_c')
    box(head, -1, 1, 5, 7, 4, 5, 'hood')                  # the hoodie's point flops back
    box(head, -1, 1, 3, 5, 5, 6, 'hood_dark')
    return dict(body=body, head=head, quiver=quiver, cape=('accent', 'accent_dark', 8, 9, 1),
                legs=legs('pants', 'boot'), arms=arm_parts('hood', 'leather'))


def wizard():
    body, head, hat, tip = {}, {}, {}, {}
    torso(body, 'cloth', 'accent', 'accent')
    robe(body, 2, 'cloth', 'shade', 'accent', panel='shade')
    box(body, -1, 1, HIP + 2, NECK - 1, -3, -2, 'shade')  # robe seam
    body[(0, HIP + 3, -3)] = 'accent'
    # Under the hat only shadow and two warm eyes (cozy, not an old man).
    blob(head, 0, 2.7, 0, 3.0, 2.6, 3.0, 'void', y_min=0)
    head[(-2, 3, -3)] = 'eye'
    head[(1, 3, -3)] = 'eye'
    # A big soft hat: brim, crown, band and a star; the tip is its own part.
    blob(hat, 0, 0.5, -0.4, 5.0, 0.5, 4.6, 'hat_dark', power=2.2)
    box(hat, -3, 3, 1, 3, -3, 3, 'hat')
    box(hat, -3, 3, 1, 2, -3, 3, 'accent')                # band
    hat[(0, 1, -4)] = 'gold'                              # buckle
    box(hat, -2, 2, 3, 5, -2, 2, 'hat')
    box(tip, -1, 1, 0, 2, -1, 1, 'hat')
    box(tip, -1, 1, 2, 3, 0, 2, 'hat_b')
    box(tip, 0, 1, 3, 4, 1, 3, 'hat_dark')
    tip[(1, 1, -1)] = 'star'
    return dict(body=body, head=head, hat=hat, hat_tip=tip, cape=('shade', 'accent', 8, 10, 0),
                legs=legs('shade', 'boot'), arms=arm_parts('cloth', 'accent'))


def priest():
    body, head = {}, {}
    torso(body, 'hood', 'accent', 'gold')
    robe(body, 2, 'cloth', 'shade', 'accent', panel='hood_dark')
    box(body, -1, 1, HIP + 2, HIP + 4, -3, -2, 'gold')    # sun clasp
    body[(0, HIP + 2, -3)] = 'paper'
    hood(head, 'hood', 'accent')
    box(head, -1, 1, 7, 8, -2, 2, 'hood')                 # the cowl's soft peak
    head[(0, 5, -4)] = 'gold'                             # circlet star
    return dict(body=body, head=head, cape=('hood', 'accent', 8, 10, 0),
                legs=legs('shade', 'boot'), arms=arm_parts('hood', 'accent'))


def alchemist():
    body, head = {}, {}
    torso(body, 'cloth', 'leather', 'gold')
    tunic_hem(body, 'leather')
    box(body, -1, 1, HIP, NECK - 1, -3, -2, 'leather')    # apron
    box(body, -5, -3, HIP - 1, HIP + 2, -2, 2, 'leather_dark')  # satchel on the left hip
    body[(-5, HIP + 1, -2)] = 'gold'
    for x in (-3, 2):                                     # vials on the belt
        body[(x, HIP + 1, -3)] = 'glass'
        body[(x, HIP + 2, -3)] = 'potion'
    hood(head, 'hood', 'hood_c')
    blob(head, 0, 7.2, 0.4, 3.7, 0.9, 3.7, 'leather', power=3.0)   # a soft, flat beret
    head[(0, 8, 0)] = 'gold'
    for x in (-3, 1):                                     # goggles pushed up on the beret
        box(head, x, x + 2, 7, 8, -5, -4, 'gold')
        head[(x, 7, -5)] = 'glass'
    return dict(body=body, head=head, cape=('shade', 'hood_dark', 6, 7, 0),
                legs=legs('pants', 'boot'), arms=arm_parts('cloth', 'leather'))


def merrow():
    body, head = {}, {}
    torso(body, 'cloth', 'shade', 'accent')
    tunic_hem(body, 'shade', trim='fin')
    for x in range(-3, 3):                                # scales down the chest
        for y in range(HIP + 2, NECK):
            if (x + y) % 3 == 0: body[(x, y, -2)] = 'cloth_light'
    hood(head, 'hood', 'hood_c')
    for side in (-1, 1):                                  # side fins, thin and swept back
        x = -5 if side < 0 else 4
        for i, (y0, y1) in enumerate([(3, 6), (3, 7), (4, 7)]):
            box(head, x, x + 1, y0, y1, i, i + 1, 'fin' if i < 2 else 'fin_dark')
    for z in range(-1, 4):                                # crest along the top
        head[(0, 7, z)] = 'fin'
        if z >= 1: head[(0, 8, z)] = 'fin_dark'
    return dict(body=body, head=head, cape=('fin', 'fin_dark', 8, 9, 1),
                legs=legs('shade', 'fin', webbed=True), arms=arm_parts('cloth', 'fin'))


# --- Writing ------------------------------------------------------------------------

def bounds(v):
    lo = tuple(min(p[i] for p in v) for i in range(3))
    size = tuple(max(p[i] for p in v) - lo[i] + 1 for i in range(3))
    return lo, size


def write_vox(path, v, palette, lo, size):
    names = list(palette)
    index = {c: i + 1 for i, c in enumerate(names)}
    xyzi = bytearray(struct.pack('<I', len(v)))
    for (x, y, z), c in v.items():
        xyzi.extend((z - lo[2], x - lo[0], y - lo[1], index[c]))
    rgba = b''.join(bytes((*palette[names[i]], 255)) if i < len(names) else bytes((0, 0, 0, 255)) for i in range(256))
    def chunk(k, data): return k + struct.pack('<II', len(data), 0) + data
    children = chunk(b'SIZE', struct.pack('<III', size[2], size[0], size[1])) + chunk(b'XYZI', xyzi) + chunk(b'RGBA', rgba)
    path.write_bytes(b'VOX ' + struct.pack('<I', 150) + b'MAIN' + struct.pack('<II', 0, len(children)) + children)


def write_png(path, rows, palette):
    """RGBA PNG from a pixel grid of palette names (None: transparent)."""
    raw = b''
    for row in rows:
        raw += b'\0' + b''.join(bytes((*palette[c], 255)) if c else b'\0\0\0\0' for c in row)
    def chunk(k, data):
        return struct.pack('>I', len(data)) + k + data + struct.pack('>I', zlib.crc32(k + data) & 0xffffffff)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', len(rows[0]), len(rows), 8, 6, 0, 0, 0))
    path.write_bytes(png + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def textured(v, seed):
    rnd = random.Random(seed)
    return {p: (rnd.choice(VARIANTS[c]) if c in VARIANTS else c) for p, c in v.items()}


def save(name, builder):
    spec = dict(CLASSES[name])
    title = spec.pop('title')
    palette = dict(COMMON); palette.update(spec)
    art = builder()
    colour, edge, width, length, tail = art['cape']
    # No voxels on the shoulders: the cloth itself lies over them (HeroCape).
    body_back, body_shoulder = dict(art['body']), dict(art['body'])
    thigh, shin = art['legs']
    parts = {'body': body_back, 'body_shoulder': body_shoulder, 'head': art['head'], 'thigh': thigh, 'shin': shin}
    parts.update(art['arms'])
    if 'hat' in art: parts['hat'] = art['hat']; parts['hat_tip'] = art['hat_tip']
    if 'quiver' in art: parts['quiver'] = art['quiver']
    folder = OUT / name
    folder.mkdir(parents=True, exist_ok=True)
    reference = folder / 'reference'
    reference.mkdir(exist_ok=True)
    rig = {'voxel_size': UNIT, 'facing': '-Z', 'right_hand': '+X', 'title': title, 'parts': {}, 'limbs': {}}
    # Shifts the preview found for parts edited in a voxel editor (kept below).
    old = json.loads((folder / 'rig.json').read_text()) if (folder / 'rig.json').exists() else {}
    for label, v in parts.items():
        v = textured(v, zlib.crc32(f'{name}/{label}'.encode()))  # the same noise every run
        lo, size = bounds(v)
        rig['parts'][label] = {'frame_min': list(lo)}
        if 'offsets' in old.get('parts', {}).get(label, {}): rig['parts'][label]['offsets'] = old['parts'][label]['offsets']
        for suffix, voxels in (('', {p: c for p, c in v.items() if c not in GLOW}),
                               ('_glow', {p: c for p, c in v.items() if c in GLOW})):
            if not voxels: continue
            if suffix: rig['parts'][label]['glow'] = True
            target, copy = folder / f'{label}{suffix}.vox', reference / f'{label}{suffix}.vox'
            # A part edited in a voxel editor (it no longer matches the copy this
            # script made) is kept; --force replaces it.
            if target.exists() and copy.exists() and target.read_bytes() != copy.read_bytes() and '--force' not in sys.argv:
                print('  kept edited', target.relative_to(ROOT))
                continue
            write_vox(target, voxels, palette, lo, size)
            shutil.copyfile(target, copy)
    L = rig['limbs']
    L['body'] = {'part': 'body', 'name': 'Body', 'pivot': [0, 0, 0]}
    L['body_shoulder'] = {'part': 'body_shoulder', 'name': 'BodyShoulder', 'pivot': [0, 0, 0]}
    L['head'] = {'part': 'head', 'name': 'Head', 'pivot': [0, NECK, 0]}
    if 'quiver' in parts:
        L['quiver'] = {'part': 'quiver', 'name': 'Quiver', 'pivot': [0, 0, 0]}
    if 'hat' in parts:
        L['hat'] = {'part': 'hat', 'name': 'Hat', 'parent': 'head', 'pivot': [0, 5, 0]}
        L['hat_tip'] = {'part': 'hat_tip', 'name': 'HatTip', 'parent': 'hat', 'pivot': [0, 5, 0]}
    slim = [.86, 1, .86]  # thighs and shins a little slimmer than the hips: no shared faces
    for side, x in (('l', -3.9), ('r', 3.9)):
        S = side.upper()
        # Flush with the top of the shoulder and tucked a hair into the chest:
        # attached, without faces on the chest's plane.
        L['arm_' + side] = {'part': 'upper_arm', 'name': 'Arm' + S, 'pivot': [x, NECK - 0.1, 0], 'mesh_scale': [.95, 1.25, .95]}
        L['forearm_' + side] = {'part': 'forearm', 'name': 'Forearm' + S, 'parent': 'arm_' + side, 'pivot': [0, -2.5, 0],
                                'mesh_scale': [.88, 1.25, .8]}
        L['hand_' + side] = {'part': 'hand', 'name': 'LeftHand' if side == 'l' else 'RightHand', 'parent': 'forearm_' + side,
                             'pivot': [0, -3, 0], 'mesh_scale': [.7, .7, .7], 'mesh_offset': [-.35, 0, -.35]}
        L['leg_' + side] = {'part': 'thigh', 'name': 'Leg' + S, 'pivot': [-1.5 if side == 'l' else 1.5, HIP, 0],
                            'mesh_scale': slim, 'mesh_offset': [-.43, 0, -.43]}
        L['shin_' + side] = {'part': 'shin', 'name': 'Shin' + S, 'parent': 'leg_' + side, 'pivot': [0, -3, 0],
                             'mesh_scale': slim, 'mesh_offset': [-.43, 0, -.43]}
    write_png(folder / 'cape.png', cape_pixels(width + 6, length, colour, edge, tail, loop=True), palette)  # round the whole neck
    write_png(folder / 'shoulder_cape.png', cape_pixels(width + 2, length, colour, edge, tail), palette)
    rig['capes'] = {'back': {'image': 'cape.png', 'body': 'body'}, 'shoulder': {'image': 'shoulder_cape.png', 'body': 'body_shoulder'}}
    (folder / 'rig.json').write_text(json.dumps(rig, indent=1) + '\n')
    (folder / 'palette.json').write_text(json.dumps(palette, indent=1) + '\n')
    return {'id': name, 'title': title, 'folder': 'characters/' + name}


if __name__ == '__main__':
    # --only archer,wizard rebuilds just those classes (edited parts are kept either way).
    only = next((a.split('=', 1)[1].split(',') for a in sys.argv if a.startswith('--only=')), None)
    classes = (('archer', archer), ('wizard', wizard), ('priest', priest), ('alchemist', alchemist), ('merrow', merrow))
    made = [save(n, f) if not only or n in only else
            {'id': n, 'title': CLASSES[n]['title'], 'folder': 'characters/' + n} for n, f in classes]
    (OUT / 'next_manifest.json').write_text(json.dumps(made, indent=1) + '\n')
    print('characters:', ', '.join(m['title'] for m in made))
