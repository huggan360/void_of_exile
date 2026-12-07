"""The Mother Mount: the great terraced hill in the middle of the Surface.

Wide grassy shelves stepped up on stone risers, from the woods at its foot to
the summit plateau where the Mother Tree stands with its temple (IslandWorld
builds those from surface.json "mother_tree"). A cobbled road with stone
sidewalks spirals up round it at a walking grade, cutting the risers with
stone retaining walls; springs on the summit's rim feed rivers that fall down
every riser as waterfalls (bake_surface.rivers). Shelves hold the terrace
villages. Everything is fixed (no seed): the hill is the same in every bake.
"""
import math

import numpy as np

CENTER = (0.0, 0.0)
FOOT = 560.0          # where the hill starts rising out of the woods
# (outer radius m, shelf height m) from the foot inward; each shelf rises a
# little towards the hill; at each radius a stone riser lifts it from the one below.
TIERS = [(400.0, 40.0), (318.0, 70.0), (250.0, 100.0), (192.0, 128.0), (140.0, 154.0)]
SUMMIT_R = 96.0
SUMMIT_H = 186.0
RISER = 6.5           # metres a riser takes from shelf to shelf (steep stone)
FOOT_H = 24.0         # height the foothill slope climbs to before the first riser
# Springs on the summit rim (angle in degrees, 0 = east, 90 = south): each feeds a river.
SPRINGS = [35.0, 160.0, 285.0]
SPRING_RAIN = 1600.0  # rain weight at a spring: rivers from the start
# The road: from the foot in the south, spiralling up anticlockwise seen from above.
ROAD_START_ANGLE = 90.0
ROAD_TURN = 400.0     # degrees it winds round the hill
ROAD_HALF = 3.2       # half the cobbled road; sidewalks run along both sides
WALK = 1.6            # sidewalk width


def warp(wx, wz, fbm):
    """Distance from the centre with the shelves' edges gently wandering."""
    dx = wx - CENTER[0]
    dz = wz - CENTER[1]
    d = np.sqrt(dx * dx + dz * dz)
    ang = np.arctan2(dz, dx)
    wobble = (np.sin(ang * 3.0 + 0.7) * 9.0 + np.sin(ang * 7.0 + 2.1) * 5.0 + np.sin(ang * 13.0) * 2.5)
    return d + wobble * np.clip(d / 140.0, 0.0, 1.0) + fbm * 10.0, ang


def height(d):
    """Shelf height at warped distance d (array)."""
    h = np.zeros_like(d)
    # Foothills: a long soft rise out of the woods.
    t = np.clip((FOOT - d) / (FOOT - TIERS[0][0]), 0.0, 1.0)
    h = FOOT_H * (t * t * (3 - 2 * t))
    below = FOOT_H
    rings = TIERS + [(SUMMIT_R, SUMMIT_H)]
    for k, (r, shelf) in enumerate(rings):
        inner = rings[k + 1][0] if k + 1 < len(rings) else 0.0
        # The shelf leans up towards the hill by a few metres.
        lean = np.clip((r - d) / max(r - inner, 1.0), 0.0, 1.0) * (4.0 if k < len(rings) - 1 else 2.5)
        s = np.clip((r - d) / RISER, 0.0, 1.0)
        s = s * s * (3 - 2 * s)
        h = np.where(d < r, below + (shelf - below) * s + lean, h)
        below = shelf + (4.0 if k < len(rings) - 1 else 2.5)
    return h


def blend(d):
    """How much the hill owns the ground (1 on it, 0 out in the woods)."""
    t = np.clip((FOOT + 60.0 - d) / 120.0, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def road_points():
    """The spiral road's centre line (x, z) and its graded height, foot to summit."""
    a0 = math.radians(ROAD_START_ANGLE)
    a1 = a0 - math.radians(ROAD_TURN)  # anticlockwise seen from above (z is south)
    r0, r1 = FOOT - 30.0, SUMMIT_R - 24.0
    pts = []
    steps = 900
    for i in range(steps + 1):
        u = i / steps
        a = a0 + (a1 - a0) * u
        # It holds outer radii longer (the wide lower shelves), then tightens.
        r = r0 + (r1 - r0) * (u ** 0.85)
        pts.append((CENTER[0] + math.cos(a) * r, CENTER[1] + math.sin(a) * r))
    return pts


def spring_points():
    out = []
    for deg in SPRINGS:
        a = math.radians(deg)
        r = SUMMIT_R - 14.0
        out.append((CENTER[0] + math.cos(a) * r, CENTER[1] + math.sin(a) * r))
    return out


def shelf_sites():
    """Places on the shelves for the terrace villages: (x, z, height, shelf index)."""
    sites = []
    for k, ang in ((0, 20.0), (1, 200.0), (2, 300.0), (3, 110.0)):
        r_out = TIERS[k][0]
        r_in = TIERS[k + 1][0] if k + 1 < len(TIERS) else SUMMIT_R
        r = (r_out + r_in) * 0.5
        a = math.radians(ang)
        sites.append((CENTER[0] + math.cos(a) * r, CENTER[1] + math.sin(a) * r, TIERS[k][1] + 2.0, k))
    return sites
