#!/usr/bin/env python3
"""Turns a Goxel save (.gox, even one named .vox) into a MagicaVoxel .vox.

Goxel's File > Save writes its own format; the game reads MagicaVoxel .vox.
The preview runs this on any characters_next part that starts with "GOX ": the
Goxel file is kept beside it as <part>.gox and the .vox is rewritten in place,
cropped to its voxels (the preview realigns a moved part, see
bevel_mesher.gd edit_offset).

    python3 gox_to_vox.py FILE [FILE...]

The .gox format: chunks (type, length, data, crc). BL16 chunks are PNG images
of 64 x 64 RGBA pixels, one 16 x 16 x 16 block of voxels each (pixel index =
x + 16 y + 256 z); LAYR chunks list the blocks a layer uses with their
positions. Goxel's z is up, as in .vox.
"""
import struct, sys, zlib
from pathlib import Path


def png_rgba(data):
    """Decodes an 8-bit RGBA, non-interlaced PNG (what Goxel writes)."""
    pos, width, height, idat = 8, 0, 0, b''
    while pos < len(data):
        n = struct.unpack('>I', data[pos:pos + 4])[0]
        kind, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        if kind == b'IHDR':
            width, height, depth, colour = struct.unpack('>IIBB', body[:10])
            assert depth == 8 and colour == 6, 'only 8-bit RGBA PNGs'
        elif kind == b'IDAT':
            idat += body
        pos += 12 + n
    raw, stride, rows, prev = zlib.decompress(idat), width * 4, [], bytearray(width * 4)
    for y in range(height):
        f, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - 4] if i >= 4 else 0
            b = prev[i]
            c = prev[i - 4] if i >= 4 else 0
            if f == 1: line[i] = (line[i] + a) & 255
            elif f == 2: line[i] = (line[i] + b) & 255
            elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(bytes(line))
        prev = line
    return b''.join(rows)


def read_gox(data):
    """{(x, y, z): (r, g, b)} of every visible voxel in every layer."""
    pos, blocks, voxels = 8, [], {}
    while pos + 8 <= len(data):
        kind = data[pos:pos + 4]
        n = struct.unpack('<i', data[pos + 4:pos + 8])[0]
        body = data[pos + 8:pos + 8 + n]
        pos += 8 + n + 4  # data, then its crc
        if kind == b'BL16':
            blocks.append(png_rgba(body))
        elif kind == b'LAYR':
            count = struct.unpack('<i', body[:4])[0]
            for k in range(count):
                index, bx, by, bz, _ = struct.unpack('<iiiii', body[4 + k * 20:24 + k * 20])
                pixels = blocks[index]
                for i in range(4096):
                    r, g, b, a = pixels[i * 4:i * 4 + 4]
                    if a > 127:
                        voxels[(bx + i % 16, by + (i // 16) % 16, bz + i // 256)] = (r, g, b)
    return voxels


def write_vox(path, voxels):
    colours = sorted(set(voxels.values()))[:255]
    index = {c: i + 1 for i, c in enumerate(colours)}
    lo = [min(p[i] for p in voxels) for i in range(3)]
    size = [max(p[i] for p in voxels) - lo[i] + 1 for i in range(3)]
    xyzi = bytearray(struct.pack('<I', len(voxels)))
    for (x, y, z), c in voxels.items():
        xyzi.extend((x - lo[0], y - lo[1], z - lo[2], index.get(c, 1)))
    rgba = b''.join(bytes((*colours[i], 255)) if i < len(colours) else bytes((0, 0, 0, 255)) for i in range(256))
    def chunk(k, data): return k + struct.pack('<II', len(data), 0) + data
    children = chunk(b'SIZE', struct.pack('<III', *size)) + chunk(b'XYZI', xyzi) + chunk(b'RGBA', rgba)
    path.write_bytes(b'VOX ' + struct.pack('<I', 150) + b'MAIN' + struct.pack('<II', 0, len(children)) + children)


if __name__ == '__main__':
    for name in sys.argv[1:]:
        path = Path(name)
        data = path.read_bytes()
        if not data.startswith(b'GOX '): continue
        voxels = read_gox(data)
        if not voxels:
            print('empty, left as it is:', path)
            continue
        path.with_suffix('.gox').write_bytes(data)
        write_vox(path, voxels)
        print('converted', path, len(voxels), 'voxels')
