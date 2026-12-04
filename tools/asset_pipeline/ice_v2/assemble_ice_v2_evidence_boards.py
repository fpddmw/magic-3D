#!/usr/bin/env python3
"""Assemble Stage 4 side-by-side comparison & sequence boards from native 1080p Metal captures.

Runs via headless Blender 4.5 Python (bpy + numpy, zero external dependencies).
Outputs to docs/art_assets/evidence/gs1_ice_v2/:
  - 01a_compare_target_vs_metal_canal.png
  - 01b_compare_target_vs_metal_crest_lance.png
  - 02_quad_lit_gray_noglow_clay.png
  - 03_canal_continuous_and_bearing_seq.png
  - 04_crest_and_lance_sequences.png
"""

from __future__ import annotations

from pathlib import Path
import struct
import zlib

import bpy
import numpy as np


ROOT = Path(__file__).resolve().parents[3]
EVID = ROOT / "docs/art_assets/evidence/gs1_ice_v2"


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


def load_rgb8(path: Path, w: int, h: int) -> np.ndarray:
    img = bpy.data.images.load(str(path), check_existing=False)
    if img.size[0] != w or img.size[1] != h:
        img.scale(w, h)
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    rgba = np.flipud(buf.reshape((h, w, 4)))
    return np.rint(np.clip(rgba[:, :, :3] * 255.0, 0, 255)).astype(np.uint8)


def side_by_side(left_p: Path, right_p: Path, out_p: Path, tile_w: int = 1280, tile_h: int = 720) -> None:
    l_img = load_rgb8(left_p, tile_w, tile_h)
    r_img = load_rgb8(right_p, tile_w, tile_h)
    div = np.full((tile_h, 10, 3), 24, dtype=np.uint8)
    out = np.concatenate([l_img, div, r_img], axis=1)
    write_png_rgb8(out_p, out)


def grid_2x2(paths: list[Path], out_p: Path, tile_w: int = 960, tile_h: int = 540) -> None:
    tiles = [load_rgb8(p, tile_w, tile_h) for p in paths]
    div_v = np.full((tile_h, 8, 3), 22, dtype=np.uint8)
    r0 = np.concatenate([tiles[0], div_v, tiles[1]], axis=1)
    r1 = np.concatenate([tiles[2], div_v, tiles[3]], axis=1)
    div_h = np.full((8, r0.shape[1], 3), 22, dtype=np.uint8)
    write_png_rgb8(out_p, np.concatenate([r0, div_h, r1], axis=0))


def grid_2x3(paths: list[Path], out_p: Path, tile_w: int = 800, tile_h: int = 450) -> None:
    tiles = [load_rgb8(p, tile_w, tile_h) for p in paths]
    div_v = np.full((tile_h, 8, 3), 22, dtype=np.uint8)
    r0 = np.concatenate([tiles[0], div_v, tiles[1], div_v, tiles[2]], axis=1)
    r1 = np.concatenate([tiles[3], div_v, tiles[4], div_v, tiles[5]], axis=1)
    div_h = np.full((8, r0.shape[1], 3), 22, dtype=np.uint8)
    write_png_rgb8(out_p, np.concatenate([r0, div_h, r1], axis=0))


def main() -> None:
    side_by_side(
        EVID / "concept_target_a_canal_freeze.png",
        EVID / "raw_shot_a_canal_freeze_punch.png",
        EVID / "01a_compare_target_vs_metal_canal.png",
    )
    side_by_side(
        EVID / "concept_target_b_crest_and_lance.png",
        EVID / "raw_shot_b_crest_and_lance.png",
        EVID / "01b_compare_target_vs_metal_crest_lance.png",
    )
    grid_2x2(
        [
            EVID / "raw_view_0_lit.png",
            EVID / "raw_view_1_grayscale.png",
            EVID / "raw_view_2_noglow.png",
            EVID / "raw_view_3_clay.png",
        ],
        EVID / "02_quad_lit_gray_noglow_clay.png",
    )
    grid_2x3(
        [
            EVID / "seq_c1_thin_dendrite.png",
            EVID / "seq_c2_shore_bridge.png",
            EVID / "seq_c3_full_11m_and_caps.png",
            EVID / "seq_c4_aura_no_cast_id.png",
            EVID / "seq_c5_knight_punch_thin.png",
            EVID / "seq_c6_knight_walk_thick.png",
        ],
        EVID / "03_canal_continuous_and_bearing_seq.png",
    )
    grid_2x3(
        [
            EVID / "seq_s1_crest_erupting.png",
            EVID / "seq_s2_crest_water_dry_cap.png",
            EVID / "seq_s3_crest_c10_smash.png",
            EVID / "seq_s4_lance_condense.png",
            EVID / "seq_s5_lance_launch_c10.png",
            EVID / "seq_s6_lance_c09_drop.png",
        ],
        EVID / "04_crest_and_lance_sequences.png",
    )
    grid_2x3(
        [
            EVID / "closeup_f1_crest_hit1_shoulder.png",
            EVID / "closeup_f2_crest_hit2_prow.png",
            EVID / "closeup_f3_canal_star_a.png",
            EVID / "closeup_f4_canal_star_b.png",
            EVID / "closeup_f5_lance_pillar_shatter.png",
            EVID / "closeup_f6_grayscale_surface1.png",
        ],
        EVID / "05_natural_fracture_closeup_proof.png",
        tile_w=960,
        tile_h=540,
    )
    grid_2x2(
        [
            EVID / "wave_p1_zero_wind_mirror.png",
            EVID / "wave_p2_gale_8mps_lee_and_cloak.png",
            EVID / "wave_p3_plunge_reflection_ice_block.png",
            EVID / "wave_p4_lance_skim_and_wading_wake.png",
        ],
        EVID / "06_water_wave_coupling_proof.png",
        tile_w=960,
        tile_h=540,
    )
    print("ASSEMBLED_ALL_7_EVIDENCE_BOARDS_OK")


if __name__ == "__main__":
    main()
