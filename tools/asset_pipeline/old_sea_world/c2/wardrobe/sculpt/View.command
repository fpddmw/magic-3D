#!/bin/zsh
# Same F4 runtime and driver as Refit21. The controller owns the default edition.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h}
studio="$here/../../../workbench"
home="$root/.local/old_sea_characters/dress/sculpt"
godot="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$godot" ]]; then godot=/Applications/Godot.app/Contents/MacOS/Godot; fi
if [[ ! -x "$godot" ]]; then godot=$(command -v godot || true); fi
[[ -x "$godot" ]] || { print -u2 '请用 GODOT_BIN 指向 Godot 4.5。'; exit 1; }
export GODOT="$godot" PYTHONDONTWRITEBYTECODE=1
edition="${SCULPT_EDITION:-S89}"
bank="${SCULPT_PACKAGE:-$home/actors/$edition}"
for f in motion.json body.glb locks.glb zones.json 05.json dynamics.f32; do
    if [[ ! -s "$bank/$f" ]]; then
        print -u2 "试穿包缺少 $bank/$f 。可用同目录的 Build.command 从制版源件另存重建。"
        exit 1
    fi
done
platform="$root/.local/old_sea_workbench/dynamics/platform"
lib="$platform/libtailoring.dylib"
[[ "$OSTYPE" == linux* ]] && lib="$platform/libtailoring.so"
for f in "$studio"/dynamics/native/*.(h|cpp) "$studio"/dynamics/upstream.lock; do
    if [[ ! -s "$platform/tailoring.gdextension" || ! -s "$lib" || "$f" -nt "$lib" ]]; then
        "$studio/studio.command" dynamics build
        break
    fi
done
opts=(--manual)
case "${1:-}" in
    --review) opts=(); shift ;;
    --clips) opts=(--clips); shift ;;
esac
exec "$godot" --path "$root/game" --windowed --resolution 1440x900 --audio-driver Dummy \
    res://art_lab/old_sea/sculpt/Sculpt.tscn -- --bundle "${bank:A}" "${opts[@]}" "$@"
