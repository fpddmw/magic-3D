#!/usr/bin/env python3
"""Build real sculpted 3D liquid droplet mesh for D02_water_spray (Blender 4.5).

Axis convention:
  - Godot GPUParticles3D `particle_flag_align_y = true` aligns local +Y with velocity.
  - Leading rounded bulb points toward +Y; pinched trailing filament tail points toward -Y.
"""

from __future__ import annotations

import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
OUT_PATH = ROOT / "game/art_kit/D_events/D02_water_spray/D02_droplet_v2.glb"


def build_droplet() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)

    mat = bpy.data.materials.new(name="d02_droplet_mat")
    mat.use_nodes = True

    bm = bmesh.new()
    rings = 10   # height segments from tail (-Y) to nose (+Y)
    sectors = 10 # radial segments -> ~180 tris total (lightweight 3D bead!)

    y_min = -0.19
    y_max = 0.11
    ring_verts: list[list[bmesh.types.BMVert]] = []

    v_tail = bm.verts.new((0.0, y_min, 0.0))

    for ri in range(1, rings):
        t = ri / float(rings)  # 0 at tail, 1 at nose tip
        y = y_min + (y_max - y_min) * t
        # Sleek elongated liquid splash bead: whipped hairline tail (-Y), crisp teardrop bulb (+Y)
        bulb = math.sin(math.pi * math.pow(t, 0.92))
        r_profile = 0.022 * (0.14 * t + 0.94 * bulb) * math.pow(1.0 - max(0.0, t - 0.76) / 0.24 * 0.18, 0.65)
        row: list[bmesh.types.BMVert] = []
        for si in range(sectors):
            ang = (si / float(sectors)) * math.tau
            # Subtle organic asymmetry (living fluid wobble, not a robotic lathe cone)
            wobble = 1.0 + 0.11 * math.sin(ang * 2.0 + t * 3.1) + 0.07 * math.cos(ang * 3.0 - t * 2.4)
            rx = r_profile * wobble
            rz = r_profile * (2.0 - wobble) * 0.94
            bend_x = 0.008 * math.sin(t * math.pi)
            row.append(bm.verts.new((rx * math.cos(ang) + bend_x, y, rz * math.sin(ang))))
        ring_verts.append(row)

    v_nose = bm.verts.new((0.0, y_max, 0.0))

    # Tail cap fan
    first_row = ring_verts[0]
    for si in range(sectors):
        bm.faces.new((v_tail, first_row[(si + 1) % sectors], first_row[si]))

    # Side quads
    for ri in range(len(ring_verts) - 1):
        r0 = ring_verts[ri]
        r1 = ring_verts[ri + 1]
        for si in range(sectors):
            sn = (si + 1) % sectors
            bm.faces.new((r0[si], r0[sn], r1[sn], r1[si]))

    # Nose cap fan
    last_row = ring_verts[-1]
    for si in range(sectors):
        bm.faces.new((v_nose, last_row[si], last_row[(si + 1) % sectors]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)

    # Clean cylindrical UV layout matching droplet velocity axis
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        face.smooth = True
        for loop in face.loops:
            co = loop.vert.co
            u = (math.atan2(co.z, co.x) / math.tau) + 0.5
            v = max(0.0, min(1.0, (co.y - y_min) / (y_max - y_min)))
            loop[uv_layer].uv = (u, v)

    mesh = bpy.data.meshes.new("D02_droplet_mesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)

    obj = bpy.data.objects.new("D02_droplet", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT_PATH),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
    )
    print(f"Exported {OUT_PATH} ({len(mesh.polygons)} tris, {len(mesh.vertices)} verts)")


if __name__ == "__main__":
    build_droplet()
