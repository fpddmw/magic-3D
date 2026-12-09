#!/usr/bin/env python3
"""Ensure all textures under game/art_kit/atoms_v2/ice/ enforce compress/mode=2 and mipmaps/generate=true."""

from __future__ import annotations

from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[3]
ICE_DIR = ROOT / "game/art_kit/B_media/ice"


def main() -> None:
    updated = 0
    for imp in sorted(ICE_DIR.rglob("*.png.import")):
        txt = imp.read_text(encoding="utf-8")
        is_normal = "normal" in imp.name.lower()
        new_txt = txt
        new_txt = re.sub(r"^compress/mode=.*$", "compress/mode=2", new_txt, flags=re.M)
        new_txt = re.sub(r"^compress/high_quality=.*$", "compress/high_quality=true", new_txt, flags=re.M)
        new_txt = re.sub(
            r"^compress/normal_map=.*$",
            f"compress/normal_map={1 if is_normal else 2}",
            new_txt,
            flags=re.M,
        )
        new_txt = re.sub(r"^mipmaps/generate=.*$", "mipmaps/generate=true", new_txt, flags=re.M)
        if "packed" in imp.name.lower():
            new_txt = re.sub(r"^process/fix_alpha_border=.*$", "process/fix_alpha_border=false", new_txt, flags=re.M)
        if new_txt != txt:
            imp.write_text(new_txt, encoding="utf-8")
            updated += 1
            print(f"Updated {imp.relative_to(ROOT)}")
    print(f"enforce_ice_v2_imports: {updated} files updated.")


if __name__ == "__main__":
    main()
