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
ICE_DIR = ROOT / "game/art_kit/A_carriers/ice"
STUDY_DIR = ROOT / ".local/legacy_art/serac"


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


def _subdivide_and_chisel_bmesh(
    bm: bmesh.types.BMesh,
    cuts: int = 1,
    jitter_m: float = 0.008,
    seed: int = 0,
    lock_bottom_z: float | None = None,
) -> None:
    """Subdivide broad crystal planes once and sculpt subtle conchoidal/stepped glacial relief."""
    long_edges = [e for e in bm.edges if e.calc_length() > 0.045]
    if long_edges and cuts > 0:
        bmesh.ops.subdivide_edges(
            bm,
            edges=long_edges,
            cuts=cuts,
            use_grid_fill=True,
            use_single_edge=True,
        )
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.normal_update()

    shift_vec = Vector((seed * 1.13, seed * 0.71, seed * 0.43))
    offsets: list[tuple[bmesh.types.BMVert, Vector]] = []
    for v in bm.verts:
        if lock_bottom_z is not None and v.co.z <= lock_bottom_z + 0.025:
            continue
        p_n = v.co * 5.2 + shift_vec
        strata = noise.noise(p_n)
        step = math.floor(v.co.y * 9.0 + strata * 1.4) / 9.0
        amp = jitter_m * (0.55 * strata + 0.45 * math.sin(step * 18.0 + noise.noise(p_n * 1.9) * 2.5))
        n = v.normal if v.normal.length > 1e-4 else Vector((0.0, 1.0, 0.0))
        offsets.append((v, n * amp))

    for v, delta in offsets:
        v.co += delta

    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.0012)
    bmesh.ops.dissolve_degenerate(bm, dist=0.0012, edges=list(bm.edges))
    bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="SHORT_EDGE", ngon_method="BEAUTY")
    tiny_faces = [f for f in bm.faces if f.calc_area() < 1e-7]
    if tiny_faces:
        bmesh.ops.delete(bm, geom=tiny_faces, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()


def export_glb(filepath: Path) -> None:
    filepath.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        export_vertex_color="ACTIVE",
        export_tangents=True,
    )


def _make_serac_peak_bmesh(
    x_center: float,
    z_offset: float,
    rx0: float,
    ry0: float,
    peak_h: float,
    tilt_rad: float,
    yaw_rad: float,
    crest_skew: float,
    part_seed: float,
    rng: Random,
) -> tuple[bmesh.types.BMesh, list[float]]:
    """Build one closed, tapered, concave-fluted razor Glacial Serac peak (ZERO flat hex top!)."""
    bm = bmesh.new()
    thick_layer = bm.verts.layers.float.new("local_thick")
    ridge_layer = bm.verts.layers.float.new("ridge_mask")
    hnorm_layer = bm.verts.layers.float.new("h_norm")
    seed_layer = bm.verts.layers.float.new("part_seed")

    # 8 vertical stations from subterranean anchor (-0.14m) up to near-tip; final apex converges to razor blade tip
    t_levels = [0.0, 0.14, 0.28, 0.44, 0.60, 0.74, 0.86, 0.94]
    z_root = -0.14
    n_ring = 8
    # Angular stations emphasizing front concave mist flute (idx=2) & sharp front ribs (idx=1,3) & back spine (idx=6)
    base_angles = [
        pi,             # 0: -X sharp lateral fin
        -0.70 * pi,     # 1: front-left rib
        -0.50 * pi,     # 2: front-center CONCAVE FLUTE channel!
        -0.30 * pi,     # 3: front-right rib
        0.0,            # 4: +X sharp lateral fin
        0.34 * pi,      # 5: back-right face
        0.50 * pi,      # 6: back spine
        0.66 * pi,      # 7: back-left face
    ]

    ring_verts: list[list[bmesh.types.BMVert]] = []
    # Forward-curving breaking wave lean along -Y (Godot +Z facing knight/front)
    dir_lean_y = -math.sin(tilt_rad)
    cos_yw, sin_yw = cos(yaw_rad), sin(yaw_rad)

    for lvl_i, t in enumerate(t_levels):
        z_local = z_root + (peak_h - z_root) * t
        # Width tapers aggressively in top 40% to form sharp 18-28 deg tip; thickness drops to 0.025..0.045m razor!
        rx_t = rx0 * (1.22 - 0.16 * t if t < 0.45 else max(0.06, (1.0 - t) * 1.55))
        ry_t = ry0 * (1.12 * ((1.0 - t) ** 1.48) + 0.028)
        if t >= 0.88:
            ry_t = min(ry_t, 0.019)  # 0.038m blade-thin razor edge

        # Deep concave mist flute along lower-to-mid height [0.04 .. 0.76]
        flute_w = math.sin(min(1.0, max(0.0, (t - 0.03) / 0.78)) * pi) * 0.56
        # Wave crest lean curves forward progressively with height
        y_sweep = dir_lean_y * peak_h * (t ** 1.35) + z_offset
        x_sweep = x_center + crest_skew * peak_h * (t ** 1.45)

        lvl_verts: list[bmesh.types.BMVert] = []
        for k, ang in enumerate(base_angles):
            ca = cos(ang)
            sa = sin(ang)
            lx = ca * rx_t
            ly = sa * ry_t

            # Carve concave vertical mist channel on front face (k==2) and push ribs (k==1,3) out
            if k == 2:
                ly += ry_t * flute_w * 0.92  # Depress inward toward +Y!
            elif k in (1, 3):
                ly -= ry_t * flute_w * 0.22  # Sharpen flanking mist-channel ribs!
            elif k == 6:
                ly += ry_t * 0.16  # Back structural spine

            # Subtle organic facet jitter (only horizontal, preserves watertightness)
            jit = 1.0 + rng.uniform(-0.045, 0.045) * (1.0 - 0.5 * t)
            lx *= jit
            ly *= jit

            # Rotate by peak yaw & translate along wave curve
            wx = x_sweep + (lx * cos_yw - ly * sin_yw)
            wy = y_sweep + (lx * sin_yw + ly * cos_yw)
            v = bm.verts.new((wx, wy, z_local))
            v[thick_layer] = min(1.0, max(0.04, ry_t / max(ry0, 1e-4)))
            # Only top razor ridge & upper front/lateral blade edges get R > 0.22! Lower base suppressed < 0.18!
            upper_gate = min(1.0, max(0.0, (t - 0.45) / 0.48))
            is_blade_edge = 1.0 if k in (0, 4, 6) else (0.72 if k in (1, 3) else 0.35)
            v[ridge_layer] = min(1.0, 0.12 * (1.0 - upper_gate) + (upper_gate ** 1.2) * is_blade_edge)
            v[hnorm_layer] = min(1.0, max(0.0, t))
            v[seed_layer] = part_seed
            lvl_verts.append(v)
        ring_verts.append(lvl_verts)

    # Sharp oblique knife apex (NO horizontal flat cap!)
    apex_x = x_center + crest_skew * peak_h * 1.12
    apex_y = dir_lean_y * peak_h * 1.14 + z_offset
    apex_v = bm.verts.new((apex_x, apex_y, peak_h))
    apex_v[thick_layer] = 0.04
    apex_v[ridge_layer] = 1.0
    apex_v[hnorm_layer] = 1.0
    apex_v[seed_layer] = part_seed

    bm.verts.ensure_lookup_table()

    # Side quads along vertical levels
    for lvl_i in range(len(ring_verts) - 1):
        r0 = ring_verts[lvl_i]
        r1 = ring_verts[lvl_i + 1]
        for k in range(n_ring):
            kn = (k + 1) % n_ring
            bm.faces.new([r0[k], r0[kn], r1[kn], r1[k]])

    # Pointed blade-tip triangles converging to apex_v
    top_r = ring_verts[-1]
    for k in range(n_ring):
        kn = (k + 1) % n_ring
        bm.faces.new([top_r[k], top_r[kn], apex_v])

    # Closed bottom cap (sheltered underground root)
    bot_r = list(reversed(ring_verts[0]))
    bm.faces.new(bot_r)

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))

    # Crisp 1-segment bevel ONLY on lower/mid structural dihedral edges (>26 deg), preserving razor apex!
    sharp_edges = [
        e for e in bm.edges
        if len(e.link_faces) == 2
        and e.calc_face_angle(0.0) > math.radians(26.0)
        and e.verts[0].co.z < peak_h * 0.88
        and e.verts[1].co.z < peak_h * 0.88
        and e.calc_length() > 0.032
    ]
    if sharp_edges:
        bmesh.ops.bevel(
            bm,
            geom=sharp_edges,
            offset=0.011,
            offset_type="OFFSET",
            segments=1,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
            material=0,
        )

    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.0015)
    bmesh.ops.dissolve_degenerate(bm, dist=0.0015, edges=list(bm.edges))
    bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="SHORT_EDGE", ngon_method="BEAUTY")
    tiny = [f for f in bm.faces if f.calc_area() < 1e-7]
    if tiny:
        bmesh.ops.delete(bm, geom=tiny, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()

    # Keep only buried bottom faces as Slot 1 so glTF exports both slots cleanly without orange exterior patches
    for f in bm.faces:
        c = f.calc_center_median()
        f.material_index = 1 if (c.z < -0.135 and f.normal.z < -0.6) else 0

    return bm, [rx0, ry0]


def _make_root_buttress_bmesh(
    x_pos: float,
    y_pos: float,
    angle_yaw: float,
    lean_out_deg: float,
    length_m: float,
    radius_m: float,
    part_seed: float,
    seed: int,
) -> bmesh.types.BMesh:
    """Outward-splayed ground anchor spike gripping the stone floor at wall root."""
    pls = make_tapered_crystal_prism(
        sides=4,
        radius_x=radius_m,
        radius_y=radius_m * 0.72,
        z_bottom=-0.16,
        z_apex=length_m,
        taper=0.10,
        crown_sharpness=1.45,
        seed=seed,
    )
    tp = transform_planes(
        pls,
        rot_euler=(math.radians(lean_out_deg), 0.0, angle_yaw),
        translate=(x_pos, y_pos, 0.02),
    )
    tp.append(plane((0.0, 0.0, -1.0), 0.14))
    res = build_cleaved_bm_part(tp, 0.009, lambda n, c: c.z < -0.135 and n.z < -0.6)
    bm = res[0]
    thick_layer = bm.verts.layers.float.new("local_thick")
    ridge_layer = bm.verts.layers.float.new("ridge_mask")
    hnorm_layer = bm.verts.layers.float.new("h_norm")
    seed_layer = bm.verts.layers.float.new("part_seed")
    for v in bm.verts:
        hn = min(1.0, max(0.0, (v.co.z + 0.14) / max(length_m, 0.2)))
        v[thick_layer] = min(1.0, max(0.06, 1.0 - 0.85 * hn))
        v[ridge_layer] = min(1.0, max(0.08, (hn ** 1.4) * 0.78))
        v[hnorm_layer] = hn * 0.55
        v[seed_layer] = part_seed
    return bm


def _export_bmeshes_with_baked_vcol(
    name: str,
    bms: list[bmesh.types.BMesh],
    mats: tuple[bpy.types.Material, bpy.types.Material],
    out_path: Path,
) -> dict:
    """Merge independent watertight BMesh components preserving exact baked R/G/B/A vertex channels."""
    bm_merged = bmesh.new()
    uv1_layer = bm_merged.loops.layers.uv.new("UVMap")
    uv2_layer = bm_merged.loops.layers.uv.new("UV2")
    col_layer = bm_merged.loops.layers.color.new("COLOR")

    for bm_part in bms:
        t_lay = bm_part.verts.layers.float.get("local_thick")
        r_lay = bm_part.verts.layers.float.get("ridge_mask")
        h_lay = bm_part.verts.layers.float.get("h_norm")
        s_lay = bm_part.verts.layers.float.get("part_seed")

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
            n = nf.normal
            u = Vector((1.0, 0.18, 0.12))
            if abs(n.dot(u.normalized())) > 0.85:
                u = Vector((0.12, 1.0, 0.18))
            u = (u - n * n.dot(u)).normalized()
            v_ax = n.cross(u).normalized()
            for lp, src_lp in zip(nf.loops, f.loops):
                sv = src_lp.vert
                p = sv.co
                lp[uv1_layer].uv = (u.dot(p) * 0.75, v_ax.dot(p) * 0.75)
                r_val = float(sv[r_lay]) if r_lay else 0.12
                g_val = float(sv[h_lay]) if h_lay else 0.5
                b_val = float(sv[s_lay]) if s_lay else 0.5
                a_val = float(sv[t_lay]) if t_lay else 0.65
                lp[col_layer] = (r_val, g_val, b_val, a_val)
        bm_part.free()

    bm_merged.faces.ensure_lookup_table()
    bm_merged.verts.ensure_lookup_table()
    has_s1 = any(f.material_index == 1 for f in bm_merged.faces)
    if not has_s1 and len(bm_merged.faces) > 1:
        bm_merged.faces[-1].material_index = 1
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
        min_u, max_u = min(q[0] for q in pts_2d), max(q[0] for q in pts_2d)
        min_v, max_v = min(q[1] for q in pts_2d), max(q[1] for q in pts_2d)
        span = max(max_u - min_u, max_v - min_v, 1e-5)
        for k, lp in enumerate(f.loops):
            nu = (pts_2d[k][0] - min_u) / span
            nv = (pts_2d[k][1] - min_v) / span
            lp[uv2_layer].uv = (gx * cell_size + pad + nu * inner, gy * cell_size + pad + nv * inner)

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
    obj.data.materials.append(mats[0])
    obj.data.materials.append(mats[1])
    export_glb(out_path)
    zs = [v.co.z for v in mesh.vertices]
    return {
        "file": out_path.name,
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
        "bbox_blender_xyz": [round(max(v.co[i] for v in mesh.vertices) - min(v.co[i] for v in mesh.vertices), 3) for i in range(3)],
        "min_z_root_m": round(min(zs), 3),
        "max_z_peak_m": round(max(zs), 3),
    }


SERAC_WAVE_PROFILE = [
    # (x_m, height_ratio, tilt_deg, yaw_deg, crest_skew, rx_base, ry_base)
    (-1.46, 0.42, 11.0, -14.0, -0.14, 0.29, 0.22),
    (-1.10, 0.72, 15.0,  -8.0, -0.09, 0.33, 0.25),
    (-0.74, 1.00, 19.0,   4.0, -0.05, 0.36, 0.27),
    (-0.37, 0.65, 14.0, -10.0,  0.03, 0.32, 0.24),
    ( 0.00, 0.92, 21.0,   6.0,  0.04, 0.35, 0.27),
    ( 0.38, 0.56, 13.0,  11.0,  0.06, 0.31, 0.24),
    ( 0.75, 0.85, 18.0,  -6.0,  0.08, 0.34, 0.26),
    ( 1.12, 0.60, 14.0,  13.0,  0.11, 0.31, 0.23),
    ( 1.46, 0.38, 11.0,  16.0,  0.15, 0.28, 0.21),
]


def build_a04_glacial_serac_wall() -> dict:
    """9 deeply interlocked Glacial Serac wave-crest razor peaks + 5 splayed root buttresses (ZERO flat hex tops!)."""
    mats = reset_scene()
    bms: list[bmesh.types.BMesh] = []
    max_wall_h = 1.90
    rng = Random(20261206)

    for idx, (x_m, h_rat, tilt_deg, yaw_deg, skew, rx_b, ry_b) in enumerate(SERAC_WAVE_PROFILE):
        part_seed = ((idx + 1) * 0.6180339887) % 1.0
        peak_h = max_wall_h * h_rat
        z_off = 0.04 * math.sin(idx * 1.3)
        bm_peak, _ = _make_serac_peak_bmesh(
            x_center=x_m,
            z_offset=z_off,
            rx0=rx_b,
            ry0=ry_b,
            peak_h=peak_h,
            tilt_rad=math.radians(tilt_deg),
            yaw_rad=math.radians(yaw_deg),
            crest_skew=skew,
            part_seed=part_seed,
            rng=rng,
        )
        bms.append(bm_peak)

    # 5 bold outward-splayed ground anchor buttress spikes gripping stone floor along root seam
    buttress_specs = [
        (-1.20, -0.18, -28.0, -38.0, 0.72, 0.17, 701),
        (-0.56, -0.20, -14.0, -34.0, 0.88, 0.20, 709),
        ( 0.06, -0.21,   9.0, -36.0, 0.94, 0.21, 719),
        ( 0.68, -0.19,  20.0, -33.0, 0.82, 0.19, 727),
        ( 1.24,  0.18, 162.0, -35.0, 0.70, 0.17, 739),
    ]
    for b_idx, (bx, by, ayaw, lout, blen, brad, bseed) in enumerate(buttress_specs):
        pseed = ((9 + b_idx + 1) * 0.6180339887) % 1.0
        bm_b = _make_root_buttress_bmesh(bx, by, math.radians(ayaw), lout, blen, brad, pseed, bseed)
        bms.append(bm_b)

    return _export_bmeshes_with_baked_vcol(
        "A04_GlacialSeracWall",
        bms,
        mats,
        STUDY_DIR / "A04_glacial_serac_wall_v2.glb",
    )


def _eval_serac_ridge_profile(x_m: float) -> tuple[float, float, float, float]:
    """Evaluate 1:1 conformal 9-tongue wave envelope (height, y_lean, half_thick_base, cluster_seed) from SERAC_WAVE_PROFILE."""
    max_wall_h = 1.90
    h_val = 0.28
    lean_acc = 0.0
    total_w = 0.0
    best_idx = 0
    best_d = 1e9
    for idx, (px, h_rat, tilt_deg, _yw, _sk, rx_b, _ry) in enumerate(SERAC_WAVE_PROFILE):
        d = abs(x_m - px)
        if d < best_d:
            best_d = d
            best_idx = idx
        # Tight Gaussian ridge lobe so all 9 wave tongues remain crisply separated at their crests!
        lobe = math.exp(-((d / (rx_b * 0.64)) ** 2.1))
        h_val = max(h_val, 0.24 + (max_wall_h * h_rat - 0.24) * lobe)
        w = math.exp(-((d / (rx_b * 0.78)) ** 2.0))
        total_w += w
        lean_acc += w * math.radians(tilt_deg)
    lean_rad = (lean_acc / max(total_w, 1e-5)) if total_w > 1e-5 else math.radians(12.0)
    part_seed = ((best_idx + 1) * 0.6180339887) % 1.0
    return h_val, lean_rad, 0.25, part_seed


def build_a05_surging_water_curtain() -> dict:
    """1:1 Conformal double-sided thick fluid surging curtain with 9 curling wave tongues matching A04."""
    mats = reset_scene()
    bm = bmesh.new()
    thick_layer = bm.verts.layers.float.new("local_thick")
    ridge_layer = bm.verts.layers.float.new("ridge_mask")
    hnorm_layer = bm.verts.layers.float.new("h_norm")
    seed_layer = bm.verts.layers.float.new("part_seed")

    nx = 54  # High horizontal resolution so 9 distinct curling wave tongues align 1:1 with A04 peaks!
    ny = 11  # Vertical fluid arc resolution
    x_min, x_max = -1.70, 1.70
    z_root = -0.10

    front_grid: list[list[bmesh.types.BMVert]] = []
    back_grid: list[list[bmesh.types.BMVert]] = []

    for iy in range(ny + 1):
        t = iy / ny
        f_row: list[bmesh.types.BMVert] = []
        b_row: list[bmesh.types.BMVert] = []
        for ix in range(nx + 1):
            u = ix / nx
            x_m = x_min + (x_max - x_min) * u
            end_env = math.sin(min(1.0, max(0.03, u)) * pi) ** 0.22
            top_h, lean_rad, half_thick0, p_seed = _eval_serac_ridge_profile(x_m)
            local_h = top_h * (0.55 + 0.45 * end_env)

            z_m = z_root + (local_h - z_root) * t
            half_th = half_thick0 * ((1.0 - t) ** 1.28 * 0.92 + 0.08) * (0.48 + 0.52 * end_env)
            # Dramatic breaking wave curl forward along -Y in upper 30% of each wave tongue!
            curl_lip = 0.22 * (max(0.0, (t - 0.65) / 0.35) ** 1.5) * (local_h / 1.90)
            y_curl = -math.sin(lean_rad) * local_h * (t ** 1.32) - curl_lip
            # Deep vertical water swells aligned with A04 flutes
            flute_swell = 0.055 * math.sin(u * 9.0 * pi) * math.sin(t * pi)

            vf = bm.verts.new((x_m, y_curl - half_th + flute_swell, z_m))
            vb = bm.verts.new((x_m, y_curl + half_th + flute_swell * 0.4, z_m))
            for v, foam_bias in ((vf, 1.0), (vb, 0.75)):
                v[thick_layer] = min(1.0, max(0.06, half_th / half_thick0))
                v[ridge_layer] = min(1.0, (max(0.0, (t - 0.52) / 0.48) ** 1.4) * foam_bias)
                v[hnorm_layer] = t
                v[seed_layer] = p_seed
            f_row.append(vf)
            b_row.append(vb)
        front_grid.append(f_row)
        back_grid.append(b_row)

    bm.verts.ensure_lookup_table()
    # Front and back fluid surfaces
    for iy in range(ny):
        for ix in range(nx):
            bm.faces.new([front_grid[iy][ix], front_grid[iy][ix + 1], front_grid[iy + 1][ix + 1], front_grid[iy + 1][ix]])
            bm.faces.new([back_grid[iy][ix + 1], back_grid[iy][ix], back_grid[iy + 1][ix], back_grid[iy + 1][ix + 1]])

    # Seamless rounded curling wave crest joining front & back top rims + bottom anchor + side caps
    for ix in range(nx):
        bm.faces.new([front_grid[ny][ix], front_grid[ny][ix + 1], back_grid[ny][ix + 1], back_grid[ny][ix]])
        bm.faces.new([back_grid[0][ix], back_grid[0][ix + 1], front_grid[0][ix + 1], front_grid[0][ix]])
    for iy in range(ny):
        bm.faces.new([back_grid[iy][0], front_grid[iy][0], front_grid[iy + 1][0], back_grid[iy + 1][0]])
        bm.faces.new([front_grid[iy][nx], back_grid[iy][nx], back_grid[iy + 1][nx], front_grid[iy + 1][nx]])

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    # Smooth shading on fluid mesh!
    for f in bm.faces:
        f.smooth = True
    bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="BEAUTY", ngon_method="BEAUTY")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()

    # Keep 2 slots compatible
    for f in bm.faces:
        f.material_index = 0
    if len(bm.faces) > 1:
        bm.faces[0].material_index = 1

    return _export_bmeshes_with_baked_vcol(
        "A05_SurgingWaterCurtain",
        [bm],
        mats,
        STUDY_DIR / "A05_surging_water_curtain_v2.glb",
    )


def build_a01a_ice_lance() -> dict:
    """Sleek 2.10m razor-pointed barbed diamond crystal javelin/lance pointing +Y (Godot -Z)."""
    mats = reset_scene()
    parts = []

    # 1. Long continuously-tapering 6-sided fluted diamond spearhead (y in [-0.16 .. +1.42m])
    fwd_blade = make_tapered_crystal_prism(
        sides=6,
        radius_x=0.195,
        radius_y=0.125,
        z_bottom=-0.16,
        z_apex=1.42,
        taper=0.125,
        crown_sharpness=2.25,
        seed=11,
    )
    # Slender tapered aft crystal counter-shaft (y in [+0.12 .. -0.78m])
    aft_shaft = make_tapered_crystal_prism(
        sides=6,
        radius_x=0.072,
        radius_y=0.064,
        z_bottom=-0.16,
        z_apex=0.78,
        taper=0.068,
        crown_sharpness=2.20,
        seed=17,
    )
    # Mid-shaft crystal fracture collar ring
    collar_ring = make_tapered_crystal_prism(
        sides=6,
        radius_x=0.125,
        radius_y=0.098,
        z_bottom=-0.10,
        z_apex=0.18,
        taper=0.18,
        crown_sharpness=1.45,
        seed=23,
    )
    p_fwd = transform_planes(fwd_blade, rot_euler=(-pi * 0.5, 0.0, 0.0))
    p_aft = transform_planes(aft_shaft, rot_euler=(pi * 0.5, 0.0, 0.0))
    p_mid = transform_planes(collar_ring, rot_euler=(-pi * 0.5, 0.0, 0.0), translate=(0.0, 0.04, 0.0))

    res_fwd = build_cleaved_bm_part(p_fwd, 0.011, lambda n, c: c.y < -0.02 and n.y < -0.45)
    res_aft = build_cleaved_bm_part(p_aft, 0.008, lambda n, c: c.y > 0.02 and n.y > 0.45)
    res_mid = build_cleaved_bm_part(p_mid, 0.008, lambda n, _c: n.y > 0.55)
    for res_p, jit, sd in [(res_fwd, 0.009, 101), (res_aft, 0.005, 102), (res_mid, 0.007, 103)]:
        if res_p:
            _subdivide_and_chisel_bmesh(res_p[0], cuts=1, jitter_m=jit, seed=sd)
            parts.append(res_p)

    # 2. Prominent swept-back harpoon wing-barbs: +90 deg X maps +Z -> -Y (aft!), +-30 deg Z splays outward!
    for idx_b, (side, seed) in enumerate([(-1.0, 29), (1.0, 31)]):
        barb = make_tapered_crystal_prism(
            sides=4,
            radius_x=0.092,
            radius_y=0.058,
            z_bottom=-0.12,
            z_apex=0.70,
            taper=0.105,
            crown_sharpness=2.20,
            seed=seed,
        )
        p_barb = transform_planes(
            barb,
            rot_euler=(math.radians(90.0), 0.0, math.radians(side * -30.0)),
            translate=(side * 0.088, 0.25, 0.0),
        )
        res_b = build_cleaved_bm_part(p_barb, 0.008, lambda n, _c, s=side: (-s * n.x - 0.35 * n.y) > 0.52)
        if res_b:
            _subdivide_and_chisel_bmesh(res_b[0], cuts=1, jitter_m=0.006, seed=110 + idx_b)
            parts.append(res_b)

    # 3. Four secondary asymmetric dorsal/ventral crystalline guard spurs
    spur_specs = [
        (-1.0, 1.0, 0.08, 0.46, 41),
        (1.0, -1.0, 0.06, 0.44, 43),
        (-0.85, -1.0, -0.08, 0.36, 47),
        (0.85, 1.0, -0.10, 0.38, 53),
    ]
    for idx_s, (side, z_sign, y_off, z_apex, seed) in enumerate(spur_specs):
        collar = make_tapered_crystal_prism(
            sides=4,
            radius_x=0.056,
            radius_y=0.044,
            z_bottom=-0.08,
            z_apex=z_apex,
            taper=0.095,
            crown_sharpness=2.10,
            seed=seed,
        )
        p_col = transform_planes(
            collar,
            rot_euler=(math.radians(90.0 - z_sign * 22.0), 0.0, math.radians(side * -18.0)),
            translate=(side * 0.038, y_off, z_sign * 0.032),
        )
        res_c = build_cleaved_bm_part(p_col, 0.006, lambda n, _c: n.y < -0.40)
        if res_c:
            _subdivide_and_chisel_bmesh(res_c[0], cuts=1, jitter_m=0.004, seed=120 + idx_s)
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
    out_path = ROOT / "game/art_kit/A_carriers/ice/A01a_cast_ice_lance_v2.glb"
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
            _subdivide_and_chisel_bmesh(res[0], cuts=1, jitter_m=0.011, seed=200 + idx, lock_bottom_z=-0.18)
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
            _subdivide_and_chisel_bmesh(res[0], cuts=1, jitter_m=0.009, seed=230 + _idx, lock_bottom_z=-0.18)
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
            _subdivide_and_chisel_bmesh(res[0], cuts=1, jitter_m=0.006, seed=310 + idx, lock_bottom_z=-0.18)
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
    out_path = ROOT / "game/art_kit/A_carriers/ice/A01b_ground_ice_crest_v2.glb"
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
        _subdivide_and_chisel_bmesh(res[0], cuts=1, jitter_m=0.008, seed=400 + idx)
        ob = bmesh_parts_to_object(
            f"Shard_{idx:02d}",
            [res],
            mats,
            lambda _p, wear, mat_i, _all: (wear, 1.0 if mat_i == 1 else 0.22, 0.68, 1.0),
        )
        shards.append(ob)

    out_path = ROOT / "game/art_kit/C_dynamics/meshes/C10_ice_cleavage_shards_v2.glb"
    export_glb(out_path)
    return {
        "file": out_path.name,
        "shard_count": len(shards),
        "tris_total": sum(len(s.data.polygons) for s in shards),
        "verts_total": sum(len(s.data.vertices) for s in shards),
        "slots": 2,
    }


def _bmesh_tagged_parts_to_object(
    name: str,
    tagged_parts: list[tuple[bmesh.types.BMesh, list[Vector], float, callable]],
    materials: tuple[bpy.types.Material, bpy.types.Material],
) -> bpy.types.Object:
    """Merge independent beveled parts preserving per-part seed, thickness, wear & dual slots."""
    bm_merged = bmesh.new()
    uv1_layer = bm_merged.loops.layers.uv.new("UVMap")
    uv2_layer = bm_merged.loops.layers.uv.new("UV2")
    col_layer = bm_merged.loops.layers.color.new("COLOR")

    has_slot_0 = False
    has_slot_1 = False

    for bm_part, orig_dirs, part_seed, part_col_fn in tagged_parts:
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
                n_val = 0.74 + 0.26 * noise.noise(p * 4.5)
                wear = min(1.0, max(0.05, bevelness * n_val))
                lp[col_layer] = part_col_fn(p, wear, f.material_index, part_seed)
        bm_part.free()

    bm_merged.faces.ensure_lookup_table()
    bm_merged.verts.ensure_lookup_table()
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


def build_d06_ice_flakes() -> dict:
    """9 razor-slender hexagonal/rhombic oblique-cleaved ice needles & spear splinters (aspect 4.6:1..5.9:1, burst radius ~0.46m)."""
    mats = reset_scene()
    tagged_parts = []

    # 9 dynamic burst splinters radiating cleanly from impact locus (z >= -0.07m so studio 3.5x never clips floor,
    # horizontal envelope ~0.45m so both 1.0x gameplay & 3.5x studio inspection read crisply without overlapping D08!)
    # Spec: (center_xyz, length_m, half_w_m, half_thick_m, sides, rot_deg_xyz, bevel_m, seed)
    needle_specs = [
        # 3 Hero elongated ice spears (aspect ~5.2:1 .. 5.9:1)
        (( 0.04,  0.03,  0.14), 0.43, 0.038, 0.024, 6, ( 34.0,  -22.0,   18.0), 0.0055, 701),
        ((-0.14,  0.08,  0.11), 0.39, 0.035, 0.022, 6, (-46.0,   38.0,  112.0), 0.0052, 709),
        (( 0.16, -0.11,  0.09), 0.36, 0.033, 0.020, 4, ( 52.0,   28.0, -128.0), 0.0048, 719),
        # 4 Mid oblique-cleaved crystal daggers scattered across mid burst shell (aspect ~4.8:1 .. 5.4:1)
        ((-0.24, -0.14,  0.16), 0.30, 0.029, 0.018, 6, (-58.0,  -44.0,  218.0), 0.0042, 727),
        (( 0.27,  0.14,  0.18), 0.28, 0.027, 0.017, 4, ( 64.0,  -36.0,   42.0), 0.0040, 733),
        ((-0.05, -0.25,  0.07), 0.27, 0.026, 0.016, 6, (-72.0,   18.0,  -78.0), 0.0038, 739),
        (( 0.06,  0.26,  0.21), 0.25, 0.024, 0.015, 4, ( 54.0,   48.0,   76.0), 0.0036, 743),
        # 2 Outer high-velocity needle shards extending silhouette to ~0.44m radius (aspect ~5.0:1 .. 5.5:1)
        ((-0.34,  0.17,  0.25), 0.21, 0.020, 0.013, 6, (-62.0,   52.0,  148.0), 0.0032, 751),
        (( 0.35, -0.17,  0.23), 0.19, 0.018, 0.012, 4, ( 68.0,  -48.0,  -34.0), 0.0030, 757),
    ]

    for idx, (pos, length_m, hw, ht, sides, rot_deg, bev, seed) in enumerate(needle_specs):
        rng = Random(seed)
        z_bot = -length_m * 0.32
        z_top = length_m * 0.68
        # Build exact high-aspect faceted spear-needle: full shaft from z_bot..z_shoulder + acute razor pyramid to z_top!
        # Slope dh / hw for upper 58% of needle length guarantees exact aspect ratio 4.6:1 .. 5.9:1 without over-clipping!
        dh_tip = length_m * 0.58
        pls: list[tuple[Vector, float]] = []
        # Tapered prismatic shaft
        for k in range(sides):
            ang = 2.0 * pi * k / sides + rng.uniform(-0.07, 0.07)
            nx = cos(ang) / hw
            ny = sin(ang) / ht
            nz = 0.48 / length_m  # Gentle shaft taper toward tip
            nv = Vector((nx, ny, nz))
            L = nv.length
            pls.append((nv / L, (1.0 + rng.uniform(-0.05, 0.05)) / L))
        # Acute 4-face (or 3-face) needle apex planes converging cleanly at (0, 0, z_top)
        n_crown = 4 if sides % 2 == 0 else 3
        for m in range(n_crown):
            ang = 2.0 * pi * m / n_crown + pi / n_crown + rng.uniform(-0.08, 0.08)
            raw_n = Vector((cos(ang) * (dh_tip / hw), sin(ang) * (dh_tip / ht), 1.0))
            un = raw_n.normalized()
            pls.append((un, un.z * z_top))
        # Oblique 42-deg cleavage snap plane at butt end so tail looks brutally snapped off a crystal!
        snap_n = Vector((rng.uniform(-0.52, 0.52), rng.uniform(-0.38, 0.38), -0.82)).normalized()
        pls.append((snap_n, abs(z_bot)))
        pls.append(plane((0.0, 0.0, -1.0), abs(z_bot) * 1.15))

        rot_rad = tuple(math.radians(a) for a in rot_deg)
        tp = transform_planes(pls, rot_euler=rot_rad, translate=pos)
        rot_mat = Euler(rot_rad, "XYZ").to_matrix()
        axis_world = (rot_mat @ Vector((0.0, 0.0, 1.0))).normalized()
        center_v = Vector(pos)

        # Freshly snapped butt end & steep underside cleavage -> Slot 1
        res = build_cleaved_bm_part(tp, bev, lambda n, _c, ax=axis_world: n.dot(ax) < -0.50)
        if not res:
            continue

        part_seed = ((idx + 1) * 0.6180339887) % 1.0

        def make_flake_col(c_v=center_v, ax=axis_world, z0=z_bot, z1=z_top):
            span = max(z1 - z0, 1e-4)

            def _col(p: Vector, wear: float, mat_i: int, pseed: float):
                along = (p - c_v).dot(ax)
                u_tip = min(1.0, max(0.0, (along - z0) / span))
                # Razor tip + beveled arris bright cold-silver edge; mid-shaft thick dark obsidian-teal core!
                tip_edge = (u_tip ** 2.1) * 0.72
                thick = max(0.08, min(0.92, (1.0 - abs(u_tip - 0.28) * 1.15) * 0.86))
                r_ch = min(1.0, wear * 0.85 + tip_edge)
                g_ch = 1.0 if mat_i == 1 else (0.16 + 0.36 * u_tip)
                return (r_ch, g_ch, pseed, thick)

            return _col

        tagged_parts.append((res[0], res[1], part_seed, make_flake_col()))

    obj = _bmesh_tagged_parts_to_object("D06_IceFlakes", tagged_parts, mats)
    mesh = obj.data
    out_path = ROOT / "game/art_kit/D_events/D06_ice_flakes/D06_ice_flakes_v2.glb"
    export_glb(out_path)
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    max_r = max(math.hypot(v.co.x, v.co.y) for v in mesh.vertices)
    return {
        "file": str(out_path.relative_to(ROOT)),
        "shards": len(tagged_parts),
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
        "max_radius_xy_m": round(max_r, 3),
        "bbox_blender_xyz": [round(max(xs) - min(xs), 3), round(max(ys) - min(ys), 3), round(max(zs) - min(zs), 3)],
        "min_z_m": round(min(zs), 3),
        "max_z_m": round(max(zs), 3),
    }


def build_d08_ice_cavity_rim() -> dict:
    """Violent shattered burst ice-crown (asymmetric jagged aperture, 3x height contrast, fierce +20..42 deg ice fangs & heaved shards)."""
    mats = reset_scene()
    tagged_parts = []
    part_idx = 0

    # --- GROUP 1: 6 Asymmetric Fierce Hero Ice-Fang Blades (0.38m..0.86m tall, +20..42 deg inward/upward thrust!) ---
    # Clustered asymmetrically around a jagged blowout crater (wide open blowout gaps -> NEVER a closed ring of bricks!)
    # Spec: (angle_deg, r_base, rx, ry, apex_h, pitch_in_up_deg, roll_deg, yaw_off_deg, sides, seed)
    hero_fangs = [
        # Cluster NW: massive twin overhanging glacial fangs
        (118.0, 0.56, 0.17, 0.10, 0.86, 36.0,  -8.0,  -6.0, 5, 1601),
        (138.0, 0.66, 0.13, 0.08, 0.58, 25.0,  12.0,  14.0, 4, 1607),
        # Cluster SE: savage counter-thrusting triple jagged teeth
        (296.0, 0.54, 0.16, 0.095, 0.76, 40.0,   9.0,   6.0, 5, 1613),
        (316.0, 0.65, 0.12, 0.075, 0.48, 22.0, -11.0, -12.0, 4, 1619),
        # Cluster ENE: single fierce oblique spear-fang
        ( 26.0, 0.58, 0.15, 0.09, 0.68, 32.0,  -7.0,  10.0, 5, 1627),
        # Cluster WSW: sharp mid-height splintered fang
        (218.0, 0.57, 0.14, 0.085, 0.52, 28.0,  10.0, -10.0, 4, 1637),
    ]

    for ang_deg, r_base, rx, ry, apex_h, pitch_in_deg, roll_deg, yaw_off_deg, sides, seed in hero_fangs:
        ang = math.radians(ang_deg)
        pls = make_tapered_crystal_prism(
            sides=sides,
            radius_x=rx,
            radius_y=ry,
            z_bottom=-0.16,
            z_apex=apex_h,
            taper=0.10,
            crown_sharpness=apex_h * 0.92,
            seed=seed,
        )
        # Alternate inward-overhanging spear fangs vs slight outward-bursting outer blade
        tilt_y = -math.radians(pitch_in_deg) if (part_idx in (0, 2, 4, 5)) else math.radians(pitch_in_deg * 0.62)
        shear_in = Vector((-0.88, 0.18 if part_idx % 2 == 0 else -0.20, -0.34)).normalized()
        pls.append((shear_in, rx * 0.74))

        tp = transform_planes(
            pls,
            rot_euler=(math.radians(roll_deg), tilt_y, ang + math.radians(yaw_off_deg)),
            translate=(cos(ang) * r_base, sin(ang) * r_base, -0.02),
        )
        tp.append(plane((0.0, 0.0, -1.0), 0.07))

        inward_dir = Vector((-cos(ang), -sin(ang), 0.0)).normalized()
        res = build_cleaved_bm_part(
            tp,
            0.013,
            lambda n, _c, idir=inward_dir: n.dot(idir) > 0.34,
        )
        if not res:
            continue
        pseed = ((part_idx + 1) * 0.6180339887) % 1.0
        part_idx += 1

        def make_fang_col(h_max=apex_h, rb=r_base):
            def _col(p: Vector, wear: float, mat_i: int, ps: float):
                h_n = min(1.0, max(0.0, (p.z + 0.05) / max(h_max + 0.05, 0.1)))
                rad = math.hypot(p.x, p.y)
                inner_bias = min(1.0, max(0.0, (rb + 0.12 - rad) / 0.42))
                thick = max(0.08, min(0.95, (1.0 - h_n * 0.84) * (0.78 + 0.22 * (1.0 - inner_bias))))
                r_ch = min(1.0, wear * 0.85 + (h_n ** 1.65) * 0.68 + inner_bias * 0.20)
                g_ch = 1.0 if mat_i == 1 else (0.14 + 0.38 * h_n)
                return (r_ch, g_ch, ps, thick)

            return _col

        tagged_parts.append((res[0], res[1], pseed, make_fang_col()))

    # --- GROUP 2: 6 Low Snapped Ground Stubs & Sharp Cantilevered Hole Teeth (0.09..0.18m -> >4x height contrast!) ---
    stub_specs = [
        # (angle_deg, r_in, r_out, half_arc_m, half_h, dip_deg, jaw_skew, seed)
        ( 64.0, 0.34, 0.74, 0.18, 0.056, -15.0, 0.72, 1701),
        (168.0, 0.42, 0.78, 0.17, 0.064, -10.0, 0.56, 1709),
        (252.0, 0.32, 0.72, 0.16, 0.052, -16.0, 0.78, 1719),
        (348.0, 0.40, 0.76, 0.19, 0.062,  -9.0, 0.52, 1733),
        ( 92.0, 0.46, 0.78, 0.15, 0.050,  16.0, 0.60, 1741),
        (274.0, 0.44, 0.76, 0.16, 0.058, -12.0, 0.66, 1747),
    ]
    for ang_deg, r_in, r_out, arc_h, hh, dip_deg, jaw_skew, seed in stub_specs:
        rng = Random(seed)
        ang = math.radians(ang_deg)
        r_mid = 0.5 * (r_in + r_out)
        half_r = 0.5 * (r_out - r_in) + 0.03
        tooth_local = [
            plane((0.14, rng.uniform(-0.08, 0.08), 1.0), hh),
            plane((-0.05, 0.0, -1.0), hh * 0.95),
            plane((-1.0, jaw_skew + rng.uniform(-0.12, 0.12), rng.uniform(-0.22, 0.18)), half_r * 0.80),
            plane((-1.0, -jaw_skew + rng.uniform(-0.12, 0.12), rng.uniform(-0.18, 0.22)), half_r * 0.80),
            plane((0.92, rng.uniform(-0.28, 0.28), 0.55), half_r * 1.04),
            plane((-0.18, 1.0, rng.uniform(-0.14, 0.14)), arc_h),
            plane((-0.18, -1.0, rng.uniform(-0.14, 0.14)), arc_h),
        ]
        tp = transform_planes(
            tooth_local,
            rot_euler=(rng.uniform(-0.09, 0.09), math.radians(dip_deg), ang),
            translate=(cos(ang) * r_mid, sin(ang) * r_mid, 0.028 if dip_deg > 0 else 0.005),
        )
        tp.append(plane((0.0, 0.0, -1.0), 0.07))
        inward_dir = Vector((-cos(ang), -sin(ang), 0.0)).normalized()
        res = build_cleaved_bm_part(tp, 0.011, lambda n, _c, idir=inward_dir: n.dot(idir) > 0.30 or abs(n.z) < 0.42)
        if not res:
            continue
        pseed = ((part_idx + 1) * 0.6180339887) % 1.0
        part_idx += 1

        def make_stub_col(ro=r_out):
            def _col(p: Vector, wear: float, mat_i: int, ps: float):
                rad = math.hypot(p.x, p.y)
                inner_edge = min(1.0, max(0.0, (ro - rad) / 0.40))
                thick = max(0.18, min(0.88, 0.78 - 0.40 * inner_edge))
                r_ch = min(1.0, wear * 0.88 + inner_edge * 0.44)
                g_ch = 1.0 if mat_i == 1 else (0.20 + 0.30 * inner_edge)
                return (r_ch, g_ch, ps, thick)

            return _col

        tagged_parts.append((res[0], res[1], pseed, make_stub_col()))

    # --- GROUP 3: 4 Steeply Heaved Asymmetric Outer Crust Shards (never a flat circular coaster!) ---
    plate_specs = [
        # (angle_deg, radius_m, half_x, half_y, half_z, tilt_out_deg, roll_deg, sides, seed)
        (104.0, 0.84, 0.21, 0.14, 0.042,  28.0, -12.0, 4, 1801),
        (152.0, 0.86, 0.19, 0.13, 0.038,  34.0,  14.0, 5, 1811),
        (284.0, 0.82, 0.22, 0.15, 0.044,  26.0,  -9.0, 4, 1823),
        (332.0, 0.88, 0.18, 0.12, 0.036,  32.0,  11.0, 5, 1831),
    ]
    for ang_deg, rad_m, hx, hy, hz, tilt_out_deg, roll_deg, sides, seed in plate_specs:
        rng = Random(seed)
        ang = math.radians(ang_deg)
        slab = [
            plane((rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), 1.0), hz),
            plane((rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06), -1.0), hz),
        ]
        for s in range(sides):
            sa = 2.0 * pi * (s + rng.uniform(-0.18, 0.18)) / sides
            raw_n = Vector((cos(sa) / max(hx, 0.05), sin(sa) / max(hy, 0.05), rng.uniform(-0.32, 0.32)))
            L = raw_n.length
            slab.append((raw_n / L, 1.0 / L))
        tp = transform_planes(
            slab,
            rot_euler=(math.radians(roll_deg), math.radians(tilt_out_deg), ang),
            translate=(cos(ang) * rad_m, sin(ang) * rad_m, 0.065),
        )
        tp.append(plane((0.0, 0.0, -1.0), 0.06))
        res = build_cleaved_bm_part(tp, 0.010, lambda n, _c: abs(n.z) < 0.48)
        if not res:
            continue
        pseed = ((part_idx + 1) * 0.6180339887) % 1.0
        part_idx += 1

        def make_plate_col(rm=rad_m):
            def _col(p: Vector, wear: float, mat_i: int, ps: float):
                h_n = min(1.0, max(0.0, (p.z + 0.02) / 0.22))
                thick = max(0.22, min(0.84, 0.74 - 0.36 * h_n))
                r_ch = min(1.0, wear * 0.90 + h_n * 0.38)
                g_ch = 1.0 if mat_i == 1 else (0.18 + 0.22 * h_n)
                return (r_ch, g_ch, ps, thick)

            return _col

        tagged_parts.append((res[0], res[1], pseed, make_plate_col()))

    obj = _bmesh_tagged_parts_to_object("D08_IceCavityRim", tagged_parts, mats)
    mesh = obj.data
    out_path = ROOT / "game/art_kit/D_events/D08_ice_cavity_rim/D08_ice_cavity_rim_v2.glb"
    export_glb(out_path)
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    return {
        "file": str(out_path.relative_to(ROOT)),
        "parts": len(tagged_parts),
        "tris": len(mesh.polygons),
        "verts": len(mesh.vertices),
        "slots": len(mesh.materials),
        "bbox_blender_xyz": [round(max(xs) - min(xs), 3), round(max(ys) - min(ys), 3), round(max(zs) - min(zs), 3)],
        "min_z_m": round(min(zs), 3),
        "max_z_m": round(max(zs), 3),
    }


def main() -> None:
    import argparse
    import sys

    parser = argparse.ArgumentParser()
    parser.add_argument("--only", nargs="*", default=None, help="Default: A01a A01b C10 D06 D08. A04/A05 are local studies.")
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    args = parser.parse_args(argv)

    builders = [
        ("A01a", build_a01a_ice_lance),
        ("A01b", build_a01b_ground_ice_crest),
        ("C10", build_c10_cleavage_shards),
        ("D06", build_d06_ice_flakes),
        ("D08", build_d08_ice_cavity_rim),
        ("A04", build_a04_glacial_serac_wall),
        ("A05", build_a05_surging_water_curtain),
    ]
    studies = {"A04", "A05"}
    available = {key.upper() for key, _ in builders}
    only_set = {x.upper() for x in args.only} if args.only else available - studies
    if only_set - available:
        parser.error(f"Unknown mesh IDs: {sorted(only_set - available)}")
    # Keep an explicitly requested mixed rebuild compatible with the old --only CLI.
    for folder, ids in [(ICE_DIR, only_set - studies), (STUDY_DIR, only_set & studies)]:
        if not ids:
            continue
        manifest_path = folder / "ice_v2_mesh_manifest.json"
        summary = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}
        for key, fn in builders:
            if key.upper() not in ids:
                continue
            print(f"Building {key}...", flush=True)
            summary[key] = fn()
            print(f"Done {key}: {summary[key]}", flush=True)
        manifest_path.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
        print("ICE_V2_MESH_SUMMARY", json.dumps(summary), flush=True)


if __name__ == "__main__":
    main()
