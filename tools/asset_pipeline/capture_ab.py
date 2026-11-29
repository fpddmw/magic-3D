"""Replay the two A+B gates with Godot 4.5 Forward+ and assemble engine evidence."""

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

from ab_boards import PROOF, ROOT, host_plates, plates
from audit_ab import ATOMS, WORK, ffmpeg, gate1, gate2, read, sources


def capture(godot, log, *args):
    log.parent.mkdir(parents=True, exist_ok=True)
    with log.open("w") as output:
        subprocess.run(
            [godot, "--path", str(ROOT / "game"), "--disable-vsync", *map(str, args)],
            stdout=output,
            stderr=subprocess.STDOUT,
            check=True,
            timeout=180,
        )
    if "ERROR:" in log.read_text():
        raise RuntimeError(log)


def atoms(godot):
    capture(
        godot,
        WORK / "bench.log",
        "--resolution",
        "960x540",
        "--fixed-fps",
        "60",
        "--max-fps",
        "200",
        "--quit-after",
        "8000",
        "res://art_lab/ab_atoms/atomic_bench.tscn",
        "--",
        "--plates=" + str(WORK / "stills"),
    )
    for family in ("F03", "F04"):
        log = WORK / (family + ".viewer.log")
        capture(
            godot,
            log,
            "--resolution",
            "960x540",
            "--fixed-fps",
            "60",
            "--quit-after",
            "1500",
            "res://art_lab/asset_viewer/AssetViewer.tscn",
            "--",
            "--family=" + family,
            "--plates=" + str(WORK / "view" / family),
        )
        plates(family)
        shutil.copyfile(log, PROOF / family / "viewer.log")
    gate1()


def hall(godot):
    gate = read(ATOMS / "gate1_ab.json")
    if not gate["passed"] or gate["sources"] != sources():
        raise RuntimeError("The current assets need a new Gate 1 run")
    capture(
        godot,
        PROOF / "exp_ab_atoms/hall_cuts.log",
        "--headless",
        "--fixed-fps",
        "60",
        "--quit-after",
        "7800",
        "--script",
        "res://art_lab/experiments/check_ab_cuts.gd",
    )
    capture(
        godot,
        PROOF / "F03/flight_plane.log",
        "--script",
        "res://art_lab/f03/check_flight_plane.gd",
    )
    capture(
        godot,
        PROOF / "B/host_viewer.log",
        "--resolution",
        "960x540",
        "--fixed-fps",
        "60",
        "--quit-after",
        "900",
        "res://art_lab/asset_viewer/HostViewer.tscn",
        "--",
        "--plates=" + str(WORK / "view/H01"),
    )
    host_plates()
    takes = [("F03", v, [], ["--f03-review=" + v]) for v in ("v1", "v2", "v3")]
    takes.append(("F04", "a4", [], ["--ab-review=a4"]))
    for name, fixture, count in [
        ("b1_stone", "stone", 8),
        ("b1_timber", "timber", 8),
        ("b1_32", "stone", 32),
    ]:
        takes.append(
            (
                "B",
                name,
                ["res://art_lab/experiments/CrownHall.tscn"],
                ["--record", "--fixture=" + fixture, "--members=" + str(count)],
            )
        )
    for family, name, scene, flags in takes:
        avi = WORK / (name + ".avi")
        capture(
            godot,
            PROOF / family / (name + ".log"),
            "--fixed-fps",
            "30",
            "--write-movie",
            avi,
            "--quit-after",
            "800",
            *scene,
            "--",
            *flags,
        )
        subprocess.run(
            [
                ffmpeg(),
                "-y",
                "-v",
                "error",
                "-i",
                str(avi),
                "-c:v",
                "libx264",
                "-preset",
                "medium",
                "-crf",
                "17",
                "-pix_fmt",
                "yuv420p",
                "-c:a",
                "aac",
                "-ar",
                "48000",
                "-b:a",
                "192k",
                "-movflags",
                "+faststart",
                str(PROOF / family / (name + ".mp4")),
            ],
            check=True,
        )
    for kind in ("arc-film", "a4-film", "host-film"):
        subprocess.run(
            [sys.executable, str(Path(__file__).with_name("ab_boards.py")), kind],
            check=True,
        )
    gate2()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=["gate1", "gate2", "all"])
    parser.add_argument(
        "--godot",
        default=shutil.which("godot")
        or str(ROOT / ".local/godot/Godot.app/Contents/MacOS/Godot"),
    )
    options = parser.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    ATOMS.mkdir(parents=True, exist_ok=True)
    capture(options.godot, WORK / "import.log", "--headless", "--editor", "--import")
    if options.stage in ("all", "gate1"):
        atoms(options.godot)
    if options.stage in ("all", "gate2"):
        hall(options.godot)
