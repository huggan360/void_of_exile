#!/usr/bin/env python3
"""Bakes the Surface's height layer down to a 256 x 256 greyscale PNG for the
travel map's miniature (WorldTravelMap). Run after a Surface re-bake:
python3 tools/fellowship_map/bake_surface_height.py"""
import gzip, struct
from pathlib import Path
from PIL import Image
ROOT = Path(__file__).resolve().parents[2]
N, OUT = 4096, 256
raw = gzip.open(ROOT / "realm/surface/height.bin.gz").read()
h = struct.unpack("<%dh" % (N * N), raw)
step = N // OUT
img = Image.new("L", (OUT, OUT))
px = img.load()
lo, hi = 0, max(h)
for z in range(OUT):
	for x in range(OUT):
		best = -9999
		for dz in range(0, step, 4):
			row = (z * step + dz) * N + x * step
			for dx in range(0, step, 4):
				best = max(best, h[row + dx])
		px[x, z] = max(0, min(255, int(255 * max(0, best - lo) / max(1, hi - lo))))
img.save(ROOT / "assets/ui/travel_map/surface_height.png")
print("max height", hi)
