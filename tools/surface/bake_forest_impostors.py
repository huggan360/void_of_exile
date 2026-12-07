#!/usr/bin/env python3
"""Bake 24 directional views of the actual voxel trees on the CPU.

Export palettes with export_forest_models.gd first. This does not start a GPU
renderer, so it can run while the game is being played. The sprites replace
distant geometry; near trees keep their real meshes.
"""
import hashlib
import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "props/surface/forest_impostors"
RESOLUTION = 128
PITCHES = [0, 25, 50]
NORMALS = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)])
CORNERS = np.array([
    [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)],
    [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)],
    [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)],
    [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)],
    [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)],
    [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)],
], dtype=np.float32)


def read_vox(path):
    data = path.read_bytes()
    offset = 20
    while offset < len(data):
        kind = data[offset:offset + 4]
        size = struct.unpack_from("<I", data, offset + 4)[0]
        if kind == b"XYZI":
            count = struct.unpack_from("<I", data, offset + 12)[0]
            raw = np.frombuffer(data, np.uint8, count * 4, offset + 16).reshape(count, 4)
            # VoxelVoxLoader maps file (a,b,c) to Godot (b,c,a).
            return raw[:, [1, 2, 0]].astype(np.int32), raw[:, 3]
        offset += size + 12
    raise ValueError(f"No XYZI in {path}")


def exposed_faces(points, slots, spec):
    # Match the existing half-resolution 3D LOD, including its mesh padding.
    order = np.lexsort((points[:, 0], points[:, 2], points[:, 1]))
    cells = {}
    for i in order:
        cells.setdefault(tuple(points[i] // 2), int(slots[i]))
    offsets = np.array([-spec["size"][0] * .5, 0, -spec["size"][2] * .5]) * spec["voxel"]
    vertices, colors, normals = [], [], []
    palette = np.asarray(spec["colors"], np.float32)
    for p, slot in cells.items():
        xyz = np.asarray(p, np.float32)
        for normal, corners in zip(NORMALS, CORNERS):
            if tuple(xyz.astype(int) + normal) in cells:
                continue
            vertices.append((xyz + corners) * spec["voxel"] * 2 + offsets + spec["voxel"])
            colors.append(palette[slot])
            normals.append(normal)
    return np.asarray(vertices), np.asarray(colors), np.asarray(normals)


def bake(spec):
    points, slots = read_vox(ROOT / spec["source"])
    vertices, colors, normals = exposed_faces(points, slots, spec)
    centers = vertices.mean(axis=1)
    atlas = Image.new("RGBA", (RESOLUTION * 8, RESOLUTION * 3))
    frames = []
    for row, pitch in enumerate(PITCHES):
        phi = math.radians(pitch)
        for column in range(8):
            theta = math.tau * column / 8
            eye = np.array([math.sin(theta) * math.cos(phi), math.sin(phi), math.cos(theta) * math.cos(phi)])
            right = np.array([math.cos(theta), 0, -math.sin(theta)])
            up = np.cross(eye, right)
            visible = normals @ eye > 1e-5
            quads = vertices[visible]
            u, v = quads @ right, quads @ up
            lo = np.array([u.min(), v.min()]) - .12
            hi = np.array([u.max(), v.max()]) + .12
            # Include a transparent guard band against adjacent atlas cells.
            lo -= (hi - lo) * .03
            hi += (hi - lo) * .03
            frames.append([*lo.tolist(), *hi.tolist()])
            screen = np.stack([(u - lo[0]) / (hi[0] - lo[0]), 1 - (v - lo[1]) / (hi[1] - lo[1])], axis=-1)
            screen *= RESOLUTION * 2 - 1
            depth = centers[visible] @ eye
            # Neutral face shading retains the volume; runtime light adds day/night.
            shades = .78 + .22 * np.maximum(normals[visible, 1], 0)
            rgb = np.clip(colors[visible] * shades[:, None], 0, 255).astype(np.uint8)
            tile = Image.new("RGBA", (RESOLUTION * 2, RESOLUTION * 2))
            draw = ImageDraw.Draw(tile)
            for i in np.argsort(depth, kind="stable"):
                draw.polygon([tuple(p) for p in screen[i]], fill=(*map(int, rgb[i]), 255))
            tile = tile.resize((RESOLUTION, RESOLUTION), Image.Resampling.LANCZOS)
            atlas.paste(tile, (column * RESOLUTION, row * RESOLUTION))
    return atlas, frames


def main():
    catalog = json.loads(Path("/home/hugo/tmp/world-review/forest-models.json").read_text())
    OUT.mkdir(parents=True, exist_ok=True)
    index = {}
    for number, (key, spec) in enumerate(catalog.items(), 1):
        fingerprint = hashlib.sha256((ROOT / spec["source"]).read_bytes() + json.dumps(spec).encode()).hexdigest()[:16]
        image_path = OUT / (fingerprint + ".png")
        meta_path = OUT / (fingerprint + ".json")
        if not image_path.exists() or not meta_path.exists():
            atlas, frames = bake(spec)
            atlas.save(image_path)
            meta_path.write_text(json.dumps({"frames": frames}))
        index[key] = {"texture": "res://" + str(image_path.relative_to(ROOT)), **json.loads(meta_path.read_text())}
        print(f"{number}/{len(catalog)} {key}", flush=True)
    (OUT / "index.json").write_text(json.dumps(index, separators=(",", ":")))


if __name__ == "__main__":
    main()
