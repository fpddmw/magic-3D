#!/bin/zsh
# Use a new directory for every cut. Production through the existing studio modules.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="$root/.local/old_sea_characters"
master="$here/../../studio-finish/FemaleMage-C23-Hair.blend"
bank="$home/c23-motion/exports/Hair-M10"
dest=${1:-$home/dress/g02-$(date +%Y%m%d-%H%M%S)-$$}
dest=${dest:A}
opt=(--saved)
case "${2:-}" in
  --recut) opt=() ;;
  '') ;;
  *) print -u2 '指定新的输出目录，可附加 --recut 重新落布。'; exit 1 ;;
esac
[[ ! -e "$dest" ]] || { print -u2 "保留已有版本，请另选路径 $dest";exit 1; }
app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
[[ -x "$app" ]] || app=/Applications/Blender.app/Contents/MacOS/Blender
[[ -f "$master" && -f "$bank/layers.motion.json" && -x "$app" ]] || { print -u2 '需要 R14b、Hair-M10 与 Blender 4.5，见 README.md。'; exit 1; }
mkdir -p "${dest:h}"
mkdir "$dest"
function studio_dress_step() {
    local src=$1 tool=$2
    shift 2
    "$app" -b --factory-startup --disable-autoexec "$src" --python-exit-code 1 --python "$here/$tool.py" -- "$@"
}
for v in A B; do
    studio_dress_step "$master" garment "$v" "$dest/p3$v" "${opt[@]}"
    studio_dress_step "$master" sculpt "$dest/p3$v" "$dest/d5$v" "$v"
    studio_dress_step "$master" fit_motion build "$v" "$dest/p3$v" "$dest/d5$v" "$dest/m4$v"
    studio_dress_step "$dest/m4$v/edit.blend" fit_motion publish "$v" "$dest/m4$v/motion" "$bank" 14
done
print "试衣副本已保留在 $dest"
