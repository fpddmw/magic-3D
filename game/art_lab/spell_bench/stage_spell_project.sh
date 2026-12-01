#!/bin/sh
# Copy resources to keep imports and script runs out of the concurrent editor cache.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
game="$root/game"
stage="$root/.local/spell_build/project"
mkdir -p "$stage/art_kit" "$stage/art_lab/scenes" "$stage/.godot/imported"
cp "$game/project.godot" "$stage/project.godot"
cp "$game/icon.svg" "$stage/icon.svg"
sed -i '' 's@run/main_scene=.*@run/main_scene="res://art_lab/spell_bench/SpellBench.tscn"@' "$stage/project.godot"
rsync -a --exclude='/architecture' "$game/art_kit/" "$stage/art_kit/"
rsync -a "$game/assets" "$game/runtime" "$game/world_law" "$game/data" "$stage/"
rsync -a "$game/art_lab/spell_bench" "$game/art_lab/wa_b1" "$game/art_lab/wa_b2" "$stage/art_lab/"
cp "$game/art_lab/scenes/stage.gd" "$stage/art_lab/scenes/stage.gd"
rsync -a --ignore-existing "$game/.godot/imported/" "$stage/.godot/imported/"
"$root/.local/godot/Godot.app/Contents/MacOS/Godot" --headless --path "$stage" --import
for generated in "$stage"/art_kit/spells/textures/*.png.import; do
	[ -f "$generated" ] || continue
	cp "$generated" "$game/art_kit/spells/textures/"
done
