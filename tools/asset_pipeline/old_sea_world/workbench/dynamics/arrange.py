"""Static F3 assembly of already draped, oriented sheets.

After independent decimation a fold can land on the wrong side of its
neighbour. Restore local separation in the fitting pose, including projected
edge crossings. The stack never goes into the simulation packet. It cannot
make panels follow one another, occupy a corridor, or retain their order.
"""
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from trimesh.triangles import closest_point

from fabric import topology, length, unit


def dot(a,b):
    return np.sum(a*b,axis=-1)


def normals(x,t):
    a,b,c=x[t].transpose(1,0,2)
    z=np.cross(b-a,c-a)
    w=np.zeros_like(x)
    for ids in t.T:np.add.at(w,ids,z)
    return unit(w),unit(z)


def register(x, t, render, faces, amount):
    """Recover the sculpted normal offset without moving a cut along its lip."""
    if not 0 <= amount <= 1:raise ValueError('贴合量应在 0–1')
    n,_=normals(x,t)
    tri=render[faces]
    _,ix=cKDTree(tri.mean(1)).query(x,k=min(len(tri),12))
    ix=ix.reshape(len(x),-1)
    delta=closest_point(tri[ix.ravel()],np.repeat(x,ix.shape[1],0)).reshape(ix.shape+(3,))-x[:,None]
    v=delta[np.arange(len(x)),length(delta).argmin(1)]
    return x+(amount*dot(v,n))[:,None]*n


class Stack:
    def __init__(self,sheets,keys,thickness,relief,*,room=.001,loft=.2,limit=.012,smoothing=.3,obstacles=()):
        if len(set(keys))!=len(keys) or not (0<=loft<=1 and limit>0 and room>=0 and 0<=smoothing<=1):
            raise ValueError('检查叠穿次序、初始允许调整量和接触间隙')
        self.keys=keys
        self.indices={}
        self.faces={}
        self.edges={}
        self.width=[]
        self.points=[]
        self.offset={}
        count=0
        for key in keys:
            sheet=sheets[key]
            self.indices[key]=np.arange(count,count+len(sheet.xyz))
            self.faces[key]=sheet.triangles+count
            self.edges[key]=topology(sheet.triangles)[0]+count
            self.width.append(.5*(thickness[key]+room)+loft*relief[key])
            self.points.append(sheet.xyz)
            count+=len(sheet.xyz)
        self.band=np.concatenate(self.width)
        self.x=np.concatenate(self.points)
        self.rest=self.x.copy()
        self.limit=limit
        self.obstacles=obstacles
        self.smoothing=smoothing
        edge=np.concatenate(list(self.edges.values()))
        a,b=np.vstack((edge,edge[:,::-1])).T
        self.avg=coo_matrix((1./np.bincount(a)[a],(a,b)),shape=(count,count)).tocsr()
        self.reach=self.limit*2+2*self.band.max()

    def _points(self,key,other,side):
        ids=self.indices[key]
        f=self.faces[other]
        ix=self.tri[other].sparse_distance_matrix(
            self.pos[key],self.reach+self.radius[other],output_type='ndarray')
        if not len(ix):return
        tri=f[ix['i']]
        pt=ids[ix['j']]
        a,b,c=self.x[tri].transpose(1,0,2)
        norm=self.fn[other][ix['i']]
        d=self.x[pt]-a
        z=dot(norm,d)*side
        keep=(abs(z)<self.reach)&(dot(norm,self.vn[pt])>-.05)
        g=np.where(keep)[0]
        a,b,c,n,d=a[g],b[g],c[g],norm[g],d[g]
        scale=np.maximum(1.e-16,dot(np.cross(b-a,c-a),n))
        u=dot(np.cross(d,c-a),n)/scale
        v=dot(np.cross(b-a,d),n)/scale
        w=np.column_stack([1-u-v,u,v])
        # Interior samples have a unique side. Near the perimeter a second
        # test below uses the actual crossing of the projected boundary.
        j=np.where(w.min(1)>=-1.e-7)[0]
        if not len(j):return
        g=g[j]
        w=w[j]
        i=pt[g]
        t=tri[g]
        near=1 if side>0 else 0
        target=self.band[i,near]+dot(self.band[t,1-near],w)
        self.push(np.column_stack([i,t]),np.column_stack([np.ones(len(i)),-w])*side,
                  n[j],target)

    def _edges(self,lower,upper):
        links=self.edges[lower]
        other=self.edges[upper]
        ix=self.segment[lower].sparse_distance_matrix(
            self.segment[upper],self.pad[lower]+self.pad[upper]+self.reach,output_type='ndarray')
        if not len(ix):return
        ids=np.column_stack((links[ix['i']],other[ix['j']]))
        a,b,c,d=self.x[ids].transpose(1,0,2)
        u,v=b-a,d-c
        n=self.vn[ids].mean(1)
        det=dot(n,np.cross(u,v))
        keep=(abs(det)>1.e-10)&(dot(n,n)>.3)
        safe=np.where(keep,det,1.)
        s=dot(np.cross(c-a,v),n)/safe
        t=dot(np.cross(c-a,u),n)/safe
        keep&=(s>=0)&(t>=0)&(s<=1)&(t<=1)
        i=np.where(keep)[0]
        if not len(i):return
        s,t=s[i],t[i]
        row=ids[i]
        w=np.column_stack([s-1,-s,1-t,t])
        n=unit(n[i])
        diff=(self.x[row]*w[:,:,None]).sum(1)
        keep=length(diff)<self.reach
        if not keep.any():return
        target=dot(self.band[row[:,2:],1],w[:,2:])-dot(self.band[row[:,:2],0],w[:,:2])
        self.push(row[keep],w[keep],n[keep],target[keep])

    def push(self,ids,weights,n,target):
        gap=target-dot((self.x[ids]*weights[:,:,None]).sum(1),n)
        mask=(gap>-.001)&(gap<self.reach)
        if not mask.any():return
        self.rows.append((ids[mask],weights[mask],n[mask],gap[mask]))

    def _solid(self, ends, radius):
        # Both sides of a hanging sheet may touch a solid. The radial
        # direction always points out of the solid, independent of winding.
        a,b=np.asarray(ends,float)
        r,s=np.broadcast_to(radius,(2,))
        u=b-a
        z=self.x-a
        t=np.clip((z@u+(s-r)*r)/max(dot(u,u)-(s-r)**2,1.e-12),0,1)
        d=z-t[:,None]*u
        near=r+t*(s-r)
        n=unit(d)
        goal=near+self.band[np.arange(len(n)),(dot(n,self.vn)>0).astype(int)]
        ids=np.flatnonzero(length(d)<goal+.001)
        if not len(ids):return
        ix=np.repeat(ids[:,None],4,axis=1)
        self.push(ix,np.tile([1.,0.,0.,0.],(len(ix),1)),n[ids],
                  goal[ids]+dot(n[ids],a+t[ids,None]*u))

    def relax(self):
        self.rows=[]
        self.pos={};self.tri={};self.segment={}
        self.fn={};self.pad={};self.radius={}
        self.vn=np.zeros_like(self.x)
        bounds={}
        for key in self.keys:
            i=self.indices[key]
            x=self.x[i]
            t=self.x[self.faces[key]]
            self.pos[key]=cKDTree(x)
            self.tri[key]=cKDTree(t.mean(1))
            self.radius[key]=length(t-t.mean(1)[:,None]).max()
            e=self.x[self.edges[key]]
            self.segment[key]=cKDTree(e.mean(1))
            self.pad[key]=length(e[:,1]-e[:,0]).max()*.5
            self.vn[i],self.fn[key]=normals(x,self.faces[key]-i[0])
            bounds[key]=(x.min(0),x.max(0))
        for ends,radius in self.obstacles:self._solid(ends,radius)
        for index,key in enumerate(self.keys):
            for other in self.keys[index+1:]:
                a,b=bounds[key];c,d=bounds[other]
                if np.any((a>d+self.reach)|(c>b+self.reach)):continue
                self._points(key,other,-1)
                self._points(other,key,1)
                self._edges(key,other)
        if not self.rows:return 0.
        ids,w,n,demand=[np.concatenate(batch) for batch in zip(*self.rows)]
        # Project simultaneous unilateral constraints. Spread work to
        # both panels by their barycentric shares, regardless of mesh order.
        rows=np.arange(len(ids)).repeat(ids.shape[1])
        A=coo_matrix((w.ravel(),(rows,ids.ravel())),shape=(len(ids),len(self.x))).tocsr()
        B=abs(A)
        rate=.92/np.maximum(.001,B@np.maximum(1.,np.asarray(B.sum(0)).ravel()))
        move=np.zeros_like(self.x)
        for _ in range(82):
            err=np.maximum(0.,demand-dot(A@move,n))
            move+=A.T@((err*rate)[:,None]*n)
        delta=self.x-self.rest+move
        delta+=self.smoothing*((self.avg@delta)-delta)
        delta*=np.minimum(1.,self.limit/np.maximum(1.e-12,length(delta)))[:,None]
        self.x=self.rest+delta
        return float(demand.max())

    def clear(self):
        for _ in range(4):
            if self.relax()<.0002:break
        return {key:(self.x[i]-self.rest[i]) for key,i in self.indices.items()}
