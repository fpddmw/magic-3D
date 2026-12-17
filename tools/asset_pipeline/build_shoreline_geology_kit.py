"""Blender 4.5 | L1 Modular kit_geology (6 pure geological L1 parts, ZERO plants, ZERO bricks).

Exports 6 L1 geological components into game/art_kit/architecture/shoreline/kit_geology/
using ShoreSculpture + trim_paint.tres:
  1. rock_shale_cliff_massif    (~7.8 x 5.4 x 6.2 m, dipping planar-cleaved dark shale massif)
  2. rock_shale_strata_ledge    (~5.6 x 4.2 x 2.15 m, flat-topped coastal shale terrace shelf)
  3. rock_basalt_column_cluster (~3.6 x 3.2 x 2.45 m, 19 clustered cleaved basalt columns)
  4. rock_talus_boulder_m       (~1.85 x 1.45 x 1.12 m, angular cleaved boulder + spall wedges)
  5. rock_talus_cobbles_s       (~0.96 x 0.78 x 0.48 m, 4 cleaved coastal cobbles)
  6. travertine_pool_basin      (~3.80 x 2.85 x 0.96 m, single fluted kidney calcite dam basin)
"""
from math import atan2, cos, pi, radians, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_shoreline_kit import (
    BASALT,
    CALCITE,
    LIME,
    OUT,
    POOL_BED,
    SHADE,
    SLATE,
    STONEBLUE,
    TRAV_FLANK,
    ShoreSculpture,
    rng,
)

OUT_GEOLOGY = OUT / "kit_geology"
SHALE_DARK = (0.072, 0.090, 0.120)


def _tilted_cleavage_planes(dip_deg=21.0, azimuth_deg=35.0, n_extra=8, rx=2.0, ry=1.5, rz=1.2, seed=1):
    """Build coherent dipping shale bedding planes + steep conjugate fracture planes."""
    rot_m = Matrix.Rotation(radians(azimuth_deg), 3, "Z") @ Matrix.Rotation(radians(dip_deg), 3, "Y")
    planes = [
        (tuple(rot_m @ Vector((0.0, 0.0, 1.0))), rz * 0.78),
        (tuple(rot_m @ Vector((0.0, 0.0, -1.0))), rz * 0.85),
    ]
    # Conjugate steep cleavage & fracture planes around azimuth
    for k in range(n_extra):
        th = (k / float(n_extra)) * tau + rng.uniform(-0.18, 0.18)
        tilt = rng.uniform(-0.42, 0.48)
        loc_n = Vector((cos(th), sin(th), tilt)).normalized()
        wn = rot_m @ loc_n
        r_proj = sqrt_ellipse(abs(loc_n.x) * rx, abs(loc_n.y) * ry, abs(loc_n.z) * rz)
        dist = r_proj * rng.uniform(0.62, 0.92)
        planes.append((tuple(wn), dist))
    return planes


def sqrt_ellipse(ax, ay, az):
    return (ax * ax + ay * ay + az * az) ** 0.5


def _rot_plane_z(planes, ang_rad):
    c, s = cos(ang_rad), sin(ang_rad)
    return [((nx * c - ny * s, nx * s + ny * c, nz), d) for (nx, ny, nz), d in planes]


# ---------------------------------------------------------------------------
# 1. rock_shale_cliff_massif (~7.8 x 5.4 x 6.2 m, coherent 21 deg bedding dip)
# ---------------------------------------------------------------------------
def build_rock_shale_cliff_massif(b):
    # Base core anchor below y_godot=0 (z_blender = -0.35 m)
    slabs = [
        # (center, radii, dip, azim, col, chamfer)
        ((0.0, 0.0, 1.55), (3.40, 2.35, 1.95), 21.0, 28.0, SHALE_DARK, 0.015),
        ((-1.45, 0.42, 2.85), (2.45, 1.85, 2.25), 22.0, 32.0, BASALT, 0.015),
        ((-2.25, 0.65, 4.15), (1.70, 1.35, 1.80), 20.0, 26.0, SLATE, 0.014),
        ((-2.65, 0.55, 5.10), (1.10, 0.88, 0.95), 23.0, 30.0, STONEBLUE, 0.013),
        ((0.95, -0.58, 2.40), (2.25, 1.65, 1.75), 19.0, 24.0, SLATE, 0.015),
        ((1.85, -0.82, 1.15), (2.10, 1.55, 1.35), 21.0, 34.0, SHALE_DARK, 0.014),
        ((2.85, -0.95, 0.45), (1.35, 1.15, 0.82), 18.0, 22.0, LIME, 0.013),
        ((-0.35, 1.38, 1.45), (2.15, 1.30, 1.65), 22.0, 36.0, BASALT, 0.014),
        ((0.40, -1.55, 0.72), (1.95, 1.15, 1.10), 20.0, 29.0, SHALE_DARK, 0.014),
        ((-1.80, -1.20, 0.62), (1.55, 1.10, 0.98), 21.0, 25.0, SLATE, 0.013),
        ((-0.85, -0.25, 3.65), (1.65, 1.25, 1.55), 22.0, 31.0, SHALE_DARK, 0.014),
    ]
    for idx, (ctr, rad, dip, az, col, ch) in enumerate(slabs):
        pls = _tilted_cleavage_planes(dip_deg=dip, azimuth_deg=az, n_extra=9, rx=rad[0], ry=rad[1], rz=rad[2], seed=10 + idx)
        b.polyhedron_rock(ctr, rad, pls, color=col, chamfer=ch, uv_role="cleaved_rock")


# ---------------------------------------------------------------------------
# 2. rock_shale_strata_ledge (~5.6 x 4.2 x 2.15 m, stepped walkable/landing shelf)
# ---------------------------------------------------------------------------
def build_rock_shale_strata_ledge(b):
    plates = [
        ((0.0, 0.0, 0.42), (2.75, 2.05, 0.68), 11.0, 18.0, SHALE_DARK),
        ((-0.35, 0.22, 0.96), (2.45, 1.85, 0.54), 10.0, 20.0, BASALT),
        ((0.42, -0.28, 1.42), (2.18, 1.65, 0.46), 8.0, 16.0, SLATE),
        ((-0.18, 0.14, 1.76), (1.95, 1.48, 0.34), 5.0, 14.0, STONEBLUE),
        ((1.45, 0.62, 0.55), (1.35, 1.10, 0.80), 14.0, 28.0, BASALT),
        ((-1.65, -0.58, 0.58), (1.28, 1.05, 0.82), 16.0, 22.0, SLATE),
        ((0.15, -0.95, 1.18), (1.42, 0.92, 0.55), 9.0, 15.0, LIME),
    ]
    for idx, (ctr, rad, dip, az, col) in enumerate(plates):
        pls = _tilted_cleavage_planes(dip_deg=dip, azimuth_deg=az, n_extra=8, rx=rad[0], ry=rad[1], rz=rad[2], seed=40 + idx)
        b.polyhedron_rock(ctr, rad, pls, color=col, chamfer=0.013, uv_role="cleaved_rock")


# ---------------------------------------------------------------------------
# 3. rock_basalt_column_cluster (~3.6 x 3.2 x 2.45 m, 19 hexagonal/pentagonal prisms)
# ---------------------------------------------------------------------------
def build_rock_basalt_column_cluster(b):
    # 19 tightly packed basalt columns with varied hexagonal/pentagonal profiles & tilted fracture caps
    cols = [
        (0.00, 0.00, 2.22, 0.40, 6, 0.18, 0.04, BASALT),
        (0.62, 0.14, 1.88, 0.38, 6, -0.14, 0.05, SHALE_DARK),
        (-0.58, 0.22, 1.94, 0.37, 6, 0.22, -0.05, SLATE),
        (0.18, -0.58, 1.72, 0.36, 5, -0.18, -0.03, SHALE_DARK),
        (-0.24, 0.60, 1.66, 0.36, 6, 0.15, 0.04, BASALT),
        (0.64, -0.44, 1.38, 0.34, 6, -0.12, 0.02, SLATE),
        (-0.62, -0.36, 1.46, 0.35, 5, 0.19, -0.04, STONEBLUE),
        (0.32, 0.66, 1.32, 0.33, 6, -0.20, 0.03, SHALE_DARK),
        (-0.82, 0.64, 1.18, 0.32, 6, 0.14, 0.05, BASALT),
        (1.16, 0.04, 1.12, 0.33, 6, -0.16, 0.06, SLATE),
        (-1.14, 0.08, 1.06, 0.32, 5, 0.18, -0.05, SHALE_DARK),
        (0.88, 0.62, 0.94, 0.30, 6, -0.14, 0.04, BASALT),
        (-0.18, -1.04, 0.92, 0.31, 6, 0.12, -0.06, LIME),
        (0.42, -0.96, 0.84, 0.30, 5, -0.15, -0.04, SHALE_DARK),
        (-0.84, -0.82, 0.78, 0.29, 6, 0.21, -0.03, SLATE),
        (0.98, -0.78, 0.66, 0.28, 6, -0.11, 0.05, STONEBLUE),
        (-0.46, 1.08, 0.74, 0.29, 5, 0.16, 0.05, SHALE_DARK),
        (0.14, 1.12, 0.62, 0.28, 6, -0.14, 0.04, BASALT),
        (1.38, -0.36, 0.54, 0.27, 5, -0.18, 0.04, SLATE),
    ]
    for ci, (cx, cy, h, r, n_sides, tilt_slope, lean, col) in enumerate(cols):
        rot0 = rng.uniform(0.0, tau)
        radii = [r * rng.uniform(0.88, 1.12) for _ in range(n_sides)]
        tilt_a = rng.uniform(0.0, tau)
        bot_ring = []
        top_ring = []
        for si in range(n_sides):
            ang = rot0 + si * tau / n_sides
            px = cx + radii[si] * cos(ang)
            py = cy + radii[si] * sin(ang)
            bot_ring.append((px, py, -0.25))
            # Cleaved tilted basalt top face + slight organic lean
            dz = tilt_slope * radii[si] * cos(ang - tilt_a)
            top_ring.append((px + lean * h * 0.25, py + lean * h * 0.12, h + dz))
        b.sweep([bot_ring, top_ring], col, bevel=0.012, uv_role="cleaved_rock")


# ---------------------------------------------------------------------------
# 4. rock_talus_boulder_m (~1.85 x 1.45 x 1.12 m, cleaved boulder + 2 spall flakes)
# ---------------------------------------------------------------------------
def build_rock_talus_boulder_m(b):
    p_main = _tilted_cleavage_planes(dip_deg=24.0, azimuth_deg=42.0, n_extra=9, rx=0.88, ry=0.68, rz=0.56, seed=70)
    b.polyhedron_rock((0.0, 0.0, 0.42), (0.88, 0.68, 0.56), p_main, color=SHALE_DARK, chamfer=0.014, uv_role="cleaved_rock")
    p_w1 = _tilted_cleavage_planes(dip_deg=18.0, azimuth_deg=15.0, n_extra=7, rx=0.52, ry=0.42, rz=0.32, seed=71)
    b.polyhedron_rock((-0.44, 0.26, 0.24), (0.52, 0.42, 0.32), p_w1, color=SLATE, chamfer=0.012, uv_role="cleaved_rock")
    p_w2 = _tilted_cleavage_planes(dip_deg=29.0, azimuth_deg=65.0, n_extra=7, rx=0.40, ry=0.34, rz=0.22, seed=72)
    b.polyhedron_rock((0.46, -0.24, 0.14), (0.40, 0.34, 0.22), p_w2, color=STONEBLUE, chamfer=0.011, uv_role="cleaved_rock")


# ---------------------------------------------------------------------------
# 5. rock_talus_cobbles_s (~0.96 x 0.78 x 0.48 m, 4 angular cobbles)
# ---------------------------------------------------------------------------
def build_rock_talus_cobbles_s(b):
    cobbles = [
        ((0.02, 0.02, 0.14), (0.34, 0.26, 0.22), 20.0, 30.0, BASALT),
        ((-0.26, 0.18, 0.10), (0.24, 0.19, 0.16), 16.0, 85.0, SLATE),
        ((0.28, -0.14, 0.09), (0.22, 0.17, 0.14), 25.0, 140.0, STONEBLUE),
        ((-0.08, -0.24, 0.07), (0.18, 0.15, 0.11), 12.0, 200.0, LIME),
    ]
    for ci, (ctr, rad, dip, az, col) in enumerate(cobbles):
        pls = _tilted_cleavage_planes(dip_deg=dip, azimuth_deg=az, n_extra=7, rx=rad[0], ry=rad[1], rz=rad[2], seed=90 + ci)
        b.polyhedron_rock(ctr, rad, pls, color=col, chamfer=0.010, uv_role="cobble_rock")


# ---------------------------------------------------------------------------
# 6. travertine_pool_basin (~3.80 x 2.85 x 0.96 m, single fluted kidney basin)
# ---------------------------------------------------------------------------
def build_travertine_pool_basin(b):
    # 72-station closed manifold kidney-shaped fluted calcite/travertine apron + rim + POOL_BED floor
    n_st = 72
    apron_rings = []
    rim_rings = []
    for i in range(n_st):
        th = i * tau / n_st
        c, s = cos(th), sin(th)
        # Organic kidney / scalloped travertine radius envelope
        kidney = 1.0 + 0.16 * cos(2.0 * th) - 0.12 * sin(th) + 0.05 * cos(3.0 * th + 0.4)
        rx = 1.62 * kidney
        ry = 1.18 * kidney
        # 24 vertical mineral drapery ribs strongest on downslope front (-Y / side flanks)
        rib = 0.065 * max(0.0, sin(24.0 * th)) ** 1.3 + 0.025 * cos(12.0 * th + 0.7)
        lip_wave = 0.032 * sin(9.0 * th) + 0.018 * cos(15.0 * th)
        z_lip = 0.78 + lip_wave

        # Closed 7-point cross section around rim & apron skirt (kept strictly non-self-intersecting)
        # Order goes clockwise/counter-clockwise around section perimeter:
        sec_pts = [
            ((rx - 0.30) * c, (ry - 0.30) * s, 0.52),                 # inner bed anchor
            ((rx - 0.16) * c, (ry - 0.16) * s, z_lip - 0.06),         # inner shelf slope
            ((rx + rib * 0.25) * c, (ry + rib * 0.25) * s, z_lip),    # rounded dam crest
            ((rx + 0.18 + rib) * c, (ry + 0.16 + rib) * s, z_lip - 0.10),  # overhanging drapery bulge
            ((rx + 0.22 + rib * 1.15) * c, (ry + 0.19 + rib * 1.15) * s, 0.32),  # mid fluted curtain
            ((rx + 0.14 + rib * 0.75) * c, (ry + 0.12 + rib * 0.75) * s, -0.18), # outer basal anchor
            ((rx - 0.26) * c, (ry - 0.26) * s, -0.18),                # underside base return
        ]
        apron_rings.append(sec_pts)

        # Clean CALCITE mineral rim cap collar sitting atop the crest
        rim_pts = [
            ((rx - 0.14) * c, (ry - 0.14) * s, z_lip - 0.035),
            ((rx + 0.04 + rib * 0.2) * c, (ry + 0.04 + rib * 0.2) * s, z_lip + 0.025),
            ((rx + 0.16 + rib * 0.45) * c, (ry + 0.14 + rib * 0.45) * s, z_lip - 0.015),
            ((rx - 0.04) * c, (ry - 0.04) * s, z_lip - 0.055),
        ]
        rim_rings.append(rim_pts)

    b.sweep(apron_rings, TRAV_FLANK, bevel=0.0, uv_role="flute_curtain", closed_path=True, vary=False, uv_center=(0.0, 0.0))
    b.sweep(rim_rings, CALCITE, bevel=0.0, uv_role="calcite_slab", closed_path=True, vary=False, uv_center=(0.0, 0.0))

    # Watertight recessed POOL_BED mineral floor & inner calcified shelf (24-gon kidney discs)
    n_disc = 36
    floor_xy = []
    shelf_xy = []
    for i in range(n_disc):
        th = i * tau / n_disc
        c, s = cos(th), sin(th)
        kidney = 1.0 + 0.16 * cos(2.0 * th) - 0.12 * sin(th) + 0.05 * cos(3.0 * th + 0.4)
        rx = 1.62 * kidney
        ry = 1.18 * kidney
        floor_xy.append(((rx - 0.22) * c, (ry - 0.22) * s))
        shelf_xy.append(((rx * 0.72) * c - 0.12, (ry * 0.72) * s + 0.06))
    b.prism_xy(floor_xy, -0.16, 0.56, POOL_BED, bevel=0.008, uv_role="calcite_slab", vary=False)
    b.prism_xy(shelf_xy, 0.50, 0.63, CALCITE, bevel=0.012, uv_role="calcite_slab", vary=False)


TSCN_SPECS = {
    "rock_shale_cliff_massif": ("RockShaleCliffMassif", "BoxShape3D", (6.80, 5.60, 4.80), (0.0, 2.75, 0.0)),
    "rock_shale_strata_ledge": ("RockShaleStrataLedge", "BoxShape3D", (5.20, 2.00, 3.80), (0.0, 0.95, 0.0)),
    "rock_basalt_column_cluster": ("RockBasaltColumnCluster", "CylinderShape3D", (1.60, 2.20), (0.0, 1.05, 0.0)),
    "rock_talus_boulder_m": ("RockTalusBoulderM", "BoxShape3D", (1.65, 0.98, 1.32), (0.0, 0.48, 0.0)),
    "rock_talus_cobbles_s": ("RockTalusCobblesS", "BoxShape3D", (0.90, 0.36, 0.72), (0.0, 0.16, 0.0)),
    "travertine_pool_basin": ("TravertinePoolBasin", "BoxShape3D", (3.55, 0.84, 2.65), (0.0, 0.40, 0.0)),
}


def write_geology_tscn(glb_name):
    pascal, shape_type, dims, pos = TSCN_SPECS[glb_name]
    if shape_type == "BoxShape3D":
        shape_block = f'[sub_resource type="BoxShape3D" id="RockBody"]\nsize = Vector3({dims[0]:.3f}, {dims[1]:.3f}, {dims[2]:.3f})'
    else:
        shape_block = f'[sub_resource type="CylinderShape3D" id="RockBody"]\nradius = {dims[0]:.3f}\nheight = {dims[1]:.3f}'
    content = f'''[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://art_kit/architecture/belfry/painted_module.gd" id="1"]
[ext_resource type="PackedScene" path="res://art_kit/architecture/shoreline/kit_geology/{glb_name}.glb" id="2"]
[ext_resource type="Material" path="res://art_kit/architecture/shoreline/trim_paint.tres" id="3"]

{shape_block}

[node name="{pascal}" type="Node3D"]

[node name="Masonry" type="Node3D" parent="."]
script = ExtResource("1")
finish = ExtResource("3")

[node name="Facing" parent="Masonry" instance=ExtResource("2")]

[node name="Abutment" type="StaticBody3D" parent="."]

[node name="Body" type="CollisionShape3D" parent="Abutment"]
position = Vector3({pos[0]:.3f}, {pos[1]:.3f}, {pos[2]:.3f})
shape = SubResource("RockBody")
'''
    (OUT_GEOLOGY / f"{pascal}.tscn").write_text(content, encoding="utf-8")


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    specs = [
        ("rock_shale_cliff_massif", build_rock_shale_cliff_massif),
        ("rock_shale_strata_ledge", build_rock_shale_strata_ledge),
        ("rock_basalt_column_cluster", build_rock_basalt_column_cluster),
        ("rock_talus_boulder_m", build_rock_talus_boulder_m),
        ("rock_talus_cobbles_s", build_rock_talus_cobbles_s),
        ("travertine_pool_basin", build_travertine_pool_basin),
    ]
    OUT_GEOLOGY.mkdir(parents=True, exist_ok=True)
    for name, fn in specs:
        if wanted and name not in wanted:
            continue
        rng.seed(name)
        sc = ShoreSculpture()
        fn(sc)
        sc.export(name, atlas="trim", out_dir=OUT_GEOLOGY)
        write_geology_tscn(name)
