"""Explicit C1 archive adapter. Never imported by the native templates."""

import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import bpy

from .rig import open_source
from .transfer import ROOT

SAMPLE = ROOT.parent / "c1/r02/FemaleHeadR02.blend"


def build_sample(path):
    """Use the existing construction source only, never its game publishing function."""
    sys.path.insert(0, str(SAMPLE.parent))
    from model import build, make

    scene = make()
    build.arrange(scene)
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)


def open_sample():
    if SAMPLE.is_file():
        return open_source(SAMPLE)
    if not (SAMPLE.parent / "model.py").is_file():
        raise ValueError("本机没有 C1 历史试件，原生底网不依赖该目录")
    # The original construction function resets Blender to an empty file. Keep
    # this outside the UI process, even on checkout without the ignored .blend.
    with TemporaryDirectory(prefix="old-sea-") as folder:
        base = Path(folder) / "r02.blend"
        expr = (
            "import sys;sys.dont_write_bytecode=True;"
            "sys.path.insert(0,sys.argv[-2]);from studio.legacy import build_sample;"
            "build_sample(sys.argv[-1])"
        )
        subprocess.run(
            [
                bpy.app.binary_path,
                "-b",
                "--factory-startup",
                "--disable-autoexec",
                "--python-exit-code",
                "1",
                "--python-expr",
                expr,
                "--",
                str(ROOT),
                str(base),
            ],
            check=True,
        )
        return open_source(base)
