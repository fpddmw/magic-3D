#!/bin/zsh
# The white-body study only. Keep the game entry and the workbench defaults intact.
set -eu
here=${0:A:h}
if [[ "${1:-}" == --m09 || "${1:-}" == --compare-m09 ]]; then
    mode=$1
    shift
    old="${here:h:h:h:h:h}/.local/old_sea_characters/c23-motion/exports/M09"
    if [[ ! -f "$old/body.glb" || ! -f "$old/motion.json" ]]; then
        print -u2 '本机缺 M09 存档。请按同目录 README.md 的 M09 命令恢复。'
        exit 1
    fi
    if [[ "$mode" == --compare-m09 ]]; then
        set -- --compare "$old" --clips "$@"
    else
        set -- --bundle "$old" "$@"
    fi
elif [[ "${1:-}" == --compare-m04 ]]; then
    shift
    old="${here:h:h:h:h:h}/game/art_lab/old_sea/motion/mage"
    set -- --compare "$old" --clips "$@"
fi
exec "$here/../../workbench/studio.command" motion --scene \
    res://art_lab/old_sea/motion/FemaleMageMotion.tscn "$@"
