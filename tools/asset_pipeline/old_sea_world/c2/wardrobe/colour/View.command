#!/bin/zsh
# Non-destructive colour study. Pass --review to start continuous walking immediately.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="${REFIT_HOME:-$root/.local/old_sea_characters/dress/refit}"
bank="${REFIT_PACKAGE:-$home/actors/Refit21}"
palette="${REFIT_PALETTE:-$home/palettes/Tint06}"
godot="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$godot" ]]; then godot=/Applications/Godot.app/Contents/MacOS/Godot; fi
if [[ ! -x "$godot" ]]; then godot=$(command -v godot || true); fi
[[ -x "$godot" ]] || { print -u2 '请用 GODOT_BIN 指向 Godot 4.5。'; exit 1; }
export GODOT="$godot" PYTHONDONTWRITEBYTECODE=1
if [[ ! -s "$bank/motion.json" || ! -s "$palette/Mask.bc7" ]]; then
    print -u2 "未找到试穿包。请运行 $here/../refit/Build.command 后按输出提示启动。"
    exit 1
fi
if [[ ! -s "$root/.local/old_sea_workbench/dynamics/platform/tailoring.gdextension" ]]; then
    "$here/../../../workbench/studio.command" dynamics build
fi
opts=(--manual)
case "${1:-}" in
    --review) opts=(); shift ;;
    --clips) opts=(--clips); shift ;;
esac
exec "$godot" --path "$root/game" --windowed --resolution 1440x900 --audio-driver Dummy \
    res://art_lab/old_sea/colour/Colour.tscn -- --bundle "${bank:A}" --palette "${palette:A}" "${opts[@]}" "$@"
