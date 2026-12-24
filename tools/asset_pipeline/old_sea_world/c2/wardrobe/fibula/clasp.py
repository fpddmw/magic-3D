"""Ø41 mm brooch · cupped back, rolled bezel and removable chased insert.

Heights are normal to the 05 clasp plane. The face is a relief cut on a
single sheet so that an oblique view still reads the same stylised sun.
"""
from pathlib import Path
import numpy as np
from scipy.interpolate import PchipInterpolator, CubicSpline
from fibre import body, archive, frame, fade, norm, bell, CENTRE, AXIS

# Back of the shoulder pin to the unadorned dish, radius/depth in millimetres.
PROFILE = [
    (0.,-13.8),(1.45,-13.8),(1.82,-13.37),(1.93,-7.6),(2.7,-6.95),
    (6.7,-6.7),(7.5,-6.13),(8.,-4.47),(8.7,-4.12),(15.72,-4.22),
    (16.88,-4.),(18.61,-3.25),(19.83,-2.29),(20.14,-1.6),
    (20.19,-.24),(19.95,.32),(20.42,.79),(20.48,1.67),
    (20.06,2.32),(19.24,2.84),(18.64,2.87),(18.11,2.52),
    (17.86,2.18),(17.78,1.50),(17.60,1.20),(17.47,.68),(17.01,.36),
    (16.65,.19),(15.14,.20),(9.5,.235),(4.5,.28),(0.,.30)]
# The outer edge of the inlay enters the rebate. The eight narrow leaves
# turn a little between the eight broad ones, with a lifted midrib.
MOULD = [
    (0.,6.7),(1.4,6.54),(3.,6.16),(4.6,5.38),(5.5,4.38),
    (5.95,3.42),(6.09,2.58),(6.45,2.26),(6.74,2.35),(6.99,2.90),
    (7.39,3.08),(7.77,2.94),(8.03,2.67),(8.26,1.86),(8.54,1.32),
    (9.,1.04),(12.06,1.0),(15.38,.91),(16.18,1.01),(16.44,1.35),
    (16.65,1.78),(17.,1.94),(17.25,1.75),(17.55,1.32),(17.81,1.20)]


def lathe(theta, r, h):
    local=np.stack([r*np.cos(theta),r*np.sin(theta),h],axis=-1)
    return local@frame(AXIS)+CENTRE


def disk(u,v,x,tags,closing=False,back=False):
    # Use a single centre vertex. Map the relief in the plane of the pin.
    # The backing carries the meridian arc length and angle.
    ids=np.arange(u.size).reshape(u.shape)
    q,r=ids[:-1],ids[1:]
    b,c=np.roll(r,-1,1),np.roll(q,-1,1)
    t1=np.stack([q,r,b],2)
    t2=np.stack([q,b,c],2)
    t=np.vstack([t1[:len(t1)-int(closing)].reshape(-1,3),t2[1:].reshape(-1,3)])
    remap=ids.copy()
    remap[0]=0
    if closing:remap[-1]=ids[-1,0]
    used,inv=np.unique(remap.ravel()[t].ravel(),return_inverse=True)
    tri=inv.reshape(-1,3)
    if back:tri=tri[:,::-1]
    return body(x.reshape(-1,3)[used],tri,uv=np.c_[u.ravel()[used],v.ravel()[used]],
                bias=tags.reshape(-1,2)[used])


def seat(fine):
    a=np.array(PROFILE)
    if fine:
        s=np.r_[0.,np.cumsum(norm(np.diff(a,axis=0)))]
        a=CubicSpline(s,a,bc_type='natural')(np.sort(np.r_[s,(s[1:]+s[:-1])*.5]))
    th=np.arange(384 if fine else 96)*2.*np.pi/(384 if fine else 96)
    theta,r=np.meshgrid(th,a[:,0])
    z=np.broadcast_to(a[:,1,None],theta.shape).copy()
    raised=bell(z-2.7,.42)*bell(r-19.,.57)
    z+=.081*raised*np.cos(64.*theta+4.1*(19.-r))
    z+=.018*fade(r,2.,12.)*np.sin(7.*theta+.9*r)*np.cos(3.*theta-1.7*z)
    x=lathe(theta,r,z)
    arc=np.r_[0.,np.cumsum(norm(np.diff(a,axis=0)))]
    uv=(theta/(2.*np.pi),np.broadcast_to((arc/arc[-1])[:,None],theta.shape))
    lip=fade(z,-2.7,1.)*.40+.42*raised-.28*bell(z-.22,.28)*fade(r,18.,19.)
    return disk(*uv,x,np.stack([.4+lip,.06+raised*.3],-1),True,True)


def insert(fine):
    mould=np.array(MOULD)
    count=512 if fine else 192
    span=.083 if fine else .75
    knots=mould[:,0]
    stations=np.r_[np.concatenate([np.linspace(a,b,int(np.ceil((b-a)/span)),endpoint=False)
                                    for a,b in zip(knots,knots[1:])]),knots[-1]]
    a,r=np.meshgrid(np.arange(count)*2.*np.pi/count,stations)
    z=PchipInterpolator(*mould.T)(r)
    seg=np.pi/8.
    leaf=np.round((a-.13)/seg)
    p=(a-.13-leaf*seg)/(.5*seg)
    short=leaf%2
    length=(r-8.4)/(7.95-2.36*short)
    l=length.clip(0.,1.)
    bend=.08*np.sin(l*np.pi)*np.cos(leaf*seg*3.)
    width=(.95-.18*short)*(.035+.96*np.sin((.115+.885*l)*np.pi)**.66)
    b=(p-bend)/width
    shape=np.maximum(0.,1.-b*b)
    bevel=shape**.64
    height=(1.93-.61*short)*bevel**1.4*(np.sin(np.pi*l)**.85)
    leaf_cut=np.abs(b)
    raised=fade(l,.015,.205)*fade(l,1.,.845)
    rib=bell(b,.136)*.31*raised
    groove=bell(leaf_cut-.93,.156)*fade(l,0.,.17)*fade(l,1.,.65)
    z+=height+rib-.17*groove
    # Dots in the recessed field and diagonal chasing at the inner lip.
    dot=bell(p,.5)*bell(r-15.17,.83)*short
    z+=dot*.80
    z+=.073*np.cos(a*40.+(r-7.4)*4.)*bell(r-7.45,.44)
    z+=.047*np.cos(61.*a)*bell(r-16.98,.38)
    z+=.014*np.sin(8.*a+r*1.31)*np.cos(13.*a-r*.41)*fade(r,.3,2.)
    face=fade(r,6.46,5.92)
    patina=.26+.45*face+.30*bell(r-7.47,.46)+.48*bell(r-17.,.36)+.31*height+.4*dot-.18*groove
    colour=np.stack([patina.clip(0.,1.),.02+.92*face+.36*dot+.45*rib],-1)
    return disk(.5+np.cos(a)*r/37.,.5+np.sin(a)*r/37.,lathe(a,r,z),colour)


def generate(directory,fine):
    archive(directory,'H1',**seat(fine))
    archive(directory,'Medallion',**insert(fine))

