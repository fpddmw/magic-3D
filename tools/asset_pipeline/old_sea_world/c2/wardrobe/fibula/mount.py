"""Dress a *copy* of the existing S3 actor. No new rig or motion library.

Geometry is authored at 781 in mm. Reuse the exact same F4 supports,
hair anchors and poses, including both sides of each rolled edge.
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys

import numpy as np
from scipy.spatial import cKDTree

from fibre import PANELS, unit, normals, CENTRE, fade, norm
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/"workbench/studio"))
from panel_skin import Bundle


def primitive(b,p,n,t,uv,details,j,w,material,tangent=None,colour=None):
    attrs=dict(POSITION=b.put(p,bounds=True),NORMAL=b.put(n),TEXCOORD_0=b.put(uv),
               TEXCOORD_1=b.put(details))
    if tangent is not None:attrs['TANGENT']=b.put(tangent)
    if colour is not None:attrs['COLOR_0']=b.put(colour)
    for i in range(j.shape[1]//4):
        s=slice(i*4,i*4+4)
        attrs['JOINTS_'+str(i)]=b.put(j[:,s],5123)
        attrs['WEIGHTS_'+str(i)]=b.put(w[:,s])
    return dict(attributes=attrs,indices=b.put(t.reshape(-1,1),5125),material=material)


def patch(b,key,replacement):
    rec=b.parts[key]
    b.g["meshes"][rec["mesh"]]["primitives"]=replacement
    rec['vertices']=sum(b.g['accessors'][a['attributes']['POSITION']]['count'] for a in replacement)


def skin(b,part,main):
    layer=next(l for l in b.m['extra']['wardrobe']['surfaces'] if l['key']==part)
    start=b.joint(layer["prefix"]+"0")
    # Sample the S3 surface *before* adding any new relief to it. Keep
    # the compact support of Sample.panel, including its free edges.
    x=main['base']
    exponent=2.
    if part=='fabric.G1':
        # The shell turns under the front of the clasp. Take up the
        # allowance along that seam, taper across the warp *and* down
        # the arm. No extra bone and no change of nearest set per pose.
        r=norm(x-CENTRE)
        u=main['grain'][:,0]
        seam=fade(u,.193,.02)
        fold=fade(r,68.,108.)*fade(r,173.,118.)*fade(u,.09,.175)*fade(u,.431,.297)
        x=x+np.array([-8.,12.,4.])*(fade(r,182.,21.)*seam)[:,None]
        x=x+np.array([-2.,0.,0.])*fold[:,None]
        exponent=(2.+1.08*fade(r,143.,76.)*seam+.40*fold)[:,None]
    d,j=cKDTree(layer['points']).query(x*.001,k=9)
    w=np.maximum(0.,1.-np.square(d[:,:8]/np.maximum(d[:,8:9],1.e-6)))**exponent
    return start+j[:,:8],w/w.sum(1,keepdims=True)


def surface(b,m,k,part,rest,j,w,material,basis):
    p=m['x']*.001@rest[:3,:3].T+rest[:3,3]
    n=unit(m['n']@np.linalg.inv(rest[:3,:3]))
    tangent=None
    if k=='H1':
        uv2=m['bias']
    elif k.startswith('Hem_'):
        uv2=np.tile([float(m['span'])*.001,0.],(len(n),1))
    else:
        tangent=np.load(basis/(k+'.npy'))
        # The artist's bitangent is in Blender's +V. V is down in glTF.
        # Keep the explicit basis sign for both sides of a skinned sheet.
        uv2=np.column_stack((tangent[:,3]*.5+.5,np.zeros(len(n))))
        tangent=np.c_[unit(tangent[:,:3]@rest[:3,:3].T),-tangent[:,3]]
    return primitive(b,p,n,m['t'],m['uv'],uv2,j,w,material,tangent)


def cloth(b,game,basis):
    pose=b.m['extra']['sample_05']['inverse']
    hip=np.linalg.inv(np.vstack((b.m['extra']['fit_pose'],[0,0,0,1])))
    shoulder=np.array(pose["LeftShoulder"])
    for k in PANELS:
        part='fabric.'+k
        mat=b.prim(part)['material']
        main=np.load(game/(k+'.npz'))
        j,w=skin(b,part,main)
        sheet=surface(b,main,k,part,hip,j,w,mat,basis)
        hem=np.load(game/('Hem_'+k+'.npz'))
        link=hem['idx']
        lip=surface(b,hem,'Hem_'+k,part,hip,j[link],w[link],mat,basis)
        patch(b,part,[sheet,lip])
    part='attached.H1'
    pin=[]
    for k in ('H1','Medallion'):
        data=np.load(game/(k+'.npz'))
        j=np.zeros((len(data['x']),4),'i')
        w=np.zeros(j.shape)
        j[:,0]=b.joint('LeftShoulder')
        w[:,0]=1.
        pin.append(surface(b,data,k,part,shoulder,j,w,b.prim(part)['material'],basis))
    patch(b,part,pin)


def along(p,t,uv,n):
    """Longitudinal axis, sharing a physical direction at the UV seam."""
    a,b,c=t.T
    d,e=uv[b]-uv[a],uv[c]-uv[a]
    delta=d[:,0]*e[:,1]-e[:,0]*d[:,1]
    mask=np.abs(delta)>1.e-8
    vec=(p[c]-p[a])*d[:,:1]-(p[b]-p[a])*e[:,:1]
    vec=unit(vec[mask]/delta[mask,None])
    total=np.zeros_like(n)
    np.add.at(total,t[mask].ravel(),np.repeat(vec,3,axis=0))
    a,b=np.where(uv[:,0]<1.e-6)[0],np.where(uv[:,0]>.999999)[0]
    total[a]=total[b]=total[a]+total[b]
    axis=unit(total-n*np.sum(total*n,axis=1,keepdims=True))
    return np.c_[axis,np.ones(len(p))]


def curls(path,game):
    raw=path.read_bytes()
    count=struct.unpack_from('<I',raw,12)[0]
    b=Bundle.__new__(Bundle)
    b.g=json.loads(raw[20:20+count])
    b.buf=bytearray(raw[28+count:])
    b.skin=b.g['skins'][0]
    remap=np.array([b.joint(n) for n in json.loads((game/'locks.json').read_text())['bones']])
    nodes=b.g['nodes']
    meshes=b.g['meshes']
    top=nodes[b.g['scenes'][0]['nodes'][0]]
    index={n['name']:n['mesh'] for n in nodes if 'mesh' in n}
    for file in sorted(game.glob('Lock_*.npz')):
        name='Flow_'+file.stem[5:]
        d=np.load(file)
        p=d['rest']*.001
        q=along(p,d['t'],d['uv'],d['n'])
        bias=np.c_[d['shade'],d['strand']]
        colour=(.086+.319*d['shade'][:,None])*[1.,.95,.88]
        layer=primitive(b,p,d['n'],d['t'],d['uv'],bias,remap[d['joints']],d['w'],0,q,colour)
        if name not in index:
            top['children'].append(len(nodes))
            nodes.append(dict(mesh=len(meshes),name=name,skin=0))
            meshes.append(dict(name=name,primitives=[layer]))
        else:
            meshes[index[name]]['primitives']=[layer]
    for file in sorted(game.glob('Along_*.npz')):
        name='Flow_'+file.stem[6:]
        d=np.load(file)
        row=meshes[index[name]]['primitives'][0]
        a=row['attributes']
        p=b.array(a['POSITION'])
        distance,j=cKDTree(d['base']).query(p*1.e3)
        if distance.max()>.001:raise ValueError(name+' 原发束已变')
        delta=d['delta'][j]*.001
        tri=b.array(row['indices']).reshape(-1,3)
        n=b.array(a['NORMAL'])
        n0=normals(p,tri)
        n1=normals(p+delta,tri)
        a['NORMAL']=b.put(unit(n+n1-n0))
        a['POSITION']=b.put(p+delta,bounds=True)
    b.buf.extend(bytes(-len(b.buf)%4))
    b.g['buffers'][0]['byteLength']=len(b.buf)
    js=json.dumps(b.g,ensure_ascii=False,separators=(',',':')).encode()
    js+=b' '*(-len(js)%4)
    return (struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(b.buf),len(js),b'JSON')+
            js+struct.pack('<I4s',len(b.buf),b'BIN\0')+b.buf)


def fit(model,game,basis,dest):
    if dest.exists():raise ValueError('另存为新试穿版本')
    b=Bundle(model)
    if basis.name!=game.name:
        # Changing a curl does not change the bake. Demand an exact match
        # of positions, chart, normals and triangle order for every island.
        for k in PANELS+('Medallion',):
            parent=np.load(game.parent/basis.name/(k+'.npz'))
            sheet=np.load(game/(k+'.npz'))
            if any(not np.array_equal(parent[a],sheet[a]) for a in ('x','n','t','uv')):
                raise ValueError(k+' · 游戏面有变化，需重取切线与图集')
    hair=curls(model/'locks.glb',game)
    cloth(b,game,basis)
    b.m['title']='女法师 · 左肩与开袖'
    b.m['extra']['fibula']=dict(parent=b.m['sha256'],game=game.name,chart=basis.name,
                               locks=hashlib.sha256(hair).hexdigest())
    b.save(dest)
    (dest/'locks.glb').write_bytes(hair)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    for arg in ('model','game','basis','dest'):parser.add_argument(arg,type=Path)
    fit(**vars(parser.parse_args()))

