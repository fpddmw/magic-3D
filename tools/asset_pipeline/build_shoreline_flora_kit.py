"""Dual-mode Botanical Pipeline:
  1) System Python (`--atlas`): generates painterly 1024x1024 RGBA gouache botanical atlas
     (foliage_atlas_albedo.png + foliage_atlas_normal.png) with 16-pass RGB dilation.
  2) Blender 4.5 (default): builds & exports 7 pure single-species kit_flora L1 .glb + .tscn parts
     with separate Bark (3D manifold) and Foliage (curved 2x3 leaf cards + dome custom normals).

Exports into game/art_kit/architecture/shoreline/kit_flora/:
  1. tree_ancient_oak_a        (~7.4 m tall gnarled 5-strand broadleaf/olive tree)
  2. tree_windbent_coastal_b   (~5.1 m tall leaning wind-sheared coastal tree + silver jin)
  3. root_strangler_drape_a    (~2.2 m wide x 3.6 m drop braided over-wall root network, pure Bark)
  4. ivy_curtain_drape_a       (~2.4 m wide x 2.3 m drop hanging Gothic ivy curtain)
  5. flora_reed_clump          (~1.15 m wide x 1.72 m tall marsh-reed clump)
  6. flora_sedge_tuft          (~0.92 m wide x 0.78 m tall coastal sedge rosette)
  7. flora_crevice_fern        (~0.86 m wide x 0.52 m tall woodland fern rosette)
"""
from math import atan2, cos, pi, radians, sin, sqrt, tau
from pathlib import Path
from random import Random
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT_SHORELINE = ROOT / "game/art_kit/architecture/shoreline"
OUT_MAT = OUT_SHORELINE / "materials"
OUT_FLORA = OUT_SHORELINE / "kit_flora"


# ===========================================================================
# PART A: 2048 -> 1024 Painterly Gouache Botanical Atlas Generator (NumPy + PIL)
# ===========================================================================
def generate_botanical_atlas():
    import numpy as np
    from PIL import Image

    SZ = 2048
    albedo = np.zeros((SZ, SZ, 4), dtype=np.float32)  # straight RGBA in [0..1]
    height = np.zeros((SZ, SZ), dtype=np.float32)     # sculptural height in [0..1]
    prng = Random(202612)

    def _paint_patch(x0, y0, x1, y1, local_fn):
        ix0 = max(0, int(np.floor(x0)))
        iy0 = max(0, int(np.floor(y0)))
        ix1 = min(SZ, int(np.ceil(x1)))
        iy1 = min(SZ, int(np.ceil(y1)))
        if ix1 <= ix0 or iy1 <= iy0:
            return
        xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
        ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
        gx, gy = np.meshgrid(xs, ys)
        out = local_fn(gx, gy)
        if out is None:
            return
        cov, col, h_loc, occ_halo = out
        sub = albedo[iy0:iy1, ix0:ix1]
        sub_h = height[iy0:iy1, ix0:ix1]

        # Painterly overlap ambient occlusion halo on underlying leaves
        if occ_halo is not None:
            darken = 1.0 - occ_halo * 0.28 * np.clip(sub[..., 3], 0.0, 1.0)
            sub[..., :3] *= darken[..., None]

        src_a = np.clip(cov, 0.0, 1.0)
        dst_a = sub[..., 3]
        out_a = src_a + dst_a * (1.0 - src_a)
        safe = np.maximum(out_a, 1e-6)
        for c in range(3):
            sub[..., c] = (col[..., c] * src_a + sub[..., c] * dst_a * (1.0 - src_a)) / safe
        sub[..., 3] = out_a
        sub_h[...] = np.where(src_a > 0.35, h_loc, sub_h)

    def draw_twig(p0, p1, r0, r1, bend, col_base, col_tip, h_base=0.58):
        p0v = np.array(p0, dtype=np.float32) * SZ
        p1v = np.array(p1, dtype=np.float32) * SZ
        d = p1v - p0v
        L = float(np.linalg.norm(d))
        if L < 2.0:
            return
        ux, uy = d[0] / L, d[1] / L
        nx, ny = -uy, ux
        pad = max(r0, r1) * SZ + abs(bend) * SZ + 8.0
        bx0, by0 = min(p0v[0], p1v[0]) - pad, min(p0v[1], p1v[1]) - pad
        bx1, by1 = max(p0v[0], p1v[0]) + pad, max(p0v[1], p1v[1]) + pad

        def fn(gx, gy):
            dx = gx - p0v[0]
            dy = gy - p0v[1]
            t = np.clip((dx * ux + dy * uy) / L, 0.0, 1.0)
            # Distance perpendicular to curved spline
            arc = bend * SZ * np.sin(pi * t)
            cx = p0v[0] + ux * (t * L) + nx * arc
            cy = p0v[1] + uy * (t * L) + ny * arc
            dist = np.hypot(gx - cx, gy - cy)
            rad = (r0 * (1.0 - t) + r1 * t) * SZ
            cov = np.clip((rad + 1.1 - dist) / 1.8, 0.0, 1.0)
            if not np.any(cov > 0.01):
                return None
            # Cylindrical bark shading across twig width
            cross = ((gx - cx) * nx + (gy - cy) * ny) / np.maximum(rad, 1e-4)
            cyl = np.sqrt(np.clip(1.0 - cross * cross, 0.0, 1.0))
            grain = 0.90 + 0.14 * np.sin(t * 22.0 + cross * 3.0)
            col = np.empty((*gx.shape, 3), dtype=np.float32)
            for c in range(3):
                base_c = col_base[c] * (1.0 - t) + col_tip[c] * t
                col[..., c] = np.clip(base_c * (0.72 + 0.42 * cyl) * grain, 0.0, 1.0)
            h_loc = h_base + 0.24 * cyl
            return cov, col, h_loc, None

        _paint_patch(bx0, by0, bx1, by1, fn)

    def draw_blade(base_uv, tip_uv, width_u, bow, c_base, c_tip, vein_col, shape="lanceolate", h_ofs=0.45):
        bp = np.array(base_uv, dtype=np.float32) * SZ
        tp = np.array(tip_uv, dtype=np.float32) * SZ
        d = tp - bp
        L = float(np.linalg.norm(d))
        if L < 4.0:
            return
        ux, uy = d[0] / L, d[1] / L
        nx, ny = -uy, ux
        wpx = width_u * SZ
        pad = wpx * 1.45 + abs(bow) * SZ + 14.0
        bx0, by0 = min(bp[0], tp[0]) - pad, min(bp[1], tp[1]) - pad
        bx1, by1 = max(bp[0], tp[0]) + pad, max(bp[1], tp[1]) + pad
        ph1 = prng.uniform(0.0, tau)
        ph2 = prng.uniform(0.0, tau)

        def fn(gx, gy):
            dx = gx - bp[0]
            dy = gy - bp[1]
            s_raw = (dx * ux + dy * uy) / L
            s = np.clip(s_raw, 0.0, 1.0)
            arc = bow * SZ * np.sin(pi * s)
            v = (dx * nx + dy * ny - arc)
            if shape == "lanceolate":
                w = wpx * np.power(np.clip(np.sin(pi * np.power(s, 0.76)), 0.0, 1.0), 0.70) * (1.0 - 0.14 * s)
                serr = 1.0 + 0.045 * np.sin(s * 28.0 + ph1) * np.sin(pi * s)
                w *= serr
            elif shape == "ivy":
                # Classic 3-lobed heart-shaped Gothic ivy silhouette (lobed shoulder near petiole, sharp tip at s=1)
                heart = np.power(np.clip(np.sin(pi * np.power(s, 0.48)), 0.0, 1.0), 0.55)
                side_lobe = 0.46 * np.exp(-((s - 0.28) / 0.13) ** 2)
                s_tail = np.maximum(0.0, (s - 0.58) / 0.42)
                tip_taper = np.maximum(0.03, 1.0 - 0.88 * np.power(s_tail, 1.25))
                w = wpx * (heart * 0.72 + side_lobe) * tip_taper
            elif shape == "blade":
                # Narrow gracefully arched tapering sedge / reed blade reaching a crisp needle tip
                tip = np.power(np.maximum(0.0, 1.0 - s), 0.72)
                base_swell = np.power(np.clip(s * 7.0, 0.05, 1.0), 0.28)
                w = wpx * tip * base_swell
            else:
                # Pinnate fern pinna with scalloped sub-lobes & slender tip
                tip = np.power(np.maximum(0.0, 1.0 - s * 0.96), 0.65)
                w = wpx * np.power(np.clip(np.sin(pi * np.power(s, 0.68)), 0.0, 1.0), 0.58) * tip
                w *= (1.0 + 0.08 * np.sin(s * 26.0))

            in_len = np.where((s_raw >= -0.005) & (s_raw <= 1.005), 1.0, 0.0)
            dist_edge = np.abs(v) - w
            cov = np.clip((1.1 - dist_edge) / 1.9, 0.0, 1.0) * in_len
            if not np.any(cov > 0.01):
                return None

            vn = np.clip(v / np.maximum(w, 1.0), -1.0, 1.0)
            # Painterly impasto brushstroke variation
            brush = (
                0.085 * np.sin(s * 14.0 + vn * 5.2 + ph1)
                + 0.055 * np.cos(s * 31.0 - vn * 9.5 + ph2)
                + 0.035 * np.sin(gx * 0.09 + gy * 0.07 + ph1)
            )
            # Midrib + lateral veins
            midrib = np.exp(-((np.abs(v) / max(wpx * 0.075, 1.2)) ** 2)) * (1.0 - 0.75 * s)
            if shape == "ivy":
                # Palmate 3-vein system + central midrib
                v_l = np.abs(vn - 0.56 * np.clip((s - 0.14) * 1.4, 0.0, 1.0))
                v_r = np.abs(vn + 0.56 * np.clip((s - 0.14) * 1.4, 0.0, 1.0))
                lat_vein = (np.exp(-(v_l * 7.5) ** 2) + np.exp(-(v_r * 7.5) ** 2)) * np.sin(pi * s)
            else:
                lat_phase = np.sin((s * 9.5 - np.abs(vn) * 1.8) * pi)
                lat_vein = np.power(np.clip(lat_phase, 0.0, 1.0), 10.0) * 0.45 * (1.0 - np.abs(vn))
            vein_w = np.clip(midrib * 0.72 + lat_vein * 0.48, 0.0, 0.85)

            # Directional sunlight across leaf surface (top-left lit cushion)
            cup = np.sqrt(np.clip(1.0 - vn * vn * 0.75, 0.0, 1.0))
            shade = 0.84 + 0.24 * cup + 0.09 * vn * (-ny) + brush
            col = np.empty((*gx.shape, 3), dtype=np.float32)
            for c in range(3):
                grad = c_base[c] * (1.0 - s) + c_tip[c] * s
                val = grad * shade
                val = val * (1.0 - vein_w * 0.42) + vein_col[c] * (vein_w * 0.42)
                col[..., c] = np.clip(val, 0.0, 1.0)

            h_loc = h_ofs + 0.28 * cup * np.sin(pi * np.clip(s, 0.0, 1.0)) - 0.09 * midrib - 0.03 * lat_vein
            occ_halo = np.clip(1.0 - np.maximum(dist_edge, 0.0) / 5.5, 0.0, 1.0) * in_len
            return cov, col, np.clip(h_loc, 0.0, 1.0), occ_halo

        _paint_patch(bx0, by0, bx1, by1, fn)

    # -----------------------------------------------------------------------
    # QUADRANT 0 [0.00..0.50, 0.00..0.50]: Oak / Coastal Olive Bough Spray
    # Root anchor at (0.250, 0.468), spreading up to v ~ 0.055 with airy holes
    # -----------------------------------------------------------------------
    bark_dark = (0.16, 0.13, 0.11)
    bark_lit = (0.29, 0.24, 0.19)
    q0_twigs = [
        ((0.250, 0.470), (0.242, 0.352), 0.0085, 0.0055, 0.008),
        ((0.242, 0.352), (0.142, 0.245), 0.0055, 0.0032, -0.015),
        ((0.242, 0.352), (0.356, 0.238), 0.0055, 0.0032, 0.014),
        ((0.242, 0.352), (0.232, 0.155), 0.0048, 0.0026, -0.008),
        ((0.142, 0.245), (0.072, 0.168), 0.0032, 0.0018, -0.009),
        ((0.142, 0.245), (0.152, 0.112), 0.0032, 0.0018, 0.006),
        ((0.142, 0.245), (0.085, 0.318), 0.0030, 0.0016, 0.008),
        ((0.356, 0.238), (0.428, 0.162), 0.0032, 0.0018, 0.009),
        ((0.356, 0.238), (0.334, 0.106), 0.0032, 0.0018, -0.007),
        ((0.356, 0.238), (0.415, 0.318), 0.0030, 0.0016, -0.008),
        ((0.232, 0.155), (0.268, 0.088), 0.0026, 0.0015, 0.005),
    ]
    for p0, p1, r0, r1, bnd in q0_twigs:
        draw_twig(p0, p1, r0, r1, bnd, bark_dark, bark_lit, h_base=0.42)

    q0_palettes = [
        ((0.082, 0.140, 0.104), (0.132, 0.212, 0.138), (0.21, 0.29, 0.18)),  # deep cool under-leaf
        ((0.122, 0.198, 0.132), (0.202, 0.294, 0.168), (0.31, 0.39, 0.23)),  # sage midtone
        ((0.178, 0.258, 0.154), (0.298, 0.388, 0.205), (0.43, 0.49, 0.27)),  # warm olive highlight
        ((0.228, 0.202, 0.128), (0.335, 0.284, 0.158), (0.45, 0.38, 0.22)),  # aged bronze-olive
    ]
    # 72 crisp oak/olive leaves clustered along 9 twig ends with real airy sky windows
    twig_nodes = [
        (0.075, 0.168, 8), (0.150, 0.114, 8), (0.090, 0.312, 7),
        (0.232, 0.155, 8), (0.270, 0.092, 8),
        (0.334, 0.108, 8), (0.425, 0.164, 8), (0.410, 0.312, 7),
        (0.188, 0.242, 5), (0.305, 0.235, 5),
    ]
    for cx, cy, count in twig_nodes:
        for k in range(count):
            ang = (k / float(count)) * tau + prng.uniform(-0.32, 0.32)
            rad = prng.uniform(0.004, 0.026)
            bx = max(0.048, min(0.452, cx + rad * 0.55 * cos(ang)))
            by = max(0.048, min(0.412, cy + rad * 0.55 * sin(ang)))
            llen = prng.uniform(0.044, 0.068)
            tx = max(0.028, min(0.472, bx + llen * cos(ang)))
            ty = max(0.028, min(0.435, by + llen * sin(ang)))
            depth_t = max(0.0, min(1.0, (0.35 - ty) / 0.30))
            if prng.random() < 0.13:
                pal = q0_palettes[3]
            elif depth_t < 0.35:
                pal = q0_palettes[0]
            elif depth_t < 0.72:
                pal = q0_palettes[1]
            else:
                pal = q0_palettes[2]
            draw_blade(
                (bx, by), (tx, ty), prng.uniform(0.015, 0.023),
                prng.uniform(-0.007, 0.007), pal[0], pal[1], pal[2],
                shape="lanceolate", h_ofs=0.35 + 0.25 * depth_t,
            )

    # -----------------------------------------------------------------------
    # QUADRANT 1 [0.50..1.00, 0.00..0.50]: Cascading Gothic 3-Lobed Ivy Spray
    # Root anchor at top (0.750, 0.035), hanging sinuous tendrils down to v ~ 0.468
    # -----------------------------------------------------------------------
    ivy_stems = [
        ((0.750, 0.035), (0.736, 0.255), 0.0065, 0.0035, -0.016),
        ((0.736, 0.255), (0.764, 0.462), 0.0035, 0.0018, 0.018),
        ((0.746, 0.070), (0.618, 0.280), 0.0050, 0.0025, -0.018),
        ((0.618, 0.280), (0.588, 0.448), 0.0025, 0.0016, 0.014),
        ((0.748, 0.080), (0.875, 0.278), 0.0050, 0.0025, 0.016),
        ((0.875, 0.278), (0.905, 0.442), 0.0025, 0.0016, -0.012),
        ((0.665, 0.195), (0.685, 0.382), 0.0028, 0.0015, -0.010),
        ((0.822, 0.185), (0.818, 0.375), 0.0028, 0.0015, 0.010),
    ]
    for p0, p1, r0, r1, bnd in ivy_stems:
        draw_twig(p0, p1, r0, r1, bnd, (0.14, 0.13, 0.10), (0.24, 0.21, 0.16), h_base=0.40)

    ivy_pals = [
        ((0.088, 0.168, 0.125), (0.135, 0.235, 0.165), (0.30, 0.40, 0.29)),
        ((0.122, 0.212, 0.145), (0.195, 0.295, 0.190), (0.38, 0.48, 0.34)),
        ((0.192, 0.245, 0.150), (0.285, 0.335, 0.195), (0.45, 0.49, 0.31)),
    ]
    for p0, p1, _, _, bnd in ivy_stems:
        n_l = 5
        for k in range(n_l):
            t = (k + 0.4) / n_l
            sx = p0[0] + (p1[0] - p0[0]) * t + prng.uniform(-0.014, 0.014)
            sy = p0[1] + (p1[1] - p0[1]) * t
            side = -1.0 if (k % 2 == 0) else 1.0
            ang = pi * 0.5 + side * prng.uniform(0.30, 1.02)
            scale = 1.0 - 0.38 * (sy / 0.46)
            llen = prng.uniform(0.048, 0.072) * scale
            tx = max(0.530, min(0.970, sx + llen * cos(ang)))
            ty = max(0.036, min(0.470, sy + llen * sin(ang)))
            pal = ivy_pals[0 if k % 3 == 0 else (1 if k % 3 == 1 else 2)]
            draw_blade(
                (sx, sy), (tx, ty), prng.uniform(0.028, 0.042) * scale,
                prng.uniform(-0.007, 0.007), pal[0], pal[1], pal[2],
                shape="ivy", h_ofs=0.35 + 0.28 * (1.0 - sy),
            )

    # -----------------------------------------------------------------------
    # QUADRANT 2a [0.02..0.24, 0.52..0.98]: Airy Marsh Reed Panicle Plume
    # -----------------------------------------------------------------------
    draw_twig((0.128, 0.962), (0.138, 0.558), 0.0042, 0.0016, -0.016, (0.28, 0.26, 0.17), (0.46, 0.41, 0.26), h_base=0.45)
    draw_blade((0.130, 0.915), (0.052, 0.735), 0.011, -0.016, (0.18, 0.24, 0.14), (0.38, 0.36, 0.20), (0.48, 0.45, 0.28), shape="blade", h_ofs=0.38)
    draw_blade((0.132, 0.880), (0.214, 0.708), 0.010, 0.015, (0.20, 0.25, 0.15), (0.42, 0.38, 0.22), (0.50, 0.46, 0.29), shape="blade", h_ofs=0.40)
    # Airy arching silky panicle plumes flaring outward gracefully
    for k in range(66):
        t = k / 65.0
        sy = 0.770 - t * 0.205
        sx = 0.132 - 0.015 * sin(pi * (0.962 - sy) / 0.404)
        side = -1.0 if (k % 2 == 0) else 1.0
        fan_ang = -pi * 0.5 + side * prng.uniform(0.22, 0.92) * (1.0 - 0.42 * t)
        slen = prng.uniform(0.048, 0.095) * (1.0 - 0.36 * t)
        tx = max(0.026, min(0.236, sx + slen * cos(fan_ang)))
        ty = max(0.530, min(0.815, sy + slen * sin(fan_ang) + 0.014 * (slen / 0.09)))
        draw_blade(
            (sx, sy), (tx, ty), prng.uniform(0.0032, 0.0056),
            side * 0.012, (0.34, 0.29, 0.20), (0.68, 0.62, 0.47), (0.78, 0.72, 0.55),
            shape="blade", h_ofs=0.42 + 0.18 * t,
        )

    # -----------------------------------------------------------------------
    # QUADRANT 2b [0.26..0.48, 0.52..0.98]: Twilight Moss-Olive Meadow Grass (42 slender stalks)
    # -----------------------------------------------------------------------
    import random as _rng_q2b, math as _math_q2b
    r_q2b = _rng_q2b.Random(202607)
    for idx in range(42):
        u_frac = idx / 41.0
        base_x = 0.370 + (u_frac - 0.5) * 0.056 + r_q2b.uniform(-0.004, 0.004)
        base_y = 0.964 + r_q2b.uniform(-0.006, 0.004)
        fan_angle = (u_frac - 0.5) * 1.15 + r_q2b.uniform(-0.09, 0.09)
        stalk_len = 0.25 + 0.16 * _math_q2b.cos((u_frac - 0.5) * 2.1) + r_q2b.uniform(-0.03, 0.03)
        tip_x = max(0.268, min(0.472, base_x + _math_q2b.sin(fan_angle) * stalk_len * 0.56))
        tip_y = max(0.534, base_y - _math_q2b.cos(fan_angle * 0.78) * stalk_len)
        wd = r_q2b.uniform(0.0036, 0.0064)
        bw = (tip_x - base_x) * r_q2b.uniform(0.32, 0.65)
        b = 0.85 + 0.28 * r_q2b.random()
        c_base = (0.10 * b, 0.19 * b, 0.13 * b)
        c_mid = (0.28 * b, 0.35 * b, 0.19 * b)
        c_tip = (min(0.52, 0.44 * b), min(0.56, 0.48 * b), min(0.32, 0.26 * b))
        draw_blade((base_x, base_y), (tip_x, tip_y), wd, bw, c_base, c_mid, c_tip, shape="blade", h_ofs=0.45)

    # -----------------------------------------------------------------------
    # QUADRANT 3 [0.50..1.00, 0.50..1.00]: Airy Pinnate Woodland Fern Frond
    # -----------------------------------------------------------------------
    draw_twig((0.750, 0.965), (0.742, 0.538), 0.0055, 0.0016, -0.018, (0.16, 0.20, 0.11), (0.26, 0.33, 0.16), h_base=0.48)
    for k in range(15):
        t = k / 14.0
        ry = 0.922 - t * 0.368
        rx = 0.750 + (0.742 - 0.750) * ((0.965 - ry) / 0.427) - 0.018 * sin(pi * (0.965 - ry) / 0.427)
        env = sin(pi * (0.14 + 0.84 * t)) ** 0.78
        plen = (0.044 + 0.156 * env) * prng.uniform(0.95, 1.05)
        pw = 0.009 + 0.0075 * env  # Narrower pinnae create clean feathery air gaps!
        for side in (-1.0, 1.0):
            ang = -0.34 if side > 0 else (pi + 0.34)
            tx = max(0.526, min(0.974, rx + plen * cos(ang)))
            ty = max(0.526, min(0.955, ry + plen * sin(ang)))
            c_base = (0.11 + 0.04 * t, 0.20 + 0.07 * t, 0.11)
            c_tip = (0.22 + 0.10 * t, 0.34 + 0.09 * t, 0.16)
            draw_blade(
                (rx, ry + (0.008 if side > 0 else 0.0)), (tx, ty), pw,
                side * 0.010, c_base, c_tip, (0.36, 0.46, 0.22),
                shape="pinna", h_ofs=0.38 + 0.22 * t,
            )

    # -----------------------------------------------------------------------
    # Premultiplied Lanczos downsample 2048 -> 1024 + 16-pass RGB dilation
    # -----------------------------------------------------------------------
    rgb_pre = albedo[..., :3] * albedo[..., 3:4]
    a_ch = albedo[..., 3]
    im_r = Image.fromarray(np.clip(rgb_pre[..., 0] * 255.0, 0, 255).astype(np.uint8)).resize((1024, 1024), Image.Resampling.LANCZOS)
    im_g = Image.fromarray(np.clip(rgb_pre[..., 1] * 255.0, 0, 255).astype(np.uint8)).resize((1024, 1024), Image.Resampling.LANCZOS)
    im_b = Image.fromarray(np.clip(rgb_pre[..., 2] * 255.0, 0, 255).astype(np.uint8)).resize((1024, 1024), Image.Resampling.LANCZOS)
    im_a = Image.fromarray(np.clip(a_ch * 255.0, 0, 255).astype(np.uint8)).resize((1024, 1024), Image.Resampling.LANCZOS)

    r_ds = np.asarray(im_r, dtype=np.float32) / 255.0
    g_ds = np.asarray(im_g, dtype=np.float32) / 255.0
    b_ds = np.asarray(im_b, dtype=np.float32) / 255.0
    a_ds = np.asarray(im_a, dtype=np.float32) / 255.0

    rgb_ds = np.stack([r_ds, g_ds, b_ds], axis=-1)
    mask = a_ds > 0.015
    rgb_ds[mask] = np.clip(rgb_ds[mask] / a_ds[mask, None], 0.0, 1.0)
    rgb_ds[~mask] = 0.0

    # 16-pass morphological RGB dilation into alpha==0 gutter pixels (zero mip fringes)
    filled = mask.copy()
    for _ in range(16):
        acc = np.zeros_like(rgb_ds)
        cnt = np.zeros((1024, 1024), dtype=np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                sh_rgb = np.roll(np.roll(rgb_ds, dy, axis=0), dx, axis=1)
                sh_m = np.roll(np.roll(filled, dy, axis=0), dx, axis=1)
                # Zero wrap-around edges
                if dy == 1:
                    sh_m[0, :] = False
                elif dy == -1:
                    sh_m[-1, :] = False
                if dx == 1:
                    sh_m[:, 0] = False
                elif dx == -1:
                    sh_m[:, -1] = False
                acc += np.where(sh_m[..., None], sh_rgb, 0.0)
                cnt += sh_m.astype(np.float32)
        upd = (~filled) & (cnt > 0.0)
        if not np.any(upd):
            break
        rgb_ds[upd] = acc[upd] / cnt[upd, None]
        filled |= upd

    out_rgba = np.empty((1024, 1024, 4), dtype=np.uint8)
    out_rgba[..., :3] = np.clip(rgb_ds * 255.0, 0, 255).astype(np.uint8)
    out_rgba[..., 3] = np.clip(a_ds * 255.0, 0, 255).astype(np.uint8)
    OUT_MAT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out_rgba, mode="RGBA").save(OUT_MAT / "foliage_atlas_albedo.png")

    # Tangent-space OpenGL normal map from downsampled height field
    im_h = Image.fromarray(np.clip(height * 255.0, 0, 255).astype(np.uint8)).resize((1024, 1024), Image.Resampling.BILINEAR)
    h1 = np.asarray(im_h, dtype=np.float32) / 255.0
    gx = 0.5 * (np.roll(h1, -1, axis=1) - np.roll(h1, 1, axis=1))
    gy = 0.5 * (np.roll(h1, -1, axis=0) - np.roll(h1, 1, axis=0))
    strength = 4.2
    nx = -gx * strength
    ny = gy * strength
    nz = np.ones_like(h1)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len
    nm = np.empty((1024, 1024, 3), dtype=np.uint8)
    valid_n = a_ds > 0.02
    nm[..., 0] = np.where(valid_n, np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255), 128).astype(np.uint8)
    nm[..., 1] = np.where(valid_n, np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255), 128).astype(np.uint8)
    nm[..., 2] = np.where(valid_n, np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255), 255).astype(np.uint8)
    Image.fromarray(nm, mode="RGB").save(OUT_MAT / "foliage_atlas_normal.png")
    q_cov = [
        float(np.mean(a_ds[:512, :512] > 0.36)),
        float(np.mean(a_ds[:512, 512:] > 0.36)),
        float(np.mean(a_ds[512:, :256] > 0.36)),
        float(np.mean(a_ds[512:, 256:512] > 0.36)),
        float(np.mean(a_ds[512:, 512:] > 0.36)),
    ]
    print(f"GENERATED foliage_atlas_albedo.png & foliage_atlas_normal.png | occupancy=[Q0:{q_cov[0]:.2f}, Q1:{q_cov[1]:.2f}, Q2a:{q_cov[2]:.2f}, Q2b:{q_cov[3]:.2f}, Q3:{q_cov[4]:.2f}]")


if __name__ == "__main__":
    if "--atlas" in sys.argv:
        generate_botanical_atlas()
        sys.exit(0)

    # =======================================================================
    # PART B: Blender 4.5 3D Flora Builder (Bark manifold + Foliage cards)
    # =======================================================================
    import bpy
    import bmesh
    from mathutils import Vector

    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from build_shoreline_kit import _map_box

    # Matte bark pigments strictly satisfying r - b < 0.06 (METALLIC = 0 in paint.gdshader)
    BARK_DEEP = (0.108, 0.092, 0.084)
    BARK_UMBER = (0.176, 0.150, 0.132)
    BARK_SILVER = (0.248, 0.228, 0.208)
    BARK_MOSS = (0.104, 0.146, 0.112)
    REED_CULM = (0.215, 0.198, 0.142)

    ATLAS_UV_BOXES = {
        # (u0, u1, v_img_root, v_img_tip)  -- note v_blender = 1.0 - v_img
        "Q0_oak": (0.024, 0.476, 0.472, 0.024),
        "Q1_ivy": (0.524, 0.976, 0.028, 0.476),
        "Q2a_reed": (0.022, 0.240, 0.968, 0.524),
        "Q2b_sedge": (0.262, 0.478, 0.968, 0.532),
        "Q3_fern": (0.522, 0.978, 0.970, 0.522),
    }

    class FloraBuilder:
        def __init__(self, frng):
            self.rng = frng
            self.b_verts = []
            self.b_faces = []
            self.b_cols = []
            self.b_uvs = []
            self.f_verts = []
            self.f_faces = []
            self.f_cols = []
            self.f_uvs = []
            self.f_normals = []

        def add_bark_tube(self, pts, radii, col=BARK_UMBER, n_sides=8, flute=0.0, cap_ends=True):
            """Closed 3D fluted spline tube for trunks, buttress roots, boughs & reed culms."""
            m = len(pts)
            if m < 2:
                return
            vecs = [Vector(p) for p in pts]
            rings_v = []
            rings_uv = []
            cum_len = 0.0
            sx = self.rng.uniform(0.0, 1.3)
            prev_n = None
            for j in range(m):
                if j > 0:
                    cum_len += (vecs[j] - vecs[j - 1]).length
                if j == 0:
                    t = (vecs[1] - vecs[0])
                elif j == m - 1:
                    t = (vecs[-1] - vecs[-2])
                else:
                    t = (vecs[j + 1] - vecs[j - 1])
                if t.length < 1e-6:
                    t = Vector((0.0, 0.0, 1.0))
                else:
                    t.normalize()
                if prev_n is None:
                    ax = t.orthogonal().normalized()
                else:
                    ax = (prev_n - t * prev_n.dot(t))
                    if ax.length < 1e-5:
                        ax = t.orthogonal()
                    ax.normalize()
                prev_n = ax
                ay = t.cross(ax).normalized()

                rad = radii[j]
                ring_v = []
                ring_uv = []
                for i in range(n_sides):
                    ang = i * tau / n_sides
                    f_mod = 1.0 + flute * cos(4.0 * ang + cum_len * 0.9) * max(0.0, 1.0 - cum_len * 0.32)
                    r_loc = rad * f_mod
                    p = vecs[j] + r_loc * (ax * cos(ang) + ay * sin(ang))
                    ring_v.append(tuple(p))
                    ring_uv.append((i / float(n_sides), cum_len * 0.65 + sx))
                rings_v.append(ring_v)
                rings_uv.append(ring_uv)

            base = len(self.b_verts)
            for rv in rings_v:
                self.b_verts.extend(rv)

            k = self.rng.uniform(0.84, 1.06)
            c_use = tuple(max(0.0, min(1.0, c * k)) for c in col)
            for j in range(m - 1):
                r0 = base + j * n_sides
                r1 = base + (j + 1) * n_sides
                # Darken root/crotch recesses subtly
                shade_j = 0.86 + 0.14 * (j / max(1, m - 1))
                cj = tuple(max(0.0, min(1.0, cc * shade_j)) for cc in c_use)
                for i in range(n_sides):
                    inext = (i + 1) % n_sides
                    # Triangulate quads directly for guaranteed planar non-degenerate triangles
                    i00 = r0 + i
                    i01 = r0 + inext
                    i10 = r1 + i
                    i11 = r1 + inext
                    uv00 = _map_box(rings_uv[j][i][0], rings_uv[j][i][1], 0.030, 0.480, 0.520, 0.730)
                    uv01 = _map_box((i + 1) / float(n_sides), rings_uv[j][i][1], 0.030, 0.480, 0.520, 0.730)
                    uv10 = _map_box(rings_uv[j + 1][i][0], rings_uv[j + 1][i][1], 0.030, 0.480, 0.520, 0.730)
                    uv11 = _map_box((i + 1) / float(n_sides), rings_uv[j + 1][i][1], 0.030, 0.480, 0.520, 0.730)
                    self.b_faces.append((i00, i01, i11))
                    self.b_cols.append(cj)
                    self.b_uvs.append((uv00, uv01, uv11))
                    self.b_faces.append((i00, i11, i10))
                    self.b_cols.append(cj)
                    self.b_uvs.append((uv00, uv11, uv10))

            if cap_ends and n_sides >= 3:
                # Bottom cap center & top cap center ensure closed manifold positive volume
                cb_idx = len(self.b_verts)
                self.b_verts.append(tuple(vecs[0]))
                ct_idx = len(self.b_verts)
                self.b_verts.append(tuple(vecs[-1]))
                uv_c = _map_box(0.5, 0.5, 0.030, 0.480, 0.520, 0.730)
                top_base = base + (m - 1) * n_sides
                for i in range(n_sides):
                    inext = (i + 1) % n_sides
                    self.b_faces.append((cb_idx, base + inext, base + i))
                    self.b_cols.append(c_use)
                    self.b_uvs.append((uv_c, uv_c, uv_c))
                    self.b_faces.append((ct_idx, top_base + i, top_base + inext))
                    self.b_cols.append(c_use)
                    self.b_uvs.append((uv_c, uv_c, uv_c))

        def add_foliage_card(
            self,
            origin,
            forward_dir,
            side_dir,
            length,
            width,
            quadrant,
            dome_center,
            arch=0.14,
            cup=0.08,
            twist=0.0,
            tint=(1.0, 1.0, 1.0),
            ao_base=0.68,
            ao_tip=1.00,
            wind_root=0.05,
            wind_tip=1.00,
            flip_u=False,
        ):
            """2x3 curved & cupped 3D botanical card with spherical/dome vertex normal transfer."""
            org = Vector(origin)
            fwd = Vector(forward_dir).normalized()
            side = Vector(side_dir)
            side = (side - fwd * side.dot(fwd))
            if side.length < 1e-5:
                side = fwd.orthogonal()
            side.normalize()
            up_n = side.cross(fwd).normalized()

            u0, u1, v_root, v_tip = ATLAS_UV_BOXES[quadrant]
            dc = Vector(dome_center)

            nx, ny = 3, 4  # 2 x 3 grid vertices -> 12 triangles
            grid_idx = []
            for j in range(ny):
                t = j / float(ny - 1)
                row = []
                # Arch smoothly curves away along card length; twist rolls tip slightly
                tw_ang = twist * t
                s_rot = side * cos(tw_ang) + up_n * sin(tw_ang)
                u_rot = up_n * cos(tw_ang) - side * sin(tw_ang)
                arch_z = -arch * length * (t * t)
                ao = ao_base * (1.0 - t) + ao_tip * t
                wflex = wind_root * (1.0 - t) + wind_tip * t
                col_t = (
                    max(0.0, min(1.0, tint[0] * ao)),
                    max(0.0, min(1.0, tint[1] * ao)),
                    max(0.0, min(1.0, tint[2] * ao)),
                    max(0.0, min(1.0, wflex)),
                )
                v_img = v_root * (1.0 - t) + v_tip * t
                v_bl = 1.0 - v_img

                for i in range(nx):
                    s = (i / float(nx - 1)) * 2.0 - 1.0  # -1..+1
                    cup_z = cup * width * (s * s)
                    p = org + fwd * (t * length) + s_rot * (s * 0.5 * width) + u_rot * (arch_z + cup_z)
                    d_vec = p - dc
                    n_dome = d_vec.normalized() if d_vec.length > 1e-5 else u_rot
                    n_mix = (0.86 * n_dome + 0.14 * u_rot).normalized()

                    u_frac = i / float(nx - 1)
                    if flip_u:
                        u_frac = 1.0 - u_frac
                    u_bl = u0 * (1.0 - u_frac) + u1 * u_frac

                    vidx = len(self.f_verts)
                    self.f_verts.append(tuple(p))
                    self.f_normals.append(tuple(n_mix))
                    row.append((vidx, (u_bl, v_bl), col_t))
                grid_idx.append(row)

            for j in range(ny - 1):
                for i in range(nx - 1):
                    v00, uv00, c00 = grid_idx[j][i]
                    v10, uv10, c10 = grid_idx[j][i + 1]
                    v01, uv01, c01 = grid_idx[j + 1][i]
                    v11, uv11, c11 = grid_idx[j + 1][i + 1]
                    self.f_faces.append((v00, v10, v11))
                    self.f_uvs.append((uv00, uv10, uv11))
                    self.f_cols.append((c00, c10, c11))
                    self.f_faces.append((v00, v11, v01))
                    self.f_uvs.append((uv00, uv11, uv01))
                    self.f_cols.append((c00, c11, c01))

        def _make_bark_obj(self, name):
            if not self.b_faces:
                return None
            mesh = bpy.data.meshes.new(f"{name}_BarkMesh")
            mesh.from_pydata(self.b_verts, [], self.b_faces)
            mesh.update()

            bm = bmesh.new()
            bm.from_mesh(mesh)
            bm.verts.ensure_lookup_table()
            bm.faces.ensure_lookup_table()
            uv_layer = bm.loops.layers.uv.new("BarkUV")
            pig_layer = bm.loops.layers.color.new("Pigment")
            for f, col, uvs in zip(bm.faces, self.b_cols, self.b_uvs):
                for loop, uv_co in zip(f.loops, uvs):
                    loop[uv_layer].uv = uv_co
                    loop[pig_layer] = (*col, 1.0)
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
            degen = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
            vol = sum(f.verts[0].co.dot(f.verts[1].co.cross(f.verts[2].co)) / 6.0 for f in bm.faces)
            bm.to_mesh(mesh)
            bm.free()
            mesh.update()
            assert degen == 0, f"{name} Bark: {degen} degenerate tris"
            assert vol > 0.0, f"{name} Bark: non-positive vol {vol:.4f}"
            obj = bpy.data.objects.new("Bark", mesh)
            bpy.context.collection.objects.link(obj)
            return obj

        def _make_foliage_obj(self, name):
            if not self.f_faces:
                return None
            mesh = bpy.data.meshes.new(f"{name}_FoliageMesh")
            mesh.from_pydata(self.f_verts, [], self.f_faces)
            mesh.update()

            degen = sum(1 for p in mesh.polygons if p.area < 1e-9)
            assert degen == 0, f"{name} Foliage: {degen} degenerate tris"

            bm = bmesh.new()
            bm.from_mesh(mesh)
            bm.verts.ensure_lookup_table()
            bm.faces.ensure_lookup_table()
            uv_layer = bm.loops.layers.uv.new("FoliageUV")
            pig_layer = bm.loops.layers.color.new("Pigment")
            for f, uvs, cols in zip(bm.faces, self.f_uvs, self.f_cols):
                for loop, uv_co, rgba in zip(f.loops, uvs, cols):
                    loop[uv_layer].uv = uv_co
                    loop[pig_layer] = rgba
            bm.to_mesh(mesh)
            bm.free()
            mesh.update()

            # Transfer spherical/dome vertex normals onto corners so crossed cards read 3D
            mesh.normals_split_custom_set_from_vertices(self.f_normals)
            mesh.update()

            obj = bpy.data.objects.new("Foliage", mesh)
            bpy.context.collection.objects.link(obj)
            return obj

        def export_glb(self, name):
            objs = [o for o in (self._make_bark_obj(name), self._make_foliage_obj(name)) if o is not None]
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            OUT_FLORA.mkdir(parents=True, exist_ok=True)
            bpy.ops.export_scene.gltf(
                filepath=str(OUT_FLORA / f"{name}.glb"),
                use_selection=True,
                export_format="GLB",
                export_vertex_color="ACTIVE",
                export_materials="NONE",
                export_all_vertex_colors=True,
                export_tangents=True,
                export_normals=True,
                export_yup=True,
            )
            print(f"EXPORTED kit_flora/{name}.glb: bark_tris={len(self.b_faces)} foliage_tris={len(self.f_faces)}")
            for o in objs:
                m = o.data
                bpy.data.objects.remove(o, do_unlink=True)
                bpy.data.meshes.remove(m)

    # -----------------------------------------------------------------------
    # Helpers for Catmull-Rom Splines, Branching & Airy Bough Clouds
    # -----------------------------------------------------------------------
    def _catmull_rom_chain(pts, radii, subdiv=4):
        """Smoothly subdivide a control polyline and radii using Catmull-Rom splines."""
        n = len(pts)
        if n < 2 or subdiv <= 1:
            return list(pts), list(radii)
        vpts = [Vector(p) for p in pts]
        ext_p = [vpts[0] * 2.0 - vpts[1]] + vpts + [vpts[-1] * 2.0 - vpts[-2]]
        ext_r = [max(0.002, 2.0 * radii[0] - radii[1])] + list(radii) + [max(0.002, 2.0 * radii[-1] - radii[-2])]
        out_p, out_r = [], []
        for i in range(n - 1):
            p0, p1, p2, p3 = ext_p[i], ext_p[i + 1], ext_p[i + 2], ext_p[i + 3]
            r0, r1, r2, r3 = ext_r[i], ext_r[i + 1], ext_r[i + 2], ext_r[i + 3]
            steps = subdiv + (1 if i == n - 2 else 0)
            for s in range(steps):
                t = s / float(subdiv)
                t2 = t * t
                t3 = t2 * t
                pos = 0.5 * (
                    (2.0 * p1)
                    + (-p0 + p2) * t
                    + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                    + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
                )
                rad = 0.5 * (
                    (2.0 * r1)
                    + (-r0 + r2) * t
                    + (2.0 * r0 - 5.0 * r1 + 4.0 * r2 - r3) * t2
                    + (-r0 + 3.0 * r1 - 3.0 * r2 + r3) * t3
                )
                out_p.append(tuple(pos))
                out_r.append(max(0.004, rad))
        return out_p, out_r

    def _branch_pts(p0, p1, bow_vec, n_seg=6):
        v0, v1, bv = Vector(p0), Vector(p1), Vector(bow_vec)
        out = []
        for k in range(n_seg + 1):
            t = k / float(n_seg)
            p = v0.lerp(v1, t) + bv * sin(pi * t)
            out.append(tuple(p))
        return out

    def _spawn_bough_cloud(fb, attach_pt, dome_center, n_cards, rad_xy, rad_z, card_len, card_w, ao_bias=0.82):
        """Spawn airy crossed/cupped Q0 leaf-spray cards radiating around a twig cluster."""
        ap = Vector(attach_pt)
        dc = Vector(dome_center)
        tints = [
            (0.92, 0.96, 0.88),
            (1.00, 1.00, 0.94),
            (0.84, 0.90, 0.86),
            (1.04, 0.96, 0.84),
        ]
        for k in range(n_cards):
            az = (k / float(n_cards)) * tau + fb.rng.uniform(-0.35, 0.35)
            el = fb.rng.uniform(-0.28, 0.72)
            # Keep spray bases anchored near twig cluster while fanning outward asymmetrically
            base_ofs = Vector((cos(az) * rad_xy * 0.28, sin(az) * rad_xy * 0.28, sin(el) * rad_z * 0.22))
            p_base = ap + base_ofs
            # Forward direction points radially outward + upward, with varied roll for 3D volume
            dir_out = Vector((cos(az) * cos(el), sin(az) * cos(el), 0.35 + sin(el) * 0.85)).normalized()
            side_base = Vector((-sin(az), cos(az), fb.rng.uniform(-0.45, 0.45))).normalized()
            # Alternate steep & shallow card tilt to eliminate top-down or side-on thin-edge gaps!
            roll = (0.35 if k % 2 == 0 else -0.45) + fb.rng.uniform(-0.35, 0.35)
            up_orth = side_base.cross(dir_out).normalized()
            side_tilted = (side_base * cos(roll) + up_orth * sin(roll)).normalized()

            h_ao = max(0.58, min(1.02, ao_bias + 0.14 * sin(el)))
            t_col = tints[k % len(tints)]
            fb.add_foliage_card(
                origin=p_base,
                forward_dir=dir_out,
                side_dir=side_tilted,
                length=card_len * fb.rng.uniform(0.85, 1.18),
                width=card_w * fb.rng.uniform(0.85, 1.16),
                quadrant="Q0_oak",
                dome_center=dc,
                arch=fb.rng.uniform(0.10, 0.22),
                cup=fb.rng.uniform(0.06, 0.14),
                twist=fb.rng.uniform(-0.38, 0.38),
                tint=t_col,
                ao_base=h_ao * 0.78,
                ao_tip=min(1.04, h_ao * 1.12),
                wind_root=0.06,
                wind_tip=0.92,
                flip_u=(k % 2 == 1),
            )

    # -----------------------------------------------------------------------
    # 1. tree_ancient_oak_a (~7.4 m tall gnarled 5-strand coastal oak, ZERO rocks)
    # -----------------------------------------------------------------------
    def build_tree_ancient_oak_a(fb):
        # 5 flared sinuous Catmull-Rom buttress roots descending cleanly below z=0.00 to z=-0.08
        for i in range(5):
            ang = i * tau / 5.0 + fb.rng.uniform(-0.20, 0.20)
            pts = [
                (0.14 * cos(ang), 0.14 * sin(ang), 1.15),
                (0.32 * cos(ang + 0.12), 0.32 * sin(ang + 0.12), 0.48),
                (0.68 * cos(ang - 0.08), 0.68 * sin(ang - 0.08), 0.12),
                (1.16 * cos(ang), 1.16 * sin(ang), -0.07),
            ]
            sp, sr = _catmull_rom_chain(pts, [0.22, 0.16, 0.095, 0.042], subdiv=4)
            fb.add_bark_tube(sp, sr, col=BARK_DEEP, n_sides=8, flute=0.14)

        # Crooked S-curved main trunk ascending z=-0.06 -> +3.35 m
        trunk_pts = [
            (0.00, 0.00, -0.06),
            (-0.10, 0.06, 0.78),
            (-0.22, -0.08, 1.72),
            (-0.04, 0.12, 2.58),
            (0.08, -0.04, 3.35),
        ]
        tp, tr = _catmull_rom_chain(trunk_pts, [0.46, 0.36, 0.30, 0.24, 0.17], subdiv=4)
        fb.add_bark_tube(tp, tr, col=BARK_UMBER, n_sides=10, flute=0.12)
        rib_pts = [
            (0.18, -0.10, -0.05),
            (0.14, 0.20, 0.85),
            (-0.26, 0.12, 1.80),
            (0.04, -0.16, 2.75),
        ]
        rp, rr = _catmull_rom_chain(rib_pts, [0.16, 0.13, 0.10, 0.07], subdiv=4)
        fb.add_bark_tube(rp, rr, col=BARK_MOSS, n_sides=7)

        # Staggered primary limbs with genuine gnarled oak elbows (dipping out before sweeping up!)
        limbs = [
            # (ctrl_pts, radii, col)
            ([(-0.18, -0.05, 1.90), (-1.10, 0.18, 2.15), (-1.75, 0.48, 3.25), (-2.35, 0.68, 4.45)],
             [0.21, 0.14, 0.105, 0.075], BARK_UMBER),
            ([(-0.08, 0.08, 2.35), (0.95, -0.22, 2.48), (1.72, -0.40, 3.35), (2.42, -0.45, 4.35)],
             [0.20, 0.135, 0.10, 0.072], BARK_UMBER),
            ([(-0.02, 0.10, 2.75), (-0.32, 1.12, 3.15), (-0.48, 1.75, 4.15), (-0.52, 2.18, 5.10)],
             [0.18, 0.125, 0.092, 0.068], BARK_DEEP),
            ([(0.06, -0.02, 3.15), (0.28, -0.95, 3.65), (0.38, -1.55, 4.55), (0.42, -1.92, 5.45)],
             [0.17, 0.12, 0.088, 0.065], BARK_UMBER),
        ]
        bough_ends = []
        for l_pts, l_rads, lcol in limbs:
            sp, sr = _catmull_rom_chain(l_pts, l_rads, subdiv=4)
            fb.add_bark_tube(sp, sr, col=lcol, n_sides=8)

            # Elbow & crown secondary boughs + outer twigs
            v_elbow = Vector(l_pts[1])
            v_mid = Vector(l_pts[2])
            v_end = Vector(l_pts[3])
            for sb in range(3):
                rot_a = sb * tau / 3.0 + fb.rng.uniform(-0.3, 0.3)
                sub_base = v_elbow.lerp(v_mid, 0.45) if sb == 0 else v_mid.lerp(v_end, 0.35 * sb)
                sub_tip = v_end + Vector((0.82 * cos(rot_a), 0.82 * sin(rot_a), 0.55 + 0.35 * (sb % 2)))
                if sb == 0:
                    # Drop one horizontal lower sub-bough per limb for multi-tiered canopy!
                    sub_tip = v_elbow + Vector((0.95 * cos(rot_a), 0.95 * sin(rot_a), 0.65))
                s_mid = sub_base.lerp(sub_tip, 0.5) + Vector((0.14 * cos(rot_a), 0.14 * sin(rot_a), -0.10))
                s_sp, s_sr = _catmull_rom_chain([sub_base, s_mid, sub_tip], [0.085, 0.048, 0.018], subdiv=3)
                fb.add_bark_tube(s_sp, s_sr, col=BARK_DEEP, n_sides=6)
                bough_ends.append((tuple(sub_tip), 0.78 + 0.18 * (sub_tip.z / 6.5)))

                t_tip = sub_tip + Vector((0.64 * cos(rot_a + 0.7), 0.64 * sin(rot_a + 0.7), 0.42))
                t_sp, t_sr = _catmull_rom_chain([s_mid, sub_tip, t_tip], [0.042, 0.024, 0.012], subdiv=2)
                fb.add_bark_tube(t_sp, t_sr, col=BARK_DEEP, n_sides=5)

        # Two dedicated low/mid-story horizontal side boughs (z = 2.9..3.6 m) breaking up high umbrella silhouette
        mid_boughs = [
            ([(-0.14, 0.02, 2.25), (-1.25, -0.75, 2.65), (-2.15, -1.15, 3.15)], [0.11, 0.065, 0.028], 0.78),
            ([(0.02, 0.06, 2.60), (1.15, 0.88, 3.05), (1.98, 1.32, 3.55)], [0.10, 0.060, 0.026], 0.82),
        ]
        for mb_pts, mb_rads, mb_ao in mid_boughs:
            mp, mr = _catmull_rom_chain(mb_pts, mb_rads, subdiv=3)
            fb.add_bark_tube(mp, mr, col=BARK_UMBER, n_sides=6)
            bough_ends.append((mb_pts[-1], mb_ao))

        # Sinuous central crown leader rising to ~6.4 m
        c_sp, c_sr = _catmull_rom_chain([(0.08, -0.04, 3.30), (-0.18, 0.18, 4.45), (0.20, -0.06, 5.45), (0.06, 0.10, 6.32)], [0.16, 0.11, 0.065, 0.025], subdiv=4)
        fb.add_bark_tube(c_sp, c_sr, col=BARK_UMBER, n_sides=7)
        for ci in range(4):
            az = ci * tau / 4.0 + 0.35
            ctip = (0.06 + 1.02 * cos(az), 0.10 + 1.02 * sin(az), 6.18 + 0.25 * (ci % 2))
            cmid = (0.06 + 0.50 * cos(az), 0.10 + 0.50 * sin(az), 5.62)
            cs, cr = _catmull_rom_chain([(0.14, -0.02, 5.20), cmid, ctip], [0.055, 0.032, 0.014], subdiv=3)
            fb.add_bark_tube(cs, cr, col=BARK_UMBER, n_sides=6)
            bough_ends.append((ctip, 0.96))

        # 2 Crooked forked silver deadwood snag branches peeking under the canopy
        sn1_p, sn1_r = _catmull_rom_chain([(-0.16, -0.04, 1.85), (-0.75, -0.48, 2.25), (-1.22, -0.82, 2.92), (-1.52, -0.96, 3.32)], [0.072, 0.046, 0.026, 0.008], subdiv=3)
        fb.add_bark_tube(sn1_p, sn1_r, col=BARK_SILVER, n_sides=6)
        sn2_p, sn2_r = _catmull_rom_chain([(0.05, 0.08, 2.95), (0.68, 0.54, 3.25), (1.12, 0.95, 3.72), (1.38, 1.08, 4.05)], [0.060, 0.038, 0.022, 0.008], subdiv=3)
        fb.add_bark_tube(sn2_p, sn2_r, col=BARK_SILVER, n_sides=6)

        # Spawn airy dome-normal bough clouds across all vertical tiers (leaving sky windows!)
        crown_center = Vector((0.0, 0.0, 4.65))
        for b_pt, ao_b in bough_ends:
            bp = Vector(b_pt)
            local_dome = crown_center.lerp(bp - Vector((0, 0, 0.45)), 0.55)
            _spawn_bough_cloud(fb, bp, local_dome, n_cards=10, rad_xy=0.72, rad_z=0.45, card_len=1.42, card_w=1.24, ao_bias=ao_b)

    # -----------------------------------------------------------------------
    # 2. tree_windbent_coastal_b (~5.1 m tall leaning sea-wind tree + forked jin)
    # -----------------------------------------------------------------------
    def build_tree_windbent_coastal_b(fb):
        for i in range(4):
            ang = pi + (i - 1.5) * 0.52
            pts = [
                (0.08 * cos(ang), 0.08 * sin(ang), 0.78),
                (0.45 * cos(ang), 0.45 * sin(ang), 0.22),
                (1.05 * cos(ang), 1.05 * sin(ang), 0.03),
                (1.42 * cos(ang), 1.42 * sin(ang), -0.07),
            ]
            sp, sr = _catmull_rom_chain(pts, [0.16, 0.11, 0.07, 0.030], subdiv=3)
            fb.add_bark_tube(sp, sr, col=BARK_DEEP, n_sides=6)

        t_pts = [
            (0.00, 0.00, -0.06),
            (0.32, -0.06, 0.92),
            (0.95, 0.08, 1.98),
            (1.78, 0.15, 2.95),
            (2.72, 0.05, 3.72),
            (3.65, -0.10, 4.25),
        ]
        tp, tr = _catmull_rom_chain(t_pts, [0.35, 0.27, 0.21, 0.16, 0.11, 0.052], subdiv=4)
        fb.add_bark_tube(tp, tr, col=BARK_UMBER, n_sides=9, flute=0.11)
        t2_pts = [
            (0.10, 0.12, 0.65),
            (0.68, 0.36, 1.75),
            (1.48, 0.58, 2.68),
            (2.38, 0.42, 3.45),
        ]
        t2p, t2r = _catmull_rom_chain(t2_pts, [0.15, 0.11, 0.08, 0.045], subdiv=4)
        fb.add_bark_tube(t2p, t2r, col=BARK_DEEP, n_sides=7)

        # Two crooked forked silver deadwood jin spurs curving organically windward/upward
        jin1_p, jin1_r = _catmull_rom_chain([(0.88, 0.06, 1.92), (0.32, 0.24, 2.08), (-0.18, 0.16, 2.42), (-0.48, 0.28, 2.86)], [0.082, 0.054, 0.030, 0.009], subdiv=4)
        fb.add_bark_tube(jin1_p, jin1_r, col=BARK_SILVER, n_sides=6)
        jin1b_p, jin1b_r = _catmull_rom_chain([(0.32, 0.24, 2.08), (-0.02, -0.18, 2.38), (-0.28, -0.32, 2.70)], [0.042, 0.024, 0.008], subdiv=3)
        fb.add_bark_tube(jin1b_p, jin1b_r, col=BARK_SILVER, n_sides=5)
        jin2_p, jin2_r = _catmull_rom_chain([(1.72, 0.12, 2.90), (1.35, -0.25, 3.12), (0.98, -0.45, 3.55), (0.78, -0.32, 3.92)], [0.062, 0.040, 0.022, 0.008], subdiv=3)
        fb.add_bark_tube(jin2_p, jin2_r, col=BARK_SILVER, n_sides=6)

        # Lower leeward bough shelf + main wind-sheared upper crown pads
        lee_boughs = [
            ((1.12, 0.10, 2.15), (1.72, -0.68, 2.28), (2.25, -0.92, 2.42)),  # lower leeward pad
            ((1.78, 0.15, 2.95), (2.15, -0.58, 3.12), (2.55, -1.08, 3.48)),
            ((2.35, 0.35, 3.40), (2.95, 0.72, 3.68), (3.52, 0.98, 3.95)),
            ((2.72, 0.05, 3.72), (3.35, -0.35, 3.98), (3.98, -0.65, 4.22)),
            ((3.65, -0.10, 4.25), (4.18, 0.10, 4.38), (4.68, 0.25, 4.52)),
            ((2.95, 0.15, 3.85), (3.55, 0.28, 4.32), (4.12, 0.35, 4.72)),
            ((1.48, 0.58, 2.68), (1.92, 1.02, 2.98), (2.32, 1.38, 3.30)),
        ]
        dome_c = Vector((3.15, 0.12, 3.45))
        for b0, bmid, b1 in lee_boughs:
            sp, sr = _catmull_rom_chain([b0, bmid, b1], [0.082, 0.048, 0.016], subdiv=3)
            fb.add_bark_tube(sp, sr, col=BARK_UMBER, n_sides=6)
            bp = Vector(b1)
            local_dome = dome_c.lerp(bp - Vector((0, 0, 0.35)), 0.55)
            _spawn_bough_cloud(fb, bp, local_dome, n_cards=10, rad_xy=0.66, rad_z=0.32, card_len=1.32, card_w=1.15, ao_bias=0.88)

    # -----------------------------------------------------------------------
    # 3. root_strangler_drape_a (~2.2 m wide x 3.6 m drop, PURE BARK, ZERO bricks!)
    # -----------------------------------------------------------------------
    def build_root_strangler_drape_a(fb):
        strands = [
            ([(0.00, 0.62, 0.06), (0.04, 0.25, 0.08), (-0.02, -0.02, 0.04), (-0.10, -0.12, -0.65), (0.08, -0.10, -1.45), (-0.12, -0.12, -2.35), (0.04, -0.16, -3.15), (0.18, -0.28, -3.50)],
             [0.055, 0.075, 0.088, 0.080, 0.068, 0.054, 0.042, 0.020], BARK_DEEP),
            ([(-0.42, 0.56, 0.05), (-0.28, 0.20, 0.07), (-0.18, -0.04, 0.02), (-0.22, -0.10, -0.78), (-0.45, -0.12, -1.62), (-0.34, -0.10, -2.48), (-0.52, -0.18, -3.22), (-0.64, -0.32, -3.52)],
             [0.042, 0.062, 0.072, 0.065, 0.055, 0.044, 0.032, 0.016], BARK_UMBER),
            ([(0.44, 0.54, 0.05), (0.30, 0.18, 0.06), (0.22, -0.04, 0.02), (0.28, -0.10, -0.85), (0.14, -0.12, -1.68), (0.38, -0.11, -2.55), (0.26, -0.18, -3.24), (0.42, -0.32, -3.52)],
             [0.040, 0.058, 0.068, 0.060, 0.050, 0.040, 0.030, 0.016], BARK_MOSS),
            ([(-0.78, 0.42, 0.04), (-0.62, 0.08, 0.05), (-0.58, -0.06, -0.18), (-0.72, -0.10, -1.05), (-0.88, -0.11, -1.92), (-0.76, -0.14, -2.80), (-0.92, -0.26, -3.45)],
             [0.028, 0.042, 0.046, 0.040, 0.034, 0.026, 0.015], BARK_UMBER),
            ([(0.76, 0.40, 0.04), (0.64, 0.08, 0.05), (0.58, -0.06, -0.22), (0.74, -0.10, -1.12), (0.86, -0.11, -1.98), (0.70, -0.14, -2.86), (0.88, -0.28, -3.46)],
             [0.028, 0.040, 0.044, 0.038, 0.032, 0.024, 0.014], BARK_DEEP),
        ]
        for pts, rads, col in strands:
            sp, sr = _catmull_rom_chain(pts, rads, subdiv=4)
            fb.add_bark_tube(sp, sr, col=col, n_sides=8, flute=0.10)
        bridges = [
            ((-0.22, -0.10, -0.78), (-0.09, -0.12, -1.02), (0.04, -0.10, -1.25)),
            ((0.08, -0.10, -1.45), (0.19, -0.13, -1.68), (0.28, -0.10, -1.90)),
            ((-0.45, -0.12, -1.62), (-0.28, -0.14, -1.88), (-0.12, -0.12, -2.15)),
            ((-0.72, -0.10, -1.05), (-0.57, -0.13, -1.30), (-0.42, -0.11, -1.55)),
            ((0.74, -0.10, -1.12), (0.55, -0.13, -1.38), (0.36, -0.11, -1.62)),
        ]
        for b0, bm, b1 in bridges:
            bp, br = _catmull_rom_chain([b0, bm, b1], [0.030, 0.022, 0.030], subdiv=3)
            fb.add_bark_tube(bp, br, col=BARK_DEEP, n_sides=6)

    # -----------------------------------------------------------------------
    # 4. ivy_curtain_drape_a (asymmetric Gothic swallowtail/streamer, ZERO masonry)
    # -----------------------------------------------------------------------
    def build_ivy_curtain_drape_a(fb):
        vine_paths = [
            ([(0.00, 0.14, 0.04), (0.02, -0.05, 0.02), (-0.06, -0.08, -0.58), (0.08, -0.10, -1.25), (-0.04, -0.12, -1.85)], 0.022),
            ([(-0.56, 0.12, 0.03), (-0.52, -0.05, 0.01), (-0.64, -0.08, -0.68), (-0.55, -0.11, -1.52), (-0.66, -0.14, -2.30)], 0.024),
            ([(0.62, 0.12, 0.03), (0.58, -0.05, 0.01), (0.68, -0.08, -0.55), (0.56, -0.11, -1.15), (0.64, -0.14, -1.62)], 0.020),
            ([(-0.98, 0.08, 0.02), (-0.94, -0.05, 0.00), (-1.06, -0.08, -0.45), (-0.96, -0.11, -0.95)], 0.017),
            ([(0.98, 0.08, 0.02), (0.95, -0.05, 0.00), (1.04, -0.08, -0.42), (0.94, -0.11, -0.88)], 0.016),
        ]
        for pts, r0 in vine_paths:
            rads = [r0 * (1.0 - 0.55 * (k / max(1, len(pts) - 1))) for k in range(len(pts))]
            vp, vr = _catmull_rom_chain(pts, rads, subdiv=3)
            fb.add_bark_tube(vp, vr, col=BARK_MOSS, n_sides=5)

        # Asymmetric tattered swallowtail silhouette: dense top header + 2.35m left streamer + open stone gap + 1.55m right streamer
        wall_dome = Vector((0.0, 1.85, -1.10))
        curtains = [
            # Top cornice dense band
            (-0.92, -0.06, -0.03, 0.88, 0.72, -0.22, 0.14, False),
            (-0.50, -0.07, -0.01, 1.05, 0.86, 0.10, 0.16, True),
            (0.04,  -0.07,  0.00, 0.82, 0.84, -0.08, 0.15, False),
            (0.56,  -0.07, -0.02, 1.02, 0.86, 0.14, 0.16, True),
            (0.96,  -0.06, -0.04, 0.82, 0.68, -0.16, 0.14, False),
            # Long trailing left swallowtail streamer (to z = -2.35 m)
            (-0.66, -0.09, -0.62, 1.02, 0.76, -0.12, 0.18, False),
            (-0.54, -0.10, -1.15, 0.86, 0.62, 0.15, 0.20, True),
            (-0.68, -0.11, -1.58, 0.78, 0.48, -0.10, 0.22, False),
            (-0.58, -0.12, -1.92, 0.52, 0.34, 0.08, 0.24, True),
            # Narrow crossing stem leaves leaving exposed stone gap around x = 0.0..0.15
            (0.24,  -0.09, -0.58, 0.72, 0.54, 0.22, 0.17, True),
            # Medium ragged right streamer (to z = -1.62 m)
            (0.64,  -0.09, -0.64, 0.94, 0.72, 0.12, 0.18, False),
            (0.56,  -0.10, -1.08, 0.68, 0.48, -0.14, 0.20, True),
            (-0.96, -0.08, -0.52, 0.62, 0.48, -0.24, 0.16, True),
            (0.95,  -0.08, -0.46, 0.56, 0.44, 0.24, 0.16, False),
        ]
        for cx, cy, cz, clen, cw, yaw, p_away, fl in curtains:
            fwd = Vector((sin(yaw) * 0.22, -p_away, -1.0)).normalized()
            side = Vector((cos(yaw), sin(yaw) * 0.28, 0.0)).normalized()
            fb.add_foliage_card(
                origin=(cx, cy, cz),
                forward_dir=fwd,
                side_dir=side,
                length=clen,
                width=cw,
                quadrant="Q1_ivy",
                dome_center=wall_dome,
                arch=0.07,
                cup=-0.05,
                twist=yaw * 0.45,
                tint=(0.94, 0.98, 0.92),
                ao_base=0.88,
                ao_tip=0.76,
                wind_root=0.04,
                wind_tip=0.88,
                flip_u=fl,
            )

    # -----------------------------------------------------------------------
    # 5. flora_reed_clump (~1.15 m wide x 1.82 m tall staggered culms, ZERO rocks!)
    # -----------------------------------------------------------------------
    def build_flora_reed_clump(fb):
        culm_dome = Vector((0.0, 0.0, 0.25))
        for k in range(13):
            az = k * tau / 13.0 + fb.rng.uniform(-0.18, 0.18)
            frac = k / 12.0
            r_base = 0.04 + 0.20 * (frac ** 0.75)
            lean = 0.10 + 0.26 * frac
            # Clear stepped natural height rhythm: tall inner culms vs shorter leaning outer culms
            h = fb.rng.uniform(1.42, 1.82) if (k % 3 != 0) else fb.rng.uniform(0.90, 1.30)
            x0, y0 = r_base * cos(az), r_base * sin(az)
            x1, y1 = x0 + lean * cos(az), y0 + lean * sin(az)
            cpts = _branch_pts((x0, y0, -0.05), (x1, y1, h * 0.62), (0.03 * cos(az), 0.03 * sin(az), 0.0), n_seg=4)
            fb.add_bark_tube(cpts, [0.015, 0.013, 0.011, 0.009, 0.007], col=REED_CULM, n_sides=5)

            # Crossed feathery Q2a plume pair growing smoothly from top of each 3D culm!
            plume_dir = Vector((lean * cos(az) * 0.65, lean * sin(az) * 0.65, 1.0)).normalized()
            plume_len = h * 0.55
            plume_w = 0.24
            for sub in range(2):
                s_ang = az + sub * (pi * 0.5) + fb.rng.uniform(-0.2, 0.2)
                side_v = Vector((-sin(s_ang), cos(s_ang), 0.0)).normalized()
                fb.add_foliage_card(
                    origin=(x1 - 0.02 * plume_dir.x, y1 - 0.02 * plume_dir.y, h * 0.56),
                    forward_dir=plume_dir,
                    side_dir=side_v,
                    length=plume_len,
                    width=plume_w,
                    quadrant="Q2a_reed",
                    dome_center=culm_dome,
                    arch=0.14,
                    cup=0.05,
                    twist=fb.rng.uniform(-0.2, 0.2),
                    tint=(1.02, 1.00, 0.94),
                    ao_base=0.78,
                    ao_tip=1.02,
                    wind_root=0.12,
                    wind_tip=1.00,
                    flip_u=(sub == 1),
                )

        # Ring of 8 lower Q2b sedge-like basal collar fans
        for k in range(8):
            az = k * tau / 8.0 + 0.2
            dir_v = Vector((0.46 * cos(az), 0.46 * sin(az), 0.88)).normalized()
            side_v = Vector((-sin(az), cos(az), 0.0)).normalized()
            fb.add_foliage_card(
                origin=(0.08 * cos(az), 0.08 * sin(az), -0.02),
                forward_dir=dir_v,
                side_dir=side_v,
                length=0.68,
                width=0.38,
                quadrant="Q2b_sedge",
                dome_center=culm_dome,
                arch=0.22,
                cup=0.08,
                tint=(0.94, 0.96, 0.90),
                ao_base=0.68,
                ao_tip=0.96,
                wind_root=0.04,
                wind_tip=0.85,
            )

    # -----------------------------------------------------------------------
    # 6. flora_sedge_tuft (~0.92 m wide x 0.78 m tall, pure Foliage rosette, ZERO rocks!)
    # -----------------------------------------------------------------------
    def build_flora_sedge_tuft(fb):
        dome = Vector((0.0, 0.0, -0.28))
        rings = [
            (6, 0.04, 0.24, 0.72, 0.42, 0.18, 0.82),  # inner upright crown ring
            (10, 0.08, 0.56, 0.74, 0.46, 0.28, 0.96), # outer arching fountain ring
        ]
        for count, r_ofs, tilt_out, blen, bw, arch_v, ao_t in rings:
            for k in range(count):
                az = k * tau / count + fb.rng.uniform(-0.18, 0.18)
                dir_v = Vector((tilt_out * cos(az), tilt_out * sin(az), 0.85)).normalized()
                side_v = Vector((-sin(az), cos(az), fb.rng.uniform(-0.22, 0.22))).normalized()
                fb.add_foliage_card(
                    origin=(r_ofs * cos(az), r_ofs * sin(az), -0.02),
                    forward_dir=dir_v,
                    side_dir=side_v,
                    length=blen * fb.rng.uniform(0.88, 1.12),
                    width=bw * fb.rng.uniform(0.88, 1.10),
                    quadrant="Q2b_sedge",
                    dome_center=dome,
                    arch=arch_v,
                    cup=0.09,
                    twist=fb.rng.uniform(-0.25, 0.25),
                    tint=(0.96, 1.00, 0.92),
                    ao_base=0.66,
                    ao_tip=ao_t,
                    wind_root=0.02,
                    wind_tip=0.95,
                    flip_u=(k % 2 == 1),
                )

    # -----------------------------------------------------------------------
    # 7. flora_crevice_fern (~0.86 m wide x 0.52 m tall, pure Foliage fern rosette, ZERO rocks!)
    # -----------------------------------------------------------------------
    def build_flora_crevice_fern(fb):
        dome = Vector((0.0, 0.0, -0.35))
        whorls = [
            (5, 0.36, 0.48, 0.34, 0.26, 0.98),  # inner steeper young fronds
            (8, 0.68, 0.62, 0.42, 0.34, 0.88),  # outer spreading broad fronds
        ]
        for count, tilt_out, flen, fw, arch_v, ao_t in whorls:
            for k in range(count):
                az = k * tau / count + fb.rng.uniform(-0.20, 0.20)
                dir_v = Vector((tilt_out * cos(az), tilt_out * sin(az), 0.62 if tilt_out < 0.5 else 0.38)).normalized()
                side_v = Vector((-sin(az), cos(az), fb.rng.uniform(-0.14, 0.14))).normalized()
                fb.add_foliage_card(
                    origin=(0.03 * cos(az), 0.03 * sin(az), 0.01),
                    forward_dir=dir_v,
                    side_dir=side_v,
                    length=flen * fb.rng.uniform(0.88, 1.12),
                    width=fw * fb.rng.uniform(0.88, 1.10),
                    quadrant="Q3_fern",
                    dome_center=dome,
                    arch=arch_v,
                    cup=0.10,
                    twist=fb.rng.uniform(-0.18, 0.18),
                    tint=(0.96, 1.00, 0.92),
                    ao_base=0.64,
                    ao_tip=ao_t,
                    wind_root=0.03,
                    wind_tip=0.88,
                    flip_u=(k % 2 == 1),
                )

    # -----------------------------------------------------------------------
    # 8. flora_meadow_grass_clump (120 tris, ~1.45 m wide x 0.74 m tall multi-tuft meadow patch)
    # -----------------------------------------------------------------------
    def build_flora_meadow_grass_clump(fb):
        dome = Vector((0.0, 0.0, -1.6))
        rings = [
            (3, 0.16, 0.28, 0.70, 0.52),
            (7, 0.44, 0.48, 0.72, 0.56),
        ]
        for count, r_ofs, tilt_out, blen, bw in rings:
            for k in range(count):
                az = k * (tau / count) + fb.rng.uniform(-0.22, 0.22)
                ox = r_ofs * cos(az) + fb.rng.uniform(-0.08, 0.08)
                oy = r_ofs * sin(az) + fb.rng.uniform(-0.08, 0.08)
                dir_v = Vector((tilt_out * cos(az), tilt_out * sin(az), 0.90)).normalized()
                side_v = Vector((-sin(az), cos(az), fb.rng.uniform(-0.16, 0.16))).normalized()
                fb.add_foliage_card(
                    origin=(ox, oy, -0.04),
                    forward_dir=dir_v,
                    side_dir=side_v,
                    length=blen * fb.rng.uniform(0.88, 1.14),
                    width=bw * fb.rng.uniform(0.90, 1.12),
                    quadrant="Q2b_sedge",
                    dome_center=dome,
                    arch=0.22,
                    cup=0.07,
                    twist=fb.rng.uniform(-0.24, 0.24),
                    tint=(1.04, 1.08, 0.94),
                    ao_base=0.66,
                    ao_tip=1.02,
                    wind_root=0.02,
                    wind_tip=0.95,
                    flip_u=(k % 2 == 1),
                )

    # -----------------------------------------------------------------------
    # 9. flora_dune_plume_tuft (120 tris, ~1.55 m wide x 1.55 m tall coastal marram & reed drift)
    # -----------------------------------------------------------------------
    def build_flora_dune_plume_tuft(fb):
        dome = Vector((0.0, 0.0, -1.5))
        # 5 basal sedge collar tufts
        for k in range(5):
            az = k * (tau / 5.0) + fb.rng.uniform(-0.20, 0.20)
            r_ofs = fb.rng.uniform(0.18, 0.42)
            dir_v = Vector((0.52 * cos(az), 0.52 * sin(az), 0.85)).normalized()
            side_v = Vector((-sin(az), cos(az), 0.0)).normalized()
            fb.add_foliage_card(
                origin=(r_ofs * cos(az), r_ofs * sin(az), -0.04),
                forward_dir=dir_v,
                side_dir=side_v,
                length=fb.rng.uniform(0.78, 0.95),
                width=fb.rng.uniform(0.46, 0.56),
                quadrant="Q2b_sedge",
                dome_center=dome,
                arch=0.24,
                cup=0.08,
                twist=fb.rng.uniform(-0.22, 0.22),
                tint=(0.98, 1.02, 0.90),
                ao_base=0.66,
                ao_tip=1.00,
                wind_root=0.02,
                wind_tip=0.88,
                flip_u=(k % 2 == 1),
            )
        # 5 tall feathery silvery-gold pampas plumes (Q2a_reed)
        for k in range(5):
            az = k * (tau / 5.0) + 0.35 + fb.rng.uniform(-0.20, 0.20)
            r_ofs = fb.rng.uniform(0.10, 0.34)
            dir_v = Vector((0.30 * cos(az), 0.30 * sin(az), 0.95)).normalized()
            side_v = Vector((-sin(az), cos(az), 0.0)).normalized()
            fb.add_foliage_card(
                origin=(r_ofs * cos(az), r_ofs * sin(az), 0.00),
                forward_dir=dir_v,
                side_dir=side_v,
                length=fb.rng.uniform(1.32, 1.62),
                width=fb.rng.uniform(0.38, 0.46),
                quadrant="Q2a_reed",
                dome_center=dome,
                arch=0.24,
                cup=0.05,
                twist=fb.rng.uniform(-0.24, 0.24),
                tint=(1.14, 1.08, 0.96),
                ao_base=0.76,
                ao_tip=1.06,
                wind_root=0.04,
                wind_tip=1.00,
                flip_u=(k % 2 == 1),
            )

    FLORA_TSCN_SPECS = {
        "tree_ancient_oak_a": ("TreeAncientOakA", (0.36, 3.00), (0.0, 1.50, 0.0)),
        "tree_windbent_coastal_b": ("TreeWindbentCoastalB", (0.28, 2.40), (0.65, 1.20, 0.0)),
        "root_strangler_drape_a": ("RootStranglerDrapeA", None, None),
        "ivy_curtain_drape_a": ("IvyCurtainDrapeA", None, None),
        "flora_reed_clump": ("FloraReedClump", None, None),
        "flora_sedge_tuft": ("FloraSedgeTuft", None, None),
        "flora_crevice_fern": ("FloraCreviceFern", None, None),
        "flora_meadow_grass_clump": ("FloraMeadowGrassClump", None, None),
        "flora_dune_plume_tuft": ("FloraDunePlumeTuft", None, None),
    }

    def write_flora_tscn(glb_name):
        pascal, cyl_dims, cyl_pos = FLORA_TSCN_SPECS[glb_name]
        if cyl_dims is not None:
            header = "[gd_scene load_steps=4 format=3]"
            col_res = f'\n[sub_resource type="CylinderShape3D" id="Trunk"]\nradius = {cyl_dims[0]:.3f}\nheight = {cyl_dims[1]:.3f}\n'
            col_node = f'\n[node name="Abutment" type="StaticBody3D" parent="."]\n\n[node name="Trunk" type="CollisionShape3D" parent="Abutment"]\nposition = Vector3({cyl_pos[0]:.3f}, {cyl_pos[1]:.3f}, {cyl_pos[2]:.3f})\nshape = SubResource("Trunk")\n'
        else:
            header = "[gd_scene load_steps=3 format=3]"
            col_res = ""
            col_node = ""
        content = f'''{header}

[ext_resource type="Script" path="res://art_kit/architecture/shoreline/materials/flora_module.gd" id="1"]
[ext_resource type="PackedScene" path="res://art_kit/architecture/shoreline/kit_flora/{glb_name}.glb" id="2"]
{col_res}
[node name="{pascal}" type="Node3D"]

[node name="Flora" type="Node3D" parent="."]
script = ExtResource("1")

[node name="Specimen" parent="Flora" instance=ExtResource("2")]
{col_node}'''
        (OUT_FLORA / f"{pascal}.tscn").write_text(content, encoding="utf-8")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    specs = [
        ("tree_ancient_oak_a", build_tree_ancient_oak_a),
        ("tree_windbent_coastal_b", build_tree_windbent_coastal_b),
        ("root_strangler_drape_a", build_root_strangler_drape_a),
        ("ivy_curtain_drape_a", build_ivy_curtain_drape_a),
        ("flora_reed_clump", build_flora_reed_clump),
        ("flora_sedge_tuft", build_flora_sedge_tuft),
        ("flora_crevice_fern", build_flora_crevice_fern),
        ("flora_meadow_grass_clump", build_flora_meadow_grass_clump),
        ("flora_dune_plume_tuft", build_flora_dune_plume_tuft),
    ]
    for name, fn in specs:
        if wanted and name not in wanted:
            continue
        frng = Random(name)
        fb = FloraBuilder(frng)
        fn(fb)
        fb.export_glb(name)
        write_flora_tscn(name)
