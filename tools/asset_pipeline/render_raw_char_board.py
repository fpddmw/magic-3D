"""Render a 5-angle verification board (Front, 3/4, Side, Back, 52.5-deg Top-Down) for the 4 raw meshes.

Usage:
    /Users/a17919/.local/bin/uv run --offline --python 3.11 --with bpy==4.5.3 python tools/asset_pipeline/render_raw_char_board.py
"""

import math
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RAW_DIR = ROOT / ".local/char3d/raw_meshes"
OUT_DIR = ROOT / "game/assets/character_concepts/views"

MODELS = [
    ("mage_body", RAW_DIR / "mage_body_raw.glb", 1.80),
    ("stone_knight_body", RAW_DIR / "stone_knight_body_raw.glb", 2.15),
    ("mage_staff", RAW_DIR / "mage_staff_raw.glb", 1.75),
    ("stone_greatsword", RAW_DIR / "stone_greatsword_raw.glb", 1.65),
]

VIEWS = [
    ("front", (0.0, -1.0, 0.08)),
    ("three_quarter", (0.68, -0.72, 0.25)),
    ("side", (1.0, 0.0, 0.08)),
    ("back", (0.0, 1.0, 0.08)),
    ("topdown_52deg", (0.18, -0.60, 0.80)),
]


def render_tiles(tile_dir: Path) -> None:
    import bpy
    from mathutils import Vector

    def clear_scene() -> None:
        bpy.ops.wm.read_factory_settings(use_empty=True)

    def setup_world_and_lights() -> None:
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = 16
        scene.render.resolution_x = 384
        scene.render.resolution_y = 384
        scene.render.image_settings.file_format = "PNG"

        world = bpy.data.worlds.new("ClayWorld")
        scene.world = world
        world.use_nodes = True
        bg = world.node_tree.nodes.get("Background")
        if bg:
            bg.inputs[0].default_value = (0.14, 0.17, 0.20, 1.0)
            bg.inputs[1].default_value = 1.0

        def add_sun(name: str, rot_deg: tuple[float, float, float], energy: float, color: tuple[float, float, float]):
            light_data = bpy.data.lights.new(name=name, type="SUN")
            light_data.energy = energy
            light_data.color = color
            light_obj = bpy.data.objects.new(name=name, object_data=light_data)
            light_obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
            scene.collection.objects.link(light_obj)

        add_sun("KeySun", (48.0, 10.0, -35.0), 2.8, (0.88, 0.94, 1.0))
        add_sun("RimSun", (62.0, 0.0, 145.0), 1.4, (1.0, 0.80, 0.62))

    def import_and_normalize(glb_path: Path, target_height: float) -> float:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(glb_path))
        added = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        assert added, f"No mesh imported from {glb_path}"

        bpy.ops.object.select_all(action="DESELECT")
        for obj in added:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = added[0]
        if len(added) > 1:
            bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active

        mat = bpy.data.materials.new("ClayCheck")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.58, 0.62, 0.66, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.65
        obj.data.materials.clear()
        obj.data.materials.append(mat)

        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        coords = [obj.matrix_world @ Vector(v.co) for v in obj.data.vertices]
        min_v = Vector((min(c.x for c in coords), min(c.y for c in coords), min(c.z for c in coords)))
        max_v = Vector((max(c.x for c in coords), max(c.y for c in coords), max(c.z for c in coords)))
        size = max_v - min_v
        scale = target_height / max(size.z, 1e-4)
        cx = 0.5 * (min_v.x + max_v.x)
        cy = 0.5 * (min_v.y + max_v.y)
        for v in obj.data.vertices:
            p = v.co
            v.co = Vector(((p.x - cx) * scale, (p.y - cy) * scale, (p.z - min_v.z) * scale))
        obj.data.update()
        print(
            f"[{glb_path.name}] normalized size=({size.x * scale:.3f}, {size.y * scale:.3f}, {size.z * scale:.3f}) m",
            flush=True,
        )
        return target_height

    tile_dir.mkdir(parents=True, exist_ok=True)
    for label, glb_path, height_m in MODELS:
        if not glb_path.exists():
            print(f"Skipping missing {glb_path}", flush=True)
            continue
        clear_scene()
        setup_world_and_lights()
        h = import_and_normalize(glb_path, height_m)

        cam_data = bpy.data.cameras.new("Cam")
        cam_data.lens = 50.0
        cam_obj = bpy.data.objects.new("Cam", cam_data)
        bpy.context.scene.collection.objects.link(cam_obj)
        bpy.context.scene.camera = cam_obj

        target = Vector((0.0, 0.0, h * 0.50))
        dist = h * 2.15
        for vname, vdir_raw in VIEWS:
            d = Vector(vdir_raw).normalized()
            cam_obj.location = target + d * dist
            cam_obj.rotation_euler = (target - cam_obj.location).to_track_quat("-Z", "Y").to_euler()
            frame_path = tile_dir / f"{label}_{vname}.png"
            bpy.context.scene.render.filepath = str(frame_path)
            bpy.ops.render.render(write_still=True)


def pack_board(tile_dir: Path) -> None:
    from PIL import Image

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    board = Image.new("RGB", (384 * len(VIEWS), 384 * len(MODELS)), (36, 42, 48))
    for row, (label, _glb_path, _height_m) in enumerate(MODELS):
        for col, (vname, _vdir) in enumerate(VIEWS):
            frame_path = tile_dir / f"{label}_{vname}.png"
            if frame_path.exists():
                tile = Image.open(frame_path).convert("RGB")
                board.paste(tile, (col * 384, row * 384))
    out_board = OUT_DIR / "raw_3d_verify_board.jpg"
    board.save(out_board, quality=92)
    print(f"Saved {out_board.relative_to(ROOT)}", flush=True)


def main() -> None:
    if "--pack" in sys.argv:
        pack_board(Path(sys.argv[-1]))
        return
    with tempfile.TemporaryDirectory(prefix="raw_char_board_") as tmp:
        tmp_dir = Path(tmp)
        render_tiles(tmp_dir)
        subprocess.run([sys.executable, __file__, "--pack", str(tmp_dir)], check=False)
        if not (OUT_DIR / "raw_3d_verify_board.jpg").exists():
            subprocess.run(["/usr/bin/python3", __file__, "--pack", str(tmp_dir)], check=True)


if __name__ == "__main__":
    main()
