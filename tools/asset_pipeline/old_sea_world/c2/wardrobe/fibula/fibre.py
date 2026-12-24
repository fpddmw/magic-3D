"""Surface operations for the 05 shoulder. All working lengths in mm, y up."""
from pathlib import Path

import numpy as np
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree

PANELS = ('E1','F1','F2','G1','G2')
CENTRE = np.array([150.4, 1343.52, 32.75])
AXIS = np.array([.13511632, .44729008, .88412395])


def unit(x):
    return x/np.maximum(np.linalg.norm(x, axis=-1, keepdims=True), 1e-12)


def norm(x):
    return np.linalg.norm(x, axis=-1)


def fade(x, start=0., end=1.):
    a = np.clip((x-start)/(end-start), 0., 1.)
    return a*a*(3.-2.*a)


def bell(d, r):
    return np.exp(-np.square(d/r))


def frame(face_normal):
    east = unit(np.cross([0.,1.,0.],face_normal))
    north = unit(np.cross(face_normal,east))
    return np.stack([east,north,face_normal])


def normals(x,t):
    a,b,c=t.T
    n=np.cross(x[b]-x[a],x[c]-x[a])
    return unit(np.column_stack([np.bincount(t.ravel(),v.repeat(3),minlength=len(x)) for v in n.T]))


def edge_map(t):
    q=np.stack([t,np.roll(t,-1,axis=1)],axis=-1).reshape(-1,2)
    e,first,rev,count=np.unique(np.sort(q,axis=1),axis=0,return_inverse=True,return_counts=True,
                                return_index=True)
    if count.max()>2:raise ValueError("纸样分支错误")
    return e,q[first[count==1]],rev.reshape(-1,3),count


def boundary(t):
    e,r,i,n=edge_map(t)
    links=dict(r.tolist())
    ring=[min(links)]
    for _ in range(len(r)-1):
        ring.append(links.pop(ring[-1]))
    assert links[ring[-1]]==ring[0]
    return np.array(ring)


def corners(u, ring):
    return np.array([ring[norm(u[ring]-p).argmin()] for p in [[0,0],[1,0],[1,1],[0,1]]])


def strips(uv,ring):
    ends=corners(uv,ring)
    paths=[]
    for a,b in zip(ends,np.roll(ends,-1)):
        path=np.roll(ring,-np.argmax(ring==a))
        if next(i for i in path[1:] if i in ends)!=b:
            path=np.r_[path[0],path[:0:-1]]
        paths.append(path[:np.argmax(path==b)+1])
    return paths


def refine(a,t,levels):
    """Loop limit approximation. Carry flat cloth coordinates on the same stencil."""
    f=np.concatenate([a['x'],a['flat'],a['grain']],axis=1).astype(float)
    for _ in range(levels):
        e,r,rev,count=edge_map(t)
        i,j=e.T
        edges=(f[i]+f[j])*.375
        outer=(count==1)
        np.add.at(edges,rev.ravel(),f[np.roll(t,1,axis=1).ravel()]*.125)
        edges[outer]=(f[i[outer]]+f[j[outer]])*.5
        w=np.bincount(e.ravel(),minlength=len(f)).astype(float)
        beta=(.625-(.375+.25*np.cos(2*np.pi/w))**2)/w
        s=f*(1.-w*beta)[:,None]
        np.add.at(s,i,f[j]*beta[i,None])
        np.add.at(s,j,f[i]*beta[j,None])
        u,v=r.T
        s[u]=.75*f[u]
        s[u]+=.125*f[v]
        s[v]+=.125*f[u]
        q=corners(f[:,5:7],u)
        s[q]=.81*f[q]+.19*s[q]
        m=rev+len(f)
        f=np.vstack([s,edges])
        t=np.vstack([np.stack([t,m,np.roll(m,1,axis=1)],axis=2).reshape(-1,3),m])
    return f[:,:3].copy(),t,f[:,3:5].copy(),f[:,5:].copy()


def resample(p, step):
    d=np.r_[0.,np.cumsum(norm(np.diff(p,axis=0)))]
    t=np.linspace(0,d[-1],max(4,round(d[-1]/step)+1))
    return CubicSpline(d,p,bc_type='natural')(t)


def field(p, guide, radius=np.inf):
    """Closest distance and arc length on an ordered, sampled stroke."""
    dd,j=cKDTree(guide).query(p,distance_upper_bound=radius)
    ok=dd<radius
    j=j[ok]
    q=p[ok]
    a=np.maximum(j-1,0)
    b=np.minimum(j+1,len(guide)-1)
    d=guide[b]-guide[a]
    from_origin=q-guide[j]
    v=np.clip(np.sum(d*from_origin,axis=1)/np.maximum(1.e-10,np.sum(d*d,axis=1))*(b-a),a-j,b-j)
    near=guide[j]+(v/(b-a))[:,None]*d
    side=np.sum((q-near)*unit(d)[:,[1,0]]*[1.,-1.],axis=1)
    return ok,norm(q-near),side,(j+v)/(len(guide)-1)


def channels(p,u,ring):
    paths=strips(u,ring)
    result=[]
    for path in paths:
        a=p[path]
        guide=resample(a,.32)
        ok,dist,_,at=field(p,guide,62.)
        c=np.zeros((len(p),2))
        c[:,0]=63.
        c[ok,0]=dist
        c[ok,1]=at*np.sum(norm(np.diff(a,axis=0)))
        result.append(c)
    return np.stack(result,axis=1)


def body(p,t,**options):
    return dict(x=p.astype('f'),t=t.astype('i'),**options)


def archive(directory, name, **data):
    directory=Path(directory)
    directory.mkdir(exist_ok=True,parents=True)
    path=directory/(name+'.npz')
    if path.exists():raise FileExistsError(path)
    np.savez(path,**{k:(v.astype('f') if getattr(v,'dtype',0)==np.float64 else v)
                     for k,v in data.items()})


def cloud(x,t,length):
    """Heat stencil on one piece only. Never share a sample across an open cut."""
    from scipy.sparse import csr_matrix
    a=t.ravel()
    b=np.roll(t,-1,axis=1).ravel()
    h=np.maximum(.2,np.median(norm(x[a]-x[b])))
    mat=csr_matrix((np.ones(len(a)),(a,b)),shape=(len(x),)*2)
    mat+=mat.T
    row=1./np.asarray(mat.sum(1)).ravel()
    mat=mat.multiply(row[:,None]).tocsr()
    count=int(np.ceil((length/h)**2))
    def apply(values):
        for _ in range(count):values=mat@values
        return values
    return apply

