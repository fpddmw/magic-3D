"""Mount a single master through the socket bind inverse. Never key the prop separately."""
import json,struct,hashlib,sys
from pathlib import Path
import numpy as np
from panel_skin import Bundle


def unit(v):
    return v/np.linalg.norm(v)


def mount(b,file,pivots,slot,key):
    raw=file.read_bytes()
    src=Bundle.__new__(Bundle)
    n=struct.unpack_from('<I',raw,12)[0]
    src.g=json.loads(raw[20:20+n])
    src.buf=raw[28+n:]
    joint=b.joint(slot)
    dst=[]
    sizes=[]
    for p in src.g['meshes'][0]['primitives']:
        attr=p['attributes']
        pos=src.array(attr['POSITION'])
        normal=src.array(attr['NORMAL'])
        uv=src.array(attr['TEXCOORD_0'])
        ix=src.array(p['indices']).astype(np.int32)
        count=len(pivots)*len(pos)
        sizes.append(count)
        mat=src.g['materials'][p['material']]
        a=dict(POSITION=b.put(np.vstack([pos@rot.T+origin for rot,origin in pivots]),bounds=True),
               NORMAL=b.put(np.vstack([normal@rot.T for rot,origin in pivots])),
               TEXCOORD_0=b.put(np.tile(uv,(len(pivots),1))),
               JOINTS_0=b.put([[joint,0,0,0]]*count,5123),WEIGHTS_0=b.put([[1,0,0,0]]*count))
        idx=b.put(np.vstack([ix+i*len(pos) for i in range(len(pivots))]),5125)
        mat['name']=file.stem+'_'+mat['name']
        dst.append(dict(attributes=a,material=len(b.g['materials']),indices=idx))
        b.g['materials'].append(mat)
    if key=='rod':
        m=b.parts['rod']
        b.g['meshes'][m['mesh']]['primitives']=dst
    else:
        j=len(b.g['nodes'])
        label='Mount_'+file.stem
        mid=len(b.g['meshes'])
        b.g['meshes'].append(dict(name=label,primitives=dst))
        b.g['nodes'].append(dict(mesh=mid,name=label,skin=0))
        b.g['nodes'][b.g['scenes'][0]['nodes'][0]]['children'].append(j)
        m=dict(key=key,node=j,mesh=mid)
        b.m['parts'][label]=m
    m.update(vertices=sum(sizes),source=file.name,source_sha256=hashlib.sha256(raw).hexdigest())


def fit_staff(b,bank):
    p=b.m['prop']
    start=np.array(p['base'])
    axis=unit(np.array(p['top'])-start)
    right=unit(np.cross(axis,[0,0,-1]))
    forward=np.cross(right,axis)
    socket=np.linalg.inv(b.ibm[b.joint('StaffSocket')].reshape(4,4).T)
    rot=socket[:3,:3]@np.column_stack((right,axis,forward))
    mount(b,bank/'Staff.glb',[(rot,socket[:3,3]+socket[:3,:3]@start)],'StaffSocket','rod')
    p.update(name="月桂 · 海蓝石   ⌀21.369",top=(start+axis*1.606).tolist(),grip_height_m=float(-start@axis))


def equip(b,bank):
    fit_staff(b,bank)
    br=b.array(b.prim('attached.G02_左肩针扣')['attributes']['POSITION'])
    z=unit(np.array([.26746,.26631,.92603]))
    x=unit(np.cross([0,1,0],z))
    pos=br.mean(0)+z*.0103
    mount(b,bank/'Fibula.glb',[(np.column_stack((x,np.cross(z,x),z)),pos)],'LeftShoulder','attached.Laurel')
    studs=[]
    for side in [-1,1]:
        angle=side*.74
        r=np.array([[np.cos(angle),0,np.sin(angle)],[0,1,0],[-np.sin(angle),0,np.cos(angle)]])
        studs.append((r,np.array([side*.0725,1.522,.025])))
    mount(b,bank/'Pendant.glb',studs,'Head','attached.Pearls')
    b.m['title']='旧海之下 · 女法师    /    月桂杖'


if __name__=='__main__':
    src,bank,out=map(Path,sys.argv[1:])
    b=Bundle(src)
    equip(b,bank)
    b.save(out)
