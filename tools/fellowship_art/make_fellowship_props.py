#!/usr/bin/env python3
"""Catalogue-driven construction stages on a 5 cm detail grid. Front is -Z."""
from common import *


def table(v,w=16,d=10,y=16):
    plank(v,-w,w+1,y,y+3,-d,d+1)
    for x in [-w+2,w-2]:
        for z in [-d+2,d-2]:
            box(v,x-1,x+2,0,y,z-1,z+2,'wood_dark')
            box(v,x-2,x+3,1,3,z-2,z+3,'wood_light')
    box(v,-w,w+1,y-4,y-2,-d,d+1,'wood_dark')
    for x in range(-w+2,w,6):v[x,y-2,-d-1]='brass'


def bottle(v,x,y,z,c='glow_green',r=2):
    ell(v,(x,y+r,z),(r,r+1,r),c)
    box(v,x,x+1,y+r*2,y+r*2+2,z,z+1,'glass')
    v[x,y+r*2+2,z]='brass'


def shelf(v,w=10,d=8,height=34):
    plank(v,-w,w+1,0,3,-d,d+1)
    for x in [-w,w-1]:box(v,x,x+2,2,height,-d,d+1,'wood_dark')
    box(v,-w,w+1,3,height,d-1,d+1,'wood')
    for y in range(10,height,10):plank(v,-w,w+1,y,y+2,-d,d+1)
    box(v,-w-1,w+2,height,height+3,-d-1,d+2,'wood_light')


def rune(v,x,y,z):
    for a,b in [(0,0),(-1,1),(0,2),(1,3),(2,2),(0,4)]:v[x+a,y+b,z]='glow_cyan'


def make(kind,stage):
    v={};s=stage
    # Upgrade proportions grow within the catalogue footprint, never beyond it.
    if kind=='house_bench':
        table(v,16,8,17)
        box(v,-7,4,20,22,-5,2,'navy');box(v,-6,3,22,23,-4,1,'paper')
        line(v,(-2,23,-4),(-2,23,0),'red')
        for x in [-5,0]:line(v,(x,23,-3),(x+1,23,-3),'wood_dark')
        box(v,10,20,20,22,-4,6,'brass');ell(v,(12,25,1),(4,4,4),'glow_cyan')
        bottle(v,-12,20,3,'navy');line(v,(-12,23,3),(-16,31,3),'paper')
        rune(v,0,8,-9)
    elif kind=='chest':
        w=8+s;d=7+s
        plank(v,-w,w+1,2,12,-d,d+1)
        for y in range(12,18):
            ww=w-max(0,y-14)//2
            box(v,-ww,ww+1,y,y+1,-d,d+1,'wood_light' if y%3 else 'wood')
        for x in [-w+2,w-2]:
            box(v,x,x+2,2,17,-d-1,-d,'iron' if s>=2 else 'brass')
            box(v,x,x+2,17,18,-d,d+1,'iron' if s>=2 else 'brass')
        box(v,-2,3,9,14,-d-2,-d,'brass')
        if s>=2:rune(v,0,4,-d-2)
        if s>=2:
            for x in [-w,w]:box(v,x,x+1,4,10,-d,d+1,'iron')
            crystal(v,0,10,-d-3,1,4)
    elif kind in ['potion_cabinet','bookshelf','trophy_case']:
        w=10 if kind!='trophy_case' else 17
        height=30+4*s;shelf(v,w,7,height)
        for y in range(3,height-5,10):
            if kind=='bookshelf':books(v,-w+2,y,0,max(2,w-2))
            elif kind=='potion_cabinet':
                for x in range(-w+3,w-1,5):bottle(v,x,y+1,-1,['glow_green','glow_cyan','glow_gold'][x%3])
        if kind=='trophy_case':
            # Sparse translucent-colour glass edges preserve empty display shelves.
            for x in [-w+2,0,w-2]:box(v,x,x+1,3,height,-8,-7,'glass')
            for y in [4,height-1]:box(v,-w+2,w-1,y,y+1,-8,-7,'glass')
        for x in [-w,w]:v[x,height+3,0]='gold'
        if s>=2:
            crystal(v,0,height+3,0,2,7)
            for x in [-w,w]:box(v,x,x+1,8,height,-8,-7,'brass')
    elif kind=='vault':
        w=28+3*s;d=20+s*2;hh=43+s*5
        box(v,-w,w+1,0,hh,-d,d+1,'stone')
        box(v,-w+3,w-2,3,hh-3,-d-1,-d,'iron')
        for x in [-w+2,w-2]:box(v,x,x+2,1,hh-1,-d-2,-d,'silver')
        for y in [3,hh-4]:box(v,-w+2,w,y,y+2,-d-2,-d,'silver')
        for y in range(6,hh-4,9):
            for x in [-w+6,w-6]:rune(v,x,y,-d-3)
        ring(v,0,hh//2,-d-4,10,'brass','z',2)
        for x,y in [(-8,0),(8,0),(0,8),(0,-8)]:line(v,(0,hh//2,-d-4),(x,hh//2+y,-d-4),'brass',2)
        crystal(v,0,hh//2-3,-d-5,3,8)
    elif kind in ['refinery','cooking_station']:
        w=17 if kind=='refinery' else 10;d=10 if kind=='refinery' else 9
        box(v,-w,w+1,0,17,-d,d+1,'stone')
        box(v,-w+3,w-2,3,12,-d-1,-d,'dark')
        box(v,-w+4,w-3,4,7,-d-2,-d-1,'glow_fire')
        for x in range(-w+4,w-2,3):box(v,x,x+1,2,13,-d-3,-d-2,'iron')
        box(v,-w-1,w+2,17,20,-d-1,d+2,'iron')
        box(v,w-5,w,20,34+s*4,d-4,d+1,'stone')
        ell(v,(-3,24,0),(7,6,7),'iron')
        ring(v,-3,28,0,6,'brass' if s>=2 else 'silver')
        ell(v,(-3,28,0),(5,1,5),'glow_fire' if kind=='refinery' else 'glow_green')
        if kind=='refinery':
            box(v,-16,-7,21,24,1,8,'iron');box(v,-14,-9,20,21,3,6,'iron')
            line(v,(-13,24,3),(-17,28,3),'iron',2)
        else:
            ring(v,-3,31,0,8,'iron','z')
            line(v,(-7,30,1),(1,38,1),'wood_light')
        if s>=2:rune(v,0,8,-d-4)
        if s==3:crystal(v,w-2,34+s*4,d-2,2,8)
    elif kind=='alchemy_table':
        table(v,17,12,16)
        ell(v,(-3,25,0),(10,8,9),'iron')
        ring(v,-3,30,0,9,'brass' if s>=2 else 'silver',thick=2)
        ell(v,(-3,30,0),(7,1,7),'glow_green')
        for x,z in [(-6,-2),(-2,3),(1,-1)]:ell(v,(x,33+x%3,z),(1.3,1.3,1.3),'glow_white')
        for x,z in [(12,5),(12,-7),(-14,-7)]:bottle(v,x,19,z,'glow_cyan' if x>0 else 'glow_gold')
        if s>=2:
            line(v,(-14,20,8),(-14,41,8),'brass',2)
            line(v,(-14,41,8),(5,41,8),'brass',2)
            bottle(v,-8,35,8,'glow_green')
        if s==3:
            for dx in [-17,16]:crystal(v,dx,20,0,2,12)
            ring(v,-3,38,0,8,'glow_cyan')
    elif kind=='soulforge':
        r=12+s*2
        for y in range(4):
            for x in range(-r,r+1):
                for z in range(-r,r+1):
                    if abs(x)+abs(z)<r*1.6:v[x,y,z]='dark' if y%2 else 'stone'
        ring(v,0,4,0,r-1,'glow_green',thick=1)
        for angle in range(0,360,45):
            x=round((r-2)*math.cos(math.radians(angle)));z=round((r-2)*math.sin(math.radians(angle)))
            v[x,5,z]='glow_white';v[x,6,z]='glow_green'
        box(v,-5,6,4,12,-5,6,'dark')
        box(v,-9,10,12,16,-6,7,'iron')
        # Distinct swept anvil horn and pale runic striking surface.
        for x in range(10,16):box(v,x,x+1,14,16,-max(1,5-(x-10)),max(1,5-(x-10))+1,'silver')
        box(v,-8,10,16,18,-5,6,'stone_light')
        rune(v,0,7,-7)
        # Detached tapered flame with curled tips, hanging in a brass runic ring.
        ell(v,(0,27,0),(4+s,7+s*2,4+s),'glow_green')
        crystal(v,1,28,0,3+s,12+s*3,'glow_green')
        line(v,(-3,31,0),(-5,37,1),'glow_white',2)
        if s>=2:
            ring(v,0,28,3,13+s,'brass','z',2)
            for x in [-14,14]:crystal(v,x,5,4,2,13,'glow_green')
        if s==3:
            for x in [-16,16]:
                box(v,x-2,x+3,4,40,9,14,'dark');crystal(v,x,40,11,3,16,'glow_green')
                for y in [12,22,32]:rune(v,x,y,8)
            crystal(v,0,36,0,5,27,'glow_green')
            ring(v,0,51,3,15,'brass','z',2)
            for x,y,z in [(-9,40,0),(8,38,-3),(-5,44,2),(4,47,0)]:v[x,y,z]='glow_white'
            ring(v,0,52,0,10,'glow_green')
            for x,y,z in [(-8,62,1),(7,59,-1),(2,64,0)]:v[x,y,z]='glow_white'
    elif kind=='research_desk':
        table(v,17,11,17);books(v,-14,20,5,6)
        box(v,-4,6,20,21,-8,0,'paper')
        for x in [-2,1,4]:line(v,(x,21,-7),(x,21,-2),'wood_dark')
        box(v,8,21,20,22,-4,7,'brass')
        ring(v,11,29,1,7,'brass','z');ring(v,11,29,1,6,'gold')
        ell(v,(11,29,1),(2,2,2),'glow_cyan')
        if s>=2:
            box(v,-9,0,32,33,1,7,'paper');rune(v,-6,33,0)
        if s==3:
            box(v,0,9,39,40,4,10,'paper');ring(v,11,29,1,9,'glow_cyan','z')
            crystal(v,-14,20,-4,2,10)
    elif kind=='greenhouse':
        w=25+s;d=24+s
        plank(v,-w,w+1,0,2,-d,d+1)
        for x in [-w,w]:
            for z in range(-d,d+1,8):box(v,x,x+1,2,36,z,z+1,'cream')
        for z in [-d,d]:
            for x in range(-w,w+1,8):box(v,x,x+1,2,36,z,z+1,'cream')
        for y in [3,18,35]:
            for z in [-d,d]:box(v,-w,w+1,y,y+1,z,z+1,'brass')
            for x in [-w,w]:box(v,x,x+1,y,y+1,-d,d+1,'brass')
        # Glass is a sparse lattice of pale blue panes so plants stay visible.
        for x in range(-w,w+1):
            yy=36+round((1-abs(x)/w)*15)
            for z in range(-d,d+1):
                if z%8==0 or x%8==0:v[x,yy,z]='cream'
                elif (x+z)%3==0:v[x,yy,z]='glass'
        for side in [-1,1]:
            for z in [-14,0,14]:
                x=side*16
                box(v,x-5,x+6,2,7,z-5,z+6,'pot');box(v,x-4,x+5,7,8,z-4,z+5,'soil')
                for a in [-2,2]:
                    line(v,(x+a,8,z),(x+a,19+s*2,z),'leaf')
                    ell(v,(x+a,16,z),(4,3,4),'leaf_light');v[x+a,20,z]='glow_green'
        if s>=2:
            for x in [-w,w]:lantern(v,x,30,0)
        if s==3:crystal(v,0,52,0,3,10)
    elif kind=='armchair':
        for x in [-8,7]:
            for z in [-7,6]:box(v,x,x+2,0,5,z,z+2,'wood_dark')
        box(v,-9,10,5,11,-8,9,'plum');box(v,-9,10,10,25,6,10,'plum')
        box(v,-6,7,11,23,5,6,'red')
        for x in [-10,8]:box(v,x,x+3,9,18,-7,8,'wood_light')
        for x in [-6,0,6]:v[x,18,4]='brass'
    elif kind=='dining_table':
        table(v,17,12,15)
        for x in [-10,10]:
            ring(v,x,18,0,4,'cream');bottle(v,x,18,7,'red',1)
        box(v,-2,3,18,20,-3,4,'brass');v[0,20,0]='glow_gold'
    elif kind=='crystal_lamp':
        for y,r in [(0,8),(1,7),(3,4),(22,5)]:
            ell(v,(0,y+1,0),(r,1,r),'brass')
        box(v,-1,2,3,24,-1,2,'iron')
        crystal(v,0,24,0,5,15)
        for x in [-7,7]:line(v,(x,20,0),(x,34,0),'brass')
    elif kind=='potted_tree':
        for y in range(10):
            r=5+y//3
            for x in range(-r,r+1):
                for z in range(-r,r+1):
                    if math.hypot(x,z)<r:v[x,y,z]='pot' if math.hypot(x,z)>r-2 else 'soil'
        line(v,(0,10,0),(0,34,0),'wood',3)
        for x,y,z in [(-5,29,0),(4,32,2),(0,37,0),(-2,31,-5)]:
            line(v,(0,18,0),(x,y,z),'wood',2);ell(v,(x,y,z),(5,6,5),'leaf_light' if x>0 else 'leaf')
            v[x,y+6,z]='glow_green'
    elif kind=='garden_bed':
        plank(v,-17,18,0,5,-12,13)
        box(v,-15,16,4,5,-10,11,'soil')
        for x in range(-12,15,6):
            for z in [-6,1,7]:
                line(v,(x,5,z),(x,10+x%3,z),'leaf')
                ell(v,(x,10+x%3,z),(2,1,2),'flower' if z<0 else 'flower2')
    elif kind=='lantern_post':
        box(v,-5,6,0,3,-5,6,'stone');box(v,-2,3,3,44,-2,3,'wood_dark')
        line(v,(0,43,0),(9,43,0),'iron',2);line(v,(0,35,0),(8,43,0),'iron')
        lantern(v,9,32,0);rune(v,0,18,-3)
    elif kind=='wizard_statue':
        box(v,-17,18,0,4,-15,16,'stone');box(v,-13,14,4,7,-11,12,'stone_light')
        ell(v,(0,24,0),(10,18,8),'stone');ell(v,(0,43,0),(6,6,5),'stone_light')
        for y in range(46,66):
            r=max(1,10-(y-46)//2);ell(v,(0,y,0),(r,1,r),'stone')
        line(v,(-8,27,0),(-15,36,-4),'stone_light',4)
        line(v,(11,7,-3),(11,51,-3),'stone_light',2);crystal(v,11,51,-3,4,12)
        rune(v,0,13,-8)
    elif kind=='fountain':
        for y in range(7):
            ring(v,0,y,0,25,'stone_light' if y in [0,6] else 'stone',thick=4)
        ell(v,(0,3,0),(21,1,21),'glow_cyan')
        box(v,-3,4,3,22,-3,4,'stone_light');ell(v,(0,22,0),(14,2,14),'stone')
        ell(v,(0,24,0),(11,1,11),'glow_cyan');crystal(v,0,25,0,4,15)
        for x,z in [(-10,0),(10,0),(0,-10),(0,10)]:line(v,(x,23,z),(x*2,5,z*2),'glow_cyan')
    elif kind in ['pet_fence','pet_yard_gate','pet_yard']:
        w=20;hh=17+3*(s-1)
        for x in [-w+1,w-2]:
            box(v,x-1,x+2,0,hh+4,-2,3,'wood_dark');ell(v,(x,hh+4,0),(2,2,2),'brass')
        for y in [5,hh-3]:box(v,-w,w,y,y+2,-1,2,'wood_light')
        for x in range(-w+4,w-3,5):
            box(v,x,x+2,2,hh,0,2,'wood');v[x,hh,0]='wood_light'
        if kind=='pet_yard_gate':
            line(v,(-w+4,6,-1),(w-4,hh-2,-1),'wood_dark',2)
            box(v,w-6,w-3,hh//2,hh//2+2,-3,-1,'brass')
        if s>=2 or kind=='pet_yard':lantern(v,-w+1,hh+5,0)
        if s==3:crystal(v,w-2,hh+5,0,2,8,'glow_green')
    elif kind=='plot_sign':
        box(v,-2,3,0,35,-1,2,'wood_dark');plank(v,-16,17,19,33,-2,2)
        box(v,-16,17,19,21,-3,-2,'wood_light');box(v,-16,17,32,34,-3,-2,'wood_light')
        for x in [-14,14]:v[x,26,-3]='brass'
    elif kind=='plot_marker':
        box(v,-4,5,0,12,-4,5,'stone');box(v,-5,6,12,14,-5,6,'stone_light');lantern(v,0,14,0)
    else:raise ValueError(kind)
    # Texture only broad material faces, keeping carving and silhouettes crisp.
    for p,c in list(v.items()):
        if c=='wood' and h(*p)<3:v[p]='wood_light'
        if c=='stone' and h(*p)<3:v[p]='stone_light'
    if not any(c.startswith('glow') for c in v.values()):
        pin=next((p for p,c in v.items() if c=='brass'),next(iter(v)))
        v[pin]='glow_gold'
    return v


def main():
    catalog=json.loads((ROOT/'scripts/fellowship/fellowship_catalog.json').read_text())
    manifest={}
    for kind,spec in catalog['constructions'].items():
        stages=sorted({1 if level==1 else 2 if level<=3 else 3 for level in range(1,len(spec['levels'])+1)})
        for stage in stages:
            v=make(kind,stage)
            size=spec['size'];limit={'S':1.2,'M':2,'L':3,'XL':4,'bench':1.8,'yard':2}[size]
            lo,extent=fit_frame(v)
            # Fence segments have a specified 2 m length and are assembled by the game.
            unit=.05
            if kind=='house_bench':unit=min(.05,1.8/extent[0],1.0/extent[2])
            if kind.startswith('pet_'):unit=2/extent[0]
            assert extent[0]*unit<=limit+.001 and extent[2]*unit<=limit+.001,(kind,extent)
            folder=export_prop(f'{kind}_{stage}',v,unit,dict(construction=kind,stage=stage,slot_size=size))
            manifest.setdefault(kind,{})[str(stage)]='res://'+str(folder.relative_to(ROOT))
    for kind in ['pet_fence','pet_yard_gate','plot_sign','plot_marker']:
        v=make(kind,1);export_prop(kind,v,2/fit_frame(v)[1][0] if kind.startswith('pet_') else .05)
    dump(ROOT/'props/fellowship/construction_stages.json',dict(level_to_stage={'1':1,'2':2,'3':2,'4':3,'5':3},assets=manifest))
    print('Generated',sum(len(v) for v in manifest.values()),'construction stages and 4 plot/fence props')

if __name__=='__main__':main()
