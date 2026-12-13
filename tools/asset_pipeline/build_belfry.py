"""Blender 4.5 | freestanding masonry, lantern, spillway and balance weight.

Use factory startup. Each GLB has an independent pivot, metre scale and one
vertex-painted mesh. X is the direction of travel, Z up, -Y towards the camera.
"""
from pathlib import Path
from math import cos, sin, pi, tau, sqrt, atan2
from random import Random
import sys

import bpy
import bmesh
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "game/art_kit/architecture/belfry"
SLATE = (.145, .177, .218)
LIME = (.31, .336, .355)
SHADE = (.048, .068, .10)
LEAD = (.060, .047, .039)
BRASS = (.62, .281, .074)
FIRE = (1., .52, .12)
EMBER = (.99, .24, .033)
MOSS = (.09, .142, .109)
rng = Random(42)


class Sculpture:
    def __init__(self):
        self.v, self.faces, self.colors, self.bevel = [], [], [], []

    def solid(self, verts, faces, color, chamfer=0):
        idx = len(self.v)
        self.v.extend(verts)
        k = rng.uniform(.79, 1.07) if color[0] < .94 else 1
        for face in faces:
            self.faces.append([idx+i for i in face])
            self.colors.append(tuple(c*k for c in color))
        self.bevel.extend([chamfer]*len(verts))

    def sweep(self, rings, color, bevel=0):
        n = len(rings[0])
        faces = []
        for j in range(len(rings)-1):
            for i in range(n):
                a, b = j*n+i, j*n+(i+1)%n
                faces.append((a,b,b+n,a+n))
        last = (len(rings)-1)*n
        faces.extend([tuple(reversed(range(n))), tuple(range(last,last+n))])
        self.solid([v for ring in rings for v in ring], faces, color, bevel)

    def prism(self, pts, y, depth, col, bevel=0):
        self.sweep([[(x,b,z) for x,z in pts] for b in (y-depth/2,y+depth/2)],col,bevel)

    def ashlar(self, x,y,z,w,d,h,col=SLATE, bevel=.015, weather=0):
        pts = [(x+i*w*.5+rng.uniform(-weather,weather),z+j*h*.5+rng.uniform(-weather,weather))
               for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))]
        self.prism(pts,y,d,col,bevel)

    def turn(self,x,y,profile,col,n=10,oval=1,rot=0):
        self.sweep([[(x+r*cos(tau*i/n+rot), y+oval*r*sin(tau*i/n+rot),z)
                      for i in range(n)] for z,r in profile],col)

    def stem(self,a,b,r,col,taper=1,n=6):
        d = (Vector(b)-Vector(a)).normalized()
        ax = d.orthogonal().normalized()
        ay = d.cross(ax)
        self.sweep([[Vector(p)+s*r*(ax*cos(i*tau/n)+ay*sin(i*tau/n)) for i in range(n)]
                    for p,s in [(a,1),(b,taper)]],col)

    def fillet(self,path,y,width,depth,color):
        rings=[]
        for i,p in enumerate(path):
            p0, p1 = path[max(i-1,0)],path[min(i+1,len(path)-1)]
            a = atan2(p1[1]-p0[1],p1[0]-p0[0])
            rings.append([(p[0]+s*width*sin(a),y+t*depth,p[1]-s*width*cos(a))
                          for s,t in ((.5,-.3),(.27,-.5),(-.27,-.5),(-.5,-.3),(-.5,.5),(.5,.5))])
        self.sweep(rings,color)

    def ring(self,x,y,z,r,t,col):
        self.fillet([(x+r*cos(i*tau/32),z+r*sin(i*tau/32)) for i in range(33)],y,t,t,col)

    def arc(self,x,y,z,r,side,h,f,col,w,depth):
        # Two-centred lancets. The apex can be lost independently on each side.
        path=[(x+side*r*(1-(i*f/16)**2),z+h*r*i*f/16) for i in range(17)]
        self.fillet(path,y,w,depth,col)

    def export(self,name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v,[],self.faces)
        mesh.update()
        paint=mesh.color_attributes.new(name="Pigment",type="FLOAT_COLOR",domain="POINT")
        for poly,color in zip(mesh.polygons,self.colors):
            for i in poly.vertices:
                paint.data[i].color=(*color,1)
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.verts.index_update()
        groups = {}
        for edge in bm.edges:
            k = self.bevel[edge.verts[0].index]
            if k: groups.setdefault(k,[]).append(edge)
        for k,edges in groups.items():
            bmesh.ops.bevel(bm,geom=edges,affect='EDGES',offset=k,segments=1,clamp_overlap=True)
        bmesh.ops.triangulate(bm,faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        # Box projected stone coordinates keep brush width constant between modules.
        uv=mesh.uv_layers.new(name="Stone")
        for p in mesh.polygons:
            axis=max(range(3),key=lambda i:abs(p.normal[i]))
            for li in p.loop_indices:
                v=mesh.vertices[mesh.loops[li].vertex_index].co
                uv.data[li].uv=(v[(axis+1)%3]*.37,v[(axis+2)%3]*.37)
        obj=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active=obj
        mesh.color_attributes.active_color=mesh.color_attributes['Pigment']
        bpy.ops.export_scene.gltf(filepath=str(OUT/(name+".glb")),use_selection=True,export_format='GLB',
            export_vertex_color='ACTIVE',export_materials='NONE',export_all_vertex_colors=True,
            export_tangents=True,export_normals=True,export_yup=True)
        print(name,len(mesh.polygons))
        bpy.data.objects.remove(obj,do_unlink=True)
        bpy.data.meshes.remove(mesh)


def pier(b):
    # Six-metre pier, top y=0 in Godot. Narrower corbelled shaft below the cornice.
    for j in range(7):
        n=6+(j%2)
        for i in range(n):
            b.ashlar((i+.5)*5.65/n-2.825,0,-.91-.47*j,5.65/n-.013,2.32+rng.uniform(-.045,.045),.464,SLATE,.022,.015)
    for z,w,d,h,col in [(-.67,5.81,2.46,.14,LIME),(-.56,5.91,2.53,.082,SHADE),
                        (-.49,5.89,2.51,.038,BRASS),(-.365,5.98,2.64,.18,SLATE),(-.238,6,2.63,.064,LIME)]:
        b.ashlar(0,0,z,w,d,h,col,min(.016,h*.2))
    for k in range(8):
        b.ashlar(-2.625+.75*k,0,-.105,.747,2.72,.205,LIME,.023,.009)
        b.ashlar(-2.625+.75*k,-1.288,-.398,.57,.135,.09,SHADE,.007)
    for x in [-2.55,-1.275,0,1.275,2.55]:
        b.turn(x,-1.165,[(-4,.15),(-1.24,.15),(-1.21,.18),(-1.15,.17),(-1.06,.19),(-.82,.244),(-.8,.22),(-.71,.26)],LIME,8)
        b.turn(x,-1.165,[(-1.118,.18),(-1.08,.18)],BRASS,10)
        b.prism([(x-.18,-.78),(x,-1.38),(x+.18,-.78)],-1.305,.095,SLATE,.009)
        b.prism([(x-.065,-.86),(x,-1.12),(x+.065,-.86)],-1.365,.034,BRASS)
    for i in range(4):
        x=-1.9125+i*1.275
        b.prism([(x-.48,-3.8),(x+.48,-3.8),(x+.48,-1.7),(x+.39,-1.39),(x,-.9),(x-.39,-1.39),(x-.48,-1.7)],-1.201,.04,SHADE)
        for s in [-1,1]:
            b.arc(x,-1.262,-1.82,.546,s,1.82,1,LIME,.067,.115)
            b.arc(x,-1.291,-1.82,.46,s,1.82,1,BRASS,.021,.037)
        b.ring(x,-1.262,-1.64,.218,.048,LIME)
        for a in range(4):
            b.ring(x+.089*cos(a*pi/2),-1.26,-1.64+.089*sin(a*pi/2),.087,.022,BRASS)
        for s in [-1,0,1]:
            b.turn(x+s*.216,-1.24,[(-3.82,.025),(-1.91,.025),(-1.845,.045)],SLATE,7)
    # Irregular pendulous ivy with folded leaves.
    for j in range(12):
        x=rng.uniform(-2.94,2.94)
        for k in range(rng.randrange(4,24)):
            x2=x+rng.uniform(-.044,.055)
            z=-.096*k
            b.stem((x,-1.395,z),(x2,-1.401,z-.12),.009,MOSS)
            u=(-1)**k*rng.uniform(.06,.16)
            b.prism([(x,-.03+z),(x+u,-.09+z),(x+1.12*u,z-.23),(x+.29*u,z-.138)],-1.421,.014,MOSS)
            x=x2


def lancet(b):
    # A single broken springer, assembled by rotating or mirroring.
    for j in range(8):
        b.turn(0,0,[(j*.625,.45),(j*.625+.595,.438),(j*.625+.62,.424)],SLATE,8,1,pi/8)
    for i in range(8):
        a=i*pi/4
        x,y=.424*cos(a),.424*sin(a)
        b.turn(x,y,[(0,.108),(3.68,.092),(3.75,.14),(3.88,.157),(4.05,.194)],LIME,7)
        b.turn(x,y,[(3.6,.108),(3.65,.113)],BRASS)
    for z,r,h,c in [(0,.78,.24,SLATE),(.24,.68,.12,LIME),(.36,.62,.16,SLATE),(.52,.58,.063,BRASS),
                    (3.98,.62,.135,LIME),(4.12,.65,.054,BRASS),(4.19,.7,.19,SLATE)]:
        b.turn(0,0,[(z,r*.91),(z+.025,r),(z+h*.82,r),(z+h,r*.94)],c,8,1,pi/8)
    for i in range(7):
        a,bx=i*.089,(i+1)*.089-.002
        # Dressed voussoirs, cracked off before the crown.
        def pt(t,r): return (3.6-(3.6+r)*(1-t*t),4.32+(4.8+r)*t)
        b.prism([pt(a,-.36),pt(a,.32),pt(bx,.32),pt(bx,-.36)],0,.82,SLATE,.012)
    for r,z,d,f,c in [(3.97,4.30,.19,.55,LIME),(3.75,4.3,.096,.63,BRASS),(3.4,4.30,.13,.578,LIME),(3.25,4.30,.075,.46,SLATE)]:
        b.arc(3.6,-.41,z,r,-1,4.8/r,f,c,d,d)
    for s in [-1,1]:
        b.turn(s*.37,-.26,[(4.36,.155),(4.8,.118),(4.83,.138),(5.4,.01)],LIME,5)
    for i in range(4):
        b.arc(1.5,-.235,2.53,1.31,-1,1.94,.84-.045*i,LIME if i%2==0 else BRASS,.085-.012*i,.13)
    b.ring(.088,-.55,4.3,.29,.042,BRASS)


def lantern(b):
    b.turn(0,0,[(0,.31),(.07,.31),(.12,.25),(.27,.24),(.32,.213),(.38,.198),(.42,.138),(.637,.12),(.75,.243),(.827,.273)],SLATE,8)
    for z,r in [(.085,.289),(.345,.219),(.581,.131),(.808,.274),(1.37,.20)]:
        b.turn(0,0,[(z,r*.92),(z+.021,r),(z+.047,r)],BRASS)
    b.turn(0,0,[(.852,.137),(.911,.173),(1.235,.15),(1.335,.095),(1.384,.029)],FIRE,7)
    b.turn(0,0,[(1.316,.22),(1.392,.195),(1.449,.109),(1.677,.026),(1.722,.002)],LEAD,8)
    for k in range(6):
        a=tau*k/6
        x,y=cos(a),sin(a)
        for za,ra,zb,rb in [(.82,.245,1.21,.216),(1.21,.216,1.482,.057),(.75,.242,1.076,.331)]:
            b.stem((x*ra,y*ra,za),(x*rb,y*rb,zb),.018,BRASS,.6)
    b.ring(0,0,1.185,.44,.016,BRASS)
    b.ring(0,0,1.185,.49,.006,BRASS)
    for i in range(12):
        a=tau*i/12
        b.stem((.44*cos(a),0,1.185+.44*sin(a)),(.535*cos(a),0,1.185+.535*sin(a)),.019,BRASS,.13)


def lip(b):
    # Carved stone rim around a circular spring. Open bore, no opaque cap.
    for i in range(14):
        a=i*tau/14
        d=tau/14-.009
        def sector(z,r):
            return [(r*cos(t),r*sin(t),z) for t in (a,a+d)]
        rings=[]
        for z,r in [(0,.56),(.065,.54),(.11,.48),(.145,.48),(.155,.52),(.213,.54),(.247,.517)]:
            rings.append(sector(z,r)+list(reversed(sector(z,.356))))
        b.sweep(rings,LIME)
        b.sweep([sector(.099,.499)+list(reversed(sector(.099,.478))),sector(.133,.499)+list(reversed(sector(.133,.478)))],BRASS)
        b.stem((.46*cos(a),.46*sin(a),.241),(.488*cos(a),.488*sin(a),.38),.049,BRASS,.05,5)


def weight(b):
    b.turn(0,0,[(.30*sin(i*pi/14),max(.001,.30*cos(i*pi/14))) for i in range(-7,8)],BRASS,16)
    for angle in [0,pi/2]:
        for i in range(24):
            v0,v1=tau*i/24,tau*(i+1)/24
            b.stem((.303*cos(v0)*cos(angle),.303*cos(v0)*sin(angle),.303*sin(v0)),
                   (.303*cos(v1)*cos(angle),.303*cos(v1)*sin(angle),.303*sin(v1)),.014,LEAD)
    b.turn(0,0,[(-.035,.299),(-.024,.312),(.024,.312),(.035,.299)],EMBER,32)


if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    OUT.mkdir(exist_ok=True,parents=True)
    wanted=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    for part in (pier,lancet,lantern,lip,weight):
        rng.seed(part.__name__)
        if not wanted or part.__name__ in wanted:
            masonry=Sculpture()
            part(masonry)
            masonry.export(part.__name__)
