"""MaterialX constants are the portable layer. Directional paint, wear and weave stay explicit."""

import sys

import cv2
import numpy as np

from . import surface as api
from .bake import png


def colors(text):
    s = np.array(list(bytes.fromhex(text.lstrip("#")))) / 255.0
    return np.where(s > 0.04045, ((s + 0.055) / 1.055) ** 2.4, s / 12.92)


def srgb(linear):
    c = np.clip(np.array(list(linear)), 0, 1)
    return bytes(
        np.rint(np.where(c < 0.0031308, c * 12.92, c ** (1 / 2.4) * 1.055 - 0.055) * 255).astype("u1")
    ).hex()


def texture(kind, size=512):
    """Four packable, periodic fields. R/G = cross thread slopes, B = tone, A = worn stroke."""
    seed = int.from_bytes(kind.encode(), "little")
    rng = np.random.default_rng(seed)
    t = np.arange(size, dtype="f") / size
    x, y = np.meshgrid(t, t)

    def noise(w, h):
        values = rng.standard_normal((h, w)).astype("f")
        return cv2.remap(values, x * w, y * h, cv2.INTER_CUBIC, borderMode=cv2.BORDER_WRAP)

    def sine(phase):
        return np.sin(phase * np.pi * 2.0)

    def smooth(height, amount):
        if not amount:
            return height
        k = int(np.ceil(3 * amount))
        return cv2.GaussianBlur(np.pad(height, k, mode="wrap"), (2 * k + 1, 2 * k + 1), amount)[k:-k, k:-k]

    blot = noise(7, 6) * 0.55 + noise(16, 11) * 0.28 + noise(27, 35) * 0.17
    bristle = 0.55 * noise(62, 8) + 0.23 * noise(133, 18) + 0.22 * noise(232, 32)
    grit = noise(341, 325)
    if kind == "loom":
        # Paired threads alternate over and under. Slightly broken line and slub.
        u = x * 24 + noise(22, 5) * 0.038 + noise(38, 61) * 0.014
        v = y * 24 + noise(7, 38) * 0.034 + noise(48, 31) * 0.011
        a, b = sine(u + 0.25), sine(v + 0.25)
        cross = sine(0.5 * u + 0.25) * sine(0.5 * v + 0.25)
        height = 0.3 * (a + b) + cross * (a - b) * 0.37 + 0.14 * bristle + 0.12 * blot + 0.028 * grit
        paint = height * 0.49 + 0.29 * bristle + 0.17 * noise(4, 48) + 0.23 * blot + 0.08 * grit
        strength, sigma = 1.45, 0.85
    elif kind == "nap":
        lock = noise(113, 40) * 0.53 + noise(202, 87) * 0.41 + 0.28 * grit
        height = lock * 0.58 + 0.29 * blot + 0.31 * noise(38, 27)
        paint = 0.42 * blot + 0.4 * bristle + 0.8 * lock
        strength, sigma = 0.99, 0.83
    elif kind == "hide":
        # Surface cracks from the gap between the two closest periodic cells.
        from scipy.spatial import cKDTree

        sites = rng.random((377, 2))
        query = (
            np.column_stack(
                ((x + 0.008 * noise(14, 23) + 0.002 * grit).ravel(), (y + 0.009 * noise(25, 17)).ravel())
            )
            % 1.0
        )
        dist = cKDTree(sites, boxsize=1.0).query(query, k=2)[0]
        cracks = np.exp(-210.0 * (dist[:, 1] - dist[:, 0])).reshape(x.shape)
        height = 0.29 * noise(42, 36) - cracks + 0.07 * grit + 0.23 * blot
        paint = height * 0.73 + 0.19 * grit + 0.24 * blot
        strength, sigma = 1.35, 1.3
    elif kind == "cast":
        dents = np.minimum(0.0, noise(108, 116) + 1.7)
        tool = np.exp(-32.0 * (sine(x * 39 - y * 7 + blot * 0.37) ** 2))
        height = 0.39 * blot + 0.11 * bristle + 0.27 * dents + 0.044 * grit - 0.095 * tool
        paint = height * 0.79 + 0.25 * noise(27, 18) + 0.19 * bristle + 0.24 * grit
        strength, sigma = 1.0, 0.86
    elif kind == "mineral":
        gate = sine(x * 4 + y * 2 + noise(5, 6) * 0.46 + noise(13, 16) * 0.095 + grit * 0.01)
        paint = 0.47 * sine(gate * 1.5) + 0.6 * gate + 0.77 * blot + 0.06 * grit
        height = 0.08 * noise(9, 11) + 0.025 * gate
        strength, sigma = 0.8, 1.25
    elif kind == "brush":
        paint = 0.53 * bristle + 0.38 * blot + 0.26 * noise(36, 5)
        height = 0.53 * blot + 0.38 * bristle
        strength, sigma = 1.0, 1.35
    else:
        raise ValueError("未登记的材料工艺 " + kind)
    h = smooth(height, sigma)
    slopes = [(np.roll(h, -1, axis=i) - np.roll(h, 1, axis=i)) * strength for i in [1, 0]]
    return np.stack(
        (
            0.5 - 0.5 * slopes[0],
            0.5 - 0.5 * slopes[1],
            0.5 + paint * 0.32,
            0.5 + 0.23 * bristle + 0.24 * blot,
        ),
        2,
    )


def tiles(folder, paints):
    (folder / "maps").mkdir(exist_ok=True)
    for key in sorted({"brush"} | {paint["style"] for paint in paints.values()}):
        png(folder / "maps" / ("grain_" + key + ".png"), texture(key))


FIELDS = {
    "base_color": "base",
    "metalness": "metal",
    "specular_roughness": "rough",
    "sheen": "sheen",
    "sheen_color": "tint",
    "specular": "specular",
}


def exchange(path, paints, *, load=False):
    sys.path.insert(0, str(api.WORK / "modules"))
    try:
        import MaterialX as mx
    except ImportError as e:
        raise RuntimeError("请先运行 studio.command finish setup 安装独立的 MaterialX") from e
    if mx.__version__ != "1.39.6":
        raise RuntimeError("工作台使用 MaterialX 1.39.6")
    if load and (path.stat().st_size > 4_000_000 or b"include" in path.read_bytes().lower()):
        raise ValueError("这里只接受本地常量材料，无外部包含")
    libs = mx.createDocument()
    mx.loadLibraries(mx.getDefaultDataLibraryFolders(), mx.getDefaultDataSearchPath(), libs)
    doc = mx.createDocument()
    doc.setDataLibrary(libs)
    if load:
        options = mx.XmlReadOptions()
        options.readXIncludeFunction = None
        mx.readFromXmlFile(doc, str(path), mx.FileSearchPath(), options)
    else:
        for key, mat in paints.items():
            node = doc.addNode("standard_surface", key, "surfaceshader")
            for name, k in FIELDS.items():
                if k in {"base", "tint"}:
                    node.setInputValue(name, mx.Color3(*colors(mat[k])), "color3")
                else:
                    node.setInputValue(name, float(mat[k]), "float")
            doc.addMaterialNode("mat_" + key, node)
    ok, msg = doc.validate()
    if not ok:
        raise ValueError(msg)
    if load:
        result = {k: dict(v) for k, v in paints.items()}
        for key, mat in result.items():
            node = doc.getNode(key)
            if not node or node.getCategory() != "standard_surface":
                raise ValueError("缺少标准材料 " + key)
            for name, k in FIELDS.items():
                plug = node.getInput(name)
                if not plug or not plug.hasValueString():
                    raise ValueError(f"缺少 {key}.{name} 常量，不能接收程序节点")
                val = plug.getValue()
                if k in {"base", "tint"}:
                    mat[k] = srgb(val)
                else:
                    mat[k] = round(float(val), 6)
        return result
    mx.writeToXmlFile(doc, str(path))
    if exchange(path, paints, load=True) != paints:
        raise ValueError("MaterialX 回读与原色表有差异")
    return paints
