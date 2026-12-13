#!/usr/bin/env python3
"""Build GS1 Ice v2.3 Batch 1 Modular Sculpted Ice Kit & Cycles Baked Maps in Blender 4.5.3.

Outputs:
  1. Five watertight manifold GLB archetypes in game/art_kit/A_carriers/ice/kit/:
     - kit_spire_primary.glb   (pivot: bottom center (0,0,0), +Y up, 450-700 tris)
     - kit_buttress_chunk.glb  (pivot: bottom center (0,0,0), +Y up, 350-550 tris)
     - kit_crest_blade.glb     (pivot: root center (0,0,0), +Y tip, +Z razor front edge, 280-450 tris)
     - kit_arc_segment.glb     (pivot: centroid (0,0,0), +Z spline tangent, 300-450 tris)
     - kit_bolus_core.glb      (pivot: centroid (0,0,0), poleless faceted core, 500-750 tris)
  2. Shared 2048x2048 UV1 Atlas & Cycles Selected-to-Active linear textures in game/art_kit/B_media/ice/textures/:
     - kit_ice_normal_v2_3.png       (2048x2048 RGB8 tangent-space normal)
     - kit_ice_masks_v2_3.png        (2048x2048 RGBA8 linear: R=RayThickness, G=ConvexCurvature, B=CavityAO, A=MicroRoughness)
     - ice_interior_cracks_v2_3.png  (1024x1024 RGBA8 seamless: R=Bubbles, G=ShallowCracks, B=DeepSheets, A=BrushBreakup)
     + matching Godot .import files (compress/mode=2, mipmaps/generate=true)
  3. Audit board in .local/ice_boards/batch1_00_kit_sculpt_and_bake_audit.png
"""

from __future__ import annotations

from itertools import combinations
import json
import math
from math import atan2, cos, pi, radians, sin, sqrt
from pathlib import Path
from random import Random
import struct
import sys
import zlib

SIDE_CAR_ONLY = "--export-sidecar-only" in sys.argv
if not SIDE_CAR_ONLY:
    import bmesh
    import bpy
    from mathutils import Euler, Matrix, Vector, noise
    from mathutils.bvhtree import BVHTree
    import numpy as np


ROOT = Path(__file__).resolve().parents[3]
KIT_DIR = ROOT / "game/art_kit/A_carriers/ice/kit"
TEX_DIR = ROOT / "game/art_kit/B_media/ice/textures"
AUDIT_PATH = ROOT / ".local/ice_boards/batch1_00_kit_sculpt_and_bake_audit.png"

ATLAS_SIZE = 2048
CRACK_TEX_SIZE = 1024


# ---------------------------------------------------------------------------
# Lossless PNG I/O (zero color-management distortion for linear data textures)
# ---------------------------------------------------------------------------

def write_png_rgb8(path: Path, rgb: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, c = rgb.shape
    assert c == 3 and rgb.dtype == np.uint8

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + tag
            + payload
            + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    scanlines = b"".join(b"\x00" + rgb[row].tobytes() for row in range(h))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(scanlines, 6)) + chunk(b"IEND", b""))


def write_png_rgba8(path: Path, rgba: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, c = rgba.shape
    assert c == 4 and rgba.dtype == np.uint8

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + tag
            + payload
            + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    scanlines = b"".join(b"\x00" + rgba[row].tobytes() for row in range(h))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(scanlines, 6)) + chunk(b"IEND", b""))


def write_godot_texture_import(tex_path: Path, is_normal: bool) -> None:
    """Create a compliant Godot 4.5 .import stub before engine import if missing."""
    imp_path = tex_path.with_name(tex_path.name + ".import")
    if imp_path.exists():  # Keep the Godot UID and reviewed import settings on a rebake.
        return
    res_src = "res://" + tex_path.relative_to(ROOT / "game").as_posix()
    normal_mode = 1 if is_normal else 2
    content = (
        '[remap]\n\n'
        'importer="texture"\n'
        'type="CompressedTexture2D"\n\n'
        '[deps]\n\n'
        f'source_file="{res_src}"\n\n'
        '[params]\n\n'
        'compress/mode=2\n'
        'compress/high_quality=true\n'
        'compress/hdr_compression=1\n'
        f'compress/normal_map={normal_mode}\n'
        'compress/channel_pack=0\n'
        'mipmaps/generate=true\n'
        'mipmaps/limit=-1\n'
        'roughness/mode=0\n'
        'roughness/src_normal=""\n'
        'process/fix_alpha_border=false\n'
        'process/premult_alpha=false\n'
        'process/normal_map_invert_y=false\n'
        'process/hdr_as_srgb=false\n'
        'process/hdr_clamp_exposure=false\n'
        'process/size_limit=0\n'
        'detect_3d/compress_to=0\n'
    )
    imp_path.write_text(content, encoding="utf-8")


# ---------------------------------------------------------------------------
# Math & Sculpted Polyhedral BMesh Utilities
# ---------------------------------------------------------------------------

def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - edge0) / max(edge1 - edge0, 1e-6)))
    return t * t * (3.0 - 2.0 * t)


def plane(axis: tuple[float, float, float] | Vector, offset: float) -> tuple[Vector, float]:
    return Vector(axis).normalized(), float(offset)


def make_plane_through_point(point: tuple[float, float, float] | Vector, normal: tuple[float, float, float] | Vector) -> tuple[Vector, float]:
    n = Vector(normal).normalized()
    return n, n.dot(Vector(point))


def build_convex_bmesh_from_planes(planes: list[tuple[Vector, float]]) -> bmesh.types.BMesh:
    """Intersect convex half-spaces n.p <= d into a strictly watertight manifold BMesh."""
    pts: list[Vector] = []
    for triple in combinations(planes, 3):
        axes, offsets = zip(*triple)
        mat = Matrix(axes)
        if abs(mat.determinant()) < 1e-5:
            continue
        p = mat.inverted() @ Vector(offsets)
        if all(n.dot(p) <= d + 2e-4 for n, d in planes) and all((v - p).length > 6e-4 for v in pts):
            pts.append(p)
    assert len(pts) >= 4, f"Degenerate convex half-space set ({len(pts)} verts)"

    faces_idx: list[list[int]] = []
    for n, d in planes:
        ring = [i for i, p in enumerate(pts) if abs(n.dot(p) - d) < 8e-4]
        if len(ring) < 3:
            continue
        fc = sum((pts[i] for i in ring), Vector()) / len(ring)
        u = n.orthogonal().normalized()
        v = n.cross(u).normalized()
        ordered = sorted(ring, key=lambda i: atan2(v.dot(pts[i] - fc), u.dot(pts[i] - fc)))
        faces_idx.append(ordered)

    bm = bmesh.new()
    bm_verts = [bm.verts.new(p) for p in pts]
    bm.verts.ensure_lookup_table()
    for ring in faces_idx:
        try:
            bm.faces.new([bm_verts[i] for i in ring])
        except ValueError:
            pass

    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.0015)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    return bm


def make_bmesh_object(name: str, bm: bmesh.types.BMesh, mats: tuple[bpy.types.Material, bpy.types.Material]) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mats[0])
    obj.data.materials.append(mats[1])
    return obj


def apply_all_modifiers(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def boolean_carve(target: bpy.types.Object, cutter_bm: bmesh.types.BMesh, cutter_name: str, mats: tuple[bpy.types.Material, bpy.types.Material]) -> None:
    cutter_obj = make_bmesh_object(cutter_name, cutter_bm, mats)
    cutter_bm.free()
    mod = target.modifiers.new(name=f"Bool_{cutter_name}", type="BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter_obj
    bpy.ops.object.select_all(action="DESELECT")
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter_obj, do_unlink=True)


def make_sculpted_flute_cutter(
    p0: tuple[float, float, float],
    p1: tuple[float, float, float],
    radius_xy: tuple[float, float],
    segs: int = 20,
) -> bmesh.types.BMesh:
    """Create a constant-radius sweeping cylinder cutter to carve open hollow-ground concave flutes."""
    v0 = Vector(p0)
    v1 = Vector(p1)
    axis = v1 - v0
    length = axis.length
    z_dir = axis.normalized()
    ref = Vector((1.0, 0.0, 0.0)) if abs(z_dir.x) < 0.85 else Vector((0.0, 1.0, 0.0))
    x_dir = ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    bm = bmesh.new()
    slices = 3
    rings: list[list[bmesh.types.BMVert]] = []
    for j in range(slices + 1):
        t = j / slices
        center = v0 + z_dir * (t * length)
        rx = radius_xy[0]
        ry = radius_xy[1]
        ring = []
        for i in range(segs):
            ang = 2.0 * pi * i / segs
            p = center + x_dir * (cos(ang) * rx) + y_dir * (sin(ang) * ry)
            ring.append(bm.verts.new(p))
        rings.append(ring)

    bm.verts.ensure_lookup_table()
    for j in range(slices):
        r0 = rings[j]
        r1 = rings[j + 1]
        for i in range(segs):
            inext = (i + 1) % segs
            bm.faces.new([r0[i], r0[inext], r1[inext], r1[i]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def make_box_wedge_cutter(planes: list[tuple[Vector, float]]) -> bmesh.types.BMesh:
    return build_convex_bmesh_from_planes(planes)


def verify_manifold(mesh: bpy.types.Mesh) -> bool:
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    ok = len(bm.edges) > 0 and all(e.is_manifold for e in bm.edges)
    bm.free()
    return ok


def clean_manifold_bmesh(obj: bpy.types.Object, merge_dist: float = 0.0020) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=merge_dist)
    bmesh.ops.dissolve_degenerate(bm, dist=merge_dist * 0.8, edges=list(bm.edges))
    bm.edges.ensure_lookup_table()
    open_edges = [e for e in bm.edges if len(e.link_faces) == 1]
    if open_edges:
        bmesh.ops.holes_fill(bm, edges=open_edges)
    bmesh.ops.triangulate(bm, faces=list(bm.faces), quad_method="SHORT_EDGE", ngon_method="BEAUTY")
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


# ---------------------------------------------------------------------------
# Five Sculpted Kit Archetype Builders (Strict 70/20/10 Asymmetry, Zero Flat Tops)
# ---------------------------------------------------------------------------

def build_asymmetric_prism_planes(
    angles_deg: list[float],
    radii: list[float],
    z_min: float,
    z_top_limit: float,
    taper_slopes: list[float],
) -> list[tuple[Vector, float]]:
    """Build irregular cross-section spire/chunk with 1-2 dominant broad planar faces."""
    pls: list[tuple[Vector, float]] = [plane((0.0, 0.0, -1.0), -z_min), plane((0.0, 0.0, 1.0), z_top_limit)]
    for ang_d, rad, slope in zip(angles_deg, radii, taper_slopes):
        a = radians(ang_d)
        raw = Vector((cos(a), sin(a), slope))
        u = raw.normalized()
        # Passes at radius `rad` at z = 0
        pls.append((u, rad * (u.x * cos(a) + u.y * sin(a))))
    return pls


def build_kit_spire_primary(mats) -> bpy.types.Object:
    """Asymmetric chiseled main crystal spire (~1.90m tall, acute 38-42 deg oblique spear-chisel tip + diagonal waist wedge)."""
    # Note Blender -Y maps to Godot +Z (viewer-facing hero planes face -Y with diagonal secondary ridge!).
    angles = [-94.0, -34.0, 28.0, 108.0, 174.0]
    radii = [0.22, 0.24, 0.23, 0.22, 0.25]
    taper = [0.080, 0.075, 0.092, 0.080, 0.088]
    pls = build_asymmetric_prism_planes(angles, radii, z_min=0.0, z_top_limit=2.12, taper_slopes=taper)
    # Acute asymmetric 38-42 deg spear-chisel apex (sharp single oblique ridge peaking near z=1.90!)
    pls.append(make_plane_through_point((0.0, 0.0, 1.92), (0.28, -0.78, 0.56)))     # primary steep oblique blade face
    pls.append(make_plane_through_point((0.0, 0.0, 1.92), (-0.70, 0.42, 0.58)))    # sharp counter-chisel peak meeting apex
    pls.append(make_plane_through_point((-0.02, 0.02, 1.82), (0.68, 0.46, 0.57)))  # lower side chisel shoulder bevel
    # Oblique secondary planar split across front-left wall (breaks flat front value without truncating spire height)
    pls.append(make_plane_through_point((-0.04, -0.19, 0.42), (-0.46, -0.87, 0.15)))
    # Subtle natural tilt bevel near base
    pls.append(make_plane_through_point((-0.24, -0.18, 0.14), (-0.42, -0.86, -0.10)))

    bm = build_convex_bmesh_from_planes(pls)
    obj = make_bmesh_object("kit_spire_primary_sculpt", bm, mats)
    bm.free()

    # 1. Oblique crystallographic V-wedge cleavage step (replaces square notch with crisp ~55 deg glacial shear!)
    notch_pls = [
        plane((-1.0, 0.0, 0.0), 0.35),
        plane((1.0, 0.0, 0.0), 0.45),
        plane((0.0, -1.0, 0.0), 0.45),
        plane((0.0, 1.0, 0.0), 0.45),
        make_plane_through_point((0.05, -0.03, 0.78), (0.48, -0.26, -0.84)),
        make_plane_through_point((0.03, -0.02, 1.24), (-0.68, 0.22, 0.70)),
        make_plane_through_point((0.07, -0.04, 0.96), (-0.82, -0.48, 0.31)),
    ]
    boolean_carve(obj, make_box_wedge_cutter(notch_pls), "SpireWaistStep", mats)

    # 2. Open grazing hollow-ground ice flutes extending past boundaries (no oval craters!)
    boolean_carve(obj, make_sculpted_flute_cutter((-0.56, -0.45, -0.35), (-0.36, -0.30, 2.20), (0.46, 0.46)), "SpireFluteA", mats)
    boolean_carve(obj, make_sculpted_flute_cutter((0.54, -0.36, 0.72), (0.38, -0.24, 2.25), (0.44, 0.44)), "SpireFluteB", mats)

    # 3. Localized asymmetric edge chip notches
    for c_i, (pt, n_cut) in enumerate([
        ((-0.16, -0.17, 1.24), (-0.65, -0.68, 0.34)),
        ((0.19, 0.05, 0.62), (0.78, 0.42, -0.45)),
        ((-0.08, 0.19, 1.48), (-0.42, 0.72, 0.55)),
    ]):
        chip_bm = bmesh.new()
        bmesh.ops.create_cube(chip_bm, size=0.45)
        n_v = Vector(n_cut).normalized()
        rot = n_v.to_track_quat("Z", "Y").to_matrix().to_4x4()
        mat = Matrix.Translation(Vector(pt) + n_v * 0.21) @ rot
        bmesh.ops.transform(chip_bm, matrix=mat, verts=chip_bm.verts)
        boolean_carve(obj, chip_bm, f"SpireChip_{c_i}", mats)

    clean_manifold_bmesh(obj, 0.0020)
    return obj


def build_kit_buttress_chunk(mats) -> bpy.types.Object:
    """Broad grounded stepped glacial block (~0.92m tall, 1.3:1 aspect, >=70% wide quiet faces, sloped shoulders)."""
    angles = [-92.0, -30.0, 28.0, 96.0, 162.0]
    radii = [0.33, 0.35, 0.34, 0.36, 0.37]
    taper = [0.22, 0.18, 0.26, 0.20, 0.22]
    pls = build_asymmetric_prism_planes(angles, radii, z_min=0.0, z_top_limit=0.98, taper_slopes=taper)
    # Multi-tier sloped crystal shoulder ridge (sturdy body, no fragile fin or flat top)
    pls.append(make_plane_through_point((0.0, -0.02, 0.92), (0.16, -0.74, 0.78)))
    pls.append(make_plane_through_point((-0.06, 0.08, 0.90), (-0.70, 0.42, 0.72)))
    pls.append(make_plane_through_point((0.10, 0.06, 0.86), (0.74, 0.32, 0.74)))

    bm = build_convex_bmesh_from_planes(pls)
    obj = make_bmesh_object("kit_buttress_chunk_sculpt", bm, mats)
    bm.free()

    # Sturdy asymmetric stepped shoulder shelf on left-front quadrant (stops well clear of back half)
    step_pls = [
        plane((-1.0, 0.0, 0.0), 0.55),
        make_plane_through_point((-0.06, -0.04, 0.52), (0.86, 0.46, 0.18)),
        plane((0.0, -1.0, 0.0), 0.55),
        plane((0.0, 1.0, 0.0), 0.55),
        plane((0.0, 0.0, 1.0), 1.25),
        make_plane_through_point((-0.14, -0.10, 0.50), (-0.18, -0.28, -0.94)),
    ]
    boolean_carve(obj, make_box_wedge_cutter(step_pls), "ButtressTerrace", mats)

    # Open sweeping grazing concave flute across front-right flank (no crater hole!)
    boolean_carve(obj, make_sculpted_flute_cutter((0.54, -0.44, -0.28), (0.42, -0.32, 1.18), (0.48, 0.48)), "ButtressFlute", mats)
    chip_bm = bmesh.new()
    bmesh.ops.create_cube(chip_bm, size=0.38)
    n_v = Vector((-0.68, -0.58, 0.44)).normalized()
    bmesh.ops.transform(chip_bm, matrix=Matrix.Translation(Vector((-0.24, -0.22, 0.36)) + n_v * 0.18) @ n_v.to_track_quat("Z", "Y").to_matrix().to_4x4(), verts=chip_bm.verts)
    boolean_carve(obj, chip_bm, "ButtressChip", mats)

    clean_manifold_bmesh(obj, 0.0020)
    return obj


def build_kit_crest_blade(mats) -> bpy.types.Object:
    """Swept razor wedge ice blade (~1.52m tall +Y_gd/+Z_bl, +Z_gd/-Y_bl thin edge, non-periodic notches)."""
    # 9-station explicit chiseled loft: z from 0.0 to 1.52m
    # Each tuple: (z_bl, y_back, y_front, half_spine_x, half_mid_x, y_mid)
    stations = [
        (0.00, 0.16, -0.40, 0.095, 0.056, -0.08),
        (0.24, 0.14, -0.39, 0.090, 0.052, -0.08),
        (0.42, 0.13, -0.35, 0.084, 0.048, -0.07),
        (0.54, 0.12, -0.23, 0.078, 0.044, -0.05),   # non-periodic broken shard step #1
        (0.68, 0.11, -0.33, 0.072, 0.040, -0.06),
        (0.92, 0.09, -0.26, 0.060, 0.032, -0.04),
        (1.04, 0.08, -0.15, 0.052, 0.026, -0.02),   # asymmetric broken shard step #2
        (1.22, 0.06, -0.19, 0.036, 0.018, -0.03),
        (1.52, 0.02, -0.03, 0.010, 0.006, 0.00),    # acute swept blade tip (~1.52m)
    ]

    bm = bmesh.new()
    rings: list[list[bmesh.types.BMVert]] = []
    for z_bl, y_b, y_f, hx_b, hx_m, y_m in stations:
        # Counter-clockwise around blade perimeter looking down +Z_bl:
        # 0: front razor right, 1: mid cheek right, 2: back spine right, 3: back spine left, 4: mid cheek left, 5: front razor left
        hx_edge = 0.0055 if z_bl < 1.4 else 0.0035
        pts = [
            Vector((hx_edge, y_f, z_bl)),
            Vector((hx_m, y_m, z_bl)),
            Vector((hx_b, y_b, z_bl)),
            Vector((-hx_b, y_b, z_bl)),
            Vector((-hx_m, y_m, z_bl)),
            Vector((-hx_edge, y_f, z_bl)),
        ]
        rings.append([bm.verts.new(p) for p in pts])

    bm.verts.ensure_lookup_table()
    m_ring = len(rings[0])
    for s_i in range(len(rings) - 1):
        r0 = rings[s_i]
        r1 = rings[s_i + 1]
        for k in range(m_ring):
            kn = (k + 1) % m_ring
            bm.faces.new([r0[k], r0[kn], r1[kn], r1[k]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))

    obj = make_bmesh_object("kit_crest_blade_sculpt", bm, mats)
    bm.free()

    # Open shallow grazing cheek flute along right face
    boolean_carve(obj, make_sculpted_flute_cutter((0.58, -0.08, -0.25), (0.55, -0.02, 1.75), (0.52, 0.52)), "BladeFlute", mats)
    clean_manifold_bmesh(obj, 0.0020)
    return obj


def build_kit_arc_segment(mats) -> bpy.types.Object:
    """Interlocking spline crystal prism (~1.18m along Y_bl / Z_gd, both ends 42-48 deg pyramidal tenon cones)."""
    pls: list[tuple[Vector, float]] = []
    angles_xz = [-85.0, -18.0, 52.0, 128.0, 195.0]
    radii_xz = [0.22, 0.24, 0.21, 0.25, 0.23]
    for ad, rad in zip(angles_xz, radii_xz):
        a = radians(ad)
        pls.append((Vector((cos(a), 0.02 * sin(a * 2.0), sin(a))).normalized(), rad))

    for ang_d in [-50.0, 42.0, 145.0, 228.0]:
        a = radians(ang_d)
        raw = Vector((cos(a) * 0.92, 1.02, sin(a) * 0.92)).normalized()
        pls.append((raw, raw.y * 0.59))

    for ang_d in [-35.0, 58.0, 158.0, 240.0]:
        a = radians(ang_d)
        raw = Vector((cos(a) * 0.92, -1.02, sin(a) * 0.92)).normalized()
        pls.append((raw, -raw.y * 0.59))

    bm = build_convex_bmesh_from_planes(pls)
    obj = make_bmesh_object("kit_arc_segment_sculpt", bm, mats)
    bm.free()

    # Open end-to-end grazing cheek flute + edge chip (no enclosed pill crater!)
    boolean_carve(obj, make_sculpted_flute_cutter((0.44, -0.78, 0.42), (0.48, 0.78, 0.36), (0.46, 0.46)), "ArcFlute", mats)
    chip_bm = bmesh.new()
    bmesh.ops.create_cube(chip_bm, size=0.30)
    n_v = Vector((-0.65, 0.32, 0.68)).normalized()
    bmesh.ops.transform(chip_bm, matrix=Matrix.Translation(Vector((-0.17, 0.10, 0.17)) + n_v * 0.14) @ n_v.to_track_quat("Z", "Y").to_matrix().to_4x4(), verts=chip_bm.verts)
    boolean_carve(obj, chip_bm, "ArcChip", mats)

    clean_manifold_bmesh(obj, 0.0020)
    c = sum((v.co for v in obj.data.vertices), Vector()) / max(len(obj.data.vertices), 1)
    for v in obj.data.vertices:
        v.co -= c
    obj.data.update()
    return obj


def build_kit_bolus_core(mats) -> bpy.types.Object:
    """Poleless faceted icosahedron ice core (~1.08m diam, 14 asymmetric planar trim cuts + open grazing gouges)."""
    rng = Random(4207)
    pls: list[tuple[Vector, float]] = []
    hero_specs = [
        ((0.20, -0.88, 0.42), 0.40),
        ((-0.78, -0.32, 0.52), 0.41),
        ((0.76, -0.22, 0.60), 0.42),
        ((0.05, 0.72, 0.68), 0.43),
        ((-0.25, 0.18, -0.94), 0.44),
        ((0.42, 0.82, -0.38), 0.46),
        ((-0.72, 0.52, -0.45), 0.45),
        ((0.88, 0.25, -0.38), 0.47),
        ((-0.88, -0.22, -0.40), 0.46),
        ((0.10, -0.52, -0.84), 0.48),
        ((-0.38, -0.68, 0.62), 0.49),
        ((0.55, -0.65, -0.50), 0.48),
        ((-0.18, 0.94, 0.15), 0.50),
        ((0.08, -0.15, 0.98), 0.49),
    ]
    for ax, d in hero_specs:
        pls.append(plane(ax, d + rng.uniform(-0.015, 0.015)))

    bm = build_convex_bmesh_from_planes(pls)
    obj = make_bmesh_object("kit_bolus_core_sculpt", bm, mats)
    bm.free()

    # Open through-running grazing concave gouges across flanks (ZERO circular crater holes!)
    boolean_carve(obj, make_sculpted_flute_cutter((-0.78, -0.58, -0.42), (0.34, -0.78, 0.72), (0.58, 0.58)), "BolusGougeA", mats)
    boolean_carve(obj, make_sculpted_flute_cutter((0.58, 0.48, -0.62), (0.72, -0.34, 0.68), (0.56, 0.56)), "BolusGougeB", mats)
    clean_manifold_bmesh(obj, 0.0020)
    c = sum((v.co for v in obj.data.vertices), Vector()) / max(len(obj.data.vertices), 1)
    for v in obj.data.vertices:
        v.co -= c
    obj.data.update()
    return obj


# ---------------------------------------------------------------------------
# High-Poly (~35k-55k tris) & Watertight Low-Poly Generation
# ---------------------------------------------------------------------------

def duplicate_obj(src: bpy.types.Object, new_name: str) -> bpy.types.Object:
    dup = src.copy()
    dup.data = src.data.copy()
    dup.data.name = f"{new_name}_Mesh"
    dup.name = new_name
    bpy.context.collection.objects.link(dup)
    return dup


def make_highpoly_and_bake_attrs(sculpt_obj: bpy.types.Object, name: str, voxel_size: float, spec_key: str) -> tuple[bpy.types.Object, dict]:
    """Generate 35k-55k tris sculpted high-poly with crisp chamfer bevels, then compute BVHTree R/G/B/A."""
    hp = duplicate_obj(sculpt_obj, f"{name}_HighPoly")

    # Apply sculpted 14mm painterly chamfer before voxel remesh so edges get clear rounded catchlight & ridge band
    bev = hp.modifiers.new(name="SculptBevel", type="BEVEL")
    bev.width = 0.014 if spec_key != "crest_blade" else 0.005
    bev.segments = 1
    bev.limit_method = "ANGLE"
    bev.angle_limit = radians(22.0)
    bev.use_clamp_overlap = True

    rem = hp.modifiers.new(name="VoxelHigh", type="REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel_size
    rem.use_smooth_shade = True

    sm = hp.modifiers.new(name="MicroPolish", type="SMOOTH")
    sm.factor = 0.30
    sm.iterations = 2

    apply_all_modifiers(hp)

    bm = bmesh.new()
    bm.from_mesh(hp.data)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()

    # Build BVHTree from high-poly for physically exact ray-traced interior thickness & exterior AO
    bvh = BVHTree.FromBMesh(bm)

    # Pre-generate deterministic cone & hemisphere sample directions
    cone_dirs_unit: list[Vector] = [Vector((0.0, 0.0, -1.0))]
    for ring_deg, cnt in [(22.0, 6), (46.0, 6)]:
        r_rad = radians(ring_deg)
        s_r, c_r = math.sin(r_rad), math.cos(r_rad)
        for k in range(cnt):
            phi = 2.0 * pi * k / cnt + (0.26 if ring_deg > 30 else 0.0)
            cone_dirs_unit.append(Vector((math.cos(phi) * s_r, math.sin(phi) * s_r, -c_r)).normalized())

    hemi_dirs_unit: list[Vector] = [Vector((0.0, 0.0, 1.0))]
    for ring_deg, cnt in [(32.0, 5), (64.0, 6)]:
        r_rad = radians(ring_deg)
        s_r, c_r = math.sin(r_rad), math.cos(r_rad)
        for k in range(cnt):
            phi = 2.0 * pi * k / cnt + 0.31
            hemi_dirs_unit.append(Vector((math.cos(phi) * s_r, math.sin(phi) * s_r, c_r)).normalized())

    n_verts = len(bm.verts)
    mask_rgba = np.zeros((n_verts, 4), dtype=np.float32)

    # 3-ring neighbor positions for clean ~3cm painterly dihedral convexity & cavity on highpoly mesh
    nbs_1ring: list[list[int]] = [[e.other_vert(v).index for e in v.link_edges] for v in bm.verts]
    co_arr = np.array([v.co for v in bm.verts], dtype=np.float32)
    no_arr = np.array([v.normal for v in bm.verts], dtype=np.float32)

    avg_3ring = np.copy(co_arr)
    for idx in range(n_verts):
        nb = set(nbs_1ring[idx])
        frontier = set(nb)
        for _step in range(2):
            nxt: set[int] = set()
            for nf in frontier:
                nxt.update(nbs_1ring[nf])
            nxt -= nb
            nxt.discard(idx)
            nb.update(nxt)
            frontier = nxt
        nb.discard(idx)
        if nb:
            avg_3ring[idx] = co_arr[list(nb)].mean(axis=0)

    signed_curv = np.sum((co_arr - avg_3ring) * no_arr, axis=1)

    for idx, v in enumerate(bm.verts):
        co = v.co
        no = v.normal
        ref = Vector((1.0, 0.0, 0.0)) if abs(no.x) < 0.85 else Vector((0.0, 1.0, 0.0))
        tan_u = ref.cross(no).normalized()
        tan_v = no.cross(tan_u).normalized()

        # R: Ray-traced interior thickness (13-cone rays along -no)
        orig_in = co - no * 0.0025
        dists: list[float] = []
        for cd in cone_dirs_unit:
            w_dir = (tan_u * cd.x + tan_v * cd.y + (-no) * (-cd.z)).normalized()
            hit_loc, hit_n, _hi, hit_d = bvh.ray_cast(orig_in, w_dir, 2.5)
            if hit_d is not None and hit_d > 0.0005 and hit_n.dot(w_dir) >= -0.15:
                dists.append(hit_d + 0.0025)
        if not dists:
            d_eff = 0.008
        else:
            dists.sort()
            d_eff = dists[min(len(dists) - 1, max(0, int(0.32 * len(dists))))]
        thick_norm = min(1.0, max(0.0, (d_eff / 0.42) ** 0.82))

        # G: Sculpted painterly convex edge arris mask (broad quiet planes strictly 0.0!)
        c_val = float(signed_curv[idx])
        conv_mask = smoothstep(0.0005, 0.0040, max(0.0, c_val)) ** 0.72

        # B: Cavity x Outward Ray-traced AO (concave flutes & notches dark!)
        cav_dark = min(0.60, max(0.0, (-c_val) / 0.0055))
        orig_out = co + no * 0.003
        occ = 0.0
        for hd in hemi_dirs_unit:
            w_dir = (tan_u * hd.x + tan_v * hd.y + no * hd.z).normalized()
            _hl, _hn, _hi, hit_d = bvh.ray_cast(orig_out, w_dir, 0.45)
            if hit_d is not None:
                occ += (1.0 - hit_d / 0.45)
        ao_ray = max(0.15, 1.0 - 0.85 * (occ / len(hemi_dirs_unit)))
        ao_comb = max(0.08, min(1.0, ao_ray * (1.0 - cav_dark)))

        # A: Sculpted micro-roughness (smooth planar ice 0.16..0.24, edges & cavities 0.35..0.58)
        n_grain = 0.5 + 0.5 * noise.noise(co * 14.0 + Vector((1.3, 4.7, 2.9)))
        rough_val = max(0.12, min(0.75, 0.16 + 0.14 * n_grain + 0.18 * conv_mask + 0.18 * cav_dark))

        mask_rgba[idx] = (thick_norm, conv_mask, ao_comb, rough_val)

    # Store RGBA vertex attributes directly on HighPoly for Cycles EMIT baking
    col_rgb_layer = bm.loops.layers.color.new("BAKE_MASKS_RGB")
    col_a_layer = bm.loops.layers.color.new("BAKE_ROUGH_A")
    for f in bm.faces:
        for lp in f.loops:
            mr, mg, mb, ma = mask_rgba[lp.vert.index]
            lp[col_rgb_layer] = (mr, mg, mb, 1.0)
            lp[col_a_layer] = (ma, ma, ma, 1.0)

    bm.to_mesh(hp.data)
    bm.free()
    hp.data.update()

    # Dedicated high-poly bake material using Attribute -> Emission
    mat_hp = bpy.data.materials.new(name=f"{name}_BakeMat")
    mat_hp.use_nodes = True
    nt = mat_hp.node_tree
    nt.nodes.clear()
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "BAKE_MASKS_RGB"
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(attr.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    hp.data.materials.clear()
    hp.data.materials.append(mat_hp)
    for p in hp.data.polygons:
        p.use_smooth = True

    stats = {
        "hp_tris": len(hp.data.polygons),
        "r_min": round(float(mask_rgba[:, 0].min()), 4),
        "r_max": round(float(mask_rgba[:, 0].max()), 4),
        "g_p95": round(float(np.percentile(mask_rgba[:, 1], 95)), 4),
    }
    return hp, stats


def make_lowpoly_from_sculpt(
    sculpt_obj: bpy.types.Object,
    name: str,
    target_min_tris: int,
    target_max_tris: int,
    spec_key: str,
    mats: tuple[bpy.types.Material, bpy.types.Material],
) -> bpy.types.Object:
    """Create a watertight manifold low-poly within exact tri budget with crisp Split Normals, dual slots, & COLOR."""
    lp = duplicate_obj(sculpt_obj, name)
    clean_manifold_bmesh(lp, 0.0002)

    # If sculpt base has fewer triangles than min budget, subdivide planar faces before decimating to budget
    for _sub_i in range(3):
        if len(lp.data.polygons) >= target_min_tris:
            break
        sub = lp.modifiers.new(name=f"Subd_{_sub_i}", type="SUBSURF")
        sub.subdivision_type = "SIMPLE"
        sub.levels = 1
        sub.render_levels = 1
        apply_all_modifiers(lp)
        clean_manifold_bmesh(lp, 0.0002)

    # Decimate cleanly into the exact target triangle window [target_min_tris, target_max_tris]
    cur_tris = len(lp.data.polygons)
    target_mid = (target_min_tris + target_max_tris) // 2
    if cur_tris > target_max_tris:
        ratio = max(0.05, min(0.98, target_mid / max(cur_tris, 1)))
        for _attempt in range(7):
            cand = duplicate_obj(lp, f"{name}_Try")
            dec = cand.modifiers.new(name="Decimate", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            apply_all_modifiers(cand)
            clean_manifold_bmesh(cand, 0.0002)
            t_cnt = len(cand.data.polygons)
            is_man = verify_manifold(cand.data)
            if target_min_tris <= t_cnt <= target_max_tris and is_man:
                bpy.data.objects.remove(lp, do_unlink=True)
                cand.name = name
                lp = cand
                break
            bpy.data.objects.remove(cand, do_unlink=True)
            ratio = ratio * (target_mid / max(t_cnt, 1))
            ratio = max(0.03, min(0.99, ratio))
        else:
            dec = lp.modifiers.new(name="DecimateFallback", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = max(0.03, min(0.99, target_mid / max(cur_tris, 1)))
            dec.use_collapse_triangulate = True
            apply_all_modifiers(lp)
            clean_manifold_bmesh(lp, 0.0002)

    # If still non-manifold from rare Boolean edge pinch, fallback to clean voxel re-surface -> decimate
    if not verify_manifold(lp.data):
        rem = lp.modifiers.new(name="ManifoldFix", type="REMESH")
        rem.mode = "VOXEL"
        rem.voxel_size = 0.040
        apply_all_modifiers(lp)
        dec = lp.modifiers.new(name="DecFix", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = max(0.03, min(0.99, target_mid / max(len(lp.data.polygons), 1)))
        dec.use_collapse_triangulate = True
        apply_all_modifiers(lp)
        clean_manifold_bmesh(lp, 0.0002)

    # Apply explicit split normals (> 20 deg sharp edges) + UV seams (> 24 deg) + dual slot placeholder + COLOR!
    bm = bmesh.new()
    bm.from_mesh(lp.data)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    # Clear all sharp/seam first
    for e in bm.edges:
        ang = e.calc_face_angle(0.0) if len(e.link_faces) == 2 else pi
        e.smooth = ang <= radians(20.0)
        e.seam = ang > radians(24.0)

    for f in bm.faces:
        f.smooth = True
        f.material_index = 0

    # Reserve Slot 1 (cleavage placeholder) on 1 tiny hidden/underside triangle so glTF keeps both slots intact
    if len(bm.faces) > 1:
        if spec_key in ("spire_primary", "buttress_chunk", "crest_blade"):
            # Underside footprint triangle facing -Z_bl
            hidden_face = min(bm.faces, key=lambda f: (f.normal.z, f.calc_area()))
        else:
            # Smallest triangle in a recessed groove/tenon corner
            hidden_face = min(bm.faces, key=lambda f: f.calc_area())
        hidden_face.material_index = 1

    # Vertex Color COLOR encoding: R=radial, G=axial, B=facet normal cluster hash, A=1.0
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    min_y, max_y = min(ys), max(ys)
    min_z, max_z = min(zs), max(zs)
    max_r = max((math.hypot(v.co.x, v.co.y) for v in bm.verts), default=0.25)
    max_r_arc = max((math.hypot(v.co.x, v.co.z) for v in bm.verts), default=0.25)

    col_layer = bm.loops.layers.color.new("COLOR")
    for f in bm.faces:
        fn = f.normal
        # Stable hash per broad planar orientation
        nq = (int(round(fn.x * 5.0)), int(round(fn.y * 5.0)), int(round(fn.z * 5.0)))
        facet_hash = 0.08 + 0.84 * (((abs(hash(nq)) % 997) / 997.0))
        for lp_bm in f.loops:
            co = lp_bm.vert.co
            if spec_key == "arc_segment":
                r_norm = min(1.0, math.hypot(co.x, co.z) / max(max_r_arc, 1e-4))
                # Godot +Z = Blender -Y -> G=0 at -Z_gd (+Y_bl), G=1 at +Z_gd (-Y_bl)
                g_norm = (max_y - co.y) / max(max_y - min_y, 1e-4)
            elif spec_key == "bolus_core":
                r_norm = min(1.0, co.length / max(max((v.co.length for v in bm.verts), default=0.5), 1e-4))
                g_norm = (co.z - min_z) / max(max_z - min_z, 1e-4)
            elif spec_key == "crest_blade":
                # Radial from spine +Y_bl toward thin blade +Z_gd (-Y_bl), axial height +Y_gd (+Z_bl)
                r_norm = min(1.0, (max_y - co.y) / max(max_y - min_y, 1e-4))
                g_norm = (co.z - min_z) / max(max_z - min_z, 1e-4)
            else:
                r_norm = min(1.0, math.hypot(co.x, co.y) / max(max_r, 1e-4))
                g_norm = (co.z - min_z) / max(max_z - min_z, 1e-4)
            lp_bm[col_layer] = (max(0.0, min(1.0, r_norm)), max(0.0, min(1.0, g_norm)), facet_hash, 1.0)

    bm.to_mesh(lp.data)
    bm.free()

    # Keep sharp attribute cleanly synced in Blender 4.5
    lp.data.update()
    if lp.data.color_attributes:
        lp.data.color_attributes.active_color = lp.data.color_attributes[0]
        lp.data.color_attributes.render_color_index = 0
    lp.data.materials.clear()
    lp.data.materials.append(mats[0])
    lp.data.materials.append(mats[1])
    return lp


# ---------------------------------------------------------------------------
# UV1 Packing & Cycles Selected-to-Active Shared 2048 Atlas Bake
# ---------------------------------------------------------------------------

def pack_shared_uv1_atlas(low_objs: list[bpy.types.Object]) -> float:
    """Unwrap and pack all 5 kit meshes together into one non-overlapping [0,1]^2 UV1 Atlas."""
    for obj in low_objs:
        if "UVMap" not in obj.data.uv_layers:
            obj.data.uv_layers.new(name="UVMap")
        obj.data.uv_layers.active = obj.data.uv_layers["UVMap"]

    bpy.ops.object.select_all(action="DESELECT")
    for obj in low_objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = low_objs[0]

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.008)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.010)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Quick triangle UV bounding overlap & coverage verification
    total_uv_area = 0.0
    for obj in low_objs:
        uv_layer = obj.data.uv_layers["UVMap"].data
        for poly in obj.data.polygons:
            li = poly.loop_indices
            pts = [uv_layer[k].uv for k in li]
            if len(pts) == 3:
                area = abs((pts[1].x - pts[0].x) * (pts[2].y - pts[0].y) - (pts[2].x - pts[0].x) * (pts[1].y - pts[0].y)) * 0.5
                total_uv_area += area
    return round(total_uv_area, 4)


def run_cycles_atlas_bake(pairs: list[tuple[bpy.types.Object, bpy.types.Object, str]]) -> None:
    """Bake shared 2048x2048 kit_ice_normal_v2_3.png and kit_ice_masks_v2_3.png across all 5 pairs."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 4
    scn.cycles.use_denoising = False
    scn.view_settings.view_transform = "Raw"

    # Separate pairs spatially along X during baking so cross-object rays never collide!
    for idx, (lp, hp, _key) in enumerate(pairs):
        lp.location = (idx * 3.5, 0.0, 0.0)
        hp.location = (idx * 3.5, 0.0, 0.0)

    def make_bake_target(img_name: str, is_float: bool = True) -> bpy.types.Image:
        img = bpy.data.images.new(name=img_name, width=ATLAS_SIZE, height=ATLAS_SIZE, alpha=True, float_buffer=is_float)
        img.colorspace_settings.name = "Non-Color"
        # Initialize clean default flat value
        init_px = np.zeros((ATLAS_SIZE * ATLAS_SIZE, 4), dtype=np.float32)
        if "normal" in img_name.lower():
            init_px[:] = (0.5, 0.5, 1.0, 1.0)
        else:
            init_px[:, 3] = 1.0
        img.pixels.foreach_set(init_px.ravel())
        return img

    # Assign a dedicated bake material containing an active unselected Image Texture node to each low-poly
    def assign_target_to_low(img: bpy.types.Image) -> list[list]:
        saved = []
        for lp, _hp, _k in pairs:
            saved.append(list(lp.data.materials))
            bmat = bpy.data.materials.new(name=f"LowBake_{lp.name}")
            bmat.use_nodes = True
            nt = bmat.node_tree
            node_img = nt.nodes.new("ShaderNodeTexImage")
            node_img.image = img
            nt.nodes.active = node_img
            lp.data.materials.clear()
            lp.data.materials.append(bmat)
        return saved

    def restore_low_mats(saved: list[list]) -> None:
        for (lp, _hp, _k), mats in zip(pairs, saved):
            lp.data.materials.clear()
            for m in mats:
                lp.data.materials.append(m)

    def read_img_topdown_f32(img: bpy.types.Image) -> np.ndarray:
        buf = np.empty(ATLAS_SIZE * ATLAS_SIZE * 4, dtype=np.float32)
        img.pixels.foreach_get(buf)
        return np.flipud(buf.reshape((ATLAS_SIZE, ATLAS_SIZE, 4))).copy()

    # 1. Bake Tangent-Space Normal Atlas
    nrm_img = make_bake_target("AtlasNormalTarget", is_float=True)
    saved_mats = assign_target_to_low(nrm_img)
    scn.render.bake.use_selected_to_active = True
    scn.render.bake.use_cage = False
    scn.render.bake.cage_extrusion = 0.040
    scn.render.bake.max_ray_distance = 0.085
    scn.render.bake.margin = 16
    scn.render.bake.margin_type = "EXTEND"
    scn.render.bake.use_clear = False
    scn.render.bake.normal_space = "TANGENT"

    for lp, hp, _k in pairs:
        bpy.ops.object.select_all(action="DESELECT")
        hp.select_set(True)
        lp.select_set(True)
        bpy.context.view_layer.objects.active = lp
        bpy.ops.object.bake(type="NORMAL", use_clear=False)

    nrm_f32 = read_img_topdown_f32(nrm_img)[:, :, :3]
    nrm_u8 = np.rint(np.clip(nrm_f32 * 255.0, 0, 255)).astype(np.uint8)
    nrm_path = TEX_DIR / "kit_ice_normal_v2_3.png"
    write_png_rgb8(nrm_path, nrm_u8)
    write_godot_texture_import(nrm_path, is_normal=True)

    # 2. Bake Masks RGB (Thickness, Curvature, Cavity/AO) via Emit
    masks_img = make_bake_target("AtlasMasksRGBTarget", is_float=True)
    for lp, _hp, _k in pairs:
        lp.data.materials[0].node_tree.nodes.active.image = masks_img

    for lp, hp, _k in pairs:
        hp.data.materials[0].node_tree.nodes["Attribute"].attribute_name = "BAKE_MASKS_RGB"
        bpy.ops.object.select_all(action="DESELECT")
        hp.select_set(True)
        lp.select_set(True)
        bpy.context.view_layer.objects.active = lp
        bpy.ops.object.bake(type="EMIT", use_clear=False)

    masks_rgb = read_img_topdown_f32(masks_img)[:, :, :3]

    # 3. Bake Micro-Roughness A channel via Emit
    rough_img = make_bake_target("AtlasRoughATarget", is_float=True)
    for lp, _hp, _k in pairs:
        lp.data.materials[0].node_tree.nodes.active.image = rough_img

    for lp, hp, _k in pairs:
        hp.data.materials[0].node_tree.nodes["Attribute"].attribute_name = "BAKE_ROUGH_A"
        bpy.ops.object.select_all(action="DESELECT")
        hp.select_set(True)
        lp.select_set(True)
        bpy.context.view_layer.objects.active = lp
        bpy.ops.object.bake(type="EMIT", use_clear=False)

    rough_a = read_img_topdown_f32(rough_img)[:, :, 0:1]
    masks_rgba = np.concatenate([masks_rgb, rough_a], axis=2)
    masks_u8 = np.rint(np.clip(masks_rgba * 255.0, 0, 255)).astype(np.uint8)
    masks_path = TEX_DIR / "kit_ice_masks_v2_3.png"
    write_png_rgba8(masks_path, masks_u8)
    write_godot_texture_import(masks_path, is_normal=False)

    restore_low_mats(saved_mats)
    for lp, hp, _k in pairs:
        lp.location = (0.0, 0.0, 0.0)
        hp.location = (0.0, 0.0, 0.0)


# ---------------------------------------------------------------------------
# Seamless Non-Periodic Interior Cracks + Bubbles + Painterly Breakup Texture
# ---------------------------------------------------------------------------

def make_periodic_fbm(n: int, octaves: list[tuple[int, float]], seed: int) -> np.ndarray:
    """Strictly periodic seamless 2D noise field on [0,1)^2 in numpy (zero tiling seams)."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((n, n), dtype=np.float32)
    for freq, amp in octaves:
        grid = rng.uniform(0.0, 1.0, size=(freq, freq)).astype(np.float32)
        u = np.linspace(0.0, freq, n, endpoint=False, dtype=np.float32)
        i0 = np.floor(u).astype(np.int32) % freq
        i1 = (i0 + 1) % freq
        f = u - np.floor(u)
        s = f * f * (3.0 - 2.0 * f)
        g00 = grid[np.ix_(i0, i0)]
        g10 = grid[np.ix_(i1, i0)]
        g01 = grid[np.ix_(i0, i1)]
        g11 = grid[np.ix_(i1, i1)]
        nx0 = g00 * (1.0 - s[:, None]) + g10 * s[:, None]
        nx1 = g01 * (1.0 - s[:, None]) + g11 * s[:, None]
        val = nx0 * (1.0 - s[None, :]) + nx1 * s[None, :]
        acc += val * amp
    acc -= acc.min()
    if acc.max() > 1e-6:
        acc /= acc.max()
    return acc


def add_periodic_crack_segment(
    canvas: np.ndarray,
    wx: np.ndarray,
    wy: np.ndarray,
    p0: tuple[float, float],
    p1: tuple[float, float],
    half_width: float,
    strength: float,
) -> None:
    """Stamp a smooth wrapped line segment on periodic [0,1)^2 torus with domain warp."""
    vx = p1[0] - p0[0]
    vy = p1[1] - p0[1]
    len2 = vx * vx + vy * vy + 1e-8
    dx = ((wx - p0[0] + 0.5) % 1.0) - 0.5
    dy = ((wy - p0[1] + 0.5) % 1.0) - 0.5
    t = np.clip((dx * vx + dy * vy) / len2, 0.0, 1.0)
    dist = np.sqrt((dx - vx * t) ** 2 + (dy - vy * t) ** 2)
    end_taper = np.maximum(0.0, np.sin(t * np.pi)) ** 0.45
    val = np.clip(1.0 - dist / np.maximum(1e-4, half_width * (0.45 + 0.65 * end_taper)), 0.0, 1.0) ** 1.5
    val = np.nan_to_num(val, nan=0.0)
    np.maximum(canvas, val * strength, out=canvas)


def add_periodic_crystal_sheet_band(
    canvas: np.ndarray,
    wx: np.ndarray,
    wy: np.ndarray,
    p0: tuple[float, float],
    p1: tuple[float, float],
    band_width: float,
    strength: float,
) -> None:
    """Stamp an asymmetric oblique internal shear sheet (sharp crystal edge + wide receding plane fade)."""
    vx = p1[0] - p0[0]
    vy = p1[1] - p0[1]
    len2 = vx * vx + vy * vy + 1e-8
    seg_len = math.sqrt(len2)
    dx = ((wx - p0[0] + 0.5) % 1.0) - 0.5
    dy = ((wy - p0[1] + 0.5) % 1.0) - 0.5
    t = np.clip((dx * vx + dy * vy) / len2, 0.0, 1.0)
    # Signed lateral offset perpendicular to crystal shear axis
    lat = (dx * (-vy) + dy * vx) / max(seg_len, 1e-6)
    # Sharp step on lat<0 side (-0.008m crisp rim), wide soft sloping glow plane on lat>=0 side
    sharp_side = np.clip(1.0 + lat / 0.010, 0.0, 1.0)
    wide_side = np.clip(1.0 - lat / max(band_width, 0.015), 0.0, 1.0) ** 1.35
    profile = np.where(lat < 0.0, sharp_side, wide_side)
    end_taper = np.maximum(0.0, np.sin(t * np.pi)) ** 0.40
    val = profile * end_taper * strength
    val = np.nan_to_num(val, nan=0.0)
    np.maximum(canvas, val, out=canvas)


def generate_interior_cracks_texture() -> Path:
    """Synthesize seamless non-periodic 1024x1024 RGBA8 ice_interior_cracks_v2_3.png."""
    n = CRACK_TEX_SIZE
    u = np.linspace(0.0, 1.0, n, endpoint=False, dtype=np.float32)
    gx, gy = np.meshgrid(u, u)

    warp_x = (make_periodic_fbm(n, [(4, 0.65), (9, 0.35)], 901) - 0.5) * 0.08
    warp_y = (make_periodic_fbm(n, [(4, 0.65), (9, 0.35)], 902) - 0.5) * 0.08
    wx = (gx + warp_x) % 1.0
    wy = (gy + warp_y) % 1.0

    rng = Random(20263)
    shallow_cracks = np.zeros((n, n), dtype=np.float32)
    deep_sheets = np.zeros((n, n), dtype=np.float32)

    # Hierarchical ~60 deg oblique branching cleavage fractures (~70% clean crystal space!)
    for i in range(28):
        x0 = rng.uniform(0.0, 1.0)
        y0 = rng.uniform(0.0, 1.0)
        ang = rng.choice([0.32, 1.37, 2.41]) + rng.uniform(-0.20, 0.20)
        seg_len = rng.uniform(0.18, 0.38)
        x1 = x0 + math.cos(ang) * seg_len
        y1 = y0 + math.sin(ang) * seg_len
        add_periodic_crack_segment(shallow_cracks, wx, wy, (x0, y0), (x1, y1), rng.uniform(0.0065, 0.0135), rng.uniform(0.75, 1.0))
        if rng.random() < 0.72:
            xm = x0 + math.cos(ang) * seg_len * rng.uniform(0.32, 0.72)
            ym = y0 + math.sin(ang) * seg_len * rng.uniform(0.32, 0.72)
            ang2 = ang + rng.choice([-1.0, 1.0]) * rng.uniform(0.75, 1.18)
            len2 = seg_len * rng.uniform(0.36, 0.60)
            add_periodic_crack_segment(shallow_cracks, wx, wy, (xm, ym), (xm + math.cos(ang2) * len2, ym + math.sin(ang2) * len2), 0.0060, rng.uniform(0.55, 0.90))

    # Deeper broad ~60 deg internal crystalline shear sheet planes (wide asymmetric inclined planes like ref_07!)
    wx2 = (gx + (make_periodic_fbm(n, [(3, 0.7), (7, 0.3)], 903) - 0.5) * 0.09) % 1.0
    wy2 = (gy + (make_periodic_fbm(n, [(3, 0.7), (7, 0.3)], 904) - 0.5) * 0.09) % 1.0
    for i in range(14):
        x0 = rng.uniform(0.0, 1.0)
        y0 = rng.uniform(0.0, 1.0)
        ang = rng.choice([0.52, 1.58, 2.62]) + rng.uniform(-0.18, 0.18)
        seg_len = rng.uniform(0.28, 0.48)
        add_periodic_crystal_sheet_band(
            deep_sheets, wx2, wy2, (x0, y0), (x0 + math.cos(ang) * seg_len, y0 + math.sin(ang) * seg_len),
            rng.uniform(0.055, 0.115), rng.uniform(0.68, 0.98)
        )

    # R: sparse clustered micro-bubbles pockets nestled near internal sheets (<8% area)
    bub_raw = make_periodic_fbm(n, [(12, 0.35), (28, 0.45), (56, 0.20)], 905)
    bub_mask = make_periodic_fbm(n, [(3, 0.6), (6, 0.4)], 906)
    bubbles = np.clip((bub_raw - 0.64) / 0.24, 0.0, 1.0) * np.clip((bub_mask - 0.42) / 0.34, 0.0, 1.0)
    bubbles = np.clip(bubbles * 0.75 + bubbles * deep_sheets * 0.65, 0.0, 1.0)

    # A: painterly brushstroke breakup mask for discontinuous arris_frost & hoarfrost
    brush_long = make_periodic_fbm(n, [(4, 0.45), (8, 0.35), (16, 0.20)], 907)
    # Anisotropic directional smear via shifted blend along oblique 25 deg
    dx_b = np.roll(brush_long, 12, axis=0)
    dy_b = np.roll(brush_long, 28, axis=1)
    brush_breakup = np.clip(0.5 * brush_long + 0.25 * dx_b + 0.25 * dy_b, 0.0, 1.0)
    brush_breakup = np.clip((brush_breakup - 0.20) / 0.65, 0.0, 1.0)

    rgba = np.stack([bubbles, shallow_cracks, deep_sheets, brush_breakup], axis=-1)
    rgba_u8 = np.rint(np.clip(rgba * 255.0, 0, 255)).astype(np.uint8)
    out_path = TEX_DIR / "ice_interior_cracks_v2_3.png"
    write_png_rgba8(out_path, rgba_u8)
    write_godot_texture_import(out_path, is_normal=False)
    return out_path


# ---------------------------------------------------------------------------
# Audit Board Renderer (batch1_00_kit_sculpt_and_bake_audit.png)
# ---------------------------------------------------------------------------

def render_kit_audit_board(
    low_objs: list[bpy.types.Object],
    spec_keys: list[str],
    masks_path: Path,
    normal_path: Path,
    cracks_path: Path,
) -> None:
    """Render 5 rows x 5 columns (Clay, Wireframe, Masks.R, Masks.G, Masks.B) + Atlas strip."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 16
    scn.cycles.use_denoising = False
    scn.view_settings.view_transform = "Standard"
    scn.render.resolution_x = 360
    scn.render.resolution_y = 320
    scn.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("KitAuditWorld")
    scn.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.09, 0.11, 0.14, 1.0)
        bg.inputs[1].default_value = 0.75

    def add_sun(name: str, rot_deg: tuple[float, float, float], energy: float, col: tuple[float, float, float]):
        ld = bpy.data.lights.new(name=name, type="SUN")
        ld.energy = energy
        ld.color = col
        ld.angle = radians(5.0)
        lo = bpy.data.objects.new(name=name, object_data=ld)
        lo.rotation_euler = tuple(radians(a) for a in rot_deg)
        scn.collection.objects.link(lo)

    add_sun("Key", (44.0, 10.0, -36.0), 3.4, (0.94, 0.97, 1.0))
    add_sun("Fill", (65.0, -20.0, 142.0), 0.85, (0.60, 0.74, 0.88))
    add_sun("Rim", (76.0, 0.0, 178.0), 1.45, (0.78, 0.94, 1.0))

    cam_data = bpy.data.cameras.new("AuditCam")
    cam_data.lens = 45.0
    cam_obj = bpy.data.objects.new("AuditCam", cam_data)
    scn.collection.objects.link(cam_obj)
    scn.camera = cam_obj

    img_masks = bpy.data.images.load(str(masks_path), check_existing=False)
    img_masks.colorspace_settings.name = "Non-Color"

    mat_clay = bpy.data.materials.new("AuditClay")
    mat_clay.use_nodes = True
    bsdf = mat_clay.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.56, 0.61, 0.65, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.42

    def make_channel_mat(ch_idx: int) -> bpy.types.Material:
        m = bpy.data.materials.new(f"AuditMask_{ch_idx}")
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img_masks
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Strength"].default_value = 1.0
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(tex.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs[ch_idx], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        return m

    mat_r = make_channel_mat(0)
    mat_g = make_channel_mat(1)
    mat_b = make_channel_mat(2)
    mat_wire_line = bpy.data.materials.new("AuditWire")
    mat_wire_line.use_nodes = True
    mat_wire_line.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.04, 0.08, 0.12, 1.0)
    mat_wire_line.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8

    for o in low_objs:
        o.hide_render = True

    def render_tile() -> np.ndarray:
        tmp_png = Path("/tmp/kit_audit_tile.png")
        scn.render.filepath = str(tmp_png)
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(str(tmp_png), check_existing=False)
        w, h = img.size
        buf = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(buf)
        bpy.data.images.remove(img)
        return np.rint(np.clip(np.flipud(buf.reshape((h, w, 4)))[:, :, :3] * 255.0, 0, 255)).astype(np.uint8)

    rows_img: list[np.ndarray] = []
    for lp, key in zip(low_objs, spec_keys):
        lp.hide_render = False
        pts = [Vector(v.co) for v in lp.data.vertices]
        bmin = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        bmax = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        center = (bmin + bmax) * 0.5
        radius = max((bmax - bmin).length * 0.52, 0.35)

        cam_dir = Vector((0.88, -1.18, 0.62)).normalized()
        cam_obj.location = center + cam_dir * (radius * 3.15)
        cam_obj.rotation_euler = (center - cam_obj.location).to_track_quat("-Z", "Y").to_euler()

        orig_mats = list(lp.data.materials)
        cols_img: list[np.ndarray] = []

        # Col 1: High-Contrast Studio Clay
        lp.data.materials.clear()
        lp.data.materials.append(mat_clay)
        cols_img.append(render_tile())

        # Col 2: Wireframe over Clay
        wf = lp.modifiers.new(name="WireOverlay", type="WIREFRAME")
        wf.thickness = 0.0055
        wf.use_even_offset = False
        wf.use_replace = False
        wf.material_offset = 1
        lp.data.materials.append(mat_wire_line)
        cols_img.append(render_tile())
        lp.modifiers.remove(wf)

        # Cols 3, 4, 5: Masks R (Thickness), G (Convex Curvature), B (Cavity AO)
        for cm in (mat_r, mat_g, mat_b):
            lp.data.materials.clear()
            lp.data.materials.append(cm)
            cols_img.append(render_tile())

        lp.data.materials.clear()
        for m in orig_mats:
            lp.data.materials.append(m)
        lp.hide_render = True
        rows_img.append(np.concatenate(cols_img, axis=1))

    grid_rgb = np.concatenate(rows_img, axis=0)

    # Append compact bottom texture preview strip (Normal Atlas | Masks RGB | Interior Cracks | Brush Breakup A)
    def load_tex_preview(p: Path, mode: str) -> np.ndarray:
        img = bpy.data.images.load(str(p), check_existing=False)
        img.scale(320, 320)
        buf = np.empty(320 * 320 * 4, dtype=np.float32)
        img.pixels.foreach_get(buf)
        bpy.data.images.remove(img)
        rgba = np.flipud(buf.reshape((320, 320, 4)))
        if mode == "rgb":
            return np.rint(np.clip(rgba[:, :, :3] * 255.0, 0, 255)).astype(np.uint8)
        a_ch = np.repeat(rgba[:, :, 3:4], 3, axis=2)
        return np.rint(np.clip(a_ch * 255.0, 0, 255)).astype(np.uint8)

    strip_tiles = [
        load_tex_preview(normal_path, "rgb"),
        load_tex_preview(masks_path, "rgb"),
        load_tex_preview(cracks_path, "rgb"),
        load_tex_preview(cracks_path, "alpha"),
    ]
    strip_row = np.concatenate(strip_tiles, axis=1)
    pad_w = grid_rgb.shape[1] - strip_row.shape[1]
    if pad_w > 0:
        pad = np.full((320, pad_w, 3), 24, dtype=np.uint8)
        strip_row = np.concatenate([strip_row, pad], axis=1)

    board = np.concatenate([grid_rgb, strip_row[:, :grid_rgb.shape[1], :]], axis=0)
    write_png_rgb8(AUDIT_PATH, board)


def add_welded_melt_rounded_shapekey(lp: bpy.types.Object, spec_key: str) -> None:
    """Compute a 100% welded rounded & slumped melt target shape key prior to glTF sharp-edge splitting."""
    mesh = lp.data
    n_verts = len(mesh.vertices)
    if n_verts < 4:
        return

    orig_pos = np.array([[v.co.x, v.co.y, v.co.z] for v in mesh.vertices], dtype=np.float64)
    adj: list[list[int]] = [[] for _ in range(n_verts)]
    for e in mesh.edges:
        a, b = int(e.vertices[0]), int(e.vertices[1])
        adj[a].append(b)
        adj[b].append(a)

    z_orig = orig_pos[:, 2]
    z_min = float(z_orig.min())
    z_max = float(z_orig.max())
    height = max(z_max - z_min, 0.2)
    u_h = np.clip((z_orig - z_min) / height, 0.0, 1.0)
    rooted = spec_key in ("spire_primary", "buttress_chunk", "crest_blade")

    # 18 welded Laplacian smoothing passes round off sharp 40-deg tips, notches, and blade edges seamlessly
    pos = orig_pos.copy()
    for _it in range(18):
        nxt = pos.copy()
        for idx in range(n_verts):
            nbs = adj[idx]
            if not nbs:
                continue
            nbr_mean = pos[nbs].mean(axis=0)
            w_smooth = (0.35 + 0.30 * float(u_h[idx])) if rooted else 0.55
            nxt[idx] = (1.0 - w_smooth) * pos[idx] + w_smooth * nbr_mean
            if rooted and u_h[idx] < 0.03:
                nxt[idx, 2] = z_min
        pos = nxt

    if rooted:
        # Ground-rooted ice: anchor y_gd=0 bottom, flare base skirt slightly outward as ice puddles/slumps, compress height
        skirt_flare = np.where(u_h < 0.30, 1.0 + 0.14 * (1.0 - u_h / 0.30), 1.0)
        upper_narrow = 0.82 - 0.24 * u_h
        radial_scale = np.where(u_h < 0.30, skirt_flare, upper_narrow)
        target_pos = pos.copy()
        target_pos[:, 0] *= radial_scale
        target_pos[:, 1] *= radial_scale
        rel_z = np.maximum(0.0, pos[:, 2] - float(pos[:, 2].min()))
        target_pos[:, 2] = z_min + rel_z * (0.76 - 0.44 * (u_h ** 0.72))
        target_pos[u_h < 0.03, 2] = z_min
    else:
        # Centroid-pivoted arc segments / bolus cores shrink smoothly into flattened pebbles
        centroid = pos.mean(axis=0)
        target_pos = centroid + (pos - centroid) * np.array([0.58, 0.58, 0.44], dtype=np.float64)
        target_pos[:, 2] -= 0.08 * height

    if lp.data.shape_keys is None:
        lp.shape_key_add(name="Basis", from_mix=False)
    sk = lp.shape_key_add(name="melt_rounded", from_mix=False)
    sk.value = 0.0
    for idx in range(n_verts):
        sk.data[idx].co = Vector((float(target_pos[idx, 0]), float(target_pos[idx, 1]), float(target_pos[idx, 2])))
    mesh.update()


# ---------------------------------------------------------------------------
# Main Pipeline
# ---------------------------------------------------------------------------

def main() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    KIT_DIR.mkdir(parents=True, exist_ok=True)
    TEX_DIR.mkdir(parents=True, exist_ok=True)

    mat_ext = bpy.data.materials.new("ice_exterior")
    mat_ext.use_nodes = True
    mat_ext.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.36, 0.72, 0.80, 1.0)
    mat_ext.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.14

    mat_cleave = bpy.data.materials.new("ice_cleavage")
    mat_cleave.use_nodes = True
    mat_cleave.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.94, 0.98, 1.0)
    mat_cleave.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.56
    mats = (mat_ext, mat_cleave)

    specs = [
        ("kit_spire_primary", build_kit_spire_primary, 0.0095, 450, 700),
        ("kit_buttress_chunk", build_kit_buttress_chunk, 0.0090, 350, 550),
        ("kit_crest_blade", build_kit_crest_blade, 0.0072, 280, 450),
        ("kit_arc_segment", build_kit_arc_segment, 0.0115, 300, 450),
        ("kit_bolus_core", build_kit_bolus_core, 0.0145, 500, 750),
    ]

    pairs: list[tuple[bpy.types.Object, bpy.types.Object, str]] = []
    sculpt_trash: list[bpy.types.Object] = []
    report: dict = {"kit": {}}

    for name, builder_fn, vox_sz, min_t, max_t in specs:
        print(f"[Kit v2.3] Sculpting & baking attrs for {name}...", flush=True)
        sculpt_obj = builder_fn(mats)
        sculpt_trash.append(sculpt_obj)
        hp, hp_stats = make_highpoly_and_bake_attrs(sculpt_obj, name, vox_sz, name.removeprefix("kit_"))
        lp = make_lowpoly_from_sculpt(sculpt_obj, name, min_t, max_t, name.removeprefix("kit_"), mats)
        is_man = verify_manifold(lp.data)
        tri_c = len(lp.data.polygons)
        assert is_man, f"{name} failed manifold check!"
        assert min_t <= tri_c <= max_t, f"{name} tri count {tri_c} outside [{min_t}, {max_t}]!"

        # Record Godot-space bbox (Blender X, Blender Z, -Blender Y)
        pts = [Vector(v.co) for v in lp.data.vertices]
        bbox_gd = [
            round(max(p.x for p in pts) - min(p.x for p in pts), 3),
            round(max(p.z for p in pts) - min(p.z for p in pts), 3),
            round(max(-p.y for p in pts) - min(-p.y for p in pts), 3),
        ]
        report["kit"][name] = {
            "tri_count": tri_c,
            "is_manifold": is_man,
            "bbox_godot_xyz": bbox_gd,
            "slots": len(lp.data.materials),
            **hp_stats,
        }
        pairs.append((lp, hp, name))

    for so in sculpt_trash:
        bpy.data.objects.remove(so, do_unlink=True)

    low_objs = [p[0] for p in pairs]
    uv_area = pack_shared_uv1_atlas(low_objs)
    report["uv1_atlas_area"] = uv_area

    print("[Kit v2.3] Running Cycles Selected-to-Active 2048x2048 atlas bake...", flush=True)
    run_cycles_atlas_bake(pairs)
    cracks_path = generate_interior_cracks_texture()

    # Add welded melt_rounded Shape Key & export each watertight kit piece individually from (0,0,0)
    for lp, hp, name in pairs:
        add_welded_melt_rounded_shapekey(lp, name.removeprefix("kit_"))
        bpy.ops.object.select_all(action="DESELECT")
        lp.select_set(True)
        bpy.context.view_layer.objects.active = lp
        glb_path = KIT_DIR / f"{name}.glb"
        bpy.ops.export_scene.gltf(
            filepath=str(glb_path),
            export_format="GLB",
            use_selection=True,
            export_vertex_color="ACTIVE",
            export_tangents=True,
            export_normals=True,
            export_morph=True,
            export_morph_normal=True,
            export_yup=True,
        )
        bpy.data.objects.remove(hp, do_unlink=True)

    print("[Kit v2.3] Rendering batch1_00_kit_sculpt_and_bake_audit.png...", flush=True)
    render_kit_audit_board(
        low_objs,
        [p[2] for p in pairs],
        TEX_DIR / "kit_ice_masks_v2_3.png",
        TEX_DIR / "kit_ice_normal_v2_3.png",
        cracks_path,
    )
    print("KIT_V2_3_SUMMARY", json.dumps(report), flush=True)
    export_melt_deltas_sidecar_from_glbs(KIT_DIR)


def _read_gltf_vec3_accessor(gltf: dict, bin_chunk: bytes, accessor_idx: int) -> list[tuple[float, float, float]]:
    acc = gltf["accessors"][accessor_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    comp_type = acc.get("componentType", 5126)
    if comp_type != 5126 or acc.get("type") != "VEC3":
        raise ValueError(f"Unsupported accessor {accessor_idx}: {comp_type} {acc.get('type')}")
    count = int(acc["count"])
    offset = int(bv.get("byteOffset", 0)) + int(acc.get("byteOffset", 0))
    stride = int(bv.get("byteStride", 12))
    out: list[tuple[float, float, float]] = []
    for i in range(count):
        base = offset + i * stride
        out.append(struct.unpack_from("<fff", bin_chunk, base))
    return out


def export_melt_deltas_sidecar_from_glbs(kit_dir: Path) -> Path:
    """Extract spatially welded melt_rounded delta vectors from exported kit GLBs for headless RendererDummy."""
    short_names = {
        "spire": "kit_spire_primary.glb",
        "buttress": "kit_buttress_chunk.glb",
        "blade": "kit_crest_blade.glb",
        "arc": "kit_arc_segment.glb",
        "bolus": "kit_bolus_core.glb",
    }
    sidecar: dict[str, dict] = {}
    for kind, fname in short_names.items():
        glb_path = kit_dir / fname
        raw = glb_path.read_bytes()
        magic, _ver, _total = struct.unpack_from("<III", raw, 0)
        if magic != 0x46546C67:
            raise ValueError(f"Not a GLB file: {glb_path}")
        pos = 12
        gltf_json = None
        bin_chunk = b""
        while pos + 8 <= len(raw):
            c_len, c_type = struct.unpack_from("<II", raw, pos)
            pos += 8
            c_data = raw[pos:pos + c_len]
            pos += c_len
            if c_type == 0x4E4F534A:
                gltf_json = json.loads(c_data.decode("utf-8"))
            elif c_type == 0x004E4942:
                bin_chunk = c_data
        assert gltf_json is not None, f"Missing JSON chunk in {glb_path}"

        pos_sum: dict[str, list[float]] = {}
        pos_cnt: dict[str, int] = {}
        max_dp = 0.0
        for mesh in gltf_json.get("meshes", []):
            for prim in mesh.get("primitives", []):
                verts = _read_gltf_vec3_accessor(gltf_json, bin_chunk, int(prim["attributes"]["POSITION"]))
                targets = prim.get("targets", [])
                if not targets or "POSITION" not in targets[0]:
                    continue
                deltas = _read_gltf_vec3_accessor(gltf_json, bin_chunk, int(targets[0]["POSITION"]))
                for v, d in zip(verts, deltas):
                    key = f"{round(v[0] * 2000.0)},{round(v[1] * 2000.0)},{round(v[2] * 2000.0)}"
                    acc = pos_sum.get(key)
                    if acc is None:
                        pos_sum[key] = [d[0], d[1], d[2]]
                        pos_cnt[key] = 1
                    else:
                        acc[0] += d[0]
                        acc[1] += d[1]
                        acc[2] += d[2]
                        pos_cnt[key] += 1

        welded: dict[str, list[float]] = {}
        for key, s in pos_sum.items():
            cnt = float(pos_cnt[key])
            dx, dy, dz = s[0] / cnt, s[1] / cnt, s[2] / cnt
            mag = math.sqrt(dx * dx + dy * dy + dz * dz)
            if mag > max_dp:
                max_dp = mag
            welded[key] = [round(dx, 6), round(dy, 6), round(dz, 6)]

        sidecar[kind] = {"max_dp": round(max_dp, 6), "deltas": welded}
        print(f"[Sidecar] {kind}: welded_keys={len(welded)}, max_dp={max_dp:.4f}", flush=True)

    out_path = kit_dir / "kit_melt_deltas_v2_3.json"
    out_path.write_text(json.dumps(sidecar, separators=(",", ":")), encoding="utf-8")
    print(f"SAVED_SIDECAR {out_path}", flush=True)
    return out_path


if __name__ == "__main__":
    if SIDE_CAR_ONLY:
        export_melt_deltas_sidecar_from_glbs(KIT_DIR)
    else:
        main()
