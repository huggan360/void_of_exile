#!/usr/bin/env python3
"""Raid floor plans (docs/RAIDS.md): rooms and corridors as rectangles, marks on top.
Checks every floor cell is reachable from S, then writes scripts/raids/raid_plans.gd."""
import sys
from collections import deque
# Each plan: size, rects (x,z,w,h) carve floor, marks (x,z,char)
def build(W,H,rects,marks,name):
    g=[['#']*W for _ in range(H)]
    for (x,z,w,h) in rects:
        for zz in range(z,z+h):
            for xx in range(x,x+w):
                if 0<xx<W-1 and 0<zz<H-1: g[zz][xx]='.'
    for (x,z,c) in marks:
        if g[z][x]!='.':
            best=None
            for r in range(1,6):
                for zz in range(z-r,z+r+1):
                    for xx in range(x-r,x+r+1):
                        if 0<=zz<H and 0<=xx<W and g[zz][xx]=='.' and best is None: best=(xx,zz)
                if best: break
            print('moved',name,c,(x,z),'->',best,file=sys.stderr)
            x,z=best
        g[z][x]=c
    # connectivity
    s=[(x,z) for z in range(H) for x in range(W) if g[z][x]=='S'][0]
    seen={s};q=deque([s])
    while q:
        x,z=q.popleft()
        for dx,dz in((1,0),(-1,0),(0,1),(0,-1)):
            n=(x+dx,z+dz)
            if g[n[1]][n[0]]!='#' and n not in seen: seen.add(n);q.append(n)
    bad=[(x,z,g[z][x]) for z in range(H) for x in range(W) if g[z][x]!='#' and (x,z) not in seen]
    print(name, W*2,'x',H*2,'m  unreachable:',bad[:5], file=sys.stderr)
    return [''.join(r) for r in g]

plans={}
# ---------- Forsaken Manor: entrance hall south, great hall, two wings, upstairs bedrooms, vault north
R=[(20,30,10,5),(23,27,4,3),(16,19,18,8),(22,14,6,5),(21,8,8,6),(23,4,4,4),(22,1,6,3),
   (2,19,11,8),(13,22,3,2),(37,19,11,8),(34,22,3,2),(2,9,9,7),(5,16,2,3),(39,9,9,7),(43,16,2,3),
   (11,11,10,2),(29,11,10,2),(2,2,8,5),(5,7,2,2),(40,2,8,5),(43,7,2,2),(10,3,12,2),(28,3,12,2),
   (2,28,6,6),(4,27,2,1),(42,28,6,6),(44,27,2,1),(8,31,12,2),(30,31,12,2)]
M=[(25,32,'S'),(25,22,'o'),(7,22,'o'),(42,22,'o'),(6,12,'o'),(43,12,'o'),(25,11,'o'),(25,2,'H'),(5,4,'h'),(44,4,'h'),
   (3,20,'c'),(11,25,'c'),(38,25,'c'),(46,20,'c'),(3,10,'c'),(46,14,'c'),(17,23,'c'),(33,20,'c'),(4,31,'c'),(45,31,'c'),(15,4,'c'),(35,4,'c'),
   (22,9,'W'),(27,13,'W'),(9,15,'W'),(40,15,'W'),
   (25,19,'e'),(18,25,'e'),(32,25,'e'),(6,24,'e'),(43,24,'e'),(6,11,'e'),(43,11,'e'),(24,7,'e'),(15,12,'e'),(34,12,'e'),(5,30,'e'),(44,30,'e'),(18,4,'e'),(32,4,'e')]
plans['manor']=build(50,35,R,M,'manor')
# ---------- Whispering Maze: hedge maze, spawn south, hoard in the central clearing
import random
def maze(W,H,seed):
    rnd=random.Random(seed)
    # cells on a 3-char pitch: corridor 2 chars, wall 1 char
    cw,ch=(W-1)//3,(H-1)//3
    rects=[];
    vis=set();stack=[(cw//2,ch-1)];vis.add(stack[0])
    while stack:
        cx,cz=stack[-1]
        nb=[(cx+dx,cz+dz) for dx,dz in((1,0),(-1,0),(0,1),(0,-1)) if 0<=cx+dx<cw and 0<=cz+dz<ch and (cx+dx,cz+dz) not in vis]
        if not nb: stack.pop();continue
        n=rnd.choice(nb);vis.add(n);stack.append(n)
        x0,z0=1+3*min(cx,n[0]),1+3*min(cz,n[1])
        rects.append((x0,z0,(abs(n[0]-cx))*3+2,(abs(n[1]-cz))*3+2))
    for cx in range(cw):
        for cz in range(ch): rects.append((1+3*cx,1+3*cz,2,2))
    # a few loops
    for _ in range(14):
        cx,cz=rnd.randrange(cw-1),rnd.randrange(ch)
        rects.append((1+3*cx,1+3*cz,5,2))
    return rects
W,H=52,46
R=maze(W,H,7)+[(19,16,14,13),(23,40,6,5),(1,1,8,7),(43,1,8,7),(1,37,7,8),(44,37,7,8)]
M=[(25,43,'S'),(26,22,'H'),(25,17,'o'),(4,4,'o'),(47,4,'o'),(4,41,'o'),(47,41,'o'),(5,2,'h'),(46,2,'h'),
   (2,40,'c'),(49,40,'c'),(2,6,'c'),(49,6,'c'),(13,10,'c'),(37,10,'c'),(10,28,'c'),(40,28,'c'),(16,37,'c'),(34,37,'c'),(25,4,'c'),(19,28,'c'),(32,16,'c'),
   (20,17,'W'),(31,27,'W'),(7,22,'W'),(44,22,'W'),
   (25,25,'e'),(22,19,'e'),(4,25,'e'),(46,25,'e'),(13,4,'e'),(37,4,'e'),(25,34,'e'),(10,16,'e'),(40,16,'e'),(13,40,'e'),(37,40,'e'),(25,10,'e')]
plans['maze']=build(W,H,R,M,'maze')
# ---------- Ironhold Fortress: courtyard, towers in corners, barracks, cells, keep with treasury north
W,H=54,44
R=[(16,14,22,18),(24,32,6,4),(23,36,8,6),(2,2,9,9),(43,2,9,9),(2,33,9,9),(43,33,9,9),
   (11,5,5,2),(38,5,5,2),(11,37,12,2),(31,37,12,2),(6,11,2,6),(46,11,2,6),(2,17,10,12),(42,17,10,12),(12,22,4,2),(38,22,4,2),(6,29,2,4),(46,29,2,4),
   (20,6,14,8),(26,4,2,2),(23,1,8,3),(16,4,4,2),(34,4,4,2),(16,2,2,2),(36,2,2,2),
   (8,8,2,2),(44,8,2,2)]
M=[(26,40,'S'),(27,22,'o'),(6,6,'o'),(47,6,'o'),(6,37,'o'),(47,37,'o'),(6,22,'o'),(47,22,'o'),(26,9,'o'),(26,2,'H'),(3,3,'h'),(50,40,'h'),
   (17,15,'c'),(36,15,'c'),(17,30,'c'),(36,30,'c'),(3,18,'c'),(50,27,'c'),(9,40,'c'),(44,40,'c'),(21,7,'c'),(32,12,'c'),(9,9,'c'),(45,4,'c'),
   (22,12,'W'),(31,7,'W'),(4,28,'W'),(49,18,'W'),(26,33,'W'),
   (27,18,'e'),(20,26,'e'),(34,26,'e'),(6,20,'e'),(47,24,'e'),(5,5,'e'),(48,5,'e'),(5,36,'e'),(48,36,'e'),(26,8,'e'),(18,38,'e'),(36,38,'e'),(24,3,'e')]
plans['fortress']=build(W,H,R,M,'fortress')
# ---------- Hollow Catacombs: long crypt corridors, tomb niches, ossuary, deep tomb
W,H=56,44
R=[(24,38,8,5),(26,30,4,8),(6,28,44,3),(6,12,3,16),(47,12,3,16),(6,10,44,3),(18,13,3,15),(35,13,3,15),
   (26,3,4,7),(22,1,12,3),
   (2,24,4,4),(2,14,4,4),(50,24,4,4),(50,14,4,4),(10,32,6,5),(40,32,6,5),(9,15,9,4),(38,15,9,4),(9,22,9,4),(38,22,9,4),
   (21,15,14,10),(8,2,10,6),(38,2,10,6),(12,8,2,2),(42,8,2,2),(2,32,6,9),(48,32,6,9),(6,36,4,2),(46,36,4,2),(12,31,2,1),(42,31,2,1)]
M=[(28,41,'S'),(28,19,'o'),(12,34,'o'),(43,34,'o'),(13,5,'o'),(43,5,'o'),(4,36,'o'),(51,36,'o'),(28,2,'H'),(9,3,'h'),(46,3,'h'),
   (3,25,'c'),(3,15,'c'),(52,25,'c'),(52,15,'c'),(10,16,'c'),(45,17,'c'),(10,24,'c'),(45,23,'c'),(22,16,'c'),(33,23,'c'),(3,39,'c'),(52,39,'c'),(15,35,'c'),
   (7,20,'W'),(48,20,'W'),(28,11,'W'),(19,29,'W'),(36,29,'W'),
   (28,22,'e'),(12,29,'e'),(43,29,'e'),(7,15,'e'),(48,25,'e'),(19,20,'e'),(36,18,'e'),(13,11,'e'),(42,11,'e'),(12,4,'e'),(44,4,'e'),(4,34,'e'),(51,34,'e'),(28,6,'e')]
plans['catacombs']=build(W,H,R,M,'catacombs')
# ---------- Astral Observatory: concentric rings round the great orrery, spokes, research rooms
W,H=52,52
R=[]
def ring(r,t):
    c=25.5
    out=[]
    for z in range(H):
        for x in range(W):
            d=((x-c)**2+(z-c)**2)**0.5
            if r-t<=d<r: out.append((x,z,1,1))
    return out
R+=ring(24,2)+ring(16,2)+ring(8.5,8.5)
R+=[(25,40,2,11),(25,1,2,11),(10,25,8,2),(34,25,8,2),(1,25,10,2),(41,25,10,2)]
R+=[(4,4,6,6),(42,4,6,6),(4,42,6,6),(42,42,6,6)]
M=[(26,49,'S'),(26,26,'H'),(26,21,'o'),(7,7,'o'),(44,7,'o'),(7,44,'o'),(44,44,'o'),(26,2,'h'),(2,26,'h'),(49,26,'h'),
   (5,5,'c'),(46,5,'c'),(5,46,'c'),(46,46,'c'),(26,10,'c'),(10,26,'c'),(41,26,'c'),(15,15,'c'),(36,36,'c'),(36,15,'c'),(15,36,'c'),(26,41,'c'),
   (20,26,'W'),(32,26,'W'),(26,32,'W'),(26,20,'W'),
   (26,45,'e'),(26,6,'e'),(6,26,'e'),(45,26,'e'),(10,10,'e'),(41,41,'e'),(41,10,'e'),(10,41,'e'),(14,26,'e'),(37,26,'e'),(29,24,'e'),(23,29,'e')]
plans['observatory']=build(W,H,R,M,'observatory')
# Write scripts/raids/raid_plans.gd (RaidPlans.PLANS).
import os
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
out = ["class_name RaidPlans", "extends RefCounted",
       "## Raid floor plans, one character per 2 m cell (made by tools/make_raid_plans.py:",
       "## edit the rectangles there and rerun it, or edit these rows by hand).",
       "##   #  rock or wall        .  floor          S  the way in and out",
       "##   o  a room (lamps, dressing)   H  the hoard chest (always)   h  a second hoard (sometimes)",
       "##   c  a small chest spot (filled some runs)   W  a ward   e  keepers asleep at their post",
       "const CELL := 2", "const PLANS := {"]
for k, v in plans.items():
    out.append("\t%s = [" % k)
    out += ["\t\t\"%s\"," % r for r in v]
    out.append("\t],")
out.append("}")
open(os.path.join(root, "scripts/raids/raid_plans.gd"), "w").write("\n".join(out) + "\n")
print("wrote scripts/raids/raid_plans.gd")
