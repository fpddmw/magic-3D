"""Blender 4.5 | Open streams, floating leaves, masonry and valley kits.
Lengths in metres. +X along the flow, Z up, -Y towards the observer.
"""
from math import sin, cos, exp, pi, tau
from pathlib import Path
import sys
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_belfry as kit
from build_belfry import Sculpture, rng, SLATE, LIME, LEAD, BRASS, MOSS, SHADE

STONE = kit.OUT
ROOT = STONE.parents[1]
WET = ROOT/'A_carriers'/'water'
LAND = ROOT/'architecture'/'valley'
EVENT = ROOT/'D_events'/'D02_water_spray'
INK = (.031, .045, .081)
ROOF = (.057,.10,.156)
STONEBLUE = (.134,.165,.223)
GLASS = (1.,.53,.18)


def channel_skin(b):
    # A single closed skin. Longitudinal coordinates survive GLTF import.
    # The lip remains rounded even at low resolution.
    edge = [(-.94+i*1.88/22,1.) for i in range(23)]
    edge += [(.98,.98),(1.,.91),(1.,.75),(.99,.47),(.96,.24),(.91,.09),(.84,.025)]
    edge += [(.74-i*1.48/10,0) for i in range(11)]
    edge += [(-.84,.025),(-.91,.09),(-.96,.24),(-.99,.47),(-1.,.75),(-1.,.91),(-.98,.98)]
    b.sweep([[(i/216,v,z) for v,z in edge] for i in range(217)],LIME)


def drift_leaf(b):
    # Folded, with its long axis across X. The stalk extends behind the blade.
    rings=[]
    for k in range(10):
        u=k/9
        x=(u-.5)*.23
        w=.049*(sin(pi*u)**.7+.02)
        z=.022*(u-.3)**2+.003*sin(2*pi*u)
        rings.append([(x,-w,z+.013),(x,0,z+.005),(x,w,z+.022),
                      (x,w,z+.019),(x,0,z),(x,-w,z+.01)])
    b.sweep(rings,(.88,.29,.026))
    b.stem((-.172,0,.015),(.104,0,.016),.004,(.95,.68,.134),.26,5)


def spray_seed(b):
    b.turn(0,0,[(-.46,.008),(-.18,.25),(.08,.285),(.29,.163),(.52,.013)],LIME,6)


def bent_race(b):
    # Quarter turn. A level bed with a raised outside wall.
    rad=1.88
    for i in range(14):
        def course(r0,r1,z0,z1,m,bevel):
            rings=[]
            for j in range(4):
                phi=(i+.005+.99*j/3)*pi/28
                rings.append([(r*sin(phi),r*cos(phi)-rad,z)
                              for r,z in [(r0,z0),(r1,z0),(r1,z1),(r0,z1)]])
            b.sweep(rings,m,bevel)
        course(rad-.665,rad+.665,-.062,.12,SLATE,.009)
        for s in (-1,1):
            c=rad+s*.59
            height=.28 if s<0 else .56
            course(c-.064,c+.064,.04,height,SLATE,.009)
            course(c-.076,c+.076,height,height+.044,LIME,.006)
            course(c-.072,c+.072,height-.064,height-.045,BRASS,.003)
    for i in range(3,15,2):
        phi=i*pi/28
        r=rad+.61
        b.turn(r*sin(phi),r*cos(phi)-rad,[(.48,.117),(.63,.121),(.657,.108),(.709,.086)],LIME,7)


def escarpment(b):
    # Cliff mass with broken buttresses and a receding rock face.
    for i in range(54):
        x=rng.uniform(-8,8)
        y=rng.uniform(-1.9,2.3)
        h=(.5+.5*sin(x*.52+1.1))*3+y*.6+rng.uniform(-.9,1.1)
        w=rng.uniform(.67,2.3)
        rings=[]
        for level,sz in [(-12,2),(-4,1.16),(h-1.53,.89),(h-.37,.86),(h,.61)]:
            shift=.06*level
            rings.append([(x+shift+sz*w*cos(j*tau/6), y+.79*sz*w*sin(j*tau/6),
                level+rng.uniform(-.24,.2)) for j in range(6)])
        b.sweep(rings,INK if i%5==0 else ROOF)
    for i in range(70):
        x=rng.uniform(-8,8)
        y=rng.uniform(-1,1)
        h=(.5+.5*sin(x*.52+1.1))*3+y*.6+rng.uniform(-.3,.86)
        t=rng.uniform(.55,2.26)
        b.turn(x,y,[(h-.83,.16*t),(h+.23*t,.08*t),(h+t,.0008)],INK,5)


def viaduct(b):
    # One pointed valley arch per 5 m. Adjacent instances share a pier.
    for s in (-1,1):
        b.ashlar(s*2.265,0,-3.9,.47,1.01,7.8,STONEBLUE,0)
        b.ashlar(s*2.28,0,-.11,.50,1.22,.23,LIME,0)
        for j in range(12):
            t=j/12
            u=(j+1)/12
            a=s*2.03*(1-t*t)
            c=s*2.03*(1-u*u)
            b.prism([(a,2.93*t),(c,2.93*u),(c,3.28),(a,3.28)],0,.84,STONEBLUE)
        b.arc(0,-.46,0,2.03,s,2.93/2.03,1,LIME,.154,.15)
    b.ashlar(0,0,3.41,5,1.08,.30,LIME,0)
    for j in range(16):
        b.ashlar(-2.4+j*.316,0,3.84,.19,.83,.58,STONEBLUE,0)
    b.ashlar(0,0,4.16,5,.96,.12,STONEBLUE,0)


def citadel(b):
    def tower(x,y,z,h,r,spire=True,bright=False):
        n=8
        b.turn(x,y,[(z-4,r*1.18),(z+h*.8,r),(z+h*.82,r*1.12),
                    (z+h*.85,r*1.12),(z+h*.85,r),(z+h,r),(z+h+.15,r*1.11)],STONEBLUE,n)
        for j in range(n):
            a=j*tau/n
            cx,cy=x+r*cos(a),y+r*sin(a)
            b.turn(cx,cy,[(z-.6,r*.14),(z+h*.94,r*.078),(z+h+.58,r*.058),(z+h+.99,.005)],LIME,5)
            for k in range(2):
                az=(j+.5)*tau/n
                rr=.93*r
                low=z+h*(.48+.37*k)
                b.turn(x+rr*cos(az),y+rr*sin(az),[(low,r*.093),(low+.093*h,r*.094),(low+.134*h,.005)],
                       GLASS if (rng.random()<.31 or bright and k) else INK,5)
        if spire:
            b.turn(x,y,[(z+h,r*1.22),(z+h+.37,r*1.07),(z+h+r*3.87,.015)],ROOF,n)
            b.stem((x,y,z+h+3.6*r),(x,y,z+h+4.36*r),.034,BRASS,.3,5)
        else:
            b.turn(x,y,[(z+h,.97*r),(z+h+r*.58,.87*r),(z+h+r,.41*r),(z+h+r*1.62,.012)],ROOF,12)
    tower(.6,.7,0,7.6,1.06,True,True)
    tower(-1.74,.52,0,6,.61,True)
    tower(1.97,.47,0,4.3,.74,False)
    for i in range(7):
        tower(-2.7+i*.88,-.78,-.7,rng.uniform(3.34,5.68),rng.uniform(.2,.5),i%3!=0,i==4)
    for j in range(25):
        x,y=rng.uniform(-4.1,4.1),rng.uniform(-2.54,-1.55)
        h=rng.uniform(.84,3.03)
        r=rng.uniform(.17,.56)
        b.ashlar(x,y,h*.5-1,2*r,1,2+h,STONEBLUE,0)
        b.prism([(x-r*1.22,h),(x,h+r*1.92),(x+r*1.22,h)],y,1.12,ROOF)
        for k in [-1,1]:
            b.ashlar(x+r*k*.47,y-.51,h-.42,r*.24,.05,.2,GLASS if rng.random()<.49 else INK,0)
        if j%3:
            b.stem((x+r*.24,y,h),(x+r*.24,y,h+r*2.1),.061,ROOF)


def pennon(b):
    # Tattered folded wool. Rest coordinates are also the wind weights.
    rings=[]
    for j in range(42):
        u=j/41
        pts=[]
        for k in range(14):
            t=k/13
            x=u*(1.62-.43*sin(t*pi)**1.3+.041*sin(t*34))
            pts.append((x,.038*sin(t*10+u*8),-.525*t-.077*u))
        rings.append(pts+[(x,y+.007,z) for x,y,z in reversed(pts)])
    b.sweep(rings,(.42,.043,.023))


def loose_water(b):
    # Broken up by capillary necks. Normalised to one metre diameter.
    for i in range(6):
        a=i*2.4
        r=.51 if i==0 else rng.uniform(.096,.266)
        x,y,z=(0,0,0) if i==0 else (.39*cos(a),.39*sin(a),rng.uniform(-.24,.24))
        rings=[]
        for k in range(7):
            t=(k/6-.5)*pi
            ring=[]
            for j in range(11):
                theta=tau*j/11
                rad=(.001+cos(t))*r*(1.+.074*sin(3*theta+3*t))
                ring.append((x+rad*cos(theta),y+rad*sin(theta),z+sin(t)*r))
            rings.append(ring)
        b.sweep(rings,SLATE)


def shutter(b):
    # The lower lip of a lifting bronze sluice shutter is the pivot.
    b.ashlar(0,0,.477,.069,1.153,.954,LEAD)
    for j in range(7):
        b.ashlar(.047,(j-3)*.16,.47,.056,.152,.92,SHADE,.006)
    for z in (.025,.14,.775,.935):
        b.ashlar(0,0,z,.143,1.185,.046,BRASS,.005)
    for j in (-1,1):
        b.ashlar(0,j*.577,.48,.13,.053,.966,BRASS,.009)
        for i in range(8):
            b.stem((.081,j*.575,.05+i*.123),(.09,j*.575,.05+i*.123),.02,LIME,n=6)
        b.stem((0,j*.47,.922),(0,j*.47,1.53),.037,LEAD,n=8)


def crags(b):
    # A long asymmetric ridge with fluted spurs catching side light.
    from mathutils import noise,Vector
    rings=[]
    for i in range(141):
        x=-20+i*40/140
        ridge=2.2+6*exp(-((x+9)/4.6)**2)+2*exp(-((x+2)/3.6)**2)+5*exp(-((x-12)/6.6)**2)
        ridge+=.92*cos(x*2.25+.98)+.54*sin(x*6.8)
        crest=1.4*cos(x*.5)
        row=[]
        for j in range(16):
            v=j/15
            k=noise.noise(Vector((1.62*x,3.15*v,1.6)),noise_basis='PERLIN_ORIGINAL')
            a=x+(v-.5)*2.01+.14*k
            y=crest-6.2*(1.-v)+.86*k
            z=ridge-(1-v)*13+1.05*k
            row.append((a,y,z))
        rings.append(row)
    for i,row in enumerate(rings):
        # Continue down the far side, then along the underside.
        x=-20+i*40/140
        row.extend([(x,5,row[-1][2]-3),(x,6,-15),(x,-5,-15)])
    b.sweep(rings,STONEBLUE)


def swift(b):
    b.sweep([[(x,w*cos(k*tau/6),w*sin(k*tau/6)) for k in range(6)]
             for x,w in [(-.37,.008),(-.05,.069),(.148,.049),(.21,.003)]],INK)
    for side in (-1,1):
        b.sweep([[(-.17,0,0),(.1,0,0),(.04,0,.036)],
                 [(-.17,side*.37,.085),(.057,side*.37,.085),(.02,side*.37,.105)],
                 [(-.4,side*.731,.023),(-.388,side*.732,.025),(-.36,side*.711,.028)]],INK)
        b.stem((-.215,0,0),(-.486,side*.113,.036),.035,INK,.012,4)


def headrace(b):
    # Bed at +.12. Coping at +.501 near, +.581 far.
    from build_mill import millrace
    millrace(b, near=.43, far=.51)


if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    for part,directory in [(channel_skin,WET),(spray_seed,EVENT),(drift_leaf,WET),(bent_race,STONE),
                           (escarpment,LAND),(viaduct,LAND),(citadel,LAND),(pennon,LAND),
                           (loose_water,WET),(shutter,STONE),(crags,LAND),(swift,LAND),(headrace,STONE)]:
        if wanted and part.__name__ not in wanted:
            continue
        kit.OUT=directory
        directory.mkdir(parents=True,exist_ok=True)
        rng.seed(part.__name__)
        item=Sculpture()
        part(item)
        item.export(part.__name__)
