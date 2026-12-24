"""P08 motion publication. Retain the control take and the deformation channels as separate assets."""
import sys,hashlib,json,shutil
from pathlib import Path
from panel_skin import Bundle


def release(b,bank,out):
    path=bank/'Paving.glb'
    profile=json.loads((bank/'path.json').read_text())
    joints=[]
    nodes=b.g['nodes']
    parents={j:i for i,n in enumerate(nodes) for j in n.get('children',[])}
    for i,j in enumerate(b.skin['joints']):
        n=nodes[j]
        joints.append(dict(bone=n['name'],parent=nodes[parents[j]]['name'] if j in parents else None,
            inverse_bind=b.ibm[i].tolist(),role='cloth' if n['name'].startswith('Fabric') else
            'prop' if n['name']=='StaffSocket' else 'body'))
    b.m['extra']['dress_rig']=dict(path=profile,stone=hashlib.sha256(path.read_bytes()).hexdigest())
    b.save(out)
    shutil.copyfile(path,out/'Paving.glb')
    (out/'skeleton.json').write_text(json.dumps(dict(space='glTF metres, column-major',joints=joints,
        actions=b.m['clips'],deformation=b.m['correctives'],attachments=b.m['prop']),ensure_ascii=False,indent=1))


if __name__=='__main__':
    src,bank,out=map(Path,sys.argv[1:])
    release(Bundle(src),bank,out)
