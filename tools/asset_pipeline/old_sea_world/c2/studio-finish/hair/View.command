#!/bin/zsh
# One entry for the local R14 fitting, its parent and the editable workbench.
set -eu
here=${0:A:h}
studio=${here:h}
root=${studio:h:h:h:h:h}
viewer="$studio/../motion/View.command"
exports="$root/.local/old_sea_characters/c23-motion/exports"
current="$exports/Hair-M10"
previous="$exports/R09-M10"
mode=${1:---compare}
case "$mode" in
    --edit) exec "$studio/Edit.command" R14 ;;
    --compare|--manual|--review|--clips) ;;
    *) print -u2 '可选 --compare、--manual、--review、--clips 或 --edit'; exit 1 ;;
esac
mkdir -p "$exports"
if [[ ! -e "$current" ]]; then
    app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
    if [[ ! -x "$app" ]]; then app=/Applications/Blender.app/Contents/MacOS/Blender; fi
    source_file="$studio/FemaleMage-C23-Hair.blend"
    if [[ ! -f "$source_file" ]]; then source_file="$studio/FemaleMage-C23-R09.blend"; fi
    if [[ ! -f "$source_file" || ! -x "$app" ]]; then
        print -u2 '请先恢复 Studio R14 或 R09 原件，并用 BLENDER 指定 Blender 4.5。'
        exit 1
    fi
    scratch=$(mktemp -d "$exports/.hair-XXXXXXXX")
    print '正在用工作台原件重建本机动作包…'
    "$app" -b --factory-startup --disable-autoexec --python-exit-code 1 "$source_file" \
       --python "$here/assemble.py" -- "$scratch/out"
    mv "$scratch/out/Hair-M10" "$current"
    if [[ -f "$scratch/out/FemaleMage-C23-Hair.blend" ]]; then
        mv -n "$scratch/out/FemaleMage-C23-Hair.blend" "$studio/"
    fi
    rmdir "$scratch/out" "$scratch"
fi
for part in motion.json body.glb locks.glb; do
    if [[ ! -s "$current/$part" ]]; then
        print -u2 "动作包不完整，请将 $current 移至备份处后重开。"
        exit 1
    fi
done
case "$mode" in
    --compare)
        if [[ ! -e "$previous" && -f "$studio/FemaleMage-C23-R09.blend" ]]; then
            "$studio/../../workbench/studio.command" make \
                --source "$studio/FemaleMage-C23-R09.blend" --editable --frame 781 \
                --operations "$studio/../motion/gaits/assemble-M10.json" \
                --name "女法师 · R09 · M10" --display 2 --motion-package "$previous" --motion-volume 14
        fi
        if [[ -f "$previous/motion.json" ]]; then
            exec "$viewer" --bundle "$current" --compare "$previous" --clips
        fi
        print -u2 '缺少 R09 对照片，单独打开长发。'
        exec "$viewer" --bundle "$current" --clips ;;
    --review) exec "$viewer" --bundle "$current" ;;
    *) exec "$viewer" --bundle "$current" "$mode" ;;
esac
