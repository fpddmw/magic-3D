"""Run six WA-B2 integration takes. Each movie and timing run must pass its own assertions."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
WORK = Path(os.environ.get("WA_B2_WORK", ROOT / ".local/wa-b2")).resolve()
TAKES = ("walk", "ice", "fire", "core", "rescue", "stone")


def run(take, mode, godot, ffmpeg, driver):
    stem = WORK / f"{take}.{mode}"
    with TemporaryDirectory(dir=WORK) as raw:
        avi = Path(raw) / "take.avi"
        opts = ["--headless", "--fixed-fps", "60"]
        if mode != "headless":
            opts = ["--rendering-driver", driver, "--resolution", "1920x1080"]
            if mode == "movie":
                opts += ["--fixed-fps", "30", "--write-movie", str(avi)]
            else:
                opts += ["--disable-vsync", "--max-fps", "0"]
        args = [godot, "--path", str(ROOT / "game"), *opts, "--quit-after", "8000" if mode == "timing" else "520",
                "res://art_lab/wa_b2/bench.tscn", "--", "--take=" + take]
        if mode == "timing":
            args.append("--timing")
        proc = subprocess.run(args, capture_output=True, text=True, timeout=240)
        log = proc.stdout + proc.stderr
        Path(str(stem) + ".log").write_text(log)
        lines = [json.loads(s[6:]) for s in log.splitlines() if s.startswith("WA_B2 ")]
        if proc.returncode or len(lines) != 1 or re.search(r"ERROR:|instances leaked", log):
            raise RuntimeError(f"{stem}.log")
        row = lines[0]
        if row["take"] != take or not row["checks"] or not all(row["checks"].values()):
            raise RuntimeError(f"{take} — {row['checks']}")
        if mode == "movie":
            frames = re.search(r"(\d+) frames at 30 FPS", log)
            if not frames or abs(int(frames[1]) - row["ticks"] / 2) > 2:
                raise RuntimeError(f"Incomplete movie in {stem}.log")
            row["frames"] = int(frames[1])
            row["device"] = next(line.strip() for line in log.splitlines() if "Using Device" in line)
            subprocess.run([ffmpeg, "-v", "error", "-y", "-i", str(avi), "-map", "0:v:0", "-map", "0:a:0",
                            "-c:v", "libx264", "-preset", "veryfast", "-crf", "17", "-pix_fmt", "yuv420p",
                            "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", str(WORK / (take + ".mp4"))], check=True)
        if mode == "timing":
            obs = row["audit"]["performance"]
            if obs["vsync_mode"] != 0 or obs["viewport_px"] != [1920, 1080] or obs["frames"] < 10:
                raise RuntimeError(f"Invalid timing configuration: {obs}")
        Path(str(stem) + ".json").write_text(json.dumps(row, indent=2) + "\n")
        print(f"{take} {mode}: {len(row['checks'])} passed", flush=True)


def clean_import(godot):
    game = ROOT / "game"
    dirs = ("families/F01_core", "families/F08_open_veil", "families/F11_ice_pillar", "media/water", "media/thermal")
    assets = {}
    cache = game / ".godot/imported"
    for folder in dirs:
        for sidecar in sorted((game / "art_kit" / folder).rglob("*.import")):
            dest = re.search(r"^dest_files=(.+)$", sidecar.read_text(), re.M)
            files = json.loads(dest[1])
            assert files and all(f.startswith("res://.godot/imported/") for f in files)
            assets[str(sidecar.relative_to(game))] = [cache / Path(f).name for f in files]
    products = {f for group in assets.values() for f in group}
    with TemporaryDirectory(dir=WORK) as backup:
        for f in products:
            if f.is_file():
                f.rename(Path(backup) / f.name)
        try:
            proc = subprocess.run([godot, "--headless", "--editor", "--path", str(game), "--import"],
                                  capture_output=True, text=True, timeout=180)
            log = proc.stdout + proc.stderr
            (WORK / "final-import.log").write_text(log)
            if proc.returncode or "ERROR:" in log or not all(f.is_file() for f in products):
                raise RuntimeError("Clean import incomplete. See final-import.log")
        except BaseException:
            for original in Path(backup).iterdir():
                original.replace(cache / original.name)
            raise
    summary = {k: [f.name for f in group] for k, group in assets.items()}
    (WORK / "clean-import.json").write_text(json.dumps(summary, indent=2) + "\n")
    res = subprocess.run([godot, "--headless", "--render-thread", "separate", "--path", str(game),
                          "--script", "res://art_lab/wa_b2/check_resources.gd"], capture_output=True, text=True, timeout=90)
    text = res.stdout + res.stderr
    (WORK / "resources.log").write_text(text)
    if res.returncode or "ERROR:" in text or "instances leaked" in text or "WA_RESOURCES " not in text:
        raise RuntimeError("Native resource load failed. See resources.log")
    print(f"Reimported {len(products)} cache products from {len(assets)} sources")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--ffmpeg", default=os.getenv("FFMPEG") or shutil.which("ffmpeg") or "ffmpeg")
    parser.add_argument("--driver", default="metal")
    parser.add_argument("--mode", choices=("import", "headless", "movie", "timing"), default="headless")
    parser.add_argument("takes", nargs="*")
    args = parser.parse_args()
    WORK.mkdir(exist_ok=True, parents=True)
    if args.mode == "import":
        clean_import(args.godot)
        return
    for take in args.takes or TAKES:
        if take not in TAKES:
            parser.error(f"Unknown take {take}")
        run(take, args.mode, args.godot, args.ffmpeg, args.driver)


if __name__ == "__main__":
    main()
