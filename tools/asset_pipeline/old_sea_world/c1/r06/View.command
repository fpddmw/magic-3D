#!/bin/zsh
# macOS launcher for this isolated C1 review. The game's main scene stays intact.
set -eu
HERE=${0:A:h}
ROOT=${HERE:h:h:h:h:h}
GAME="$ROOT/game"
APP="${GODOT_BIN:-$ROOT/.local/godot/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$APP" ]]; then
    APP="/Applications/Godot.app/Contents/MacOS/Godot"
fi
if [[ ! -x "$APP" ]]; then
    APP=$(command -v godot || true)
fi
if [[ ! -x "$APP" ]]; then
    print -u2 '请用 GODOT_BIN 指向 Godot 4.5 的可执行文件。'
    exit 1
fi

# A checkout with no import cache only needs these two models. Stage them
# under the same res:// paths, without scanning other artists' work.
DIR=art_lab/old_sea/c1/r06
CACHE="$GAME/.godot/imported"
typeset -a models
models=(FemaleHeadR06.glb OriginalEyes.glb)
for model in $models; do
    source="$GAME/$DIR/$model"
    packed=$(sed -n 's/^path="res:\/\/\(.*\)"$/\1/p' "$source.import")
    if [[ -z "$packed" || ! -s "$GAME/$packed" || "$source" -nt "$GAME/$packed" || "$source.import" -nt "$GAME/$packed" ]]; then
        staging=$(mktemp -d "${TMPDIR:-/tmp}/old-sea-portrait.XXXXXXXX")
        trap '[[ -z "${staging:-}" ]] || /bin/rm -r -- "$staging"' EXIT
        mkdir -p "$staging/$DIR" "$CACHE"
        print 'config_version=5\n[application]\nconfig/name="Old Sea Portrait"' > "$staging/project.godot"
        for asset in $models; do
            cp "$GAME/$DIR/$asset" "$GAME/$DIR/$asset.import" "$staging/$DIR/"
        done
        print '正在为人物 6 准备两件白模…'
        "$APP" --headless --path "$staging" --import
        cp "$staging"/.godot/imported/*.scn "$staging"/.godot/imported/*.md5 "$CACHE/"
        /bin/rm -r -- "$staging"
        staging=""
        break
    fi
done
exec "$APP" --path "$GAME" --windowed --resolution 1440x810 --audio-driver Dummy "res://$DIR/FemaleHeadStudyR06.tscn"

