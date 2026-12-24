#!/bin/bash
# Double-click on macOS, or run ./tools/FreeHand.command --desk 3.
set -eu
cd "$(dirname "$0")/.."
engine="${GODOT:-$PWD/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$engine" ]]; then
  engine="$(command -v godot || true)"
fi
if [[ ! -x "$engine" ]]; then
  echo '没有找到 Godot 4.5，请用 GODOT 指定可执行文件。' >&2
  exit 1
fi
kernel=game/world_law/capabilities/quadrature
case "$(uname -s)" in
  Darwin) library="$kernel/bin/material_cells.dylib" ;;
  Linux)  library="$kernel/bin/material_cells.so" ;;
  *) echo '此启动器支持 macOS 或 Linux。' >&2; exit 1 ;;
esac
for source in "$kernel"/*.cpp "$kernel"/*.hpp; do
  if [[ ! -f "$library" || "$source" -nt "$library" ]]; then
    GODOT="$engine" sh "$kernel/build.sh"
    break
  fi
done
for shader in game/art_kit/B_media/{thermal/luminous_transport,matter/moving_interfaces}.glsl; do
  resource="$(sed -n 's|^path="res://\(.*\)"$|game/\1|p' "$shader.import")"
  if [[ ! -f game/.godot/extension_list.cfg || ! -f "$resource" || "$shader" -nt "$resource" ]]; then
    "$engine" --headless --path game --import
    break
  fi
done
echo '回车捕获鼠标，方向键也能瞄准。按 / 看按键，Esc 松手，关窗退出。'
exec "$engine" --path game --rendering-method forward_plus --resolution 1280x720 \
  res://art_lab/atomic_studio/hydric/FreeHand.tscn -- "$@"
