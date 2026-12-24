"""P08 / UV paper relief, braid, colour partitions and the 33b complexion.
Front and reverse share a paper chart. Never project by proximity to the assembled body.
"""
from pathlib import Path
import json,sys
import cv2
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter
from panel_skin import Bundle
from bind import release
from locks import groom
from sculpt import fade

cv2.setNumThreads(2)


def mix(a,b,t):
    return np.array(a)+(np.array(b)-a)*t[...,None]


def unit(a):
    return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-8)


def complexion(v):
    u,y,z=v.T
    x=np.abs(u)
    def spot(a,b,c,d):
        return np.exp(-((x-a)/c)**2-((y-b)/d)**2)
    mask=fade(z,.043,.093)
    front=fade(z,.085,.109)
    blush=spot(.041,1.534,.024,.016)*mask
    brow=spot(.032,1.568,.022,.008)*mask
    under=spot(.033,1.555,.021,.006)*mask
    flesh=spot(0,1.53,.011,.011)*front
    ear=spot(.072,1.54,.010,.027)*fade(z,.042,.026)
    # The original eye bags, nose, corners and philtrum supply the actual shadows.
    a=mix([.512,.275,.171],[.72,.413,.282],fade(y,1.42,1.50))
    a=mix(a,[.78,.28,.203],np.clip(.46*blush+.33*flesh+.61*ear,0,1))
    a=mix(a,[.21,.086,.064],.63*brow+.29*under)
    a=mix(a,[.139,.053,.035],.46*spot(.032,1.563,.02,.0038)*mask)
    a=mix(a,[.119,.042,.024],.44*spot(.008,1.518,.005,.0025)*front)
    a=mix(a,[.36,.134,.081],.25*spot(.003,1.483,.019,.0032)*front)
    a=mix(a,[.93,.60,.39],spot(.027,1.542,.016,.006)*mask*.20)
    a=mix(a,[.72,.251,.171],.25*spot(.007,1.518,.008,.003)*mask)
    y0=1.498-.0012*(x/.023)**2+.0008*np.exp(-((x-.009)/.006)**2)
    width=np.sqrt(np.maximum(.0001,1-(x/.0247)**2))
    lip=np.where(y>y0,.0074+.0017*np.exp(-((x-.006)/.0045)**2),.0092)
    edge=fade(abs(y-y0),lip*width+.0015,lip*width-.0006)*fade(x,.026,.022)*front
    a=mix(a,mix([.57,.177,.138],[.357,.094,.070],fade(y,y0-.0013,y0+.001)),edge*.89)
    a=mix(a,[.106,.024,.016],edge*np.exp(-((y-y0)/.00138)**2)*.80)
    return a


def gaze(xyz,old):
    x,y,z=xyz.T
    u=abs(x)-.0317
    v=y-1.5615
    angle=np.arctan2(v,u)
    a=old[:,0]
    sclera=mix([.117,.089,.072],[.50,.413,.34],fade(a,.18,.385))
    iris=mix([.022,.035,.038],[.079,.166,.207],fade(a,.052,.158))
    iris*=((.96+.077*np.cos(41*angle)+.05*np.sin(74*angle))*fade(a,.016,.054)+.063)[:,None]
    iris+=np.array([.004,.006,.007])
    return mix(iris,sclera,fade(a,.185,.25))*(1.-.60*fade(y,1.561,1.565))[:,None]


def weave(size):
    v,u=np.mgrid[0:size,0:size].astype(np.float32)/size
    rng=np.random.default_rng(781)
    brush=0
    for widen,length,scale in [(2,15,.50),(.62,3,.18),(17,51,.32)]:
        stroke=gaussian_filter(rng.normal(size=(size,size)).astype('f'),(length,widen),mode='wrap')
        brush=brush+scale*stroke/stroke.std()
    furrow=2*np.pi*(u*12+.27*np.sin((v*3+u)*2*np.pi)+.16*np.cos(2*np.pi*7*v))
    line=.46*np.sin(furrow)+.18*np.cos(2*furrow)
    cross=.23*np.cos(2*np.pi*(v*84+u*7))
    fibres=.21*np.sin(u*2*np.pi*174)*np.sin(v*2*np.pi*142)
    return (brush+line+fibres+cross).astype('f')


def paper(b,k,src,file,size,index):
    # A chart is one cage. Back faces use the same paper. Closeout walls follow their own edge.
    inp=np.load(src/(k[7:]+'.npz'))
    coords=inp['paper']
    xyz=inp['points']
    n=inp['normals']
    p=b.prim(k)
    a=p['attributes']
    u=b.array(a['TEXCOORD_0'])
    position=b.array(a['POSITION'])
    tree=cKDTree(coords)
    d,nearest=tree.query(u)
    edge=d>.008
    u[edge]=u[~edge][cKDTree(position[~edge]).query(position[edge])[1]]
    a['TEXCOORD_0']=b.put(u)
    tris=b.array(p['indices']).reshape(-1,3)
    # Reference triangle orientation in the original paper. Both sides may have separate vertices.
    mask=np.zeros((size,size),np.uint8)
    pixels=np.rint(u*(size-1)).astype('i')
    for triangle in pixels[tris]:
        cv2.fillConvexPoly(mask,triangle,1)
    contour=max(cv2.findContours(mask,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_NONE)[0],key=len)[:,0,:]
    distance=cv2.distanceTransform(mask,cv2.DIST_L2,5)
    du=1/size
    v,x=np.mgrid[0:size,0:size].astype('f')*du
    q=np.column_stack((x.ravel(),v.ravel()))
    # The fitted multires surface is sampled only on its own chart. Residual slopes
    # are measured relative to the smoothed normal of the same piece.
    ids=tree.query(q,workers=4)[1]
    points=xyz[ids].reshape(size,size,3)
    ns=n[ids].reshape(size,size,3)
    def smooth(v,r):
        return cv2.GaussianBlur(v,(0,0),r)
    radius=max(1.,size*.003)
    base=unit(smooth(ns,radius*3.8))
    hi=unit(smooth(ns,radius*.69))
    xx=smooth(points,radius)
    t=unit(np.roll(xx,-1,axis=1)-np.roll(xx,1,axis=1))
    by=unit(np.cross(base,t))
    deriv=np.stack((np.sum((hi-base)*t,-1),np.sum((hi-base)*by,-1)),2)
    deriv=np.clip(deriv,-.32,.32)*fade(distance,2.,9.)[...,None]
    # Narrow, couched laurel braid with a seed at each repeat. Keep the inner chart continuous.
    s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(contour,axis=0),axis=1))]
    band=.022 if index in [0,1,5,6] else .014
    if '灰蓝' in k:band=.009
    width=distance/size/band
    active=(width>0)&(width<3.4)
    row,col=np.where(active)
    closest=cKDTree(contour).query(np.c_[col,row],workers=2)[1]
    phase=np.zeros_like(distance)
    phase[active]=2*np.pi*s[closest]*round(s[-1]/(band*size*4.4))/s[-1]
    seed=np.exp(-((width-1.55)/.29)**2-((np.sin(phase*.5))/.25)**2)
    leaf=np.exp(-((abs(width-1.55)-.32*np.sin(phase*.5)**2)/.09)**2)
    braid=.79*np.exp(-((width-.70)/.114)**2)+.47*np.exp(-((width-2.33)/.09)**2)
    braid+=.82*seed+.64*leaf
    if '灰蓝' in k:
        braid*=fade(points[:,:,1],.31,.20)
    brush=weave(size)
    h=(brush*.054+braid*.50).astype('f')
    gy,gx=np.gradient(h)
    duv=np.clip(deriv*.69+np.stack((-gx,gy),2),-.6,.6)
    # RG = tangent normal XY, B = metal thread coverage, A = brushed colour / relief.
    paint=np.dstack((.5+.5*duv,braid,.5+brush*.125-np.linalg.norm(deriv,axis=2)*.46))
    packed=np.rint(np.clip(paint,0,1)*255).astype('uint8')
    cv2.imwrite(str(file),packed[:,:,[2,1,0,3]])
    return dict(uv='OS.Paper',size=size,vertices=len(xyz),side_wall=len(u[edge]),material=k)


def paint(src,high,bank,dst):
    b=Bundle(src)
    textures=dst/'paint'
    textures.mkdir(parents=True,exist_ok=False)
    atlas={}
    for k,meta in b.parts.items():
        a=b.prim(k)['attributes']
        if k=='skin':
            a['COLOR_0']=b.put(complexion(b.array(a['POSITION'])))
            meta['color']=None
        if k.startswith('eye.Globe'):
            a['COLOR_0']=b.put(gaze(b.array(a['POSITION']),b.array(a['COLOR_0'])))
        if k.startswith('fabric.'):
            i=len(atlas)
            size=1024 if i in (2,3,4) else 512
            atlas[k]=paper(b,k,high,textures/('panel%d.png'%i),size,i)
            atlas[k]['file']='panel%d'%i
    b.m['title']='旧海之下  /  女法师 · 月桂与海蓝石'
    b.m['extra']['finish']=dict(version=1,atlas=atlas)
    release(b,bank,dst)
    groom(dst/"locks.glb")


if __name__=='__main__':
    paint(*map(Path,sys.argv[1:]))
