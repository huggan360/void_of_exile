"""Shared deterministic Fellowship art tools. World axes Y up, VOX order Z/X/Y."""
import sys
sys.dont_write_bytecode = True
import json
import math
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from make_creatures import box, line, fit_frame, write_vox
from make_vesperis_houses import BASE, h

ROOT = Path(__file__).resolve().parents[2]
PREVIEW = Path('/home/hugo/tmp/fellowship_art')
PAL = dict(BASE, pot=(176,98,66), cream=(245,224,184), teal=(56,129,130), plum=(130,72,115),
           navy=(43,60,88), gold=(229,187,94), silver=(183,200,201),
           dark=(36,41,52), soil=(74,51,39), leaf_light=(123,166,86),
           paper=(250,235,194), red=(174,65,66), blue=(70,132,180),
           glow_green=(140,246,160), glow_cyan=(127,228,237),
           glow_gold=(255,214,129), glow_white=(226,255,234))
for n in (235,220,200,180): PAL['n'+str(n)] = (n,n,n)


def dump(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2)+'\n')


def ell(v, center, radii, c, hollow=False):
    cx,cy,cz = center; rx,ry,rz = radii
    for x in range(math.floor(cx-rx), math.ceil(cx+rx)+1):
        for y in range(math.floor(cy-ry), math.ceil(cy+ry)+1):
            for z in range(math.floor(cz-rz), math.ceil(cz+rz)+1):
                d=((x-cx)/rx)**2+((y-cy)/ry)**2+((z-cz)/rz)**2
                if d<=1 and (not hollow or d>.65): v[x,y,z]=c


def ring(v, x,y,z,r,c,axis='y',thick=1):
    for a in range(-r-1,r+2):
        for b in range(-r-1,r+2):
            if r-thick < math.hypot(a,b) <= r:
                p=(x+a,y,z+b) if axis=='y' else (x+a,y+b,z)
                v[p]=c


def crystal(v,x,y,z,r,height,c='glow_cyan'):
    for j in range(height):
        radius=max(.4,r*(1-abs(j-height*.40)/(height*.65)))
        for a in range(-r,r+1):
            for b in range(-r,r+1):
                if abs(a)+abs(b)<=radius: v[x+a,y+j,z+b]=c if a>=0 else 'glow_white'


def plank(v,x0,x1,y0,y1,z0,z1,c='wood'):
    box(v,x0,x1,y0,y1,z0,z1,c)
    for x in range(x0,x1,5): box(v,x,x+1,y1-1,y1,z0,z1,'wood_dark')


def books(v,x,y,z,count=5):
    for i in range(count):
        c=['red','teal','navy','gold','plum'][i%5]
        height=4+i%3
        box(v,x+i*2,x+i*2+2,y,y+height,z,z+3,c)
        v[x+i*2,y+1,z-1]='gold'


def lantern(v,x,y,z):
    box(v,x-2,x+3,y,y+1,z-2,z+3,'iron')
    box(v,x-1,x+2,y+1,y+5,z-1,z+2,'glow_gold')
    for a in [-2,2]:
        for b in [-2,2]: line(v,(x+a,y,z+b),(x+a,y+5,z+b),'brass')
    box(v,x-2,x+3,y+5,y+6,z-2,z+3,'iron')
    v[x,y+6,z]='brass'


def export_prop(name,v,unit=.05,extra=None):
    folder=ROOT/'props/fellowship'/name
    lo,size=fit_frame(v)
    # Snap the footprint centre to the grid and put the lowest voxel on the ground.
    shift=(-round(lo[0]+size[0]/2),-lo[1],-round(lo[2]+size[2]/2))
    v={tuple(p[k]+shift[k] for k in range(3)):c for p,c in v.items()}
    lo,size=fit_frame(v)
    assert max(size)<=256
    folder.mkdir(parents=True,exist_ok=True)
    for suffix,points in [('',{p:c for p,c in v.items() if not c.startswith('glow')}),
                          ('_glow',{p:c for p,c in v.items() if c.startswith('glow')})]:
        write_vox(folder/('body'+suffix+'.vox'),points,PAL,lo,size)
    dump(folder/'rig.json',dict(voxel_size=unit,parts={'body':{'frame_min':lo,'glow':True}},limbs={},hand=[0,0,0],waddle=0))
    info=dict(closed=False,solid_size=[size[0]*unit,size[1]*unit,size[2]*unit],
              solid_offset=[(lo[i]+size[i]/2)*unit for i in range(3)],front='-Z')
    info.update(extra or {})
    dump(folder/'building.json',info)
    return folder
