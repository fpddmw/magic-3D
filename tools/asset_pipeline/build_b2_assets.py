"""Export F11's full-size rest carriers and two relative morph targets with Blender 4.5."""
from pathlib import Path

import bpy
import numpy as np

from build_b1_chunks import blender_xyz, carrier

FAMILY = Path(__file__).resolve().parents[2] / "game/art_kit/families/F11_ice_pillar"
COLUMN_SIZE = np.array([1.6, 1.8, 1.4])  # Godot XYZ, feet at y=0.


def column():
    # Four flanks divided into ledges. The whole crown is coplanar, including its rim.
    corners = np.array([[-.5, -.5], [-.5, .5], [.5, .5], [.5, -.5]])
    contour = [a + u * (b - a) for a, b in zip(corners, np.roll(corners, -1, axis=0))
               for u in (0, .14, .46, .85)]
    heights = (0, .075, .24, .49, .68, .91, 1)
    ring = len(contour)
    pts = [[x, h, z] for h in heights for x, z in contour]
    tris = []
    for tier in range(len(heights) - 1):
        for i in range(ring):
            a, b = tier * ring + i, tier * ring + (i + 1) % ring
            tris.extend([(a, b, b + ring), (a, b + ring, a + ring)])
    for i in range(ring):
        j = (i + 1) % ring
        last = (len(heights) - 1) * ring
        tris.extend([(len(pts), j, i), (len(pts) + 1, last + i, last + j)])
    pts.extend([(0, 0, 0), (0, 1, 0)])
    return np.asarray(pts) * COLUMN_SIZE, np.asarray(tris)


def make_carrier(name, points, tris):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([blender_xyz(v) for v in points], [], tris.tolist())
    assert not mesh.validate()
    mesh.update()
    if name == "FrozenPanel":
        for face in mesh.polygons:
            face.use_smooth = True
        mesh.set_sharp_from_angle(angle=np.radians(45.0))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    uv0 = mesh.uv_layers.new(name="surface_metres")
    uv1 = mesh.uv_layers.new(name="growth_cross_section")
    lo, hi = points.min(axis=0), points.max(axis=0)
    extent = (points - lo) / (hi - lo)
    for poly in mesh.polygons:
        a, b, c = points[tris[poly.index]]
        axis = abs(np.cross(b - a, c - a)).argmax()
        u, v = [(2, 1), (0, 2), (0, 1)][axis]
        for loop in poly.loop_indices:
            i = mesh.loops[loop].vertex_index
            uv0.data[loop].uv = points[i, u], -points[i, v]
            # glTF exporter flips Blender V. Godot UV2.x reads foot=0, crown=1.
            uv1.data[loop].uv = extent[i, 1], 1 - extent[i, 0]
    obj.shape_key_add(name="Basis")
    grow = obj.shape_key_add(name="grow_from_base")
    freeze = obj.shape_key_add(name="freeze_front")
    for i, (x, y, z) in enumerate(points):
        h = extent[i, 1]
        grow.data[i].co = blender_xyz((x, lo[1] + .015 * (y - lo[1]), z))
        # Offset crystal shoulders along the advancing front. All weights return to
        # zero at full freeze, so fracture sees exactly the B1 template surface.
        shoulder = (.12 + .17 * h) * (1 + .44 * np.sin(8 * h + 3.2 * x + 1.6 * z))
        freeze.data[i].co = blender_xyz((x * (1 - shoulder), y, z * (1 - shoulder)))
    mesh.materials.append(bpy.data.materials["exterior"])


if __name__ == "__main__":
    assert bpy.app.version[:2] == (4, 5), bpy.app.version
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = bpy.data.materials.new("exterior")
    mat.diffuse_color = (.32, .49, .51, 1)
    make_carrier("Column", *column())
    # Use the same sewn FlatVeil rest surface as the B1 cut, including its crown and skins.
    panel, _ = carrier("F08_panel_chunks")
    skin = panel.to_mesh64()
    make_carrier("FrozenPanel", np.asarray(skin.vert_properties)[:, :3], np.asarray(skin.tri_verts))
    result = bpy.ops.export_scene.gltf(
        filepath=str(FAMILY / "F11_ice_pillar.glb"), export_format="GLB",
        export_yup=True, export_texcoords=True, export_normals=True, export_tangents=True,
        export_morph=True, export_morph_normal=True, export_morph_tangent=False,
        export_try_sparse_sk=False, export_animations=False,
    )
    assert result == {"FINISHED"}
