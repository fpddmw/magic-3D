#!/bin/zsh
# Reuse a recorded native revision. If absent, reconstruct a fresh local copy.
set -eu
here="${0:A:h}"
bench="$here/../../../workbench/studio.command"
root="${here:h:h:h:h:h:h}"
key="${1:-L12}"
case "$key" in
    L0[1-9]|L1[0-2]) ;;
    *) print -u2 '请选择 L01 至 L12。默认打开 L12。'; exit 1 ;;
esac
base="$root/.local/old_sea_characters/dress"
version="$base/form/versions/$key"
if [[ -f "$version/revision.json" && -f "$version/edit.blend" ]]; then
    exec "$bench" open "$version" --display 2 --frame 781 --view front
fi
app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
if [[ ! -x "$app" ]]; then
    app="/Applications/Blender.app/Contents/MacOS/Blender"
fi
if [[ ! -x "$app" ]]; then
    print -u2 '请用 BLENDER 指定 Blender 4.5 可执行文件。'; exit 1
fi
copy="$base/form-$key-$(date +%Y%m%d-%H%M%S)-$$"
"$app" -b --factory-startup --disable-autoexec --python-exit-code 49 \
    -P "$here/assemble.py" -- --standalone "$copy.blend" "$here/nets/$key.json"
exec "$bench" open --source "$copy.blend" --project "$copy" --display 2 --frame 781 --view front

