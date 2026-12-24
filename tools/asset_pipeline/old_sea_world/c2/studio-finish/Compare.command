#!/bin/zsh
# Compare the two meshes with the same M10 actions and the existing Godot room.
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h}
base="$root/game/art_lab/old_sea/motion/gaits"
fitted="$root/.local/old_sea_characters/c23-motion/exports/R09-M10"
viewer="$here/../motion/View.command"

if [[ ! -d "$fitted" ]]; then
    # Recreate only the local motion package from the portable source.
    mkdir -p "${fitted:h}"
    "$here/../../workbench/studio.command" make \
        --source "$here/FemaleMage-C23-R09.blend" --editable --frame 781 \
        --operations "$here/../motion/gaits/assemble-M10.json" \
        --name "女法师 · R09 · M10" --display 2 --motion-package "$fitted" --motion-volume 14
fi
if [[ "${1:-}" == --manual ]]; then
    exec "$viewer" --bundle "$fitted" --manual
fi
exec "$viewer" --bundle "$fitted" --compare "$base" --clips --compare-r08
