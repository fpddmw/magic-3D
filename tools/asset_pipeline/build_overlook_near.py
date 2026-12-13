"""Blender 4.5 | Near-ground stylized chiaroscuro 3D assets for the Overlook.

Run with:
  .local/blender/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/asset_pipeline/build_overlook_near.py

All 10 assets export to game/art_kit/architecture/overlook/near/*.glb using
build_belfry.Sculpture (Blender Z-up -> Godot Y-up via export_yup=True:
Blender (x, y, z) -> Godot (x, z, -y)).
"""

import json
import struct
import sys
from math import atan2, cos, pi, radians, sin, sqrt, tau
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_belfry as kit
from build_belfry import (
    BRASS,
    EMBER,
    FIRE,
    LEAD,
    LIME,
    MOSS,
    SHADE,
    SLATE,
    Sculpture,
    rng,
)

OUT = Path(__file__).resolve().parents[2] / "game/art_kit/architecture/overlook/near"

# Foliage & bark palettes (all stone/bark/foliage maintain r < 0.85 and r - b <= 0.16)
BARK_DARK = (0.072, 0.066, 0.060)
BARK_MID = (0.132, 0.118, 0.102)
BARK_LIGHT = (0.180, 0.166, 0.142)

PINE_DEEP = (0.036, 0.082, 0.078)
PINE_MID = (0.056, 0.128, 0.112)
PINE_TEAL = (0.074, 0.168, 0.145)
PINE_TIP = (0.104, 0.205, 0.158)

OLIVE_BASE = (0.052, 0.096, 0.068)
OLIVE_TEAL = (0.076, 0.142, 0.105)
OLIVE_MID = (0.118, 0.165, 0.084)
OCHRE_TIP = (0.242, 0.208, 0.095)


def _transform_points(pts, rot_deg=(0.0, 0.0, 0.0), offset=(0.0, 0.0, 0.0)):
    """Rotate and translate a list of 3D points."""
    mat = Matrix.Translation(Vector(offset)) @ Euler(
        tuple(radians(a) for a in rot_deg), "XYZ"
    ).to_matrix().to_4x4()
    return [tuple(mat @ Vector(p)) for p in pts]


def _box_verts(cx, cy, cz, w, d, h):
    """Return 8 corners of an axis-aligned box centered at (cx, cy, cz)."""
    hw, hd, hh = w * 0.5, d * 0.5, h * 0.5
    return [
        (cx - hw, cy - hd, cz - hh),
        (cx + hw, cy - hd, cz - hh),
        (cx + hw, cy + hd, cz - hh),
        (cx - hw, cy + hd, cz - hh),
        (cx - hw, cy - hd, cz + hh),
        (cx + hw, cy - hd, cz + hh),
        (cx + hw, cy + hd, cz + hh),
        (cx - hw, cy + hd, cz + hh),
    ]


_BOX_FACES = [
    (0, 3, 2, 1),
    (4, 5, 6, 7),
    (0, 1, 5, 4),
    (1, 2, 6, 5),
    (2, 3, 7, 6),
    (3, 0, 4, 7),
]


def _tilted_box(b, cx, cy, cz, w, d, h, rot_deg, col, bevel=0.02, ground_z=None):
    """Add a rotated box; if ground_z is set, shift vertically so min z == ground_z."""
    verts = _transform_points(_box_verts(0.0, 0.0, 0.0, w, d, h), rot_deg, (cx, cy, cz))
    if ground_z is not None:
        dz = ground_z - min(v[2] for v in verts)
        verts = [(x, y, z + dz) for x, y, z in verts]
    b.solid(verts, _BOX_FACES, col, bevel)
    return verts


def _tilted_fluted_drum(
    b, cx, cy, cz, r, length, flutes, rot_deg, col, bevel=0.012, ground_z=None
):
    """Create a broken fluted column drum with rotated pose."""
    n = flutes * 2
    rings = []
    for t in (-0.5, 0.5):
        z_local = t * length
        ring = []
        for i in range(n):
            ang = tau * i / n
            rad = r * (0.91 if i % 2 else 1.0)
            # Slight irregular chipped break at one end
            break_dz = 0.0
            if t > 0:
                break_dz = 0.045 * sin(ang * 2.0 + 0.7) + 0.025 * cos(ang * 3.0)
            ring.append((rad * cos(ang), rad * sin(ang), z_local + break_dz))
        rings.append(ring)

    flat = _transform_points([v for ring in rings for v in ring], rot_deg, (cx, cy, cz))
    if ground_z is not None:
        dz = ground_z - min(v[2] for v in flat)
        flat = [(x, y, z + dz) for x, y, z in flat]

    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, j + n, i + n))
    faces.append(tuple(reversed(range(n))))
    faces.append(tuple(range(n, 2 * n)))
    b.solid(flat, faces, col, bevel)
    return flat


def _sweep_ring_colors(b, rings, ring_colors, bevel=0.0):
    """Sweep rings with per-segment face colors along the sweep."""
    n = len(rings[0])
    idx = len(b.v)
    b.v.extend(v for ring in rings for v in ring)
    for j in range(len(rings) - 1):
        col = ring_colors[min(j, len(ring_colors) - 1)]
        k = rng.uniform(0.84, 1.06) if col[0] < 0.94 else 1.0
        shaded = tuple(c * k for c in col)
        for i in range(n):
            a = j * n + i
            c = j * n + (i + 1) % n
            b.faces.append([idx + a, idx + c, idx + c + n, idx + a + n])
            b.colors.append(shaded)
    last = (len(rings) - 1) * n
    c0 = ring_colors[0]
    k0 = rng.uniform(0.84, 1.06) if c0[0] < 0.94 else 1.0
    b.faces.append([idx + i for i in reversed(range(n))])
    b.colors.append(tuple(c * k0 for c in c0))
    c1 = ring_colors[-1]
    k1 = rng.uniform(0.84, 1.06) if c1[0] < 0.94 else 1.0
    b.faces.append([idx + last + i for i in range(n)])
    b.colors.append(tuple(c * k1 for c in c1))
    b.bevel.extend([bevel] * (len(rings) * n))


def _foliage_pad(b, center, rx, ry, h, yaw_deg, tilt_deg, col, n=9, wind_bias=0.12, min_z=None):
    """Thick sculpted chiaroscuro foliage pad (bevel=0, closed volumetric dome)."""
    profile = [
        (0.00, 0.22, -0.05),
        (0.18, 0.78, 0.00),
        (0.45, 1.00, 0.04),
        (0.75, 0.84, 0.09),
        (0.94, 0.44, 0.13),
        (1.00, 0.10, 0.15),
    ]
    rings = []
    for u, r_scale, x_shift in profile:
        z_local = u * h
        ring = []
        for i in range(n):
            ang = tau * i / n + u * 0.28
            lobe = 1.0 + 0.14 * sin(3.0 * ang + 0.9) + 0.08 * cos(5.0 * ang)
            px = rx * r_scale * lobe * cos(ang) + x_shift * wind_bias * rx
            py = ry * r_scale * lobe * sin(ang)
            pz = z_local + 0.04 * h * sin(2.0 * ang + u * 2.0) * (1.0 - abs(2.0 * u - 1.0))
            ring.append((px, py, pz))
        rings.append(ring)

    flat = _transform_points(
        [v for ring in rings for v in ring], (0.0, tilt_deg, yaw_deg), center
    )
    if min_z is not None:
        flat = [(x, y, max(min_z, z)) for x, y, z in flat]
    rings_tx = [flat[j * n : (j + 1) * n] for j in range(len(profile))]
    b.sweep(rings_tx, col, bevel=0)


# ---------------------------------------------------------------------------
# 1. terrace_steps.glb
# ---------------------------------------------------------------------------
def terrace_steps(b):
    """8 chunky weathered stone steps, X=-3..+3, Y=-2.1..+2.1, rising +Y from z=0 to z=1.6.

    Forward/climbing direction: +Y in Blender (Godot -Z), bottom entry at y=-2.1 (z=0),
    top tread at y=+2.1 (z=1.60). Side parapets & end piers rise up to z=2.45.
    """
    rng.seed("terrace_steps")

    # Backing core beneath steps so no gaps show from behind/underneath
    for i in range(8):
        y0 = -2.1 + i * 0.525
        y1 = 2.1
        top_z = (i + 1) * 0.20 - 0.06
        if top_z > 0.02:
            b.ashlar(0.0, (y0 + y1) * 0.5, top_z * 0.5, 4.78, y1 - y0, top_z, SHADE, 0.008)

    # 8 chunky stone steps (each step has 4 staggered tread slabs with clean z=(i+1)*0.20 top)
    tread_splits = [-2.40, -1.22, 0.04, 1.24, 2.40]
    for i in range(8):
        y_center = -2.1 + (i + 0.5) * 0.525
        top_z = (i + 1) * 0.20
        riser_h = 0.20
        # Riser block underneath overhang
        b.ashlar(0.0, y_center + 0.015, top_z - riser_h * 0.55, 4.80, 0.495, riser_h * 0.88, SLATE, 0.015)

        # Tread blocks (staggered joint pattern every other step)
        offset = 0.16 if i % 2 else -0.14
        xs = [-2.40] + [max(-2.32, min(2.32, x + offset)) for x in tread_splits[1:-1]] + [2.40]
        for k in range(len(xs) - 1):
            w = (xs[k + 1] - xs[k]) - 0.014
            cx = (xs[k] + xs[k + 1]) * 0.5
            slab_h = 0.088
            col = LIME if (i + k) % 3 == 0 else SLATE
            # Keep exact walkable top surface at top_z and flush bottom entry at y=-2.100
            slab_y = y_center - 0.012 if i > 0 else y_center + 0.004
            slab_d = (0.535 if i > 0 else 0.520) + rng.uniform(-0.006, 0.006)
            b.ashlar(
                cx,
                slab_y,
                top_z - slab_h * 0.5,
                w,
                slab_d,
                slab_h,
                col,
                0.020,
            )

    # Side parapet walls & end piers (X outer edges reach +-3.00, Y reaches -2.10..+2.10)
    for side in (-1, 1):
        px = side * 2.68  # wall width 0.56 -> +-2.40..+-2.96
        # Continuous lower base plinth under parapet
        b.ashlar(px, 0.0, 0.24, 0.58, 4.18, 0.48, SLATE, 0.018)
        b.ashlar(side * 2.38, -1.65, 0.08, 0.12, 0.85, 0.16, MOSS, 0.010)

        # Stepped parapet wall segments (4 rising tiers between front and rear piers)
        for t in range(4):
            seg_y = -1.14 + t * 0.76
            base_z = 0.46 + t * 0.34
            wall_h = 0.62
            b.ashlar(px, seg_y, base_z + wall_h * 0.5, 0.54, 0.745, wall_h, SLATE, 0.018, 0.006)
            # Shadow reveal under coping
            b.ashlar(px, seg_y, base_z + wall_h + 0.03, 0.56, 0.75, 0.06, SHADE, 0.008)
            # Heavy beveled coping stone
            b.ashlar(px, seg_y, base_z + wall_h + 0.115, 0.62, 0.76, 0.11, LIME, 0.024)

        # Front bottom pier (y = -2.10..-1.46, X reaches +-3.00)
        fy = -1.78
        b.ashlar(side * 2.64, fy, 0.48, 0.68, 0.64, 0.96, SLATE, 0.022)
        b.ashlar(side * 2.64, fy, 1.00, 0.70, 0.64, 0.07, SHADE, 0.010)
        b.ashlar(side * 2.64, fy, 1.11, 0.72, 0.64, 0.15, LIME, 0.024)
        # Tapered pier cap
        b.sweep(
            [
                [(side * 2.64 + sx * 0.34, fy + sy * 0.31, 1.18) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                [(side * 2.64 + sx * 0.16, fy + sy * 0.15, 1.32) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
            ],
            LIME,
            bevel=0.015,
        )

        # Rear top pier (y = +1.46..+2.10, X reaches +-3.00)
        ry = 1.78
        b.ashlar(side * 2.64, ry, 1.06, 0.68, 0.64, 2.12, SLATE, 0.022)
        b.ashlar(side * 2.64, ry, 2.16, 0.70, 0.64, 0.07, SHADE, 0.010)
        b.ashlar(side * 2.64, ry, 2.27, 0.72, 0.64, 0.15, LIME, 0.024)
        b.sweep(
            [
                [(side * 2.64 + sx * 0.34, ry + sy * 0.31, 2.34) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
                [(side * 2.64 + sx * 0.16, ry + sy * 0.15, 2.45) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
            ],
            LIME,
            bevel=0.015,
        )


# ---------------------------------------------------------------------------
# 2. cliff_retaining_wall.glb
# ---------------------------------------------------------------------------
def cliff_retaining_wall(b):
    """6.0 m wide x 2.4 m deep retaining wall, top surface z=0 down to z=-6.5 m."""
    rng.seed("cliff_retaining_wall")

    # Recessed dark mortar core from z=-6.5 to z=-0.24
    b.ashlar(0.0, 0.0, -3.37, 5.84, 1.88, 6.26, SHADE, 0.010)

    # 10 staggered ashlar courses (-6.48..-0.30)
    courses = 10
    course_h = 6.18 / courses
    for row in range(courses):
        z_mid = -6.48 + (row + 0.5) * course_h
        cols = 6 if row % 2 == 0 else 7
        block_w = 5.96 / cols
        for c in range(cols):
            cx = -2.98 + (c + 0.5) * block_w
            # Slight batter/depth variation per block for deep chiaroscuro joints
            d = 2.04 + rng.uniform(-0.04, 0.05) - (row * 0.012)
            col = MOSS if (row <= 2 and (c + row) % 3 == 0) else (LIME if (row + c) % 5 == 0 else SLATE)
            b.ashlar(cx, 0.0, z_mid, block_w - 0.022, d, course_h - 0.018, col, 0.022, 0.010)

    # Subtle mossy lower plinth band along base (z=-6.5..-5.55)
    for k in range(5):
        bx = -2.4 + k * 1.2
        b.ashlar(bx, -0.05, -6.12, 1.16, 2.24, 0.76, MOSS if k % 2 else SHADE, 0.024)
    b.ashlar(0.0, 0.0, -6.38, 6.00, 2.38, 0.24, SHADE, 0.020)

    # Three chunky sloped buttress piers at sides (-2.42, +2.42) and center (0.0)
    for bx in (-2.42, 0.0, 2.42):
        # Tapered swept buttress body protruding toward -Y (and subtle counter-buttress +Y)
        rings = [
            [(bx - 0.52, -1.20, -6.50), (bx + 0.52, -1.20, -6.50), (bx + 0.52, 1.18, -6.50), (bx - 0.52, 1.18, -6.50)],
            [(bx - 0.48, -1.18, -4.40), (bx + 0.48, -1.18, -4.40), (bx + 0.48, 1.14, -4.40), (bx - 0.48, 1.14, -4.40)],
            [(bx - 0.43, -1.12, -2.10), (bx + 0.43, -1.12, -2.10), (bx + 0.43, 1.08, -2.10), (bx - 0.43, 1.08, -2.10)],
            [(bx - 0.39, -1.04, -0.34), (bx + 0.39, -1.04, -0.34), (bx + 0.39, 1.02, -0.34), (bx - 0.39, 1.02, -0.34)],
        ]
        b.sweep(rings, SLATE, bevel=0.026)
        # Buttress cap & collar
        b.ashlar(bx, 0.0, -0.44, 0.86, 2.18, 0.14, LIME, 0.018)
        b.ashlar(bx, -1.08, -2.12, 0.92, 0.16, 0.14, LIME, 0.016)
        b.ashlar(bx, -1.12, -4.42, 1.00, 0.16, 0.16, MOSS, 0.016)

    # Recessed shadow course & top weathered coping ledge (top surface strictly at z=0.0)
    b.ashlar(0.0, 0.0, -0.27, 5.96, 2.16, 0.08, SHADE, 0.010)
    for k in range(6):
        cx = -2.50 + k * 1.00
        b.ashlar(cx, 0.0, -0.115, 0.982, 2.40, 0.23, LIME if k % 2 == 0 else SLATE, 0.024)


# ---------------------------------------------------------------------------
# 3. cliff_overhang_slab.glb
# ---------------------------------------------------------------------------
def cliff_overhang_slab(b):
    """4.5 m x 4.5 m walkable overhang deck at z=0, irregular outer edge (+Y), twin vaulted corbel ribs to z=-2.8."""
    rng.seed("cliff_overhang_slab")

    # Backing anchor haunch wall on cliff-attachment side (-Y: -2.25..-1.40) down to z=-2.8
    # Keep inner core inset from -2.25 and +Y course faces to prevent any coplanar z-fighting
    b.ashlar(0.0, -1.80, -1.54, 4.18, 0.72, 2.50, SHADE, 0.016)
    for j in range(4):
        z_c = -2.45 + j * 0.62
        b.ashlar(-1.12, -1.79, z_c, 2.18, 0.92, 0.58, SLATE, 0.022)
        b.ashlar(1.12, -1.79, z_c, 2.18, 0.92, 0.58, SLATE, 0.022)

    # Structural under-slab soffit spanning toward overhang (+Y)
    b.ashlar(0.0, -0.25, -0.34, 4.10, 3.60, 0.28, SHADE, 0.018)

    # Twin heavy vaulted stone corbel ribs at x = +-1.25 (z=-2.8..0.0)
    for side in (-1, 1):
        rx = side * 1.25
        # Corbel footing & lower pilaster tucked slightly inside back wall face (-Y) and projecting toward +Y
        b.ashlar(rx, -1.72, -2.52, 0.78, 0.90, 0.56, LIME, 0.024)
        b.ashlar(rx, -1.68, -1.96, 0.70, 0.76, 0.58, SLATE, 0.022)
        b.ashlar(rx, -1.64, -1.60, 0.76, 0.82, 0.14, LIME, 0.016)

        # Swept arched corbel rib projecting from (y=-1.45, z=-2.25) to (y=+1.95, z=-0.34)
        rib_rings = []
        steps = 11
        for i in range(steps):
            t = i / (steps - 1)
            # Concave gothic haunch arc curving outward & upward
            py = -1.45 + 3.40 * (t ** 0.78)
            pz = -2.25 + 1.91 * (1.0 - (1.0 - t) ** 1.85)
            # Tangent angle for rib thickness normal
            dt = 0.02
            t2 = min(1.0, t + dt)
            t0 = max(0.0, t - dt)
            dy = (-1.45 + 3.40 * (t2 ** 0.78)) - (-1.45 + 3.40 * (t0 ** 0.78))
            dz = (-2.25 + 1.91 * (1.0 - (1.0 - t2) ** 1.85)) - (-2.25 + 1.91 * (1.0 - (1.0 - t0) ** 1.85))
            ang = atan2(dz, dy)
            ny, nz = -sin(ang), cos(ang)
            thick = 0.34 - 0.10 * t
            hw = 0.25 - 0.04 * t
            rib_rings.append([
                (rx - hw, py - thick * ny, pz - thick * nz),
                (rx + hw, py - thick * ny, pz - thick * nz),
                (rx + hw, py + 0.10 * ny, pz + 0.10 * nz),
                (rx - hw, py + 0.10 * ny, pz + 0.10 * nz),
            ])
        b.sweep(rib_rings, LIME, bevel=0.020)

        # Stepped masonry spandrel blocks tucked between rib and soffit
        for k in range(5):
            u = (k + 0.5) / 5.0
            sy = -1.30 + 2.85 * u
            sz_bot = -2.05 + 1.65 * (1.0 - (1.0 - u) ** 1.75)
            sz_top = -0.26
            sh = max(0.24, sz_top - sz_bot)
            b.ashlar(rx, sy, sz_top - sh * 0.5, 0.36, 0.52, sh, SLATE, 0.015)

    # Center secondary relieving corbel bracket
    b.ashlar(0.0, -1.62, -1.55, 0.62, 0.85, 1.35, SLATE, 0.020)
    b.ashlar(0.0, -1.05, -0.78, 0.54, 1.35, 0.72, LIME, 0.022)

    # Clean walkable top flagstone deck (top strictly at z=0.0, irregular broken outer cliff edge at +Y)
    rows = [
        (-2.25, -1.12, 4, 0.0),
        (-1.12, 0.05, 5, 0.0),
        (0.05, 1.22, 4, 0.04),
        (1.22, 2.25, 5, 0.14),
    ]
    for r_idx, (y0, y1, cols, jag) in enumerate(rows):
        x_step = 4.50 / cols
        for c in range(cols):
            x0 = -2.25 + c * x_step + (0.01 if c > 0 else 0.0)
            x1 = -2.25 + (c + 1) * x_step - (0.01 if c < cols - 1 else 0.0)
            # Irregular broken outer cliff edge along +Y (reaches +2.25 on projecting slabs)
            if r_idx == len(rows) - 1:
                y1_left = 2.25 if c in (1, 3) else (1.96 + rng.uniform(-0.08, 0.14))
                y1_right = 2.25 if c in (1, 2) else (1.92 + rng.uniform(-0.08, 0.16))
            else:
                y1_left = y1 - 0.008
                y1_right = y1 - 0.008
            pts = [
                (x0, y0 + 0.008, -0.22),
                (x1, y0 + 0.008, -0.22),
                (x1, y1_right, -0.22),
                (x0, y1_left, -0.22),
                (x0, y0 + 0.008, 0.00),
                (x1, y0 + 0.008, 0.00),
                (x1, y1_right, 0.00),
                (x0, y1_left, 0.00),
            ]
            col = LIME if (r_idx + c) % 2 == 0 else SLATE
            b.solid(pts, _BOX_FACES, col, chamfer=0.020)


# ---------------------------------------------------------------------------
# 4. overhead_aqueduct_arch.glb
# ---------------------------------------------------------------------------
def overhead_aqueduct_arch(b):
    """Ruined gothic pointed aqueduct arch: clear span ~8 m (-4..+4), height z=0..7.2 m, thickness Y=1.8 m."""
    rng.seed("overhead_aqueduct_arch")

    # Twin heavy stepped piers centered around x=+-4.0 (clear inner span ~6.9..7.4, outer ~8.9)
    # Wait: keep outer pier within +-4.45 and clear opening wide around -4..+4;
    # specifically piers centered at x=+-3.85 with shaft +-3.35..+-4.35 -> clear arch span ~6.7 m,
    # arch outer extrados & spandrel spanning x=-4.45..+4.45, height z=0..7.2 m, Y=-0.9..+0.9.
    pier_x = 3.80
    for side in (-1, 1):
        px = side * pier_x
        # Stepped footing & lower plinth (z=0..0.95)
        b.ashlar(px, 0.0, 0.20, 1.24, 1.80, 0.40, SHADE, 0.022)
        b.ashlar(px, 0.0, 0.62, 1.14, 1.72, 0.44, SLATE, 0.022)
        b.ashlar(px, 0.0, 0.90, 1.18, 1.76, 0.12, LIME, 0.016)

        # Solid recessed dark mortar core inside pier shaft so course bevels never leak sky light
        b.ashlar(px, 0.0, 2.10, 0.84, 1.42, 2.38, SHADE, 0.008)

        # Main pier shaft courses (z=0.96..3.24)
        for j in range(5):
            zc = 1.19 + j * 0.45
            col = SLATE if j % 2 == 0 else LIME
            b.ashlar(px, 0.0, zc, 0.96, 1.56, 0.43, col, 0.020, 0.008)
            # Outer side buttress pilaster
            b.ashlar(px + side * 0.50, 0.0, zc, 0.20, 0.84, 0.42, SLATE, 0.014)

        # Pier capital impost molding (z=3.22..3.52)
        b.ashlar(px, 0.0, 3.30, 1.10, 1.68, 0.14, SHADE, 0.012)
        b.ashlar(px, 0.0, 3.44, 1.18, 1.76, 0.16, LIME, 0.018)

        # Recessed dark wrought-iron tie band around pier upper shaft
        b.ashlar(px, 0.0, 2.75, 1.01, 1.61, 0.060, LEAD, 0.006)

    # Pointed two-centered gothic arch ribs (springing at x=+-3.38, z=3.50 up to apex z=5.55)
    # Using quadratic lancet formula matching Sculpture.arc: x = side * r * (1 - t^2), z = z0 + h * t
    span_r = 3.38
    arch_h = 2.05
    z_spring = 3.50
    for side in (-1, 1):
        # Front & rear chamfered stone rib moldings
        for y_rib in (-0.72, 0.72):
            b.arc(0.0, y_rib, z_spring, span_r, side, arch_h / span_r, 1.0, LIME, 0.18, 0.16)
            b.arc(0.0, y_rib * 0.90, z_spring - 0.03, span_r - 0.06, side, arch_h / (span_r - 0.06), 1.0, SHADE, 0.10, 0.10)

        # Dressed arch voussoir blocks & upper spandrel masonry up to z=6.12
        segs = 10
        for j in range(segs):
            t0, t1 = j / segs, (j + 1) / segs
            x0 = side * span_r * (1.0 - t0 * t0)
            x1 = side * span_r * (1.0 - t1 * t1)
            z0 = z_spring + arch_h * t0
            z1 = z_spring + arch_h * t1
            # Arch ring voussoir
            col_v = LIME if j % 2 == 0 else SLATE
            b.prism(
                [(x0, z0), (x1, z1), (x1 * 1.04, z1 + 0.36), (x0 * 1.04, z0 + 0.36)],
                0.0,
                1.44,
                col_v,
                bevel=0.014,
            )
            # Spandrel fill from extrados up to aqueduct bed z=6.12
            b.prism(
                [(x0 * 1.04, z0 + 0.34), (x1 * 1.04, z1 + 0.34), (x1 * 1.04, 6.12), (x0 * 1.04, 6.12)],
                0.0,
                1.36,
                SLATE if j % 3 else SHADE,
                bevel=0.012,
            )

        # Haunch fill above outer pier top (x=+-3.38..+-4.35, z=3.50..6.12)
        b.ashlar(side * 3.86, 0.0, 4.81, 0.96, 1.44, 2.62, SLATE, 0.020)

    # Keystone at apex
    b.ashlar(0.0, 0.0, 5.72, 0.34, 1.62, 0.56, LIME, 0.022)

    # Recessed dark wrought-iron tie clamps on exterior pier capitals (no protruding metallic squares or cross-span rod)
    for side in (-1, 1):
        b.ashlar(side * 3.86, -0.78, 3.60, 0.34, 0.08, 0.16, LEAD, 0.006)
        b.ashlar(side * 3.86, 0.78, 3.60, 0.34, 0.08, 0.16, LEAD, 0.006)

    # Upper aqueduct cornice & bed (z=6.12..6.42, full width 8.80m, Y=1.76m)
    b.ashlar(0.0, 0.0, 6.20, 8.76, 1.68, 0.16, SHADE, 0.012)
    b.ashlar(0.0, 0.0, 6.35, 8.84, 1.78, 0.14, LIME, 0.018)

    # Top open water trough channel (z=6.42..7.20) with raised stone lips & weathered breach
    # Trough floor
    b.ashlar(0.0, 0.0, 6.48, 8.72, 1.56, 0.12, SLATE, 0.012)

    # Raised side trough walls along Y=+-0.74 (breached on front -Y wall at x=+1.5..+3.7)
    segs_x = 12
    seg_w = 8.70 / segs_x
    for i in range(segs_x):
        cx = -4.35 + (i + 0.5) * seg_w
        # Rear (+Y) wall intact
        b.ashlar(cx, 0.72, 6.76, seg_w - 0.018, 0.24, 0.54, SLATE, 0.015)
        b.ashlar(cx, 0.72, 7.11, seg_w - 0.012, 0.30, 0.18, LIME, 0.018)

        # Front (-Y) wall has a ruined breach near the +X end (indices 8, 9, 10)
        if i in (8, 9, 10):
            # Ruined jagged stump only
            stump_h = 0.22 if i == 8 else (0.10 if i == 9 else 0.28)
            b.ashlar(cx, -0.72, 6.50 + stump_h * 0.5, seg_w - 0.025, 0.23, stump_h, SHADE, 0.016)
        else:
            b.ashlar(cx, -0.72, 6.76, seg_w - 0.018, 0.24, 0.54, SLATE, 0.015)
            b.ashlar(cx, -0.72, 7.11, seg_w - 0.012, 0.30, 0.18, LIME, 0.018)

        # Brass/iron tie clamps straddling trough ribs every 3 segments
        if i in (2, 5, 7):
            b.ashlar(cx, 0.0, 6.62, 0.09, 1.72, 0.055, LEAD, 0.005)
            b.ashlar(cx, -0.85, 6.76, 0.10, 0.05, 0.34, BRASS, 0.004)
            b.ashlar(cx, 0.85, 6.76, 0.10, 0.05, 0.34, BRASS, 0.004)


# ---------------------------------------------------------------------------
# 5. gargoyle_spout.glb
# ---------------------------------------------------------------------------
def gargoyle_spout(b):
    """1.8 m long stylized monumental stone waterspout projecting toward -Y (Godot +Z) from rear mounting block at y=0 (Godot z=0)."""
    rng.seed("gargoyle_spout")

    # Rear mounting block: overlap solidly into neck (y=0.0..-0.52) so zero seam gaps appear
    b.ashlar(0.0, -0.26, 0.40, 0.88, 0.52, 0.80, SLATE, 0.024)
    b.ashlar(0.0, -0.24, 0.83, 0.96, 0.48, 0.10, LIME, 0.016)
    b.ashlar(0.0, -0.24, 0.07, 0.94, 0.48, 0.14, SHADE, 0.016)

    # U-shaped wrought-iron collar strap around neck exterior (non-bright, keeps water chute completely open)
    b.ashlar(0.0, -0.49, 0.28, 0.74, 0.08, 0.22, LEAD, 0.006)
    for side in (-1, 1):
        b.ashlar(side * 0.35, -0.49, 0.56, 0.07, 0.08, 0.44, LEAD, 0.005)

    # Heavy underside tapered corbel & lower jaw breast (y=-0.42..-1.68)
    b.sweep(
        [
            [(-0.34, -0.42, 0.06), (0.34, -0.42, 0.06), (0.38, -0.42, 0.46), (-0.38, -0.42, 0.46)],
            [(-0.28, -0.96, 0.18), (0.28, -0.96, 0.18), (0.32, -0.96, 0.48), (-0.32, -0.96, 0.48)],
            [(-0.20, -1.48, 0.28), (0.20, -1.48, 0.28), (0.26, -1.48, 0.48), (-0.26, -1.48, 0.48)],
            [(-0.15, -1.72, 0.34), (0.15, -1.72, 0.34), (0.21, -1.72, 0.47), (-0.21, -1.72, 0.47)],
        ],
        SLATE,
        bevel=0.020,
    )

    # Open beveled water chute walls & floor running full length y=0.0..-1.80 (open at top and at y=-1.80)
    # Chute floor (continuous slope from z=0.52 at rear to z=0.45 at front lip)
    b.sweep(
        [
            [(-0.26, 0.00, 0.46), (0.26, 0.00, 0.46), (0.26, 0.00, 0.54), (-0.26, 0.00, 0.54)],
            [(-0.24, -0.90, 0.43), (0.24, -0.90, 0.43), (0.24, -0.90, 0.50), (-0.24, -0.90, 0.50)],
            [(-0.22, -1.80, 0.39), (0.22, -1.80, 0.39), (0.24, -1.80, 0.46), (-0.24, -1.80, 0.46)],
        ],
        SHADE,
        bevel=0.012,
    )
    # Left and right flared chute side walls (open top, flared lip at y=-1.80)
    for side in (-1, 1):
        b.sweep(
            [
                [(side * 0.20, 0.00, 0.52), (side * 0.34, 0.00, 0.52), (side * 0.36, 0.00, 0.78), (side * 0.20, 0.00, 0.78)],
                [(side * 0.18, -0.95, 0.48), (side * 0.32, -0.95, 0.48), (side * 0.34, -0.95, 0.74), (side * 0.18, -0.95, 0.74)],
                [(side * 0.19, -1.80, 0.44), (side * 0.33, -1.80, 0.44), (side * 0.37, -1.80, 0.68), (side * 0.22, -1.80, 0.68)],
            ],
            LIME,
            bevel=0.015,
        )

    # Stylized sculptural blocky chimerical head/cheek plates/horn ridges flanking the front spout
    for side in (-1, 1):
        # Swept folded wing-buttress / cheek plate
        b.prism(
            [(side * 0.35, 0.66), (side * 0.52, 0.76), (side * 0.54, 0.48), (side * 0.34, 0.36)],
            -0.84,
            0.68,
            SLATE,
            bevel=0.018,
        )
        # Angular brow ridge & horn horn-buttress flanking chute
        b.sweep(
            [
                [(side * 0.28, -0.82, 0.68), (side * 0.46, -0.82, 0.68), (side * 0.44, -0.82, 0.90), (side * 0.28, -0.82, 0.86)],
                [(side * 0.28, -1.28, 0.65), (side * 0.44, -1.28, 0.62), (side * 0.40, -1.28, 0.84), (side * 0.26, -1.28, 0.80)],
                [(side * 0.25, -1.58, 0.60), (side * 0.36, -1.58, 0.56), (side * 0.34, -1.58, 0.74), (side * 0.24, -1.58, 0.70)],
            ],
            LIME,
            bevel=0.016,
        )
        # Deep shadowed eye socket recess
        b.ashlar(side * 0.38, -1.32, 0.64, 0.08, 0.18, 0.10, SHADE, 0.008)
        # Blocky upper fang / jaw buttress tooth at front
        b.ashlar(side * 0.28, -1.66, 0.46, 0.10, 0.18, 0.22, LIME, 0.012)

    # Subtle moss streak on underside chin
    b.ashlar(0.0, -1.18, 0.21, 0.22, 0.48, 0.08, MOSS, 0.012)


# ---------------------------------------------------------------------------
# 6. tall_brazier.glb
# ---------------------------------------------------------------------------
def tall_brazier(b):
    """Height z=0..2.6 m: stepped plinth, fluted shaft, riveted LEAD/BRASS fire basket, EMBER coal bed, FIRE flame tongues."""
    rng.seed("tall_brazier")

    # Stepped octagonal/square plinth base (z=0.0..0.52)
    b.turn(0.0, 0.0, [(0.00, 0.54), (0.14, 0.52), (0.17, 0.45), (0.34, 0.44), (0.38, 0.36), (0.48, 0.35), (0.52, 0.28)], SLATE, n=8, rot=pi / 8)
    b.turn(0.0, 0.0, [(0.14, 0.50), (0.18, 0.50)], LIME, n=8, rot=pi / 8)
    b.turn(0.0, 0.0, [(0.34, 0.43), (0.38, 0.43)], LIME, n=8, rot=pi / 8)
    b.turn(0.0, 0.0, [(0.48, 0.33), (0.52, 0.33)], BRASS, n=8, rot=pi / 8)

    # Fluted stone/iron pedestal shaft (z=0.52..1.65)
    rings = []
    for k, (z, r_base) in enumerate([(0.52, 0.26), (0.72, 0.21), (1.10, 0.185), (1.48, 0.21), (1.62, 0.28)]):
        ring = []
        for i in range(16):
            ang = tau * i / 16
            r = r_base * (0.90 if i % 2 else 1.0)
            ring.append((r * cos(ang), r * sin(ang), z))
        rings.append(ring)
    b.sweep(rings, SLATE, bevel=0)

    # Iron & brass pedestal collars
    for z, r, col in [(0.74, 0.23, LEAD), (1.10, 0.205, BRASS), (1.46, 0.23, LEAD), (1.60, 0.30, LIME)]:
        b.turn(0.0, 0.0, [(z - 0.03, r * 0.94), (z, r), (z + 0.03, r * 0.94)], col, n=8, rot=pi / 8)

    # Flared riveted iron/brass fire basket (z=1.62..2.22)
    # Solid lower bowl dish in dark LEAD (open hollow cup, no top lid!)
    b.turn(
        0.0,
        0.0,
        [(1.62, 0.24), (1.70, 0.36), (1.80, 0.44), (1.84, 0.40), (1.76, 0.30), (1.74, 0.12)],
        LEAD,
        n=12,
    )
    # Open horizontal rings swept around Z axis (closed loop so basket interior stays completely open)
    for z_ring, r_ring, h_ring, t_ring, col in [
        (1.86, 0.48, 0.055, 0.030, BRASS),
        (2.14, 0.56, 0.065, 0.034, LEAD),
    ]:
        n_seg = 16
        ring_loop = []
        for i in range(n_seg + 1):
            ang = tau * (i % n_seg) / n_seg
            ca, sa = cos(ang), sin(ang)
            ring_loop.append([
                ((r_ring + dr) * ca, (r_ring + dr) * sa, z_ring + dz)
                for dr, dz in [(-t_ring, -h_ring * 0.5), (t_ring, -h_ring * 0.5), (t_ring, h_ring * 0.5), (-t_ring, h_ring * 0.5)]
            ])
        b.sweep(ring_loop, col, bevel=0)

    # 8 flared curved LEAD basket ribs + BRASS rivet studs
    for k in range(8):
        a = tau * k / 8
        ca, sa = cos(a), sin(a)
        pts_rib = [(0.26, 1.66), (0.42, 1.78), (0.50, 1.96), (0.57, 2.15), (0.60, 2.22)]
        rib_rings = []
        for r_pt, z_pt in pts_rib:
            # Cross-section of rib
            rib_rings.append([
                ((r_pt - 0.022) * ca - (-0.025) * sa, (r_pt - 0.022) * sa + (-0.025) * ca, z_pt),
                ((r_pt + 0.022) * ca - (-0.025) * sa, (r_pt + 0.022) * sa + (-0.025) * ca, z_pt),
                ((r_pt + 0.022) * ca - (0.025) * sa, (r_pt + 0.022) * sa + (0.025) * ca, z_pt),
                ((r_pt - 0.022) * ca - (0.025) * sa, (r_pt - 0.022) * sa + (0.025) * ca, z_pt),
            ])
        b.sweep(rib_rings, LEAD, bevel=0)
        # Brass rivet studs on belly and rim
        for rr, zz in [(0.49, 1.86), (0.58, 2.14)]:
            b.stem((rr * ca, rr * sa, zz), ((rr + 0.026) * ca, (rr + 0.026) * sa, zz), 0.022, BRASS, 0.65, 6)

    # Mounded glowing charcoal bed (EMBER) sitting cleanly inside the basket (z=1.76..2.06)
    b.turn(
        0.0,
        0.0,
        [(1.76, 0.36), (1.84, 0.41), (1.92, 0.36), (2.00, 0.24), (2.05, 0.08)],
        EMBER,
        n=10,
    )
    # Chunky glowing coal lumps + a few dark rim crusts
    for i in range(14):
        ang = tau * i / 14 + rng.uniform(-0.1, 0.1)
        rad = rng.uniform(0.08, 0.34)
        cx, cy = rad * cos(ang), rad * sin(ang)
        cz = 1.98 - 0.28 * rad
        col_c = LEAD if i % 5 == 0 else EMBER
        _tilted_box(
            b,
            cx,
            cy,
            cz,
            rng.uniform(0.08, 0.13),
            rng.uniform(0.07, 0.12),
            rng.uniform(0.05, 0.09),
            (rng.uniform(-25, 25), rng.uniform(-25, 25), rng.uniform(0, 180)),
            col_c,
            bevel=0,
        )

    # Sculpted stylized flame tongues core (FIRE) rising cleanly to z=2.60 m
    flame_specs = [
        (0.00, 0.00, 1.96, 2.60, 0.145, 0.03, 0.00),
        (0.11, 0.04, 1.95, 2.44, 0.095, 0.06, 0.35),
        (-0.10, 0.07, 1.95, 2.40, 0.090, 0.05, 2.10),
        (-0.04, -0.11, 1.94, 2.36, 0.085, 0.05, 4.20),
        (0.06, -0.09, 1.94, 2.32, 0.080, 0.04, 5.40),
        (0.16, -0.02, 1.93, 2.24, 0.065, 0.04, 1.10),
    ]
    for fx, fy, z_bot, z_top, r0, sway, phase in flame_specs:
        rings = []
        segs = 6
        for j in range(segs):
            u = j / (segs - 1)
            zz = z_bot + (z_top - z_bot) * u
            r = max(0.003, r0 * (1.0 - u) ** 0.72 * (1.0 + 0.18 * sin(pi * u)))
            ox = fx + sway * sin(u * pi * 1.4 + phase) * u
            oy = fy + sway * cos(u * pi * 1.2 + phase) * u
            twist = u * 1.1 + phase
            rings.append([
                (ox + r * cos(tau * k / 5 + twist), oy + r * sin(tau * k / 5 + twist), zz)
                for k in range(5)
            ])
        b.sweep(rings, FIRE, bevel=0)


# ---------------------------------------------------------------------------
# 7. waymarker_stele.glb
# ---------------------------------------------------------------------------
def waymarker_stele(b):
    """Height z=0..2.4 m: two-tier weathered stone plinth + slightly tilted carved stele with niche & brass inlay."""
    rng.seed("waymarker_stele")

    # Two-tier weathered stone plinth (z=0.0..0.46)
    b.ashlar(0.0, 0.0, 0.12, 1.16, 1.16, 0.24, SLATE, 0.024)
    b.ashlar(0.0, 0.0, 0.26, 0.96, 0.96, 0.06, SHADE, 0.010)
    b.ashlar(0.0, 0.0, 0.37, 0.88, 0.88, 0.18, LIME, 0.022)
    # Mossy corner wedges on plinth base
    b.ashlar(-0.42, -0.42, 0.06, 0.30, 0.30, 0.12, MOSS, 0.015)
    b.ashlar(0.40, 0.42, 0.05, 0.28, 0.28, 0.10, MOSS, 0.015)

    # Slightly tilted monumental stele shaft + niche + brass inlay + eroded crown (z=0.42..2.40)
    tilt = (2.2, -3.2, 4.0)  # subtle weathered lean

    # Stele main tapered octagonal-chamfered shaft in local coords, then tilted and seated on z=0.42
    def stele_pt(pts_local, col, bevel=0.016):
        tx = _transform_points(pts_local, tilt, (0.0, 0.0, 0.42))
        return tx

    # Main tapered shaft: local z=0..1.58 (after tilt & seating reaches ~2.00)
    shaft_rings = [
        [(-0.26, -0.20, 0.00), (0.26, -0.20, 0.00), (0.29, -0.14, 0.00), (0.29, 0.14, 0.00),
         (0.26, 0.20, 0.00), (-0.26, 0.20, 0.00), (-0.29, 0.14, 0.00), (-0.29, -0.14, 0.00)],
        [(-0.22, -0.17, 0.90), (0.22, -0.17, 0.90), (0.25, -0.11, 0.90), (0.25, 0.11, 0.90),
         (0.22, 0.17, 0.90), (-0.22, 0.17, 0.90), (-0.25, 0.11, 0.90), (-0.25, -0.11, 0.90)],
        [(-0.18, -0.14, 1.58), (0.18, -0.14, 1.58), (0.21, -0.09, 1.58), (0.21, 0.09, 1.58),
         (0.18, 0.14, 1.58), (-0.18, 0.14, 1.58), (-0.21, 0.09, 1.58), (-0.21, -0.09, 1.58)],
    ]
    shaft_tx = [stele_pt(r, SLATE) for r in shaft_rings]
    b.sweep(shaft_tx, SLATE, bevel=0.016)

    # Eroded chamfered pyramidal crown reaching strictly z=2.40 m
    crown_rings = [
        [(-0.21, -0.16, 1.56), (0.21, -0.16, 1.56), (0.23, 0.0, 1.56), (0.21, 0.16, 1.56),
         (-0.21, 0.16, 1.56), (-0.23, 0.0, 1.56)],
        [(-0.19, -0.14, 1.68), (0.19, -0.14, 1.68), (0.21, 0.0, 1.68), (0.19, 0.14, 1.68),
         (-0.19, 0.14, 1.68), (-0.21, 0.0, 1.68)],
        # Slight asymmetric chip on +X/+Y corner
        [(-0.04, -0.04, 1.98), (0.03, -0.04, 1.97), (0.04, 0.0, 1.95), (0.02, 0.03, 1.94),
         (-0.04, 0.04, 1.98), (-0.05, 0.0, 1.98)],
    ]
    crown_tx = [stele_pt(r, LIME) for r in crown_rings]
    # Normalize exact peak z to 2.40
    max_crown_z = max(p[2] for ring in crown_tx for p in ring)
    dz_top = 2.40 - max_crown_z
    crown_tx = [[(x, y, z + dz_top) for x, y, z in ring] for ring in crown_tx]
    b.sweep(crown_tx, LIME, bevel=0.014)

    # Front (-Y) recessed niche frame, dark niche backing & brass ring/band inlay
    # Transform all local stele parts consistently around plinth top (0, 0, 0.42)
    def stele_box(lx, ly, lz, w, d, h, col, bevel=0.010):
        verts = _transform_points(_box_verts(lx, ly, lz, w, d, h), tilt, (0.0, 0.0, 0.42))
        b.solid(verts, _BOX_FACES, col, bevel)

    stele_box(0.0, -0.17, 1.00, 0.34, 0.06, 0.56, LIME, 0.012)
    stele_box(0.0, -0.19, 1.00, 0.22, 0.04, 0.42, SHADE, 0.006)
    # Brass collar band around lower waist & inlaid brass ring centered inside niche
    stele_box(0.0, 0.0, 0.42, 0.54, 0.42, 0.06, BRASS, 0.005)
    ring_pts = [
        (0.075 * cos(tau * i / 16), -0.215, 1.02 + 0.075 * sin(tau * i / 16))
        for i in range(16)
    ]
    ring_tx = stele_pt(ring_pts, BRASS)
    for i in range(16):
        b.stem(ring_tx[i], ring_tx[(i + 1) % 16], 0.014, BRASS, 1.0, 6)


# ---------------------------------------------------------------------------
# 8. rubble_cluster.glb
# ---------------------------------------------------------------------------
def rubble_cluster(b):
    """~3.2 m x 2.8 m cluster resting cleanly on z=0..1.35 m; zero floating pieces."""
    rng.seed("rubble_cluster")

    # Ground-resting heavy fallen ashlar blocks (ground_z=0.0 guarantees firm contact)
    _tilted_box(b, -0.68, -0.35, 0.0, 1.18, 0.82, 0.54, (2.0, -3.5, 16.0), SLATE, 0.025, ground_z=0.0)
    _tilted_box(b, 0.58, -0.28, 0.0, 1.08, 0.88, 0.48, (-2.5, 4.0, -22.0), LIME, 0.024, ground_z=0.0)
    _tilted_box(b, -0.05, 0.56, 0.0, 1.32, 0.86, 0.58, (3.0, 1.5, 8.0), SLATE, 0.026, ground_z=0.0)
    _tilted_box(b, -1.16, 0.48, 0.0, 0.72, 0.64, 0.34, (-4.0, 5.0, 42.0), SHADE, 0.020, ground_z=0.0)
    _tilted_box(b, 1.12, 0.52, 0.0, 0.76, 0.68, 0.36, (3.0, -4.0, -38.0), SLATE, 0.020, ground_z=0.0)

    # Stacked upper ashlar blocks resting directly atop lower blocks (no floating!)
    _tilted_box(b, -0.42, 0.14, 0.0, 0.88, 0.66, 0.44, (8.0, -6.0, -14.0), LIME, 0.022, ground_z=0.47)
    _tilted_box(b, 0.22, 0.42, 0.0, 0.78, 0.62, 0.40, (-7.0, 8.0, 28.0), SLATE, 0.022, ground_z=0.50)

    # Tilted broken drum of a fluted column resting on ground & leaning on central block
    _tilted_fluted_drum(
        b,
        cx=0.48,
        cy=-0.52,
        cz=0.0,
        r=0.36,
        length=0.92,
        flutes=10,
        rot_deg=(68.0, -14.0, 34.0),
        col=LIME,
        bevel=0.012,
        ground_z=0.0,
    )

    # Cracked tilted slab fragment leaning firmly from z=0 up to z=1.35 m
    _tilted_box(
        b, -0.18, -0.08, 0.0, 1.18, 0.90, 0.22, (44.0, 11.0, -18.0), LIME, 0.020, ground_z=0.0
    )
    # Weathered broken cornice capstone perched solidly on the upper pile reaching z~1.35 m
    _tilted_box(b, -0.14, 0.28, 0.0, 0.62, 0.54, 0.36, (-9.0, 8.0, 18.0), SLATE, 0.020, ground_z=0.78)

    # Smaller corner stones and mossy curb stones grounded at z=0.0
    small_stones = [
        (-1.32, -0.45, 0.42, 0.36, 0.24, (0, 0, 25), MOSS),
        (-0.98, -0.96, 0.52, 0.40, 0.26, (4, -3, -15), SLATE),
        (-0.18, -1.04, 0.48, 0.38, 0.22, (-3, 5, 32), LIME),
        (1.06, -0.92, 0.46, 0.36, 0.24, (5, 4, -40), MOSS),
        (1.36, -0.14, 0.44, 0.42, 0.28, (-4, -6, 12), SHADE),
        (0.68, 1.06, 0.54, 0.42, 0.26, (2, 4, 52), SLATE),
        (-0.62, 1.08, 0.48, 0.38, 0.24, (-5, 3, -24), MOSS),
    ]
    for sx, sy, sw, sd, sh, srot, scol in small_stones:
        _tilted_box(b, sx, sy, 0.0, sw, sd, sh, srot, scol, 0.016, ground_z=0.0)


# ---------------------------------------------------------------------------
# 9. gnarled_cypress.glb
# ---------------------------------------------------------------------------
def gnarled_cypress(b):
    """Height z=0..6.2 m, bevel=0: windswept twisted trunk & 4 limbs leaning +X, 6 sculpted blocky foliage tiers."""
    rng.seed("gnarled_cypress")

    # Flared root buttresses anchored cleanly at z=0.0
    for k in range(5):
        ang = tau * k / 5 + 0.25
        rx, ry = cos(ang), sin(ang)
        root_rings = [
            [
                (0.48 * rx - 0.14 * ry, 0.48 * ry + 0.14 * rx, 0.00),
                (0.48 * rx + 0.14 * ry, 0.48 * ry - 0.14 * rx, 0.00),
                (0.76 * rx + 0.08 * ry, 0.76 * ry - 0.08 * rx, 0.00),
                (0.76 * rx - 0.08 * ry, 0.76 * ry + 0.08 * rx, 0.00),
            ],
            [
                (0.24 * rx - 0.11 * ry, 0.24 * ry + 0.11 * rx, 0.32),
                (0.24 * rx + 0.11 * ry, 0.24 * ry - 0.11 * rx, 0.32),
                (0.46 * rx + 0.07 * ry, 0.46 * ry - 0.07 * rx, 0.26),
                (0.46 * rx - 0.07 * ry, 0.46 * ry + 0.07 * rx, 0.26),
            ],
            [
                (0.06 * rx - 0.08 * ry, 0.06 * ry + 0.08 * rx, 0.68),
                (0.06 * rx + 0.08 * ry, 0.06 * ry - 0.08 * rx, 0.68),
                (0.20 * rx + 0.05 * ry, 0.20 * ry - 0.05 * rx, 0.62),
                (0.20 * rx - 0.05 * ry, 0.20 * ry + 0.05 * rx, 0.62),
            ],
        ]
        b.sweep(root_rings, BARK_DARK if k % 2 else BARK_MID, bevel=0)

    # Twisted tapered multi-segment trunk (z=0.0..5.25) leaning progressively downwind (+X)
    trunk_pts = [
        (0.00, 0.00, 0.00, 0.42),
        (0.04, 0.06, 0.70, 0.34),
        (0.14, -0.05, 1.50, 0.28),
        (0.32, 0.08, 2.35, 0.23),
        (0.56, 0.02, 3.20, 0.19),
        (0.82, -0.06, 4.05, 0.15),
        (1.06, 0.02, 4.85, 0.10),
        (1.22, 0.05, 5.42, 0.055),
    ]
    trunk_rings = []
    trunk_cols = []
    n_bark = 10
    for j, (tx, ty, tz, rad) in enumerate(trunk_pts):
        twist = j * 0.45
        ring = []
        for i in range(n_bark):
            ang = tau * i / n_bark + twist
            flute = 1.0 + 0.12 * sin(5.0 * ang)
            ring.append((tx + rad * flute * cos(ang), ty + rad * flute * sin(ang), tz))
        trunk_rings.append(ring)
        trunk_cols.append(BARK_DARK if j < 2 else (BARK_MID if j < 5 else BARK_LIGHT))
    _sweep_ring_colors(b, trunk_rings, trunk_cols, bevel=0)

    # 4 sweeping gnarled limbs leaning downwind (+X)
    limbs = [
        [(0.28, 0.05, 2.25, 0.165), (0.68, 0.36, 2.55, 0.125), (1.16, 0.56, 2.78, 0.085), (1.58, 0.62, 2.92, 0.048)],
        [(0.42, 0.02, 2.75, 0.150), (0.12, -0.44, 3.05, 0.115), (-0.18, -0.78, 3.28, 0.075), (0.06, -0.96, 3.45, 0.042)],
        [(0.66, -0.02, 3.55, 0.130), (1.18, -0.26, 3.85, 0.098), (1.66, -0.34, 4.08, 0.065), (1.98, -0.28, 4.22, 0.036)],
        [(0.90, 0.00, 4.30, 0.105), (0.72, 0.42, 4.60, 0.078), (0.98, 0.62, 4.82, 0.050), (1.28, 0.66, 4.95, 0.028)],
    ]
    for idx_l, limb in enumerate(limbs):
        l_rings = []
        for j, (lx, ly, lz, lr) in enumerate(limb):
            l_rings.append([
                (lx + lr * cos(tau * i / 6 + j * 0.3), ly + lr * sin(tau * i / 6 + j * 0.3), lz)
                for i in range(6)
            ])
        b.sweep(l_rings, BARK_MID if idx_l % 2 else BARK_DARK, bevel=0)

    # Rich overlapping sculpted windswept cypress bough tiers (tapered conical/organic clusters, no hovering UFO discs)
    tiers = [
        # (center_x, center_y, center_z, rx, ry, h, yaw, tilt, lower_col, upper_col)
        (1.36, 0.54, 2.74, 0.96, 0.78, 0.92, 18.0, 14.0, PINE_DEEP, PINE_MID),
        (0.08, -0.80, 3.18, 0.92, 0.74, 0.88, -26.0, 12.0, PINE_DEEP, PINE_TEAL),
        (1.62, -0.22, 3.64, 1.02, 0.82, 0.96, -12.0, 15.0, PINE_DEEP, PINE_TEAL),
        (0.92, 0.36, 4.18, 0.92, 0.76, 0.92, 22.0, 14.0, PINE_MID, PINE_TEAL),
        (1.22, -0.08, 4.74, 0.80, 0.68, 0.86, -8.0, 16.0, PINE_MID, PINE_TIP),
        (1.38, 0.06, 5.30, 0.62, 0.54, 0.78, 8.0, 18.0, PINE_TEAL, PINE_TIP),
        (1.52, 0.12, 5.76, 0.38, 0.34, 0.62, 14.0, 22.0, PINE_TEAL, PINE_TIP),
    ]
    for cx, cy, cz, rx, ry, h, yaw, tilt, c_low, c_hi in tiers:
        # Deep hanging shadow bough base
        _foliage_pad(b, (cx - 0.10, cy, cz - 0.16), rx * 1.08, ry * 1.06, h * 0.92, yaw, tilt * 0.65, c_low, n=9, wind_bias=0.14)
        # Sculpted overlapping upper crown sweeping downwind
        _foliage_pad(b, (cx + 0.10, cy + 0.04, cz + 0.14), rx * 0.88, ry * 0.86, h * 0.96, yaw + 16.0, tilt, c_hi, n=8, wind_bias=0.22)
        # Asymmetric ragged side bough cluster bridging vertical tiers
        _foliage_pad(b, (cx + 0.24, cy - 0.16, cz - 0.04), rx * 0.64, ry * 0.58, h * 0.74, yaw - 20.0, tilt * 1.15, c_low, n=7, wind_bias=0.26)
        _foliage_pad(b, (cx - 0.18, cy + 0.16, cz + 0.02), rx * 0.52, ry * 0.48, h * 0.68, yaw + 34.0, tilt * 0.9, c_hi, n=7, wind_bias=0.18)


# ---------------------------------------------------------------------------
# 10. cliff_tuft.glb
# ---------------------------------------------------------------------------
def cliff_tuft(b):
    """~1.2 m x 1.2 m footprint, ~0.65 m height, bevel=0: chunky bent grass blades & low cliff-shrub wedges leaning with wind (+X)."""
    rng.seed("cliff_tuft")

    # Root soil/moss anchor pad at z=0.0..0.09
    _foliage_pad(b, (0.0, 0.0, 0.0), 0.44, 0.42, 0.09, 0.0, 0.0, OLIVE_BASE, n=8, wind_bias=0.05, min_z=0.0)

    # Low sculpted cliff-shrub wedges leaning gently downwind (+X)
    shrub_wedges = [
        (-0.24, 0.22, 0.01, 0.34, 0.28, 0.22, 20.0, 10.0, OLIVE_BASE),
        (0.22, -0.20, 0.01, 0.36, 0.30, 0.24, -15.0, 14.0, OLIVE_TEAL),
        (-0.14, -0.26, 0.01, 0.32, 0.26, 0.18, -32.0, 8.0, OLIVE_BASE),
        (0.24, 0.20, 0.01, 0.32, 0.26, 0.21, 28.0, 16.0, OLIVE_MID),
    ]
    for sx, sy, sz, rx, ry, h, yaw, tilt, col in shrub_wedges:
        _foliage_pad(b, (sx, sy, sz), rx, ry, h, yaw, tilt, col, n=7, wind_bias=0.18, min_z=0.0)

    # 26 chunky sculpted 3D bent grass blades leaning with wind (+X), ochre tips on taller blades
    blade_count = 26
    for i in range(blade_count):
        ang = tau * i / blade_count + rng.uniform(-0.14, 0.14)
        rad = rng.uniform(0.06, 0.40)
        bx, by = rad * cos(ang), rad * sin(ang)
        is_tall = (i % 3 != 0)
        h = rng.uniform(0.54, 0.74) if is_tall else rng.uniform(0.32, 0.48)
        if i == 0:
            h = 0.75  # peaks right at ~0.65 m after parabolic bend
        w0 = rng.uniform(0.052, 0.078)
        thick0 = rng.uniform(0.018, 0.028)
        # Wind-bent lean (+X dominant, radial spread toward ~1.2m x 1.2m footprint)
        lean_x = rng.uniform(0.14, 0.28) * (h / 0.65) + 0.16 * cos(ang)
        lean_y = 0.22 * sin(ang) + rng.uniform(-0.04, 0.04)

        rings = []
        segs = 5
        for j in range(segs):
            u = j / (segs - 1)
            # Parabolic wind bend
            px = bx + lean_x * (u ** 1.55)
            py = by + lean_y * (u ** 1.35)
            pz = h * (u - 0.14 * (u ** 2.6))
            taper = max(0.18, 1.0 - 0.82 * (u ** 1.25))
            w = w0 * taper
            th = thick0 * taper
            nx, ny = -sin(ang), cos(ang)
            if j == 0:
                rings.append([
                    (px - w * nx, py - w * ny, 0.0),
                    (px, py, th),
                    (px + w * nx, py + w * ny, 0.0),
                    (px, py, 0.0),
                ])
            else:
                rings.append([
                    (px - w * nx, py - w * ny, pz),
                    (px, py, pz + th),
                    (px + w * nx, py + w * ny, pz),
                    (px, py, max(0.0, pz - th * 0.5)),
                ])

        if is_tall:
            seg_cols = [OLIVE_BASE, OLIVE_TEAL, OLIVE_MID, OCHRE_TIP]
        else:
            seg_cols = [OLIVE_BASE, OLIVE_BASE, OLIVE_TEAL, OLIVE_MID]
        _sweep_ring_colors(b, rings, seg_cols, bevel=0)


# ---------------------------------------------------------------------------
# Verification & GLB Inspection
# ---------------------------------------------------------------------------
def inspect_glb(path: Path):
    """Read exported GLB directly to verify Godot-space/Blender-space bbox, tri count, and byte size."""
    raw = path.read_bytes()
    size_bytes = len(raw)
    magic, version, length = struct.unpack_from("<III", raw, 0)
    assert magic == 0x46546C67, f"Invalid glTF magic in {path}"
    json_len, json_type = struct.unpack_from("<II", raw, 12)
    assert json_type == 0x4E4F534A
    gltf = json.loads(raw[20 : 20 + json_len].decode("utf-8"))

    prim = gltf["meshes"][0]["primitives"][0]
    pos_acc = gltf["accessors"][prim["attributes"]["POSITION"]]
    idx_acc = gltf["accessors"][prim["indices"]]

    g_min = pos_acc["min"]  # Godot: (x, y, z)
    g_max = pos_acc["max"]
    # Inverse of Blender (x, y, z) -> Godot (x, z, -y):
    # x_B = x_G, y_B = -z_G, z_B = y_G
    b_min = (g_min[0], -g_max[2], g_min[1])
    b_max = (g_max[0], -g_min[2], g_max[1])
    tris = idx_acc["count"] // 3
    return {
        "tris": tris,
        "bytes": size_bytes,
        "blender_min": b_min,
        "blender_max": b_max,
        "godot_min": tuple(g_min),
        "godot_max": tuple(g_max),
    }


ASSETS = (
    terrace_steps,
    cliff_retaining_wall,
    cliff_overhang_slab,
    overhead_aqueduct_arch,
    gargoyle_spout,
    tall_brazier,
    waymarker_stele,
    rubble_cluster,
    gnarled_cypress,
    cliff_tuft,
)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.OUT = OUT
    OUT.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []

    print("=" * 88)
    print(f"Exporting Overlook Near Assets -> {OUT}")
    print("=" * 88)
    for fn in ASSETS:
        name = fn.__name__
        if wanted and name not in wanted:
            continue
        rng.seed(name)
        item = Sculpture()
        fn(item)
        item.export(name)
        glb_path = OUT / f"{name}.glb"
        stats = inspect_glb(glb_path)
        bm, bx = stats["blender_min"], stats["blender_max"]
        gm, gx = stats["godot_min"], stats["godot_max"]
        print(
            f"[OK] {name}.glb | tris={stats['tris']} | size={stats['bytes']} B\n"
            f"     Blender BBox: X=[{bm[0]:.3f}..{bx[0]:.3f}] Y=[{bm[1]:.3f}..{bx[1]:.3f}] Z=[{bm[2]:.3f}..{bx[2]:.3f}]\n"
            f"     Godot   BBox: X=[{gm[0]:.3f}..{gx[0]:.3f}] Y=[{gm[1]:.3f}..{gx[1]:.3f}] Z=[{gm[2]:.3f}..{gx[2]:.3f}]"
        )
    print("=" * 88)
