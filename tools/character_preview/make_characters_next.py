#!/usr/bin/env python3
"""Preview art for the next five player characters (not used by the game).

Writes characters_next/<class>/: one .vox per rig part (and a _glow.vox for the
lit voxels), rig.json (part pivots and parents) and palette.json. The preview
scene (tools/character_preview/preview.tscn) builds and animates them, holding
the game's real weapons from characters/equipment.

Same scale and axes as the game's player rigs: 0.1125 m voxels, +Y up, -Z
forward (the face side), +X right; shoulders at X +-4 / Y 9, hips at Y 4.
New parts: a separate Head (looks around and down), Hat/HatTip (bobs), and a
two-piece Mantle (sways behind). Skirts flare toward the hem so the legs swing
inside them instead of through them.
"""
import json, random, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'characters_next'
UNIT = 1.8 / 16

COMMON = {
    'void': (20, 22, 28), 'void_b': (28, 30, 38),
    'glove': (74, 62, 52), 'boot': (70, 52, 40), 'boot_dark': (48, 36, 30),
    'pants': (66, 64, 62), 'pants_b': (58, 56, 56),
    'leather': (118, 82, 54), 'leather_dark': (86, 60, 42),
    'silver': (200, 206, 200), 'silver_dark': (150, 158, 154),
    'gold': (218, 182, 96), 'gold_dark': (156, 122, 64),
    'wood': (124, 88, 58), 'paper': (232, 222, 196),
}
# Each class: cloth roles keep the game's names (cloth, cloth_light, shade,
# accent, hood*) so armour recolouring keeps working once they move in.
CLASSES = {
    'archer': dict(title='Archer', eye=(236, 240, 200),
        hood=(110, 142, 94), hood_b=(100, 132, 86), hood_c=(122, 152, 102), hood_dark=(80, 106, 70),
        cloth=(214, 206, 182), cloth_light=(232, 226, 204), shade=(178, 170, 148),
        accent=(158, 200, 82), accent_dark=(120, 160, 62)),
    'wizard': dict(title='Wizard', eye=(255, 214, 120),
        hat=(62, 64, 124), hat_b=(70, 72, 136), hat_dark=(44, 46, 92),
        cloth=(76, 84, 154), cloth_light=(98, 108, 180), shade=(52, 56, 108),
        accent=(222, 196, 120), accent_dark=(170, 144, 84), star=(250, 232, 150)),
    'priest': dict(title='Priest', eye=(190, 226, 255),
        hood=(228, 222, 202), hood_b=(218, 212, 192), hood_c=(236, 232, 214), hood_dark=(190, 184, 164),
        cloth=(62, 66, 72), cloth_light=(80, 84, 92), shade=(46, 50, 56),
        accent=(162, 200, 104), accent_dark=(122, 158, 76)),
    'alchemist': dict(title='Alchemist', eye=(255, 196, 120),
        hood=(70, 134, 122), hood_b=(62, 124, 112), hood_c=(80, 146, 132), hood_dark=(48, 98, 90),
        cloth=(70, 134, 122), cloth_light=(92, 158, 142), shade=(48, 98, 90),
        accent=(176, 104, 70), accent_dark=(140, 80, 54), glass=(130, 196, 190), potion=(150, 220, 110)),
    'merrow': dict(title='Merrow', eye=(150, 240, 235),
        hood=(74, 140, 162), hood_b=(66, 128, 150), hood_c=(84, 154, 174), hood_dark=(52, 102, 124),
        cloth=(82, 150, 150), cloth_light=(104, 176, 172), shade=(56, 110, 116),
        accent=(226, 224, 210), accent_dark=(190, 188, 176), fin=(120, 196, 196), fin_dark=(90, 160, 166)),
}
# Voxels of a base colour pick one of its shades, so cloth reads woven, not flat.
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


# --- Shared pieces ---------------------------------------------------------------

def torso(v, top, belt, trim=None):
    """Chest y 4..9 with a belt, and a collar ring."""
    box(v, -3, 3, 4, 9, -2, 2, top)
    box(v, -3, 3, 4, 5, -2, 2, belt)
    if trim: box(v, -1, 1, 4, 5, -3, -2, trim)


HIP = 6      # hips (leg pivots); the body above is built at hip 4 and raised 2


def skirt(v, hem, cloth, shade, trim=None, open_front=None):
    """Below the hips. A tunic (hem at the hips) only adds a hem row; a robe
    (lower hem) is a straight one-voxel wall a voxel clear of the legs, which
    stride less under it, so they never come through."""
    if hem >= HIP - 1:
        box(v, -3, 3, HIP - 1, HIP, -2, 2, shade)       # tunic hem over the trousers
        clear(v, -2, 2, HIP - 1, HIP, -1, 1)
        if trim: box(v, -3, 3, HIP - 1, HIP, -2, -1, trim)
        return
    for y in range(hem, HIP):
        x0, x1, z0, z1 = -4, 4, -3, 3
        box(v, x0, x1, y, y + 1, z0, z1, cloth)
        box(v, x0, x0 + 1, y, y + 1, z0, z1, shade)
        box(v, x1 - 1, x1, y, y + 1, z0, z1, shade)
        clear(v, x0 + 1, x1 - 1, y, y + 1, z0 + 1, z1 - 1)
        if open_front: box(v, -1, 1, y, y + 1, z0, z0 + 1, open_front)
    if trim:
        box(v, -4, 4, hem, hem + 1, -3, 3, trim)
        clear(v, -3, 3, hem, hem + 1, -2, 2)


def raise_body(v):
    """The body is drawn with its hips at y 4; lift everything there and above
    to the real hips (HIP), leaving room for longer legs."""
    return {(x, y + HIP - 4 if y >= 4 else y, z): c for (x, y, z), c in v.items()}


def shadow_face(v, rim, z_front=-3):
    """A hood's opening: a brim standing a voxel proud round a deep shadow with
    two small soft eyes. No mouth or nose."""
    clear(v, -2, 2, 1, 4, z_front, z_front + 2)
    box(v, -2, 2, 1, 4, z_front + 2, z_front + 3, 'void')
    v[(-2, 2, z_front + 2)] = 'eye'
    v[(1, 2, z_front + 2)] = 'eye'
    box(v, -3, 3, 4, 5, z_front - 1, z_front, rim)      # brim over the brow
    box(v, -3, -2, 1, 4, z_front - 1, z_front, rim)
    box(v, 2, 3, 1, 4, z_front - 1, z_front, rim)


def soften(v, x0, x1, y0, y1, z0, z1):
    """Round a block: drop its four vertical edges and its top edge ring."""
    for y in range(y0, y1):
        for x, z in ((x0, z0), (x0, z1 - 1), (x1 - 1, z0), (x1 - 1, z1 - 1)):
            v.pop((x, y, z), None)
    round_top(v, y1 - 1, x0, x1, z0, z1)


def round_top(v, y, x0, x1, z0, z1):
    """Bevel the top layer's edge so a hood reads soft rather than boxy."""
    for x in range(x0, x1):
        for z in range(z0, z1):
            if x in (x0, x1 - 1) or z in (z0, z1 - 1):
                v.pop((x, y, z), None)


def arm_parts(sleeve, cuff):
    upper, forearm = {}, {}
    box(upper, -1, 1, -2, 0, -1, 1, sleeve)
    box(upper, -1, 1, 0, 1, -1, 1, sleeve)   # shoulder cap
    box(forearm, -1, 1, -2, 0, -1, 1, sleeve)
    box(forearm, -1, 1, -2, -1, -1, 1, cuff)
    hand = {}
    # A mitten round an empty centre column: shafts pass through it.
    box(hand, -1, 2, -1, 1, -1, 2, 'leather_dark')
    hand.pop((0, -1, 0)); hand.pop((0, 0, 0))
    return {'upper_arm': upper, 'forearm': forearm, 'hand': hand}


def leg_part(pants, boot, webbed=False):
    v = {}
    box(v, -1, 2, -4, 0, -1, 2, pants)
    box(v, -1, 2, -6, -3, -1, 2, boot)
    box(v, -1, 2, -6, -4, -2, -1, boot)        # toe
    box(v, -1, 2, -6, -5, -2, 2, 'boot_dark')  # sole
    if webbed:
        box(v, -2, 3, -6, -5, -3, -1, boot)
    return v


def jagged_mantle(width, length, colour, edge, seed, tail=0):
    """A cape hanging below its pivot (y 0 down), one voxel thick, in two hinged
    pieces. The lower piece flares a voxel each side and ends in a stepped pixel
    hem, like the capes in the launch art."""
    rnd = random.Random(seed)
    upper, lower = {}, {}
    half = width // 2
    split = 3
    for x in range(-half, half):
        for y in range(0, -split, -1):
            upper[(x, y, 0)] = colour
    for x in range(-half - 1, half + 1):
        drop = rnd.choice([0, 0, 1, 1, 2]) + (tail if x in (-1, 0) else 0)
        if x in (-half - 1, half): drop = min(drop, 1) - 1   # the flared corners stay shorter
        bottom = -(length - split) - drop
        for y in range(0, bottom, -1):
            lower[(x, y, 0)] = edge if y <= bottom + 1 else colour
    return upper, lower


def cape_pixels(width, length, colour, edge, seed, tail=0, ragged=False):
    """The cape as a pixel grid (rows top down, one pixel per voxel): the top
    `width` wide, flaring a pixel each side below row 3, with a stepped hem.
    None where it is cut away."""
    rnd = random.Random(seed)
    w = width + 2
    rows = [[None] * w for _ in range(length + 3)]
    for x in range(w):
        inner = 1 <= x <= width
        drop = rnd.choice([0, 0, 1, 1, 2] if not ragged else [0, 1, 2, 3]) + (tail if x in (w // 2 - 1, w // 2) else 0)
        if not inner: drop = min(drop, 1) - 1
        bottom = length + drop
        for y in range(bottom):
            if not inner and y < 3: continue
            rows[y][x] = edge if y >= bottom - 2 else colour
    return rows


def write_png(path, rows, palette):
    """RGBA PNG from a pixel grid of palette names (None: transparent)."""
    import zlib
    h, w = len(rows), len(rows[0])
    raw = b''
    for row in rows:
        raw += b'\0' + b''.join(bytes((*palette[c], 255)) if c else b'\0\0\0\0' for c in row)
    def chunk(k, data):
        return struct.pack('>I', len(data)) + k + data + struct.pack('>I', zlib.crc32(k + data) & 0xffffffff)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
    path.write_bytes(png + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def yoke(v, colour, edge=None):
    """Where the cape lies over the shoulders: `yoke` round the neck for the
    back cape, `shoulder_yoke` over the left shoulder for the shoulder cape.
    Drawn into v['yoke'] / v['shoulder_yoke'] (rig parts riding with the body,
    so they never lift off the shoulders), at hip-4 heights like the body."""
    full, side = {}, {}
    box(full, -5, 5, 8, 10, -3, 4, colour)
    clear(full, -3, 3, 9, 10, -2, 3)                    # room for the neck
    for c in [(-5, -3), (4, -3), (-5, 3), (4, 3)]:
        full.pop((c[0], 9, c[1]), None)
    if edge: box(full, -5, 5, 8, 9, -3, -2, edge)
    box(side, -5, -2, 8, 10, -3, 4, colour)             # over the left shoulder
    box(side, -2, 3, 8, 9, 2, 4, colour)                # across the shoulder blades
    side.pop((-5, 9, -3), None); side.pop((-5, 9, 3), None)
    if edge: box(side, -5, -2, 8, 9, -3, -2, edge)
    v['yoke'] = full
    v['shoulder_yoke'] = side


# --- The five ----------------------------------------------------------------------

def archer():
    body, head, hat, extra = {}, {}, {}, {}
    torso(body, 'cloth', 'leather', 'gold')
    skirt_args = dict(hem=HIP - 1, cloth='cloth', shade='shade')
    yoke(extra, 'accent', 'accent_dark')                 # the lime cape over the shoulders
    box(body, -3, -1, 5, 8, -3, -2, 'accent')           # a scarf tail hanging in front
    body[(-3, 4, -3)] = 'accent_dark'
    box(body, 1, 3, 4, 10, 2, 4, 'leather')             # quiver
    box(body, 1, 3, 10, 12, 2, 4, 'paper')              # fletching
    body[(1, 11, 3)] = 'accent'
    # Hoodie: soft, rounded, with a little point that flops back.
    box(head, -4, 4, 0, 7, -3, 4, 'hood')
    soften(head, -4, 4, 0, 7, -3, 4)
    box(head, -4, 4, 0, 1, -3, 4, 'hood_dark')
    box(head, -1, 1, 4, 6, 4, 5, 'hood')                # the hoodie's point flops back
    box(head, -1, 1, 2, 4, 5, 6, 'hood_dark')
    shadow_face(head, 'hood_c')
    mantle = dict(width=8, length=9, colour='accent', edge='accent_dark', seed=1, tail=1)
    return dict(extra=extra, skirt=skirt_args, body=body, head=head, mantle=mantle, legs=leg_part('pants', 'boot'),
                arms=arm_parts('hood', 'leather'))


def wizard():
    body, head, hat, tip, extra = {}, {}, {}, {}, {}
    torso(body, 'cloth', 'accent', 'accent')
    skirt_args = dict(hem=2, cloth='cloth', shade='shade', trim='accent')
    yoke(extra, 'shade', 'accent')                       # mantle over the shoulders
    box(body, -3, 3, 9, 10, -3, -2, 'cloth_light')      # high collar
    box(body, -1, 1, 5, 8, -3, -2, 'shade')             # robe seam
    body[(0, 6, -3)] = 'accent'
    # Under the hat only shadow and two warm eyes (cozy, not an old man).
    box(head, -3, 3, 0, 6, -3, 3, 'void')
    head[(-2, 3, -3)] = 'eye'
    head[(1, 3, -3)] = 'eye'
    # A big soft hat: brim, crown, band and a star; the tip is its own part.
    box(hat, -5, 5, 0, 1, -5, 4, 'hat_dark')
    for c in [(-5, -5), (4, -5), (-5, 3), (4, 3)]:
        hat.pop((c[0], 0, c[1]), None)
    box(hat, -3, 3, 1, 3, -3, 3, 'hat')
    box(hat, -3, 3, 1, 2, -3, 3, 'accent')              # band
    hat[(0, 1, -4)] = 'gold'                            # buckle
    box(hat, -2, 2, 3, 5, -2, 2, 'hat')
    box(tip, -1, 1, 0, 2, -1, 1, 'hat')
    box(tip, -1, 1, 2, 3, 0, 2, 'hat_b')
    box(tip, 0, 1, 3, 4, 1, 3, 'hat_dark')
    tip[(1, 1, -1)] = 'star'
    mantle = dict(width=8, length=10, colour='shade', edge='accent', seed=2)
    return dict(extra=extra, skirt=skirt_args, body=body, head=head, hat=hat, hat_tip=tip, mantle=mantle,
                legs=leg_part('shade', 'boot'), arms=arm_parts('cloth', 'accent'))


def priest():
    body, head, extra = {}, {}, {}
    torso(body, 'hood', 'accent', 'gold')
    skirt_args = dict(hem=2, cloth='cloth', shade='shade', trim='accent', open_front='hood_dark')
    yoke(extra, 'hood', 'accent')                        # ivory shawl over the shoulders
    box(body, -4, 4, 7, 8, -3, -2, 'hood')
    box(body, -1, 1, 5, 7, -3, -2, 'gold')              # sun clasp
    body[(0, 5, -3)] = 'paper'
    # A draped cowl, rounder and longer than the archer's hoodie.
    box(head, -4, 4, -1, 7, -3, 5, 'hood')
    soften(head, -4, 4, -1, 7, -3, 5)
    box(head, -1, 1, 7, 8, -3, 2, 'hood')               # the cowl's soft peak
    box(head, -4, 4, -1, 0, -3, 5, 'hood_dark')
    shadow_face(head, 'accent')
    head[(0, 5, -4)] = 'gold'                           # circlet star
    mantle = dict(width=8, length=10, colour='hood', edge='accent', seed=3)
    return dict(extra=extra, skirt=skirt_args, body=body, head=head, mantle=mantle, legs=leg_part('shade', 'boot'),
                arms=arm_parts('hood', 'accent'))


def alchemist():
    body, head, extra = {}, {}, {}
    torso(body, 'cloth', 'leather', 'gold')
    skirt_args = dict(hem=HIP - 1, cloth='cloth', shade='leather')
    box(body, -4, 4, 8, 9, -3, 3, 'accent')             # wool scarf round the neck
    box(body, 1, 3, 6, 8, -3, -2, 'accent')
    # Satchel on the left hip with two lit bottles; vials on the belt.
    box(body, -5, -3, 4, 7, -2, 2, 'leather_dark')
    body[(-5, 6, -2)] = 'gold'
    for x in (-1, 1):
        body[(x, 5, -3)] = 'glass'
        body[(x, 6, -3)] = 'potion'
    box(body, -2, 2, 4, 10, 2, 4, 'leather')            # pack
    # Soft cap with brass goggles, a scarf pulled up: only the eyes show.
    box(head, -4, 4, 0, 6, -3, 4, 'hood')
    soften(head, -4, 4, 0, 6, -3, 4)
    shadow_face(head, 'hood_c')
    box(head, -5, 5, 6, 7, -4, 5, 'leather')            # a wide, flat beret
    soften(head, -5, 5, 6, 7, -4, 5)
    box(head, -3, 3, 7, 8, -3, 3, 'leather')
    box(head, -3, 3, 6, 7, -5, -4, 'gold_dark')         # goggle strap
    for x in (-3, 1):                                   # goggles pushed up on the beret
        box(head, x, x + 2, 6, 7, -5, -4, 'gold')
        head[(x, 6, -5)] = 'glass'
    head[(0, 8, 0)] = 'gold'
    yoke(extra, 'shade', 'hood_dark')
    mantle = dict(width=6, length=7, colour='shade', edge='hood_dark', seed=4)  # coat tails
    return dict(extra=extra, skirt=skirt_args, body=body, head=head, mantle=mantle, legs=leg_part('pants', 'boot'),
                arms=arm_parts('cloth', 'leather'))


def merrow():
    body, head, extra = {}, {}, {}
    torso(body, 'cloth', 'shade', 'accent')
    skirt_args = dict(hem=HIP - 1, cloth='cloth', shade='shade', trim='fin')
    yoke(extra, 'fin', 'fin_dark')
    body[(0, 8, -4)] = 'accent'                         # shell clasp
    # A sea hood: scaled, with fins at the sides and a crest along the top.
    box(head, -4, 4, 0, 7, -3, 4, 'hood')
    soften(head, -4, 4, 0, 7, -3, 4)
    for x in range(-4, 4):
        for y in range(1, 6):
            if (x + y) % 3 == 0: head[(x, y, 2)] = 'hood_dark'
    for side in (-5, 4):
        box(head, side, side + 1, 2, 6, -1, 3, 'fin')
        box(head, side, side + 1, 5, 7, 1, 3, 'fin_dark')
    for z in range(-2, 4):
        head[(0, 7, z)] = 'fin'
        if z >= 0: head[(0, 8, z)] = 'fin_dark'
    shadow_face(head, 'hood_c')
    mantle = dict(width=8, length=9, colour='fin', edge='fin_dark', seed=5, tail=1)
    return dict(extra=extra, skirt=skirt_args, body=body, head=head, mantle=mantle, legs=leg_part('cloth', 'fin', webbed=True),
                arms=arm_parts('cloth', 'fin'))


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


def textured(v, seed):
    rnd = random.Random(seed)
    return {p: (rnd.choice(VARIANTS[c]) if c in VARIANTS else c) for p, c in v.items()}


def save(name, builder):
    spec = dict(CLASSES[name])
    title = spec.pop('title')
    palette = dict(COMMON); palette.update(spec)
    art = builder()
    body = raise_body(art['body'])
    head = art['head']
    if name != 'alchemist':
        # The lowest layer sat inside the yoke (flicker, and a face a voxel long).
        low = min(p[1] for p in head)
        head = {p: c for p, c in head.items() if p[1] > low}
    skirt(body, **art['skirt'])
    parts = {'body': body, 'head': head, 'leg': art['legs']}
    for label, v in art['extra'].items(): parts[label] = raise_body(v)
    parts.update(art['arms'])
    if 'hat' in art: parts['hat'] = art['hat']; parts['hat_tip'] = art['hat_tip']
    folder = OUT / name
    folder.mkdir(parents=True, exist_ok=True)
    rig = {'voxel_size': UNIT, 'facing': '-Z', 'right_hand': '+X', 'title': title, 'parts': {}, 'limbs': {}}
    for i, (label, v) in enumerate(parts.items()):
        v = textured(v, hash((name, label)) & 0xffff)
        lo, size = bounds(v)
        rig['parts'][label] = {'frame_min': list(lo)}
        for suffix, voxels in (('', {p: c for p, c in v.items() if c not in GLOW}),
                               ('_glow', {p: c for p, c in v.items() if c in GLOW})):
            if voxels:
                write_vox(folder / f'{label}{suffix}.vox', voxels, palette, lo, size)
                if suffix: rig['parts'][label]['glow'] = True
    L = rig['limbs']
    L['body'] = {'part': 'body', 'pivot': [0, 0, 0]}
    L['head'] = {'part': 'head', 'name': 'Head', 'pivot': [0, HIP + 5, 0]}
    if 'hat' in parts:
        L['hat'] = {'part': 'hat', 'name': 'Hat', 'parent': 'head', 'pivot': [0, 6, 0]}
        L['hat_tip'] = {'part': 'hat_tip', 'name': 'HatTip', 'parent': 'hat', 'pivot': [0, 5, 0]}
    for label in art['extra']: L[label] = {'part': label, 'name': label.title().replace('_', ''), 'pivot': [0, 0, 0]}
    # Cloth capes (preview: cape_cloth.gd): a back cape and a one-shoulder cape.
    m = art['mantle']
    write_png(folder / 'cape.png', cape_pixels(m['width'], m['length'], m['colour'], m['edge'], m['seed'], m.get('tail', 0)), palette)
    write_png(folder / 'shoulder_cape.png', cape_pixels(m['width'] - 2, m['length'] + 2, m['colour'], m['edge'], m['seed'] + 10, ragged=True), palette)
    rig['capes'] = {'back': {'image': 'cape.png', 'yoke': 'yoke'}, 'shoulder': {'image': 'shoulder_cape.png', 'yoke': 'shoulder_yoke'}}
    for side, x in (('l', -4), ('r', 4)):
        S = side.upper()
        L['arm_' + side] = {'part': 'upper_arm', 'name': 'Arm' + S, 'pivot': [x, HIP + 5, 0], 'mesh_scale': [1, 1.25, 1]}
        L['forearm_' + side] = {'part': 'forearm', 'name': 'Forearm' + S, 'parent': 'arm_' + side, 'pivot': [0, -2.5, 0],
                                'mesh_scale': [.9, 1.25, .8]}
        L['hand_' + side] = {'part': 'hand', 'name': 'LeftHand' if side == 'l' else 'RightHand', 'parent': 'forearm_' + side,
                             'pivot': [0, -3, 0], 'mesh_scale': [.7, .7, .7], 'mesh_offset': [-.35, 0, -.35]}
        L['leg_' + side] = {'part': 'leg', 'name': 'Leg' + S, 'pivot': [-2 if side == 'l' else 1, HIP, 0]}
    (folder / 'rig.json').write_text(json.dumps(rig, indent=1) + '\n')
    (folder / 'palette.json').write_text(json.dumps(palette, indent=1) + '\n')
    return {'id': name, 'title': title, 'folder': 'characters_next/' + name}


if __name__ == '__main__':
    made = [save(n, f) for n, f in (('archer', archer), ('wizard', wizard), ('priest', priest),
                                     ('alchemist', alchemist), ('merrow', merrow))]
    (OUT / 'manifest.json').write_text(json.dumps(made, indent=1) + '\n')
    (OUT / 'README.md').write_text('# Next player characters (preview only)\n\nNot used by the game. Made by '
        '`tools/character_preview/make_characters_next.py`; seen in `tools/character_preview/preview.tscn`.\n')
    print('characters_next:', ', '.join(m['title'] for m in made))
