#!/bin/zsh
# Reopen an immutable revision in a working copy. Rebuild it if no local history exists.
set -eu
here=${0:A:h}
characters="${here:h:h:h:h:h}/.local/old_sea_characters"
bench="$here/../../workbench/studio.command"
id=${1:-M10}
frame=10
case "$id" in
    M10) frame=12; ops=(--operations "$here/gaits/assemble-M10.json") ;;
    M09) ops=(--operations "$here/gaits/assemble.json") ;;
    M05|M06|M07|M08)
        ops=(--operations "$here/gaits/grip.json" --operations "$here/gaits/$id.motion.json") ;;
    M04) ops=(--operations "$here/assemble.json") ;;
    free) ops=(--operations "$here/free.json") ;;
    M00|M01|M01b|M01c|M02|M03)
        ops=(--operations "$here/grip.json" --operations "$here/studies/$id.motion.json") ;;
    *) print -u2 '可选 M00、M01、M01b、M01c、M02 至 M10 或 free'; exit 1 ;;
esac
version="$characters/c23-motion/versions/$id"
if [[ -f "$version/revision.json" ]]; then
    exec "$bench" open "$version" --display 1 --frame "$frame" --view rear
fi
project="$characters/c23-motion-$id-$(date +%Y%m%d-%H%M%S)-$$"
exec "$bench" open --source "$here/../studio-finish/FemaleMage-C23.blend" \
    --editable --frame 781 "${ops[@]}" --display 1 \
    --name "女法师 · 动作 · $id" --project "$project" --view rear
