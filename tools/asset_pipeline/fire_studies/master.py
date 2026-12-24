"""Develop the 60 fps offline motion studies and paired monochrome plates."""

import argparse
import json
from shutil import copyfile

import cv2
import numpy as np
import objc
from cinema import (
    BASE,
    CASES,
    EVIDENCE,
    MUTED,
    TEXT,
    TINT,
    TITLE,
    Pair,
    join,
    label,
    movie,
    save_print,
)
from embers import Flecks
from PIL import Image, ImageDraw
from plates import Stage, clay, film
from studio import DATA, Bake, Inspect


class Plates:
    size = (1944, 1220)

    def __init__(self, source):
        self.view = Inspect(source, (540, 960))
        self.source = source
        im = Image.new("RGB", self.size, BASE)
        d = ImageDraw.Draw(im)
        label(d, (20, 35), f"F-A  /  {CASES.index(source.kind) + 1:02d}", 23, "code", TINT)
        label(d, (207, 34), TITLE[source.kind], 28, "title")
        label(
            d,
            (303, 36),
            f"正面    /    原场积分     ·     格距 {source.pitch * 100:.2f} cm",
            22,
            "text",
            MUTED,
        )
        label(d, (26, 647), "侧面    /    原场积分", 23, "title")
        label(d, (1000, 647), "侧面    /    仅火焰光学", 23, "title")
        label(d, (1001, 35), "正面    /    布景与受光", 23, "title")
        label(d, (1915, 647), "原速   /   60 fps", 22, "text", MUTED, "rm")
        self.base = np.array(im)
        self.frame = Image.new("RGB", (286, 58), BASE)

    def show(self, tex, rgb, k):
        out = self.base.copy()
        out[70:610, 8:968] = clay(self.view.plate(tex=tex))[..., None]
        out[70:610, 976:1936] = cv2.resize(rgb, (960, 540), interpolation=cv2.INTER_AREA)
        out[673:1213, 8:968] = clay(self.view.plate(side=True, tex=tex))[..., None]
        out[673:1213, 976:1936] = film(self.view.plate(side=True, clay=False, tex=tex), False)
        d = ImageDraw.Draw(self.frame)
        d.rectangle((0, 0, *self.frame.size), BASE)
        label(d, (270, 28), f"{k:03d} / {self.source.frames:03d} F", 20, "code", TEXT, "rm")
        out[6:64, 1648:1934] = np.asarray(self.frame)
        out[-3:, : round(out.shape[1] * k / self.source.frames)] = TINT
        return out


def extent(s, field):
    # Descriptive metadata for the bake only. These bounds never crop or drive the image.
    a = field[..., 0].astype("f")
    a[a < 0.15] = 0
    weight = a.sum(dtype=np.float64)
    if not weight:
        return None
    means = []
    ranges = []
    inner = []
    for i in range(3):
        profile = np.sum(a, axis=tuple(j for j in range(3) if i != j), dtype=np.float64)
        prefix = profile.cumsum() / weight
        means.append(s.origin[i] + s.pitch * (np.arange(len(prefix)) + 0.5) @ profile / weight)
        ids = np.flatnonzero(profile)
        ranges.append((s.origin[i] + s.pitch * np.array([ids[0], ids[-1] + 1])).tolist())
        inner.append(
            (s.origin[i] + s.pitch * (np.searchsorted(prefix, [0.01, 0.99]) + [0, 1])).tolist()
        )
    return {"centre": means, "bounds": ranges, "central_98": inner, "weight": weight}


def develop(case, still):
    s = Bake(case)
    room = Stage(s, 1920)
    plates = Plates(s)
    flecks = Flecks(room, 0.107, 0.268, 28) if s.kind == "hearth" else None
    meta = []
    with (
        movie(s.path / "master.mp4", (1920, 1080), 14) as final,
        movie(s.path / "structure.mp4", plates.size) as compare,
    ):
        for k in range(1, s.frames + 1):
            with objc.autorelease_pool():
                field, drift = s.read(k, flecks is not None)
                if s.kind == "vigil":
                    room.actor(s.path / "figure" / f"caster_{k:04d}.exr")
                image, _ = room.stage(field)
                if flecks:
                    flecks.step(image, field, drift)
                rgb = film(image)
                final(rgb)
                page = plates.show(room.tex, rgb, k)
                compare(page)
                meta.append(extent(s, field))
                if k == still:
                    save_print(s.path / "hero.jpg", rgb)
                    save_print(s.path / "plate.jpg", page)
            if k % 40 == 0:
                print(s.kind, k, flush=True)
    (s.path / "span.json").write_text(json.dumps(meta))


def lit_pair(case, still):
    """Rebuild and light the right monitor from low packets alone."""
    from pyramid import LowPlayer

    original = Bake(case)
    low = LowPlayer(original.path / "block_4")
    fine_room = Stage(original, 1920)
    low_room = Stage(low, 1920, original.kind)
    sheet = Pair(
        original.kind,
        "原体积",
        "每边 ÷ 4     ·     重建体积",
        "同一机位与曝光     ·     用两侧各自的火计算受光与地面倒影     ·     均不加火星",
    )
    path = original.path
    with movie(path / "lit-pair.mp4", sheet.size, 14) as send:
        for k in range(1, low.frames + 1):
            with objc.autorelease_pool():
                _, body = low.advance()
                if original.kind == "vigil":
                    low_room.actor(path / "relit" / "figure" / f"caster_{k:04d}.exr")
                    fine_room.actor(path / "figure" / f"caster_{k:04d}.exr")
                r, _ = low_room.stage(low.lift.gpu.array(body))
                l, _ = fine_room.stage(original.read(k, False)[0])

                def scale(im):
                    return cv2.resize(film(im), (960, 540), interpolation=cv2.INTER_AREA)

                frame = sheet.compose(scale(l), scale(r), k, low.frames)
                send(frame)
                if k == still:
                    save_print(path / "lit-pair.jpg", frame)
            if k % 60 == 0:
                print(case, "relit", k, flush=True)


def publish_pairs(names):
    folders = [DATA / name for name in names]
    join([src / "lit-pair.mp4" for src in folders], EVIDENCE / "relit.mp4")
    for src in folders:
        copyfile(src / "lit-pair.jpg", EVIDENCE / (Bake(src).kind + "-relit.jpg"))


def publish(names):
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    folders = [DATA / name for name in names]
    for src in folders:
        copyfile(src / "plate.jpg", EVIDENCE / (Bake(src).kind + "-plate.jpg"))
    join([src / "master.mp4" for src in folders], EVIDENCE / "fire.mp4")
    join([src / "structure.mp4" for src in folders], EVIDENCE / "structure.mp4")
    im = Image.new("RGB", (1944, 1216), BASE)
    d = ImageDraw.Draw(im)
    for i, p in enumerate(folders):
        x = 8 + (i % 2) * 968
        y = 6 + 604 * (i // 2)
        source = Bake(p)
        label(d, (x + 15, y + 28), f"F  {i + 1:02d}", 22, "code", TINT)
        label(d, (x + 114, y + 26), TITLE[source.kind], 26, "title")
        with Image.open(p / "hero.jpg") as cut:
            im.paste(cut.resize((960, 540), Image.Resampling.LANCZOS), (x, y + 57))
    save_print(EVIDENCE / "fire.jpg", np.asarray(im))


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument(
        "clips", nargs="+", help="local source@print-frame, or completed sources for --join"
    )
    cli.add_argument("--join", action="store_true")
    cli.add_argument(
        "--pair", action="store_true", help="compare reconstructed and reference in the same set"
    )
    args = cli.parse_args()
    if args.join:
        (publish_pairs if args.pair else publish)(args.clips)
    else:
        for clip in args.clips:
            source, frame = clip.split("@")
            (lit_pair if args.pair else develop)(source, int(frame))
