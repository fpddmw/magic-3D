#!/bin/zsh
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
box="${P08_HOME:-$root/.local/old_sea_characters/dress/p08/delivery}"
case "${1:-}" in
    --gold)
        exec "${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}" --factory-startup --disable-autoexec "$box/gold/Goldsmith.blend" ;;
    --edit)
        exec "$here/../../../workbench/studio.command" open --source "$box/source/edit.blend" \
            --project "$box/work-$(date +%Y%m%d-%H%M%S)-$$" --display top --frame 781 --view other ;;
    --fit)
        shift
        exec "$here/../../motion/View.command" --bundle "$box/fit" --require-panels "$@" ;;
esac
[[ -f "$box/player/paint/index.json" ]] || { print -u2 "请先恢复 $box 或用 Build.command 生成新副本并指定 P08_HOME。";exit 1; }
exec "$here/../../motion/View.command" --bundle "$box/player" --require-panels "$@"
