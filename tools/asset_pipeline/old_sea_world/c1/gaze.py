"""Neutral-value aids for expression review. Remove on the clay pass."""
from math import cos, sin, pi
import random
from mathutils.bvhtree import BVHTree
import bpy
from head import features, orbital_contours, cornea
from sculpt import Cage, V, path, mix, satin, bell, sweep, material, MM


def iris(sign):
    # Low relief cap fitted to the ellipsoid. Shape, not a painted front card.
    obj=Cage()
    def ring(r,bump):
        points=[]
        for k in range(104):
            a=2*pi*k/104
            x=30.15+.72*sign + r*cos(a)*1.075
            z=.59+r*sin(a)*1.07
            relief=.014*sin(43*a+.3*r)+.011*cos(28*a-.18*r)+.009*sin(17*a)
            y=cornea(x,z)+bump+relief*satin((5.93-r)/1)*satin((r-2.12)/.97)
            points.append(V((x*sign,y,z)))
        return points
    bands=[(5.91,-.43),(6.12,.05),(6.11,.15),(5.87,.2),(5.63,.24),
           (5.26,.295),(4.5,.37),(3.84,.44),(3.02,.51),(2.47,.56),(2.22,.57),
           (2.11,.57),(1.24,.58),(.43,.58)]
    loops=[ring(*b) for b in bands]
    for a,b in zip(loops,loops[1:]):
        obj.connect(a,b,True)
    obj.face(loops[-1])
    obj.face(loops[0])
    return obj


def medial():
    obj=Cage()
    arc=[]
    for x,depth,z,w,h in [(14.4,75,-2.38,.1,.1),(15.1,75.4,-2.24,.75,.86),
                           (16.35,75.85,-2.09,.96,1.2),(17.36,76.5,-2.14,.84,1.22),
                           (18.35,76.61,-2.02,.69,1.44),(18.9,76.98,-1.96,.14,.65)]:
        arc.append([(x,depth+w*cos(k*pi/6),z+h*sin(k*pi/6)) for k in range(12)])
    obj.strip(arc,True)
    obj.face(arc[0]); obj.face(arc[-1])
    obj.reflect()
    return obj


def lashes(sign):
    obj=Cage()
    def guide(p):
        return features(V((p.x*sign,p.y,p.z)))
    rim=[guide(p) for p in orbital_contours(True)[4]]
    track=[path(rim,.12+.88*i/28) for i in range(29)]
    widths=[(.045+.56*sin(pi*(i/28)**1.67)**.58,.09+.36*sin(pi*i/28)**.45) for i in range(29)]
    sweep(obj,track,[V((0,0,1))]*29,widths,8)
    rng=random.Random(629+sign)
    for j in range(54):
        t=.208+.784*(j+rng.uniform(-.45,.45))/54
        root=path(rim,t)
        s=satin((t-.21)/.42)
        h=(.89+.27*sin((t-.38)*3.8))*rng.uniform(.72,1.26)
        reach=(2.61+2.63*s)*h
        forward=V((sign*(t-.45)*1.5,.94-.55*s,0)).normalized()
        tip=V((sign*mix(-.1,1.86,s),reach*.7,mix(1.05,3.25,s)*h))
        tilt=V((sign*rng.uniform(-.39,.39),.09,rng.uniform(-.12,.16)))
        pts=[root+V((0,-.25,0)),root+forward*.64,root+forward*(reach*.42)+V((0,0,.15)),
             root+forward*reach*.34+tip*.6+tilt*.58,root+forward*reach*.32+tip+tilt]
        r=rng.uniform(.102,.19)
        sweep(obj,pts,[V((sign,0,0))]*5,[(r,.15),(r*1.46,.16),(r,.128),(.1,.064),(.021,.015)],6)
    # Only a faint edge on the lower lid.
    rim=[guide(p)+V((0,.39,-.11)) for p in orbital_contours(False)[3]]
    for k in range(28):
        t=.26+.67*(k+rng.random()*.56)/28
        root=path(rim,t)
        d=V((sign*(t-.28)*1.9,1.75,-1.46))*rng.uniform(.61,1.32)
        pts=[root+V((0,-.35,0)),root+d*.27,root+d*.68,root+d]
        sweep(obj,pts,[V((sign,0,0))]*4,[(.08,.09),(.095,.11),(.05,.045),(.016,.016)],5)
    return obj


def brows(sign,tree):
    obj=Cage()
    # Inner ends gently feathered. A broad high point that tightens towards the temple.
    knots=[(10.7,16.25,2.2),(15.38,18.3,3.5),(21.6,20,3.65),
           (29.97,20.97,3.12),(37.9,20.52,2.34),(45.05,18.36,1.43),
           (50.35,14.37,.955),(53,11.7,.08)]
    def ridge(t,v,layer):
        x,z,w=path(knots,t)
        z+=w*v*1.08+sign*.33-1.26*bell(t-.36,.29)-1.59*bell(t-.12,.19)+.64*bell(t-.1,.21)+.16*bell(t-.9,.18)
        pos,norm,_,_=tree.ray_cast(V((sign*x*.001,-.16,z*.001)),V((0,1,0)),.14)
        pos=pos+norm*layer*MM
        return V((pos.x,-pos.y,pos.z))/MM
    rng=random.Random(26+sign)
    steps=36
    rings=[]
    for i in range(steps+1):
        t=i/steps
        weight=(.04+.93*satin((1-t)/.31)*satin(t/.29))
        rings.append([ridge(t,v*weight*1.03,layer*weight*.79-.26) for v,layer in
                      [(-1,-.12),(-.79,.44),(-.47,.85),(.17,1.01),(.6,.71),(.99,.13),(.6,-.7),(-.6,-.8)]])
    obj.strip(rings,True)
    obj.face(rings[0]);obj.face(rings[-1])
    for i in range(128):
        a=(i+rng.random()*.5)/146
        start=rng.uniform(-1,-.16)+.57*satin(a/.58)
        end=min(1.,a+(.082+.107*satin(a/.4))*rng.uniform(.68,1.13))
        rise=mix(rng.uniform(1.,1.66),.27,satin((a-.05)/.52))
        if i%3==2 and a>.24:
            start=.98
            rise=-.96
        pts=[];r=[]
        for j in range(6):
            t=j/5
            u=mix(a,end,t)
            v=mix(start,start+rise,t)+.09*sin(pi*t)
            h=(.34+.57*bell(v,.58))*satin((1-u)/.21)-.22+.108*sin(pi*t)
            pts.append(ridge(u,v,h))
            width=(.023+.139*sin(t*pi)**.68)*rng.uniform(.82,1.29)
            r.append((width,width*.74))
        sweep(obj,pts,[V((0,0,1))]*len(pts),r,6)
    return obj


def accents(face, eye_group, details, clay):
    mid=material("Iris | plaster wash",(.202,.201,.197),.205,.47)
    edge=material("Limbus",(.098,.093,.09),.25)
    dark=material("Pupil",(.041,.038,.035),.181,.56)
    brow=material("Brow relief",(.266,.25,.231),.73)
    lash=material("Lid edge",(.132,.123,.112),.70)
    medial().finish("Canthi",clay,eye_group)
    tree=BVHTree.FromObject(face,bpy.context.evaluated_depsgraph_get())
    for sign,suffix in ((-1,'.R'),(1,'.L')):
        globe=iris(sign).finish('Gaze'+suffix,mid,details,subdiv=0)
        globe.data.materials.append(edge)
        globe.data.materials.append(dark)
        for p in globe.data.polygons:
            k=p.index//104
            p.material_index=1 if k<4 or k==9 else (2 if k>=10 else 0)
        lashes(sign).finish('Lids'+suffix,lash,details,subdiv=1)
        brows(sign,tree).finish('Brows'+suffix,brow,details,subdiv=1)

