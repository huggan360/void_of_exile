#!/usr/bin/env python3
"""Registrar and Market Clerk: standard local-pivot NPC rigs and voxel portraits."""
from common import *
import copy
import make_city_npcs as city


def main():
    for role,base,index in [('registrar','elder',10),('market_clerk','vendor',3)]:
        parts,pal=city.make(base,index);b=parts['body']
        pal.update(PAL);pal['coat']=(63,113,125) if role=='registrar' else (149,78,94)
        pal['skin']=(235,183,140) if role=='registrar' else (176,120,87)
        pal['hair']=(228,219,197) if role=='registrar' else (70,47,38)
        if role=='registrar':
            # Older round face, moustache, small brass spectacles and crooked wizard hat.
            for x in [-2,2]:
                ring(b,x,19,-5,2,'brass','z')
                b[x,19,-6]='dark';b[x,20,-6]='cream'
            line(b,(-1,19,-6),(1,19,-6),'brass')
            box(b,-2,3,16,17,-5,-4,'hair')
            box(b,-5,6,22,23,-4,5,'navy')
            for y in range(23,36):
                r=max(1,4-(y-23)//3);shift=max(0,(y-29)//2)
                ell(b,(shift,y,0),(r,1,r),'navy')
            box(b,-4,5,23,24,-3,4,'gold');b[0,25,-4]='glow_green'
            # Ledger tucked under left arm, with a gilt spine and paper fore edge.
            a=parts['arm_l'];box(a,-4,2,-7,0,-4,1,'navy')
            box(a,-4,-3,-7,0,-5,1,'brass');box(a,-2,2,-6,-1,-5,-4,'paper')
            box(a,-1,1,-4,-3,-6,-5,'red')
            line(parts['arm_r'],(0,-6,-2),(3,0,-3),'paper')
        else:
            # Cream apron, rolled cuffs, spectacles-free face and small merchant cap.
            box(b,-3,4,5,14,-4,-3,'cream');box(b,-2,3,8,11,-5,-4,'wood_light')
            for x in [-2,2]:box(b,x,x+1,13,16,-4,-3,'cream')
            box(b,-5,6,21,23,-3,4,'teal');ell(b,(0,23,0),(4,2,3),'teal')
            for arm in [parts['arm_l'],parts['arm_r']]:box(arm,-2,2,-5,-3,-2,2,'cream')
            # Brass beam balance carried level in the right hand.
            a=parts['arm_r'];line(a,(0,-6,-3),(0,3,-3),'brass')
            line(a,(-5,3,-3),(5,3,-3),'brass')
            for x in [-5,5]:
                line(a,(x,3,-3),(x,-1,-3),'brass');ell(a,(x,-2,-3),(2,1,2),'gold')
            a[0,4,-3]='glow_amber'
        rig=copy.deepcopy(json.loads((ROOT/'creatures/caretaker/rig.json').read_text()))
        rig['voxel_size']=.059 if role=='registrar' else .073
        rig['waddle']=.18
        folder=ROOT/'creatures'/('npc_'+role);folder.mkdir(parents=True,exist_ok=True)
        for side,x in [('l',-4),('r',4)]:rig['limbs']['arm_'+side]['pivot']=[x,13,0]
        for side,x in [('l',-2),('r',2)]:rig['limbs']['leg_'+side]['pivot']=[x,5,0]
        rig['hand']=[4,6,-3]
        for v in parts.values():
            if not any(c.startswith('glow') for c in v.values()):
                pin=next((p for p,c in v.items() if c=='brass'),next(iter(v)))
                v[pin]='glow_amber'
        full=dict(b)
        for spec in rig['limbs'].values():
            for p,c in parts[spec['part']].items():full[tuple(round(p[k]+spec['pivot'][k]) for k in range(3))]=c
        for name,v in {**parts,'model':full}.items():
            lo,size=fit_frame(v)
            for suffix,points in [('',{p:c for p,c in v.items() if not c.startswith('glow')}),('_glow',{p:c for p,c in v.items() if c.startswith('glow')})]:
                write_vox(folder/(name+suffix+'.vox'),points,pal,lo,size)
            if name!='model':rig['parts'][name]=dict(frame_min=lo,glow=True)
        dump(folder/'rig.json',rig)
        (folder/'portrait.png').write_bytes(city.portrait(b,pal))
        print('Created npc_'+role)

if __name__=='__main__':main()
