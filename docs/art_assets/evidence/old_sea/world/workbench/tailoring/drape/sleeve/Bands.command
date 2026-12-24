#!/bin/zsh
set -eu
here=${0:A:h}
studio="$here/../../../../../../../../../tools/asset_pipeline/old_sea_world/workbench/studio.command"
exec "$studio" motion "$here" "$here/bands"
