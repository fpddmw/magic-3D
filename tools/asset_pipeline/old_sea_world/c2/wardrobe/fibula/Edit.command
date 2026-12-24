#!/bin/zsh
# Copy the local sculpt document into the existing workbench.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
shop="${FIBULA_HOME:-$root/.local/old_sea_characters/dress/fibula}"
key=${1:-C07}
[[ "$key" == [A-D][0-9][0-9](R|) ]] || { print -u2 '请给出高模或游戏面版号，例如 C07、D07。'; exit 1; }
src="$shop/bench/$key/edit.blend"
[[ -s "$src" ]] || { print -u2 "未找到 $src"; exit 1; }
exec "$here/../../../workbench/studio.command" open --source "$src" \
    --project "$shop/work/$key-$(date +%Y%m%d-%H%M%S)-$$" --display 2 --frame 781 --view front

