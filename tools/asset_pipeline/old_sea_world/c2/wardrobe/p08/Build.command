#!/bin/zsh
# Reopen the preserved fit or a user-edited project and publish a new, non-destructive branch.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="$root/.local/old_sea_characters"
g10="${G10_HOME:-$home/dress/g10}"
bank="$home/c23-motion/exports/Hair-M10"
app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
game="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
python="${PANEL_PYTHON:-$root/.local/char3d/venv/bin/python}"
dest=${1:-$home/dress/p08/release-$(date +%Y%m%d-%H%M%S)-$$}
dest=${dest:A}
[[ ! -e "$dest" ]] || { print -u2 "请选择未使用的目录 $dest";exit 1; }
for required in "$app" "$python" "$game" "$g10/m4/edit.blend" "$g10/f5/full.blend" "$bank/layers.motion.json"; do
    [[ -f "$required" ]] || { print -u2 "输入缺失 $required";exit 1; }
done
export PYTHONDONTWRITEBYTECODE=1
mkdir -p "$dest/source"
cp -p "${P08_EDIT:-$g10/m4/edit.blend}" "$dest/source/edit.blend"
cp -R "$g10/m4/papers" "$dest/source/"
function sea_wardrobe_project() {
    local input=$1 script=$2
    shift 2
    "$app" -b -t 8 --factory-startup --disable-autoexec "$input" --python-exit-code 1 -P "$script" -- "$@"
}
sea_wardrobe_project "$dest/source/edit.blend" "$here/../g10/motion.py" publish "$dest/export" "$bank" 14
sea_wardrobe_project "$here/../../studio-finish/FemaleMage-C23-Hair.blend" "$here/../g10/lining.py" "$dest/export" "$dest/lining"
"$here/../../../workbench/studio.command" panel-skin "$dest/lining" "$here/layers.json" "$dest/layers"
if [[ -n "${P08_GOLD:-}" ]];then
    cp -R "${P08_GOLD:A}" "$dest/gold"
else
    "$app" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$here/goldsmith.py" -- "$dest/gold"
fi
"$app" -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$here/pavement.py" -- "$dest/gold"
sea_wardrobe_project "$g10/f5/full.blend" "$here/relief.py" "$dest/surfaces"
export PYTHONPATH="$here/../../../workbench/studio"
"$python" "$here/sculpt.py" "$dest/layers" "$dest/fit"
"$python" "$here/set_stones.py" "$dest/fit" "$dest/gold" "$dest/clay"
"$python" "$here/bind.py" "$dest/clay" "$dest/gold" "$dest/rig"
"$python" "$here/paint.py" "$dest/rig" "$dest/surfaces" "$dest/gold" "$dest/player"
"$game" --headless --path "$root/game" --script "$here/pack.gd" -- "$dest/player"
print "可运行目录 $dest/player"
