"""Recover ring indices of the archived locks from the original 33b sculpt."""
import bpy
import json
from pathlib import Path
import sys
import numpy as np
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent/'fibula'))
from take import source, history
from comb import tubes
from studio import multires as mr


def collect(root,output):
    rig = source(root/'stride')
    carrier = rig.scene.objects['OldSea_Locks']
    base = root/'stride/edits/20-sweep/edit.blend'
    rings = {'source':history.checksum(base),'sections':{}}
    for ob in sorted(carrier.children,key=lambda a:a.name):
        if ob.type!='MESH' or not ob.name.startswith('Flow_') or ob.name=='Flow_Cap':
            continue
        tag = ob.name[5:]
        high = bpy.data.objects[ob['source_lock']]
        data = np.load(root/f'fibula/rings/{tag}.npz')['original']
        x = mr.points(high.data)[:,[0,2,1]]*[1000.,1000.,-1000.]
        if x.shape!=data.shape or np.max(np.abs(data-x))>.003:
            raise ValueError('源发型有变 '+tag)
        info = tubes(high,high)
        brief = [[r['begin'],r['rings'],r['sides']] for r in info]
        rings['sections'][tag] = brief
        print(tag,len(brief),brief[:2])
    rig.guard()
    output.mkdir(exist_ok=True,parents=True)
    (output/'sections.json').write_text(json.dumps(rings,ensure_ascii=False)+'\n')


if __name__=='__main__':
    collect(*[Path(p).resolve() for p in sys.argv[sys.argv.index('--')+1:]])
