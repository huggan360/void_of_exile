#!/usr/bin/env python3
"""Five walk-in wizard houses, common-frame cosmetic parts and measured layouts."""
from common import *

U=.125
DIMS=[(9,8),(12,9),(15,11),(19,13),(24,16)]
BASE_PARTS=['body','body_glow','walls','wallpaper','floor','trim','door','windows_glow','roof','banner']
UPPER_PARTS=['body_upper','body_glow_upper','walls_upper','wallpaper_upper','floor_upper','trim_upper','windows_glow_upper']


class Home:
    def __init__(self,tier):
        self.tier=tier
        self.parts={name:{} for name in BASE_PARTS+(UPPER_PARTS if tier>=3 else [])}
        self.colliders=[]
    def put(self,part,p,c):
        if part=='body' and c.startswith('glow'):part='body_glow'
        if p[1]>=28 and self.tier>=3 and part in ['body','body_glow','walls','wallpaper','trim','windows_glow']:
            part+='_upper'
        # Every coordinate has exactly one owner; hide and tint never z-fight.
        for v in self.parts.values(): v.pop(p,None)
        self.parts[part][p]=c
    def fill(self,part,x0,x1,y0,y1,z0,z1,c):
        for x in range(x0,x1):
            for y in range(y0,y1):
                for z in range(z0,z1): self.put(part,(x,y,z),c)
    def merge(self,part,v):
        for p,c in v.items(): self.put(part,p,c)
    def carve(self,x0,x1,y0,y1,z0,z1):
        for v in self.parts.values():
            for p in list(v):
                if x0<=p[0]<x1 and y0<=p[1]<y1 and z0<=p[2]<z1: del v[p]
    def solid(self,x0,x1,y0,y1,z0,z1):
        self.colliders.append([(x0+x1)*U/2,(y0+y1)*U/2,(z0+z1)*U/2,(x1-x0)*U,(y1-y0)*U,(z1-z0)*U])


def gable(b,x0,x1,z0,z1,base,rise):
    mid=(x0+x1-1)/2; span=(x1-x0)/2+4
    for x in range(x0-4,x1+4):
        y=base+round(rise*(1-abs(x-mid)/span))
        for z in range(z0-4,z1+4):
            c='n180' if (abs(x-round(mid))//3)%2 or (z+(x//3%2)*2)%7==0 else 'n220'
            if h(x,y,z)<3: c='n235'
            b.fill('roof',x,x+1,y,y+2,z,z+1,c)
        for z in [z0-4,z1+3]:
            b.fill('roof',x,x+1,y-1,y,z,z+1,'n200')
    for z in [z0,z1-1]:
        for x in range(x0,x1):
            top=base+round(rise*(1-abs(x-mid)/span))
            for y in range(base,top):
                b.put('trim' if x%16==0 or y==base else 'walls',(x,y,z),'n200' if x%16==0 else 'n235')
        v={}; line(v,(x0,base,z),(round(mid),base+rise,z),'n180',2);line(v,(round(mid),base+rise,z),(x1-1,base,z),'n180',2)
        b.merge('trim',v)
    for z in range(z0-4,z1+4): b.fill('roof',round(mid)-1,round(mid)+1,base+rise+2,base+rise+3,z,z+1,'n235')


def window(b,cx,cy,face,axis='z',side=1,round_window=False):
    r=4 if round_window else 5
    for a in range(-r-1,r+2):
        for yy in range(-r-1,r+2):
            d=math.hypot(a,yy) if round_window else max(abs(a),abs(yy)*.85)
            if d>r+1:continue
            for depth in range(3):
                p=(cx+a,cy+yy,face-side*depth) if axis=='z' else (face-side*depth,cy+yy,cx+a)
                for v in b.parts.values():v.pop(p,None)
            p=(cx+a,cy+yy,face) if axis=='z' else (face,cy+yy,cx+a)
            frame=d>=r-.4 or a==0 or yy==0
            b.put('trim' if frame else 'windows_glow',p,'n180' if frame else 'n235')
    if cy<25:
        v={}
        for a in range(-r-1,r+2):
            for depth in range(1,4):
                p=(cx+a,cy-r-3,face+side*depth) if axis=='z' else (face+side*depth,cy-r-3,cx+a)
                v[p]='wood_dark'
                v[p[0],p[1]+1,p[2]]='flower' if a%3==0 else 'leaf'
        b.merge('body',v)


def turret(b,tx,tz,base,rise,r=9,observatory=False):
    v={}
    for y in range(base,base+rise):
        for a in range(-r,r+1):
            for z in range(-r,r+1):
                if r-1.6<math.hypot(a,z)<=r:
                    b.put('trim' if y%12==0 else 'walls',(tx+a,y,tz+z),'n180' if y%12==0 else 'n220')
    window(b,tx,base+rise//2,tz+r,round_window=True)
    top=base+rise
    for y in range(top,top+22):
        rr=(r+3)*(1-(y-top)/23)
        for a in range(-r-3,r+4):
            for z in range(-r-3,r+4):
                if rr-1.8<math.hypot(a,z)<=rr: b.put('roof',(tx+a,y,tz+z),'n180' if y%3==0 else 'n220')
    if observatory:
        crystal(v,tx,top+24,tz,5,14,'glow_cyan')
        ring(v,tx,top+26,tz,7,'brass')
        for dx,dz in [(-8,0),(7,5),(-4,-7)]:v[tx+dx,top+31+dx%3,tz+dz]='glow_green'
    else:
        v[tx,top+23,tz]='brass';v[tx,top+24,tz]='glow_gold'
    b.merge('body',v)


def make(tier):
    w,d=DIMS[tier-1]; cx=-8 if tier<5 else -9
    x0=round((cx-w/2)*8);x1=x0+w*8
    z1=8;z0=z1-d*8;top=27 if tier<3 else 54
    b=Home(tier);door=-64
    # Masonry footing with individual dressed stones and a thin plank surface.
    for x in range(x0-1,x1+1):
        for z in range(z0-1,z1+1):
            for y in [-3,-2]:
                c='mortar' if y==-3 and (x+z)%8==0 else 'stone_light' if h(x,y,z)<4 else 'stone'
                b.put('body',(x,y,z),c)
            b.put('body',(x,-1,z),'plank')
    for x in range(x0+3,x1-3):
        for z in range(z0+3,z1-3):
            b.put('floor',(x,-1,z),'n180' if x%6==0 or (z+(x//6)*7)%31==0 else 'n220')
    b.solid(x0-1,x1+1,-3,0,z0-1,z1+1)
    # Three voxel walls: exterior plaster, core plaster, one voxel inner wallpaper.
    for y in range(top):
        for x in range(x0,x1):
            for z in range(z0,z1):
                edge=min(x-x0,x1-1-x,z-z0,z1-1-z)
                if edge>=3:continue
                beam=(y in [0,1,25,26,28,29,52,53] or
                      (min(x-x0,x1-1-x)<3 and min(z-z0,z1-1-z)<3) or
                      ((z-z0<3 or z1-1-z<3) and (x-x0)%24<2) or
                      ((x-x0<3 or x1-1-x<3) and (z-z0)%24<2))
                part='trim' if beam else 'wallpaper' if edge==2 else 'walls'
                c='n180' if beam else 'n235' if h(x,y,z)>2 else 'n220'
                b.put(part,(x,y,z),c)
    # Decorative diagonal half-timber braces in each front facade panel.
    for yy in ([2,30] if tier>=3 else [2]):
        for x in range(x0+3,x1-18,24):
            v={};line(v,(x,yy+18,z1),(x+18,yy+4,z1),'n200',2);b.merge('trim',v)
    b.carve(door-7,door+7,0,21,z1-4,z1+1)
    for x in [door-9,door+7]:b.fill('trim',x,x+2,0,23,z1-4,z1+1,'n180')
    b.fill('trim',door-9,door+9,21,24,z1-4,z1+1,'n200')
    # Open leaves folded outside along the facade, leaving a 1.75 m clear entry.
    for side in [-1,1]:
        xx=door-15 if side<0 else door+8
        b.fill('door',xx,xx+7,1,20,z1,z1+1,'n220')
        for y in [3,16]:b.fill('door',xx,xx+7,y,y+1,z1+1,z1+2,'n180')
    b.solid(x0,door-7,0,top,z1-3,z1)
    b.solid(door+7,x1,0,top,z1-3,z1)
    b.solid(door-7,door+7,21,top,z1-3,z1)
    b.solid(x0,x1,0,top,z0,z0+3)
    b.solid(x0,x0+3,0,top,z0,z1)
    b.solid(x1-3,x1,0,top,z0,z1)
    for floor in ([0,28] if tier>=3 else [0]):
        for x in range(x0+13,x1-8,24):
            if floor==0 and abs(x-door)<16:continue
            window(b,x,floor+13,z1-1,round_window=tier==1)
            window(b,x,floor+13,z0,side=-1,round_window=tier==1)
        for z in range(z0+13,z1-8,24):
            window(b,z,floor+13,x0,'x',-1,round_window=tier==1)
            window(b,z,floor+13,x1-1,'x',1,round_window=tier==1)
    # Hearth at the back right, with an open firebox and a crooked flue.
    hx=x1-14;hz=z0+4
    v={};box(v,hx-5,hx+6,0,16,hz,hz+6,'stone')
    box(v,hx-3,hx+4,0,10,hz+3,hz+7,'dark')
    box(v,hx-3,hx+4,11,13,hz,hz+8,'stone_light')
    for x in range(hx-2,hx+3):v[x,1,hz+6]='glow_fire';v[x,2,hz+6]='glow_gold'
    for y in range(13,top+30):
        shift=(y//14)%3
        for x in range(hx-2+shift,hx+3+shift):
            for z in range(hz,hz+4):
                if x in [hx-2+shift,hx+2+shift] or z in [hz,hz+3]:v[x,y,z]='mortar' if y%5==0 else 'stone'
    b.merge('body',v);b.solid(hx-5,hx+6,0,16,hz,hz+7)
    b.fill('roof',hx-2,hx+7,top+30,top+32,hz-1,hz+5,'n220')
    stairs=[];ramp=None
    # 28 shallow risers along the left wall, with a matching open stairwell.
    sx=x0+4;sz=z0+13
    if tier>=3:
        for x in range(x0+3,x1-3):
            for z in range(z0+3,z1-3):
                if sx<=x<sx+11 and sz<=z<sz+44:continue
                b.put('floor_upper',(x,27,z),'n180' if x%6==0 else 'n220')
        # Stair ascent towards the rear, then a level landing at the upper floor.
        for k in range(28):
            z=sz+42-round((k+1)*1.5)
            b.fill('body',sx,sx+11,k,k+1,z,z+2,'wood_light')
            b.solid(sx,sx+11,k,k+1,z,z+2)
            if k%4==0:
                b.fill('body',sx,sx+1,k,k+8,z,z+1,'wood_dark')
        v={};line(v,(sx,7,sz+42),(sx,34,sz),'wood_dark');b.merge('body',v)
        # Head-height landing is open to the room on its right.
        stairs=[[sx*U,sz*U,(sx+11)*U,(sz+42)*U]]
        ramp=[3.5,0.0,'z']
        # Two slab colliders split round the stairwell; no invisible ceiling over stairs.
        b.solid(sx+11,x1-3,27,28,z0+3,z1-3)
        b.solid(x0+3,sx+11,27,28,z0+3,sz)
        b.solid(x0+3,sx+11,27,28,sz+44,z1-3)
    # Built-in shallow shelves, away from construction anchors.
    for y in [21,24]:b.fill('body',door-9,door+8,y,y+1,z0+3,z0+6,'wood_dark')
    rise=24+tier*5
    gable(b,x0,x1,z0,z1,top,rise)
    window(b,round((x0+x1)/2),top+11,z1-1,round_window=True)
    # A smaller cross-gabled wing and roof dormers break the long silhouette.
    if tier>=2:
        # A projecting glazed bay gives the cottage a real additional facade volume.
        bz=z1-29
        b.carve(x1-3,x1,8,23,bz-6,bz+7)
        b.fill('trim',x1-3,x1+5,7,9,bz-7,bz+8,'n200')
        for z in [bz-7,bz+7]:b.fill('walls',x1-3,x1+5,9,23,z,z+1,'n235')
        b.fill('walls',x1+4,x1+5,9,23,bz-7,bz+8,'n235')
        window(b,bz,16,x1+4,'x',1)
        for x in range(x1-3,x1+7):b.fill('roof',x,x+1,25-(x-x1)//3,27-(x-x1)//3,bz-9,bz+10,'n200')
        # Dormers stand above, and visibly cut through, the main roof surface.
        count=1 if tier==2 else 2 if tier<5 else 3
        centers=[round(x0+(i+1)*(x1-x0)/(count+1)) for i in range(count)]
        for wx in centers:
            localrise=round(rise*(1-abs(wx-(x0+x1)/2)/((x1-x0)/2+4)))
            base=top+localrise-5
            for p in list(b.parts['roof']):
                if wx-10<=p[0]<=wx+10 and z1-12<=p[2]<=z1+5:del b.parts['roof'][p]
            b.fill('walls',wx-8,wx+9,base-4,base+8,z1+2,z1+3,'n235')
            gable(b,wx-9,wx+10,z1-12,z1+3,base+8,12)
            window(b,wx,base+2,z1+2,round_window=True)
        # A low octagonal tower stub grows into a pointed turret at tier 3.
        turret(b,x0+12,z1-13,top-5,12 if tier==2 else 26)
    if tier>=4:turret(b,x1-12,z1-13,top-5,31)
    if tier==5:turret(b,x1-17,z0+18,top-2,49,r=12,observatory=True)
    if tier>=4:
        # Balcony over the front door; supports and narrow railing balusters.
        b.fill('body',door-15,door+16,27,28,z1,z1+6,'wood_light')
        for x in range(door-15,door+16,3):b.fill('trim',x,x+1,28,35,z1+5,z1+6,'n220')
        b.fill('trim',door-15,door+16,35,36,z1+5,z1+6,'n235')
        # Open balcony doorway in the upper facade.
        b.carve(door-5,door+5,28,48,z1-3,z1)
        # Replace the entry header collider with separate ground and balcony headers.
        header=[(door-7+door+7)*U/2,(21+top)*U/2,(z1-3+z1)*U/2,14*U,(top-21)*U,3*U]
        b.colliders.remove(header)
        b.solid(door-7,door+7,21,28,z1-3,z1)
        b.solid(door-7,door-5,28,48,z1-3,z1)
        b.solid(door+5,door+7,28,48,z1-3,z1)
        b.solid(door-7,door+7,48,top,z1-3,z1)
        b.solid(door-15,door+16,27,28,z1,z1+6)
        b.solid(door-15,door+16,28,36,z1+5,z1+6)
        for x in [door-6,door+5]:b.fill('trim',x,x+1,28,49,z1-2,z1+1,'n200')
        # Silver rune band with restrained emissive glyphs.
        for x in range(x0+5,x1-4,9):
            for dx,dy in [(0,0),(1,1),(2,2),(3,1),(4,0),(2,-1)]:b.put('body',(x+dx,30+dy,z1),'glow_cyan')
    # Front pennants, lantern brackets and carefully placed vines.
    for x in [door-19,door+19]:
        b.fill('trim',x-3,x+4,23,24,z1+2,z1+3,'n200')
        for y in range(13,23):
            for a in range(-2,3):
                if y>15 or abs(a)<y-12:b.put('banner',(x+a,y,z1+2),'n235' if a%2 else 'n220')
    v={}
    for x in [door-11,door+11]:
        line(v,(x,21,z1),(x,21,z1+4),'iron');lantern(v,x,15,z1+4)
    if tier>=2:
        for y in range(2,top-4):
            x=x1-5+round(math.sin(y*.35)*2);v[x,y,z1]='leaf'
            if y%3==0:v[x-1,y,z1+1]='leaf_light'
            if y%7==0:v[x+1,y,z1+1]='flower'
    b.merge('body',v)
    allv={p:c for part in b.parts.values() for p,c in part.items()}
    lo,size=fit_frame(allv);assert max(size)<=256
    folder=ROOT/'props/fellowship'/f'house_t{tier}';folder.mkdir(parents=True,exist_ok=True)
    for name,v in b.parts.items():
        assert v,name
        write_vox(folder/(name+'.vox'),v,PAL,lo,size)
    dump(folder/'rig.json',dict(voxel_size=U,frame_min=lo,frame_size=size,
                               parts={n:{'frame_min':lo,'glow':'glow' in n} for n in b.parts}))
    footprint=[min(p[0] for p in allv)*U,min(p[2] for p in allv)*U,(max(p[0] for p in allv)+1)*U,(max(p[2] for p in allv)+1)*U]
    assert footprint[0]>=-22 and footprint[2]<=6 and footprint[1]>=-22 and footprint[3]<=2
    layout=dict(footprint=footprint,door=[-8,0,z1*U],storeys=[0.,3.5] if tier>=3 else [0.],roof_y=top*U,
                inside=[[(x0+3)*U,(z0+3)*U,(x1-3)*U,(z1-3)*U,0.]],
                colliders=b.colliders,stairs=stairs,ramp=ramp,slots={},camera={'inside':[-8,2.4,-3.0],'outside':[-2,11,12]})
    if tier>=3:
        # Walkable upper rectangles exclude the stairwell instead of implying a
        # continuous floor across its opening.
        layout['inside'] += [
            [(sx+11)*U,(z0+3)*U,(x1-3)*U,(z1-3)*U,3.5],
            [(x0+3)*U,(z0+3)*U,(sx+11)*U,sz*U,3.5],
            [(x0+3)*U,(sz+44)*U,(sx+11)*U,(z1-3)*U,3.5]]
    return layout


def slots(layout,tier,catalog):
    x0,z0,x1,z1,_=layout['inside'][0]
    # Front props face rear (-Z), back props face front (+Z), side props face inward.
    positions={
        'bench':[-10,0,z1-.65,0], 'i1':[x1-1.15,0,-1.7,math.pi/2],
        'i2':[x0+.7,0,-1.5,-math.pi/2], 'i3':[x1-.7,0,-4,math.pi/2],
        'i4':[-9.5,0,z0+1.15,math.pi], 'i5':[-6.3,0,z0+.7,math.pi],
        'i6':[-12.5,0,z0+1.15,math.pi], 'vault':[-7.5,0,z0+2.15,math.pi],
        'i7':[x1-1.65,0,-5,math.pi/2],
        'u1':[x1-1.15,3.5,-1.6,math.pi/2], 'u2':[-8.5,3.5,z0+1.15,math.pi],
        'u3':[-5.5,3.5,z0+.7,math.pi], 'u4':[-11.3,3.5,-.4,0],
        'u5':[-11.5,3.5,z0+1.15,math.pi], 'u6':[-4,3.5,-.4,0],
        'u7':[x1-1.65,3.5,-5.5,math.pi/2], 'u8':[-2.2,3.5,z0+1.15,math.pi],
        'y1':[-17,0,8,0], 'y2':[-11,0,8,0], 'y3':[-4.5,0,8,0],
        'y4':[3,0,8,0], 'y5':[-17,0,15,0], 'y6':[-10,0,15,0],
        'pet_yard':[15,0,6,0,14,24]}
    # Give the widening houses stable anchors while filling their added perimeter.
    if tier>=4:
        positions['i3']=[x1-.7,0,-7.2,math.pi/2]
        positions['i4']=[x1-1.15,0,-4.5,math.pi/2]
        positions['i5']=[-13.2,0,-.4,0]
    if tier==5:
        positions['i4']=[x1-1.15,0,-8.5,math.pi/2]
        positions['i3']=[x1-.7,0,-11,math.pi/2]
    unlocked=[s for t in catalog['tiers'][:tier] for s in t['slots']]
    layout['slots']={s:positions[s] for s in unlocked}


def main():
    catalog=json.loads((ROOT/'scripts/fellowship/fellowship_catalog.json').read_text())
    layouts={}
    for tier in range(1,6):
        layout=make(tier);slots(layout,tier,catalog);layouts[str(tier)]=layout
        print('house_t'+str(tier),layout['footprint'],len(layout['slots']),'slots')
    dump(ROOT/'scripts/fellowship/house_layouts.json',layouts)

if __name__=='__main__':main()
