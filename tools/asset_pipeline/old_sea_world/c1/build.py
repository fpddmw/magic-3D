"""Build the editable Old Sea C1 bust and its glTF preview in Blender."""
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
from sculpt import V, MM, material
import head
import gaze
import waves
import planes


def group(label):
    c = bpy.data.collections.new(label)
    bpy.context.scene.collection.children.link(c)
    return c


def make():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system='METRIC'
    scene.unit_settings.length_unit='MILLIMETERS'
    skin = group('01 | Sculpture')
    eyes = group('02 | Eyes')
    clay=material('Porcelain',(.66,.62,.56))
    eye=material('Globe',(.72,.69,.64),.42)
    face=head.sculpt().finish('Face',clay,skin,warp=head.features)
    planes.refine(face)
    for sign,suffix in [(-1,'.R'),(1,'.L')]:
        x,y,z=head.EYE
        bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=1,
                                             location=(sign*x*MM,-y*MM,z*MM))
        o=bpy.context.object
        o.scale=head.RAD*MM
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        o.name='Eye'+suffix
        o.data.materials.append(eye)
        for poly in o.data.polygons:
            poly.use_smooth=True
        for c in list(o.users_collection):
            c.objects.unlink(o)
        eyes.objects.link(o)
    gaze.accents(face,eyes,group('03 | Expression'),clay)
    waves.make(face,group('04 | Hair'))
    return scene


def arrange(scene):
    """A neutral sculpting light rig. The exported asset is geometry only."""
    from math import cos, sin, radians
    rig=group("05 | Studio")
    def aim(o, target):
        o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
    def area(label,pos,power,diameter,tone):
        light=bpy.data.lights.new(label,"AREA")
        light.shape='DISK'
        light.size=diameter
        light.energy=power
        light.color=tone
        o=bpy.data.objects.new(label,light)
        rig.objects.link(o)
        o.location=pos
        aim(o,(0,0,-.03))
        o.hide_set(True)
    area("North",(-.37,-.48,.425),8.6,.48,(1,.956,.915))
    area("Sky",(.43,-.36,.12),1.66,.51,(.79,.89,1))
    area("Window",(-.03,-.64,.107),.54,.086,(1,.995,.99))
    area("East edge",(.28,.32,.325),6.5,.28,(.8,.9,1))
    area("West edge",(-.44,.25,.33),10,.18,(1,.88,.7))
    world=scene.world=bpy.data.worlds.new("Slate")
    world.use_nodes=True
    bg=world.node_tree.nodes['Background']
    bg.inputs[0].default_value=(.135,.158,.185,1.)
    bg.inputs[1].default_value=.43
    scene.render.engine="CYCLES"
    scene.cycles.samples=32
    scene.cycles.max_bounces=3
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1400
    scene.render.resolution_y=1600
    scene.render.resolution_percentage=100
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.view_settings.exposure=-.3
    for name,yaw,elev,z,h,roll in [
        ("C0 | Approximate perspective",-7.63,-18.07,-.021,.278,5.54),
        ("C1 | Portrait",-21,-6.5,-.043,.399,0)]:
        camera=bpy.data.cameras.new(name)
        camera.lens=91.66
        camera.clip_start=.01
        camera.clip_end=10
        camera.sensor_fit='VERTICAL'
        o=bpy.data.objects.new(name,camera)
        rig.objects.link(o)
        a,b=radians(yaw),radians(elev)
        origin=V((0,0,z))
        o.location=origin+V((sin(a)*cos(b),-cos(a)*cos(b),sin(b)))*h*camera.lens/camera.sensor_height
        aim(o,origin)
        o.rotation_euler.rotate_axis('Z',radians(roll))
        scene.camera=o
        o.hide_set(True)
    for area_3d in (a for a in bpy.context.screen.areas if a.type=='VIEW_3D'):
        space=area_3d.spaces.active
        space.overlay.show_overlays=False
        space.clip_start=.001
        space.clip_end=25
        space.shading.color_type='MATERIAL'
        space.region_3d.view_distance=.62
        space.region_3d.view_location=(0,0,-.04)
        space.region_3d.view_rotation=scene.camera.rotation_euler.to_quaternion()


def publish():
    scene=make()
    out=ROOT/'game/art_lab/old_sea/c1'
    out.mkdir(exist_ok=True,parents=True)
    rigless=[o for o in scene.objects if o.type=='MESH']
    # Keep all subgroups independently inspectable through the glTF node names.
    bpy.ops.export_scene.gltf(filepath=str(out/'FemaleHead.glb'),
        export_format='GLB',export_apply=True,export_yup=True,
        export_texcoords=False,export_normals=True,export_cameras=False,
        export_animations=False,export_lights=False,export_materials='EXPORT',
        export_extras=False,export_skins=False,export_morph=False)
    arrange(scene)
    for o in rigless:
        o.select_set(False)
    bpy.context.view_layer.objects.active=bpy.data.objects['Face']
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'FemaleHead.blend'),compress=True)


if __name__=='__main__':
    publish()

