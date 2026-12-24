"""Derive loose guide branches from longitudinal UV islands in a GLB.

The branch starts at an existing material point. Its parent takes the load.
Rig names and lengths are read from the attachment spec. No new display
geometry, motion tracks or pose corrections are authored here.
"""
import hashlib
import json
import struct
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from fabric import Fibre, length
from publish import append_controls, point


def binary(src):
    src.skin['inverseBindMatrices']=src.put(src.ibm)
    src.buf.extend(bytes(-len(src.buf)%4))
    src.g['buffers'][0]['byteLength']=len(src.buf)
    js=json.dumps(src.g,separators=(',',':'),ensure_ascii=False).encode()
    js+=b' '*(-len(js)%4)
    return (struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(src.buf),len(js),b'JSON')+
            js+struct.pack('<I4s',len(src.buf),b'BIN\0')+src.buf)


def runs(surface,x,axis,src):
    t=src.array(surface['indices']).reshape(-1,3)
    uv=src.array(surface['attributes']['TEXCOORD_0'])[:,axis]
    e=t[:,[0,1,1,2,2,0]].reshape(-1,2)
    m=coo_matrix((np.ones(len(e)),e.T),shape=(len(x),)*2)
    count,labels=connected_components(m,directed=False)
    for i in range(count):
        which=np.flatnonzero(labels==i)
        s,ids=np.unique(uv[which],return_inverse=True)
        if len(s)<3 or len(s)==len(which):
            raise ValueError('需要沿长度方向可恢复的截面环')
        centre=np.zeros((len(s),3))
        np.add.at(centre,ids,x[which])
        centre/=np.bincount(ids)[:,None]
        dist=np.cumsum(np.r_[0,length(np.diff(centre,axis=0))])
        yield i,which,centre,dist,ids


def transfer(project,src,rest,links,spans,entry,prefix):
    """Replace one rigid influence by a smooth field of physical guides.

    Only its original weight is redistributed. The rest of the original
    skin and the bind geometry are preserved. A single field covers shared
    seams, highlights and loosely layered strips in the same accessory.
    """
    carrier=entry['anchor']
    original=src.joint(carrier)
    source=entry['source']
    move=project.bones[source]@project.actor.ibm[project.actor.joint(source)].reshape(4,4).T
    bind=move@rest[carrier]
    select=set(entry['guides'])
    active=[row for row in spans if row[0] in select]
    if not active or len(active)!=len(select):
        raise ValueError('换接弧段缺少引导线')
    radius=float(entry['radius'])
    if radius<=0:raise ValueError('附着范围应为正数')
    support=[]
    for _,ids,line in active:
        for j,p in enumerate(line[:-1]):
            k=int(ids[j])
            support.append(p)
            dst=len(project.pattern.skins)
            project.pattern.bind([k,int(ids[j+1]),k],(1.,0.,0.),axis=line[j+1]-p)
            links.append(dict(slot=dst,bone=prefix+str(len(support)-1),bind=bind[:3].tolist()))
    if any(prefix+str(i) in src.m['bones'] for i in range(len(support))):
        raise ValueError('换接辅助骨重名')
    base=append_controls(src,prefix,carrier,len(support))
    lookup=cKDTree(support)
    changed=0
    for mesh in src.g['meshes']:
        for primitive in mesh['primitives']:
            attrs=primitive['attributes']
            if 'JOINTS_0' not in attrs:continue
            joint=src.array(attrs['JOINTS_0']).astype(int)
            mass=src.array(attrs['WEIGHTS_0'])
            used=joint==original
            influence=np.sum(mass*used,axis=1)
            indices=np.flatnonzero(influence>0)
            if not len(indices):continue
            if 'JOINTS_1' in attrs:raise ValueError('换接面每点最多四个原权重')
            x=point(move,src.array(attrs['POSITION'])[indices])
            d,i=lookup.query(x,k=list(range(1,min(5,len(support))+1)))
            # Fade to zero at the first omitted neighbour. A hard k-NN
            # truncation produces steps across a highlight when guides
            # slide in opposite directions.
            c=d*d
            w=np.exp(-(c-c.min(1,keepdims=True))/radius**2)
            count=np.sum((mass[indices]>0)&~used[indices],axis=1)
            if c.shape[1]>1:
                last=np.minimum(c.shape[1]-1,4-count)
                edge=c[np.arange(len(last)),last,None]
                gap=edge-c[:,0,None]
                smooth=np.clip((edge-c)/np.maximum(gap,1.e-8),0,1)
                w*=np.where(gap>1.e-8,smooth,1.)
            if c.shape[1]>4:
                w=w[:,:4]; i=i[:,:4]
            # Retain all non-carrier influences. Re-normalize only the
            # replacement when fewer than four slots are available.
            w[np.arange(w.shape[1])[None,:]>=4-count[:,None]]=0.
            w*=influence[indices,None]/w.sum(1,keepdims=True)
            weights=np.column_stack((mass[indices]*(~used[indices]),w))
            bones=np.column_stack((joint[indices],base+i))
            take=np.argsort(-weights,axis=1,kind='stable')[:,:4]
            mass[indices]=np.take_along_axis(weights,take,axis=1)
            joint[indices]=np.take_along_axis(bones,take,axis=1)
            attrs['JOINTS_0']=src.put(joint,5123)
            attrs['WEIGHTS_0']=src.put(mass)
            changed+=len(indices)
    if not changed:raise ValueError('换接的旧权重为空')


def grow(project,src,requests,rest,links,first,end,spans=(),transfers=()):
    meshes={n['name']:src.g['meshes'][n['mesh']] for n in src.g['nodes'] if 'mesh' in n}
    if end<=first:raise ValueError('分绺需要原引导线')
    cloth=project.pattern
    support=np.array([cloth.points[item[1]][:3] for item in cloth.guides[first:end]])
    guide=cKDTree(support)
    src.m=dict(bones=list(rest))
    for i,request in enumerate(transfers):
        transfer(project,src,rest,links,spans,request,'Anchor_%d_'%i)
    groups={}
    footprints=[]
    for r in requests:
        obj=meshes[r['mesh']]
        sub=int(r.get('surface',0))
        surface=obj['primitives'][sub]
        attrs=surface['attributes']
        if 'JOINTS_1' in attrs:raise ValueError('分绺输入上限为四权重')
        root=r['anchor']
        spec=r['source']
        slot=project.actor.joint(spec)
        move=project.bones[spec]@project.actor.ibm[slot].reshape(4,4).T
        bind=move@rest[root]
        x=point(move,src.array(attrs['POSITION']))
        if (r['mesh'],sub) not in groups:
            groups[r['mesh'],sub]=(attrs,src.array(attrs['JOINTS_0']).astype(int),
                                    src.array(attrs['WEIGHTS_0']),set())
        _,j,w,used=groups[r['mesh'],sub]
        mat=Fibre(**project.recipe['fibres'][r['material']])
        selected=set(r.get('islands',[]))
        active=[]
        for cid,which,line,arc,at in runs(surface,x,int(r.get('axis',1)),src):
            if selected and cid not in selected:continue
            if cid in used:raise ValueError('同一绺重复绑定')
            used.add(cid)
            active.append(cid)
            distance=min(arc[-1]*r['fraction'],r['length'])
            offset=arc[-1]-distance
            n=max(2,int(np.ceil(distance/r['spacing'])))
            knots=np.linspace(offset,arc[-1],n+1)
            shape=np.array([np.interp(knots,arc,v) for v in line.T]).T
            if 'root' in r:
                # Independent rooted strands have their own true endpoint.
                # They must never jump sideways to another nearby curve.
                if offset>1.e-5:raise ValueError('独立绺线需要完整长度')
                join=False
                dist=0.
                ids=cloth.guide(shape,mat,frame=project.frame(r['root']))
            else:
                dist,k=guide.query(shape[0])
                if dist>r['join']:raise ValueError(f'分支离母线过远 {r["mesh"]} {cid}: {dist:.4f} m')
                # Weld by an actual short connector, keeping its rest curvature.
                join=np.linalg.norm(shape[0]-support[k])>r['spacing']*.32
                if join:shape=np.vstack([support[k],shape])
                else:shape[0]=support[k]
                ids=cloth.guide(shape,mat,frame=project.frame(spec),clamp=False,branch=int(first+k))
            warm=max(.0001,r.get('blend',.025))
            along=(arc[at]-offset)/distance*n
            z=np.clip(along,0,n)
            seg=np.minimum(z.astype(int),n-1)
            t=z-seg
            prefix='Guide_%d_'%len(footprints)
            if any(prefix+str(i) in rest for i in range(n+1)):
                raise ValueError('辅助骨重名')
            start=append_controls(src,prefix,root,n+1)
            for i in range(n+1):
                output=len(cloth.skins)
                knot=i+int(join)
                p=int(ids[knot])
                if i<n:
                    q=int(ids[knot+1])
                    cloth.bind([p,q,q],(1,0,0),axis=shape[knot+1]-shape[knot])
                else:cloth.bind(p,(1,0,0))
                links.append(dict(slot=output,bone=prefix+str(i),bind=bind[:3].tolist()))
            # Preserve the root's original influences. The fade is distance
            # *along the strand in the bind asset*, independent of time.
            a=np.clip((arc[at]-offset)/warm,0,1)
            a=a*a*(3-2*a)
            if 'root' in r:a[:]=1.
            mass=np.column_stack([w[which]*(1-a)[:,None],(1-t)*a,t*a])
            bones=np.column_stack([j[which],seg+start,seg+start+1])
            order=np.argsort(-mass,axis=1,kind='stable')[:,:4]
            j[which]=np.take_along_axis(bones,order,axis=1)
            mass=np.take_along_axis(mass,order,axis=1)
            w[which]=mass/mass.sum(1)[:,None]
            footprints.append(dict(mesh=r['mesh'],island=cid,first=start,length=float(distance),
                                   join=float(dist),segments=len(ids)-1))
        if selected and selected!=set(active):raise ValueError('选中的绺不存在')
    for attrs,j,w,_ in groups.values():
        attrs['JOINTS_0']=src.put(j,5123)
        attrs['WEIGHTS_0']=src.put(w)
    data=binary(src)
    return data,hashlib.sha256(data).hexdigest(),footprints
