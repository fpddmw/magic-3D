#!/bin/zsh
# Reconstruct the approved preparation and the editable high study.
# Only writes new named copies. No 4.2 topology, unwrapping or baking.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
dress="$root/.local/old_sea_characters/dress"
shop="$dress/sculpt"
py="${PANEL_PYTHON:-$root/.local/char3d/venv/bin/python}"
app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
[[ -x "$app" ]] || app=/Applications/Blender.app/Contents/MacOS/Blender
[[ -x "$app" && -x "$py" ]] || { print -u2 '请检查 BLENDER 和 PANEL_PYTHON。'; exit 1; }
key=${1:-Reform-$(date +%Y%m%d-%H%M%S)}
[[ "$key" != *[^a-zA-Z0-9_-]* && "$key" != -* ]] || { print -u2 '请用字母、数字或下划线开头命名新版本。'; exit 1; }
for dir in actors forms panels bench masters atelier; do
    for k in "$key" "$key-fit" "$key-gold"; do
        [[ ! -e "$shop/$dir/$k" ]] || { print -u2 "请另存，已存在 $dir/$k"; exit 1; }
    done
done
for input in refit/actors/Refit21/{body.glb,locks.glb,motion.json} stride/edits/20-sweep/edit.blend fibula/{rings,versions/C07}; do
    [[ -e "$dress/$input" ]] || { print -u2 "缺少源件 $dress/$input"; exit 1; }
done
export PYTHONDONTWRITEBYTECODE=1
cd "$root"
function sculpt_document() {
    local entry="$1"
    shift
    "$app" -b --factory-startup --disable-autoexec --python-exit-code 3 --python "$here/$entry.py" -- "$dress" "$@"
}
sculpt_document sections "$shop/atelier/$key"
"$py" "$here/inlay.py" "$key-fit"
"$py" "$here/swatch.py" "$shop/actors/$key-fit"
"$py" "$here/sculpt.py" "$key-gold" --source "$key-fit" --parent "$key-fit" --stage metal
"$py" "$here/coiffure.py" "$key" --source "$key-gold" --parent "$key-gold" --sections "$shop/atelier/$key/sections.json"
sculpt_document assemble "$shop" "$key"
print -r -- "SCULPT_EDITION=$key \"$here/View.command\""
print -r -- "\"$here/Edit.command\" $key"
