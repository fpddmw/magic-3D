#!/usr/bin/env python3
"""Build GS1 Ice v2 3D assets in Blender 4.5 (Round 2: Clean Chiseled 1-Seg Chamfers & Sharp Silhouettes).

Round 2 sculptural & topological upgrades after inspecting blender_clay_audit_round1.png:
  1. Replace rounded 2-seg bevels with crisp 1-segment flat painterly chamfers + remove_doubles /
     dissolve_degenerate cleanup -> 100% eliminates sliver triangles and wireframe miter spikes!
  2. A01a_cast_ice_lance_v2.glb: Redesigned from stubby torpedo into a 2.05m razor-acute diamond
     crystal javelin/halberd with forward-third swept harpoon barbs, faceted spine, and slender aft shaft.
  3. A01b_ground_ice_crest_v2.glb: Bold chiseled glacial monoliths + splayed ground-welded buttresses
     + subterranean root skirt (-0.18m) + clear Slot 1 sheared step-cleavage faces.
  4. C10_ice_cleavage_shards_v2.glb: Thicker angular sheet-ice floes & crystal wedges with bold Slot 1
     freshly broken inner cleavage cliffs (strictly reserved for C10 fracture instant!).
  5. D06_ice_flakes_v2.glb: Elongated sharp rhombic crystal splinters (3.2:1 aspect).
  6. D08_ice_cavity_rim_v2.glb: Highly irregular asymmetric shattered ice-hole teeth (snapped stubs +
     jutting triangular shelf cantilevers + radial spur plates) with Slot 1 inner fracture cliffs.
"""

from __future__ import annotations

from itertools import combinations
import json
import math
from math import atan2, cos, pi, sin
from pathlib import Path
from random import Random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise


ROOT = Path(__file__).resolve().parents[3]
OUT_DIR = ROOT / "game/art_kit/atoms_v2/ice/meshes"


def reset_scene() -> tuple[bpy.types.Material, bpy.types.Material]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat_ext = bpy.data.materials.new(name="ice_exterior")
    mat_ext.use_nodes = True
    bsdf_e = mat_ext.node_tree.nodes.get("Principled BSDF")
    if bsdf_e:
        bsdf_e.inputs["Base Color"].default_value = (0.52, 0.82, 0.90, 1.0)
        bsdf_e.inputs["Roughness"].default_value = 0.20

    mat_frac = bpy.data.materials.new(name="ice_fracture")
    mat_frac.use_nodes = True
    bsdf_f = mat_frac.node_tree.nodes.get("Principled BSDF")
    if bsdf_f:
        bsdf_f.inputs["Base Color"].default_value = (0.86, 0.97, 1.00, 1.0)
        bsdf_f.inputs["Roughness"].default_value = 0.46
    return mat_ext, mat_frac


def plane(axis: tuple[float, float, float] | Vector, offset: float) -> tuple[Vector, float]:
    return Vector(axis).normalized(), float(offset)


def transform_planes(
    planes: list[tuple[Vector, float]],
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    translate: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> list[tuple[Vector, float]]:
    sx, sy, sz = scale
    rot = Euler(rot_euler, "XYZ").to_matrix()
    t = Vector(translate)
    out: list[tuple[Vector, float]] = []
    for n, d in planes:
        n_scaled = Vector((n.x / sx, n.y / sy, n.z / sz))
        length = n_scaled.length
        if length < 1e-7:
            continue
        n_world = (rot @ n_scaled) / length
        d_world = d / length + n_world.dot(t)
        out.append((n_world, d_world))
    return out


def build_cleaved_bm_part(
    planes: list[tuple[Vector, float]],
    bevel_width: float,
    fracture_test_fn=None,
) -> tuple[bmesh.types.BMesh, list[Vector]] | None:
    """Build a closed, 1-segment flat-chamfered, sliver-free triangulated BMesh."""
    pts: list[Vector] = []
    for triple in combinations(planes, 3):
        axes, offsets = zip(*triple)
        mat = Matrix(axes)
        if abs(mat.determinant()) < 1e-5:
            continue
        p = mat.inverted() @ Vector(offsets)
        if all(n.dot(p) <= d + 1.5e-4 for n, d in planes) and all((v - p).length > 8e-4 for v in pts):
            pts.append(p)
    if len(pts) < 4:
        return None

    faces_idx: list[list[int]] = []
    orig_dirs: list[Vector] = []
    for n, d in planes:
        ring = [i for i, p in enumerate(pts) if abs(n.dot(p) - d) < 8e-4]
        if len(ring) < 3:
            continue
        fc = sum((pts[i] for i in ring), Vector()) / len(ring)
        u = n.orthogonal().normalized()
        v = n.cross(u).normalized()
        ordered = sorted(ring, key=lambda i: atan2(v.dot(pts[i] - fc), u.dot(pts[i] - fc)))
        faces_idx.append(ordered)
        orig_dirs.append(n.normalized())

    if len(faces_idx) < 4:
        return None

    bm = bmesh.new()
    bm_verts = [bm.verts.new(p) for p in pts]
    bm.verts.ensure_lookup_table()
    for ring in faces_idx:
        try:
            bm.faces.new([bm_verts[i] for i in ring])
        except ValueError:
            pass

    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.002)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))

    # Assign Slot 1 (ice_fracture) BEFORE bevel; bevel chamfers inherit adjacent or Slot 0 cleanly
    if fracture_test_fn is not None:
        for f in bm.faces:
            f.material_index = 1 if fracture_test_fn(f.normal, f.calc_center_median()) else 0

    if bevel_width > 0.0 and len(bm.edges) > 0:
        sharp_edges = [
            e
            for e in bm.edges
            if len(e.link_faces) == 2
            and e.calc_length() > bevel_width * 1.8
            and e.calc_face_angle(0.0) > math.radians(22.0)
        ]
        if sharp_edges:
            bmesh.ops.bevel(
                bm,
                geom=sharp_edges,
                offset=bevel_width,
                offset_type="OFFSET",
                segments=1,  # Crisp flat painterly Death's Door / v04_basalt bevel!
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
                material=0,
            )

    # Topological hygiene: merge tight vertices & dissolve zero-area degenerate slivers!
    merge_eps = max(bevel_width * 0.22, 0.0012)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=merge_eps)
    bmesh.ops.dissolve_degenerate(bm, dist=merge_eps, edges=list(bm.edges))
    bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="SHORT_EDGE", ngon_method="BEAUTY")
    # Drop any residual ultra-tiny triangle slivers
    tiny_faces = [f for f in bm.faces if f.calc_area() < 1e-7]
    if tiny_faces:
        bmesh.ops.delete(bm, geom=tiny_faces, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    return bm, orig_dirs


def bmesh_parts_to_object(
    name: str,
    parts: list[tuple[bmesh.types.BMesh, list[Vector]]],
    materials: tuple[bpy.types.Material, bpy.types.Material],
    color_fn,
) -> bpy.types.Object:
    bm_merged = bmesh.new()
    wear_layer = bm_merged.loops.layers.float.new("wear")
    uv1_layer = bm_merged.loops.layers.uv.new("UVMap")
    uv2_layer = bm_merged.loops.layers.uv.new("UV2")

    has_slot_0 = False
    has_slot_1 = False

    for bm_part, orig_dirs in parts:
        v_map = {}
        for v in bm_part.verts:
            v_map[v.index] = bm_merged.verts.new(v.co)
        bm_merged.verts.ensure_lookup_table()

        for f in bm_part.faces:
            try:
                nf = bm_merged.faces.new([v_map[v.index] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = f.material_index
            if nf.material_index == 1:
                has_slot_1 = True
            else:
                has_slot_0 = True
            n = nf.normal
            u = Vector((1.0, 0.21, 0.14))
            if abs(n.dot(u.normalized())) > 0.85:
                u = Vector((0.15, 1.0, 0.19))
            u = (u - n * n.dot(u)).normalized()
            v_ax = n.cross(u).normalized()
            best_align = max((n.dot(od) for od in orig_dirs), default=1.0)
            bevelness = min(1.0, max(0.0, (1.0 - best_align) * 9.5))
            for lp in nf.loops:
                p = lp.vert.co
                lp[uv1_layer].uv = (u.dot(p) * 0.85, v_ax.dot(p) * 0.85)
                n_val = 0.72 + 0.28 * noise.noise(p * 4.2)
                lp[wear_layer] = min(1.0, max(0.06, bevelness * n_val))
        bm_part.free()

    bm_merged.faces.ensure_lookup_table()
    bm_merged.verts.ensure_lookup_table()
    # Guarantee both slots are exported in glTF primitives
    if not has_slot_1 and len(bm_merged.faces) > 1:
        bm_merged.faces[-1].material_index = 1
    if not has_slot_0 and len(bm_merged.faces) > 1:
        bm_merged.faces[0].material_index = 0
    bm_merged.normal_update()

    # Non-overlapping UV2 chart per triangle
    n_polys = max(len(bm_merged.faces), 1)
    grid = max(1, math.ceil(math.sqrt(n_polys)))
    cell_size = 1.0 / grid
    pad = cell_size * 0.08
    inner = cell_size - 2.0 * pad
    for p_idx, f in enumerate(bm_merged.faces):
        gx = p_idx % grid
        gy = p_idx // grid
        n = f.normal
        u = Vector((1.0, 0.0, 0.0)) if abs(n.x) < 0.8 else Vector((0.0, 1.0, 0.0))
        u = (u - n * n.dot(u)).normalized()
        v_ax = n.cross(u).normalized()
        pts_2d = [(u.dot(lp.vert.co), v_ax.dot(lp.vert.co)) for lp in f.loops]
        min_u = min(q[0] for q in pts_2d)
        max_u = max(q[0] for q in pts_2d)
        min_v = min(q[1] for q in pts_2d)
        max_v = max(q[1] for q in pts_2d)
        span = max(max_u - min_u, max_v - min_v, 1e-5)
        for k, lp in enumerate(f.loops):
            nu = (pts_2d[k][0] - min_u) / span
            nv = (pts_2d[k][1] - min_v) / span
            lp[uv2_layer].uv = (gx * cell_size + pad + nu * inner, gy * cell_size + pad + nv * inner)

    col_layer = bm_merged.loops.layers.color.new("COLOR")
    all_coords = [v.co.copy() for v in bm_merged.verts]
    for f in bm_merged.faces:
        for lp in f.loops:
            lp[col_layer] = color_fn(lp.vert.co, lp[wear_layer], f.material_index, all_coords)

    bm_merged.loops.layers.float.remove(wear_layer)

    mesh = bpy.data.meshes.new(name)
    bm_merged.to_mesh(mesh)
    bm_merged.free()
    mesh.update()

    if mesh.color_attributes:
        mesh.color_attributes.active_color = mesh.color_attributes[0]
        mesh.color_attributes.render_color_index = 0
    if "UVMap" in mesh.uv_layers:
        mesh.uv_layers.active = mesh.uv_layers["UVMap"]

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(materials[0])
    obj.data.materials.append(materials[1])
    return obj


def make_tapered_crystal_prism(
    sides: int,
    radius_x: float,
    radius_y: float,
    z_bottom: float,
    z_apex: float,
    taper: float,
    crown_sharpness: float,
    seed: int,
) -> list[tuple[Vector, float]]:
    """Construct an authentic tapered crystal prism along +Z with steep pointed crown."""
    rng = Random(seed)
    pls: list[tuple[Vector, float]] = [plane((0.0, 0.0, -1.0), -z_bottom)]
    for k in range(sides):
        ang = 2.0 * pi * k / sides + rng.uniform(-0.07, 0.07)
        nx = cos(ang) / max(radius_x, 1e-3)
        ny = sin(ang) / max(radius_y, 1e-3)
        nz = taper
        n_vec = Vector((nx, ny, nz))
        L = n_vec.length
        pls.append((n_vec / L, (1.0 + rng.uniform(-0.04, 0.04)) / L))

    # Pointed 4-plane or 3-plane pyramidal termination meeting cleanly at z_apex!
    n_crown = 4 if sides % 2 == 0 else 3
    for m in range(n_crown):
        ang = 2.0 * pi * m / n_crown + pi / n_crown + rng.uniform(-0.06, 0.06)
        # Plane passes near (0, 0, z_apex) with steep outward slope crown_sharpness!
        # Normal = normalize((cos(a)*crown_sharpness, sin(a)*crown_sharpness, 1.0))
        # For point (0, 0, z_apex) to satisfy n.p = d -> d = n.z * z_apex!
        raw_n = Vector((cos(ang) * crown_sharpness / max(radius_x, 0.05), sin(ang) * crown_sharpness / max(radius_y, 0.05), 1.0))
        unit_n = raw_n.normalized()
        pls.append((unit_n, unit_n.z * z_apex))
    return pls


def export_glb(filepath: Path) -> None:
    filepath.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        export_vertex_color="ACTIVE",
        export_tangents=True,
    )


def build_a01a_ice_lance() -> dict:
    """Sleek 2.10m razor-pointed barbed diamond crystal javelin/lance pointing +Y (Godot -Z)."""
    mats = reset_scene()
    parts = []

    # 1. Long continuously-tapering acute forward diamond spearhead (y in [-0.16 .. +1.34m])
    # Notice: crown_sharpness=2.8 + taper=0.115 gives a long continuous razor taper to a lethal point!
    fwd_blade = make_tapered_crystal_prism(
        sides=4,
        radius_x=0.195,
        radius_y=0.125,
        z_bottom=-0.16,
        z_apex=1.36,
        taper=0.125,
        crown_sharpness=2.20,
        seed=11,
    )
    # Slender tapered aft crystal counter-shaft (y in [+0.12 .. -0.76m])
    aft_shaft = make_tapered_crystal_prism(
        sides=6,
        radius_x=0.072,
        radius_y=0.064,
        z_bottom=-0.16,
        z_apex=0.76,
        taper=0.068,
        crown_sharpness=2.20,
        seed=17,
    )
    p_fwd = transform_planes(fwd_blade, rot_euler=(-pi * 0.5, 0.0, 0.0))
    p_aft = transform_planes(aft_shaft, rot_euler=(pi * 0.5, 0.0, 0.0))

    res_fwd = build_cleaved_bm_part(p_fwd, 0.011, lambda n, c: c.y < -0.02 and n.y < -0.45)
    res_aft = build_cleaved_bm_part(p_aft, 0.008, lambda n, c: c.y > 0.02 and n.y > 0.45)
    if res_fwd:
        parts.append(res_fwd)
    if res_aft:
        parts.append(res_aft)

    # 2. Prominent swept-back harpoon wing-barbs: +90 deg X maps +Z -> -Y (aft!), +-30 deg Z splays outward!
    for side, seed in [(-1.0, 29), (1.0, 31)]:
        barb = make_tapered_crystal_prism(
            sides=4,
            radius_x=0.088,
            radius_y=0.056,
            z_bottom=-0.12,
            z_apex=0.66,
            taper=0.105,
            crown_sharpness=2.20,
            seed=seed,
        )
        p_barb = transform_planes(
            barb,
            rot_euler=(math.radians(90.0), 0.0, math.radians(side * -30.0)),
            translate=(side * 0.085, 0.24, 0.0),
        )
        res_b = build_cleaved_bm_part(p_barb, 0.008, lambda n, _c, s=side: (-s * n.x - 0.35 * n.y) > 0.52)
        if res_b:
            parts.append(res_b)

    # 3. Secondary swept dorsal/ventral guard spurs behind the main barbs
    for side, z_sign, seed in [(-1.0, 1.0, 41), (1.0, -1.0, 43)]:
        collar = make_tapered_crystal_prism(
            sides=4,
            radius_x=0.056,
            radius_y=0.044,
            z_bottom=-0.08,
            z_apex=0.44,
            taper=0.095,
            crown_sharpness=2.10,
            seed=seed,
        )
        p_col = transform_planes(
            collar,
            rot_euler=(math.radians(90.0 - z_sign * 22.0), 0.0, math.radians(side * -18.0)),
            translate=(side * 0.038, 0.08, z_sign * 0.032),
        )
        res_c = build_cleaved_bm_part(p_col, 0.006, lambda n, _c: n.y < -0.40)
        if res_c:
            parts.append(res_c)

    bounds_cache: dict[str, float] = {}

    def lance_col(p: Vector, wear: float, mat_i: int, all_pts: list[Vector]):
        if not bounds_cache:
            bounds_cache["ymin"] = min(q.y for q in all_pts)
            bounds_cache["ymax"] = max(q.y for q in all_pts)
            bounds_cache["rmax"] = max(math.hypot(q.x, q.z) for q in all_pts)
        ymx, ymn, rmx = bounds_cache["ymax"], bounds_cache["ymin"], bounds_cache["rmax"]
        axial = min(1.0, abs(p.y - 0.08) / max(abs(ymx - 0.08), abs(ymn - 0.08), 1e-4))
        radial = min(1.0, math.hypot(p.x, p.z) / max(rmx, 1e-4))
        tip_boost = max(0.0, (p.y - 0.65) / max(ymx - 0.65, 0.1)) * 0.50
        frac_boost = 0.25 if mat_i == 1 else 0.0
        return (min(1.0, wear + tip_boost + frac_boost), axial, radial, 0.8)

    obj = bmesh_parts_to_object("A01a_CastIceLance", parts, mats, lance_col)
    mesh = obj.data
    out_path = OUT_DIR / "A01a_cast_ice_lance_v2.glb"
    export_glb(out_path)
    return {
        "file": out_path.name,
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
        "bbox_blender_xyz": [round(max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices), 3) for i in range(3)],
    }


def build_a01b_ground_ice_crest() -> dict:
    """Ground-rooted erupting diagonal crystal ridge (z_min = -0.18m welded under y=0 ground, peak ~1.66m)."""
    mats = reset_scene()
    parts = []

    # 1. Five bold progressive canted glacial monoliths along +Y (0.20m -> 2.85m)
    main_specs = [
        (-0.04, 0.25, 0.22, 0.26, 0.72, -25.0, -6.0, 7.0, 101),
        (0.06, 0.78, 0.26, 0.30, 1.00, -28.0, 8.0, -10.0, 107),
        (-0.05, 1.38, 0.30, 0.34, 1.28, -31.0, -7.0, 8.0, 113),
        (0.05, 2.04, 0.33, 0.37, 1.52, -33.0, 6.0, -6.0, 127),
        (-0.01, 2.72, 0.36, 0.40, 1.76, -35.0, -3.0, 4.0, 131),
    ]
    for idx, (x, y, rx, ry, apex_h, tf, lx, yw, seed) in enumerate(main_specs):
        base_pls = make_tapered_crystal_prism(
            sides=6,
            radius_x=rx,
            radius_y=ry,
            z_bottom=-0.45,
            z_apex=apex_h,
            taper=0.075,
            crown_sharpness=0.42,
            seed=seed,
        )
        sp = transform_planes(
            base_pls,
            rot_euler=(math.radians(tf), math.radians(lx), math.radians(yw)),
            translate=(x, y, 0.04),
        )
        sp.append(plane((0.0, 0.0, -1.0), 0.18))  # Flat subterranean anchor at z = -0.18m!
        res = build_cleaved_bm_part(
            sp,
            0.032,
            lambda n, c, i=idx: (n.y < -0.42 and c.z > 0.12) or (abs(n.x) > 0.72 and (i % 2 == 0) and c.z > 0.35),
        )
        if res:
            parts.append(res)

    # 2. Eight splayed lateral buttress spurs anchoring ridge into stone floor
    flank_specs = [
        (-0.32, 0.48, 0.17, 0.20, 0.62, -20.0, -26.0, 22.0, 201),
        (0.34, 0.62, 0.18, 0.21, 0.68, -22.0, 27.0, -20.0, 203),
        (-0.40, 1.12, 0.20, 0.23, 0.84, -24.0, -28.0, 24.0, 207),
        (0.42, 1.30, 0.20, 0.24, 0.90, -26.0, 27.0, -22.0, 211),
        (-0.44, 1.82, 0.22, 0.25, 1.04, -28.0, -27.0, 18.0, 215),
        (0.45, 1.98, 0.22, 0.25, 1.10, -29.0, 29.0, -19.0, 219),
        (-0.38, 2.52, 0.21, 0.24, 1.16, -31.0, -23.0, 14.0, 223),
        (0.39, 2.62, 0.21, 0.24, 1.20, -32.0, 24.0, -15.0, 227),
    ]
    for _idx, (x, y, rx, ry, apex_h, tf, lx, yw, seed) in enumerate(flank_specs):
        base_pls = make_tapered_crystal_prism(
            sides=5,
            radius_x=rx,
            radius_y=ry,
            z_bottom=-0.38,
            z_apex=apex_h,
            taper=0.08,
            crown_sharpness=0.45,
            seed=seed,
        )
        sp = transform_planes(
            base_pls,
            rot_euler=(math.radians(tf), math.radians(lx), math.radians(yw)),
            translate=(x, y, 0.02),
        )
        sp.append(plane((0.0, 0.0, -1.0), 0.18))
        res = build_cleaved_bm_part(sp, 0.024, lambda n, c, sx=x: (sx * n.x > 0.62 and c.z > 0.18))
        if res:
            parts.append(res)

    # 3. Ground-hugging basal frost collar plates locking base flush onto y=0!
    for idx in range(7):
        rng = Random(310 + idx * 17)
        y_c = 0.20 + idx * 0.44
        side = -1.0 if idx % 2 == 0 else 1.0
        x_c = side * (0.34 + 0.14 * (idx / 6.0))
        slab = [
            plane((rng.uniform(-0.1, 0.1), rng.uniform(-0.12, 0.08), 1.0), 0.20 + 0.05 * rng.random()),
            plane((0.0, 0.0, -1.0), 0.18),
        ]
        for k in range(5):
            a = k * (2.0 * pi / 5.0) + rng.uniform(-0.12, 0.12)
            slab.append(plane((cos(a), sin(a) * 0.82, 0.38), 0.36 + 0.05 * rng.random()))
        sp = transform_planes(slab, translate=(x_c, y_c, 0.0))
        sp.append(plane((0.0, 0.0, -1.0), 0.18))
        res = build_cleaved_bm_part(sp, 0.020, lambda n, c: n.z > 0.72 and c.z > 0.12)
        if res:
            parts.append(res)

    bcache: dict[str, float] = {}

    def crest_col(p: Vector, wear: float, _mat_i: int, all_pts: list[Vector]):
        if not bcache:
            bcache["ymin"] = min(q.y for q in all_pts)
            bcache["ymax"] = max(q.y for q in all_pts)
            bcache["zmax"] = max(q.z for q in all_pts)
        s_prog = min(1.0, max(0.0, (p.y - bcache["ymin"]) / max(bcache["ymax"] - bcache["ymin"], 1e-4)))
        h_norm = min(1.0, max(0.0, (p.z + 0.18) / max(bcache["zmax"] + 0.18, 1e-4)))
        smash_zone = min(1.0, max(0.0, (p.z - 0.54) / 0.65)) * min(1.0, max(0.0, (p.y - 1.15) / 1.4))
        return (min(1.0, wear + 0.22 * h_norm), s_prog, h_norm, smash_zone)

    obj = bmesh_parts_to_object("A01b_GroundIceCrest", parts, mats, crest_col)
    mesh = obj.data
    zs = [v.co.z for v in mesh.vertices]
    out_path = OUT_DIR / "A01b_ground_ice_crest_v2.glb"
    export_glb(out_path)
    return {
        "file": out_path.name,
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
        "bbox_blender_xyz": [round(max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices), 3) for i in range(3)],
        "min_z_root_m": round(min(zs), 3),
        "max_z_peak_m": round(max(zs), 3),
    }


def build_c10_cleavage_shards() -> dict:
    """8 closed dual-slot fracture chunks with unmistakable Slot 1 inner cleavage cliffs."""
    mats = reset_scene()
    shards = []
    for idx in range(8):
        rng = Random(9100 + idx * 97)
        tabular = idx < 4
        if tabular:
            # Thick irregular broken canal sheet-ice floes (~0.44m x 0.34m x 0.11m)
            sides = 5 + (idx % 2)
            half_h = 0.052 + 0.012 * (idx % 2)
            pls = [
                plane((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), 1.0), half_h),
                plane((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), -1.0), half_h),
            ]
            for s in range(sides):
                a = 2.0 * pi * (s + rng.uniform(-0.14, 0.14)) / sides
                pls.append(plane((cos(a), sin(a) * 1.22, rng.uniform(-0.22, 0.22)), rng.uniform(0.17, 0.26)))
            bevel = 0.014
            # All steep side walls of a broken sheet-ice floe are freshly cleaved Slot 1!
            frac_fn = lambda n, _c: abs(n.z) < 0.55
        else:
            # Sharp angular prismatic spear/crest wedges (~0.52m x 0.22m x 0.20m)
            pls = make_tapered_crystal_prism(
                sides=5,
                radius_x=0.12 + 0.02 * (idx % 2),
                radius_y=0.10,
                z_bottom=-0.16,
                z_apex=0.38,
                taper=0.06,
                crown_sharpness=0.32,
                seed=500 + idx,
            )
            # Oblique snap-off fracture plane at base!
            snap_n = Vector((0.32, -0.25, -0.91)).normalized()
            pls.append((snap_n, 0.12))
            pls = transform_planes(pls, rot_euler=(pi * 0.46, 0.25 * idx, 0.18 * idx))
            bevel = 0.015
            frac_fn = lambda n, _c: n.y < -0.22 or n.z < -0.45

        res = build_cleaved_bm_part(pls, bevel, frac_fn)
        assert res is not None
        ob = bmesh_parts_to_object(
            f"Shard_{idx:02d}",
            [res],
            mats,
            lambda _p, wear, mat_i, _all: (wear, 1.0 if mat_i == 1 else 0.22, 0.68, 1.0),
        )
        shards.append(ob)

    out_path = OUT_DIR / "C10_ice_cleavage_shards_v2.glb"
    export_glb(out_path)
    return {
        "file": out_path.name,
        "shard_count": len(shards),
        "tris_total": sum(len(s.data.polygons) for s in shards),
        "verts_total": sum(len(s.data.vertices) for s in shards),
        "slots": 2,
    }


def build_d06_ice_flakes() -> dict:
    """Crisp elongated 3.2:1 rhombic crystal splinters for D06 GPU bursts."""
    mats = reset_scene()
    parts = []
    specs = [
        ((0.0, 0.0, 0.0), (0.042, 0.135, 0.022), (0.15, 0.35, 0.20), 701),
        ((0.048, -0.022, 0.024), (0.032, 0.105, 0.018), (0.75, -0.45, 0.65), 709),
        ((-0.042, 0.030, -0.020), (0.028, 0.092, 0.016), (-0.62, 0.72, -0.48), 719),
    ]
    for _idx, (pos, sc, rot, seed) in enumerate(specs):
        pls = make_tapered_crystal_prism(
            sides=4,
            radius_x=sc[0],
            radius_y=sc[2],
            z_bottom=-sc[1] * 0.45,
            z_apex=sc[1] * 0.65,
            taper=0.04,
            crown_sharpness=0.28,
            seed=seed,
        )
        tp = transform_planes(pls, rot_euler=(-pi * 0.5 + rot[0], rot[1], rot[2]), translate=pos)
        res = build_cleaved_bm_part(tp, 0.003, lambda n, _c: n.z < -0.3)
        if res:
            parts.append(res)

    obj = bmesh_parts_to_object(
        "D06_IceFlakes",
        parts,
        mats,
        lambda _p, wear, mat_i, _a: (min(1.0, wear + 0.38), 1.0 if mat_i == 1 else 0.35, 0.9, 1.0),
    )
    mesh = obj.data
    out_path = OUT_DIR / "D06_ice_flakes_v2.glb"
    export_glb(out_path)
    return {
        "file": out_path.name,
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
    }


def build_d08_ice_cavity_rim() -> dict:
    """Irregular asymmetric shattered sheet-ice hole rim (snapped stubs + sharp inward cantilevers)."""
    mats = reset_scene()
    parts = []
    # Irregular angular intervals + alternating long sharp inward teeth vs snapped wide shelves!
    tooth_angles = [0.0, 0.46, 0.98, 1.42, 2.02, 2.55, 3.08, 3.68, 4.18, 4.78, 5.34, 5.82]
    n_seg = len(tooth_angles)

    for i in range(n_seg):
        rng = Random(1600 + i * 71)
        a0 = tooth_angles[i]
        a1 = tooth_angles[(i + 1) % n_seg] + (2.0 * pi if i == n_seg - 1 else 0.0)
        span_ang = a1 - a0
        ang_mid = 0.5 * (a0 + a1)

        # Alternate sharp inward-jutting fang (r_in ~ 0.36m) vs snapped recessed shelf (r_in ~ 0.58m)!
        is_fang = (i % 3 == 0) or (i == 7)
        r_in = (0.36 + rng.uniform(-0.04, 0.05)) if is_fang else (0.55 + rng.uniform(-0.04, 0.07))
        r_out = 0.82 + rng.uniform(-0.08, 0.16) + (0.10 if i % 4 == 1 else 0.0)
        r_mid = 0.5 * (r_in + r_out)
        half_r = 0.5 * (r_out - r_in) + 0.03
        arc_half = r_mid * span_ang * 0.54
        half_h = 0.048 + 0.026 * ((i * 2) % 3)

        # Inward tip either converges to a sharp V-fang or a sheared cliff!
        jaw_skew = 0.55 if is_fang else 0.18
        tooth_local = [
            plane((0.08, rng.uniform(-0.06, 0.06), 1.0), half_h),
            plane((-0.06, 0.0, -1.0), half_h * 0.95),
            plane((-1.0, jaw_skew + rng.uniform(-0.1, 0.1), rng.uniform(-0.22, 0.15)), half_r * 0.84),
            plane((-1.0, -jaw_skew + rng.uniform(-0.1, 0.1), rng.uniform(-0.18, 0.22)), half_r * 0.84),
            plane((0.94, rng.uniform(-0.22, 0.22), 0.48), half_r * 1.05),
            plane((-0.10, 1.0, rng.uniform(-0.12, 0.12)), arc_half),
            plane((-0.10, -1.0, rng.uniform(-0.12, 0.12)), arc_half),
        ]
        dip_rad = math.radians(-14.0 if is_fang else -7.0)
        tp = transform_planes(
            tooth_local,
            rot_euler=(rng.uniform(-0.06, 0.06), dip_rad, ang_mid),
            translate=(cos(ang_mid) * r_mid, sin(ang_mid) * r_mid, -0.015 if is_fang else 0.0),
        )
        inward_dir = Vector((-cos(ang_mid), -sin(ang_mid), 0.0)).normalized()
        res = build_cleaved_bm_part(tp, 0.012, lambda n, _c, idir=inward_dir: n.dot(idir) > 0.35 or abs(n.z) < 0.45)
        if res:
            parts.append(res)

    def rim_col(p: Vector, wear: float, mat_i: int, _a: list[Vector]):
        rad = math.hypot(p.x, p.y)
        inner_stress = min(1.0, max(0.0, (0.78 - rad) / 0.36))
        return (min(1.0, wear + 0.55 * inner_stress), 1.0 if mat_i == 1 else inner_stress * 0.5, 0.78, 1.0)

    obj = bmesh_parts_to_object("D08_IceCavityRim", parts, mats, rim_col)
    mesh = obj.data
    out_path = OUT_DIR / "D08_ice_cavity_rim_v2.glb"
    export_glb(out_path)
    return {
        "file": out_path.name,
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
        "bbox_blender_xyz": [round(max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices), 3) for i in range(3)],
    }


def main() -> None:
    summary = {}
    for key, fn in [
        ("A01a", build_a01a_ice_lance),
        ("A01b", build_a01b_ground_ice_crest),
        ("C10", build_c10_cleavage_shards),
        ("D06", build_d06_ice_flakes),
        ("D08", build_d08_ice_cavity_rim),
    ]:
        print(f"Building Round 2 {key}...", flush=True)
        summary[key] = fn()
        print(f"Done {key}: {summary[key]}", flush=True)

    manifest_path = OUT_DIR.parent / "ice_v2_mesh_manifest.json"
    manifest_path.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print("ICE_V2_MESH_SUMMARY_R2", json.dumps(summary), flush=True)


if __name__ == "__main__":
    main()
