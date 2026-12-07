"""The Mother Mount: the great terraced hill in the middle of the Surface.

It grows out of the woods as natural rolling foothills; from its first stone
wall up it is shelves on stone risers to the summit plateau where the Mother
Tree stands with its temple (IslandWorld builds those from surface.json
"mother_tree"). Four grand stone stairways climb the first wall from the
foothills, where the towns' roads arrive; a ring road on the first shelf joins
their tops, and from there a cobbled road with stone sidewalks spirals up to
the summit, cutting the higher risers behind stone retaining walls. Springs on
the summit's rim feed rivers that fall down every riser as waterfalls
(bake_surface.rivers). Shelves hold the terrace villages. Everything is fixed
(no seed): the hill is the same in every bake.
"""
import math

import numpy as np

CENTER = (0.0, 0.0)
FOOT = 720.0          # where the foothills start rising out of the woods
RISE_R = 430.0        # inside this it is the terraced mountain (roads, trails, stairs keep out)
# (outer radius m, shelf height m) from the foot inward; each shelf rises a
# little towards the hill; at each radius a stone riser lifts it from the one below.
TIERS = [(400.0, 60.0), (318.0, 88.0), (250.0, 116.0), (192.0, 142.0), (140.0, 166.0)]
SUMMIT_R = 96.0
SUMMIT_H = 194.0
RISER = 6.5           # metres a riser takes from shelf to shelf (steep stone)
FOOT_H = 36.0         # height the foothills climb to at the first wall
# Springs on the summit rim (angle in degrees, 0 = east, 90 = south): each feeds a river.
SPRINGS = [35.0, 160.0, 322.0]  # clear of the stairways and the cave mouths (stairway + 24)
SPRING_RAIN = 1600.0  # rain weight at a spring: rivers from the start
# Grand stone stairways up the first wall (angle in degrees): from the foothills
# at STAIR_FROM out to just onto the first shelf at STAIR_TO.
STAIRWAYS = [90.0, 340.0, 220.0, 280.0]
STAIR_FROM = 486.0
STAIR_TO = 378.0       # meets the centre of the first shelf's ring road
STAIR_HALF = 3.4
RING_R = 378.0        # the ring road on the first shelf joining the stairways' tops
# The spiral road: from the first shelf beside the southern stairway's top up to the summit.
ROAD_START_ANGLE = 82.0
ROAD_TURN = 390.0     # degrees it winds round the hill
ROAD_START_R = 356.0
ROAD_LEVEL = 55.0     # metres it runs level on the first shelf before it climbs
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


def height(d, rolling=None):
    """Shelf height at warped distance d (array). rolling: noise (-1..1) for the foothills."""
    # Foothills: a long natural rise out of the woods, in rolling knolls and dells.
    t = np.clip((FOOT - d) / (FOOT - TIERS[0][0]), 0.0, 1.0)
    h = FOOT_H * (t * t * (3 - 2 * t))
    if rolling is not None:
        h = h + rolling * 9.0 * np.sin(np.clip(t, 0.0, 1.0) * math.pi)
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
    t = np.clip((FOOT + 60.0 - d) / 140.0, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _on(angle_deg, r):
    a = math.radians(angle_deg)
    return (CENTER[0] + math.cos(a) * r, CENTER[1] + math.sin(a) * r)


def road_points():
    """The spiral road's centre line (x, z), from the first shelf to the summit."""
    a0 = math.radians(ROAD_START_ANGLE)
    a1 = a0 - math.radians(ROAD_TURN)  # anticlockwise seen from above (z is south)
    r0, r1 = ROAD_START_R, SUMMIT_R - 24.0
    pts = []
    steps = 900
    for i in range(steps + 1):
        u = i / steps
        a = a0 + (a1 - a0) * u
        r = r0 + (r1 - r0) * (u ** 0.9)
        pts.append((CENTER[0] + math.cos(a) * r, CENTER[1] + math.sin(a) * r))
    return pts


def stairway_points(angle_deg):
    """The approach, a flight along the cliff face, and the shelf landing.

    The baker fits the flight to the hill's actual warped contour. The
    straight foothill approach remains the endpoint for the road network.
    """
    return [_on(angle_deg, STAIR_FROM), _on(angle_deg, 412.0)] + [
        _on(angle_deg - 14.0 * k / 80.0, 412.0 - 23.0 * k / 80.0)
        for k in range(1, 81)
    ] + [_on(angle_deg - 14.0, RING_R)]


def ring_points():
    return [_on(k * 360.0 / 240.0, RING_R) for k in range(241)]


def spring_points():
    return [_on(deg, SUMMIT_R - 14.0) for deg in SPRINGS]


def shelf_sites():
    """Places on the shelves for the terrace villages: (x, z, height, shelf index)."""
    sites = []
    for k, ang in ((1, 200.0), (2, 300.0), (3, 110.0), (1, 20.0)):
        r_out = TIERS[k][0]
        r_in = TIERS[k + 1][0] if k + 1 < len(TIERS) else SUMMIT_R
        x, z = _on(ang, (r_out + r_in) * 0.5)
        sites.append((x, z, TIERS[k][1] + 2.0, k))
    return sites
