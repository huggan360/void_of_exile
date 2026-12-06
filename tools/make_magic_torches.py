#!/usr/bin/env python3
"""Voxel street braziers, 10 cm voxels. Rebuild only these two models."""
from pathlib import Path
from make_obstacles import box, write_vox
import math

COLORS = {1:(68,45,33), 2:(102,66,40), 3:(137,94,55), 4:(40,44,55),
          5:(72,78,91), 6:(128,136,146), 7:(112,76,43), 8:(185,133,67),
          9:(91,87,94), 10:(132,125,124), 11:(167,157,143), 12:(242,103,30)}


def ring(v, y, outer, inner, color):
    for x in range(-outer, outer):
        for z in range(-outer, outer):
            d=max(abs(x+.5),abs(z+.5))+.35*min(abs(x+.5),abs(z+.5))
            if inner <= d < outer: v[x,y,z]=color


def model(stone=False):
    v={}
    # Three bevelled stone courses, offset corner cuts and worn top highlights.
    for y,r in [(0,5),(1,5),(2,4),(3,4),(4,3)]:
        ring(v,y,r,0,9 if y in (0,2) else 10)
    box(v,-2,2,5,28,-2,2,10 if stone else 2)
    for y in range(5,28):
        for side in (-2,1):
            v[side,y,-2]=11 if stone else 3
            v[-2,y,side]=9 if stone else 1
    # Inlaid stepped rune on the front of the stone column.
    if stone:
        for y in range(11,23):
            x=0 if y%6<3 else -1
            v[x,y,2]=8
    # Forged collars and bronze rivets, including a foot ferrule.
    for y in (5,6,12,24,25,27):
        ring(v,y,3,1,7 if y in (12,25) else 4)
        for x,z in [(0,-3),(0,2),(-3,0),(2,0)]: v[x,y,z]=8 if y in (12,25) else 5
    # Stepped iron bowl with a thick rolled lip and coal bed.
    for y,r in [(28,3),(29,4),(30,5),(31,5)]:
        ring(v,y,r,max(0,r-2),4 if y%2==0 else 5)
    for x in range(-3,3):
        for z in range(-3,3):
            if x*x+z*z<9: v[x,30,z]=12 if (x+z)%3==0 else 4
    ring(v,32,5,3,7)
    ring(v,33,5,4,8)
    # Four raised iron claws, stepped tips curling towards the fire.
    for dx,dz in [(1,0),(-1,0),(0,1),(0,-1)]:
        for y in range(30,37):
            r=4 if y<35 else 3
            x,z=dx*r,dz*r
            v[x,y,z]=5 if y<36 else 8
            v[x+(0 if dx else 1),y,z+(0 if dz else 1)]=4
    return v


if __name__=='__main__':
    dest=Path(__file__).resolve().parents[1]/'props/world'
    dest.mkdir(parents=True,exist_ok=True)
    for stone in (False,True):
        write_vox(str(dest/('rune_brazier.vox' if stone else 'timber_brazier.vox')),model(stone),COLORS)
