#!/bin/zsh
# Select physical surfaces, see original shapes and guide axes in the existing workbench.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="${REFIT_HOME:-$root/.local/old_sea_characters/dress/refit}"
bank="${1:-$home/actors/Refit21}"
export PYTHONDONTWRITEBYTECODE=1
[[ -s "$bank/fitting.json" ]] || { print -u2 "请先用 $here/Build.command 另存试穿。"; exit 1; }
exec "$here/../../../workbench/studio.command" dynamics open "${bank:A}"
