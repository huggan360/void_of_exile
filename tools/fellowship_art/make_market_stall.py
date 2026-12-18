#!/usr/bin/env python3
"""Only rebuild the Market Clerk's 5 cm voxel stall, using fellowship art helpers."""
from common import box, line, plank, export_prop


def crate(v, x, z, y=0):
    plank(v, x - 6, x + 6, y, y + 12, z - 6, z + 6)
    for dx in [-6, 5]:
        box(v, x + dx, x + dx + 1, y, y + 13, z - 7, z + 7, 'wood_light')
    for dy in [1, 10]:
        box(v, x - 7, x + 7, y + dy, y + dy + 1, z - 7, z - 6, 'iron')
    line(v, (x - 5, y + 2, z - 7), (x + 5, y + 10, z - 7), 'wood_light')


def main():
    v = {}
    # 4.4 x 2 m common frame, centred in X/Z, front -Z. No solid floor.
    for x in [-39, 37]:
        for z in [-15, 13]:
            box(v, x, x + 2, 0, 56, z, z + 2, 'wood_dark')
            box(v, x - 1, x + 3, 0, 2, z - 1, z + 3, 'iron')
    plank(v, -36, 36, 18, 21, -16, -5, 'wood_light')
    plank(v, -35, 35, 3, 18, -15, -13)
    for x in [-33, 31]:
        box(v, x, x + 2, 0, 18, -14, -6, 'wood_dark')
    for x in range(-30, 34, 8):
        v[x, 16, -16] = 'brass'
    for x, z, y in [(-28, 4, 0), (28, 4, 0), (28, 4, 12)]:
        crate(v, x, z, y)
    # Cream/teal cloth stripes, sloping toward the customer, scalloped valance.
    for x in range(-44, 44):
        color = 'cream' if (x + 44) // 8 % 2 == 0 else 'teal'
        for z in range(-20, 20):
            y = 51 + (z + 20) // 6
            box(v, x, x + 1, y, y + 2, z, z + 1, color)
        box(v, x, x + 1, 48 + (abs((x + 44) % 8 - 3) // 2), 52, -20, -19, color)
    box(v, -40, 40, 50, 52, -17, -15, 'wood_dark')
    # Open ledger and an ink pot on the counter; the clerk carries the scales.
    box(v, -10, 4, 21, 22, -14, -6, 'navy')
    box(v, -9, 3, 22, 23, -13, -7, 'paper')
    line(v, (-3, 23, -13), (-3, 23, -8), 'brass')
    box(v, 12, 15, 21, 24, -12, -9, 'navy')
    line(v, (13, 24, -10), (18, 30, -10), 'paper')
    colliders = [dict(offset=[0, .525, -.525], size=[3.6, 1.05, .55])]
    for x in [-1.4, 1.4]:
        colliders.append(dict(offset=[x, .3 if x < 0 else .6, .2], size=[.7, .6 if x < 0 else 1.2, .7]))
    for x in [-1.9, 1.9]:
        for z in [-.7, .7]:
            colliders.append(dict(offset=[x, 1.4, z], size=[.15, 2.8, .15]))
    folder = export_prop('market_stall', v, extra=dict(colliders=colliders, clerk=[0, 0, .25]))
    print(folder)


if __name__ == '__main__':
    main()
