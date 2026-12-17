#!/usr/bin/env python3
"""Walk-in civic hall using the unmodified Vesperis House/save/bake pipeline."""
from common import *
from make_vesperis_houses import House, save, SELECTED
import make_pet_store as pet

# Same detail density and helper construction as the Pet Store, expanded to 16 x 12 m.
HX,HZ,TOP=64,48,36
FONT={
 'F':['11111','10000','10000','11110','10000','10000','10000'],
 'E':['11111','10000','10000','11110','10000','10000','11111'],
 'L':['10000','10000','10000','10000','10000','10000','11111'],
 'O':['01110','10001','10001','10001','10001','10001','01110'],
 'W':['10001','10001','10001','10101','10101','10101','01010'],
 'S':['01111','10000','10000','01110','00001','00001','11110'],
 'H':['10001','10001','10001','11111','10001','10001','10001'],
 'I':['11111','00100','00100','00100','00100','00100','11111'],
 'P':['11110','10001','10001','11110','10000','10000','10000']}
REGISTRAR=[0,0,4.875]


def main():
    SELECTED.clear()
    PAL['plaster_pink']=(236,196,190)
    PAL['plaster']=(240,222,196)
    b=House();v=b.v
    pet.HX=HX;pet.HZ=HZ;pet.TOP=TOP;pet.DOOR=12
    pet.shell(b)
    b.solid(-HX-2,HX+3,-3,0,-HZ-2,HZ+3)
    # Broad arched double doorway, with its leaves folded open against the facade.
    b.carve(-12,13,0,25,-HZ-1,-HZ+4)
    for x in [-14,13]:box(v,x,x+2,0,27,-HZ-2,-HZ+3,'wood_dark')
    box(v,-14,15,25,28,-HZ-2,-HZ+3,'wood_light')
    for x in [-24,15]:
        plank(v,x,x+10,1,24,-HZ-2,-HZ-1)
        for y in [4,20]:box(v,x,x+10,y,y+1,-HZ-3,-HZ-2,'brass')
    for x in [-43,43]:b.window(x,15,-HZ,-1,18,16)
    for side in [-1,1]:
        for z in [-24,0,24]:b.window(z,18,side*HX,side*2,10,16)
    for x in [-42,42]:b.window(x,19,HZ,1,10,12,flowers=False)
    # Glowing hand-lettered name on its carved lintel panel.
    box(v,-34,35,29,40,-HZ-3,-HZ,'wood_dark')
    for x in [-35,34]:box(v,x,x+2,28,41,-HZ-4,-HZ,'wood_light')
    for y in [28,40]:box(v,-35,36,y,y+1,-HZ-4,-HZ,'brass')
    for i,ch in enumerate('FELLOWSHIP'):
        for row,bits in enumerate(FONT[ch]):
            for k,bit in enumerate(bits):
                if bit=='1':v[29-i*6-k,31+6-row,-HZ-4]='glow_gold'
    # Many fellowship colours, hanging both outside and across the rear wall.
    for x,c in [(-57,'red'),(-28,'blue'),(28,'plum'),(57,'teal')]:
        box(v,x-4,x+5,28,29,-HZ-3,-HZ-2,'brass')
        for y in range(12,28):
            for a in range(-3,4):
                if y>=15 or abs(a)<=y-11:v[x+a,y,-HZ-3]=c
        rune_points=[(0,0),(-1,1),(0,2),(1,3),(2,2)]
        for a,dy in rune_points:v[x+a,20+dy,-HZ-4]='gold'
    for x in [-16,16]:lantern(v,x,15,-HZ-6)
    # Reception desk with clerks' ledgers, quills and a little crystal bell.
    box(v,-37,38,0,8,25,32,'wood')
    plank(v,-39,40,8,10,24,34)
    for x in range(-35,36,10):box(v,x,x+2,0,8,24,25,'wood_dark');rune(v,x,2,23)
    box(v,-18,-5,10,12,25,32,'navy');box(v,-17,-6,12,13,26,31,'paper')
    line(v,(-12,13,26),(-12,13,30),'red')
    bottle(v,19,10,28,'navy');line(v,(19,15,28),(24,23,28),'paper')
    ell(v,(6,13,28),(3,3,3),'glow_cyan')
    b.solid(-39,40,0,10,24,34)
    # Back bookshelves leave a clear 1.1 m aisle behind reception.
    for x in [-53,31]:
        for y in [6,14,23]:
            box(v,x,x+22,y,y+1,HZ-7,HZ-3,'wood_dark')
            books(v,x+1,y+1,HZ-6,9)
        b.solid(x,x+22,0,29,HZ-7,HZ-3)
    for x,c in [(-24,'red'),(-12,'blue'),(0,'teal'),(12,'plum'),(24,'gold')]:
        box(v,x-4,x+5,17,32,HZ-3,HZ-2,c)
        line(v,(x-4,33,HZ-4),(x+4,33,HZ-4),'brass')
        ring(v,x,26,HZ-4,2,'cream','z')
    # Map table with brass compass, coloured landforms and luminous routes.
    tx,tz=-23,-3
    for x in [tx-13,tx+13]:
        for z in [tz-9,tz+9]:box(v,x-1,x+2,0,6,z-1,z+2,'wood_dark')
    plank(v,tx-16,tx+17,6,8,tz-12,tz+13)
    box(v,tx-14,tx+15,8,9,tz-10,tz+11,'paper')
    for x in range(tx-12,tx+13):
        for z in range(tz-9,tz+10):
            if math.sin(x*.45)+math.cos(z*.6)>.3:v[x,9,z]='leaf_light'
    line(v,(tx-9,10,tz-7),(tx+9,10,tz+6),'glow_cyan')
    ring(v,tx+8,10,tz-5,3,'brass')
    for x,z in [(tx-8,tz-5),(tx+7,tz+4)]:v[x,11,z]='red';v[x,12,z]='gold'
    b.solid(tx-16,tx+17,0,9,tz-12,tz+13)
    # A central embroidered rug and side benches leave a generous entrance aisle.
    for x in range(-9,27):
        for z in range(-35,16):
            v[x,0,z]='gold' if x in [-9,26] or z in [-35,15] else 'navy' if (x+z)%8 else 'teal'
    for x in [-HX+8,HX-15]:
        for z in [-25,3]:
            plank(v,x,x+8,4,6,z,z+18)
            box(v,x+7,x+9,6,14,z,z+18,'wood_dark')
            for zz in [z+2,z+14]:box(v,x+1,x+7,0,4,zz,zz+2,'wood_dark')
            b.solid(x,x+9,0,14,z,z+18)
    for x in [-30,0,30]:
        for z in [-20,14]:
            line(v,(x,TOP,z),(x,TOP-5,z),'iron');lantern(v,x,TOP-11,z)
    save('fellowship_hall_house',v,PAL,info=dict(kind='fellowship_hall',colliders=b.colliders,registrar=REGISTRAR,front='-Z',floor_y=0))
    roof=House();roof.roof(HX,HZ,TOP,28,False,over=5)
    # Gable infill, a large civic clock, and decorative crest on the roof front.
    rv=roof.v
    for z in [-HZ,HZ]:
        for x in range(-HX,HX+1):
            yy=TOP+round((1-abs(x)/(HX+5))*28)
            for y in range(TOP,yy):rv[x,y,z]='plaster' if x%16 else 'beam'
    for x in range(-12,13):
        for y in range(43,64):
            if math.hypot(x,y-53)<10:rv[x,y,-HZ-1]='cream'
    ring(rv,0,53,-HZ-2,10,'brass','z',2)
    for x,y in [(0,61),(8,53),(0,45),(-8,53)]:rv[x,y,-HZ-3]='wood_dark'
    line(rv,(0,53,-HZ-3),(0,59,-HZ-3),'wood_dark')
    line(rv,(0,53,-HZ-3),(5,51,-HZ-3),'wood_dark')
    # Crest finial: silver tree branches surrounding a lime crystal.
    line(rv,(0,64,-HZ),(0,73,-HZ),'silver',2)
    for side in [-1,1]:
        line(rv,(0,66,-HZ),(side*6,71,-HZ),'silver',2)
        line(rv,(0,68,-HZ),(side*4,74,-HZ),'silver')
    crystal(rv,0,72,-HZ,3,8,'glow_green')
    for side in [-1,1]:
        cx=side*37
        for x in range(cx-8,cx+9):
            for z in range(-22,-7):
                rv[x,TOP+22-round(abs(x-cx)*.7),z]='roof_light' if (x+z)%4 else 'roof_dark'
        for x in range(cx-6,cx+7):
            for y in range(TOP+9,TOP+19):rv[x,y,-22]='glow_gold' if abs(x-cx)<4 and y<TOP+16 else 'wood_dark'
    hallpal=dict(PAL,roof=(70,140,136),roof_light=(98,170,160),roof_dark=(44,98,100))
    save('fellowship_hall_roof',rv,hallpal,info=dict(kind='fellowship_hall_roof',colliders=[]))

# Use the same prop helpers as the construction generator, without running it.
from make_fellowship_props import bottle, rune
if __name__=='__main__':main()
