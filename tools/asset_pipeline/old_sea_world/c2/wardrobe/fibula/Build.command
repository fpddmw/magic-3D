#!/bin/zsh
# Start with the approved S3. Keep 781, its master and every old fitting intact.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=${0:A:h}
root=${here:h:h:h:h:h:h}
parent="${STRIDE_HOME:-$root/.local/old_sea_characters/dress/stride}"
parent=${parent:A}
shop="${1:-$root/.local/old_sea_characters/dress/fibula-copy-$(date +%Y%m%d-%H%M%S)-$$}"
shop=${shop:A}
[[ ! -e "$shop" ]] || { print -u2 "请使用新目录，已有版本保留。$shop"; exit 1; }
blender="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
if [[ ! -x "$blender" ]]; then blender=/Applications/Blender.app/Contents/MacOS/Blender; fi
godot="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$godot" ]]; then godot=/Applications/Godot.app/Contents/MacOS/Godot; fi
if [[ ! -x "$godot" ]]; then godot=$(command -v godot || true); fi
python="${PANEL_PYTHON:-$root/.local/char3d/venv/bin/python}"
bank="$parent/motion/live-S3"
for item in "$blender" "$godot" "$python" "$parent/edits/20-sweep/edit.blend" \
    "$parent/20-sweep/E1.npz" "$bank"/{motion.json,body.glb,locks.glb}; do
    [[ -s "$item" ]] || { print -u2 "请先恢复输入 $item"; exit 1; }
done
"$python" -c 'import numpy, scipy'
command -v c++ >/dev/null
function old_sea_shoulder() {
    local module=$1
    shift
    "$blender" -b -t 8 --factory-startup --disable-autoexec --python-exit-code 1 -P "$here/$module.py" -- "$@"
}

master="$shop/versions/C07"
game="$shop/versions/D07"
charts="$shop/maps/D07"
basis="$shop/frames/D07"
palette="$shop/palettes/Tint06"
edit="$shop/bench/C07/edit.blend"
mkdir -p "$shop"
old_sea_shoulder take "$parent" "$shop/seed"
old_sea_shoulder comb "$parent" "$shop/rings"
"$python" "$here/loft.py" "$shop/seed" "$master" --level 3
"$python" "$here/tresses.py" "$shop/rings" "$master" --loose
if [[ -n "${2:-}" ]]; then
    # A saved 781 change to the five fabric fronts with unchanged topology.
    mkdir -p "${edit:h}"
    cp "$2" "$edit"
else
    old_sea_shoulder dress "$parent" "$master" "${edit:h}"
fi
old_sea_shoulder reduction "$edit" "$master" "$charts" --reuse "$here/transfer"
"$python" "$here/imprint.py" "$master" "$charts" "$game" "$shop/rings"
old_sea_shoulder dress "$parent" "$game" "$shop/bench/D07"
old_sea_shoulder tangent "$game" "$basis"
"$python" "$here/bake.py" "$master" "$game" "$charts" "$basis" "$palette" --size 4096 --colour
"$godot" --headless --path "$root/game" --script "$here/mill.gd" -- "$palette"
"$python" "$here/mount.py" "$bank" "$game" "$basis" "$shop/actors/Fit05"
print "FIBULA_HOME=${(q)shop} STRIDE_HOME=${(q)parent} ${(q)here}/View.command"
print "FIBULA_HOME=${(q)shop} ${(q)here}/Edit.command C07"

