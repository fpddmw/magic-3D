"""Reimport only the look-dev lanes' generated cache, then load their native resources."""
import json
import os
import re
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / ".local/ld-gate1"
GAME = ROOT / "game"
ROOTS = ("props", "media/ice", "media/rock", "media/water", "media/thermal", "families/F08_open_veil")


def run(log_name, *args):
    proc = subprocess.run([os.environ.get("GODOT", "godot"), *args], cwd=ROOT, capture_output=True, text=True, timeout=240)
    log = proc.stdout + proc.stderr
    (WORK / log_name).write_text(log)
    if proc.returncode or re.search(r"ERROR:|instances leaked", log):
        raise RuntimeError(f"Check {WORK / log_name}")
    return log


def main():
    WORK.mkdir(parents=True, exist_ok=True)
    cache = GAME / ".godot/imported"
    sources = {}
    for folder in ROOTS:
        for meta in sorted((GAME / "art_kit" / folder).rglob("*.import")):
            dest = json.loads(re.search(r"^dest_files=(.+)$", meta.read_text(), re.M)[1])
            assert dest and all(p.startswith("res://.godot/imported/") for p in dest)
            sources[meta.relative_to(GAME).as_posix()] = [Path(p).name for p in dest]
    products = {name for group in sources.values() for name in group}
    assert products
    with TemporaryDirectory(dir=WORK) as backup:
        try:
            for name in products:
                if (cache / name).exists():
                    (cache / name).rename(Path(backup) / name)
            run("import.log", "--headless", "--editor", "--path", "game", "--import")
            assert all((cache / name).stat().st_size for name in products)
        except BaseException:
            for old in Path(backup).iterdir():
                old.replace(cache / old.name)
            raise
    text = run("resources.log", "--headless", "--render-thread", "separate", "--path", "game",
               "--script", "res://art_lab/lookdev/check_resources.gd")
    native = json.loads(next(s.removeprefix("LD_RESOURCES ") for s in text.splitlines() if s.startswith("LD_RESOURCES ")))
    assert native["loaded"] and not native["failed"]
    report = {"source_sidecars":sources, "rebuilt_products":len(products), "native_resources":native["loaded"],
              "editor_errors":0, "load_errors":0}
    (WORK / "import.json").write_text(json.dumps(report, indent=2) + "\n")
    print(f"{len(sources)} source assets / {len(products)} cache products / {len(native['loaded'])} native loads")


if __name__ == "__main__":
    main()
