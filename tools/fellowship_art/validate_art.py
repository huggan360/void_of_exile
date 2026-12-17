#!/usr/bin/env python3
"""Validate deliverable contracts against exported geometry and catalogue, no writes."""
from common import *
from render_previews import read


def overlap(a,b):
    return min(a[2],b[2])-max(a[0],b[0])>1e-6 and min(a[3],b[3])-max(a[1],b[1])>1e-6


def main():
    catalog=json.loads((ROOT/'scripts/fellowship/fellowship_catalog.json').read_text())
    layouts=json.loads((ROOT/'scripts/fellowship/house_layouts.json').read_text())
    problems=[];nvox=0
    for folder in sorted((ROOT/'props/fellowship').iterdir()):
        if not folder.is_dir():continue
        rig=json.loads((folder/'rig.json').read_text());frames=set();occupied=set()
        for path in folder.glob('*.vox'):
            v,size=read(path);nvox+=1;frames.add(size)
            if not all(all(0<=p[k]<size[k] for k in range(3)) for p in v):problems.append(str(path)+' out of frame')
            if occupied & v.keys():problems.append(str(path)+' overlapping part voxels')
            occupied.update(v)
            if folder.name.startswith('house_t'):
                stem=path.stem.removesuffix('_upper')
                if stem not in ['body','body_glow'] and any(c[0]!=c[1] or c[1]!=c[2] or c[0] not in [180,200,220,235] for c in v.values()):problems.append(str(path)+' non-neutral tint palette')
                origin=rig['frame_min']
                if path.stem.endswith('_upper') and stem!='floor' and any(p[1]+origin[1]<28 for p in v):problems.append(str(path)+' below upper floor')
                if stem in ['body','body_glow','walls','wallpaper','trim','windows_glow'] and not path.stem.endswith('_upper') and int(folder.name[-1])>=3 and any(p[1]+origin[1]>=28 for p in v):problems.append(str(path)+' unsplit upper geometry')
        if len(frames)!=1:problems.append(str(folder)+' mismatched frames')
        if not folder.name.startswith('house_t'):
            unit=rig['voxel_size'];origin=rig['parts']['body']['frame_min']
            if origin[1]+min(p[1] for p in occupied)!=0:problems.append(str(folder)+' not standing on ground')
            extent=next(iter(frames))
            if abs((origin[0]+extent[0]/2)*unit)>unit/2+.001 or abs((origin[2]+extent[2]/2)*unit)>unit/2+.001:problems.append(str(folder)+' not centred')
    for key,layout in layouts.items():
        tier=int(key);expected={s for t in catalog['tiers'][:tier] for s in t['slots']}
        if set(layout['slots'])!=expected:problems.append(key+' missing slots')
        boxes=[]
        yard_boxes=[]
        for name,a in layout['slots'].items():
            spec=catalog['slots'][name]
            if spec['area']=='yard':
                x,y,z,yaw=a[:4]
                w,d=a[4:] if name=='pet_yard' else (dict(S=1.2,M=2,L=3,XL=4)[spec['size']],)*2
                rect=[x-w/2,z-d/2,x+w/2,z+d/2]
                assert min(rect)>=-24 and max(rect)<=24 and y==0
                assert not overlap(rect,layout['footprint']),(key,name,'yard overlaps house')
                for other,other_rect in yard_boxes:assert not overlap(rect,other_rect),(key,name,other,'yard overlap')
                yard_boxes.append((name,rect))
                if name=='pet_yard':assert rect==[8,-6,22,18]
                continue
            x,y,z,yaw=a
            w,d=(1.8,1) if name=='bench' else (dict(S=1.2,M=2,L=3,XL=4)[spec['size']],)*2
            if abs(math.sin(yaw))>.5:w,d=d,w
            rect=[x-w/2,z-d/2,x+w/2,z+d/2]
            rooms=[r for r in layout['inside'] if r[4]==y]
            if not any(room[0]<=rect[0] and room[1]<=rect[1] and rect[2]<=room[2] and rect[3]<=room[3] for room in rooms):problems.append(f'T{key} {name} outside room {rect}')
            for other,oy,orect in boxes:
                if oy==y and overlap(rect,orect):problems.append(f'T{key} {name} overlaps {other}')
            boxes.append((name,y,rect))
            for cx,cy,cz,sx,sy,sz in layout['colliders']:
                if cy+sy/2<=y+.01 or cy-sy/2>=y+2.6:continue
                if overlap(rect,[cx-sx/2,cz-sz/2,cx+sx/2,cz+sz/2]):problems.append(f'T{key} {name} intersects fixed collider at {[cx,cy,cz]}')
        for a in layout['stairs']:
            for name,y,rect in boxes:
                if overlap(a,rect):problems.append(f'T{key} {name} blocks stairwell')
        door=layout['door']
        for cx,cy,cz,sx,sy,sz in layout['colliders']:
            if cy+sy/2<=0 or cy-sy/2>=2.4:continue
            if abs(door[0]-cx)<sx/2 and abs(door[2]-cz)<sz/2:problems.append(f'T{key} blocked front door')
    for kind,spec in catalog['constructions'].items():
        for stage in {1 if level==1 else 2 if level<=3 else 3 for level in range(1,len(spec['levels'])+1)}:
            folder=ROOT/'props/fellowship'/f'{kind}_{stage}'
            if not folder.is_dir():problems.append(f'Missing {kind}_{stage}')
    for role in ['registrar','market_clerk']:
        folder=ROOT/'creatures'/('npc_'+role);rig=json.loads((folder/'rig.json').read_text())
        assert set(rig['parts'])=={'body','arm_l','arm_r','leg'}
        assert set(rig['limbs'])=={'arm_l','arm_r','leg_l','leg_r'}
        assert (folder/'portrait.png').read_bytes()[:8]==b'\x89PNG\r\n\x1a\n'
        parts={}
        for name in rig['parts']:
            points={};frames=set()
            for suffix in ['', '_glow']:
                v,size=read(folder/(name+suffix+'.vox'));nvox+=1
                assert v and not points.keys() & v.keys()
                points.update(v);frames.add(size)
            assert len(frames)==1
            origin=rig['parts'][name]['frame_min']
            parts[name]={tuple(p[k]+origin[k] for k in range(3)):c for p,c in points.items()}
        full=dict(parts['body'])
        for limb in rig['limbs'].values():
            for p,c in parts[limb['part']].items():full[tuple(round(p[k]+limb['pivot'][k]) for k in range(3))]=c
        lo,size=fit_frame(full)
        expected={tuple(p[k]-lo[k] for k in range(3)):c for p,c in full.items()}
        solid,frame=read(folder/'model.vox');glow,gframe=read(folder/'model_glow.vox')
        assert frame==gframe==size and solid|glow==expected,(role,'assembled NPC model differs')
        nvox+=2
    for path in (ROOT/'tools/fellowship_art').glob('*.py'):
        text=path.read_text()
        assert chr(0xB7) not in text and chr(0x2022) not in text,path
    print('Checked',nvox,'VOX files and',sum(len(l['slots']) for l in layouts.values()),'tier slot anchors')
    if problems:
        print('\n'.join(dict.fromkeys(problems)));raise SystemExit(1)
    print('PASS: frames, partitions, neutral tints, accumulated slots, free footprints, doors, stairs, stages and NPC rigs')

if __name__=='__main__':main()
