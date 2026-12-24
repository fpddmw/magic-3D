"""Bake a compact FLIP source in Blender. SI units, z up. Bake data and liquid mesh separately."""
import bpy
from math import sin, cos
from pathlib import Path
import sys
from mathutils import Vector
root = Path(__file__).resolve().parents[3] / ".local/water_motion"
name,res,steps=sys.argv[sys.argv.index('--')+1:]
out=root/name
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.render.fps=60
s.frame_end=int(steps)
bpy.ops.mesh.primitive_cube_add(size=1,location=(0,0,1.02))
domain=bpy.context.object
domain.dimensions=(3.36,2.24,2.04)
bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
d=domain.modifiers.new('Basin','FLUID')
d.fluid_type='DOMAIN'
bpy.context.view_layer.update()
p=d.domain_settings
p.domain_type='LIQUID'
p.cache_directory=str(out)
p.cache_type='MODULAR'
p.resolution_max=int(res)
p.cache_frame_end=s.frame_end
p.timesteps_max=5
p.time_scale=.67
p.use_mesh=True
p.mesh_scale=2
p.mesh_particle_radius=1.6
p.mesh_smoothen_pos=2
p.mesh_smoothen_neg=2
p.use_speed_vectors=True
p.simulation_method="FLIP"
p.flip_ratio=.967
def source(position,scale,v,stop):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=26,ring_count=14,location=position)
    obj=bpy.context.object
    obj.scale=scale
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=obj.modifiers.new('Source','FLUID')
    mod.fluid_type='FLOW'
    bpy.context.view_layer.update()
    f=mod.flow_settings
    f.flow_type='LIQUID'
    f.flow_behavior='INFLOW'
    f.use_initial_velocity=True
    f.velocity_factor=0.
    f.velocity_coord=v
    f.surface_distance=0.
    f.use_plane_init=False
    f.subframes=2
    f.use_inflow=True
    f.keyframe_insert(data_path='use_inflow',frame=1)
    f.use_inflow=False
    f.keyframe_insert(data_path='use_inflow',frame=stop)
    obj.hide_render=True
    return obj
if name.startswith("burst"):
    source((-.14,.0,.91),(.19,.17,.18),(1.3,.21,-5.8),6)
    source((.09,.02,.15),(.36,.32,.095),(-.2,0,.05),3)
else:
    source((-.6,.06,.13),(.15,.21,.105),(2.47,-.23,5.81),30)
    source((-.05,.04,.14),(.14,.22,.112),(-.94,-.18,4.45),21)
bpy.ops.object.select_all(action='DESELECT')
domain.select_set(True)
bpy.context.view_layer.objects.active=domain
s.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'basin.blend'),compress=True)
assert bpy.ops.fluid.bake_data()=={'FINISHED'}
assert bpy.ops.fluid.bake_mesh()=={'FINISHED'}
bpy.ops.wm.save_as_mainfile(filepath=str(out/'liquid.blend'),compress=True)
