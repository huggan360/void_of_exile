#!/usr/bin/env python3
"""Run the town baker while retaining existing catalogue entries and unrelated mesh bytes."""
from common import *
import subprocess
import argparse


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',default='/home/hugo/Godot/godot_voxel_editor')
    args=parser.parse_args()
    folder=ROOT/'scenes/vesperis'
    old=json.loads((folder/'catalog.json').read_text())
    preserved={p:p.read_bytes() for p in folder.glob('*.res') if not p.name.startswith('fellowship_hall')}
    result=subprocess.run([args.godot,'--headless','--path',str(ROOT),'res://tools/bake_vesperis_houses.tscn',
                           '--log-file',str(PREVIEW/'bake_engine.log')],cwd=ROOT,capture_output=True,text=True)
    PREVIEW.mkdir(parents=True,exist_ok=True)
    (PREVIEW/'bake.log').write_text(result.stdout+result.stderr)
    new=json.loads((folder/'catalog.json').read_text())
    # The full-town baker adds resource UID churn even when a mesh is unchanged.
    # Retain exact prior bytes only for entries whose metadata it kept unchanged.
    for path,data in preserved.items():
        owner=next((k for k in old if any(path.name==Path(lod.get(field,'')).name for lod in old[k].get('lods',[]) for field in ['mesh','glow'])),None)
        if owner and new.get(owner)==old[owner]:path.write_bytes(data)
    missing={k:v for k,v in old.items() if k not in new}
    if missing:
        new.update(missing);dump(folder/'catalog.json',new)
    assert all(new.get(k)==v for k,v in old.items() if not k.startswith('fellowship_hall')), 'Existing catalogue entry changed'
    assert 'fellowship_hall_house' in new and 'fellowship_hall_roof' in new
    for name in ['fellowship_hall_house','fellowship_hall_roof']:
        for lod in new[name]['lods']:
            for field in ['mesh','glow']:
                if field in lod:assert (ROOT/lod[field].removeprefix('res://')).exists()
    if result.returncode:raise SystemExit(result.returncode)
    print('Hall baked; preserved',len(old),'catalogue entries and unrelated mesh bytes.')
    print('Engine log:',PREVIEW/'bake.log')

if __name__=='__main__':main()
