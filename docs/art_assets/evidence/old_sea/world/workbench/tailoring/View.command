#!/bin/zsh
set -eu
here=${0:A:h}
root=${here:h:h:h:h:h:h:h}
exec "$root/tools/asset_pipeline/old_sea_world/workbench/studio.command" motion "$here/finished" "$here/source"
