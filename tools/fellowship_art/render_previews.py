#!/usr/bin/env python3
"""Dependency-light orthographic voxel face renderer. Reviews exported VOX, not source shapes."""
from common import *
import struct
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from preview_voxel_batch import assemble
FONT='/usr/share/fonts/TTF/DejaVuSans.ttf'
BOLD='/usr/share/fonts/TTF/DejaVuSans-Bold.ttf'
BG=(27,35,43)


def read(path):
    data=path.read_bytes();pos=20;points=[];palette=[];size=None
    while pos<len(data):
        tag,n,_=struct.unpack_from('<4sII',data,pos);payload=data[pos+12:pos+12+n];pos+=12+n
        if tag==b'SIZE':sz,sx,sy=struct.unpack('<III',payload);size=(sx,sy,sz)
        elif tag==b'XYZI':points=[tuple(payload[i:i+4]) for i in range(4,len(payload),4)]
        elif tag==b'RGBA':palette=[tuple(payload[i:i+3]) for i in range(0,1024,4)]
    assert size and len(palette)==256,path
    return {(x,y,z):palette[c-1] for z,x,y,c in points},size


def model(folder,house=False):
    rig=json.loads((folder/'rig.json').read_text());v={}
    if house:
        tint={'walls':(240,222,196),'wallpaper':(232,216,192),'floor':(168,122,76),
              'trim':(122,82,50),'roof':(70,140,136),'door':(60,106,176),'windows_glow':(255,216,144),'banner':(198,245,102)}
        for path in sorted(folder.glob('*.vox')):
            name=path.stem;part=name.removesuffix('_upper');origin=rig['frame_min']
            points,_=read(path)
            for p,c in points.items():
                cc=tuple(min(255,round(k*c[0]/235)) for k in tint[part]) if part in tint else c
                v[tuple(p[k]+origin[k] for k in range(3))]=(cc,'glow' in part,name)
    else:
        origin=rig['parts']['body']['frame_min']
        for name in ['body','body_glow']:
            points,_=read(folder/(name+'.vox'))
            for p,c in points.items():v[tuple(p[k]+origin[k] for k in range(3))]=(c,'glow' in name,name)
    return v


def render(v,width=1000,height=800,yaw=145,elevation=30,anchors=None,unit=.125,title=''):
    angle=math.radians(yaw);e=math.radians(elevation)
    eye=np.array([math.sin(angle)*math.cos(e),math.sin(e),-math.cos(angle)*math.cos(e)])
    right=np.array([-math.cos(angle),0,-math.sin(angle)]);up=np.cross(eye,right)
    points=np.array(list(v),dtype=float)
    px=points@right;py=points@up
    scale=min((width-90)/(np.ptp(px)+4),(height-110)/(np.ptp(py)+4))
    ox=width/2-(px.min()+px.max())*scale/2
    oy=height/2+(py.min()+py.max())*scale/2+12
    def project(p):return (ox+float(np.dot(p,right))*scale,oy-float(np.dot(p,up))*scale)
    faces=[]
    shapes=[((1,0,0),[(1,0,0),(1,1,0),(1,1,1),(1,0,1)],.83),
            ((-1,0,0),[(0,0,0),(0,0,1),(0,1,1),(0,1,0)],.74),
            ((0,1,0),[(0,1,0),(0,1,1),(1,1,1),(1,1,0)],1.08),
            ((0,0,-1),[(0,0,0),(0,1,0),(1,1,0),(1,0,0)],.87),
            ((0,0,1),[(0,0,1),(1,0,1),(1,1,1),(0,1,1)],.96)]
    active=[]
    for normal,corners,light in shapes:
        n=np.array(normal)
        if n@eye<=0:continue
        offsets=[(float(np.dot(c,right))*scale,-float(np.dot(c,up))*scale) for c in corners]
        active.append((normal,n@eye*.5,offsets,light))
    for pos,(color,glow,*_) in v.items():
        x,y,z=pos
        px0=ox+(x*right[0]+z*right[2])*scale
        py0=oy-(x*up[0]+y*up[1]+z*up[2])*scale
        depth=x*eye[0]+y*eye[1]+z*eye[2]
        for normal,delta,offsets,light in active:
            if (x+normal[0],y+normal[1],z+normal[2]) in v:continue
            rgb=tuple(min(255,round(c*(1.12 if glow else light))) for c in color)
            faces.append((depth+delta,[(px0+a,py0+b) for a,b in offsets],rgb,glow))
    im=Image.new('RGB',(width,height),BG);d=ImageDraw.Draw(im)
    glow_im=Image.new('RGB',im.size,(0,0,0));gd=ImageDraw.Draw(glow_im)
    for _,poly,color,glow in sorted(faces,key=lambda f:f[0]):
        d.polygon(poly,fill=color)
        if glow:gd.polygon(poly,fill=tuple(c//7 for c in color))
    from PIL import ImageChops
    im=ImageChops.add(im,glow_im.filter(ImageFilter.GaussianBlur(5)))
    d=ImageDraw.Draw(im)
    if anchors:
        for name,a,spec in anchors:
            x,y,z,yaw=a[:4];color={'S':'#ffb0ca','M':'#72dce3','L':'#b2df83','XL':'#e9c77f','bench':'#e7e5d6'}.get(spec['size'],'white')
            radius={'S':.6,'M':1,'L':1.5,'XL':2,'bench':.9}[spec['size']]
            corners=[project((xx/unit,(y+.03)/unit,zz/unit)) for xx,zz in [(x-radius,z-radius),(x+radius,z-radius),(x+radius,z+radius),(x-radius,z+radius),(x-radius,z-radius)]]
            d.line(corners,fill=color,width=2)
            p=project((x/unit,(y+.08)/unit,z/unit));q=project(((x-math.sin(yaw)*.5)/unit,(y+.08)/unit,(z-math.cos(yaw)*.5)/unit))
            d.ellipse((p[0]-5,p[1]-5,p[0]+5,p[1]+5),fill=color)
            d.line([p,q],fill=color,width=3)
            d.text((p[0]+7,p[1]-15),name,font=ImageFont.truetype(BOLD,14),fill=color,stroke_width=2,stroke_fill=BG)
    d.text((25,18),title,font=ImageFont.truetype(BOLD,24),fill=(234,235,219))
    return im


def main():
    PREVIEW.mkdir(parents=True,exist_ok=True)
    catalog=json.loads((ROOT/'scripts/fellowship/fellowship_catalog.json').read_text())
    layouts=json.loads((ROOT/'scripts/fellowship/house_layouts.json').read_text())
    outside_sheet=Image.new('RGB',(5*440,370),BG)
    inside_sheet=Image.new('RGB',(5*440,760),BG)
    for tier in range(1,6):
        v=model(ROOT/'props/fellowship'/f'house_t{tier}',True)
        title=f'T{tier} - '+catalog['tiers'][tier-1]['name']
        im=render(v,1200,900,title=title)
        im.save(PREVIEW/f'house_t{tier}_outside.png');outside_sheet.paste(im.resize((440,330)),((tier-1)*440,20))
        for level in range(2 if tier>=3 else 1):
            # Cut-away includes floor surface and low perimeter walls of that storey.
            floor=level*28
            cut={p:rec for p,rec in v.items()
                 if floor-3<=p[1]<=floor+(26 if rec[2].startswith('body') else 11)
                 and rec[2]!='roof' and (not rec[2].endswith('_upper') if level==0 else True)}
            anchors=[(k,a,catalog['slots'][k]) for k,a in layouts[str(tier)]['slots'].items() if catalog['slots'][k]['area']=='inside' and catalog['slots'][k]['floor']==level]
            im=render(cut,1200,900,elevation=67,anchors=anchors,title=f'T{tier} - '+('Ground floor' if level==0 else 'Upper floor'))
            im.save(PREVIEW/f'house_t{tier}_inside_{level}.png');inside_sheet.paste(im.resize((440,330)),((tier-1)*440,level*380+20))
        print('Previewed house',tier,flush=True)
    outside_sheet.save(PREVIEW/'houses_outside_contact.png');inside_sheet.save(PREVIEW/'houses_inside_contact.png')
    paths=sorted(p for p in (ROOT/'props/fellowship').iterdir() if (p/'building.json').exists())
    cards=[]
    for folder in paths:
        im=render(model(folder),650,600,yaw=32,elevation=30,unit=.05,title=folder.name)
        im.save(PREVIEW/(folder.name+'.png'));cards.append(im)
    for start in range(0,len(cards),16):
        sheet=Image.new('RGB',(4*360,4*340),BG)
        for j,im in enumerate(cards[start:start+16]):sheet.paste(im.resize((360,332)),((j%4)*360,(j//4)*340))
        sheet.save(PREVIEW/f'props_contact_{start//16+1}.png')
    for name in ['fellowship_hall_house','fellowship_hall_roof']:
        v=model(ROOT/'props/vesperis'/name)
        if name.endswith('house'):hall=v
        else:hall.update(v)
    render(hall,1400,1000,yaw=32,title='Fellowship Hall').save(PREVIEW/'fellowship_hall_outside.png')
    v=model(ROOT/'props/vesperis/fellowship_hall_house')
    cut={p:rec for p,rec in v.items() if p[1]<=23}
    render(cut,1400,1000,yaw=32,elevation=67,title='Fellowship Hall - reception and map room').save(PREVIEW/'fellowship_hall_inside.png')
    for role in ['registrar','market_clerk']:
        v,_=assemble(ROOT/'creatures'/('npc_'+role))
        render(v,650,700,yaw=25,elevation=12,title='npc_'+role).save(PREVIEW/('npc_'+role+'.png'))
    print('Rendered',len(cards),'props, 5 houses, Hall and NPCs',flush=True)

if __name__=='__main__':main()
