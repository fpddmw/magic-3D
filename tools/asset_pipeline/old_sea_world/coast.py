"""Dry masonry and the separate static survey levels at A and P."""
import numpy as np
import shapely as sh

from survey import Part, UP
from terrain import SHORE


def block(name,x0,x1,z0,z1,y0,y1,tone=1.,finish="stone"):
    p = Part(name,[(x0+x1)*.5,(z0+z1)*.5,y0],finish)
    p.box(x0,x1,z0,z1,y0,y1,tone)
    return p


def tray():
    yield block("P_Left",15,16.7,4,6.3,.79,1.35,.9)
    yield block("P_Right",18.5,20,4,6.3,.79,1.35,.90)
    yield block("P_Back",15,20,6.3,11,.79,1.35,.97)
    yield block("P_Floor",17,18.2,4,6,.85,1.10,.79)
    yield block("P_West",16.7,17,4,6,.85,1.65)
    yield block("P_East",18.2,18.5,4,6,.85,1.65)
    yield block("P_South",16.7,18.5,6,6.3,.85,1.65)
    yield block("P_Lip",17,18.2,3.5,4,.88,1.38,.92,"metal")
    for j,(a,b,y,h) in enumerate([(0,4,.88,1.55),(-3.8,0,.32,1.34),(-8.5,-3.8,-.14,.46)]):
        yield block(f"Channel_{j}_Floor",17,18.2,a,b,y-.25,y,.86)
        yield block(f"Channel_{j}_West",16.7,17,a,b,y-.25,h,.97)
        yield block(f"Channel_{j}_East",18.2,18.5,a,b,y-.25,h,.97)
    yield block("StoneSeat",14.26,14.98,7.35,7.85,1.12,1.313,.81)
    hand = Part("LooseStone",[14.62,7.6,1.313])
    hand.post(np.array([14.62,7.6]),np.array([1,0]),.62,.42,1.313,1.633,1.1,.06)
    yield hand


def mooring():
    anchor = Part("Mooring", [6.9,11.2,1.13])
    anchor.post(np.array([6.9,11.2]),np.array([1,0]),1.60,1.10,1.13,2.14,.82,.13)
    yield anchor
    yield block("AnchorEye",6.83,6.97,10.53,10.65,1.89,2.02,.91,"metal")
    center = np.array([6.90,10.59,1.72])
    loop = Part("MooringRing",center,"metal")
    u,v = np.meshgrid(np.linspace(0,2*np.pi,25),np.linspace(0,2*np.pi,9))
    rho = .2025+.0275*np.cos(v)
    ring = np.stack([rho*np.cos(u),.0275*np.sin(v),rho*np.sin(u)],-1)+center
    for i in range(24):
        for j in range(8):
            loop.face(ring[[j,j+1,j+1,j],[i,i,i+1,i+1]])
    yield loop


def shore(site):
    for j,z in enumerate([0,1.5,3,4.5]):
        cuts = [-6,-3.2,-.3,2.5,4.7,6] if j%2==0 else [-6,-4,-1.8,1.,3.6,6]
        for i,(a,b) in enumerate(zip(cuts,cuts[1:])):
            poly = sh.intersection(SHORE,sh.box(a,z,b,z+1.5))
            if poly.area<.01:
                continue
            center = poly.centroid
            pad = Part(f"Shore_{j}_{i}",[center.x,center.y,.31])
            pad.prism(sh.get_coordinates(poly)[:-1],.31,1.20,(.88,.93,1.0,.84,.98)[(2*i+j)%5])
            yield pad
    yield from tray()
    yield from mooring()


def sheet(name,x0,x1,z0,z1,y):
    level = Part(name,[(x0+x1)/2,(z0+z1)/2,y],"level",False)
    level.face([(x0,z0,y),(x1,z0,y),(x1,z1,y),(x0,z1,y)],UP)
    return level


def levels(site):
    # The lake is a reference plane, clipped at dry ground by depth testing.
    yield sheet("Lake",-5100,5100,-5200,900,0.)
    yield sheet("StillTest",17,18.2,4,6,1.32)
    water = Part("Stream",[48,750,34.8],"level",False)
    line = site["CREEK"]
    last = None
    for point,s in zip(line.points,line.s):
        h = point[2]+.19
        if h <= 0:
            break
        cross = np.r_[line.side(s)*2.48,0]
        pair = np.array([point-cross,point+cross])+UP*.19
        if last is not None:
            water.face([*last,*pair[::-1]],UP)
        last = pair
    yield water
