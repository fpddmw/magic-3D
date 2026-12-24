"""Build pinned adapters outside the repository's shipping resources. No Blender or pip imports."""

import ctypes as ct
import functools
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import tempfile
from zipfile import ZipFile

import numpy as np

HERE = Path(__file__).resolve().parent
WB = HERE.parent
ROOT = WB.parents[3]
WORK = ROOT / ".local/old_sea_workbench/finishing"
ARCHIVE = WB / "library/finish-source.zip"
LOCK = "7b0d9025fd397fcbf4a74652b9d4c440bb2f228204d60247346d36022699189e"


def sha(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def dump(file, data):
    Path(file).write_text(json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False) + "\n")


def read(path):
    return json.loads(Path(path).read_text())


@functools.cache
def native():
    if sha(ARCHIVE) != LOCK:
        raise ValueError("展片与切线源码校验不符")
    root = WORK / "native"
    root.mkdir(exist_ok=True, parents=True)
    bridge = HERE / "surface.cpp"
    name = f"{platform.system()}-{platform.machine()}-{LOCK[:12]}-{sha(bridge)[:16]}.so"
    path = root / name
    if not path.is_file():
        with tempfile.TemporaryDirectory(dir=root) as tmp:
            with ZipFile(ARCHIVE) as archive:
                archive.extractall(tmp)
            base = ["-O3", "-fPIC", "-DNDEBUG"]
            subprocess.run(
                [os.environ.get("CC", "cc"), *base, "-c", "mikk/mikktspace.c", "-o", "mikk.o"],
                cwd=tmp,
                check=True,
            )
            subprocess.run(
                [
                    os.environ.get("CXX", "c++"),
                    *base,
                    "-std=c++17",
                    "-pthread",
                    "-dynamiclib" if platform.system() == "Darwin" else "-shared",
                    "-Imikk",
                    "-Ixatlas",
                    str(bridge),
                    "xatlas/xatlas.cpp",
                    "mikk.o",
                    "-o",
                    name,
                ],
                cwd=tmp,
                check=True,
            )
            (Path(tmp) / name).replace(path)
    lib = ct.CDLL(str(path))
    ptr, integer = ct.c_void_p, ct.c_int
    lib.arrange.argtypes = [integer, ptr, integer, integer, ptr]
    lib.unwrap.argtypes = [integer, ptr, ptr, integer, ptr, integer, integer, ptr]
    lib.tangent.argtypes = [integer, ptr, ptr, ptr, ptr, ptr]
    lib.lookup.argtypes = [integer, integer, ptr, ptr, ptr, ptr]
    return lib


def _buffers(*arrays):
    for x in arrays:
        if x.dtype not in (np.float32, np.uint32, np.int32) or not x.flags.c_contiguous:
            raise ValueError("展片输入应为连续 32 位缓冲")
    return [x.ctypes.data for x in arrays]


def _check(tri, *fields):
    n = len(fields[0])
    if (
        not len(tri)
        or len(tri.shape) != 2
        or tri.shape[1] != 3
        or tri.min() < 0
        or tri.max() >= n
        or any(len(x) != n or not np.isfinite(x).all() for x in fields)
    ):
        raise ValueError("检查输入面的角标与坐标")


def frame_uv(sizes, res, gutter):
    size = np.ascontiguousarray(sizes, np.float32)
    if not len(size) or size.shape[1:] != (2,) or not (size > 0).all():
        raise ValueError("片内物理尺寸不成立")
    result = np.empty((len(size), 4, 2), "f")
    edge = native().arrange(len(size), size.ctypes.data, res, gutter, result.ctypes.data)
    if edge <= 0 or not np.isfinite(result).all():
        raise ValueError(f"材质域打包失败 {edge}")
    # Protect the outside as well as the chart interiors.
    return result * (1.0 - 2 * gutter / res) + gutter / res, edge


def unwrap(p, n, tri, resolution, gutter):
    _check(tri, p, n)
    _buffers(tri)
    assert p.shape[1] == n.shape[1] == 3
    uv = np.empty((tri.size, 2), "f")
    charts = native().unwrap(
        len(p), *_buffers(p, n), tri.size, tri.ctypes.data, resolution, gutter, uv.ctypes.data
    )
    if charts <= 0:
        raise ValueError(f"自动展开失败，检查退化面 {charts}")
    return uv, charts


def mikk(p, n, uv, tri):
    _check(tri, p, n, uv)
    assert p.shape[1] == n.shape[1] == 3 and uv.shape[1] == 2
    tg = np.empty((tri.size, 4), "f")
    if not native().tangent(len(tri), *_buffers(tri, p, n, uv, tg)) or not np.isfinite(tg).all():
        raise ValueError("切线生成失败")
    return tg


def lookup(tri, uv, side):
    _check(tri, uv)
    assert uv.shape[1] == 2
    owner = np.full((side, side), -1, np.int32)
    weight = np.empty((side, side, 3), "f")
    overlaps = native().lookup(side, len(tri), *_buffers(tri, uv, owner, weight))
    if overlaps:
        raise ValueError(f"{overlaps} 处 UV 面内重叠，检查开口、负尺度或精简率")
    return owner, weight
