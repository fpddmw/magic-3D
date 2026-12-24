"""Rebuild W1's throwaway Godot subscenes from the approved W0 survey."""
import argparse
import importlib
import json
import os

from survey import BASE, BLOCKS, LAB, Survey, pack


GROUPS = {
    "Ground": "terrain",
    "Shore": "coast",
    "Roads": "roads",
    "Arcade": "arcade",
    "Landmarks": "land",
    "Levels": "coast",
}


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot", default=os.environ.get("GODOT", BASE / ".local/godot/Godot.app/Contents/MacOS/Godot"))
    cli.add_argument("groups", nargs="*", metavar="GROUP", help=", ".join(GROUPS))
    args = cli.parse_args()
    site = Survey()
    BLOCKS.mkdir(parents=True, exist_ok=True)
    for group in args.groups or GROUPS:
        factory = getattr(importlib.import_module(GROUPS[group]), group.lower())
        pack(str(args.godot), group, factory(site))
    (LAB / "chart.json").write_text(json.dumps(site.chart(), separators=(",",":"))+"\n")


if __name__ == "__main__":
    main()
