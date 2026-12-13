#!/usr/bin/env python3
"""Render a 4-view Clay + Slot + Wireframe + VCol diagnostic board in headless Blender 4.5.

Views per asset row:
  1. 52.5° Top-Down Clay (exact gameplay pitch, neutral matte clay to inspect bevels & silhouette)
  2. Side Profile + Dual-Slot Color (Slot 0 ice_exterior = cool slate, Slot 1 ice_fracture = coral highlight; exploded for C10)
  3. 3/4 Perspective Wireframe-over-Clay (topology & bevel edge flow inspection)
  4. Vertex Color Diagnostic (R=bevel wear, G=path/axial, B=height/radial)
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
import struct
import sys
import tempfile
import zlib

import bpy
from mathutils import Vector
import numpy as np


ROOT = Path(__file__).resolve().parents[3]
KIT = ROOT / "game/art_kit"
STUDY_DIR = ROOT / ".local/legacy_art/serac"
EVIDENCE_DIR = ROOT / ".local/ice_boards"

ASSETS = [
    ("A_carriers/ice/A01a_cast_ice_lance_v2.glb", False),
    ("A_carriers/ice/A01b_ground_ice_crest_v2.glb", False),
    ("C_dynamics/meshes/C10_ice_cleavage_shards_v2.glb", True),
    ("D_events/D06_ice_flakes/D06_ice_flakes_v2.glb", False),
    ("D_events/D08_ice_cavity_rim/D08_ice_cavity_rim_v2.glb", False),
]


def write_png_rgb8(path: Path, rgb: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    h, w, _ = rgb.shape

    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (
            struct.pack(">I", len(payload))
            + tag
            + payload
            + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    scanlines = b"".join(b"\x00" + rgb[r].tobytes() for r in range(h))
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(scanlines, 6))
        + chunk(b"IEND", b"")
    )


def load_png_via_bpy(path: Path) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    rgba = np.flipud(buf.reshape((h, w, 4)))
    return np.rint(np.clip(rgba[:, :, :3] * 255.0, 0, 255)).astype(np.uint8)


def setup_base_scene(tile_px: int = 380) -> bpy.types.Object:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 20
    scn.cycles.use_denoising = False
    scn.render.resolution_x = tile_px
    scn.render.resolution_y = tile_px
    scn.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("AuditWorld")
    scn.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.11, 0.14, 0.17, 1.0)
        bg.inputs[1].default_value = 0.85

    def sun(name: str, rot: tuple[float, float, float], energy: float, col: tuple[float, float, float]):
        ld = bpy.data.lights.new(name=name, type="SUN")
        ld.energy = energy
        ld.color = col
        ld.angle = math.radians(6.0)
        lo = bpy.data.objects.new(name=name, object_data=ld)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)
        scn.collection.objects.link(lo)

    sun("Key", (46.0, 12.0, -38.0), 3.1, (0.90, 0.95, 1.0))
    sun("Fill", (68.0, -18.0, 138.0), 0.95, (0.68, 0.78, 0.88))

    cam_d = bpy.data.cameras.new("AuditCam")
    cam_d.lens = 58.0
    cam_o = bpy.data.objects.new("AuditCam", cam_d)
    scn.collection.objects.link(cam_o)
    scn.camera = cam_o
    return cam_o


def point_camera(cam: bpy.types.Object, target: Vector, direction: Vector, radius: float) -> None:
    d = direction.normalized()
    dist = max(radius * 2.95, 0.25)
    cam.location = target + d * dist
    look = (target - cam.location).normalized()
    cam.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()


def make_clay_mat(name: str, rgb: tuple[float, float, float], rough: float = 0.58) -> bpy.types.Material:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
    return m


def make_vcol_mat() -> bpy.types.Material:
    m = bpy.data.materials.new("VColDiag")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    nt.links.new(attr.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def compute_bounds(objs: list[bpy.types.Object]) -> tuple[Vector, float]:
    pts: list[Vector] = []
    for o in objs:
        for v in o.data.vertices:
            pts.append(o.matrix_world @ v.co)
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = 0.5 * (mn + mx)
    rad = max((mx - mn).length * 0.5, 0.05)
    return center, rad


def add_ground_reference(z_ground: float, radius: float) -> bpy.types.Object:
    """Thin dark reference grid plane at z=0 for A01b ground-rooting verification!"""
    bpy.ops.mesh.primitive_plane_add(size=radius * 2.6, location=(0.0, radius * 0.55, z_ground))
    plane_obj = bpy.context.active_object
    plane_obj.name = "GroundRef"
    m = make_clay_mat("GroundDark", (0.16, 0.20, 0.23), 0.85)
    plane_obj.data.materials.append(m)
    return plane_obj


def render_board(out_path: Path, tile_px: int = 360, assets_override: list[tuple[str, bool]] | None = None) -> None:
    pad = 8
    rows_img: list[np.ndarray] = []
    asset_list = assets_override if assets_override is not None else ASSETS

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for r_idx, (fname, explode_shards) in enumerate(asset_list):
            cam = setup_base_scene(tile_px)
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=str(KIT / fname))
            meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
            meshes.sort(key=lambda o: o.name)

            if explode_shards and len(meshes) > 1:
                for i, o in enumerate(meshes):
                    col_i = i % 4
                    row_i = i // 4
                    o.location += Vector(((col_i - 1.5) * 0.62, (row_i - 0.5) * 0.68, 0.0))
                bpy.context.view_layer.update()

            ground_ref = None
            if "A01b_ground" in fname or "A04_glacial" in fname or "A05_surging" in fname:
                # Show exact y=0 (Blender z=0) ground plane in View 1 & View 2 to verify root weld & subterranean skirt!
                _, rad0 = compute_bounds(meshes)
                ground_ref = add_ground_reference(0.0, rad0)

            center, radius = compute_bounds(meshes)

            clay_main = make_clay_mat("ClayMain", (0.64, 0.69, 0.73), 0.52)
            slot_ext = make_clay_mat("SlotExt", (0.48, 0.66, 0.74), 0.45)
            slot_frac = make_clay_mat("SlotFrac", (0.94, 0.42, 0.34), 0.55)
            wire_dark = make_clay_mat("WireDark", (0.05, 0.07, 0.09), 0.8)
            vcol_mat = make_vcol_mat()

            def assign_slots(o: bpy.types.Object, m0: bpy.types.Material, m1: bpy.types.Material) -> None:
                while len(o.data.materials) < 2:
                    o.data.materials.append(m0)
                o.data.materials[0] = m0
                o.data.materials[1] = m1

            row_tiles: list[np.ndarray] = []

            # View 1: 52.5 deg Top-Down Clay
            for o in meshes:
                assign_slots(o, clay_main, clay_main)
            point_camera(cam, center, Vector((0.26, -0.60, math.tan(math.radians(52.5)) * 0.65)), radius)
            p1 = tmp_dir / f"r{r_idx}_v1.png"
            bpy.context.scene.render.filepath = str(p1)
            bpy.ops.render.render(write_still=True)
            row_tiles.append(load_png_via_bpy(p1))

            # View 2: Pure Side / 3/4 Slot Profile (Slot 0 = slate blue, Slot 1 = coral fracture!)
            for o in meshes:
                assign_slots(o, slot_ext, slot_frac)
            point_camera(cam, center, Vector((0.92, -0.32, 0.28)), radius)
            p2 = tmp_dir / f"r{r_idx}_v2.png"
            bpy.context.scene.render.filepath = str(p2)
            bpy.ops.render.render(write_still=True)
            row_tiles.append(load_png_via_bpy(p2))

            if ground_ref is not None:
                ground_ref.hide_render = True

            # View 3: 3/4 Perspective Clay + Wireframe modifier overlay
            wire_mods: list[tuple[bpy.types.Object, str]] = []
            for o in meshes:
                assign_slots(o, clay_main, clay_main)
                o.data.materials.append(wire_dark)
                wm = o.modifiers.new("AuditWire", "WIREFRAME")
                wm.thickness = max(radius * 0.0075, 0.0012)
                wm.use_even_offset = False
                wm.use_replace = False
                wm.material_offset = 2
                wire_mods.append((o, wm.name))
            point_camera(cam, center, Vector((0.68, -0.72, 0.44)), radius)
            p3 = tmp_dir / f"r{r_idx}_v3.png"
            bpy.context.scene.render.filepath = str(p3)
            bpy.ops.render.render(write_still=True)
            row_tiles.append(load_png_via_bpy(p3))
            for o, mname in wire_mods:
                o.modifiers.remove(o.modifiers[mname])

            # View 4: Vertex Color Diagnostic (R=bevel, G=axial/path, B=radial/height)
            for o in meshes:
                assign_slots(o, vcol_mat, vcol_mat)
            point_camera(cam, center, Vector((0.55, -0.75, 0.58)), radius)
            p4 = tmp_dir / f"r{r_idx}_v4.png"
            bpy.context.scene.render.filepath = str(p4)
            bpy.ops.render.render(write_still=True)
            row_tiles.append(load_png_via_bpy(p4))

            # Stitch 4 views horizontally with dark border
            spacer_v = np.full((tile_px, pad, 3), 20, dtype=np.uint8)
            stitched_row = np.concatenate(
                [row_tiles[0], spacer_v, row_tiles[1], spacer_v, row_tiles[2], spacer_v, row_tiles[3]],
                axis=1,
            )
            rows_img.append(stitched_row)

    row_w = rows_img[0].shape[1]
    spacer_h = np.full((pad, row_w, 3), 20, dtype=np.uint8)
    full_parts: list[np.ndarray] = [spacer_h]
    for r in rows_img:
        full_parts.append(r)
        full_parts.append(spacer_h)
    board = np.concatenate(full_parts, axis=0)
    # Pad outer left/right border
    side_pad = np.full((board.shape[0], pad, 3), 20, dtype=np.uint8)
    board = np.concatenate([side_pad, board, side_pad], axis=1)
    write_png_rgb8(out_path, board)
    print("CLAY_BOARD_SAVED", out_path)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(EVIDENCE_DIR / "blender_clay_audit_round1.png"))
    parser.add_argument("--step1-serac", action="store_true")
    parser.add_argument("--tile-px", type=int, default=420)
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    args = parser.parse_args(argv)
    assets_list = None
    if args.step1_serac:
        assets_list = [
            (str(STUDY_DIR / "A04_glacial_serac_wall_v2.glb"), False),
            (str(STUDY_DIR / "A05_surging_water_curtain_v2.glb"), False),
        ]
    render_board(Path(args.out), tile_px=args.tile_px, assets_override=assets_list)


if __name__ == "__main__":
    main()
