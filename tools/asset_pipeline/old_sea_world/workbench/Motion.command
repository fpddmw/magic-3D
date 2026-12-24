#!/bin/zsh
# Playback of workbench motion packages. Pass the result first, the reference second.
set -eu
here=${0:A:h}
root=${here:h:h:h:h}
if [[ "${1:-}" == edit ]]; then
    shift
    trial="$root/.local/old_sea_workbench/motion/sleeve/versions/planted"
    if [[ -z "${1:-}" && ! -f "$trial/revision.json" ]]; then
        data="$root/docs/art_assets/evidence/old_sea/world/workbench/motion/inputs"
        exec "$here/studio.command" open --base body --editable --pose probe --frame 6 --show guide rod \
          --operations "$data/source.json" --operations "$data/pin.json" --operations "$data/sole.json"
    fi
    exec "$here/studio.command" open "${1:-$trial}"
fi
scene=res://art_lab/old_sea/motion/MotionDesk.tscn
custom=0
if [[ "${1:-}" == --scene && "${2:-}" == res://art_lab/old_sea/motion/*.tscn ]]; then
    scene="$2"
    custom=1
    shift 2
elif [[ -z "${1:-}" ]]; then
    demo="$root/docs/art_assets/evidence/old_sea/world/workbench/motion/examples"
    set -- "$demo/planted" "$demo/incoming"
fi
app="${GODOT_BIN:-$root/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$app" ]]; then
    app=/Applications/Godot.app/Contents/MacOS/Godot
fi
if [[ ! -x "$app" ]]; then
    app=$(command -v godot || true)
fi
if [[ ! -x "$app" ]]; then
    print -u2 '请用 GODOT_BIN 指向 Godot 4.5。'
    exit 1
fi
if (( custom )); then
    exec "$app" --path "$root/game" --windowed --resolution 1440x810 --audio-driver Dummy "$scene" -- "$@"
fi
if [[ ! -f "$1/motion.json" ]]; then
    print -u2 "未找到交接清单 $1/motion.json"
    exit 1
fi
args=(--bundle "${1:A}")
if [[ -n "${2:-}" ]]; then
    args+=(--compare "${2:A}")
fi
exec "$app" --path "$root/game" --windowed --resolution 1440x810 --audio-driver Dummy \
    "$scene" -- "${args[@]}"
