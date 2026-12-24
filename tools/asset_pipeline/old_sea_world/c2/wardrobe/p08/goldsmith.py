"""Blender 4.5. Centred, metres, Z up. Keep the ferrule at the origin.
The two brooch axes are X and Z. -Y is the visible side of the engraving.
"""
import bpy
import bmesh
from math import cos,sin,pi,sqrt
from mathutils import Vector
from pathlib import Path
import sys

out=Path(sys.argv[sys.argv.index('--')+1])
out.mkdir(exist_ok=False,parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system='METRIC'
materials={}
for name, rgb, metal, rough in [
    ("Olivewood",(.060,.025,.016),.08,.38),
    ("Gold",(.84,.45,.105),.85,.3),
    ("Electrum",(.99,.70,.30),.84,.25),
    ("Incision",(.19,.063,.02),.58,.41),
    ("Sapphire",(.017,.128,.28),.26,.20),
    ("Pearl",(.92,.81,.65),.24,.31)]:
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    surf=mat.node_tree.nodes.get('Principled BSDF')
    surf.inputs['Base Color'].default_value=(*rgb,1)
    surf.inputs['Roughness'].default_value=rough
    surf.inputs['Metallic'].default_value=metal
    mat.diffuse_color=(*rgb,1)
    materials[name]=mat


def group(name):
    global coll
    coll=bpy.data.collections.new(name)
    scene.collection.children.link(coll)


def skin(name,mat,rings,smooth=True,cap=True):
    n=len(rings[0])
    verts=[(x/1000,-z/1000,y/1000) for row in rings for x,y,z in row]
    faces=[]
    for i in range(len(rings)-1):
        for j in range(n):
            a=i*n+j
            b=i*n+(j+1)%n
            faces.append((a,b,b+n,a+n))
    if cap:
        faces.extend([tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))])
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    uv=mesh.uv_layers.new(name='Goldsmith')
    for p in mesh.polygons:
        p.use_smooth=smooth and p.index<n*(len(rings)-1)
        for loop in p.loop_indices:
            i=mesh.loops[loop].vertex_index
            u=(i%n)/n
            if u==0 and p.index%n==n-1:u=1
            uv.data[loop].uv=(u,(i//n)/(len(rings)-1))
    mesh.materials.append(materials[mat])
    mesh.update()
    ob=bpy.data.objects.new(name,mesh)
    coll.objects.link(ob)
    return ob


def turn(name,mat,profile,n=32,cx=0,cz=0):
    angles=[2*pi*i/n for i in range(n)]
    return skin(name,mat,[[(cx+r*cos(a),y,cz+r*sin(a)) for a in angles] for y,r in profile])


def wire(name,mat,pts,r,n=8):
    v=list(map(Vector,pts))
    along=Vector((0,0,1))
    rings=[]
    for i,x in enumerate(v):
        t=(v[min(i+1,len(v)-1)]-v[max(i-1,0)]).normalized()
        if abs(t.dot(along))>.98:along=Vector((1,0,0))
        side=t.cross(along).normalized()
        along=side.cross(t).normalized()
        w=r[i] if isinstance(r,list) else r
        rings.append([x+w*(cos(2*pi*j/n)*side+sin(2*pi*j/n)*along) for j in range(n)])
    skin(name,mat,rings)


def loop(name,mat,x,y,z,r,wire_r=0.48,n=40):
    wire(name,mat,[(x+r*cos(2*pi*j/n),y+r*sin(2*pi*j/n),z) for j in range(n+1)],wire_r)


def seal(x,y,z,r,mat):
    skin("Bead",mat,[[(x+r*sin(pi*j/9)*cos(2*pi*i/12),y+r*cos(pi*j/9),
                     z+r*sin(pi*j/9)*sin(2*pi*i/12)) for i in range(12)] for j in range(1,9)])


group('Staff')
turn("Oiled ash","Olivewood",[(4,9.6),(47,9.9),(580,10.21),(910,10.6845),
    (1195,10.6845),(1380,10.2),(1445,10.2)])
turn("Heel","Gold",[(0,8),(.4,10),(2,11.35),(4.8,11.4),(6,10.9),(7,10.6),(30,10.6),
     (32,11.35),(34,11.4),(35,10.6),(36,10.2)])
turn("Gorget","Gold",[(1421,10.3),(1422,11.7),(1424,11.8),(1425,11),(1439,11.3),
     (1443,12.5),(1446,12.5),(1452,10.4),(1463,11.3),(1472,13.8),(1476,10.8)])
for y,r in [(5,11),(27,10.8),(36,10.5),(1427,11.4),(1438,11.6),(1444,12.7)]:
    turn("Turned rim","Electrum",[(y-1.3,r-.6),(y-.9,r+.5),(y,r+.86),(y+.9,r+.5),(y+1.3,r-.55)])
for y in [11,1430,1436]:
    turn("Niello","Incision",[(y-.8,10.55),(y-.5,11.45),(y+.5,11.45),(y+.8,10.55)])
for y in [13,1432]:
    wire("Wave","Electrum",[(11.27*cos(a),y+1.9*sin(8*a),11.27*sin(a)) for a in [i*pi/64 for i in range(129)]],.4,6)

# Staggered rings cut against alternating facets. The tip and base meet the bezel.
stones=[(1464,3),(1481,14),(1501,23.3),(1526,28.1),(1545,26.8),(1567,20.4),(1588,9.9),(1602,.65)]
rings=[]
for i,(y,r) in enumerate(stones):
    row=[]
    for j in range(12):
        a=(j+(i%2)*.5)*pi/6
        row.append((r*cos(a),y,.76*r*sin(a)))
    rings.append(row)
jewel=skin("Sea glass","Sapphire",rings,False)
mod=jewel.modifiers.new('Crown cuts','TRIANGULATE')
bpy.context.view_layer.objects.active=jewel
bpy.ops.object.modifier_apply(modifier=mod.name)
for s in (-1,1):
    wire("Bezel","Gold",[(s*r,y,0) for y,r in stones],2.25,12)
    # Two concave leaves carry the stone. Ridges grow from the neck and bend out to the points.
    for f in (-1,1):
        rows=[]
        vein=[]
        rad=[]
        for i in range(33):
            t=i/32
            y=1448+90*t
            fat=sin(pi*(.13+.87*t))**.85
            x=5.2+30*(t*t*(3-2*t))
            z=6+7.8*sin(pi*t)-5*t
            width=10.6*fat+.22
            row=[]
            for j in range(16):
                a=j*pi/8
                u=cos(a)
                thick=(3.4*sin(a)+3.2*max(0,1-abs(u)*1.9))*fat
                row.append((s*(x+u*width),y-5*u*fat,f*(z-4*u*fat+thick)))
            rows.append(row)
            vein.append((s*x,y,f*(z+6.3*fat)))
            rad.append(.18+.86*fat)
        skin("Folded laurel","Gold",rows)
        wire("Chased rib","Electrum",vein,rad)
turn("Crown","Electrum",[(1599,2.7),(1600,4.6),(1602,4.4),(1604,3.2),(1606,.5)],20)


group('Pendant')
seal(0,0,0,2.85,"Gold")
loop("Link","Electrum",0,-4,0,2.8,.59,16)
turn("Pendent cup","Gold",[(-10.4,2.1),(-8,2.65),(-7,1.2)],16)
turn("Teardrop","Pearl",[(-20,.65),(-19.2,2.12),(-17.9,2.97),(-16.3,3.19),
     (-14,2.8),(-10,1.48),(-9,.88)],20)

group('Fibula')
loop('Outer wire','Electrum',0,0,0,24.8,.83,64)
loop('Engraved border','Incision',0,0,.05,22.7,.6,64)
loop('Beaded border','Gold',0,0,.5,21.3,.52,64)
for i in range(16):
    a=2*pi*i/16
    x,y=cos(a),sin(a)
    seal(19.6*x,19.6*y,.75,.86,'Electrum')
    path=[(x*(6+t*11.5)-y*sin(t*pi)*2.1,y*(6+t*11.5)+x*sin(t*pi)*2.1,.65+sin(t*pi)*1.15) for t in [u/10 for u in range(11)]]
    wire("Floret",'Electrum' if i%2==0 else 'Gold',path,[.18+sin(pi*j/10)*.98 for j in range(11)],8)
loop("Seat","Electrum",0,0,1.3,6.2,1.05)
seal(0,0,1.1,5.4,'Sapphire')

bpy.ops.wm.save_as_mainfile(filepath=str(out/'Goldsmith.blend'),compress=True)
for c in ['Staff','Pendant','Fibula']:
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.data.collections[c].objects:
        o.select_set(True)
        bpy.context.view_layer.objects.active=o
    bpy.ops.object.join()
    bpy.context.object.name=c
    bpy.ops.export_scene.gltf(filepath=str(out/(c+'.glb')),use_selection=True,export_format='GLB',
        export_animations=False,export_apply=True,export_yup=True,export_extras=True)
