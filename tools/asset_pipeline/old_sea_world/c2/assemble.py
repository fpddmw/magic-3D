"""Build the C2 study in Blender. Run with --factory-startup -b -P assemble.py."""
import sys
from pathlib import Path
import bpy

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[3]
LAB=ROOT/'game/art_lab/old_sea/c2'
sys.dont_write_bytecode=True
sys.path[:0]=[str(HERE),str(HERE.parent/'c1')]

from build import group
from atelier import V, GRIP, bpos, X, Y, Z
import portrait
import staff
import hands
import figure
import skirts
import mantle
import sleeves


def make():
    scene=portrait.make()
    hands.make(group("06 | Hands"))
    figure.make(group("07 | Fitting forms"),group("08 | Boots"))
    skirts.make(group("09 | Robes"))
    mantle.make(group("10 | Stola"))
    sleeves.make(group("11 | Sleeves"))
    forms=bpy.data.collections['07 | Fitting forms']
    forms.hide_render=forms.hide_viewport=True
    prop=group('12 | Shared staff')
    staff.make(prop)
    for obj in prop.objects:
        obj.location=bpos((GRIP.x,GRIP.y,0))
    return scene,prop


def studio(scene):
    rig=group('15 | Atelier')
    def area(name,pos,color,energy,size):
        light=bpy.data.lights.new(name,'AREA')
        light.shape='DISK'
        light.size=size
        light.energy=energy
        light.color=color
        o=bpy.data.objects.new(name,light)
        rig.objects.link(o)
        o.location=pos
        o.rotation_euler=(V((0,0,1.05))-o.location).to_track_quat('-Z','Y').to_euler()
        o.hide_set(True)
    area("Morning",(-2.57,-3.22,4.48),(1,.9,.78),405,2.6)
    area("Oculus",(.61,-3,2.31),(1,.99,.97),52,.43)
    area("Bounce",(2.48,-2.8,1.82),(.7,.85,1),175,2.72)
    area("Sun",(-2.32,2.07,3.37),(1,.75,.5),603,1.11)
    area("Water",(2.1,1.45,2.5),(.68,.79,1),380,1.64)
    world=scene.world=bpy.data.worlds.new("Littoral")
    world.use_nodes=True
    bg=world.node_tree.nodes['Background']
    bg.inputs[0].default_value=(.118,.16,.208,1.)
    bg.inputs[1].default_value=.48
    scene.render.engine='CYCLES'
    scene.cycles.samples=40
    scene.cycles.max_bounces=3
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1120
    scene.render.resolution_y=1840
    scene.render.resolution_percentage=100
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.view_settings.exposure=-.45
    cam=bpy.data.cameras.new('Figure')
    cam.lens=83
    cam.sensor_fit='VERTICAL'
    cam.clip_start=.006
    cam.clip_end=50
    ob=bpy.data.objects.new('Figure',cam)
    rig.objects.link(ob)
    target=V((-.05,0,.88))
    ob.location=target+V((-.34,-1,.035)).normalized()*6.6
    ob.rotation_euler=(target-ob.location).to_track_quat('-Z','Y').to_euler()
    scene.camera=ob
    ob.hide_set(True)
    for view in (a for a in bpy.context.screen.areas if a.type=='VIEW_3D'):
        space=view.spaces.active
        space.overlay.show_overlays=False
        space.shading.color_type='MATERIAL'
        space.clip_start=.002
        space.clip_end=55
        space.region_3d.view_distance=3.4
        space.region_3d.view_location=target
        space.region_3d.view_rotation=ob.rotation_euler.to_quaternion()


def export(path,objects,animated=False):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.export_scene.gltf(filepath=str(LAB/path),export_format='GLB',use_selection=True,
        export_apply=True,export_yup=True,export_normals=True,export_texcoords=False,
        export_animations=animated,export_skins=animated,export_materials='EXPORT',
        export_cameras=False,export_lights=False,export_morph=False,export_extras=False,
        export_animation_mode='ACTIONS',export_anim_slide_to_zero=True,
        export_optimize_animation_size=True,export_force_sampling=True,
        export_rest_position_armature=True,export_frame_range=False)

def publish():
    import binding
    import movement
    LAB.mkdir(exist_ok=True,parents=True)
    scene,prop=make()
    pieces=list(prop.objects)
    for obj in pieces:
        obj.location=(0,0,0)
    export('OldSeaStaff.glb',pieces)
    for obj in pieces:
        obj.location=bpos((GRIP.x,GRIP.y,0))
    print('Binding the figure',flush=True)
    rig=binding.model(scene,group('13 | Weight study'),prop)
    # Grip origin in the rest file and the viewer is the centre of the palm.
    bpy.context.view_layer.update()
    for obj in pieces:
        before=obj.matrix_world.copy()
        obj.parent=rig
        obj.parent_type='BONE'
        obj.parent_bone='StaffGrip'
        obj.matrix_world=before
    print('Keying the study',flush=True)
    movement.clips(scene,rig)
    studio(scene)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=rig
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'FemaleMage.blend'),compress=True)
    # Retain the smooth control models in the file. The full-height preview
    # uses the C1 control surface at its existing level of refinement.
    visible=[o for o in scene.objects if o.type=='MESH' and o.get('deform')
             and not o.name.startswith('Fit.')]
    for obj in visible:
        if obj.name.startswith(('Hair.','Face','Brows','Lids')):
            for m in list(obj.modifiers):
                if m.type=='SUBSURF':
                    obj.modifiers.remove(m)
    export('FemaleMage.glb',[rig]+visible,True)

if __name__=='__main__':
    publish()

