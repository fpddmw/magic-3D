#!/bin/zsh
# Append the entire scene into a new 781 project in the current studio.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
shop="$root/.local/old_sea_characters/dress/sculpt"
key=${1:-${SCULPT_EDITION:-S89}}
[[ "$key" != *[^a-zA-Z0-9_-]* ]] || { print -u2 '请给出版号。'; exit 1; }
src="$shop/bench/$key/edit.blend"
[[ -s "$src" ]] || { print -u2 "未找到 $src"; exit 1; }
exec "$here/../../../workbench/studio.command" open --source "$src" \
    --project "$shop/work/$key-$(date +%Y%m%d-%H%M%S)-$$" --display 2 --frame 781 --view front
