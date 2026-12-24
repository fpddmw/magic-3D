#!/bin/zsh
# Reopen the recorded S0–S3 fits in a fresh directory. A raw cloth solve
# need not be bit-identical on another machine, so retain those results.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="$root/.local/old_sea_characters"
app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
if [[ ! -x "$app" ]]; then app=/Applications/Blender.app/Contents/MacOS/Blender; fi
python="${PANEL_PYTHON:-$root/.local/char3d/venv/bin/python}"
body="$here/../../studio-finish/FemaleMage-C23-Hair.blend"
bank="$home/c23-motion/exports/Hair-M10"
dest=${1:-$home/dress/stride-copy-$(date +%Y%m%d-%H%M%S)-$$}
dest=${dest:A}
[[ ! -e "$dest" ]] || { print -u2 "请为新副本选择一个未占用的目录。$dest 已存在。";exit 1; }
for item in "$app" "$python" "$body" "$here/../p08/master/Staff.glb" "$here/patterns.tar.xz"; do
    [[ -f "$item" ]] || { print -u2 "请恢复输入 $item";exit 1; }
done
"$python" -c 'import numpy, scipy'
mkdir -p "$dest"
tar -xJf "$here/patterns.tar.xz" -C "$dest"
function old_sea_sewn_copy() {
    local tool="$1"
    shift
    "$app" -b -t 8 --factory-startup --disable-autoexec --python-exit-code 1 -P "$here/$tool.py" -- "$@"
}
if [[ ! -s "$bank/body.glb" || ! -s "$bank/locks.glb" || ! -s "$bank/motion.json" ]]; then
    "$app" -b -t 8 --factory-startup --disable-autoexec "$body" --python-exit-code 1 \
        -P "$here/../../studio-finish/hair/assemble.py" -- "$dest/actor"
    bank="$dest/actor/Hair-M10"
fi
old_sea_sewn_copy last "$dest/last"
old_sea_sewn_copy workroom S0 "$dest/edits/S0a" "$dest/11-sewn"
old_sea_sewn_copy workroom S1 "$dest/edits/S1" "$dest/07-quiet" "$dest/12-hand"
old_sea_sewn_copy workroom S2 "$dest/edits/17-tacks" "$dest/17-tacks"
old_sea_sewn_copy workroom S3 "$dest/edits/20-sweep" "$dest/20-sweep"
for stage in S1 S3; do
    input="$dest/edits/S1"
    if [[ "$stage" == S3 ]]; then input="$dest/edits/20-sweep"; fi
    old_sea_sewn_copy proxy "$input" "$dest/panels/$stage"
    "$python" "$here/bind.py" "$bank" "$dest/last" "$dest/panels/$stage" "$dest/motion/live-$stage" --locks
done
print "已生成 $dest"
print "STRIDE_HOME=${(q)dest} ${(q)here}/View.command"
print "STRIDE_HOME=${(q)dest} ${(q)here}/Edit.command S3"
