"""Build the Batch 1 contact sheets and audit from the actual gate captures.

Run wa_b1_gate.py both headless and with --capture before packaging. Baseline
regression logs and free-running timing logs are described in the evidence report.
Requires FFmpeg, Pillow and NumPy. Set WA_B1_FONT to a CJK font on other platforms.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

from ld_hall_rebake import rebake
from wa_b1_gate import ROOT, TAKES, WORK

OUT = ROOT / "docs/art_assets/evidence/wa_b1"
MOVIES = {
    "s1_ice_shared": ["block", "direct", "panel"],
    "s2_f03_ice": ["graze", "direct", "release"],
    "s2_f03_pressure": ["pressure"],
    "s2_f03_optical": ["optical"],
    "s2_f04_pressure": ["ring"],
}
FONT = os.getenv("WA_B1_FONT", "/System/Library/Fonts/STHeiti Medium.ttc")
SERIF = os.getenv("WA_B1_TITLE_FONT", "/System/Library/Fonts/Supplemental/Songti.ttc")
FFMPEG = os.getenv("FFMPEG", "ffmpeg")


def ff(*args):
    return subprocess.run([FFMPEG, "-nostdin", "-v", "error", *map(str, args)],
                          check=True, stdout=subprocess.PIPE).stdout


def load(name):
    return json.loads((WORK / name).read_text())


def frame(take, tick):
    # A rendered frame receives two 60 Hz physics steps.
    data = ff("-ss", f"{(tick // 2) / 30:.6f}", "-i", WORK / (take + ".mp4"),
              "-frames:v", 1, "-f", "image2pipe", "-vcodec", "png", "-")
    return Image.open(io.BytesIO(data)).convert("RGB")


def font(px, path=FONT):
    return ImageFont.truetype(path, px)


def plate(filename, title, note, rows, footer):
    image = Image.new("RGB", (1920, 1080), "#0e191e")
    pen = ImageDraw.Draw(image)
    paper, muted, rule = "#eef1e9", "#afc1bf", "#344b50"
    pen.text((44, 20), title, font=font(53, SERIF), fill=paper)
    pen.text((46, 91), note, font=font(24), fill=muted)
    pen.line((44, 135, 1876, 135), fill=rule, width=2)
    columns = len(rows[0])
    gutter = 18
    width = (1832 - (columns - 1) * gutter) // columns
    height = 330
    for r, row in enumerate(rows):
        for c, (take, tick, label, detail, crop) in enumerate(row):
            x, y = 44 + c * (width + gutter), 155 + r * 422
            src = frame(take, tick)
            if crop:
                src = src.crop(crop)
            image.paste(ImageOps.fit(src, (width, height), method=Image.Resampling.LANCZOS), (x, y))
            pen.text((x, y + height + 9), label, font=font(27), fill=paper)
            pen.text((x, y + height + 45), detail, font=font(20), fill=muted)
    pen.line((44, 1000, 1876, 1000), fill=rule, width=2)
    pen.text((46, 1020), footer, font=font(21), fill=muted)
    image.save(OUT / filename, quality=94, subsampling=0)


def boards():
    plate("s1_ice_poly_shapes.jpg", "同一种冰，三种断裂形态",
          "H01 自然坠落、F03 借冰发射、F08 冰墙受击均使用同一冰介质与脆裂响应。", [
        [("block", 36, "自然冰块", "4.2 m 高处释放，5 个预切凸包。", (350, 185, 1570, 871)),
         ("direct", 95, "实体弧刃", "已付冲量驱动原有冰体，7 个凸包。", (350, 222, 1510, 875)),
         ("panel", 21, "实体冰墙", "飞石以 17 m/s 入射，9 个凸包。", (345,125,1555,806))],
        [("block", 358, "5 块再次升起", "碎块在地面接触后进入 J01 控制。", None),
         ("direct", 325, "7 块再次升起", "提拉沿用原碎块的刚体与质量份额。", (502, 275, 1330, 741)),
         ("panel", 364, "9 块再次升起", "完整墙体退出，分份冰片继续受力。", None)]],
          "上排为完整冰体，下排跟拍拆份后的原始碎块。影片保留撞击、留地和再次提拉的连续过程。")
    plate("s2_f03_three_essences.jpg", "同一弧刃，三种遭遇",
          "F03 的固体、压力与光学代理分别结算碰撞、分段动量和视线透射。", [
        [("graze", 107, "冰斜擦柱面", "接触后弹偏，柱面出现霜粒并触发刮擦音。", (285,250,1385,869)),
         ("pressure", 119, "压力左翼遇柱", "5 个弧段在柱面逐段停止并喷出湍流。", (415,245,1375,785)),
         ("optical", 114, "光学薄层与柱重叠", "有限光学薄层穿过实体柱面。", (430,230,1390,770))],
        [("direct", 109, "直撞后拆成 7 块", "真实碎块继承质心速度与旋转。", None),
         ("pressure", 153, "右翼到达后靶", "7 号段只交付一次 3.5 N·s 冲量。", (460,155,1440,706)),
         ("optical", 145, "薄层出现在柱后", "柱后局部视线透射率由 1 降至 0.25。", (496,135,1356,619))]],
          "冰刃的撤法轨迹另见 s2_f03_ice.mp4 第三段。光学对照使用相同机位、物理状态与无损帧。")
    plate("s2_telegraph_readability.jpg", "弧刃蓄势与退场余迹",
          "上排以同一机位、宽度、姿态和背景记录前摇峰值。画面内无 HUD，可先辨认三种介质。", [
        [("windup_pressure", 76, "A", "前摇峰值", None),
         ("windup_optical", 72, "B", "前摇峰值", None),
         ("windup_ice", 76, "C", "前摇峰值", None)],
        [("direct", 104, "母体拆分后", "晶屑与雾在世界坐标中继续展开。", None),
         ("vent_cut", 117, "压力弧行程末端", "接触点在石柱表面留下湍流。", (398,235,1308,747)),
         ("vent_cut", 124, "过程退出后", "6 个物理步后发射器仍停在原接触点。", (398,235,1308,747))]],
          "A–C 的配方顺序收录于报告。下排为退场实录；碎屑粒子与有质量的碎冰分别跟踪。")
    plate("s2_f04_pressure_gap.jpg", "环潮越过石柱后的缺口",
          "F04 地面环潮由 12 个方位扇区共同推进。靶石分别位于柱后阴影与开放方向。", [
        [("ring", 105, "环沿离开起点", "波前高度与地面贴合。", None),
         ("ring", 119, "迎柱扇区截断", "遮挡所在的相邻角段停止。", None)],
        [("ring", 139, "缺口随外扩保留", "柱后的碎石留在遮挡区。", None),
         ("ring", 146, "开放侧碎石被推出", "开放扇区向后靶交付一次冲量。", (810, 145, 1490, 545))]],
          "0、1、11 号扇区被柱阻挡，编号跨过环形 UV 接缝。遮挡与位移均取自同次 Jolt 运行。")


def assemble(name, takes):
    path = OUT / (name + ".mp4")
    if len(takes) == 1:
        shutil.copyfile(WORK / (takes[0] + ".mp4"), path)
    else:
        # All takes have identical encoding. Preserve their original video packets.
        manifest = WORK / (name + ".concat")
        manifest.write_text("".join(f"file '{take}.mp4'\n" for take in takes))
        ff("-y", "-f", "concat", "-safe", 1, "-i", manifest, "-map", "0:v:0", "-map", "0:a:0",
           "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", path)
    info = subprocess.run([FFMPEG, "-hide_banner", "-i", str(path)], capture_output=True, text=True).stderr
    assert re.search(r"Video: h264.*1920x1080.*30 fps", info) and "Audio: aac" in info
    gray = np.frombuffer(ff("-i", path, "-map", "0:v:0", "-vf", "scale=64:36", "-pix_fmt", "gray",
                            "-fps_mode", "passthrough", "-f", "rawvideo", "-"), dtype=np.uint8).reshape(-1, 2304)
    audio = np.frombuffer(ff("-i", path, "-vn", "-ac", 1, "-ar", 16000, "-f", "f32le", "-"), dtype="<f4")
    expected = sum(load(t + ".movie.json")["frames"] for t in takes)
    assert len(gray) == expected and gray.std() > 8 and np.abs(np.diff(gray.astype(float), axis=0)).max() > 8
    channels = np.frombuffer(ff("-i", path, "-vn", "-f", "f32le", "-"), dtype="<f4")
    channel_peak = float(np.max(np.abs(channels)))
    assert channel_peak <= 1.
    peak = float(np.max(np.abs(audio)))
    assert peak > .001 or takes == ["optical"]
    return {"takes": takes, "size": [1920, 1080], "fps": 30, "frames": len(gray),
            "audio_native_channel_peak": channel_peak, "audio_mono_16k_peak": peak, "audio_duration_s": len(audio) / 16000,
            "video_duration_s": expected / 30, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


def optical_pixels():
    def difference(tick):
        a, b = (np.asarray(Image.open(WORK / f"{take}_{tick}.png").convert("RGB"), dtype="int16")
                for take in ("optical", "optical_control"))
        return np.max(np.abs(a - b), axis=2)
    base, active = difference(10), difference(142)
    # Count channel differences above eight RGB8 levels. Static geometry and
    # independent GPU effects are controlled by comparing pre-cast frames too.
    count = int((active > 8).sum())
    blank = int((base > 8).sum())
    assert count > blank + 150, (blank, count)
    # Fixed hall-camera crop around the emerged arc. Exclude the distant moving flame mantles.
    x0,y0,x1,y1 = 690,240,1220,520
    arc_count = int((active[y0:y1,x0:x1] > 8).sum())
    arc_blank = int((base[y0:y1,x0:x1] > 8).sum())
    assert arc_count > arc_blank + 150
    y, x = np.where(active > 8)
    return {"control": "same fixture with art.distortion = 0", "size": [1920, 1080],
            "baseline_tick": 10, "sample_tick": 142, "rgb8_max_channel_delta_gt_8_before_cast": blank,
            "rgb8_max_channel_delta_gt_8_behind_pillar": count,
            "arc_roi_xyxy":[x0,y0,x1,y1], "arc_pixels_before":arc_blank, "arc_pixels_after":arc_count,
            "difference_bounds_xyxy": [int(x.min()), int(y.min()), int(x.max()), int(y.max())]}


def regression(name, marker):
    log = (WORK / (name + ".log")).read_text()
    assert "ERROR:" not in log and "instances leaked" not in log
    checks = json.loads(next(l.split(marker)[1] for l in log.splitlines() if l.startswith(marker)))
    assert all(checks.values())
    return checks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--boards-only", action="store_true")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    boards()
    if args.boards_only:
        return
    movies = {name: assemble(name, takes) for name, takes in MOVIES.items()}
    takes = {take: load(take + ".movie.json") for take in TAKES}
    headless = {take: load(take + ".headless.json")["checks"] for take in TAKES}
    for take in TAKES:
        assert headless[take] == takes[take]["checks"] and all(headless[take].values())
    published = (WORK / "python.log").read_text()
    assert re.search(r"Ran 32 tests in [\d.]+s\s+OK", published)
    hall = load("hall.json")["checks"]
    assert len(hall) == 30 and all(hall.values())
    b0 = regression("batch0", "BATCH0 RESULT ")
    b1 = regression("batch1", "BATCH1 RESULT ")
    assert len(b0) == 65 and len(b1) >= 35
    timings = {}
    for take in ("panel", "ring", "pressure"):
        log = (WORK / f"{take}.timing.log").read_text()
        assert "ERROR:" not in log and "instances leaked" not in log
        row = json.loads(next(line[6:] for line in log.splitlines() if line.startswith("WA_B1 ")))
        assert all(row["checks"].values())
        timings[take] = dict(row["pacing"], peak_renderer_bytes=row["peak_renderer_bytes"],
                             peak_draw_calls=row["peak_draw_calls"])
    imports = (WORK / "final-import.log").read_text()
    assert "ERROR:" not in imports and "Godot Engine v4.5" in imports
    host = json.loads(next(line[10:] for line in (WORK / "host8.log").read_text().splitlines()
                           if line.startswith("B1 RESULT ")))
    assert host["ok"] and host["lifted"] == 8
    seeds = ("game/runtime/arc_cast.gd", "game/runtime/wave_cast.gd", "game/runtime/rigid_flight.gd",
             "game/runtime/solid_template.gd", "game/world_law/host_array.gd", "game/art_lab/wa_b1/bench.gd",
             "game/art_kit/effects/front_carrier.gd", "game/art_kit/effects/solid_feedback.gd",
             "game/art_kit/families/F03_arc_blade/arc_blade.gdshader")
    tested = [ROOT / f for f in seeds]
    for folder in ("proxies", "capabilities"):
        tested.extend((ROOT / "game/world_law" / folder).glob("*.gd"))
    digests = {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in tested}
    resource_log = (WORK / "resources.log").read_text()
    assert "ERROR:" not in resource_log
    resources = json.loads(next(l[13:] for l in resource_log.splitlines() if l.startswith("WA_RESOURCES ")))
    assert resources["loaded"] and not resources["failed"]
    audit = {"imported_resources": resources, "gate": "WA-B1-Gate", "plan": "world-assembly.0.1", "hardware": takes["pressure"]["renderer"],
             "generated_utc": datetime.now(timezone.utc).isoformat(), "engine": imports.splitlines()[0],
             "physics": "Jolt Physics, 60 Hz", "headless": headless, "recordings": takes, "videos": movies,
             "optical_screen_comparison": optical_pixels(), "unpaced_render_runs": timings,
             "human_readability": "awaiting independent human review", "tested_sources_sha256": digests,
             "regressions": {"batch0": b0, "batch1": b1, "hall_v03": hall,
                             "python_v03": {"passed": 32, "archive": (WORK / "archive.rev").read_text().strip()},
                             "H01_host_array": host, "import_errors": 0},
             "asset_checks": {k: [s for s in (WORK / (k + ".log")).read_text().splitlines() if ": " in s]
                              for k in ("media", "geometry")}}
    audit["lookdev"] = rebake("b1", takes, timings)
    audit["boards_sha256"] = {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(OUT.glob("s*.jpg"))}
    (OUT / "wa_b1_audit.json").write_text(json.dumps(audit, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
