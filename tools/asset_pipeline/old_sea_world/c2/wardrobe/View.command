#!/bin/zsh
# Use the shared motion desk. The blend and its R14 parent stay read-only.
set -eu
setopt extendedglob
here=${0:A:h}
root=${here:h:h:h:h:h}
family="$root/.local/old_sea_characters"
bank="$family/c23-motion/exports/Hair-M10"
out="$family/dress/exports/D10"
src="$here/FemaleMage-D10.blend"
mode=${1:---review}
case "$mode" in
  --edit)
    if [[ -n "${2:-}" ]]; then
        [[ "$2" == D[01][0-9][a-z]# ]] || { print -u2 '给出版本名，如 D07b'; exit 1; }
        src="$family/dress/versions/$2/edit.blend"
    fi
    [[ -f "$src" ]] || { print -u2 "本机没有 $src"; exit 1; }
    exec "$here/../../workbench/studio.command" open --source "$src" \
      --project "$family/dress/work-$(date +%Y%m%d-%H%M%S)-$$" --display top --frame 781 --view other ;;
  --compare|--manual|--review|--clips) ;;
  *) print -u2 '可选 --review、--manual、--clips、--compare 或 --edit [版本号]'; exit 1 ;;
esac
if [[ ! -e "$out" || ( "$mode" == --compare && ! -e "$bank" ) ]]; then
    app="${BLENDER:-$root/.local/blender/Blender.app/Contents/MacOS/Blender}"
    if [[ ! -x "$app" ]]; then app=/Applications/Blender.app/Contents/MacOS/Blender; fi
    [[ -x "$app" ]] || { print -u2 '请用 BLENDER 指定 Blender 4.5。'; exit 1; }
    opts=(-b --factory-startup --disable-autoexec --python-exit-code 1)
    mkdir -p "${bank:h}" "${out:h}"
    if [[ ! -e "$bank" ]]; then
        parent="$here/../studio-finish"
        "$app" "${opts[@]}" "$parent/FemaleMage-C23-Hair.blend" --python "$parent/hair/assemble.py" -- "${bank:h}/.r14-$$"
        mv -n "${bank:h}/.r14-$$/Hair-M10" "$bank"
        rmdir "${bank:h}/.r14-$$"
    fi
    if [[ ! -e "$out" ]]; then
        "$app" "${opts[@]}" "$src" --python "$here/publish.py" -- "${out:h}/.wear-$$" "$bank" --full
        mv -n "${out:h}/.wear-$$" "$out"
    fi
fi
for file in motion.json locks.glb body.glb garments.json tailoring.json; do
    [[ -s "$out/$file" ]] || { print -u2 "请检查 $out/$file"; exit 1; }
done
viewer="$here/../motion/View.command"
case "$mode" in
    --compare) exec "$viewer" --bundle "$out" --compare "$bank" --clips ;;
    --review) exec "$viewer" --bundle "$out" ;;
    *) exec "$viewer" --bundle "$out" "$mode" ;;
esac
