#!/bin/zsh
# Reuse the same motion desk for playback or create a fresh workbench project.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
box="${G10_HOME:-$root/.local/old_sea_characters/dress/g10}"
case "${1:-}" in
  --high)
    app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
    [[ -x "$app" ]] || app=/Applications/Blender.app/Contents/MacOS/Blender
    [[ -e "$box/f5/full.blend" ]] || { print -u2 "请先恢复 $box/f5/full.blend";exit 1; }
    exec "$app" --factory-startup --disable-autoexec "$box/f5/full.blend" ;;
  --edit)
    exec "$here/../../../workbench/studio.command" open --source "$box/m4/edit.blend" \
        --project "$box/work-$(date +%Y%m%d-%H%M%S)-$$" --display top --frame 781 --view other ;;
esac
[[ -f "$box/m5/motion/motion.json" ]] || { print -u2 "缺少 $box/m5，请按 README.md 恢复试衣副本。"; exit 1; }
exec "$here/../../motion/View.command" --bundle "$box/m5/motion" "$@"
