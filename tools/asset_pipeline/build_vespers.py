"""Blender 4.5. Metre-scale portable carvings, a course of masonry and a pen nib.
Run with --background --factory-startup --python. No layout or magic inputs.
"""
from math import cos, sin, tau, pi
from pathlib import Path
import sys
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_belfry as kit

ART = Path(__file__).resolve().parents[2] / "game/art_kit"
DARK = (.045, .065, .101)
GLAZE = (.062, .182, .225)
LIMESTONE = (.51, .47, .35)
ASH = (.235, .269, .298)
GOLD = (.8, .395, .095)
BRONZE = (.404, .185, .07)


def carving(b, long):
    # Distinct cuts share a relief grammar; the CG and collision hull are derived at import.
    outline = ([(-.23,-.27),(.14,-.27),(.265,-.095),(.306,.118),(.128,.317),
                (-.125,.333),(-.312,.17),(-.331,-.03)] if not long else
               [(-.14,-.36),(.13,-.36),(.216,-.24),(.292,.245),(.182,.354),
                (-.151,.348),(-.246,.31),(-.236,-.072)])
    b.prism(outline,0,.32,ASH,.026)
    b.prism([(x*.91,z*.93) for x,z in outline],0,.348,LIMESTONE,.013)
    b.prism([(x*.865,z*.875) for x,z in outline],0,.363,DARK,.009)
    for side in [-1,1]:
        def point(t,r):
            return (r*cos(t),r*sin(t)+.025)
        def inset(ps, level, col, bevel=0):
            b.prism(ps,side*level,.013,col,bevel)
        def disc(r,depth,c,n=16):
            inset([point(tau*i/n,r) for i in range(n)],depth,c,.002)
        R=.169 if long else .216
        for r,depth,c in [(R*1.06,.184,BRONZE),(R,.193,LIMESTONE),(.92*R,.20,GLAZE)]:
            disc(r,depth,c)
        n=6 if long else 8
        for i in range(n):
            a=pi*.5+i*tau/n
            v=1.56 if long and i%3==0 else 1
            inset([point(a,.05),point(a+.213,R*.52),point(a,v*R*.86),point(a-.21,R*.52)],.211,LIMESTONE,.002)
            inset([point(a,.056),point(a+.11,R*.5),point(a,.78*R*v),point(a-.11,R*.5)],.219,GOLD)
            t=a+pi/n
            inset([point(t,.64*R),point(t+.082,.74*R),point(t,.84*R),point(t-.082,.74*R)],.21,BRONZE)
        disc(.062,.222,GOLD,10)
        disc(.04,.23,DARK,8)
        for i in range(4):
            a=i*pi/2
            inset([point(a,.034),point(a+.785,.01),point(a+1.57,.034),(0,.025)],.24,GOLD)


def sill(b):
    b.ashlar(0,0,-.412,1.19,1.33,.53,DARK,.022)
    b.ashlar(0,0,-.084,1.195,1.58,.168,ASH,.019)
    b.ashlar(0,0,-.19,1.191,1.485,.047,BRONZE,.01)
    b.ashlar(0,0,-.258,1.18,1.43,.077,ASH,.012)
    b.ashlar(0,0,-.665,1.197,1.49,.088,ASH,.013)
    for x in (-.602,-.302,-.002,.298):
        for s in (-1,1):
            a=x+.15
            b.stem((a,-.679,-.351),(a+s*.147,-.677,-.486),.02,ASH,.62,5)
            b.stem((a,-.679,-.6),(a+s*.147,-.677,-.486),.016,ASH,.72,5)
        b.prism([(a-.034,-.48),(a,-.424),(a+.034,-.48),(a,-.536)],-.693,.036,BRONZE,.004)


def nib(b):
    # x = normalised arclength; exported y = signed offset, z = depth.
    for k,(start,end,offset,thickness) in enumerate([(0,1,0,.37),(.15,.88,.51,.087),(.02,.58,-.44,.051)]):
        rings=[]
        for i in range(41):
            t=i/40
            u=start+(end-start)*t
            w=.001+thickness*sin(pi*t)**.66*(1.38-.87*t)
            a=offset*(1+.32*sin(t*5.6))+.124*sin(u*6.28+k)
            rings.append([(u,z,a+d*w) for z,d in [(-.004,-1),(-.004,1),(.004,1),(.004,-1)]])
        b.sweep(rings, [LIMESTONE,GOLD,BRONZE][k])


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,build in (("rosette",lambda b: carving(b,False)),("finial",lambda b:carving(b,True)),
                       ("sill",sill),("split_nib",nib)):
        kit.OUT = ART / ("C_dynamics/rigid_motion" if build==nib else "A_carriers/props/vespers")
        kit.OUT.mkdir(parents=True,exist_ok=True)
        mesh=kit.Sculpture()
        build(mesh)
        mesh.export(name)
