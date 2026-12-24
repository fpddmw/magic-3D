"""Folded hems, eased woven bands and the soft tension just inside them.

All distances lie in the cut sheet. The roll starts on the exact outer polygon.
Each row is bound to the same border, including the mitred underside.
"""
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree
from fibre import fade, bell, unit, norm, normals, channels, boundary, body, CENTRE, cloud

# Top, right, bottom, left in the cutting chart. The long edge of the
# back drape comes around the corner at its lowest point.
BRAID = {'E1':(3,), 'F1':(1,2), 'F2':(), 'G1':(2,), 'G2':(2,)}


def measure(k,flat,u,t):
    c=channels(flat,u,boundary(t))
    row=np.arange(len(c))
    d,a=c[row,np.argmin(c[:,:,0],axis=1)].T
    if not BRAID[k]:return np.stack([d,a,np.full_like(d,63.),a],axis=-1)
    g=c[:,list(BRAID[k])]
    w,s=g[row,np.argmin(g[:,:,0],axis=1)].T
    return np.stack([d,a,w,s],axis=1)


def hemline(k,flat,u,x,t):
    fields=measure(k,flat,u,t)
    d,a,w,s=fields.T
    heat=cloud(x,t,4.1)
    n=unit(heat(normals(x,t)))
    # Close the last turns in the sheet, depress the stitching channel,
    # roll both edges of the band. Woven figures are lower than the cord.
    pull=(.18*np.cos(.064*a+1.9)+.082*np.sin(.123*a-.93)+.22*np.sin(.028*a+1.1))
    turned=.42*bell(d-.7,2.26)-.235*bell(d-5.2,1.23)+.114*bell(d-6.6,.96)
    turned+=pull*bell(d-10.,7.)+.18*pull*bell(d-17.,15.)
    gap=.33*np.sin(.076*s+.83)+.18*np.cos(.12*s)+.27*np.cos(.023*s+1.5)
    w=w+gap
    w*=1.16 if k=='E1' else 1.
    figured=.38*fade(w,8.,10.)*fade(w,27.8,24.4)
    figured+=.27*bell(w-11.6,1.26)+.39*bell(w-20.2,2.09)
    figured+=.18*bell(w-23.8,1.08)-.27*bell(w-27.2,1.30)
    figured+=.53*pull*bell(w-29.,13.)
    seam=turned+figured
    seam*=fade(norm(x-CENTRE),21.,40.)
    # Avoid sharpening areas already tightly pressed under the opposite panel.
    if k=='F1':seam*=1.-.66*fade(u[:,1],.47,.294)*fade(u[:,0],.18,.0)
    if k.startswith('G'):seam*=.64+.36*fade(u[:,1],.04,.24)
    return n*seam[:,None],fields


def turn(k,x,t,paper,ring=None,high=True):
    """The return is a folded strip. No coincident double shell through the body."""
    if ring is None:ring=boundary(t)
    x=x.astype(float)
    p=x[ring]
    delta=np.roll(p,-1,0)-p
    step=norm(delta)
    h=np.median(step)
    def blur(a,size):
        return gaussian_filter1d(a,size/h,axis=0,mode='wrap')
    f=unit(delta)
    tangent=unit(blur(f+np.roll(f,1,0),2.3))
    vertex=normals(x,t)
    nx=vertex[ring]
    normal=unit(blur(nx,2.35))
    out=unit(np.cross(tangent,normal))
    normal=unit(np.cross(out,tangent))
    out=unit(np.cross(tangent,normal))
    # Limit the radius by the rate of change of the frame. Mitres taper
    # inside sharp points, with the visible roll continuous through the turn.
    def gradient(v):
        return norm(np.roll(v,-1,0)-v)/step
    flex=np.maximum(gradient(normal),gradient(out))
    flex=np.maximum.reduce([flex,np.roll(flex,1),blur(flex,2.)])
    maxspan=1./(flex+.0001)
    # Raised binding at a long cut, pressed flatter under the arm.
    visible=fade(p[:,1],1361.,1125.)
    if k=='E1':visible=.29+.71*visible
    radius=np.minimum(.58+.33*visible,maxspan*.143)
    radius*=.58+.42*fade(norm(p-CENTRE),15.,38.)
    # Keep the inner foot smaller than the local radius of curvature.
    across=norm(unit(nx)-normal)
    limit=radius/(across+.01)
    width=np.minimum.reduce([limit*1.14,maxspan*.27,3.15*radius])
    # Cross-cut bends can close faster than the tangent of the rim.
    gap,idx=cKDTree(paper).query(paper[ring],k=56)
    bend=np.max(norm(vertex[idx]-nx[:,None,:])*(gap<5.45),axis=1)
    width*=1.-.55*fade(np.maximum(bend,blur(bend,2.4)),.30,.675)
    depth=2.*radius
    # Start at the outside face. Fold under, ease down the facing and
    # round its last edge back towards the body of the cloth.
    arc=np.linspace(0.,np.pi,9 if high else 4)
    profile=list(zip(np.sin(arc),np.cos(arc)-1.))
    rows=[p+out*(radius*a)[:,None]+normal*(radius*b)[:,None] for a,b in profile]
    tail=[(.16,1.05),(.67,1.04),(.91,1.),(1.,.90),(.994,.75),(.938,.68)] if high else [(.92,1.),(.99,.76)]
    rows.extend(p-out*(width*a)[:,None]-normal*(depth*b)[:,None] for a,b in tail)
    pts=np.vstack([np.vstack([row,row[:1]]) for row in rows])
    slots=len(ring)+1
    ids=np.arange(len(pts),dtype='i').reshape(-1,slots)
    i=ids[:-1,:-1].reshape(-1)
    tris=np.vstack([np.stack([i+1,i,i+slots],axis=1),
                    np.stack([i+1,i+slots,i+slots+1],axis=1)])
    q=np.vstack([paper[ring],paper[ring[0]]])
    length=np.r_[0.,np.cumsum(norm(np.diff(q,axis=0)))]
    across=np.r_[arc/np.pi*.54,.54+.46*np.asarray(tail)[:,0]]
    across[len(arc):]=np.linspace(.61,1.,len(tail))
    us,vt=np.meshgrid(length/length[-1],across)
    uv=np.stack([us,vt],axis=2).reshape(-1,2)
    m=body(pts,tris,idx=np.tile(np.r_[ring,ring[0]],len(rows)),uv=uv,span=np.asarray(length[-1]))
    n=normals(pts,tris)
    n[:slots]=nx[np.r_[:len(nx),0]]
    n[ids[:,0]]=n[ids[:,-1]]=unit(n[ids[:,0]]+n[ids[:,-1]])
    m['n']=n
    return m


def mounting(k,x,u):
    """Room for the return in the order lining, rear drape, sleeve, clasp."""
    s,v=u.T
    move=np.zeros_like(x)
    if k=='F1':
        collar=fade(v,.017,.046)*fade(v,.26,.185)*fade(s,.49,.0)
        move[:,0]+=collar*.64
        move[:,1]+=collar*1.73
        move[:,2]+=collar*(.72-1.6*fade(v,.065,.12))
        move[:,2]-=1.96*fade(s,.176,.0)*fade(v,.152,.235)*fade(v,.45,.352)
    if k=='F2':
        # Tuck the head of the rear swag into the armhole, not over it.
        seam=bell(s-.171,.083)*fade(v,.19,.0)
        move[:,1]-=seam*7.4
        move[:,2]-=seam*.57
    if k=='G1':
        front=fade(s,.132,.0)*fade(v,.0,.022)*fade(v,.122,.044)
        corner=fade(v,.047,.0)*fade(s,.13,.0)
        move[:,0]+=1.86*front+1.31*corner
        move[:,1]+=.35*front
        move[:,2]+=1.61*front-.45*corner
        back=fade(s,.79,.985)*fade(v,.402,.29)
        move[:,2]-=1.56*back
        move[:,0]+=1.62*back
    if k=='G2':
        move[:,2]-=1.49*fade(s,.696,.89)*bell(v-.258,.097)
        cap=fade(v,.100,.0)
        seat=(bell(s-.572,.122)*6.20+bell(s-.228,.078)*4.2)
        move[:,1]-=cap*(seat+bell(s-.904,.046)*4.7)
        move[:,2]+=cap*3.2*bell(s-.899,.055)
        move[:,0]+=cap*(1.46*bell(s-.567,.128)+1.28*bell(s-.956,.085))
        # Turn the back armhole across the side panel. The line of the
        # fold follows the shoulder seam down towards the armpit.
        seam=fade(s,.823,1.)*fade(v,.249,.079)
        move[:,0]+=seam*(9.+9.8*bell(v-.071,.058))
        move[:,1]-=seam*(3.2+6.6*bell(v-.068,.065))
        move[:,2]+=seam*(-3.+8.4*fade(v,.0,.081))
        move[:,0]+=6.1*fade(v,.07,.0)*bell(s-.65,.154)
        move[:,1]+=bell(s-.954,.065)*fade(v,.086,.0)*2.66
    return move

