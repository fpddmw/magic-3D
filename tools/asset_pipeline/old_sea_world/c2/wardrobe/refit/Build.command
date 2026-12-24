#!/bin/zsh
# Reuse the previous neutral F3, locks, motions and texture set. Never overwrite a fitting.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
studio="$here/../../../workbench/studio.command"
parent="${FIBULA_HOME:-$root/.local/old_sea_characters/dress/fibula}"
shop="${1:-$root/.local/old_sea_characters/dress/refit-copy-$(date +%Y%m%d-%H%M%S)-$$}"
shop=${shop:A}
[[ ! -e "$shop" ]] || { print -u2 "已有版本保留，请使用新路径。 $shop"; exit 1; }
source_fit="$parent/actors/Fit05"
tint="$parent/palettes/Tint06"
for item in "$source_fit"/{body.glb,motion.json,locks.glb} "$tint"/{Ground.bc7,Mask.bc7,Woven.bc7,atlas.json}; do
    [[ -s "$item" ]] || { print -u2 "缺少原件 $item。请先按 ../fibula/README.md 恢复 Fit05。"; exit 1; }
done
export PYTHONDONTWRITEBYTECODE=1
if [[ -n "${GODOT_BIN:-}" ]]; then export GODOT="$GODOT_BIN"; fi
python="${PANEL_PYTHON:-$root/.local/char3d/venv/bin/python}"
"$python" -c 'from scipy import sparse; import trimesh, numpy'
"$studio" dynamics build
mkdir -p "$shop/palettes/Tint06"
cp "$tint"/{Ground.bc7,Mask.bc7,Woven.bc7,atlas.json} "$shop/palettes/Tint06/"
"$python" - "$here/fitted.json" "$source_fit" "$shop/fitting.json" <<'PY'
import json
from pathlib import Path
import sys

spec, source, target = (Path(p).resolve() for p in sys.argv[1:])
recipe = json.loads(spec.read_text())
basis = (spec.parent / recipe["source"]).resolve()
recipe["source"] = str(source)
for item in recipe["accessories"]:
    asset = (spec.parent / item["path"]).resolve()
    item["path"] = str(source / asset.relative_to(basis))
for sheet in recipe["sheets"]:
    for name in ("paper", "formed"):
        sheet[name] = str((spec.parent / sheet[name]).resolve())
target.write_text(json.dumps(recipe, indent=2, ensure_ascii=False) + "\n")
PY
"$studio" dynamics fit "$shop/fitting.json" "$shop/actors/Refit21"
print "REFIT_HOME=${(q)shop} ${(q)here}/View.command"
print "REFIT_HOME=${(q)shop} ${(q)here}/Edit.command"
