#!/bin/sh
# Compile with the very engine used to run the project. The binding has no
# external numerical library and uses the stable C GDExtension interface.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
engine=${GODOT:-"$here/../../../../.local/godot/Godot.app/Contents/MacOS/Godot"}
if [ ! -x "$engine" ]; then engine=$(command -v "${GODOT:-godot}"); fi
work=$(mktemp -d "${TMPDIR:-/tmp}/material-cells.XXXXXXXX")
trap 'rm -f "$work/gdextension_interface.h" "$work/library"; rmdir "$work"' EXIT
(cd "$work" && "$engine" --headless --dump-gdextension-interface)
case "$(uname -sm)" in
    'Darwin arm64') flags="-dynamiclib -Wl,-install_name,@rpath/material_cells.dylib"; suffix=dylib ;;
    'Linux x86_64') flags="-shared -fPIC"; suffix=so ;;
    *) echo 'Select a compatible target in subcells.gdextension first.' >&2; exit 1 ;;
esac
mkdir -p "$here/bin"
"${CXX:-c++}" -std=c++17 -O3 -fvisibility=hidden -Wall -Wextra $flags \
    -I"$work" "$here/extension.cpp" "$here/material_cells.cpp" -o "$work/library"
mv "$work/library" "$here/bin/material_cells.$suffix"
