#!/bin/zsh
# Reuse the motion desk. Its reference slot appears at the left.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
box="${G02_HOME:-$root/.local/old_sea_characters/dress/g02}"
motion="$here/../../motion/View.command"
mode=${1:---compare}
case "$mode" in
  --edit|--high)
    v=${2:-B}
    [[ "$v" == [AB] ]] || { print -u2 '请选择 A 或 B。'; exit 1; }
    if [[ "$mode" == --high ]];then
        app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
        [[ -x "$app" ]] || app=/Applications/Blender.app/Contents/MacOS/Blender
        [[ -f "$box/d5$v/S4.blend" ]] || { print -u2 "缺少 $box/d5$v/S4.blend"; exit 1; }
        exec "$app" --factory-startup --disable-autoexec "$box/d5$v/S4.blend"
    fi
    exec "$here/../../../workbench/studio.command" open --source "$box/m4$v/edit.blend" \
        --project "$box/work-$(date +%Y%m%d-%H%M%S)-$$" --display top --frame 781 --view other ;;
  --compare) set -- --bundle "$box/m4B/motion" --compare "$box/m4A/motion" --clips ;;
  A|B) shift; set -- --bundle "$box/m4$mode/motion" "$@" ;;
  *) print -u2 '可选 --compare、A、B、--edit A|B、--high A|B'; exit 1 ;;
esac
for folder in "$@";do
    if [[ "$folder" == */motion && ! -f "$folder/motion.json" ]];then
        print -u2 "缺少 $folder，请按同目录 README.md 恢复试衣副本。"
        exit 1
    fi
done
exec "$motion" "$@"
