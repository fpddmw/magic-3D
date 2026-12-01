#!/usr/bin/env python3
"""Audit Godot texture .import settings for VRAM compression and mipmap generation."""

from __future__ import annotations

import argparse
from pathlib import Path
import sys


ROOT = Path(__file__).resolve().parents[2]
GAME_DIR = ROOT / "game"

# Explicit exceptions where lossless / no-mipmap textures are intentional (e.g. LUTs/index maps).
DEFAULT_WHITELIST = {
    "game/art_kit/courtyard/lut_courtyard.png",
}


def scan_imports(scope_dir: Path, whitelist: set[str]) -> dict:
    total = 0
    compressed = 0
    mipmapped = 0
    violations: list[dict[str, str]] = []

    for imp_path in sorted(scope_dir.rglob("*.import")):
        if ".godot" in imp_path.parts or ".measure" in imp_path.parts:
            continue
        text = imp_path.read_text(encoding="utf-8", errors="replace")
        if 'importer="texture"' not in text:
            continue
        total += 1
        rel_asset = imp_path.relative_to(ROOT).as_posix().removesuffix(".import")
        mode = ""
        mips = ""
        for line in text.splitlines():
            s = line.strip()
            if s.startswith("compress/mode="):
                mode = s.split("=", 1)[1].strip()
            elif s.startswith("mipmaps/generate="):
                mips = s.split("=", 1)[1].strip()
        is_compressed = mode == "2"
        has_mips = mips == "true"
        if is_compressed:
            compressed += 1
        if has_mips:
            mipmapped += 1
        if rel_asset in whitelist:
            continue
        if not (is_compressed and has_mips):
            violations.append(
                {
                    "asset": rel_asset,
                    "compress_mode": mode or "missing",
                    "mipmaps_generate": mips or "missing",
                }
            )

    return {
        "scope": scope_dir.relative_to(ROOT).as_posix(),
        "total_textures": total,
        "vram_compressed": compressed,
        "mipmaps_generated": mipmapped,
        "violations": violations,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--scope",
        default=None,
        help="Subdirectory (repo-relative) to enforce compress/mode=2 and mipmaps/generate=true strictly.",
    )
    args = parser.parse_args()

    full_summary = scan_imports(GAME_DIR, DEFAULT_WHITELIST)
    print(
        f"[legacy+all] total={full_summary['total_textures']} "
        f"vram_compressed={full_summary['vram_compressed']} "
        f"mipmaps={full_summary['mipmaps_generated']} "
        f"non_compliant={len(full_summary['violations'])}"
    )

    if args.scope:
        scope_path = (ROOT / args.scope).resolve()
        if not scope_path.exists():
            print(f"[scope:{args.scope}] directory does not exist yet -> 0 textures, 0 violations.")
            return 0
        scoped = scan_imports(scope_path, DEFAULT_WHITELIST)
        print(
            f"[scope:{scoped['scope']}] total={scoped['total_textures']} "
            f"vram_compressed={scoped['vram_compressed']} "
            f"mipmaps={scoped['mipmaps_generated']} "
            f"violations={len(scoped['violations'])}"
        )
        for v in scoped["violations"]:
            print(f"  VIOLATION {v['asset']}: compress/mode={v['compress_mode']}, mipmaps/generate={v['mipmaps_generate']}")
        if scoped["violations"]:
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
