"""Blender 4.5. Watermill parts, channels and swept water sections.
The flume runs along local X. Mill wheel origin is the bearing axis.
"""
import sys
from pathlib import Path
from math import sin, cos, pi, tau
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_belfry as kit
from build_belfry import Sculpture, rng, SLATE, BRASS, SHADE, LIME, LEAD, MOSS

OAK = (.204, .077, .025)
ASH = (.375, .195, .092)
IRON = (.031, .042, .059)
PATINA = (.064, .209, .195)


def millwheel(b):
    def pt(a, r, y):
        return r*cos(a), y, r*sin(a)

    def rim(r, width, y, thick, col, count=32):
        for i in range(count):
            a = i*tau/count
            end = (i+1)*tau/count
            b.prism([(rad*cos(t),rad*sin(t))
                     for t,rad in [(a,r),(end,r),(end,r+width),(a,r+width)]],
                    y,thick,col,.005)

    for y in [-.325,.325]:
        rim(.799,.153,y,.081,OAK)
        rim(.917,.024,y,.10,BRASS)
        rim(.802,.012,y,.107,PATINA)
        for i in range(10):
            t=i*tau/10
            pts=[(.09,-.044),(.77,-.038),(.855,-.082),(.905,0),(.855,.082),(.77,.038),(.09,.044)]
            b.prism([(u*cos(t)-v*sin(t),u*sin(t)+v*cos(t)) for u,v in pts],y,.064,ASH,.007)
            b.stem(pt(t,.175,y-.041),pt(t,.739,y-.041),.009,BRASS)
            b.stem(pt(t,.84,y-.074),pt(t,.84,y+.074),.036,BRASS,n=8)
            b.stem(pt(t+.112,.31,y),pt(t+.316,.545,y),.018,IRON)
            b.stem(pt(t+tau/10-.112,.31,y),pt(t+.316,.545,y),.018,IRON)
        b.ring(0,y,0,.53,.035,BRASS)
        b.ring(0,y,0,.29,.035,BRASS)
    for i in range(20):
        a=i*tau/20
        # Canted paddles with riveted iron shoes and alternating wood grain.
        def blade(r,s):
            return (r*cos(a)-s*sin(a),r*sin(a)+s*cos(a))
        b.prism([blade(r,s) for r,s in [(.766,.09),(1.073,-.042),(1.065,.001),(.787,.139)]],
                0,.598,ASH if i%3 else OAK,.01)
        b.stem(pt(a-.018,1.048,-.338),pt(a-.018,1.048,.338),.029,BRASS,n=5)
        b.stem(pt(a+.11,.8,-.38),pt(a+.11,.8,.38),.022,IRON)
    for a,bx,r,c in [(-.48,.48,.178,OAK),(-.448,-.38,.19,BRASS),(-.42,-.40,.224,IRON),
                     (-.51,-.43,.11,BRASS),(-.533,-.48,.065,PATINA)]:
        b.stem((0,a,0),(0,bx,0),r,c,n=10)
    for i in range(7):
        t=tau*i/7
        b.stem(pt(t,.15,-.45),pt(t,.15,-.49),.02,BRASS)


def millrace(b, near=.25, far=.42):
    # Two-metre open channel. The coping top is h+.071 above the origin.
    for i in range(4):
        x=.25+.5*i
        b.ashlar(x,0,.035,.499,1.265,.17,SLATE,.017)
        for side in (-1,1):
            h=near if side<0 else far
            b.ashlar(x,side*.58,h/2+.048,.496,.13,h,SLATE,.013)
            b.ashlar(x,side*.58,h+.05,.498,.156,.042,LIME,.008)
            b.ashlar(x,side*.58,h-.006,.498,.148,.017,BRASS,.003)
            if i%2==0:
                b.ashlar(x-.18,side*.612,h/2+.045,.082,.15,h+.067,LEAD,.007)
                b.stem((x-.18,side*.68,h*.57),(x-.18,side*.708,h*.57),.036,BRASS,n=6)


def millgate(b):
    # An upstream portico with bars, a dark passage and a gilded flood mark.
    for side in [-1,1]:
        x=.31
        for i in range(4):
            b.ashlar(x,side*.69,.18+i*.342,.61,.23,.331,SLATE,.015)
        b.ashlar(x,side*.69,1.35,.78,.38,.135,LIME,.021)
        for i in range(3):
            b.ashlar(.44,side*.832,.61+i*.155,.17,.04,.028,BRASS,.005)
        b.stem((.615,side*.61,.12),(.615,side*.61,1.34),.074,LEAD,n=8)
    for i in range(9):
        a=tau*i/18
        d=tau/18-.006
        b.sweep([[(x,r*cos(t),1.39+r*sin(t)) for r,t in [(.57,a),(.83,a),(.83,a+d),(.57,a+d)]]
                 for x in (0,.644)],LIME if i==4 else SLATE,.01)
    b.ashlar(.05,0,.93,.18,1.16,1.99,(.008,.012,.019))
    for i in range(-3,4):
        b.stem((.53,i*.159,.44),(.53,i*.159,1.95),.023,LEAD,n=6)
    b.ashlar(.544,0,.72,.088,1.22,.073,BRASS,.01)
    for i in range(2):
        b.ring(.33,-.817,.93,.171+i*.064,.018,BRASS)


def bearing(b):
    b.stem((0,-.18,0),(0,.96,0),.135,IRON,n=10)
    b.stem((0,.298,0),(0,.46,0),.21,BRASS,n=8)
    for s in [-1,1]:
        b.stem((s*.6,.818,-.83),(0,.363,-.008),.082,OAK,n=5)
        b.stem((s*.735,.82,.814),(0,.363,0),.069,IRON,n=5)
        b.ashlar(s*.64,.766,-.84,.23,.22,.24,LEAD)


def section(b):
    # Closed sweep with shoulders and shallow flutes. Radial coordinates
    # are preserved in the imported mesh, along with both end sections.
    rings=[]
    for j in range(97):
        ring=[]
        for i in range(40):
            t=tau*i/40
            w=cos(t)
            y=sin(t)
            r=1+.031*cos(t*9+.35*sin(j*.16))+.019*cos(t*19+j*.12)
            ring.append((j/96,w*r,y*r))
        rings.append(ring)
    b.sweep(rings,LIME)


def millpond(b):
    b.sweep([[(-11,y,0),(-11,y,-.47),(11,y,-.47),(11,y,0)] for y in [-6.8,9.5]],SLATE)


def spindrift(b):
    # Each closed lance has a distinct phase carried by its vertex colour.
    for i in range(108):
        a=rng.uniform(0,tau)
        r=rng.uniform(.065,.57)
        x,y=r*cos(a),r*sin(a)
        w=rng.uniform(.005,.021)
        phase=(i+.5)/108
        b.turn(x,y,[(-w,.001),(0,w),(.06,.0005)],(1,phase,r),4)


if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    root = kit.OUT
    for part in (millwheel,millrace,millgate,bearing,section,millpond,spindrift):
        if wanted and part.__name__ not in wanted:
            continue
        kit.OUT=root
        if part in (section,millpond):
            kit.OUT=root.parents[1]/"A_carriers"/"water"
        if part==spindrift:
            kit.OUT=root.parents[1]/"D_events"/"D02_water_spray"
        kit.OUT.mkdir(parents=True,exist_ok=True)
        rng.seed(part.__name__)
        item=Sculpture()
        part(item)
        item.export(part.__name__)
