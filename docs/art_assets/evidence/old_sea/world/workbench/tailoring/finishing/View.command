#!/bin/zsh
set -eu
here="${0:A:h}"
root="${here:h:h:h:h:h:h:h:h}"
if (( $# )); then
    selected="$1"
else
    print '整装工艺     1 翻口和双织线     2 浮雕镶扣     3 四料同面'
    read -r 'selected?选 1–3 后回车，直接回车看扣件   '
fi
case "$selected" in
  1|fold)   name=fold; sha=a1fcc7019ac4a97d242dc863f03e7285183af7d36071c10c91978175c22c8b94 ;;
  2|inlay|'') name=inlay; sha=037248e9e9a2e144e86ca9dc9363bed07d09ec982245ca46f1cc01f3f1db9447 ;;
  3|swatch) name=swatch; sha=3eb03830ef713f6a49fc41f4e930969511e537364afc04cf3fdb951283cd1bd4 ;;
  *) print -u2 "请选择 1–3"; exit 2 ;;
esac
action="${2:-view}"
[[ "$action" == view || "$action" == open ]] || exit 2
file="$here/packages/$name.tar.xz"
cache="$root/.local/old_sea_workbench/finishing/published/$sha"
if [[ ! -f "$cache/$name/edition.json" ]]; then
    actual=$(shasum -a 256 "$file")
    [[ "${actual%% *}" == "$sha" ]] || { print -u2 "请检查包的来源和完整性"; exit 2; }
    mkdir -p "${cache:h}"
    stage=$(mktemp -d "${cache:h}/unpack.XXXXXXXX")
    tar -xJf "$file" -C "$stage"
    [[ ! -e "$cache" ]] || { print -u2 "已有不完整缓存，另存后重开 $cache"; exit 2; }
    mv "$stage" "$cache"
fi
exec "$root/tools/asset_pipeline/old_sea_world/workbench/studio.command" finish "$action" "$cache/$name"
