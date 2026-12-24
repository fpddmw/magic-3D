"""Paired high / direct / reconstructed plates. The low player has no VDB input."""

import argparse
import json

import cv2
import numpy as np
import objc
from cinema import CASES, EVIDENCE, TITLE, Sheet, join, movie, save_print
from plates import film
from pyramid import LowPlayer
from studio import DATA, Bake, Inspect


class Error:
    """Accumulate the absolute difference of images and frame differences separately."""

    def __init__(self):
        self.values = np.zeros((2, 4), "d")
        self.previous = None

    def add(self, triple):
        current = np.stack([cv2.cvtColor(v, cv2.COLOR_RGB2GRAY) for v in triple]).astype("h")
        for j, planes in enumerate(
            [current, current - self.previous if self.previous is not None else None]
        ):
            if planes is None:
                continue
            ref, direct, restored = planes
            self.values[j] += np.abs(np.stack([ref, direct - ref, restored - ref, restored])).sum(
                (1, 2)
            )
        self.previous = current

    def report(self, comparison="direct"):
        return dict(
            zip(
                ("image", "change"),
                [
                    {
                        comparison: float(b / a),
                        "recovered": float(c / a),
                        "strength_ratio": float(d / a),
                    }
                    for a, b, c, d in self.values
                ],
            )
        )


def process(case, still, region=None, compact=False):
    original = Bake(case)
    factors = (4,) if compact else (4, 8)
    players = [LowPlayer(original.path / f"block_{factor}") for factor in factors]
    name = "compact" if compact else "detail" if region else "comparison"
    out = original.path / (name + ".mp4")
    first, last = 1, original.frames
    if region:
        # The edit selects a fixed window and time interval. History still starts at frame 1.
        x, y, first, last = region
        if not 1 <= first <= still <= last <= original.frames:
            raise ValueError(region)
    label = f"F-B  /  {1 + CASES.index(original.kind):02d}"
    frustum = (x, y, 1920, 1080) if region else None
    lens = Inspect(original, (360, 640), frustum)
    if compact:
        base = players[0]
        single = base.lift.gpu.texture(base.size)
        wide = Inspect(original, (360, 640))
        sheet = Sheet(
            label,
            TITLE[original.kind] + "    ·    同一粗场，两种成本",
            ["原体积", "单次重建 · 仅当前分布", "连续重建 · 回溯和三轮校正"],
            ["全画幅", "1080p 原尺寸局部"],
            f"每边 ÷ 4    /    {base.pitch * 4 * 100:.1f} cm     ·     两种重建使用同一份粗数据     ·     单次重建不读取速度、历史或下一帧",
        )
    else:
        subtitle = TITLE[original.kind] + ("    ·    1080p 原尺寸局部" if region else "")
        sheet = Sheet(
            label,
            subtitle,
            ["原体积", "粗格均值 · 三线性放大", "格内分布与运动 · 连续重建"],
            [
                f"每边 ÷ {g.lift.factor}     /     {g.pitch * g.lift.factor * 100:.1f} cm"
                for g in players
            ],
            f"原格距 {original.pitch * 100:.2f} cm     ·     同一时刻、机位和曝光     ·     关闭场景光、辉光和火星     ·     重建只读当前粗数据与上一步重建",
            reference=f"原格距   /   {original.pitch * 100:.2f} cm",
        )

    def develop(camera, texture):
        return film(camera.plate(tex=texture, clay=False), glare=False)

    errors = [Error(), Error()]
    with movie(out, sheet.size) as encode:
        for k in range(1, (original.frames if compact else last) + 1):
            with objc.autorelease_pool():
                pairs = [p.advance() for p in players]
                if compact:
                    body = base.lift.low.spatial(single)
                    textures = [lens.tex, body, pairs[0][1]]
                elif k < first:
                    continue
                # Compare with the original only after the low decoders have finished.
                lens.gpu.upload(lens.tex, original.read(k, False)[0])
                if compact:
                    scene = [develop(wide, t) for t in textures]
                    errors[0].add(scene)
                    if not first <= k <= last:
                        continue
                    close = [develop(lens, t) for t in textures]
                    errors[1].add(close)
                    rows = [scene, close]
                else:
                    ref = develop(lens, lens.tex)
                    rows = []
                    for error, pair in zip(errors, pairs):
                        row = [ref] + [develop(lens, texture) for texture in pair]
                        error.add(row)
                        rows.append(row)
                a = sheet.compose(rows, k, original.frames)
                encode(a)
                if k == still:
                    save_print(original.path / (name + ".jpg"), a)
            if k % 60 == 0:
                print(case, k, flush=True)
    if compact:
        report = {title: e.report("spatial") for title, e in zip(("full", "crop"), errors)}
        (original.path / "compact.json").write_text(json.dumps(report, indent=2))
    if region:
        return out
    summary = {}
    for p, e in zip(players, errors):
        summary[p.lift.factor] = dict(
            dims=p.lift.low.size,
            pitch=p.pitch * p.lift.factor,
            startup_ms=p.times[0],
            timings_ms=np.percentile(p.times[1:], [50, 95]).tolist(),
            **e.report(),
        )
    (original.path / "loss.json").write_text(json.dumps(summary, indent=2, default=int))
    return out


def optical_scale(case, still, region):
    """Use one common expansion, then vary only the number of viewing rays."""
    from pyramid import Packet
    from studio import GPU, HERE

    source = Bake(case)
    x, y, first, last = region
    if not (0 <= x <= 1280 and 0 <= y <= 720 and 1 <= first <= still <= last <= source.frames):
        raise ValueError(region)
    folder = source.path / "block_4"
    header = json.loads((folder / "layout.json").read_text())
    gpu = GPU(HERE / "recover.metal")
    data = Packet(gpu, header["size"], header["factor"], header["interior"])
    body = gpu.texture(data.fine)
    full = Inspect(source, (1080, 1920))
    half = Inspect(source, (540, 960))
    caption = f"F-B  /  {1 + CASES.index(source.kind):02d}"
    sheet = Sheet(
        caption,
        TITLE[source.kind] + "    ·    屏幕分辨率",
        ["原体积    ·    1080p", "单次重建    ·    1080p", "单次重建    ·    540p"],
        ["全画幅", "1080p 同位置局部"],
        "中、右两栏共用每边 ÷ 4 的单次重建体积     ·     同样的光学与步长     ·     右栏在线性光下双线性放大两倍",
    )
    errors = Error()
    with movie(source.path / "pixels.mp4", sheet.size, 14) as write:
        for k in range(first, last + 1):
            with objc.autorelease_pool():
                data.load(folder, k)
                data.spatial(body)
                # The central and right panels have no access to the reference.
                centre = film(full.plate(tex=body, clay=False), False)
                small = half.plate(tex=body, clay=False)
                right = film(cv2.resize(small, (1920, 1080), interpolation=cv2.INTER_LINEAR), False)
                left = film(full.plate(source.read(k, False)[0], clay=False), False)
                panels = [left, centre, right]
                wide = [cv2.resize(a, (640, 360), interpolation=cv2.INTER_AREA) for a in panels]
                detail = [a[y : y + 360, x : x + 640] for a in panels]
                errors.add(detail)
                frame = sheet.compose([wide, detail], k, source.frames)
                write(frame)
                if k == still:
                    save_print(source.path / "pixels.jpg", frame)
    scores = errors.report("full")
    for observation in scores.values():
        observation["half"] = observation.pop("recovered")
    (source.path / "pixels.json").write_text(json.dumps(scores, indent=2))
    print(case, "pixels", flush=True)


def orbit(case):
    """Novel views after reconstruction, with no frame-to-frame image reprojection."""
    import math

    from cinema import Pair
    from layout import frame_camera

    original = Bake(case)
    player = LowPlayer(original.path / "block_4")
    image_size = (540, 960)
    ref = Inspect(original, image_size)
    candidate = Inspect(player, image_size)
    _, at, width = frame_camera(original.kind)
    page = Pair(
        original.kind,
        "原体积",
        "每边 ÷ 4     ·     仅从粗格重建",
        "两侧同步转动机位     ·     重建发生在转动之前     ·     无屏幕历史、场景光或辉光",
    )

    def camera(u):
        yaw = -1.26 + 2.45 * u
        altitude = 0.18 + 0.225 * math.sin(math.pi * u)
        h = math.cos(altitude)
        radial = np.array([math.sin(yaw) * h, -math.cos(yaw) * h, math.sin(altitude)])
        return np.array(at) + width * 1.53 * radial, at, width * 1.09

    with movie(original.path / "orbit.mp4", page.size) as send:
        for k in range(1, player.frames + 1):
            with objc.autorelease_pool():
                _, body = player.advance()
                view = camera((k - 1) / (player.frames - 1))
                other = candidate.plate(tex=body, clay=False, view=view)
                raw = ref.plate(original.read(k, False)[0], clay=False, view=view)
                send(page.compose(film(raw, False), film(other, False), k, player.frames))
            if k % 80 == 0:
                print(case, k, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("inputs", nargs="+", help="source directory@still, in edit order")
    parser.set_defaults(mode="comparison")
    presentation = parser.add_mutually_exclusive_group()
    for mode, description in (
        ("orbit", "paired side to side camera move"),
        ("detail", "matched 640 × 360 crop"),
        ("compact", "single pass and continuous reconstruction"),
        ("pixels", "same single-pass volume at two screen resolutions"),
    ):
        note = "" if mode == "orbit" else ", append @x,y,first,last"
        presentation.add_argument(
            "--" + mode, dest="mode", action="store_const", const=mode, help=description + note
        )
    parser.add_argument("--join", action="store_true", help="assemble completed clips")
    args = parser.parse_args()
    if args.join:
        from shutil import copyfile

        outputs = [DATA / name for name in args.inputs]
        EVIDENCE.mkdir(exist_ok=True, parents=True)
        if args.mode != "orbit":
            for folder in outputs:
                dest = f"{Bake(folder).kind}-{args.mode}.jpg"
                copyfile(folder / (args.mode + ".jpg"), EVIDENCE / dest)
        join([folder / (args.mode + ".mp4") for folder in outputs], EVIDENCE / (args.mode + ".mp4"))
    else:
        for item in args.inputs:
            if args.mode == "orbit":
                orbit(item)
                continue
            name, frame, *extra = item.split("@")
            if len(extra) != int(args.mode != "comparison"):
                parser.error("append @x,y,first,last only for --detail, --compact or --pixels")
            region = list(map(int, extra[0].split(","))) if extra else None
            if args.mode == "pixels":
                optical_scale(name, int(frame), region)
            else:
                process(name, int(frame), region, args.mode == "compact")
