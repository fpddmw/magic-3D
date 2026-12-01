"""Measure the scoped SpellBench on Metal while the architecture bench is idle."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import time
from datetime import datetime

ROOT = Path(__file__).resolve().parents[3]
BUILD = ROOT / ".local/spell_build"
ENGINE = ROOT / ".local/godot/Godot.app/Contents/MacOS/Godot"


def architecture_jobs():
    snapshot = subprocess.check_output(["ps", "-axo", "pid=,command="], text=True)
    engines = (re.match(r"\s*(\d+)\s+(\S*/Godot)\s+(.*)", line)
               for line in snapshot.splitlines())
    return {int(engine[1]) for engine in engines if engine and ".local/arch_build" in engine[3]}


def measure(output):
    activity = BUILD / "lookdev" / "measurements"
    activity.mkdir(parents=True, exist_ok=True)
    command = [ENGINE, "--path", BUILD/"project", "--rendering-method", "forward_plus",
               "--rendering-driver", "metal", "--audio-driver", "Dummy", "--disable-vsync",
               "--max-fps", "0", "--resolution", "1920x1080", "--position", "0,0",
               "--script", "res://art_lab/spell_bench/verify_spell_bench.gd", "--"]
    while True:
        quiet_since = time.monotonic()
        while time.monotonic()-quiet_since < 5:
            if architecture_jobs():
                quiet_since = time.monotonic()
            time.sleep(.5)
        start = datetime.now().astimezone()
        run = activity / start.strftime("%Y%m%d-%H%M%S-%f")
        run.mkdir()
        log = run / "metal.log"
        overlap = set()
        with log.open("w") as stream:
            task = subprocess.Popen([*command, run], stdout=stream, stderr=subprocess.STDOUT)
            while task.poll() is None:
                overlap.update(architecture_jobs())
                time.sleep(.5)
        observation = {"start": start.isoformat(), "end": datetime.now().astimezone().isoformat(),
                       "architecture_pids": sorted(overlap), "exit": task.returncode}
        (run/"isolation.json").write_text(json.dumps(observation, indent=2)+"\n")
        if overlap:
            print("Concurrent architecture run; retaining the log and repeating.", log, flush=True)
            continue
        checks = run / "spell_bench_audit.json"
        if task.returncode or "ERROR:" in log.read_text() or not checks.is_file():
            raise SystemExit(f"Metal verification failed. Inspect {log}")
        audit = json.loads(checks.read_text())
        if not audit["checks"] or not all(audit["checks"].values()):
            raise SystemExit(f"Failed checks in {checks}")
        output.mkdir(parents=True, exist_ok=True)
        for name in ("spell_bench_audit.json", "spell_bench_perf.json"):
            data = json.loads((run/name).read_text())
            data["isolated_metal"] = observation
            (output/name).write_text(json.dumps(data, indent=2)+"\n")
        return


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=BUILD/"measurements",
                        help="Directory for the new run's standalone audit and performance results")
    measure(parser.parse_args().output.resolve())
