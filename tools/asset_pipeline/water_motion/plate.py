"""Ray-traced form and colour studies. Run from Blender in background mode."""
import sys
from pathlib import Path
here=Path(__file__).resolve().parent
sys.path[:0]=[str(here),str(here.parent/'fire_studies')]
import bpy, numpy as np
from mathutils import Vector
import gallery,conductor,surface
from surface import root
import argparse
a=argparse.ArgumentParser()
a.add_argument('mode')
a.add_argument('finish')
a.add_argument('frames')
a.add_argument('width',type=int)
a.add_argument('samples',type=int)
a.add_argument('--side',action='store_true')
args=a.parse_args(sys.argv[sys.argv.index('--')+1:])
mode=args.mode
clay=args.finish=='clay'
s=gallery.start('jet',args.width,args.samples)
bpy.context.preferences.addons["cycles"].preferences.kernel_optimization_level="OFF"
s.cycles.use_denoising=True
s.cycles.denoising_use_gpu=False
s.render.image_settings.file_format="JPEG"
s.render.image_settings.quality=96
s.cycles.max_bounces=7
s.cycles.transmission_bounces=6
s.cycles.transparent_max_bounces=4
s.cycles.sample_clamp_indirect=8
s.view_settings.look='AgX - Medium High Contrast'
s.render.film_transparent=False
s.view_layers[0].use_pass_z=False
if mode=='figure':
    actor=conductor.make_actor()
    actor.rotation_mode="XYZ"; actor.rotation_euler.z=-1.22
    actor.location.x=-2.65
    actor.location.y=-.45
def place(target,w):
    c=s.camera
    shift=Vector((-.81,-.76,.38) if args.side else (.13,-1.14,.103))
    c.location=Vector(target)+shift*w
    c.rotation_euler=(-shift).to_track_quat('-Z','Y').to_euler()
    c.data.lens=shift.length*36
if mode=='lift' or mode.startswith('lab_lift'):place((.04,0,.97),4.87)
elif mode=='burst':place((.06,0,.38),2.26)
elif mode=='fan':place((.73,0,1.92),10.05)
elif mode.startswith('lab'):place((0,0,1.04),4.56)
else:place((.72,0,1.46),8.42)
def material(name,rgb,rough):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=(*rgb,1)
    bs.inputs['Roughness'].default_value=rough
    return m,bs
def env():
    tree=s.world.node_tree
    bg=tree.nodes.get('Background')
    bg.inputs[0].default_value=(.12,.16,.22,1)
    if clay or args.finish=="night":return
    N=tree.nodes.new
    link=tree.links.new
    d=N('ShaderNodeTexCoord').outputs['Normal']
    sep=N('ShaderNodeSeparateXYZ')
    link(d,sep.inputs[0])
    noise=N('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value=4.7
    noise.inputs['Detail'].default_value=6.
    noise.inputs['Distortion'].default_value=.34
    link(d,noise.inputs[0])
    def op(o,x,y):
        m=N('ShaderNodeMath')
        m.operation=o
        link(x,m.inputs[0])
        if isinstance(y,float):m.inputs[1].default_value=y
        else:link(y,m.inputs[1])
        return m.outputs[0]
    value=op('ADD',op('MULTIPLY',sep.outputs[2],-.7),op('MULTIPLY',noise.outputs[0],.94))
    ramp=N('ShaderNodeValToRGB')
    r=ramp.color_ramp
    r.elements.remove(r.elements[1])
    r.elements[0].color=(.008,.016,.04,1)
    for h,c in [(.295,(.018,.065,.134)),(.44,(.114,.207,.39)),(.525,(.46,.63,.8)),(.575,(2.2,1.94,1.39)),(.6,(.76,1.01,1.36)),(.71,(.092,.33,.56)),(.84,(.046,.11,.24)),(.91,(1.86,2.67,3.11)),(1.,(.2,.41,.68))]:
        r.elements.new(h).color=(*c,1.)
    link(value,ramp.inputs[0])
    link(ramp.outputs[0],bg.inputs[0])
env()
def build(name,p,f,water):
    mesh=bpy.data.meshes.new(name)
    mesh.vertices.add(len(p))
    mesh.vertices.foreach_set('co',np.ascontiguousarray(p,dtype='f').ravel())
    mesh.loops.add(f.size)
    mesh.loops.foreach_set('vertex_index',np.ascontiguousarray(f,dtype='i').ravel())
    mesh.polygons.add(len(f))
    mesh.polygons.foreach_set('loop_start',np.arange(len(f),dtype='i')*3)
    mesh.polygons.foreach_set('use_smooth',np.ones(len(f),dtype='?'))
    mesh.update()
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(water)
    return obj

water,bs=material('Earthenware',(.52,.52,.52),.49)
if not clay:
    water,bs=material('Sunlit water',(.67,.943,.995),.034)
    bs.inputs['Transmission Weight'].default_value=.933
    bs.inputs['IOR'].default_value=1.333
    bs.inputs['Coat Weight'].default_value=.27
    bs.inputs['Coat Roughness'].default_value=.032
    bs.inputs['Emission Color'].default_value=(.004,.037,.067,1)
    bs.inputs['Emission Strength'].default_value=.74
    tree=water.node_tree
    vol=tree.nodes.new('ShaderNodeVolumeAbsorption')
    vol.inputs[0].default_value=(.073,.76,.912,1.)
    vol.inputs[1].default_value=4.24
    tree.links.new(vol.outputs[0],tree.nodes.get('Material Output').inputs['Volume'])
slate=gallery.shader("Tide",(.004,.012,.028),(.042,.063,.081),.21,.38,4.,.075)
bpy.ops.mesh.primitive_cylinder_add(vertices=96,radius=24,depth=.55,location=(0,0,-.55/2))
bpy.context.object.data.materials.append(slate)
gallery.light('day',(.80,.92,1),525,(-4,-3,6),4,(0,0,.1))
gallery.light('break',(1,.91,.74),1400,(2,4,4.2),1.6,(0,0,.6))
gallery.light('slit',(.63,.82,1),390,(-3.6,2,2.32),2.6,(0,0,.6)).data.shape='RECTANGLE'
out=root/'plates'/(mode+'_'+args.finish+('_side' if args.side else ''))
out.mkdir(exist_ok=True,parents=True)
frames=range(*map(int,args.frames.split(':'))) if ':' in args.frames else map(int,args.frames.split(','))
for i in frames:
    s.frame_set(i)
    p,f=surface.sample(mode,i)
    obj=build('Lagrangian',p,f,water)
    if args.finish=='sculpture':
        bpy.ops.wm.save_as_mainfile(filepath=str(out/f'{i:04}.blend'),compress=True)
    s.render.filepath=str(out/f'{i:04}.jpg')
    bpy.ops.render.render(write_still=True)
    bpy.data.meshes.remove(obj.data)
