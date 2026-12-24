#!/bin/zsh
# Open a dressing in the existing motion desk without changing the game entry.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
parent="${STRIDE_HOME:-$root/.local/old_sea_characters/dress/stride}"
shop="${FIBULA_HOME:-$root/.local/old_sea_characters/dress/fibula}"
godot="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$godot" ]]; then godot=/Applications/Godot.app/Contents/MacOS/Godot; fi
if [[ ! -x "$godot" ]]; then godot=$(command -v godot || true); fi
[[ -x "$godot" ]] || { print -u2 '请用 GODOT_BIN 指向 Godot 4.5。'; exit 1; }
bank="$shop/actors/Fit05"
cloth="$shop/palettes/Tint06"
opts=()
case "${1:-}" in
    --compare) opts=(--compare "$parent/motion/live-S3" --clips); shift ;;
esac
[[ -s "$bank/motion.json" && -s "$cloth/Mask.bc7" ]] || {
    print -u2 "缺少试穿包。请从 $here/Build.command 另存并按输出提示打开。"
    exit 1
}
exec "$godot" --path "$root/game" --audio-driver Dummy --windowed --resolution 1440x810 \
    res://art_lab/old_sea/fibula/Shoulder.tscn -- --bundle "${bank:A}" --palette "${cloth:A}" "${opts[@]}" "$@"

