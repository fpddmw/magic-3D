"""Run the WA-B1 fixtures headless or capture their Metal movie and matching telemetry."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / ".local/wa-b1"
TAKES = ("block", "panel", "direct", "graze", "release", "pressure", "optical", "ring",
         "windup_ice", "windup_pressure", "windup_optical", "vent_cut", "optical_control")


def run_take(godot, take, capture, ffmpeg, driver):
    suffix = ".movie" if capture else ".headless"
    log_path = WORK / (take + suffix + ".log")
    with TemporaryDirectory(dir=WORK) as temp:
        movie = Path(temp) / "capture.avi"
        # Give the 4.5.1 dummy renderer a render-command queue. Its default
        # shutdown can leave one shader RID after simultaneous particle tails.
        options = ["--headless", "--render-thread", "separate", "--fixed-fps", "60"]
        if capture:
            options = ["--rendering-driver", driver, "--resolution", "1920x1080",
                       "--fixed-fps", "30", "--write-movie", str(movie)]
        args = [godot, "--path", str(ROOT / "game"), *options, "--quit-after", "480",
                "res://art_lab/wa_b1/bench.tscn", "--", "--take=" + take]
        if capture and take in ("optical", "optical_control"):
            args.append("--sample-dir=" + str(WORK))
        with log_path.open("w") as log:
            result = subprocess.run(args, stdout=log, stderr=subprocess.STDOUT, timeout=240)
        log = log_path.read_text()
        rows = [json.loads(line[6:]) for line in log.splitlines() if line.startswith("WA_B1 ")]
        if result.returncode or len(rows) != 1 or re.search(r"ERROR:|instances leaked", log):
            raise RuntimeError(f"{take} failed. See {log_path}")
        row = rows[0]
        if row["take"] != take or not row["checks"] or not all(row["checks"].values()):
            raise RuntimeError(f"{take}: {row['checks']}")
        if capture:
            frame = re.search(r"(\d+) frames at 30 FPS", log)
            if not frame or abs(int(frame[1]) - row["ticks"] / 2) > 2:
                raise RuntimeError(f"Missing capture interval in {log_path}")
            row["frames"] = int(frame[1])
            row["renderer"] = next(l for l in log.splitlines() if "Using Device" in l)
            row["movie_cpu_render_ms"] = float(re.search(r"CPU render time: .*?average: ([.\d]+)", log)[1])
            out = WORK / (take + ".mp4")
            subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-y", "-i", str(movie),
                            "-map", "0:v:0", "-map", "0:a:0", "-c:v", "libx264", "-crf", "18",
                            "-preset", "veryfast", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k",
                            "-movflags", "+faststart", str(out)], check=True)
        (WORK / (take + suffix + ".json")).write_text(json.dumps(row, indent=2) + "\n")
        print(f"{take}{suffix} {len(row['checks'])}/{len(row['checks'])}", flush=True)


def check_resources(godot):
    path = WORK / "resources.log"
    with path.open("w") as log:
        result = subprocess.run([godot, "--headless", "--path", str(ROOT / "game"),
                                 "--render-thread", "separate", "--script",
                                 "res://art_lab/wa_b1/check_resources.gd"],
                                stdout=log, stderr=subprocess.STDOUT, timeout=90)
    output = path.read_text()
    rows = [json.loads(line[13:]) for line in output.splitlines() if line.startswith("WA_RESOURCES ")]
    if (result.returncode or "ERROR:" in output or "instances leaked" in output or len(rows) != 1
            or not rows[0]["loaded"] or rows[0]["failed"]):
        raise RuntimeError(f"Resource check failed. See {path}")
    print(f"Imported resources {len(rows[0]['loaded'])}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    parser.add_argument("--capture", action="store_true")
    parser.add_argument("--driver", default="metal")
    parser.add_argument("--ffmpeg", default=shutil.which("ffmpeg") or "ffmpeg")
    parser.add_argument("takes", nargs="*")
    args = parser.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    check_resources(args.godot)
    for take in args.takes or TAKES:
        if take not in TAKES:
            parser.error(f"Unknown take {take}")
        run_take(args.godot, take, args.capture, args.ffmpeg, args.driver)


if __name__ == "__main__":
    main()
