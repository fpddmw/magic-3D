"""Dual-mode Coastal Basin Landmass Builder (`Batch 7`):
  1) Pure closed-form `eval_basin_terrain(x, z)` shared identically by Python & GDScript.
  2) System Python (`--textures`): generates 1024x1024 gouache Sand/Meadow albedo & normal PNGs
     plus 16-bit precision `shoreline_bathymetry.png` (256x256) in `shoreline/materials/`.
  3) Blender 4.5 (default): exports `kit_geology/shoreline_basin_landmass.glb`
     (`ShorelineTerrain` 192x176 + `ShorelineTerrainCol-colonly` 96x88 Jolt collider)
     and writes `kit_geology/ShorelineBasinLandmass.tscn`.
"""
from math import cos, exp, pi, sin, sqrt
from pathlib import Path
from random import Random
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT_SHORELINE = ROOT / "game/art_kit/architecture/shoreline"
OUT_MAT = OUT_SHORELINE / "materials"
OUT_GEOLOGY = OUT_SHORELINE / "kit_geology"

X_MIN, X_MAX = -140.0, 140.0
Z_MIN, Z_MAX = -75.0, 175.0
H_MIN, H_SPAN = -3.0, 24.0


def _clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else (hi if v > hi else v)


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = _clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _rect_mask(x: float, z: float, x0: float, x1: float, z0: float, z1: float, feather: float) -> float:
    dx = max(x0 - x, 0.0, x - x1)
    dz = max(z0 - z, 0.0, z - z1)
    dist = sqrt(dx * dx + dz * dz)
    return 1.0 - _smoothstep(0.0, feather, dist)


def eval_shoreline_z(x: float) -> float:
    ax = abs(x)
    t_bay = min(ax / 125.0, 1.15)
    return 3.2 - 25.0 * (t_bay ** 1.55) + 3.2 * sin(0.055 * x) + 1.7 * cos(0.11 * x + 0.7)


def eval_basin_terrain(x: float, z: float) -> float:
    """Exact deterministic heightfield (meters, sea level = -0.32 m) matching GDScript 1:1."""
    ax = abs(x)
    z_shore = eval_shoreline_z(x)
    d_in = z - z_shore

    # 1. Seaward wading shelf & two emergent/awash tidal sandbars
    if d_in < 0.0:
        y_sea = max(-2.45, -0.32 + 0.052 * d_in)
        deep_blend = _smoothstep(-32.0, -52.0, z)
        y_sea = y_sea * (1.0 - deep_blend) + (-2.45) * deep_blend
        # Keep central processional sea-pillar channel deep enough for pillars
        chan_mask = (1.0 - _smoothstep(12.0, 28.0, ax)) * (1.0 - _smoothstep(-16.0, -6.0, z))
        y_base = y_sea * (1.0 - chan_mask) + min(y_sea, -1.65) * chan_mask
    else:
        # 2. Gentle walkable sandy beach & dune berm (d_in in 0..16 m)
        y_beach = -0.32 + 0.092 * min(d_in, 16.0)
        dune_env = _smoothstep(2.0, 10.0, d_in) * (1.0 - _smoothstep(18.0, 34.0, d_in))
        y_beach += 0.32 * sin(0.14 * x + 0.22 * z) * dune_env

        # 3. Rolling meadow highlands (d_in > 14 m)
        t_hill = max(0.0, d_in - 14.0)
        lat = _smoothstep(8.0, 48.0, ax)
        y_meadow = (0.065 * t_hill + 2.8 * _smoothstep(12.0, 44.0, d_in)) * (0.28 + 0.72 * lat)
        y_meadow += lat * (
            2.10 * sin(0.038 * x + 0.031 * z + 0.4)
            + 1.35 * cos(0.067 * x - 0.046 * z + 1.1)
            + 0.65 * sin(0.125 * x + 0.095 * z)
        )
        y_base = y_beach + y_meadow * _smoothstep(10.0, 24.0, d_in)

    # Smooth tidal sandbars straddling west & east shallow bays
    bar_w = 0.78 * exp(-(((x + 38.0) / 15.5) ** 2 + ((z + 14.5) / 5.2) ** 2))
    bar_e = 0.66 * exp(-(((x - 44.0) / 14.0) ** 2 + ((z + 12.0) / 4.8) ** 2))
    y_base += bar_w + bar_e

    # Outer amphitheater rim rise for vast valley framing
    rim_x = _smoothstep(92.0, 138.0, ax)
    rim_z = _smoothstep(80.0, 155.0, z)
    y_base += 6.5 * (rim_x ** 1.5) + 5.5 * (rim_z ** 1.4)

    # 4. Architectural Excavation & Walkable Terrace Docking Masks
    # 4a. Central bronze canal, quay apron, and hub wings (depressed cleanly below flagstones & bronze trough)
    m_spine = _rect_mask(x, z, -6.80, 6.80, -1.2, 79.5, 1.8)
    m_quay = _rect_mask(x, z, -6.75, 6.75, -0.5, 8.8, 1.2)
    m_trav_beach = _rect_mask(ax, z, 6.8, 13.5, 1.8, 8.5, 2.5) * (1.0 - m_quay)
    m_wing_mid = _rect_mask(x, z, -5.80, 5.80, 25.5, 28.5, 1.5)
    m_wing_up = _rect_mask(x, z, -5.80, 5.80, 52.5, 55.5, 1.5)
    m_trench = max(m_spine, m_quay, m_wing_mid, m_wing_up)

    # 4b. Foreground cloister & double-stair foundation (depressed under pavers & stairs)
    m_cloister = _rect_mask(ax, z, 6.8, 13.4, 12.0, 34.2, 1.6)
    # 4c. Side portal glades at z=21m stepping flush onto meadow/beach
    m_portal = _rect_mask(ax, z, 13.0, 16.5, 17.5, 24.5, 2.2)

    # 4d. +3.60m second-story terrace docking shelf along outer meadow edge (z=33.5..52.5, |x|=12.65..18.0)
    # Keep inner |x|<12.3 depressed under UpperDeck/CloisterMidBlind so nothing pokes through stones!
    m_under_upper = _rect_mask(ax, z, 8.2, 12.2, 33.2, 51.8, 0.9)
    m_terrace_dock = _rect_mask(ax, z, 12.65, 17.5, 34.0, 51.5, 2.4) * (1.0 - m_under_upper)

    y = y_base
    y = y * (1.0 - m_trav_beach) + 0.06 * m_trav_beach
    y = y * (1.0 - m_trench) + (-0.46) * m_trench
    y = y * (1.0 - m_cloister) + (-0.28) * m_cloister
    y = y * (1.0 - m_portal) + 0.02 * m_portal
    y = y * (1.0 - m_under_upper) + min(y, 1.85) * m_under_upper
    y = y * (1.0 - m_terrace_dock) + 3.56 * m_terrace_dock
    return y


def eval_basin_normal(x: float, z: float, eps: float = 0.40) -> tuple[float, float, float]:
    hx = (eval_basin_terrain(x + eps, z) - eval_basin_terrain(x - eps, z)) / (2.0 * eps)
    hz = (eval_basin_terrain(x, z + eps) - eval_basin_terrain(x, z - eps)) / (2.0 * eps)
    nx, ny, nz = -hx, 1.0, -hz
    inv_l = 1.0 / max(1e-6, sqrt(nx * nx + ny * ny + nz * nz))
    return (nx * inv_l, ny * inv_l, nz * inv_l)


# ===========================================================================
# PART A: Gouache Sand / Meadow Textures + Bathymetry PNG (System Python)
# ===========================================================================
def generate_terrain_textures():
    import numpy as np
    from PIL import Image

    OUT_MAT.mkdir(parents=True, exist_ok=True)

    def tileable_fbm(sz: int, octaves: list[tuple[float, float]], seed: int) -> np.ndarray:
        rng_np = np.random.default_rng(seed)
        acc = np.zeros((sz, sz), dtype=np.float32)
        for freq_int, amp in octaves:
            f = int(freq_int)
            grid = rng_np.random((f, f), dtype=np.float32)
            # Smooth cyclic bilinear upsampling on integer periodic frequencies
            xs = np.linspace(0.0, float(f), sz, endpoint=False)
            ys = np.linspace(0.0, float(f), sz, endpoint=False)
            x0 = np.floor(xs).astype(np.int32) % f
            y0 = np.floor(ys).astype(np.int32) % f
            x1 = (x0 + 1) % f
            y1 = (y0 + 1) % f
            fx = xs - np.floor(xs)
            fy = ys - np.floor(ys)
            fx = fx * fx * (3.0 - 2.0 * fx)
            fy = fy * fy * (3.0 - 2.0 * fy)
            a = grid[np.ix_(y0, x0)]
            b = grid[np.ix_(y0, x1)]
            c = grid[np.ix_(y1, x0)]
            d = grid[np.ix_(y1, x1)]
            n = a * (1.0 - fy)[:, None] * (1.0 - fx)[None, :] + b * (1.0 - fy)[:, None] * fx[None, :] + c * fy[:, None] * (1.0 - fx)[None, :] + d * fy[:, None] * fx[None, :]
            acc += amp * n
        lo, hi = float(acc.min()), float(acc.max())
        return (acc - lo) / max(1e-6, hi - lo)

    def height_to_normal_png(h: np.ndarray, strength: float, out_path: Path):
        dh_dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
        dh_dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
        nx = -dh_dx
        ny = -dh_dy
        nz = np.ones_like(h)
        inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
        rgb = np.stack([(nx * inv) * 0.5 + 0.5, (ny * inv) * 0.5 + 0.5, (nz * inv) * 0.5 + 0.5], axis=-1)
        im = Image.fromarray(np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8), mode="RGB")
        im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
        im.save(out_path)
        print(f"BAKED {out_path.name} ({im.size[0]}x{im.size[1]})")

    def save_albedo_1024(rgb: np.ndarray, out_path: Path):
        im = Image.fromarray(np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8), mode="RGB")
        im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
        im.save(out_path)
        print(f"BAKED {out_path.name} ({im.size[0]}x{im.size[1]})")

    SZ = 1024  # crisp multi-frequency gouache strokes & mineral grain at 1024x1024
    # 1. Coastal Sand Albedo & Ripple Normal (crisp wind/wave sand ripples + fine mineral/shell grit)
    yy, xx = np.mgrid[0:SZ, 0:SZ]
    u = xx / float(SZ)
    v = yy / float(SZ)
    warp = tileable_fbm(SZ, [(4, 0.55), (10, 0.30), (24, 0.15)], seed=101)
    warp2 = tileable_fbm(SZ, [(6, 0.50), (14, 0.35), (32, 0.15)], seed=104)
    ripple_phase = 2.0 * np.pi * (10.0 * v + 2.0 * u) + (warp - 0.5) * 4.5 + 0.8 * np.sin(2.0 * np.pi * (3.0 * u - v))
    ripple = np.power(0.5 + 0.5 * np.sin(ripple_phase), 0.78)
    micro_grain = tileable_fbm(SZ, [(32, 0.35), (96, 0.40), (192, 0.25)], seed=102)
    shell_speck = tileable_fbm(SZ, [(64, 0.45), (192, 0.55)], seed=103)
    h_sand = np.clip(0.46 * ripple + 0.30 * warp2 + 0.24 * micro_grain, 0.0, 1.0)

    sand_dark = np.array([0.52, 0.49, 0.45], dtype=np.float32)
    sand_mid = np.array([0.66, 0.62, 0.56], dtype=np.float32)
    sand_light = np.array([0.78, 0.74, 0.67], dtype=np.float32)
    basalt_fleck = np.array([0.35, 0.36, 0.39], dtype=np.float32)

    sand_col = sand_dark * (1.0 - h_sand[..., None]) + sand_mid * h_sand[..., None]
    crest = np.clip((h_sand - 0.54) / 0.42, 0.0, 1.0)
    sand_col = sand_col * (1.0 - 0.58 * crest[..., None]) + sand_light * (0.58 * crest[..., None])
    fleck_mask = np.clip((shell_speck - 0.72) / 0.14, 0.0, 1.0) * 0.55
    sand_col = sand_col * (1.0 - fleck_mask[..., None]) + basalt_fleck * fleck_mask[..., None]

    save_albedo_1024(sand_col, OUT_MAT / "terrain_sand_albedo.png")
    height_to_normal_png(h_sand, strength=16.0, out_path=OUT_MAT / "terrain_sand_normal.png")

    # 2. Painterly Meadow Turf Albedo & Sod Normal (crisp gouache matted blades + dried sedge + moss)
    macro_m = tileable_fbm(SZ, [(4, 0.50), (8, 0.32), (16, 0.18)], seed=201)
    # Tightly directional tufted fiber frequencies blended across two oblique angles
    blade_u = tileable_fbm(SZ, [(32, 0.35), (84, 0.40), (192, 0.25)], seed=202)
    blade_v = np.roll(tileable_fbm(SZ, [(24, 0.35), (64, 0.40), (160, 0.25)], seed=203), shift=23, axis=1)
    clump_mask = np.clip((blade_u * 0.62 + blade_v * 0.38 - 0.28) / 0.52, 0.0, 1.0)
    fine_grit = tileable_fbm(SZ, [(48, 0.35), (128, 0.40), (256, 0.25)], seed=204)
    h_meadow = np.clip(0.32 * macro_m + 0.46 * clump_mask + 0.22 * fine_grit, 0.0, 1.0)

    moss_deep = np.array([0.27, 0.35, 0.28], dtype=np.float32)
    sage_mid = np.array([0.39, 0.48, 0.34], dtype=np.float32)
    dry_ochre = np.array([0.57, 0.53, 0.38], dtype=np.float32)
    clover_dark = np.array([0.21, 0.29, 0.24], dtype=np.float32)

    m_col = moss_deep * (1.0 - clump_mask[..., None]) + sage_mid * clump_mask[..., None]
    dry_patch = np.clip((macro_m - 0.50) / 0.38, 0.0, 1.0) * (0.45 + 0.55 * fine_grit)
    m_col = m_col * (1.0 - 0.70 * dry_patch[..., None]) + dry_ochre * (0.70 * dry_patch[..., None])
    wet_swale = np.clip((0.38 - macro_m) / 0.32, 0.0, 1.0)
    m_col = m_col * (1.0 - 0.48 * wet_swale[..., None]) + clover_dark * (0.48 * wet_swale[..., None])

    save_albedo_1024(m_col, OUT_MAT / "terrain_meadow_albedo.png")
    height_to_normal_png(h_meadow, strength=22.0, out_path=OUT_MAT / "terrain_meadow_normal.png")

    # 3. 16-bit Precision Shoreline Bathymetry & Height LUT (256x256 covering X in [-140,140], Z in [-75,175])
    B = 256
    bath = np.zeros((B, B, 3), dtype=np.uint8)
    for iz in range(B):
        z_w = Z_MIN + (iz + 0.5) / float(B) * (Z_MAX - Z_MIN)
        for ix in range(B):
            x_w = X_MIN + (ix + 0.5) / float(B) * (X_MAX - X_MIN)
            h_w = eval_basin_terrain(x_w, z_w)
            h_norm = _clamp((h_w - H_MIN) / H_SPAN, 0.0, 1.0)
            q16 = int(round(h_norm * 65535.0))
            bath[iz, ix, 0] = (q16 >> 8) & 0xFF
            bath[iz, ix, 1] = q16 & 0xFF
            bath[iz, ix, 2] = int(round(_clamp((h_w - (-3.0)) / 5.0, 0.0, 1.0) * 255.0))
    Image.fromarray(bath, mode="RGB").save(OUT_MAT / "shoreline_bathymetry.png")
    print("BAKED shoreline_bathymetry.png (256x256, 16-bit precision RG)")


# ===========================================================================
# PART B: Blender 4.5 Landmass GLB (`ShorelineTerrain` + `-colonly`) & .tscn
# ===========================================================================
def build_and_export_landmass_glb():
    import bpy
    import bmesh

    bpy.ops.wm.read_factory_settings(use_empty=True)
    OUT_GEOLOGY.mkdir(parents=True, exist_ok=True)
    OUT_MAT.mkdir(parents=True, exist_ok=True)

    def make_grid_mesh(obj_name: str, nx: int, nz: int, with_uv: bool):
        verts = []
        faces = []
        uvs = []
        uv2s = []
        for iz in range(nz + 1):
            tz = iz / float(nz)
            z_w = Z_MIN + tz * (Z_MAX - Z_MIN)
            for ix in range(nx + 1):
                tx = ix / float(nx)
                x_w = X_MIN + tx * (X_MAX - X_MIN)
                y_w = eval_basin_terrain(x_w, z_w)
                # Blender coords: (X=x_g, Y=-z_g, Z=y_g)
                verts.append((x_w, -z_w, y_w))
                if with_uv:
                    uvs.append((x_w * 0.22, -z_w * 0.22))
                    uv2s.append((tx, 1.0 - tz))

        stride = nx + 1
        for iz in range(nz):
            for ix in range(nx):
                a = iz * stride + ix
                b = a + 1
                c = (iz + 1) * stride + ix + 1
                d = (iz + 1) * stride + ix
                # Counter-clockwise upward-normal triangles in Blender (+Z normal)
                faces.append((a, d, c))
                faces.append((a, c, b))

        mesh = bpy.data.meshes.new(obj_name)
        mesh.from_pydata(verts, [], faces)
        mesh.update()

        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        degen = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        assert degen == 0, f"{obj_name}: found {degen} degenerate triangles"

        for p in mesh.polygons:
            p.use_smooth = True

        if with_uv:
            uv1 = mesh.uv_layers.new(name="UVMap")
            uv2 = mesh.uv_layers.new(name="UV2")
            for p in mesh.polygons:
                for li in p.loop_indices:
                    vi = mesh.loops[li].vertex_index
                    uv1.data[li].uv = uvs[vi]
                    uv2.data[li].uv = uv2s[vi]

        obj = bpy.data.objects.new(obj_name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj, len(mesh.vertices), len(mesh.polygons), degen

    vis_obj, v_v, v_t, v_d = make_grid_mesh("ShorelineTerrain", 192, 176, with_uv=True)
    col_obj, c_v, c_t, c_d = make_grid_mesh("ShorelineTerrainCol-colonly", 96, 88, with_uv=False)

    bpy.ops.object.select_all(action="DESELECT")
    vis_obj.select_set(True)
    col_obj.select_set(True)
    bpy.context.view_layer.objects.active = vis_obj

    glb_path = OUT_GEOLOGY / "shoreline_basin_landmass.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        use_selection=True,
        export_format="GLB",
        export_vertex_color="NONE",
        export_materials="NONE",
        export_tangents=True,
        export_normals=True,
        export_yup=True,
    )
    print(f"EXPORTED {glb_path.name}: vis=({v_v}v, {v_t}t, degen={v_d}), col=({c_v}v, {c_t}t, degen={c_d})")

    tscn_txt = '''[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://art_kit/architecture/belfry/painted_module.gd" id="1"]
[ext_resource type="PackedScene" path="res://art_kit/architecture/shoreline/kit_geology/shoreline_basin_landmass.glb" id="2"]
[ext_resource type="Material" path="res://art_kit/architecture/shoreline/materials/shoreline_terrain_splat.tres" id="3"]

[node name="ShorelineBasinLandmass" type="Node3D"]

[node name="Landmass" type="Node3D" parent="."]
script = ExtResource("1")
finish = ExtResource("3")

[node name="Terrain" parent="Landmass" instance=ExtResource("2")]
'''
    (OUT_GEOLOGY / "ShorelineBasinLandmass.tscn").write_text(tscn_txt, encoding="utf-8")


if __name__ == "__main__":
    if "--textures" in sys.argv:
        generate_terrain_textures()
    else:
        build_and_export_landmass_glb()
