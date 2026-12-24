"""Baste the L12 cut without stretching it over the elbow or through another piece.

Only a mounting step. Minimise mismatch to the two-dimensional edges, distribute
turning at a fold instead of crushing one triangle and keep the first placement
on the intended side of the shoulder, hand and inner panel. Discard the balance
constraints and solve the actual drape separately in studio.fitting.
"""
import sys
from pathlib import Path
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE=Path(__file__).resolve().parent
sys.path.append(str(HERE.parents[5]/".local/char3d/venv/lib/python3.11/site-packages"))
from scipy.optimize import minimize
from scipy.sparse import coo_matrix


def strain_ops(d):
    # Each paper edge keeps its own length even on a stitched boundary.
    f=d["faces"]
    chart=d["flat"]
    ids=d["mapping"]
    h=np.unique(np.sort(np.stack([f.ravel(),np.roll(f,1,axis=1).ravel()],axis=1),axis=1),axis=0)
    original=np.linalg.norm(chart[h[:,0]]-chart[h[:,1]],axis=1)
    def matrix(i,w):
        return coo_matrix((w.ravel(),(np.repeat(np.arange(len(i)),i.shape[1]),ids[i].ravel())),
                          shape=(len(i),len(d["xyz"]))).tocsr()
    edges=matrix(h,np.tile(np.array([1.,-1]),(len(h),1)))
    # Derivative jump across each internal edge, measured on the flat pattern.
    tri=np.vstack([np.roll(f,k,axis=1) for k in range(3)])
    a=np.sort(tri[:,:2],axis=1)
    order=np.lexsort(a.T)
    r=np.flatnonzero((a[order][:-1]==a[order][1:]).all(1))
    i,j=a[order[r]].T
    k,l=tri[order[r],2],tri[order[r+1],2]
    t=chart[j]-chart[i]
    length=np.linalg.norm(t,axis=1)
    t/=length[:,None]
    n=t[:,::-1]*[-1,1]
    def slope(v):
        delta=chart[v]-chart[i]
        alpha=(delta*t).sum(1)/length
        inv=np.maximum(2,abs((delta*n).sum(1)))
        return (alpha-1)/inv,-alpha/inv,1./inv
    u,v,w=slope(k)
    x,y,z=slope(l)
    hinge=matrix(np.c_[i,j,k,l], np.stack([u+x,v+y,w,z],axis=1)*np.minimum(15,length)[:,None])
    return edges,original,(hinge.T@hinge).tocsr()


def planes(pts,trees,k,gap,stay):
    ids=[]
    normals=[]
    stops=[]
    for tag,tree in trees.items():
        closed = tag in ("body","A1","staff","A2","A3")
        one_side=tag not in ("staff","body","A1","A2","A3")
        for i,x in enumerate(pts):
            hit,normal,_,dist=tree.find_nearest(x,26.0 if not closed else 22.0)
            if hit is None:continue
            vec=Vector(x)-hit
            val=vec.dot(normal)
            seam_gap=gap
            if stay and k[0] in "CD" and x[2]>985:
                seam_gap=1.36+(gap-1.36)*np.clip((1025-x[2])/40,0,1)
            if val>seam_gap+4:continue
            if one_side:
                if stay and k[0] in "CD" and x[2]>1024 and abs(normal.z)>.75:continue
                # Do not extend a tangent plane off the lip of an opening.
                if dist*dist-val*val>16:continue
                if k[0]=="G" and abs(x[0])<abs(hit.x)-8:continue
            elif val<-0.5 and dist*dist-val*val>48:continue
            if tag=="A1" and abs(x[2]-765)<13 and abs(val)<dist*.65:continue
            ids.append(i)
            normals.append(normal[:])
            stops.append(hit.dot(normal)+seam_gap)
    return np.array(ids,int),np.asarray(normals,float).reshape(-1,3),np.array(stops,float)


def slip(hand,x):
    # During dressing the lowered fingers must be OUTSIDE both front pieces.
    # Use a local clearance from the real palm side only to choose the branch.
    from scipy.spatial import cKDTree
    ids=np.flatnonzero((x[:,0]>135)&(x[:,2]>666)&(x[:,2]<1007))
    limit=hand*np.array([1.,-1.,1.])
    dis,j=cKDTree(limit[:,1:]).query(x[ids,1:],k=80)
    stop=np.min(limit[j,0]+.021*dis**2,axis=1)-4.5
    take=(dis[:,0]<27)&(x[ids,0]>stop-14)
    return ids[take],np.tile([-1.,0,0],(int(take.sum()),1)),-stop[take]


def mount(d,k,colliders,*,version,stay=False,hand=None):
    sign=np.array([1.,-1.,1.])
    trees={}
    for ob in colliders:
        obj=ob.data
        a=np.empty(3*len(obj.vertices),np.float32)
        obj.vertices.foreach_get("co",a)
        obj.calc_loop_triangles()
        t=np.empty(3*len(obj.loop_triangles),np.int32)
        obj.loop_triangles.foreach_get("vertices",t)
        trees[ob.name]=BVHTree.FromPolygons(a.reshape(-1,3)*1000,t.reshape(-1,3),all_triangles=True)
    start=d["xyz"]*sign
    x=start.copy()
    edge,rest,stencil=strain_ops(d)
    adj=edge.transpose().tocsr()
    bend=dict(G=.048,B=.026,C=.042,D=.025,E=.036,F=.043)[k[0]]
    support=d["pins"].reshape(-1,1)
    m=len(x)
    if k[0]=="G":
        # A little more room to slide along the unsupported bottom edge.
        soft=np.full((m,1),.00028)
    else:
        soft=np.full((m,1),.0016 if k[0] in ("B","D") else .00074)
    weight=support*(2.2 if stay and k[0] in "CD" else .82)+soft
    logs=[]
    for it,steps in enumerate((115,75,65,42)):
        gap=(3.2 if k[0] in ("B","G","F","E") else 2.6)
        ids,n,stop=planes(x,trees,k,gap,stay)
        if hand is not None and k in ("C1","C3","C6"):
            j,b,c=slip(hand,x)
            ids,n,stop=np.r_[ids,j],np.vstack([n,b]),np.r_[stop,c]
        def energy(values):
            p=values.reshape(-1,3)
            jump=edge@p
            length=np.sqrt(np.sum(jump*jump,1)+1.e-12)
            diff=length-rest
            d2=stencil@p
            dist=p-start
            grad=adj@(jump*(diff/length)[:,None])+bend*d2+weight*dist
            e=np.sum(diff*diff)+bend*np.sum(p*d2)+np.sum(weight*dist*dist)
            if len(ids):
                pen=np.minimum(0,np.sum(p[ids]*n,1)-stop)
                e+=1.65*np.sum(pen*pen)
                reaction=(pen*1.65)[:,None]*n
                for i in (0,1,2):
                    grad[:,i]+=np.bincount(ids,reaction[:,i],m)
            return .5*e,grad.ravel()
        ans=minimize(energy,x.ravel(),jac=True,method="L-BFGS-B",
                     options=dict(maxiter=steps,maxcor=8,ftol=2.e-9))
        x=ans.x.reshape(-1,3)
        logs.append([int(ans.nit),len(ids),round(float(ans.fun),4)])
    d["basted"]=d["placed"].copy()
    d["placed"]=(x*sign)[d["mapping"]]
    return dict(rounds=logs,bend=bend,version=version)
