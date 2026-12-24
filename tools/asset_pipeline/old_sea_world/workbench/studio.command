#!/bin/zsh
set -eu
here="${0:A:h}"
if [[ "${1:-}" == finish ]]; then
    export PYTHONDONTWRITEBYTECODE=1
    shift
    if [[ "${1:-}" == open ]]; then
        shift
        set -- finish-open "$@"
    else
        exec "${PANEL_PYTHON:-$here/../../../../.local/char3d/venv/bin/python}" "$here/finishing/desk.py" "$@"
    fi
fi
if [[ "${1:-}" == dynamics ]]; then export PYTHONDONTWRITEBYTECODE=1; fi
if [[ "${1:-}" == dynamics && "${2:-}" == open ]]; then
    shift 2
    set -- dynamics-open "$@"
elif [[ "${1:-}" == dynamics ]]; then
    shift
    exec "${PANEL_PYTHON:-$here/../../../../.local/char3d/venv/bin/python}" "$here/dynamics/studio.py" "$@"
fi
if [[ "${1:-}" == panel-skin ]]; then
    shift
    exec "${PANEL_PYTHON:-$here/../../../../.local/char3d/venv/bin/python}" "$here/studio/panel_skin.py" "$@"
fi
if [[ "${1:-}" == motion ]]; then
    shift
    exec "$here/Motion.command" "$@"
fi
if [[ "${1:-}" == paper-setup ]]; then
    paper="$here/../../../../.local/old_sea_workbench/paper"
    if ! command -v uv >/dev/null; then
        echo '安装纸样环境需要 uv。也可在工作台 paper 环境用 Python 3.11 按清单手动安装。' >&2
        exit 1
    fi
    if [[ ! -x "$paper/bin/python" ]]; then
        uv venv --python 3.11 "$paper"
    fi
    uv pip install --python "$paper/bin/python" -r "$here/library/paper-requirements.txt"
    exec "$paper/bin/python" -I "$here/paper.py"
fi
app="${BLENDER:-$here/../../../../.local/blender/Blender.app/Contents/MacOS/Blender}"
if [[ ! -x "$app" ]]; then
    app="/Applications/Blender.app/Contents/MacOS/Blender"
fi
if [[ ! -x "$app" ]]; then
    echo '请用 BLENDER 指定 Blender 4.5 可执行文件。' >&2
    exit 1
fi
if (( $# == 0 )); then
    set -- home
fi
if [[ "$1" == *.blend ]]; then
    set -- open --source "$@"
elif [[ -f "$1/S4.blend" && -f "$1/fit-0.json" ]]; then
    set -- drape-open "$@"
elif [[ "$1" == *.json || -f "$1/revision.json" ]]; then
    set -- open "$@"
fi
mode=(-b)
if [[ "$1" == open || "$1" == home || "$1" == drape-open || "$1" == dynamics-open || "$1" == finish-open ]]; then
    mode=()
fi
exec "$app" "${mode[@]}" --factory-startup --disable-autoexec --python-exit-code 1 \
    --python "$here/workbench.py" -- "$@"

