#!/bin/zsh
# Keep each complete source chain in a new output directory.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="$root/.local/old_sea_characters"
master="$here/../../studio-finish/FemaleMage-C23-Hair.blend"
bank="$home/c23-motion/exports/Hair-M10"
base="${G02_HOME:-$home/dress/g02}"
dest=${1:-$home/dress/g10-$(date +%Y%m%d-%H%M%S)-$$}
dest=${dest:A}
app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
[[ -x "$app" ]] || app=/Applications/Blender.app/Contents/MacOS/Blender
[[ -f "$master" && -f "$bank/layers.motion.json" && -x "$app" ]] || { print -u2 '需要 R14b、Hair-M10 与 Blender 4.5。'; exit 1; }
[[ ! -e "$dest" ]] || { print -u2 "已有版本，请另选输出目录 $dest";exit 1; }
[[ -z "${2:-}" || "$2" == --recut ]] || { print -u2 '指定新目录，可附加 --recut 重新解布。';exit 1; }
mkdir -p "${dest:h}"
mkdir "$dest"
function old_sea_dress_pass() {
    local src=$1 tool=$2
    shift 2
    "$app" -b -t 8 --factory-startup --disable-autoexec "$src" --python-exit-code 1 --python "$tool.py" -- "$@"
}
if [[ ! -f "$base/d5B/0.npz" || ! -f "$base/d5A/1.npz" ]];then
    base="$dest/g02"
    for v in A B;do
        old_sea_dress_pass "$master" "$here/../g02/garment" "$v" "$base/p3$v" --saved
        old_sea_dress_pass "$master" "$here/../g02/sculpt" "$base/p3$v" "$base/d5$v" "$v"
    done
fi
paper="$dest/p3"
if [[ "${2:-}" == --recut ]];then
    for k in wing shawl blue;do old_sea_dress_pass "$master" "$here/draft" "$paper/$k" "$k";done
    old_sea_dress_pass "$master" "$here/draft" "$paper/fold" fold "$paper/blue"
    old_sea_dress_pass "$master" "$here/draft" "$paper/lap" lap "$paper/blue" "$paper/fold"
else
    old_sea_dress_pass "$master" "$here/draft" --saved "$paper"
fi
old_sea_dress_pass "$master" "$here/atelier" "$base" "$paper" "$dest/d4" high
old_sea_dress_pass "$dest/d4/S4.blend" "$here/finish" "$dest/f5"
old_sea_dress_pass "$master" "$here/motion" build "$base" "$paper" "$dest/d4" "$dest/m4"
old_sea_dress_pass "$dest/m4/edit.blend" "$here/motion" publish "$dest/m4/motion" "$bank" 14
old_sea_dress_pass "$master" "$here/lining" "$dest/m4/motion" "$dest/m5/motion"
print "试衣副本保留在 $dest"
