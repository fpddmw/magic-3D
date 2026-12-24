"""Offline film masters. The two contact sheets use the same exposure in each row."""

import subprocess
from contextlib import contextmanager
from functools import lru_cache
from pathlib import Path

import av
import numpy as np
from imageio_ffmpeg import get_ffmpeg_exe
from PIL import Image, ImageDraw, ImageFont
from studio import DATA, ROOT

EVIDENCE = ROOT / "docs/art_assets/evidence/flame_studies"
CASES = ["hearth", "jet", "breaker", "vigil"]
TITLE = dict(zip(CASES, ["炉火", "喷涌", "横浪", "回引"]))
TINT = (251, 176, 105)
TEXT = (232, 229, 221)
MUTED = (148, 159, 176)
BASE = (13, 16, 21)


@contextmanager
def movie(path, size, crf=15):
    w, h = size
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".work.mp4")
    cmd = [
        get_ffmpeg_exe(),
        "-loglevel",
        "error",
        "-y",
        "-f",
        "rawvideo",
        "-pixel_format",
        "rgb24",
        "-s",
        f"{w}x{h}",
        "-framerate",
        "60",
        "-i",
        "-",
        "-an",
        "-c:v",
        "libx264",
        "-crf",
        str(crf),
        "-threads",
        "4",
        "-preset",
        "fast",
        "-g",
        "60",
        "-bf",
        "3",
        "-vf",
        "scale=out_color_matrix=bt709,format=yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-movflags",
        "+faststart",
        str(tmp),
    ]
    with subprocess.Popen(cmd, stdin=subprocess.PIPE) as proc:

        def send(arr):
            if arr.shape != (h, w, 3) or arr.dtype != np.uint8:
                raise ValueError((arr.shape, arr.dtype))
            proc.stdin.write(memoryview(np.ascontiguousarray(arr)).cast("B"))

        try:
            yield send
        finally:
            proc.stdin.close()
            if proc.wait() != 0:
                raise RuntimeError(tmp)
    tmp.replace(path)


def join(paths, out):
    if not all(f.is_file() for f in paths):
        raise ValueError(paths)
    manifest = DATA / (out.stem + ".txt")
    # mp4 container duration rounds to milliseconds. Use the exact frame count
    # so that clips ending at 1/3 or 2/3 ms do not perturb the next cut.
    edit = []
    for path in paths:
        with av.open(str(path)) as film:
            video = film.streams.video[0]
            if video.average_rate != 60 or not video.frames:
                raise ValueError(f"Not a 60 Hz source: {path}")
            escaped = str(path).replace("'", "'\\''")
            edit.append(f"file '{escaped}'\nduration {video.frames / 60:.9f}\n")
    manifest.write_text("".join(edit))
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            get_ffmpeg_exe(),
            "-loglevel",
            "error",
            "-y",
            "-f",
            "concat",
            "-safe",
            "0",
            "-i",
            str(manifest),
            "-c",
            "copy",
            "-movflags",
            "+faststart",
            str(out),
        ],
        check=True,
    )


@lru_cache(None)
def typeface(size, style):
    f = Path("/System/Library/Fonts")
    if style == "code":
        return ImageFont.truetype(str(f / "SFNSMono.ttf"), size)
    return ImageFont.truetype(str(f / "Hiragino Sans GB.ttc"), size, index=int(style == "title"))


def label(draw, pos, words, size=24, style="text", fill=TEXT, anchor="lm"):
    draw.text(pos, words, font=typeface(size, style), fill=fill, anchor=anchor, stroke_width=0)


def save_print(filename, array):
    filename.parent.mkdir(exist_ok=True, parents=True)
    Image.fromarray(array).save(filename, quality=95, subsampling=0, optimize=True)


class Sheet:
    # 640 px per column, with a quiet gutter. A panning camera never participates in the comparison.
    def __init__(self, code, heading, columns, tags, note, reference=None, badge="原速   /   60 fps"):
        self.size = (648 * len(columns) + 8, 994)
        w = self.size[0]
        self.panel = Image.new("RGB", self.size, BASE)
        d = ImageDraw.Draw(self.panel)
        label(d, (23, 46), code, 26, "code", TINT)
        label(d, (216, 45), heading, 31, "title")
        label(d, (w - 26, 45), badge, 24, "text", MUTED, "rm")
        d.line((22, 85, w - 22, 85), fill=(56, 61, 68))
        for i, col in enumerate(columns):
            left = 20 + 648 * i
            label(d, (left, 122), str(i + 1).zfill(2), 19, "code", TINT)
            label(d, (left + 45, 121), col, 25)
        for top, tag in zip([155, 544], tags):
            for i in range(len(columns)):
                left = 8 + 648 * i
                d.rectangle((left, top, left + 639, top + 359), fill=(0, 0, 0))
        self.labels = []
        for tag in tags + ([reference] if reference else []):
            im = Image.new("RGBA", (640, 39))
            label(ImageDraw.Draw(im), (16, 20), tag, 18, "text", MUTED)
            self.labels.append(np.asarray(im))
        label(d, (25, 952), note, 21, "text", MUTED)
        self.page = np.array(self.panel)
        self.status = Image.new("RGB", (260, 58), BASE)

    def compose(self, rows, k, total):
        out = self.page.copy()
        for j, (top, images) in enumerate(zip([155, 544], rows)):
            for col, image in enumerate(images):
                tag = self.labels[2 if col == 0 and len(self.labels) == 3 else j]
                left = 8 + col * 648
                if image.ndim == 2:
                    image = image[..., None]
                buffer = out[top : top + 360, left : left + 640]
                buffer[:] = image
                opacity = tag[..., 3:4].astype("f") / 255.0
                buffer[:39] = (buffer[:39] * (1.0 - opacity) + tag[..., :3] * opacity).astype("uint8")
        d = ImageDraw.Draw(self.status)
        d.rectangle((0, 0, 260, 58), BASE)
        label(d, (248, 29), f"{k:03d} / {total:03d} F", 20, "code", TEXT, "rm")
        out[924:982, -272:-12] = np.asarray(self.status)
        out[-3:, : round(out.shape[1] * k / total)] = TINT
        return out


class Pair:
    """Two uncropped 16:9 monitors. Every pixel of both frames is inside the matte."""

    size = (1944, 684)

    def __init__(self, kind, left, right, note):
        page = Image.new("RGB", self.size, BASE)
        d = ImageDraw.Draw(page)
        label(d, (26, 37), f"F-B  /  {1 + CASES.index(kind):02d}", 25, "code", TINT)
        label(d, (205, 37), TITLE[kind] + "     ·     " + left, 28, "title")
        label(d, (990, 37), right, 28, "title")
        label(d, (1918, 37), "原速   /   60 fps", 22, "text", MUTED, "rm")
        label(d, (26, 649), note, 21, "text", MUTED)
        self.pixels = np.array(page)

    def compose(self, left, right, k, total):
        self.pixels[72:612, 8:968] = left
        self.pixels[72:612, 976:1936] = right
        self.pixels[-3:, : round(self.pixels.shape[1] * k / total)] = TINT
        return self.pixels


def bands(source, line, frame):
    """A single row across time, sampled from the upper panels of the edited movie."""
    if not 39 <= line < 360:
        raise ValueError("Choose a row inside the image, below the caption")

    rows = []
    aside = None
    with av.open(str(source / "comparison.mp4")) as clip:
        clip.streams.video[0].thread_type = "AUTO"
        for k, item in enumerate(clip.decode(video=0), 1):
            rgb = item.to_ndarray(format="rgb24")
            y = 155 + line
            rows.append(np.vstack([rgb[y, 8 + 648 * j : 648 * (j + 1)] for j in range(3)]))
            if k == frame:
                aside = rgb[155:515, 8:648].copy()
    if aside is None:
        raise ValueError(f"Missing frame {frame}")
    return Image.fromarray(aside), np.array(rows)


def motion_print(takes, output):
    cuts = [(*info, *bands(DATA / info[1], *info[2:])) for info in takes]
    height = 179 + sum(max(263, len(rows) + 20) for *_, rows in cuts) + 75
    page = Image.new("RGB", (2376, height), BASE)
    pen = ImageDraw.Draw(page)

    def write(x, y, text, size=26, colour=TEXT, style="text", anchor="lm"):
        label(pen, (x, y), text, size, style, colour, anchor)

    write(25, 51, "F-B", 34, TINT, "code")
    write(145, 49, "火焰经过同一条线时，哪些运动被保留了？", 37, TEXT, "title")
    write(
        2346,
        53,
        "每边降至 1/4      ·      60 帧 / 秒      ·      时间自上而下",
        26,
        MUTED,
        "text",
        "rm",
    )
    pen.line((24, 95, 2350, 95), fill=(49, 56, 65), width=2)
    write(26, 136, "取样位置", 25, MUTED)
    for i, name in enumerate(("原体积", "粗格均值放大", "格内分布与运动重建")):
        x = 394 + 660 * i
        write(x, 134, f"{i + 1:02d}", 23, TINT, "code")
        write(x + 52, 134, name, 27)
    k = 179
    for title, _, row, key, src, data in cuts:
        span = max(len(data), 243)
        y = k + (span - len(data)) // 2
        left = 25
        centre = k + span // 2
        write(left, centre - 102, title, 26, TEXT, "title")
        write(left + 323, centre - 101, f"{len(data) / 60:.2f} s", 22, MUTED, "code", "rm")
        image = src.resize((324, 182), Image.Resampling.LANCZOS)
        page.paste(image, (left, centre - 74))
        b = centre - 74 + (row * 182) // 360
        for x in range(left, left + 324, 18):
            pen.line((x, b, x + 7, b), fill=(141, 215, 240), width=2)
        for j in range(3):
            x = 394 + 660 * j
            page.paste(Image.fromarray(data[:, j * 640 : (j + 1) * 640]), (x, y))
            for dt in range(0, len(data), 60):
                pen.line((x - 10, y + dt, x - 3, y + dt), fill=(110, 132, 154), width=2)
            for mark in (x - 7, x + 641):
                pen.line((mark, y + key - 1, mark + 6, y + key - 1), fill=TINT, width=3)
        k += span + 20
    pen.line((24, k, 2352, k), fill=(49, 56, 65))
    write(
        26,
        k + 34,
        "蓝虚线标出取样行。每帧取这一行，从上往下依次排开。短刻度间隔一秒，橙色标出左侧所示时刻。",
        23,
        MUTED,
    )
    save_print(output, np.asarray(page))


if __name__ == "__main__":
    import argparse

    from studio import Bake

    parser = argparse.ArgumentParser()
    parser.add_argument("clips", nargs="+", help="source@frame@scanline in the 640 × 360 comparison")
    selected = []
    for entry in parser.parse_args().clips:
        name, k, row = entry.split("@")
        selected.append((TITLE[Bake(name).kind], name, int(row), int(k)))
    motion_print(selected, EVIDENCE / "motion.jpg")
