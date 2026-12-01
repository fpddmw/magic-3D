"""Slice the signed 16:9 turnaround sheets into centered 1024x1024 RGBA cutouts.

Usage:
    python3 tools/asset_pipeline/slice_character_views.py
"""

from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
CONCEPTS = ROOT / "game/assets/character_concepts"
VIEWS = CONCEPTS / "views"

SHEETS = {
    CONCEPTS / "mage_turnaround_v1.jpg": [
        "mage_front.png",
        "mage_side.png",
        "mage_back.png",
        "mage_staff.png",
    ],
    CONCEPTS / "stone_knight_turnaround_v1.jpg": [
        "knight_front.png",
        "knight_side.png",
        "knight_back.png",
        "knight_sword.png",
    ],
}


def compute_foreground_mask(rgb: np.ndarray, bg_thresh: float = 16.0) -> np.ndarray:
    """Detect foreground via border flood-fill + interior flat-grey hole cleanup."""
    h, w, _ = rgb.shape
    borders = np.concatenate(
        [rgb[:12, :12], rgb[:12, -12:], rgb[-12:, :12], rgb[-12:, -12:]], axis=0
    ).reshape(-1, 3)
    bg_rgb = borders.mean(axis=0)
    dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)

    # Local contrast detects flat uniform grey patches even inside closed loops (e.g. staff cradle).
    gx = np.abs(np.diff(rgb, axis=1, prepend=rgb[:, :1, :])).max(axis=2)
    gy = np.abs(np.diff(rgb, axis=0, prepend=rgb[:1, :, :])).max(axis=2)
    flat = np.maximum(gx, gy) < 3.5

    candidate_bg = dist < bg_thresh
    visited = np.zeros((h, w), dtype=bool)
    q = deque()

    for x in range(w):
        for y in (0, h - 1):
            if candidate_bg[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if candidate_bg[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and candidate_bg[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    # Also remove very flat enclosed background pockets (e.g. inside staff top loop or underarm gaps)
    # that tightly match bg_rgb and have near-zero brushwork texture.
    enclosed_flat_bg = (dist < 6.5) & flat
    bg_mask = visited | enclosed_flat_bg
    return (~bg_mask).astype(np.uint8) * 255


def find_four_x_bands(fg_mask: np.ndarray) -> list[tuple[int, int]]:
    col_has_fg = (fg_mask > 0).sum(axis=0) > 6
    bands: list[tuple[int, int]] = []
    in_band = False
    start = 0
    for x, active in enumerate(col_has_fg):
        if active and not in_band:
            in_band = True
            start = x
        elif not active and in_band:
            if x - start > 15:
                bands.append((start, x))
            in_band = False
    if in_band and len(col_has_fg) - start > 15:
        bands.append((start, len(col_has_fg)))

    # Merge accidental tiny horizontal splits inside one figure if > 4 bands found.
    while len(bands) > 4:
        gaps = [bands[i + 1][0] - bands[i][1] for i in range(len(bands) - 1)]
        idx = int(np.argmin(gaps))
        bands[idx : idx + 2] = [(bands[idx][0], bands[idx + 1][1])]
    if len(bands) != 4:
        raise RuntimeError(f"Expected 4 X-bands, got {len(bands)}: {bands}")
    return bands


def slice_and_save() -> list[Path]:
    VIEWS.mkdir(parents=True, exist_ok=True)
    saved: list[Path] = []
    grid_tiles: list[Image.Image] = []

    for sheet_path, names in SHEETS.items():
        img = Image.open(sheet_path).convert("RGB")
        rgb = np.asarray(img, dtype=np.float32)
        fg_u8 = compute_foreground_mask(rgb)
        bands = find_four_x_bands(fg_u8)

        # Clean alpha halo lightly via slight blur on edge alpha only.
        alpha_img = Image.fromarray(fg_u8, mode="L").filter(ImageFilter.GaussianBlur(0.6))
        alpha_arr = np.asarray(alpha_img, dtype=np.uint8)
        alpha_arr = np.where(fg_u8 > 0, np.maximum(alpha_arr, 235), np.minimum(alpha_arr, 90))
        rgba = np.dstack([np.asarray(img, dtype=np.uint8), alpha_arr])

        for (x0, x1), out_name in zip(bands, names):
            pad = 8
            sx0 = max(0, x0 - pad)
            sx1 = min(rgb.shape[1], x1 + pad)
            sub_alpha = alpha_arr[:, sx0:sx1]
            ys, xs = np.where(sub_alpha > 20)
            y0, y1 = max(0, int(ys.min()) - pad), min(rgb.shape[0], int(ys.max()) + pad + 1)
            cx0, cx1 = sx0 + int(xs.min()), sx0 + int(xs.max()) + 1
            cx0 = max(0, cx0 - pad)
            cx1 = min(rgb.shape[1], cx1 + pad)

            crop = Image.fromarray(rgba[y0:y1, cx0:cx1], mode="RGBA")
            cw, ch = crop.size
            target_span = int(1024 * 0.84)
            scale = min(target_span / cw, target_span / ch)
            nw, nh = max(1, round(cw * scale)), max(1, round(ch * scale))
            resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)

            canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
            ox = (1024 - nw) // 2
            oy = (1024 - nh) // 2
            canvas.paste(resized, (ox, oy), resized)

            out_path = VIEWS / out_name
            canvas.save(out_path)
            saved.append(out_path)
            print(f"Saved {out_path.relative_to(ROOT)} (crop {cw}x{ch} -> {nw}x{nh})")
            grid_tiles.append(canvas)

    # Render checkerboard 2x4 verification board.
    tile_sz = 384
    board = Image.new("RGB", (tile_sz * 4, tile_sz * 2), (180, 180, 180))
    yy, xx = np.mgrid[0:tile_sz, 0:tile_sz]
    checker = (((xx // 24) + (yy // 24)) % 2) * 32 + 160
    checker_rgb = np.stack([checker, checker, checker], axis=-1).astype(np.uint8)
    checker_img = Image.fromarray(checker_rgb, mode="RGB")

    for idx, rgba_tile in enumerate(grid_tiles):
        r, c = divmod(idx, 4)
        thumb = rgba_tile.resize((tile_sz, tile_sz), Image.Resampling.LANCZOS)
        cell = checker_img.copy()
        cell.paste(thumb, (0, 0), thumb)
        board.paste(cell, (c * tile_sz, r * tile_sz))

    verify_path = VIEWS / "cutout_verify.jpg"
    board.save(verify_path, quality=92)
    print(f"Saved {verify_path.relative_to(ROOT)}")
    return saved


if __name__ == "__main__":
    slice_and_save()
