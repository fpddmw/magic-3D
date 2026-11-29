"""Assemble verified WA-B2 Godot takes into the four evidence films and plates."""
import hashlib
import io
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

from ld_hall_rebake import rebake
from wa_b2_gate import WORK, TAKES, ROOT

OUT = ROOT / "docs/art_assets/evidence/wa_b2"
FF = os.environ.get("FFMPEG", "ffmpeg")
FILMS = {
    "s3_water_vs_ice": ["walk", "ice"], "s4_fire_veil_steam": ["fire"],
    "s5_sever_catch_pour": ["rescue", "stone"], "j04_three_targets": ["core"],
}

# Approximate 60 Hz physics ticks in the source take. Keep each archived MP4 uncropped.
PLATES = {
    "s3_water_walk_vs_ice_bridge": ("撤法之后，谁还在承重？", "S3  /  J08", [
        ("walk", 86, "液态水面", "角色沿自己的支撑面横穿水池"),
        ("walk", 264, "撤去授予", "支撑消失，角色落入池中并触底"),
        ("ice", 175, "同池冻结", "撤法后由天然冰碰撞体承重"),
        ("ice", 342, "过载试验", "五个凸包沿预切模板拆份，继承同一水源 lot"),
    ]),
    "s4_fire_veil_water_wood": ("一面火幕，两种作用", "S4  /  J04", [
        ("fire", 32, "承重", "石块压住火幕，接触载荷驱动弯曲"),
        ("fire", 152, "蒸腾", "幕面和湿木的接水点消耗汽化潜热"),
        ("fire", 254, "切断支撑", "原石砸落，热交换继续"),
        ("core", 352, "湿膜耗尽", "同一火核下，两根木梁先后点燃，石块留热迹"),
    ]),
    "s5_sever_catch_and_pour": ("接住下落的石块", "S5  /  J10", [
        ("rescue", 88, "两条外术关系", "左侧光幕承石，右侧水幕持水"),
        ("rescue", 138, "切断", "石块已下坠，有限水量开始流入地面池"),
        ("rescue", 202, "空中接应", "第二施法者以有限冲量约束制动"),
        ("rescue", 339, "转移与回收", "原石移交，地面积水部分冻结，余液可导电"),
    ]),
    "b2_j04_j08_j09_j10_matrix": ("四种构筑的实机结果", "J04  /  J08  /  J09  /  J10", [
        ("core", 164, "J04  ·  迟行火核", "左石受热，中间干木燃烧，右侧湿木蒸腾"),
        ("ice", 191, "J08  ·  冻水成桥", "同 lot 相变，撤法后仍可通行"),
        ("stone", 270, "J09  ·  拼缝石桥", "中跨坍落，左右跨保留原位与端部接缝"),
        ("rescue", 181, "J10  ·  撤去悬水支撑", "水从有限上池转移，在下池接触点飞溅"),
    ]),
}


def read(name):
    return json.loads((WORK / name).read_text())


def ff(*args):
    return subprocess.run([FF, "-nostdin", "-v", "error", *map(str, args)],
                          stdout=subprocess.PIPE, check=True).stdout


def frameshot(take, tick):
    raw = ff("-ss", f"{(tick // 2) / 30:.6f}", "-i", WORK / (take + ".mp4"),
             "-frames:v", 1, "-vcodec", "png", "-f", "image2pipe", "-")
    return Image.open(io.BytesIO(raw)).convert("RGB")


def plate(name, title, key, cells):
    board = Image.new("RGB", (1920, 1080), "#101a20")
    draw = ImageDraw.Draw(board)
    regular = os.environ.get("WA_B2_FONT", "/System/Library/Fonts/STHeiti Medium.ttc")
    serif = os.environ.get("WA_B2_TITLE_FONT", "/System/Library/Fonts/Supplemental/Songti.ttc")
    big, heading, detail = (ImageFont.truetype(path, px) for path, px in [(serif, 55), (regular, 28), (regular, 23)])
    draw.text((50, 17), title, font=big, fill="#fff4db")
    draw.text((1870, 47), key, font=heading, fill="#92c8c3", anchor="rm")
    draw.line((50, 98, 1870, 98), fill="#42636a", width=2)
    for i, (take, tick, label, description) in enumerate(cells):
        x, y = 50 + (i % 2) * 922, 118 + (i // 2) * 470
        shot = frameshot(take, tick)
        assert shot.size == (1920, 1080)
        crop = (0, 142, 1920, 997)
        if name == "b2_j04_j08_j09_j10_matrix" and take == "rescue":
            crop = (830, 603, 1728, 1003)
        board.paste(shot.crop(crop).resize((898, 400), Image.Resampling.LANCZOS), (x, y))
        draw.text((x, y + 410), label, font=heading, fill="#fff4db")
        offset = math.ceil(draw.textlength(label, font=heading)) + 22
        draw.text((x + offset, y + 414), description, font=detail, fill="#b8cacc")
    board.save(OUT / (name + ".jpg"), quality=92, subsampling=0)


def verify_film(path, expected):
    result = subprocess.run([FF, "-nostdin", "-hide_banner", "-i", str(path), "-map", "0:v:0", "-map", "0:a:0",
                             "-af", "volumedetect", "-fps_mode", "passthrough", "-f", "null", "-"],
                            capture_output=True, text=True, check=True)
    log = result.stderr
    frames = int(re.findall(r"frame=\s*(\d+)", log)[-1])
    peak = float(re.search(r"max_volume: ([-.\d]+) dB", log)[1])
    assert frames == expected and -90 < peak <= 0, (path, frames, expected, peak)
    assert re.search(r"Video: h264.*1920x1080.*30 fps", log) and "Audio: aac" in log
    return {"frames": frames, "size": [1920, 1080], "fps": 30, "duration_s": frames / 30,
            "audio_peak_dBFS": peak, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


def suite(name, checks):
    assert checks and all(v is True for v in checks.values()), name
    return {"passed": len(checks), "checks": checks}


def regressions():
    suites = {}
    for name in ("batch0", "batch1", "batch2_support", "batch2_thermal"):
        log = (WORK / (name + ".log")).read_text()
        assert "ERROR:" not in log and "instances leaked" not in log
        row, = [line for line in log.splitlines() if " RESULT " in line]
        suites[name] = suite(name, json.loads(row[row.index("{"):]))
    suites["hall_v03"] = suite("hall", read("hall.json")["checks"])
    log = (WORK / "python.log").read_text()
    assert "Ran 32 tests" in log and log.rstrip().endswith("OK")
    suites["python_v03"] = {"passed": 32, "revision": "1a303ae4f1411018cf9be864f5b1a4870889b74c"}
    b1 = dict(re.findall(r"^(\w+)\.headless (\d+/\d+)$", (WORK / "wa_b1.log").read_text(), re.M))
    assert len(b1) == 13 and all(n.split("/")[0] == n.split("/")[1] for n in b1.values())
    suites["wa_b1"] = {"takes": b1, "passed": sum(int(n.split("/")[0]) for n in b1.values())}
    return suites


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    checksums = {}
    results = {}
    for take in TAKES:
        movie = read(take + ".movie.json")
        headless = read(take + ".headless.json")
        timed = read(take + ".timing.json")
        for row in (movie, headless, timed):
            assert row["take"] == take and suite(take, row["checks"])
            assert row["checks"] == movie["checks"]
        results[take] = {"movie": movie, "headless_checks": headless["checks"], "realtime": timed["audit"]["performance"]}
    for name, takes in FILMS.items():
        path = OUT / (name + ".mp4")
        if len(takes) == 1:
            shutil.copyfile(WORK / (takes[0] + ".mp4"), path)
        else:
            manifest = WORK / (name + ".concat")
            manifest.write_text("".join(f"file '{t}.mp4'\n" for t in takes))
            ff("-y", "-f", "concat", "-safe", "1", "-i", manifest, "-c", "copy", "-movflags", "+faststart", path)
        checksums[path.name] = verify_film(path, sum(results[t]["movie"]["frames"] for t in takes))
        checksums[path.name]["takes"] = takes
    for name, (title, key, cells) in PLATES.items():
        plate(name, title, key, cells)
        path = OUT / (name + ".jpg")
        checksums[path.name] = {"sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                                "source_ticks": [[t, tick] for t, tick, _, _ in cells]}
    reg = regressions()
    reg["wa_b2"] = {"takes": len(TAKES), "passed_per_run": sum(len(v["movie"]["checks"]) for v in results.values()),
                    "modes": ["headless", "Metal Movie Maker", "Metal realtime without VSync"]}
    resources = (WORK / "resources.log").read_text()
    assert "ERROR:" not in resources
    native = json.loads(next(l[13:] for l in resources.splitlines() if l.startswith("WA_RESOURCES ")))
    assert not native["failed"] and len(native["loaded"]) > 0
    media = (WORK / "media.log").read_text()
    assert "Column:" in media and "FrozenPanel:" in media
    audit = {"gate": "WA-B2-Gate", "engine": "Godot 4.5.1 / Jolt 60 Hz", "takes": results,
             "regressions": reg, "clean_import": read("clean-import.json"), "native_resources": native, "offline_media": media.splitlines(),
             "files": checksums, "sampling": "Physics ticks at 60 Hz. Timing uses wall-clock render intervals after tick 30; includes stalls."}
    audit["lookdev"] = rebake("b2", {k:v["movie"] for k,v in results.items()}, {k:v["realtime"] for k,v in results.items()})
    (OUT / "wa_b2_audit.json").write_text(json.dumps(audit, ensure_ascii=False, indent=2, allow_nan=False) + "\n")
    print("Four films decoded, four plates rendered, all suite and custody checks verified.")


if __name__ == "__main__":
    main()
