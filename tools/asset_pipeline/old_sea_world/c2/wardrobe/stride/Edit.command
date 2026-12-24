#!/bin/zsh
# Never record a new edit over a fitting used for review.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="${STRIDE_HOME:-$root/.local/old_sea_characters/dress/stride}"
case "${1:-S3}" in
    S0) key="S0a" ;;
    S1) key="S1" ;;
    S2) key="17-tacks" ;;
    S3) key="20-sweep" ;;
    *) print -u2 '可指定 S0、S1、S2、S3。默认打开 S3。'; exit 1 ;;
esac
src="$home/edits/$key/edit.blend"
[[ -s "$src" ]] || { print -u2 "请用 $here/Build.command 恢复母版。"; exit 1; }
exec "$here/../../../workbench/studio.command" open --source "$src" \
    --project "$home/work/$key-$(date +%Y%m%d-%H%M%S)-$$" --display 2 --frame 781 --view front
