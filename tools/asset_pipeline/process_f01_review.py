"""Render the F01 inspection in a disposable game copy, preserving every shared import file."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import sys

sys.dont_write_bytecode = True

from process_f01_plates import build_plates, validate_recordings

ROOT = Path(__file__).resolve().parents[2]
PROOF = ROOT / "docs/art_assets/evidence/F01"


def run_capture(scratch, godot, driver):
    project = scratch / "game"
    shutil.copytree(ROOT / "game", project, ignore=shutil.ignore_patterns(".godot", "vfx_source"))
    engine = [godot, "--path", str(project)]
    def run(name, args):
        with (scratch / (name + ".log")).open("w") as f:
            subprocess.run(engine + args, stdout=f, stderr=subprocess.STDOUT, check=True, timeout=900)
        log = (scratch / (name + ".log")).read_text()
        if "ERROR:" in log or "SCRIPT ERROR" in log:
            raise RuntimeError(name + "\n" + log[-8000:])

    run("import", ["--headless", "--editor", "--import"])
    view = ["--rendering-driver", driver, "--resolution", "1152x648", "--fixed-fps", "30"]
    hall = ["res://art_lab/f01/hall.tscn", "--"]
    for key in ("v1", "v2", "v3"):
        run(key, view + ["--write-movie", str(scratch / (key+".avi"))] + hall +
            ["--recipe="+key, "--trace="+str(scratch / (key+".json"))])
    for tag, light, bend, marks in [("both",1,1,1),("absorption",0,1,1),("refraction",1,0,1),("marks",1,1,0)]:
        run("opt_"+tag, view + hall + ["--recipe=v3","--at=3.8","--absorption="+str(light),
            "--refraction="+str(bend), "--readout="+str(marks), "--still="+str(scratch / ("opt_"+tag+".png"))])
    run("bench", view + ["--write-movie",str(scratch/"inspection.avi"),"res://art_lab/f01/bench.tscn","--",
                          "--capture="+str(scratch / "bench")])


def publish(scratch, ffmpeg, ffprobe):
    for key in ("v1", "v2", "v3"):
        video = PROOF / ("f01_hall_"+key+".mp4")
        subprocess.run([ffmpeg, "-v", "error", "-y", "-i", str(scratch / (key+".avi")),
            "-c:v","libx264","-crf","18","-preset","medium","-pix_fmt","yuv420p",
            "-c:a","aac","-b:a","160k","-movflags","+faststart",str(video)],check=True)
        shutil.copyfile(scratch / (key+".json"), PROOF / ("f01_trace_"+key+".json"))
    build_plates(scratch, PROOF, ffmpeg)
    validate_recordings(PROOF, ffprobe)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot",default=os.getenv("GODOT","godot"))
    parser.add_argument("--driver",default="metal")
    parser.add_argument("--ffmpeg",default=os.getenv("FFMPEG","ffmpeg"))
    parser.add_argument("--ffprobe",default=os.getenv("FFPROBE","ffprobe"))
    parser.add_argument("--from-capture",type=Path, help="Rebuild plates and MP4 from a previous complete capture")
    args = parser.parse_args()
    if args.from_capture:
        publish(args.from_capture.resolve(),args.ffmpeg,args.ffprobe)
    else:
        with tempfile.TemporaryDirectory(prefix=".capture-",dir=PROOF) as tmp:
            scratch = Path(tmp)
            run_capture(scratch,args.godot,args.driver)
            publish(scratch,args.ffmpeg,args.ffprobe)


if __name__ == "__main__":
    main()
