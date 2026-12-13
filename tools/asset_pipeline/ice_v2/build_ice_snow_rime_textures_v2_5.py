#!/usr/bin/env python3
"""Build GS1 Ice v2.5 dedicated seamless Snow-Drift, Rime-Needle Tuft & Crystal-Grain Texture.

Outputs (headless-safe pure NumPy + lossless zlib PNG, zero color-management distortion):
  - game/art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png (1024x1024 RGBA8 linear)
    * R: Non-periodic domain-warped anisotropic wind-drifted snow pillow heightfield
    * G, B: Seamless tangent-space micro-normals (frost-needle rosettes + faceted crystalline snow grain)
    * A: Flocculated porous tuft/cluster mask (breaks 3D windward rime silhouette & porous snow)
  - game/art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png.import (compress/mode=2, mipmaps=true)
"""

from __future__ import annotations

import math
from pathlib import Path
import struct
import zlib

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
TEX_PATH = ROOT / "game/art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png"
SIZE = 1024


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
    raw = np.concatenate([np.zeros((h, 1), dtype=np.uint8), rgba.reshape(h, w * 4)], axis=1).tobytes()
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    )


def write_godot_texture_import(tex_path: Path) -> None:
    imp_path = tex_path.with_name(tex_path.name + ".import")
    if imp_path.exists():  # Keep the Godot UID and reviewed import settings on a rebake.
        return
    res_src = "res://" + tex_path.relative_to(ROOT / "game").as_posix()
    content = (
        '[remap]\n\n'
        'importer="texture"\n'
        'type="CompressedTexture2D"\n\n'
        '[deps]\n\n'
        f'source_file="{res_src}"\n\n'
        '[params]\n\n'
        'compress/mode=2\n'
        'compress/high_quality=true\n'
        'compress/lossy_quality=0.7\n'
        'compress/uastc_level=0\n'
        'compress/rdo_quality_loss=0.0\n'
        'compress/hdr_compression=1\n'
        'compress/normal_map=2\n'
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


def periodic_value_noise(size: int, freq_x: int, freq_y: int, rng: np.random.Generator) -> np.ndarray:
    """Seamless periodic 2D value noise bilinearly/quintically upsampled to (size, size)."""
    grid = rng.random((freq_y, freq_x), dtype=np.float32)
    y_idx = np.linspace(0.0, float(freq_y), size, endpoint=False, dtype=np.float32)
    x_idx = np.linspace(0.0, float(freq_x), size, endpoint=False, dtype=np.float32)
    iy0 = np.floor(y_idx).astype(np.int32) % freq_y
    ix0 = np.floor(x_idx).astype(np.int32) % freq_x
    iy1 = (iy0 + 1) % freq_y
    ix1 = (ix0 + 1) % freq_x
    fy = y_idx - np.floor(y_idx)
    fx = x_idx - np.floor(x_idx)
    uy = (fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0))[:, None]
    ux = (fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0))[None, :]

    v00 = grid[np.ix_(iy0, ix0)]
    v10 = grid[np.ix_(iy0, ix1)]
    v01 = grid[np.ix_(iy1, ix0)]
    v11 = grid[np.ix_(iy1, ix1)]
    top = v00 * (1.0 - ux) + v10 * ux
    bot = v01 * (1.0 - ux) + v11 * ux
    return top * (1.0 - uy) + bot * uy


def sample_periodic_bilinear(field: np.ndarray, uv_x: np.ndarray, uv_y: np.ndarray) -> np.ndarray:
    h, w = field.shape
    gx = np.mod(uv_x * w, float(w))
    gy = np.mod(uv_y * h, float(h))
    ix0 = np.floor(gx).astype(np.int32) % w
    iy0 = np.floor(gy).astype(np.int32) % h
    ix1 = (ix0 + 1) % w
    iy1 = (iy0 + 1) % h
    fx = (gx - np.floor(gx)).astype(np.float32)
    fy = (gy - np.floor(gy)).astype(np.float32)
    return (
        field[iy0, ix0] * (1.0 - fx) * (1.0 - fy)
        + field[iy0, ix1] * fx * (1.0 - fy)
        + field[iy1, ix0] * (1.0 - fx) * fy
        + field[iy1, ix1] * fx * fy
    )


def periodic_voronoi_tufts(size: int, cells_per_axis: int, jitter: float, rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray]:
    """Seamless toroidal cellular distance & tuft cluster field (zero cracks, pure clustered frost/grain)."""
    # Place 1 jittered site per coarse cell in a periodic (cells_per_axis x cells_per_axis) lattice
    pts_x = (np.arange(cells_per_axis, dtype=np.float32)[None, :] + 0.5 + (rng.random((cells_per_axis, cells_per_axis), dtype=np.float32) - 0.5) * jitter) / cells_per_axis
    pts_y = (np.arange(cells_per_axis, dtype=np.float32)[:, None] + 0.5 + (rng.random((cells_per_axis, cells_per_axis), dtype=np.float32) - 0.5) * jitter) / cells_per_axis

    # Cell index & local UV
    u = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)
    gx, gy = np.meshgrid(u, u)
    cx = np.floor(gx * cells_per_axis).astype(np.int32)
    cy = np.floor(gy * cells_per_axis).astype(np.int32)

    d1 = np.full((size, size), 1e6, dtype=np.float32)
    d2 = np.full((size, size), 1e6, dtype=np.float32)
    best_dx = np.zeros((size, size), dtype=np.float32)
    best_dy = np.zeros((size, size), dtype=np.float32)

    for oy in (-1, 0, 1):
        ny = (cy + oy) % cells_per_axis
        for ox in (-1, 0, 1):
            nx = (cx + ox) % cells_per_axis
            sx = pts_x[ny, nx]
            sy = pts_y[ny, nx]
            dx = gx - sx
            dy = gy - sy
            # Toroidal shortest wrap in [-0.5, 0.5]
            dx = dx - np.round(dx)
            dy = dy - np.round(dy)
            dist = np.sqrt(dx * dx + dy * dy + 1e-8)
            better1 = dist < d1
            d2 = np.where(better1, d1, np.minimum(d2, dist))
            d1 = np.where(better1, dist, d1)
            best_dx = np.where(better1, dx, best_dx)
            best_dy = np.where(better1, dy, best_dy)

    cell_scale = float(cells_per_axis)
    # Round pillow bump per crystal/frost rosette + directional needle serration inside cell
    r_norm = np.clip(d1 * cell_scale * 1.35, 0.0, 1.0)
    ang = np.arctan2(best_dy, best_dx)
    rosette = 0.5 + 0.5 * np.cos(ang * 6.0 + d1 * cell_scale * 5.0)
    tuft_h = np.power(np.clip(1.0 - r_norm, 0.0, 1.0), 0.72) * (0.72 + 0.28 * rosette)
    facet_gap = np.clip((d2 - d1) * cell_scale * 1.4, 0.0, 1.0)
    return tuft_h, facet_gap


def main() -> None:
    rng = np.random.default_rng(20260205)

    u = np.linspace(0.0, 1.0, SIZE, endpoint=False, dtype=np.float32)
    ux, uy = np.meshgrid(u, u)

    # 1. Domain-warped anisotropic wind-drifted snow pillow heightfield (R channel)
    warp_x = periodic_value_noise(SIZE, 4, 4, rng) - 0.5
    warp_y = periodic_value_noise(SIZE, 4, 4, rng) - 0.5
    warped_u = ux + warp_x * 0.14
    warped_v = uy + warp_y * 0.10

    drift_b1 = sample_periodic_bilinear(periodic_value_noise(SIZE, 4, 6, rng), warped_u, warped_v)
    drift_b2 = sample_periodic_bilinear(periodic_value_noise(SIZE, 8, 12, rng), warped_u + 0.23, warped_v - 0.17)
    drift_b3 = sample_periodic_bilinear(periodic_value_noise(SIZE, 16, 16, rng), warped_u - 0.11, warped_v + 0.31)
    pillow_r = np.clip(drift_b1 * 0.54 + drift_b2 * 0.31 + drift_b3 * 0.15, 0.0, 1.0)
    # Stretch dynamic range gently into clean smooth snow dune undulations
    pillow_r = np.clip((pillow_r - 0.18) / 0.64, 0.0, 1.0)

    # 2. Clustered frost-needle rosette tufts + fine sparkling crystalline snow facets (G/B micro-normal + A porosity tuft)
    tuft_coarse, _ = periodic_voronoi_tufts(SIZE, 14, 0.85, rng)
    tuft_mid, facet_mid = periodic_voronoi_tufts(SIZE, 28, 0.88, rng)
    grain_fine, _ = periodic_voronoi_tufts(SIZE, 58, 0.90, rng)
    floc_noise = periodic_value_noise(SIZE, 20, 20, rng)

    porosity_tuft_a = np.clip(
        tuft_coarse * 0.42 + tuft_mid * 0.34 + floc_noise * 0.24,
        0.0,
        1.0,
    )
    porosity_tuft_a = np.clip((porosity_tuft_a - 0.16) / 0.68, 0.0, 1.0)

    # Combined micro-relief heightfield for periodic normal extraction (mix of wind pillows + frost needle tufts + crystal grains)
    micro_h = (
        pillow_r * 0.32
        + tuft_coarse * 0.24
        + tuft_mid * 0.24
        + grain_fine * 0.14
        + facet_mid * 0.06
    )

    # Periodic central-difference finite gradients (zero edge wrap seams!)
    dx = np.roll(micro_h, -1, axis=1) - np.roll(micro_h, 1, axis=1)
    dy = np.roll(micro_h, -1, axis=0) - np.roll(micro_h, 1, axis=0)
    strength = 4.6
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(nx, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nrm_g = np.clip((nx * inv_len) * 0.5 + 0.5, 0.0, 1.0)
    nrm_b = np.clip((ny * inv_len) * 0.5 + 0.5, 0.0, 1.0)

    rgba = np.empty((SIZE, SIZE, 4), dtype=np.uint8)
    rgba[..., 0] = np.clip(np.round(pillow_r * 255.0), 0, 255).astype(np.uint8)
    rgba[..., 1] = np.clip(np.round(nrm_g * 255.0), 0, 255).astype(np.uint8)
    rgba[..., 2] = np.clip(np.round(nrm_b * 255.0), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.round(porosity_tuft_a * 255.0), 0, 255).astype(np.uint8)

    write_png_rgba8(TEX_PATH, rgba)
    write_godot_texture_import(TEX_PATH)
    print(f"SAVED {TEX_PATH} ({SIZE}x{SIZE} RGBA8) + .import")


if __name__ == "__main__":
    main()
