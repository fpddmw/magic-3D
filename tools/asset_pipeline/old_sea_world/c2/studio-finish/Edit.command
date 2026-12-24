#!/bin/zsh
# Open the character in the shared workbench. Only a new working copy is writable.
set -eu
here="${0:A:h}"
bench="$here/../../workbench/studio.command"
characters="${here:h:h:h:h:h}/.local/old_sea_characters"
case "${1:-R08}" in
    R08) revision=R08; source_file=FemaleMage-C23.blend ;;
    R09) revision=R09-05; source_file=FemaleMage-C23-R09.blend ;;
    R14) revision=R14b; source_file=FemaleMage-C23-Hair.blend ;;
    *) print -u2 '请选择 R08、R09 或 R14'; exit 1 ;;
esac
version="$characters/c23-studio/versions/$revision"
if [[ -f "$version/revision.json" ]]; then
    exec "$bench" open "$version" --display top --frame 781 --view other
fi

# The portable asset also works on a machine without the local version history.
project="$characters/c23-${revision:l}-$(date +%Y%m%d-%H%M%S)-$$"
exec "$bench" open --source "$here/$source_file" --project "$project" \
    --display top --frame 781 --view other
