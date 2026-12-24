#!/bin/zsh
# The dedicated scene inherits the motion desk. The game entry stays untouched.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
home="${STRIDE_HOME:-$root/.local/old_sea_characters/dress/stride}"
app="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$app" ]]; then app=/Applications/Godot.app/Contents/MacOS/Godot; fi
if [[ ! -x "$app" ]]; then app=$(command -v godot || true); fi
[[ -x "$app" ]] || { print -u2 '请用 GODOT_BIN 指向 Godot 4.5。'; exit 1; }
edition=S3
trial_args=()
case "${1:-}" in
    --unshaped) edition=S1; shift ;;
    --compare) trial_args=(--compare "$home/motion/live-S1" --clips); shift ;;
esac
bank="$home/motion/live-$edition"
if [[ ! -s "$bank/motion.json" || ( ${#trial_args} -gt 0 && ! -s "$home/motion/live-S1/motion.json" ) ]]; then
    print -u2 "缺少试穿副本。请运行 $here/Build.command 并按提示打开新生成的工程。"
    exit 1
fi
exec "$app" --path "$root/game" --windowed --resolution 1440x810 --audio-driver Dummy \
    res://art_lab/old_sea/stride/Stride.tscn -- --bundle "$bank" "${trial_args[@]}" "$@"
