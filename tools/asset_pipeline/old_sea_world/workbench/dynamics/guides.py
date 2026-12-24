"""F4 guide curves from the skeleton of a detachable GLB accessory."""
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicHermiteSpline
from panel_skin import Bundle
from fabric import Fibre, length, unit
from publish import digest, point
import struct
import json


def armature(path):
    data=path.read_bytes()
    size=struct.unpack_from('<I',data,12)[0]
    obj=object.__new__(Bundle)
    obj.g=json.loads(data[20:20+size])
    obj.buf=bytearray(data[28+size:])
    if len(obj.g['skins'])!=1:raise ValueError('附件需要单独一副骨架')
    obj.skin=obj.g['skins'][0]
    obj.ibm=obj.array(obj.skin['inverseBindMatrices'])
    return obj


def bind_poses(accessory):
    return {accessory.g['nodes'][n]['name']:np.linalg.inv(accessory.ibm[i].reshape(4,4).T)
            for i,n in enumerate(accessory.skin['joints'])}


def subdivide(points, count):
    """Split in arc length, keeping each actual guide joint as a knot."""
    d=np.diff(points,axis=0)
    s=np.cumsum(np.r_[0,length(d)])
    u=unit(d)
    if min(np.diff(s))<.0001:raise ValueError('重复的引导点')
    derivative=unit(np.vstack((u[:1],u[1:]+u[:-1],u[-1:])))
    curve=CubicHermiteSpline(s,points,derivative)
    return curve(np.interp(np.arange((len(points)-1)*count+1)/count,np.arange(len(points)),s))


def attach(project, spec):
    path=project.relative(spec['path'])
    if path.name in (item['file'] for item in project.schedule['accessories']):
        raise ValueError('附件重名')
    src=armature(path)
    rest=bind_poses(src)
    roots=spec['roots']
    base={r['bone']:r['source'] for r in roots}
    if len(base)!=len(roots) or not set(base)<=set(rest) or not set(base.values())<=set(project.bones):
        raise ValueError('附件挂点缺失或重复')
    used=set(base)
    links=[]
    first=len(project.pattern.guides)
    spans=[]
    for chain in spec['curves']:
        name=chain['source']
        control=chain['joints']
        if not control or len(set(control))!=len(control) or not set(control)<=set(rest) or used.intersection(control):
            raise ValueError('引导骨缺失或重复')
        used.update(control)
        parent=project.actor.joint(name)
        to_fit=project.bones[name] @ project.actor.ibm[parent].reshape(4,4).T
        xf=[to_fit@rest[k] for k in control]
        xyz=[t[:3,3] for t in xf]
        if 'tip' in chain:
            end=point(to_fit, chain['tip'])
        elif len(xyz)>1:
            end=xyz[-1]+unit(xf[-1][:3,1])*length(xyz[-1]-xyz[-2])
        else:
            raise ValueError('单节需要真实末端坐标')
        xyz=np.vstack([*xyz,end])
        cuts=int(chain.get('subdivide',2))
        if cuts<1 or cuts>16:raise ValueError('引导线细分超出范围')
        # A previous skin can have a rigid bridge above the articulated
        # part. Extend it to the actual root in material coordinates.
        lead=np.asarray(chain.get('lead',[]),float).reshape(-1,3)
        anchor=chain.get('fixed_to',name)
        shape=subdivide(np.vstack([lead,xyz]),cuts)
        props=Fibre(**project.recipe['fibres'][chain['material']])
        ids=project.pattern.guide(shape,props,frame=project.frame(anchor),clamp=chain.get('clamped',True))
        spans.append((control[0],ids[::cuts],shape[::cuts]))
        for j,bone in enumerate(control):
            slot=len(project.pattern.skins)
            left=(j+len(lead))*cuts
            a,b=ids[left],ids[left+cuts]
            project.pattern.bind([a,b,b],(1.,0.,0.),axis=xyz[j+1]-xyz[j])
            links.append(dict(slot=slot,bone=bone,bind=xf[j][:3].tolist()))
    record=dict(file=path.name,sha256=digest(path),group=spec['group'],roots=roots,links=links)
    if spec.get('branches') or spec.get('transfer'):
        from tuft import grow
        data,fingerprint,counts=grow(project,src,spec.get('branches',[]),rest,links,first,
                                     len(project.pattern.guides),spans,spec.get('transfer',[]))
        project.compiled[path.name]=data
        record['source']=record['sha256']
        record['sha256']=fingerprint
        record['branches']=counts
    else:project.files.append(path)
    project.schedule['accessories'].append(record)
