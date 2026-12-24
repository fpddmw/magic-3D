"""Build the second clay bust from the C1 control surface. Run in Blender 4.5."""
import hashlib
from pathlib import Path
import sys

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(HERE.parent)]

import build
import head
import planes
import waves
from sculpt import material, MM
import eyes
import temples


def surface(obj, data):
    mesh = obj.data
    corners = np.empty(len(mesh.loops), dtype='<i4')
    mesh.loops.foreach_get('vertex_index', corners)
    if hashlib.sha256(corners.tobytes()).hexdigest() != str(data['connectivity']):
        raise ValueError('The original C1 control surface has changed. Remap before rebuilding.')
    co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get('co', co)
    # Authoring is in micrometres, X right, Y forward, Z up.
    for stage in ('body', 'planes'):
        co.reshape(-1,3)[:] += data[stage] * [1e-6,-1e-6,1e-6]
    mesh.vertices.foreach_set('co', co)
    mesh.update()
    bpy.context.view_layer.update()


def make(with_hair=True):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.length_unit = 'MILLIMETERS'
    skin = build.group('01 | Sculpture')
    globe = build.group('02 | Eyes')
    detail = build.group('03 | Brows lashes and irises')
    clay = material('Porcelain', (.66,.62,.56))
    sclera = material('Sclera', (.368,.349,.329), .32, .27)
    face = head.sculpt().finish('Face', clay, skin, warp=head.features)
    planes.refine(face)
    with np.load(HERE/'relief.npz', allow_pickle=False) as data:
        surface(face, data)
        x, y, z = head.EYE
        for sign, suffix in [(-1,'.R'), (1,'.L')]:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=80, ring_count=48, radius=1,
                location=(sign*x*MM,-y*MM,z*MM))
            eye = bpy.context.object
            eye.name = 'Eye'+suffix
            eye.scale = head.RAD * MM
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
            eye.data.materials.append(sclera)
            for p in eye.data.polygons:
                p.use_smooth = True
            for collection in list(eye.users_collection):
                collection.objects.unlink(eye)
            globe.objects.link(eye)
        eyes.install(face, data, clay, globe, detail)
    if with_hair:
        hair = build.group('04 | Hair')
        waves.make(face, hair)
        temples.add(hair)
    return scene


def study_copies(face):
    """Two independent, static mesh copies. Keep them out of the exported model."""
    collection = build.group('06 | Comparisons (hide Face first)')
    base = np.empty(3 * len(face.data.vertices), dtype=np.float32)
    face.data.vertices.foreach_get('co', base)
    base = base.reshape(-1, 3)
    signed, y, z = (base * [1000, -1000, 1000]).T
    x = np.abs(signed)
    side = np.sign(signed)

    def fade(t):
        a = np.clip(t, 0., 1.)
        return a*a*(3-2*a)

    def bell(v):
        return np.exp(-v*v)

    def copy(label, delta_mm):
        obj = face.copy()
        obj.data = face.data.copy()
        obj.name = obj.data.name = label
        collection.objects.link(obj)
        p = base + np.column_stack(delta_mm) * [MM, -MM, MM]
        obj.data.vertices.foreach_set('co', np.ascontiguousarray(p, dtype=np.float32).ravel())
        obj.data.update()
        obj.hide_render = True
        obj.hide_set(True)

    # Carry a wider plane up from the cheek into the zygoma. Stop below the orbit.
    cheek = bell((x-43)/25) * bell((z+36-.29*(x-43))/24) * bell((y-70)/45)
    cheek *= fade((x-21)/14) * fade((y-16)/28) * fade((-z-12)/19)
    cheek *= fade((z+74-.25*(x-42))/32) * fade((x-21-.29*np.maximum(-z-38, 0))/15)
    copy('Study.Cheek', (side*cheek*(1.42+1.14*fade((x-40)/20)), cheek*1.84, cheek*.25))

    # Inset the lateral contour of the jaw. Leave the chin and roots of the ears alone.
    jaw = bell((z+70-.34*(x-49))/26) * bell((x-49)/22) * bell((y-35)/45)
    jaw *= fade((x-28)/14) * fade((y-4)/19) * fade((-z-34)/28) * fade((z+98)/20)
    jaw *= fade((62-x)/8) * fade((88-y)/23)
    zero = np.zeros_like(x)
    copy('Study.Jaw', (-side*jaw*3.15, zero, zero))
    bpy.context.view_layer.update()


def publish():
    scene = make()
    out = build.ROOT/'game/art_lab/old_sea/c1/r02'
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out/'FemaleHeadR02.glb'), export_format='GLB',
        export_apply=True, export_yup=True, export_normals=True, export_texcoords=False,
        export_cameras=False, export_lights=False, export_animations=False,
        export_skins=False, export_morph=False, export_extras=False, export_materials='EXPORT')
    build.arrange(scene)
    bpy.ops.object.select_all(action='DESELECT')
    face = bpy.data.objects['Face']
    study_copies(face)
    bpy.context.view_layer.objects.active = face
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'FemaleHeadR02.blend'), compress=True)


if __name__ == '__main__':
    publish()

