"""Blender 4.5 | L1 Modular kit_masonry (21 pure stone, roof & bronze parts, ZERO plants).

Exports 21 L1 architectural components into game/art_kit/architecture/shoreline/kit_masonry/
using ShoreSculpture + Astra's flagstone relief atlas (belfry/paint.tres):
  1. masonry_ashlar_block          (0.84 x 0.44 x 0.36 m)
  2. masonry_fallen_voussoir       (0.74 x 0.64 x 0.46 m)
  3. pier_plinth_base              (1.64 x 1.64 m, z=-0.60..+0.80)
  4. column_buttress_shaft_4m      (1.20 x 1.20 m, z=0.00..+4.00)
  5. pier_corbel_capital           (1.80 x 1.80 m, z=0.00..+1.05)
  6. wall_ashlar_3m                (3.00 x 0.64 m, z=0.00..+3.60)
  7. wall_ashlar_breached_3m       (3.00 x 0.64 m, diagonal step + cramp)
  8. wall_blind_lancet_3m          (3.00 x 0.72 m, double-sided blind lancet)
  9. arch_pointed_3m               (3.00 m outer / 2.32 m open span, z=0..+2.80)
 10. arch_pointed_cantilever_stub  (x in [-1.50, -0.05], broken half-arch springer)
 11. arch_oculus_quarter           (90-deg quadrant R_in=4.20 R_out=5.45 d=1.80)
 12. flying_buttress_arm           (x=0..3.20, z=0..3.50, d=0.48)
 13. cornice_frieze_3m             (3.00 x 1.08 m, z=0..+0.96, gilded frieze)
 14. parapet_balustrade_3m         (3.00 x 0.38 m, z=0..+0.94)
 15. roof_gable_3m                 (3.00 x 1.16 m, z=0..+2.10, pitched slate)
 16. spire_pinnacle_cone           (0.98 x 0.98 m, z=0..+3.85, octagonal cone)
 17. spire_facet_tall              (45-deg spire wall r=2.85->0.32, z=0..+13.20)
 18. spire_facet_broken            (45-deg fractured facet r=2.85, z=0..+5.60)
 19. tracery_quatrefoil_medallion  (1.08 m dia x 0.18 m open-pierced rose)
 20. relief_astrolabe_seal         (0.96 m dia x 0.14 m carved bronze seal)
 21. sconce_corbel_bracket         (0.44 x 0.56 m, z=0..+2.45, LanternMount @ (0, 0.65, 0.36))
"""
from math import cos, pi, radians, sin, tau
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_shoreline_kit import (
    AGED_BRONZE,
    BASALT,
    BRASS,
    LEAD,
    LIME,
    OUT,
    PATINA,
    ROOF,
    SHADE,
    SLATE,
    STONEBLUE,
    ShoreSculpture,
    rng,
)

OUT_MASONRY = OUT / "kit_masonry"


# ---------------------------------------------------------------------------
# 1..5 Structural Blocks, Piers & Columns
# ---------------------------------------------------------------------------
def build_masonry_ashlar_block(b):
    b.ashlar(0.0, 0.0, 0.18, 0.84, 0.44, 0.36, LIME, 0.016, weather=0.008)


def build_masonry_fallen_voussoir(b):
    # Tapered wedge voussoir resting flat at z=0.00 .. +0.46 m with carved hood moulding & bronze arris
    pts_xz = [(-0.37, 0.0), (0.37, 0.0), (0.28, 0.46), (-0.28, 0.46)]
    b.prism(pts_xz, 0.0, 0.64, STONEBLUE, bevel=0.015)
    b.prism([(-0.34, 0.04), (0.34, 0.04), (0.26, 0.42), (-0.26, 0.42)], -0.31, 0.08, LIME, bevel=0.008, uv_role="fine_trim")
    b.ashlar(0.0, -0.34, 0.22, 0.54, 0.05, 0.045, BRASS, 0.004, uv_role="fine_trim", vary=False)


def build_pier_plinth_base(b):
    # Battered BASALT sub-foot (-0.60..0.00) + stepped Attic base (0.00..+0.80)
    b.sweep(
        [
            [(-0.92, -0.92, -0.60), (0.92, -0.92, -0.60), (0.92, 0.92, -0.60), (-0.92, 0.92, -0.60)],
            [(-0.82, -0.82, 0.00), (0.82, -0.82, 0.00), (0.82, 0.82, 0.00), (-0.82, 0.82, 0.00)],
        ],
        BASALT,
        bevel=0.016,
    )
    b.ashlar(0.0, 0.0, 0.16, 1.56, 1.56, 0.32, SLATE, 0.015)
    b.ashlar(0.0, 0.0, 0.36, 1.44, 1.44, 0.08, BRASS, 0.005, uv_role="fine_trim", vary=False)
    b.ashlar(0.0, 0.0, 0.54, 1.38, 1.38, 0.28, LIME, 0.014)
    b.ashlar(0.0, 0.0, 0.74, 1.28, 1.28, 0.12, SLATE, 0.012)


def build_column_buttress_shaft_4m(b):
    # 1.20 x 1.20 m shaft (z=0..+4.00) with coursed quoins, 4 octagonal corner colonnettes & mid weather-hoods
    b.ashlar(0.0, 0.0, 2.00, 0.92, 0.92, 3.96, SHADE, 0.0)
    for rk in range(8):
        zc = (rk + 0.5) * 0.50
        col = LIME if rk % 3 == 0 else (STONEBLUE if rk % 3 == 1 else SLATE)
        b.ashlar(0.0, 0.0, zc, 1.14, 1.14, 0.486, col, 0.014)
    # 4 Corner octagonal colonnettes with mid BRASS annulets & top necking ring
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.turn(sx * 0.56, sy * 0.56, [(0.0, 0.115), (0.14, 0.085), (3.86, 0.082), (4.00, 0.115)], LIME, n=8)
            b.turn(sx * 0.56, sy * 0.56, [(1.98, 0.105), (2.04, 0.105)], BRASS, n=8, vary=False)
    # 4-sided sloped LIME weather-hood belt at z=2.00 m + top BRASS collar at z=3.94
    for sy in (-1, 1):
        b.prism_yz([(sy * 0.65, 1.92), (sy * 0.55, 1.92), (sy * 0.55, 2.12), (sy * 0.63, 2.08)], 0.0, 1.12, LIME, 0.010)
    for sx in (-1, 1):
        b.prism([(sx * 0.65, 1.92), (sx * 0.55, 1.92), (sx * 0.55, 2.12), (sx * 0.63, 2.08)], 0.0, 1.12, LIME, 0.010)
    b.ashlar(0.0, 0.0, 3.95, 1.24, 1.24, 0.07, BRASS, 0.005, uv_role="fine_trim", vary=False)


def build_pier_corbel_capital(b):
    # 1.80 x 1.80 m projecting capital (z=0.00..+1.05 m)
    b.ashlar(0.0, 0.0, 0.05, 1.30, 1.30, 0.10, BRASS, 0.004, uv_role="fine_trim", vary=False)
    b.ashlar(0.0, 0.0, 0.18, 1.40, 1.40, 0.16, LIME, 0.014)
    b.ashlar(0.0, 0.0, 0.50, 1.54, 1.54, 0.48, STONEBLUE, 0.014)
    # 3 Carved modillions on each of the 4 cardinal faces
    for mx in (-0.48, 0.0, 0.48):
        for sy in (-1, 1):
            b.ashlar(mx, sy * 0.78, 0.34, 0.18, 0.18, 0.24, LIME, 0.010, uv_role="fine_trim")
        for sx in (-1, 1):
            b.ashlar(sx * 0.78, mx, 0.34, 0.18, 0.18, 0.24, LIME, 0.010, uv_role="fine_trim")
    b.ashlar(0.0, 0.0, 0.80, 1.72, 1.72, 0.14, LIME, 0.014)
    b.ashlar(0.0, 0.0, 0.96, 1.80, 1.80, 0.18, SLATE, 0.014)


# ---------------------------------------------------------------------------
# 6..8 Modular 3m Wall Panels (Solid, Breached, Blind Lancet — ZERO plants!)
# ---------------------------------------------------------------------------
def build_wall_ashlar_3m(b):
    # 3.00 x 0.64 m, z=0..+3.60 m (double-sided masonry courses)
    b.ashlar(0.0, 0.0, 1.80, 2.94, 0.42, 3.56, SHADE, 0.0)
    # Stepped plinth base (0..0.44 m)
    b.ashlar(0.0, 0.0, 0.14, 2.98, 0.66, 0.28, BASALT, 0.015)
    b.ashlar(0.0, 0.0, 0.33, 2.98, 0.62, 0.10, LIME, 0.014)
    b.ashlar(0.0, 0.0, 0.41, 2.98, 0.64, 0.05, BRASS, 0.004, uv_role="fine_trim", vary=False)
    # 8 Staggered ashlar courses on front (-Y) and rear (+Y) faces
    for rk in range(8):
        zc = 0.44 + (rk + 0.5) * (3.16 / 8.0)
        ch = (3.16 / 8.0) - 0.013
        row_spans = [(-1.49, -0.52), (-0.50, 0.48), (0.50, 1.49)] if rk % 2 == 0 else [(-1.49, -0.92), (-0.90, 0.08), (0.10, 0.94), (0.96, 1.49)]
        for ci, (x0, x1) in enumerate(row_spans):
            col = LIME if (rk + ci) % 4 == 0 else (STONEBLUE if (rk + ci) % 3 == 1 else SLATE)
            b.ashlar(0.5 * (x0 + x1), 0.0, zc, x1 - x0 - 0.012, 0.60 + rng.uniform(-0.02, 0.02), ch, col, 0.013)


def build_wall_ashlar_breached_3m(b):
    # 3.00 x 0.64 m, diagonal fracture stepping down from z=+3.60 (x=-1.50) to z=+1.15 (x=+1.50) + bronze cramp
    b.ashlar(0.0, 0.0, 0.14, 2.98, 0.66, 0.28, BASALT, 0.015)
    b.ashlar(0.0, 0.0, 0.33, 2.98, 0.62, 0.10, LIME, 0.014)
    b.ashlar(0.0, 0.0, 0.41, 2.98, 0.64, 0.05, BRASS, 0.004, uv_role="fine_trim", vary=False)
    for rk in range(8):
        zc = 0.44 + (rk + 0.5) * (3.16 / 8.0)
        ch = (3.16 / 8.0) - 0.013
        x_limit = 1.50 - max(0.0, (zc - 1.15) / 2.45) * 2.45
        row_spans = [(-1.49, -0.52), (-0.50, 0.48), (0.50, 1.49)] if rk % 2 == 0 else [(-1.49, -0.92), (-0.90, 0.08), (0.10, 0.94), (0.96, 1.49)]
        for ci, (x0, x1) in enumerate(row_spans):
            if x0 >= x_limit - 0.10:
                continue
            bx1 = min(x1, x_limit + rng.uniform(-0.12, 0.12))
            if bx1 - x0 < 0.24:
                continue
            col = LIME if (rk + ci) % 4 == 0 else (STONEBLUE if (rk + ci) % 3 == 1 else SLATE)
            b.ashlar(0.5 * (x0 + bx1), 0.0, zc, bx1 - x0 - 0.012, 0.60, ch, col, 0.013)
    # Bent protruding AGED_BRONZE structural cramp bar at diagonal breach
    b.stem((0.18, 0.0, 2.38), (0.58, 0.06, 2.46), 0.024, AGED_BRONZE, n=6, vary=False)
    b.stem((0.58, 0.06, 2.46), (0.76, 0.14, 2.28), 0.018, AGED_BRONZE, taper=0.65, n=6, vary=False)


def build_wall_blind_lancet_3m(b):
    # 3.00 x 0.72 m double-sided blind lancet bay (symmetrical front -Y & rear +Y faces)
    b.ashlar(0.0, 0.0, 0.14, 2.98, 0.74, 0.28, BASALT, 0.015)
    b.ashlar(0.0, 0.0, 0.33, 2.98, 0.70, 0.10, LIME, 0.014)
    b.ashlar(0.0, 0.0, 0.41, 2.98, 0.72, 0.05, BRASS, 0.004, uv_role="fine_trim", vary=False)
    # Central recessed coursed niche backing (y in [-0.14, +0.14]) + flanking jamb piers
    for rk in range(8):
        zc = 0.44 + (rk + 0.5) * (3.16 / 8.0)
        ch = (3.16 / 8.0) - 0.012
        b.ashlar(0.0, 0.0, zc, 1.72, 0.24, ch, SLATE if rk % 2 else STONEBLUE, 0.012)
        for sx in (-1, 1):
            b.ashlar(sx * 1.18, 0.0, zc, 0.62, 0.66, ch, LIME if rk % 3 == 0 else STONEBLUE, 0.013)
    b.ashlar(0.0, 0.0, 3.46, 2.98, 0.66, 0.28, LIME, 0.013)

    # Front (-Y) & Rear (+Y) symmetrical Gothic lancet tracery, colonnettes & wedge archivolts
    for yf in (-0.26, 0.26):
        s_dir = -1.0 if yf < 0 else 1.0
        for sx in (-1, 1):
            b.turn(sx * 0.78, yf, [(0.44, 0.08), (0.56, 0.06), (2.02, 0.058), (2.14, 0.085)], LIME, n=8)
            b.turn(sx * 0.78, yf, [(1.26, 0.070), (1.32, 0.070)], BRASS, n=8, vary=False)
        b.turn(0.0, yf * 0.85, [(0.44, 0.036), (1.96, 0.034)], SLATE, n=6)
        for sx in (-1, 1):
            for side in (-1, 1):
                b.arc(sx * 0.39, yf * 0.88, 1.96, 0.37, side, 1.45, 1.0, LIME, 0.038, 0.08, n_seg=10)
        for side in (-1, 1):
            b.arc(0.0, yf + s_dir * 0.04, 2.12, 0.80, side, 1.50, 1.0, LIME, 0.078, 0.12, n_seg=12)
            b.arc(0.0, yf + s_dir * 0.07, 2.12, 0.72, side, 1.50, 1.0, BRASS, 0.024, 0.045, n_seg=12, vary=False)
            for vj in range(6):
                t0 = vj / 6.0 + 0.012
                t1 = (vj + 1) / 6.0 - 0.012
                p0 = (side * 0.76 * (1.0 - t0 * t0), 2.12 + 1.18 * t0)
                p1 = (side * 0.76 * (1.0 - t1 * t1), 2.12 + 1.18 * t1)
                q0 = (side * 0.92 * (1.0 - t0 * t0), 2.12 + 1.32 * t0)
                q1 = (side * 0.92 * (1.0 - t1 * t1), 2.12 + 1.32 * t1)
                b.prism([p0, p1, q1, q0], yf * 0.92, 0.14, SLATE if vj % 2 == 0 else LIME, 0.008, uv_role="fine_trim")


# ---------------------------------------------------------------------------
# 9..12 Arches, Oculus Quadrant & Flying Buttress
# ---------------------------------------------------------------------------
def build_arch_pointed_3m(b):
    # Open-through pointed Gothic barrel arch: 3.00 m wide, 2.32 m clear inner span, 0.76 m deep, z=0..+2.80 m
    # Springline pillars/imposts at x=+/-1.33 (bottom z=0..0.46) -> arched clear opening (crown z=+2.18) -> spandrels to +2.80
    for sx in (-1, 1):
        b.ashlar(sx * 1.33, 0.0, 0.22, 0.34, 0.78, 0.44, LIME, 0.012)
        b.ashlar(sx * 1.33, 0.0, 0.46, 0.38, 0.82, 0.06, BRASS, 0.004, uv_role="fine_trim", vary=False)
    for side in (-1, 1):
        for vj in range(8):
            t0 = vj / 8.0 + 0.010
            t1 = (vj + 1) / 8.0 - 0.010
            p0 = (side * 1.16 * (1.0 - t0 * t0), 0.48 + 1.72 * t0)
            p1 = (side * 1.16 * (1.0 - t1 * t1), 0.48 + 1.72 * t1)
            q0 = (side * 1.48 * (1.0 - t0 * t0), 0.48 + 2.04 * t0)
            q1 = (side * 1.48 * (1.0 - t1 * t1), 0.48 + 2.04 * t1)
            b.prism([p0, p1, q1, q0], 0.0, 0.74, LIME if vj % 2 else STONEBLUE, 0.010)
            # Squared coursed spandrel triangle up to x = +/-1.49, z = +2.80
            z_top = 2.78
            b.prism([(p0[0], q0[1] - 0.04), (p1[0], q1[1] - 0.04), (side * 1.49, z_top), (side * 1.49, max(0.50, p0[1]))], 0.0, 0.68, STONEBLUE if vj % 2 == 0 else SLATE, 0.0)
        for vf in (-0.38, 0.38):
            b.arc(0.0, vf, 0.48, 1.18, side, 1.72 / 1.18, 1.0, LIME, 0.095, 0.12, n_seg=14)
            b.arc(0.0, vf * 1.05, 0.48, 1.10, side, 1.72 / 1.18, 1.0, BRASS, 0.028, 0.045, n_seg=14, vary=False)
        # Inner transverse soffit rib
        b.arc(0.0, 0.0, 0.48, 1.14, side, 1.72 / 1.18, 1.0, LIME, 0.085, 0.18, n_seg=14)
    b.ashlar(0.0, 0.0, 2.52, 1.12, 0.72, 0.56, LIME, 0.012)


def build_arch_pointed_cantilever_stub(b):
    # Broken cantilevered left half-arch springer (x in [-1.50, -0.05], d=0.76, z=0..+2.25)
    b.ashlar(-1.33, 0.0, 0.22, 0.34, 0.78, 0.44, LIME, 0.012)
    b.ashlar(-1.33, 0.0, 0.46, 0.38, 0.82, 0.06, BRASS, 0.004, uv_role="fine_trim", vary=False)
    for vj in range(5):
        t0 = vj / 8.0 + 0.010
        t1 = (vj + 1) / 8.0 - 0.010
        p0 = (-1.16 * (1.0 - t0 * t0), 0.48 + 1.72 * t0)
        p1 = (-1.16 * (1.0 - t1 * t1), 0.48 + 1.72 * t1)
        q0 = (-1.48 * (1.0 - t0 * t0), 0.48 + 2.04 * t0)
        q1 = (-1.48 * (1.0 - t1 * t1), 0.48 + 2.04 * t1)
        b.prism([p0, p1, q1, q0], 0.0, 0.74, LIME if vj % 2 else STONEBLUE, 0.010)
    b.arc(0.0, -0.38, 0.48, 1.18, -1, 1.72 / 1.18, 0.64, LIME, 0.095, 0.12, n_seg=10)
    b.arc(0.0, 0.38, 0.48, 1.18, -1, 1.72 / 1.18, 0.64, LIME, 0.095, 0.12, n_seg=10)
    # Stepped spandrel blocks on surviving outer haunch
    b.ashlar(-1.26, 0.0, 1.38, 0.46, 0.68, 0.92, STONEBLUE, 0.012)
    b.ashlar(-1.05, 0.0, 2.02, 0.82, 0.68, 0.42, LIME, 0.012)
    # Bent protruding AGED_BRONZE structural tie-rib
    b.stem((-0.62, 0.0, 1.88), (-0.18, 0.05, 2.04), 0.026, AGED_BRONZE, n=6, vary=False)
    b.stem((-0.18, 0.05, 2.04), (0.04, 0.10, 1.88), 0.020, AGED_BRONZE, taper=0.65, n=6, vary=False)


def build_arch_oculus_quarter(b):
    # 90-deg quadrant (theta in [0, pi/2] around (0, 0, 0) in XZ plane, R_in=4.20, R_out=5.45, depth=1.80)
    r_in, r_out = 4.20, 5.45
    n_w = 8
    d_a = (pi * 0.5) / n_w
    gap = 0.008
    for i in range(n_w):
        a0 = i * d_a + gap
        a1 = (i + 1) * d_a - gap
        a_m = 0.5 * (a0 + a1)
        pts_xz = [(r_in * cos(a0), r_in * sin(a0)), (r_out * cos(a0), r_out * sin(a0)), (r_out * cos(a1), r_out * sin(a1)), (r_in * cos(a1), r_in * sin(a1))]
        b.prism(pts_xz, 0.0, 1.80, LIME if i % 2 == 0 else STONEBLUE, bevel=0.015)
        if i % 2 == 0:
            for yf in (-0.92, 0.92):
                b.turn(4.85 * cos(a_m), yf, [(4.85 * sin(a_m) - 0.10, 0.095), (4.85 * sin(a_m) + 0.10, 0.095)], AGED_BRONZE, n=8, uv_role="fine_trim", vary=False)
    # Front & rear concentric LIME outer hood arc + BRASS inner bezel arc
    path_out = [(5.52 * cos(i * pi * 0.5 / 12), 5.52 * sin(i * pi * 0.5 / 12)) for i in range(13)]
    path_in = [(4.34 * cos(i * pi * 0.5 / 12), 4.34 * sin(i * pi * 0.5 / 12)) for i in range(13)]
    for yf in (-0.92, 0.92):
        b.fillet(path_out, yf, 0.22, 0.22, LIME)
        b.fillet(path_in, yf * 1.04, 0.14, 0.14, BRASS, vary=False)


def build_flying_buttress_arm(b):
    # Spans x = 0.00 -> +3.20 m, z = 0.00 -> +3.50 m, depth = 0.48 m
    n_v = 8
    dx, dz = 3.20, 3.50
    for j in range(n_v):
        t0 = j / n_v + 0.010
        t1 = (j + 1) / n_v - 0.010
        x0, x1 = dx * t0, dx * t1
        arch0, arch1 = 0.62 * sin(pi * t0), 0.62 * sin(pi * t1)
        p0 = (x0, dz * t0 + arch0 - 0.34)
        p1 = (x1, dz * t1 + arch1 - 0.34)
        q1 = (x1, dz * t1 + arch1 * 0.52 + 0.14)
        q0 = (x0, dz * t0 + arch0 * 0.52 + 0.14)
        b.prism([p0, p1, q1, q0], 0.0, 0.48, LIME if j % 2 else STONEBLUE, 0.010)
    # Sloped upper LIME weather-coping bar + pierced BRASS circular spandrel ring
    b.prism([(-0.04, 0.10), (3.24, 3.60), (3.24, 3.82), (-0.04, 0.32)], 0.0, 0.54, LIME, 0.010)
    b.ring_xz(2.26, 0.0, 2.02, 0.28, 0.06, BRASS, n=16, vary=False)


# ---------------------------------------------------------------------------
# 13..21 Cornices, Parapet, Roofs, Spire Facets & Medallions/Sconce
# ---------------------------------------------------------------------------
def build_cornice_frieze_3m(b):
    # 3.00 x 1.08 m, z=0..+0.96 m: architrave + dentils + gilded cassette frieze + walkable upper cornice
    b.ashlar(0.0, 0.0, 0.20, 2.98, 1.04, 0.18, LIME, 0.012)
    b.ashlar(0.0, 0.0, 0.52, 2.98, 0.90, 0.46, STONEBLUE, 0.012)
    for k in range(6):
        mx = -1.25 + k * 0.50
        for sy in (-1, 1):
            b.ashlar(mx, sy * 0.48, 0.06, 0.16, 0.14, 0.14, LIME, 0.008, uv_role="fine_trim")
    # Inlaid PATINA + BRASS cassette frieze panels on both -Y and +Y faces
    for sy in (-1, 1):
        b.ashlar(0.0, sy * 0.46, 0.32, 2.98, 0.06, 0.055, BRASS, 0.0, uv_role="fine_trim", vary=False)
        b.ashlar(0.0, sy * 0.46, 0.72, 2.98, 0.06, 0.055, BRASS, 0.0, uv_role="fine_trim", vary=False)
        for cx in (-1.00, 0.00, 1.00):
            b.ashlar(cx, sy * 0.455, 0.52, 0.76, 0.04, 0.28, PATINA, 0.0, uv_role="fine_trim", vary=False)
            b.ashlar(cx, sy * 0.48, 0.52, 0.13, 0.04, 0.13, BRASS, 0.0, uv_role="fine_trim", vary=False)
        for dx in (-0.50, 0.50):
            b.ashlar(dx, sy * 0.46, 0.52, 0.08, 0.06, 0.34, AGED_BRONZE, 0.0, uv_role="fine_trim", vary=False)
    b.ashlar(0.0, 0.0, 0.855, 2.98, 1.08, 0.21, LIME, 0.014)


def build_parapet_balustrade_3m(b):
    # 3.00 x 0.38 m, z=0..+0.94 m
    for rk in range(2):
        zc = 0.19 + rk * 0.36
        for k in range(3):
            bx = -1.00 + k * 1.00
            b.ashlar(bx, 0.0, zc, 0.985, 0.32, 0.346, SLATE if (rk + k) % 2 else STONEBLUE, 0.013)
    b.ashlar(0.0, 0.0, 0.76, 2.98, 0.34, 0.05, BRASS, 0.004, uv_role="fine_trim", vary=False)
    b.ashlar(0.0, 0.0, 0.86, 2.98, 0.38, 0.16, LIME, 0.014)


def build_roof_gable_3m(b):
    # 3.00 m wide x 1.16 m deep, z=0..+2.10 m: coursed triangular tympanum + pitched ROOF slate eaves + finial
    for rk, (zw, ww, ch) in enumerate([(0.32, 2.74, 0.62), (0.86, 1.88, 0.48), (1.32, 1.06, 0.44)]):
        b.ashlar(0.0, 0.0, zw, ww, 0.96, ch, STONEBLUE if rk % 2 == 0 else LIME, 0.012)
    b.prism([(-1.26, 0.04), (1.26, 0.04), (0.0, 1.80)], 0.0, 0.88, SHADE, 0.0)
    # Pitched ROOF slate eaves & LIME coping strips
    for side in (-1, 1):
        b.prism([(side * 1.50, 0.0), (0.0, 1.96), (0.0, 2.12), (side * 1.50, 0.18)], 0.0, 1.16, ROOF, 0.012)
        b.prism([(side * 1.50, 0.16), (0.0, 2.10), (0.0, 2.22), (side * 1.50, 0.28)], 0.0, 1.04, LIME, 0.010)
    b.turn(0.0, 0.0, [(2.16, 0.09), (2.48, 0.025)], BRASS, n=6, vary=False)


def build_spire_pinnacle_cone(b):
    # 0.98 x 0.98 m base, z=0..+3.85 m: gableted square plinth + 8-sided ROOF cone + BRASS finial
    b.ashlar(0.0, 0.0, 0.42, 0.92, 0.92, 0.84, LIME, 0.012)
    for sy in (-1, 1):
        b.prism([(-0.42, 0.84), (0.42, 0.84), (0.0, 1.38)], sy * 0.40, 0.14, LIME, 0.008)
    for sx in (-1, 1):
        b.prism_yz([(-0.42, 0.84), (0.42, 0.84), (0.0, 1.38)], sx * 0.40, 0.14, LIME, 0.008)
    b.ashlar(0.0, 0.0, 0.86, 0.96, 0.96, 0.06, BRASS, 0.004, uv_role="fine_trim", vary=False)
    b.turn(0.0, 0.0, [(0.89, 0.56), (1.18, 0.48), (3.30, 0.03)], ROOF, n=8)
    b.stem((0.0, 0.0, 3.25), (0.0, 0.0, 3.85), 0.042, BRASS, taper=0.25, n=6, vary=False)


def _build_spire_facet_common(b, top_h, is_broken):
    # 45-deg octagonal spire wall facet around spire axis (0, 0, 0) centered on -Y_blender
    a0, a1 = -pi / 8.0 + 0.004, pi / 8.0 - 0.004
    r_base = 2.85
    spire_h = 15.60

    def _r_at(zv):
        return max(0.32, r_base * (1.0 - zv / spire_h))

    course_h = 0.64
    z_cur = 0.0
    rk = 0
    while z_cur < top_h - 0.18:
        z_next = min(top_h, z_cur + course_h - 0.014)
        rem = top_h - z_cur
        splits = [(0.0, 1.0)]
        if is_broken and rem < 1.35:
            splits = [(0.0, 0.52)] if rem >= 0.68 else [(0.08, 0.44)]
        elif (not is_broken) and rem < 1.35:
            splits = [(0.22, 0.88)] if rem < 0.72 else [(0.10, 0.92)]
        ro0, ro1 = _r_at(z_cur), _r_at(z_next)
        ri0, ri1 = max(0.08, ro0 - 0.36), max(0.08, ro1 - 0.36)
        col = ROOF if rk % 3 != 1 else (STONEBLUE if rk % 2 == 0 else SLATE)
        for f0, f1 in splits:
            ta = a0 + (a1 - a0) * f0
            tb = a0 + (a1 - a0) * f1
            ring_b = [(ro0 * sin(ta), -ro0 * cos(ta), z_cur), (ro0 * sin(tb), -ro0 * cos(tb), z_cur), (ri0 * sin(tb), -ri0 * cos(tb), z_cur), (ri0 * sin(ta), -ri0 * cos(ta), z_cur)]
            ring_t = [(ro1 * sin(ta), -ro1 * cos(ta), z_next), (ro1 * sin(tb), -ro1 * cos(tb), z_next), (ri1 * sin(tb), -ri1 * cos(tb), z_next), (ri1 * sin(ta), -ri1 * cos(ta), z_next)]
            b.sweep([ring_b, ring_t], col, bevel=0.008)
        z_cur += course_h
        rk += 1

    # Right-edge LIME corner arris rib (theta = +pi/8)
    phi = pi / 8.0
    rib_top = top_h - 0.20
    n_seg = max(2, int(rib_top / 1.6))
    for si in range(n_seg):
        za = si * rib_top / n_seg
        zb = (si + 1) * rib_top / n_seg
        ra, rb = _r_at(za) + 0.04, _r_at(zb) + 0.04
        b.stem((ra * sin(phi), -ra * cos(phi), za), (rb * sin(phi), -rb * cos(phi), zb), 0.115, LIME, taper=0.90, n=6)

    if is_broken:
        # Internal LIME stiffening rib segment at z=+3.20 + bent protruding AGED_BRONZE tie-rod
        rr_o = _r_at(3.20) - 0.12
        rr_i = max(0.18, rr_o - 0.28)
        b.sweep(
            [[(rr_o * sin(a0), -rr_o * cos(a0), 3.06), (rr_o * sin(a1), -rr_o * cos(a1), 3.06), (rr_i * sin(a1), -rr_i * cos(a1), 3.06), (rr_i * sin(a0), -rr_i * cos(a0), 3.06)],
             [(rr_o * sin(a0), -rr_o * cos(a0), 3.34), (rr_o * sin(a1), -rr_o * cos(a1), 3.34), (rr_i * sin(a1), -rr_i * cos(a1), 3.34), (rr_i * sin(a0), -rr_i * cos(a0), 3.34)]],
            LIME,
            bevel=0.008,
        )
        rb = _r_at(5.25) - 0.15
        p0 = (rb * sin(0.05), -rb * cos(0.05), 5.25)
        p1 = (rb * sin(0.18), -(rb + 0.45) * cos(0.18), 5.52)
        p2 = (rb * sin(0.28), -(rb + 0.65) * cos(0.28), 5.32)
        b.stem(p0, p1, 0.034, AGED_BRONZE, n=6, vary=False)
        b.stem(p1, p2, 0.026, AGED_BRONZE, taper=0.65, n=6, vary=False)


def build_spire_facet_tall(b):
    _build_spire_facet_common(b, top_h=13.20, is_broken=False)


def build_spire_facet_broken(b):
    _build_spire_facet_common(b, top_h=5.60, is_broken=True)


def build_tracery_quatrefoil_medallion(b):
    # Open-pierced 1.08 m dia x 0.18 m medallion centered at (0, 0, 0.54)
    zc = 0.54
    b.ring_xz(0.0, 0.0, zc, 0.49, 0.10, LIME, n=22)
    b.ring_xz(0.0, -0.02, zc, 0.41, 0.05, BRASS, n=22, vary=False)
    b.ring_xz(0.0, 0.02, zc, 0.41, 0.05, BRASS, n=22, vary=False)
    for k in range(4):
        a = k * pi * 0.5
        b.ring_xz(0.21 * cos(a), 0.0, zc + 0.21 * sin(a), 0.15, 0.036, BRASS, n=14, vary=False)


def build_relief_astrolabe_seal(b):
    # Carved 0.96 m dia x 0.14 m gilded-bronze medallion centered at (0, 0, 0.48)
    zc = 0.48
    rad = 0.46
    b.ring_xz(0.0, 0.0, zc, rad * 1.04, rad * 0.13, LIME, n=20)
    b.ring_xz(0.0, -0.022, zc, rad * 0.90, rad * 0.11, BRASS, n=20, vary=False)
    disc_pts = [(rad * 0.86 * cos(i * tau / 16), zc + rad * 0.86 * sin(i * tau / 16)) for i in range(16)]
    b.prism(disc_pts, 0.012, 0.045, PATINA, uv_role="fine_trim", vary=False)
    for sp in range(8):
        th = sp * tau / 8.0
        b.stem((rad * 0.18 * cos(th), -0.026, zc + rad * 0.18 * sin(th)), (rad * 0.88 * cos(th), -0.026, zc + rad * 0.88 * sin(th)), rad * 0.032, BRASS, n=5, vary=False)
        b.stem((rad * 0.90 * cos(th), -0.048, zc + rad * 0.90 * sin(th)), (rad * 0.90 * cos(th), -0.005, zc + rad * 0.90 * sin(th)), rad * 0.055, AGED_BRONZE, n=6, vary=False)
    b.ring_xz(0.0, -0.030, zc, rad * 0.48, rad * 0.075, BRASS, n=16, vary=False)
    hub_pts = [(rad * 0.20 * cos(i * tau / 10), zc + rad * 0.20 * sin(i * tau / 10)) for i in range(10)]
    b.prism(hub_pts, -0.042, 0.055, AGED_BRONZE, 0.005, uv_role="fine_trim", vary=False)


def build_sconce_corbel_bracket(b):
    # Backplate sits at y=0.00 (wall surface), projects toward -Y to yc=-0.36, shelf top z=+0.65 -> LanternMount @ (0, 0.65, 0.36) in Godot!
    yc = -0.36
    z_table = 0.65
    b.turn(0.0, yc, [(z_table - 0.12, 0.26), (z_table - 0.05, 0.33), (z_table, 0.33)], LIME, n=8)
    b.turn(0.0, yc, [(z_table - 0.08, 0.338), (z_table - 0.05, 0.338)], BRASS, n=8, vary=False)
    for dy_s, dz_s, cd_s, cw_s, ch_s, col_s in [
        (0.18, -0.19, 0.40, 0.40, 0.14, SLATE),
        (0.28, -0.34, 0.32, 0.32, 0.16, LIME),
        (0.36, -0.50, 0.22, 0.26, 0.16, SLATE),
    ]:
        b.ashlar(0.0, yc + dy_s, z_table + dz_s, cw_s, cd_s, ch_s, col_s, 0.010, uv_role="fine_trim")
    strut_pts = [(0.02 - 0.40 * (i / 8.0), z_table - 0.60 + 0.50 * (i / 8.0) ** 0.75 + 0.04 * sin(pi * i / 8.0)) for i in range(9)]
    b.fillet_yz(strut_pts, 0.0, 0.032, 0.036, AGED_BRONZE, vary=False)
    # Upper bronze stay arm locking lantern spire tip at z = z_table + 1.722 = +2.372
    z_tip = z_table + 1.722
    z_boom = z_tip + 0.08
    b.ashlar(0.0, -0.02, z_tip - 0.15, 0.26, 0.055, 0.60, LEAD, 0.006, uv_role="fine_trim", vary=False)
    b.stem((0.0, 0.0, z_boom), (0.0, yc - 0.06, z_boom), 0.026, AGED_BRONZE, n=8, vary=False)
    brace_pts = [(-0.02 - 0.30 * (i / 8.0), z_boom - 0.48 + 0.46 * (i / 8.0) ** 0.75 + 0.035 * sin(pi * i / 8.0)) for i in range(9)]
    b.fillet_yz(brace_pts, 0.0, 0.028, 0.032, BRASS, vary=False)
    b.turn(0.0, yc, [(z_tip - 0.016, 0.058), (z_tip + 0.016, 0.058)], BRASS, n=10, vary=False)
    b.stem((0.0, yc, z_tip + 0.016), (0.0, yc, z_boom), 0.018, BRASS, n=8, vary=False)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    specs = [
        ("masonry_ashlar_block", build_masonry_ashlar_block),
        ("masonry_fallen_voussoir", build_masonry_fallen_voussoir),
        ("pier_plinth_base", build_pier_plinth_base),
        ("column_buttress_shaft_4m", build_column_buttress_shaft_4m),
        ("pier_corbel_capital", build_pier_corbel_capital),
        ("wall_ashlar_3m", build_wall_ashlar_3m),
        ("wall_ashlar_breached_3m", build_wall_ashlar_breached_3m),
        ("wall_blind_lancet_3m", build_wall_blind_lancet_3m),
        ("arch_pointed_3m", build_arch_pointed_3m),
        ("arch_pointed_cantilever_stub", build_arch_pointed_cantilever_stub),
        ("arch_oculus_quarter", build_arch_oculus_quarter),
        ("flying_buttress_arm", build_flying_buttress_arm),
        ("cornice_frieze_3m", build_cornice_frieze_3m),
        ("parapet_balustrade_3m", build_parapet_balustrade_3m),
        ("roof_gable_3m", build_roof_gable_3m),
        ("spire_pinnacle_cone", build_spire_pinnacle_cone),
        ("spire_facet_tall", build_spire_facet_tall),
        ("spire_facet_broken", build_spire_facet_broken),
        ("tracery_quatrefoil_medallion", build_tracery_quatrefoil_medallion),
        ("relief_astrolabe_seal", build_relief_astrolabe_seal),
        ("sconce_corbel_bracket", build_sconce_corbel_bracket),
    ]
    for name, fn in specs:
        if wanted and name not in wanted:
            continue
        rng.seed(name)
        sc = ShoreSculpture()
        fn(sc)
        sc.export(name, atlas="flagstone", out_dir=OUT_MASONRY)
