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


def build_dendrite_and_cleavage(n: int = 1024) -> tuple[np.ndarray, np.ndarray]:
    """Synthesize tileable organic warped frost-branch mask & Voronoi cleavage veins (zero regular grid)."""
    coords = np.linspace(0.0, 1.0, n, endpoint=False, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)

    def periodic_voronoi(grid_k: int, seed: int, warp_amp: float) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        rng = np.random.default_rng(seed)
        jitter = rng.uniform(0.12, 0.88, size=(grid_k, grid_k, 2)).astype(np.float32)
        wx = xx * grid_k + warp_amp * np.sin(2.0 * np.pi * (2.0 * xx + 3.0 * yy)) + 0.5 * warp_amp * np.cos(2.0 * np.pi * (5.0 * yy - 3.0 * xx))
        wy = yy * grid_k + warp_amp * np.cos(2.0 * np.pi * (3.0 * xx - 2.0 * yy)) + 0.5 * warp_amp * np.sin(2.0 * np.pi * (4.0 * xx + 5.0 * yy))
        cx = np.floor(wx).astype(np.int32)
        cy = np.floor(wy).astype(np.int32)
        d1 = np.full((n, n), 1e9, dtype=np.float32)
        d2 = np.full((n, n), 1e9, dtype=np.float32)
        ang_best = np.zeros((n, n), dtype=np.float32)
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                nx_i = (cx + ox) % grid_k
                ny_i = (cy + oy) % grid_k
                dx = (cx + ox) + jitter[ny_i, nx_i, 0] - wx
                dy = (cy + oy) + jitter[ny_i, nx_i, 1] - wy
                dist2 = dx * dx + dy * dy
                better = dist2 < d1
                d2 = np.where(better, d1, np.minimum(d2, dist2))
                d1 = np.where(better, dist2, d1)
                ang_best = np.where(better, np.arctan2(dy, dx), ang_best)
        return np.sqrt(d1), np.sqrt(d2), ang_best

    # Organic 6-fold crystal star dendrites inside warped cells (zero rectilinear grid!)
    r1_a, r2_a, ang_a = periodic_voronoi(7, 20261201, 0.28)
    star6 = np.abs(np.cos(3.0 * ang_a + 1.8 * r1_a)) ** 6.0
    sub_barbs = np.abs(np.cos(12.0 * ang_a - 5.0 * r1_a)) ** 4.0
    dendrite = np.clip((star6 * 0.75 + sub_barbs * 0.35) * np.exp(-r1_a * 1.45), 0.0, 1.0)

    # Sharp conchoidal & cellular cleavage crack network across two octaves
    c1_a, c2_a, _ = periodic_voronoi(9, 20261204, 0.22)
    c1_b, c2_b, _ = periodic_voronoi(18, 20261209, 0.18)
    crack_major = (1.0 - np.clip((c2_a - c1_a) / 0.14, 0.0, 1.0)) ** 1.8
    crack_minor = (1.0 - np.clip((c2_b - c1_b) / 0.12, 0.0, 1.0)) ** 2.2
    cleavage = np.clip(crack_major * 0.78 + crack_minor * 0.42, 0.0, 1.0)
    return dendrite, cleavage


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
    parser.add_argument("--concept-a", required=True)
    parser.add_argument("--concept-b", required=True)
    parser.add_argument("--raw-frost", required=True)
    # Blender passes its own args before '--'
    import sys
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    args = parser.parse_args(argv)

    # 1. Export clean 1920x1080 concept target PNGs
    rgb_a = load_and_resize_via_bpy(Path(args.concept_a), 1920, 1080)
    write_png_rgb8(
        EVIDENCE_DIR / "concept_target_a_canal_freeze.png",
        np.rint(np.clip(rgb_a * 255.0, 0, 255)).astype(np.uint8),
    )

    rgb_b = load_and_resize_via_bpy(Path(args.concept_b), 1920, 1080)
    write_png_rgb8(
        EVIDENCE_DIR / "concept_target_b_crest_and_lance.png",
        np.rint(np.clip(rgb_b * 255.0, 0, 255)).astype(np.uint8),
    )

    # 2. Load raw grayscale frost/fissure sheet at POT 1024x1024
    raw_rgb = load_and_resize_via_bpy(Path(args.raw_frost), 1024, 1024)
    write_png_rgb8(
        EVIDENCE_DIR / "raw_frost_fissure_sheet.png",
        np.rint(np.clip(raw_rgb * 255.0, 0, 255)).astype(np.uint8),
    )

    lum = 0.299 * raw_rgb[:, :, 0] + 0.587 * raw_rgb[:, :, 1] + 0.114 * raw_rgb[:, :, 2]
    seamless_facet = make_seamless_toroidal(lum)
    dendrite, cleavage = build_dendrite_and_cleavage(1024)

    # Combine raw painterly frost ridges into dendrite & cleavage for hand-painted character!
    high_frost = np.clip((seamless_facet - 0.58) / 0.42, 0.0, 1.0)
    deep_fissure = np.clip((0.35 - seamless_facet) / 0.35, 0.0, 1.0)
    packed_g = np.clip(dendrite * 0.72 + high_frost * 0.48, 0.0, 1.0)
    packed_b = np.clip(cleavage * 0.68 + deep_fissure * 0.52, 0.0, 1.0)

    packed_rgb8 = np.rint(
        np.clip(np.stack([seamless_facet, packed_g, packed_b], axis=-1) * 255.0, 0.0, 255.0)
    ).astype(np.uint8)
    write_png_rgb8(TEX_DIR / "ice_v2_frost_fissure_packed.png", packed_rgb8)

    composite_height = np.clip(seamless_facet * 0.72 + packed_g * 0.18 - packed_b * 0.24, 0.0, 1.0)
    normal_rgb8 = height_to_normal_rgb8(composite_height, strength=4.2)
    write_png_rgb8(TEX_DIR / "ice_v2_facet_normal.png", normal_rgb8)

    print("ICE_V2_TEXTURES_OK 1024x1024 POT generated")


if __name__ == "__main__":
    main()
