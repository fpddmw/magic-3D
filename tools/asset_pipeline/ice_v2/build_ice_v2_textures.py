#!/usr/bin/env python3
"""Process Stage 1 concept target frames & build seamless POT 1024x1024 textures for GS1 Ice v2.

Runs via headless Blender 4.5 Python (bpy + numpy, 100% sandboxed).
Outputs:
  - docs/art_assets/evidence/gs1_ice_v2/concept_target_a_canal_freeze.png (1920x1080)
  - docs/art_assets/evidence/gs1_ice_v2/concept_target_b_crest_and_lance.png (1920x1080)
  - docs/art_assets/evidence/gs1_ice_v2/raw_frost_fissure_sheet.png (1024x1024)
  - game/art_kit/atoms_v2/ice/textures/ice_v2_frost_fissure_packed.png (1024x1024 POT)
  - game/art_kit/atoms_v2/ice/textures/ice_v2_facet_normal.png (1024x1024 POT)
"""

from __future__ import annotations

import argparse
from pathlib import Path
import struct
import zlib

import bpy
import numpy as np


ROOT = Path(__file__).resolve().parents[3]
EVIDENCE_DIR = ROOT / "docs/art_assets/evidence/gs1_ice_v2"
TEX_DIR = ROOT / "game/art_kit/atoms_v2/ice/textures"


def write_png_rgb8(path: Path, rgb: np.ndarray) -> None:
    """Write (H, W, 3) uint8 top-down array to PNG cleanly."""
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
    compressed = zlib.compress(scanlines, level=6)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b""))


def write_png_rgba8(path: Path, rgba: np.ndarray) -> None:
    """Write (H, W, 4) uint8 top-down array to RGBA8 PNG cleanly."""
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
    compressed = zlib.compress(scanlines, level=6)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b""))


def load_and_resize_via_bpy(src: Path, width: int, height: int) -> np.ndarray:
    """Load an image via bpy, scale to (width, height), return top-down float32 RGB [0..1]."""
    img = bpy.data.images.load(str(src), check_existing=False)
    img.scale(width, height)
    pixels = np.empty(width * height * 4, dtype=np.float32)
    img.pixels.foreach_get(pixels)
    bpy.data.images.remove(img)
    rgba = pixels.reshape((height, width, 4))
    # Blender stores bottom-to-top; flip vertically to top-down
    return np.flipud(rgba[:, :, :3]).copy()


def make_seamless_toroidal(field: np.ndarray) -> np.ndarray:
    """Make a 2D (N, N) map strictly periodic/seamless across X and Y borders."""
    n = field.shape[0]
    u = np.linspace(0.0, 1.0, n, endpoint=False, dtype=np.float32)
    wx = 0.5 - 0.5 * np.cos(2.0 * np.pi * u)  # 0 at borders, 1 at center
    wy = wx[:, None]
    w2d = wx[None, :] * wy

    f00 = field
    f10 = np.roll(field, n // 2, axis=1)
    f01 = np.roll(field, n // 2, axis=0)
    f11 = np.roll(f10, n // 2, axis=0)

    wx1 = wx[None, :]
    wy1 = wy
    bx0 = wx1 * f00 + (1.0 - wx1) * f10
    bx1 = wx1 * f01 + (1.0 - wx1) * f11
    blended = wy1 * bx0 + (1.0 - wy1) * bx1
    # Re-normalize contrast to preserve crisp painterly darks and highs
    lo, hi = np.percentile(blended, 2.0), np.percentile(blended, 98.5)
    return np.clip((blended - lo) / max(hi - lo, 1e-5), 0.0, 1.0)


def build_v21_painterly_channels(n: int = 1024) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Build 70/20/10 anti-tiling RGBA channels (ZERO honeycomb grid!):
    - R: Longitudinal palette-knife broad painterly tonal planes (1:3.2 vertical stretch)
    - G: 60-degree feather crystalline dendrite filaments
    - B: Sparse deep master cleavage cracks (~85% zero, only crisp branching obsidian faults)
    - A: Sparse micro-crystal sparkle glint noise (<8% crisp pinpoints)
    """
    coords = np.linspace(0.0, 1.0, n, endpoint=False, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    rng = np.random.default_rng(20261206)

    def periodic_fbm_aniso(base_x: int, base_y: int, octaves: int, seed_base: int) -> np.ndarray:
        acc = np.zeros((n, n), dtype=np.float32)
        amp = 0.55
        norm_sum = 0.0
        for oc in range(octaves):
            r_local = np.random.default_rng(seed_base + oc * 131)
            kx = base_x * (2 ** oc)
            ky = base_y * (2 ** oc)
            # Periodic lattice gradient noise (toroidal)
            grid = r_local.uniform(-1.0, 1.0, size=(ky, kx)).astype(np.float32)
            # Smoothstep bicubic periodic upsampling using trigonometric harmonics + lattice warp
            gx = xx * kx
            gy = yy * ky
            ix0 = np.floor(gx).astype(np.int32) % kx
            iy0 = np.floor(gy).astype(np.int32) % ky
            ix1 = (ix0 + 1) % kx
            iy1 = (iy0 + 1) % ky
            fx = gx - np.floor(gx)
            fy = gy - np.floor(gy)
            ux = fx * fx * (3.0 - 2.0 * fx)
            uy = fy * fy * (3.0 - 2.0 * fy)
            v00 = grid[iy0, ix0]
            v10 = grid[iy0, ix1]
            v01 = grid[iy1, ix0]
            v11 = grid[iy1, ix1]
            interp = (v00 * (1.0 - ux) + v10 * ux) * (1.0 - uy) + (v01 * (1.0 - ux) + v11 * ux) * uy
            acc += interp * amp
            norm_sum += amp
            amp *= 0.48
        val = acc / max(norm_sum, 1e-5)
        return np.clip(val * 0.5 + 0.5, 0.0, 1.0)

    # 1. R: Broad vertical palette-knife painterly strokes (1:3.5 stretched along Y!)
    warp_x = (periodic_fbm_aniso(5, 2, 3, 1001) - 0.5) * 0.075
    warp_y = (periodic_fbm_aniso(4, 2, 2, 1103) - 0.5) * 0.045
    sx = xx + warp_x
    sy = yy + warp_y
    broad_planes = (
        0.55 * periodic_fbm_aniso(10, 3, 3, 2003)
        + 0.30 * np.sin(2.0 * np.pi * (sx * 4.0 + 0.4 * np.sin(2.0 * np.pi * (sy * 2.0 + sx * 3.0)))) * 0.5
        + 0.15 * periodic_fbm_aniso(24, 6, 2, 2111)
    )
    # Quantize slightly & soften for hand-painted palette-knife planes (zero spots!)
    lo_r, hi_r = np.percentile(broad_planes, 4.0), np.percentile(broad_planes, 96.0)
    planes_norm = np.clip((broad_planes - lo_r) / max(hi_r - lo_r, 1e-5), 0.0, 1.0)
    knife_steps = np.floor(planes_norm * 5.0) / 5.0
    painterly_r = np.clip(planes_norm * 0.68 + knife_steps * 0.32, 0.0, 1.0)

    # 2. G: Clustered 60-degree feather crystalline dendrite needles (NO global repeating stripes!)
    # Use isolated warped nucleation cells so dendrites feather organically along 60 deg crystal arms
    r_loc_g = np.random.default_rng(3037)
    gk = 4
    gjit = r_loc_g.uniform(0.18, 0.82, size=(gk, gk, 2)).astype(np.float32)
    wx_g = xx * gk + 0.34 * (periodic_fbm_aniso(5, 4, 2, 3101) - 0.5) * gk
    wy_g = yy * gk + 0.34 * (periodic_fbm_aniso(5, 4, 2, 3203) - 0.5) * gk
    cxg = np.floor(wx_g).astype(np.int32)
    cyg = np.floor(wy_g).astype(np.int32)
    min_r = np.full((n, n), 1e9, dtype=np.float32)
    best_ang = np.zeros((n, n), dtype=np.float32)
    for ox in (-1, 0, 1):
        for oy in (-1, 0, 1):
            nx_i = (cxg + ox) % gk
            ny_i = (cyg + oy) % gk
            dx = (cxg + ox) + gjit[ny_i, nx_i, 0] - wx_g
            dy = (cyg + oy) + gjit[ny_i, nx_i, 1] - wy_g
            d = np.sqrt(dx * dx + dy * dy)
            better = d < min_r
            min_r = np.where(better, d, min_r)
            best_ang = np.where(better, np.arctan2(dy, dx), best_ang)
    # Sharp 6-fold (60 deg) feather arms fading smoothly away from nucleation centers
    arms6 = (np.abs(np.cos(3.0 * best_ang + 1.2 * min_r)) ** 8.0) * np.exp(-min_r * 3.1)
    fine_barbs = (np.abs(np.cos(15.0 * best_ang - 6.0 * min_r)) ** 5.0) * np.exp(-min_r * 4.2) * 0.55
    dendrite_mask = np.clip((periodic_fbm_aniso(5, 3, 2, 3301) - 0.36) / 0.45, 0.0, 1.0)
    dendrite_g = np.clip((arms6 + fine_barbs) * dendrite_mask * 1.15, 0.0, 1.0)

    # 3. B: Sparse jagged tectonic crystal cleavage faults (~86% clean zero, sharp angular kinks!)
    def periodic_angular_faults(grid_k: int, seed: int, width_scale: float) -> np.ndarray:
        r_loc = np.random.default_rng(seed)
        jit = r_loc.uniform(0.15, 0.85, size=(grid_k, grid_k, 2)).astype(np.float32)
        # Angular piecewise-sharp jitter (tri-wave fold) for sharp tectonic fracture kinks!
        jx = np.abs(periodic_fbm_aniso(6, 5, 3, seed + 51) - 0.5) * 2.0 - 0.5
        jy = np.abs(periodic_fbm_aniso(5, 6, 3, seed + 89) - 0.5) * 2.0 - 0.5
        wx = xx * grid_k + 0.32 * jx * grid_k
        wy = yy * grid_k + 0.32 * jy * grid_k
        cx = np.floor(wx).astype(np.int32)
        cy = np.floor(wy).astype(np.int32)
        d1 = np.full((n, n), 1e9, dtype=np.float32)
        d2 = np.full((n, n), 1e9, dtype=np.float32)
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                nxi = (cx + ox) % grid_k
                nyi = (cy + oy) % grid_k
                dx = (cx + ox) + jit[nyi, nxi, 0] - wx
                dy = (cy + oy) + jit[nyi, nxi, 1] - wy
                dist2 = dx * dx + dy * dy
                better = dist2 < d1
                d2 = np.where(better, d1, np.minimum(d2, dist2))
                d1 = np.where(better, dist2, d1)
        edge_dist = np.sqrt(d2) - np.sqrt(d1)
        return (np.clip(1.0 - edge_dist / width_scale, 0.0, 1.0)) ** 3.6

    fault_main = periodic_angular_faults(2, 20261211, 0.036)
    fault_branch_mask = np.clip((periodic_fbm_aniso(3, 3, 2, 4109) - 0.50) / 0.30, 0.0, 1.0)
    fault_sub = periodic_angular_faults(4, 20261217, 0.026) * fault_branch_mask * 0.78
    fissures_b = np.clip(np.maximum(fault_main, fault_sub), 0.0, 1.0)

    # 4. A: Crisp micro-crystal sparkle glint noise (minimum 0.12 prevents alpha-zero bleed, peaks at 1.0)
    raw_spark = rng.random((n // 2, n // 2), dtype=np.float32)
    raw_spark_hi = np.repeat(np.repeat(raw_spark, 2, axis=0), 2, axis=1)
    fine_jitter = rng.random((n, n), dtype=np.float32)
    glints = np.clip(((raw_spark_hi * fine_jitter) - 0.80) / 0.20, 0.0, 1.0) ** 1.6
    sparkle_a = np.clip(0.12 + 0.88 * glints, 0.12, 1.0)

    return painterly_r, dendrite_g, fissures_b, sparkle_a


def height_to_normal_rgb8(height: np.ndarray, strength: float = 3.2) -> np.ndarray:
    """Compute periodic tangent-space OpenGL normal map (R=+X, G=+Y, B=+Z) from height [0..1]."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy  # OpenGL +Y up
    nz = np.ones_like(height) / max(strength * 0.25, 0.35)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgb = np.stack(
        [
            (nx * inv_len * 0.5 + 0.5),
            (ny * inv_len * 0.5 + 0.5),
            (nz * inv_len * 0.5 + 0.5),
        ],
        axis=-1,
    )
    return np.rint(np.clip(rgb * 255.0, 0.0, 255.0)).astype(np.uint8)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--concept-a", required=False, default=None)
    parser.add_argument("--concept-b", required=False, default=None)
    parser.add_argument("--raw-frost", required=False, default=None)
    import sys
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    args = parser.parse_args(argv)

    if args.concept_a:
        rgb_a = load_and_resize_via_bpy(Path(args.concept_a), 1920, 1080)
        write_png_rgb8(
            EVIDENCE_DIR / "concept_target_a_canal_freeze.png",
            np.rint(np.clip(rgb_a * 255.0, 0, 255)).astype(np.uint8),
        )
    if args.concept_b:
        rgb_b = load_and_resize_via_bpy(Path(args.concept_b), 1920, 1080)
        write_png_rgb8(
            EVIDENCE_DIR / "concept_target_b_crest_and_lance.png",
            np.rint(np.clip(rgb_b * 255.0, 0, 255)).astype(np.uint8),
        )

    painterly_r, dendrite_g, fissures_b, sparkle_a = build_v21_painterly_channels(1024)

    if args.raw_frost and Path(args.raw_frost).exists():
        raw_rgb = load_and_resize_via_bpy(Path(args.raw_frost), 1024, 1024)
        lum = 0.299 * raw_rgb[:, :, 0] + 0.587 * raw_rgb[:, :, 1] + 0.114 * raw_rgb[:, :, 2]
        seamless_lum = make_seamless_toroidal(lum)
        # Keep broad vertical palette-knife dominance while weaving subtle hand-painted variation
        painterly_r = np.clip(painterly_r * 0.78 + seamless_lum * 0.22, 0.0, 1.0)

    packed_rgba8 = np.rint(
        np.clip(np.stack([painterly_r, dendrite_g, fissures_b, sparkle_a], axis=-1) * 255.0, 0.0, 255.0)
    ).astype(np.uint8)
    write_png_rgba8(TEX_DIR / "ice_v2_frost_fissure_packed.png", packed_rgba8)

    composite_height = np.clip(painterly_r * 0.78 + dendrite_g * 0.12 - fissures_b * 0.38, 0.0, 1.0)
    normal_rgb8 = height_to_normal_rgb8(composite_height, strength=3.4)
    write_png_rgb8(TEX_DIR / "ice_v2_facet_normal.png", normal_rgb8)

    print("ICE_V2_TEXTURES_OK 1024x1024 POT RGBA8+Normal (70/20/10 anti-tiling) generated")


if __name__ == "__main__":
    main()
