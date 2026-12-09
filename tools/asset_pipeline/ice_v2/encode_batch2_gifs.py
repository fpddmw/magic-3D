#!/usr/bin/env python3
"""Pure NumPy GIF89a median-cut quantizer + LZW encoder for Batch 2 dynamic evidence GIFs.
Run with Blender's Python 3.11 (which includes NumPy). Reads raw RGB24 frames written by Godot.
"""

from __future__ import annotations

import json
from pathlib import Path
import struct
import sys

import numpy as np


def read_rgb24_file(path: Path, width: int, height: int) -> np.ndarray:
    data = path.read_bytes()
    arr = np.frombuffer(data, dtype=np.uint8)
    return arr.reshape((height, width, 3))


def downsample_box2(img: np.ndarray, factor: int = 2) -> np.ndarray:
    h, w, _c = img.shape
    nh = h // factor
    nw = w // factor
    trimmed = img[: nh * factor, : nw * factor, :3]
    return trimmed.reshape(nh, factor, nw, factor, 3).mean(axis=(1, 3)).astype(np.uint8)


def build_mediancut_palette(frames: list[np.ndarray], n_colors: int = 256) -> np.ndarray:
    samples = np.concatenate([f[::2, ::2].reshape(-1, 3) for f in frames], axis=0)
    if len(samples) > 120_000:
        step = max(1, len(samples) // 120_000)
        samples = samples[::step]

    buckets: list[np.ndarray] = [samples]
    while len(buckets) < n_colors:
        # Split the bucket with largest color channel range
        best_idx = -1
        best_range = -1
        best_ch = 0
        for idx, b in enumerate(buckets):
            if len(b) < 2:
                continue
            ranges = b.max(axis=0).astype(np.int32) - b.min(axis=0).astype(np.int32)
            ch = int(np.argmax(ranges))
            r = int(ranges[ch])
            if r > best_range:
                best_range = r
                best_idx = idx
                best_ch = ch
        if best_idx < 0 or best_range <= 0:
            break
        b = buckets.pop(best_idx)
        order = np.argsort(b[:, best_ch], kind="mergesort")
        b_sorted = b[order]
        mid = len(b_sorted) // 2
        buckets.append(b_sorted[:mid])
        buckets.append(b_sorted[mid:])

    pal = np.zeros((n_colors, 3), dtype=np.uint8)
    for i, b in enumerate(buckets[:n_colors]):
        pal[i] = np.rint(b.mean(axis=0)).astype(np.uint8)
    return pal


def quantize_frames(frames: list[np.ndarray], palette: np.ndarray) -> list[np.ndarray]:
    # Build 5-5-5 bit LUT (32768 entries) -> O(1) per-pixel lookup across all frames!
    r_lut = (np.arange(32, dtype=np.int32) * 255 + 15) // 31
    g_lut = (np.arange(32, dtype=np.int32) * 255 + 15) // 31
    b_lut = (np.arange(32, dtype=np.int32) * 255 + 15) // 31
    rr, gg, bb = np.meshgrid(r_lut, g_lut, b_lut, indexing="ij")
    grid_pts = np.stack([rr, gg, bb], axis=-1).reshape(-1, 3)  # (32768, 3)
    pal_i = palette.astype(np.int32)

    lut = np.empty(32768, dtype=np.uint8)
    for start in range(0, 32768, 4096):
        chunk = grid_pts[start : start + 4096]
        diff = chunk[:, None, :] - pal_i[None, :, :]
        dist2 = np.sum(diff * diff, axis=2)
        lut[start : start + 4096] = np.argmin(dist2, axis=1).astype(np.uint8)

    out: list[np.ndarray] = []
    for f in frames:
        q = f.astype(np.int32) >> 3
        keys = (q[:, :, 0] << 10) | (q[:, :, 1] << 5) | q[:, :, 2]
        out.append(lut[keys])
    return out


def lzw_compress(indices: bytes, min_code_size: int = 8) -> bytes:
    clear_code = 1 << min_code_size
    eoi_code = clear_code + 1
    code_size = min_code_size + 1
    next_code = eoi_code + 1
    table: dict[tuple[int, ...], int] = {(i,): i for i in range(clear_code)}

    bit_buf = 0
    bit_cnt = 0
    out = bytearray()

    def write_code(c: int, width: int) -> None:
        nonlocal bit_buf, bit_cnt
        bit_buf |= c << bit_cnt
        bit_cnt += width
        while bit_cnt >= 8:
            out.append(bit_buf & 0xFF)
            bit_buf >>= 8
            bit_cnt -= 8

    write_code(clear_code, code_size)
    if not indices:
        write_code(eoi_code, code_size)
    else:
        w = (indices[0],)
        for k in indices[1:]:
            wk = w + (k,)
            if wk in table:
                w = wk
            else:
                write_code(table[w], code_size)
                if next_code < 4096:
                    table[wk] = next_code
                    next_code += 1
                    if next_code > (1 << code_size) and code_size < 12:
                        code_size += 1
                else:
                    write_code(clear_code, code_size)
                    table = {(i,): i for i in range(clear_code)}
                    code_size = min_code_size + 1
                    next_code = eoi_code + 1
                w = (k,)
        write_code(table[w], code_size)
        write_code(eoi_code, code_size)

    if bit_cnt > 0:
        out.append(bit_buf & 0xFF)

    # Chunk into GIF sub-blocks (<= 255 bytes each)
    sub = bytearray()
    for pos in range(0, len(out), 255):
        block = out[pos : pos + 255]
        sub.append(len(block))
        sub.extend(block)
    sub.append(0)
    return bytes(sub)


def encode_gif(frames_rgb: list[np.ndarray], out_path: Path, delay_cs: int = 12) -> None:
    h, w, _c = frames_rgb[0].shape
    palette = build_mediancut_palette(frames_rgb, 256)
    idx_frames = quantize_frames(frames_rgb, palette)

    buf = bytearray()
    buf.extend(b"GIF89a")
    buf.extend(struct.pack("<HHBBB", w, h, 0xF7, 0, 0))  # 256 global palette
    buf.extend(palette.tobytes())
    # Netscape 2.0 infinite loop extension
    buf.extend(b"\x21\xFF\x0BNETSCAPE2.0\x03\x01\x00\x00\x00")

    for i, idxs in enumerate(idx_frames):
        d = delay_cs if i < len(idx_frames) - 1 else delay_cs * 3
        buf.extend(b"\x21\xF9\x04\x04" + struct.pack("<HB", d, 0) + b"\x00")
        buf.extend(struct.pack("<BHHHHB", 0x2C, 0, 0, w, h, 0x00))
        buf.append(8)  # min LZW code size
        buf.extend(lzw_compress(idxs.tobytes(), 8))

    buf.append(0x3B)  # Trailer
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(bytes(buf))
    print(f"SAVED_GIF {out_path} ({len(frames_rgb)} frames, {w}x{h}, {len(buf)//1024} KiB)", flush=True)


def main() -> None:
    manifest_path = Path(sys.argv[1])
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    src_w = int(manifest["width"])
    src_h = int(manifest["height"])
    factor = int(manifest.get("downsample", 2))
    for job in manifest["jobs"]:
        raw_frames = [downsample_box2(read_rgb24_file(Path(p), src_w, src_h), factor) for p in job["frames"]]
        encode_gif(raw_frames, Path(job["out_gif"]), int(job.get("delay_cs", 12)))


if __name__ == "__main__":
    main()
