#!/usr/bin/env python3
"""Top-down plot anchor review, complementary to the indoor voxel cut-aways."""
from common import *
from PIL import Image,ImageDraw,ImageFont
from render_previews import BOLD,FONT


def main():
    layouts=json.loads((ROOT/'scripts/fellowship/house_layouts.json').read_text())
    catalog=json.loads((ROOT/'scripts/fellowship/fellowship_catalog.json').read_text())
    sheet=Image.new('RGB',(5*500,560),'#1b232b')
    for i,(tier,layout) in enumerate(layouts.items()):
        im=Image.new('RGB',(500,560),'#1b232b');d=ImageDraw.Draw(im)
        def p(x,z):return (250+x*9,280+z*9)
        d.rectangle((*p(-24,-24),*p(24,24)),fill='#334839',outline='#9da99c',width=2)
        for a in range(-20,24,4):
            d.line([p(a,-24),p(a,24)],fill='#3a5140');d.line([p(-24,a),p(24,a)],fill='#3a5140')
        x0,z0,x1,z1=layout['footprint']
        d.rectangle((*p(x0,z0),*p(x1,z1)),fill='#868a7d')
        d.text(p(x0+1,z0+1),'House',font=ImageFont.truetype(FONT,14),fill='white')
        x,y,z=layout['door'];d.line([p(x,z),p(x,21)],fill='#b5aa86',width=13)
        for name,a in layout['slots'].items():
            spec=catalog['slots'][name]
            if spec['area']!='yard':continue
            x,y,z,yaw=a[:4]
            if name=='pet_yard':
                w,depth=a[4:];color='#e4c47f'
            else:w=depth={'S':1.2,'M':2,'L':3,'XL':4}[spec['size']];color='#b7df8e'
            d.rectangle((*p(x-w/2,z-depth/2),*p(x+w/2,z+depth/2)),outline=color,width=2)
            xx,zz=p(x,z);d.ellipse((xx-4,zz-4,xx+4,zz+4),fill=color)
            d.text((xx+7,zz-8),name,font=ImageFont.truetype(BOLD,14),fill=color)
        d.text((30,18),'T'+tier+' - plot anchors',font=ImageFont.truetype(BOLD,23),fill='#f0eddd')
        d.text((30,510),'48 x 48 m   Front +Z downward',font=ImageFont.truetype(FONT,16),fill='#f0eddd')
        im.save(PREVIEW/f'house_t{tier}_plot.png');sheet.paste(im,(i*500,0))
    sheet.save(PREVIEW/'plots_contact.png')

if __name__=='__main__':main()
