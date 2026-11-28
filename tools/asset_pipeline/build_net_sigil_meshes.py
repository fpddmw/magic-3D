"""Run with Blender Python. All measurements use metres and Godot axes before export."""
import json
import math
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
FAMILIES = ROOT / 'game/art_kit/families'
LAB = ROOT / 'game/art_lab/f13_f16'
NODES = {'source':(-2.85,.62,.10), 'knot':(-.55,1.08,0),
         'crown':(2.35,1.9,-.5), 'lintel':(2.66,1.03,.16), 'sill':(2.18,.36,.75)}
EDGES = [('stem','source','knot'),('upper','knot','crown'),('middle','knot','lintel'),('lower','knot','sill')]

def blender(p):
    return (p[0],-p[2],p[1])

def mesh(name, vertices, faces, uv0, uv1, shapes):
    data = bpy.data.meshes.new(name)
    data.from_pydata([blender(p) for p in vertices], [], faces)
    data.update()
    for key, coords in [('Swatch',uv0),('PathOrder',uv1)]:
        layer = data.uv_layers.new(name=key)
        for loop in data.loops:
            u,v = coords[loop.vertex_index]
            layer.data[loop.index].uv = u,1-v
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    if shapes:
        obj.shape_key_add(name='Basis')
        for key, coords in shapes.items():
            block=obj.shape_key_add(name=key)
            for vertex,p in zip(block.data,coords):
                vertex.co=blender(p)
    return obj

def export(path):
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_texcoords=True,
                              export_animations=False, export_morph=True, export_yup=True,
                              export_materials='NONE',export_extras=True)

def edge(name, a, b):
    a,b=Vector(a),Vector(b)
    along=(b-a).normalized()
    lateral=along.cross(Vector((0,1,0))).normalized()
    up=lateral.cross(along).normalized()
    sag=.20 if name=='stem' else .13
    def center(t):
        bell=math.sin(math.pi*t)
        return a.lerp(b,t)-up*sag*bell+lateral*.12*math.sin(2*math.pi*t)*bell
    steps=160
    line=[center(i/steps) for i in range(steps+1)]
    distances=[0.]
    for p,q in zip(line,line[1:]):
        distances.append(distances[-1]+(q-p).length)
    vert,faces,uv0,uv1=[],[],[],[]
    shapes={k:[] for k in ['wide_cord','incised_line','tension']}
    def sweep(start,end,segments,strand,collar=False):
        base=len(vert)
        sides=8 if collar else 6
        for k in range(segments+1):
            f=k/segments
            t=start+(end-start)*f
            s=t*steps
            j=min(int(s),steps-1)
            path_u=(distances[j]+(s-j)*(distances[j+1]-distances[j]))/distances[-1]
            bell=math.sin(math.pi*t)
            # Open, pointed braid eyes expand near each shoulder, then lock into a binding.
            eye=math.sin(3*math.pi*t)**4
            phase=t*math.pi*7.5+strand*2*math.pi/3
            for m in range(sides+1):
                angle=2*math.pi*m/sides
                if collar:
                    profile=math.sin(math.pi*f)**.65
                    radius=(.030+.029*profile)*(1+.060*math.cos(6*math.pi*f))
                    off=up*(radius*math.cos(angle))+lateral*(radius*math.sin(angle))
                else:
                    amp=(.021+.036*eye)*(.65+.35*bell)
                    off=up*(amp*math.cos(phase)+.013*math.cos(angle))+lateral*(.72*amp*math.sin(phase)+.013*math.sin(angle))
                p=center(t)+off
                vert.append(p)
                shapes['wide_cord'].append(center(t)+off*1.85)
                shapes['incised_line'].append(center(t)+up*off.dot(up)*.29+lateral*off.dot(lateral)*1.5)
                shapes['tension'].append(a.lerp(b,t)+off)
                uv0.append((path_u*(1.2 if collar else 2.0),m/sides+(2 if collar else 0)))
                uv1.append((path_u,m/sides))
                if k and m:
                    q=base+k*(sides+1)+m
                    faces.append((q-sides-2,q-sides-1,q,q-1))
    for strand in range(3):
        sweep(0,1,steps,strand)
    bindings = [(0,.06),(.12,.027),(.90,.10)] if name=="stem" else [(.12,.045),(.85,.03),(.936,.064)]
    for t,length in bindings:
        sweep(t,t+length,20,0,True)
    obj=mesh(name,vert,faces,uv0,uv1,shapes)
    for p in obj.data.polygons:
        p.use_smooth=True

def net():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name,a,b in EDGES:
        edge(name,NODES[a],NODES[b])
    for key,p in NODES.items():
        anchor=bpy.data.objects.new(key,None)
        bpy.context.collection.objects.link(anchor)
        anchor.location=blender(p)
    export(FAMILIES/'F13_branch_net/F13_branch_net.glb')

def sigil():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sections=json.loads((ROOT/'game/assets/vfx_source/F16_sigil/stroke_sections.json').read_text())
    vert,faces,uv0,uv1,bent=[],[],[],[],[]
    for i,part in enumerate(sections):
        lines=part['lines']
        base=len(vert)
        for j,(u,left,right) in enumerate(lines):
            for k,(v,relief) in enumerate([(left-.7,0),(left+(right-left)*.14,.005),
                                         ((left+right)/2,.009),(right-(right-left)*.14,.005),(right+.7,0)]):
                x,y=(u,v) if part['axis']=='x' else (v,u)
                U,V=(x+.5)/1024,(y+.5)/1024
                X,Y=(U-.5)*1.58,(.5-V)*1.58
                vert.append((X,Y,relief))
                # Fits the front of a cylinder of radius .96 m at full weight.
                bent.append((.96*math.sin(X/.96),Y,relief+.96*(math.cos(X/.96)-1)))
                uv0.append((U,V))
                uv1.append(((i+(u-lines[0][0])/(lines[-1][0]-lines[0][0]))/len(sections),k/4))
                if j and k:
                    q=base+j*5+k
                    faces.append((q-6,q-5,q,q-1))
    mesh('SevenCuts',vert,faces,uv0,uv1,{'wrap_relic':bent})
    export(FAMILIES/'F16_sigil/F16_sigil.glb')

def reliquary():
    """Carved stone gatepost used as a physical endpoint, foot, shaft and stepped cap."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    v,f,uv=[],[],[]
    profile=[(0,.52),(.07,.52),(.09,.48),(.12,.48),(.14,.51),(.19,.49),(.24,.40),
             (.36,.375),(1.15,.31),(1.18,.34),(1.22,.34),(1.23,.38),(1.28,.38),
             (1.30,.34),(1.35,.34),(1.39,.27),(1.44,.23),(1.47,.18)]
    octagon=[(-.78,-1),(.78,-1),(1,-.78),(1,.78),(.78,1),(-.78,1),(-1,.78),(-1,-.78)]
    for j,(y,r) in enumerate(profile):
        for k,(x,z) in enumerate(octagon):
            depth=.285 if .24<=y<=1.18 else r*.72
            v.append((x*r,y,z*depth))
            uv.append((k/8,y))
            if j:
                a=(j-1)*8+k;b=(j-1)*8+(k+1)%8
                f.append((a,a+8,b+8,b))
    f.extend([tuple(range(8)),tuple(reversed(range(len(v)-8,len(v))))])
    mesh('CarvedPost',v,f,uv,uv,{})
    export(LAB/'gatepost.glb')

if __name__=='__main__':
    net()
    sigil()
    reliquary()
