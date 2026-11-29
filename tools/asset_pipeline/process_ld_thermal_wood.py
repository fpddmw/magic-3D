"""Bake the thermal look-dev media from unmodified ImageGen masters. Python + Pillow + NumPy."""
from pathlib import Path
import hashlib
import json
import struct

import numpy as np
from PIL import Image, ImageFilter

GAME = Path(__file__).resolve().parents[2] / "game"
SOURCE = GAME / "assets/vfx_source/lookdev_thermal_wood"
MEDIA = GAME / "art_kit/media/thermal/lookdev"
VEIL = GAME / "art_kit/families/F08_open_veil"
SIZE = 1024


def pixels(image):
    return np.asarray(image, dtype=np.float32) / 255


def save(name, data):
    dest = MEDIA / (name + ".png")
    image = Image.fromarray(np.uint8(np.clip(data, 0, 1) * 255 + .5))
    if name.startswith("contact_"):
        image = image.resize((512, 512), Image.Resampling.LANCZOS)
    image.save(dest)
    # Godot's default alpha-border repair would destroy RGB relief where A = unlit.
    # Keep the import UID assigned by the editor on subsequent bakes.
    sidecar = dest.with_suffix(".png.import")
    if not sidecar.exists():
        uri = "res://" + dest.relative_to(GAME).as_posix()
        key = hashlib.md5(uri.encode()).hexdigest()
        cache = f"res://.godot/imported/{dest.name}-{key}.ctex"
        sidecar.write_text(f'''[remap]

importer="texture"
type="CompressedTexture2D"
path="{cache}"
metadata={{"vram_texture": false}}

[deps]

source_file="{uri}"
dest_files=["{cache}"]

[params]

compress/mode=0
mipmaps/generate=true
process/fix_alpha_border=false
detect_3d/compress_to=0
''')


def slope(height, strength):
    # Differentiate the photographed relief. G is tangent-up (image rows point down).
    dy, dx = np.gradient(height)
    normals = np.stack((-dx * strength, dy * strength, np.ones_like(dx)), axis=-1)
    normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
    return normals[..., :2] * .5 + .5


def flipbook(name, master):
    width = master.width
    cell = SIZE // 4
    frames = []
    for i in range(16):
        x, y = i % 4, i // 4
        box = tuple(round(v * width / 4) for v in (x, y, x + 1, y + 1))
        frame = pixels(master.crop(box).resize((cell, cell), Image.Resampling.LANCZOS))
        # Taper the source crop over its last few pixels before filtering across atlas cells.
        rim = np.minimum(np.arange(cell), np.arange(cell)[::-1])
        feather = np.minimum(rim[:, None], rim[None, :]).clip(0, 9) / 9
        if name == "fire":
            # R = opacity source, G = temperature proxy from exposed red/green/white.
            opacity = np.sqrt(frame[..., 0])
            heat = frame[..., 0] * .37 + frame[..., 1] * .48 + frame[..., 2] * .15
            tile = np.stack((opacity * feather, heat * feather, frame[..., 2] * feather), -1)
        else:
            density = frame[..., 1] * feather
            relief = Image.fromarray(np.uint8(density * 255)).filter(ImageFilter.GaussianBlur(1.8))
            # Linear RGB data: two signed slope channels and lit volumetric density.
            tile = np.dstack((slope(pixels(relief), 8), density))
        frames.append(tile)
    save(name + "_4x4", np.vstack([np.hstack(frames[k:k + 4]) for k in range(0, 16, 4)]))


def surface(name, master):
    rgb = pixels(master.resize((SIZE, SIZE), Image.Resampling.LANCZOS))
    r, g, b = rgb.transpose(2, 0, 1)
    incandescent = np.clip((r - np.maximum(g * .96, b) - .022) * 2.1, 0, 1)
    relief = g if name != "oak" else .25 * r + .61 * g + .14 * b
    if name == "oak":
        save("oak_color", rgb)
    elif name == "char":
        # Remove baked hot color from the unlit crust; emission can now extinguish.
        save("char_color", np.stack((g, g, np.minimum(b, g)), -1))
    roughness = np.clip(.89 - .55 * relief, 0, 1)
    # Packed linear map. RG normal, B roughness (basalt: shell luminance), A ember mask.
    save(name + "_relief", np.dstack((slope(relief, 3.2), relief if name == "basalt" else roughness,
                                     incandescent if name != "oak" else relief)))
    if name == "char":
        # Contact-only spawns project a small feathered patch on the existing beam.
        u = np.linspace(-1, 1, SIZE)
        radius = (u[:, None] / .97) ** 2 + (u[None, :] / .94) ** 2
        edge = np.clip((1 - radius + (relief - .2) * .32) * 4.0, 0, 1)
        save("contact_char", np.dstack((g, g, np.minimum(b, g), edge)))
        save("contact_embers", np.dstack((incandescent, incandescent * (.08 + .47 * g),
                                         incandescent * .012, edge)))


def wick_carrier():
    # Take real attachment points and ALL five morph deltas from the authored cloth.
    raw = (VEIL / "F08_open_veil.glb").read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    original = json.loads(raw[20:20 + size])
    binary = raw[28 + size:]

    def original_array(index):
        a = original["accessors"][index]
        def read(field, count, width, dtype):
            view = original["bufferViews"][field["bufferView"]]
            assert "byteStride" not in view
            return np.frombuffer(binary, dtype, count=count * width, offset=view.get("byteOffset", 0)
                                 + field.get("byteOffset", 0)).reshape(count, width)
        width = int(a["type"][-1])
        data = np.zeros((a["count"], width), dtype="<f4")
        if "bufferView" in a:
            data[:] = read(a, a["count"], width, "<f4")
        if "sparse" in a:
            s = a["sparse"]
            dtype = {5121: "u1", 5123: "<u2", 5125: "<u4"}[s["indices"]["componentType"]]
            ids = read(s["indices"], s["count"], 1, dtype).ravel()
            data[ids] = read(s["values"], s["count"], width, "<f4")
        return data

    doc = {"asset": {"version": "2.0", "generator": "process_ld_thermal_wood.py"},
           "scene": 0, "scenes": [{"nodes": [0, 1]}], "nodes": [], "meshes": [],
           "bufferViews": [], "accessors": []}
    payload = bytearray()

    def append_array(array, bounds=False):
        is_index = array.ndim == 1
        data = np.ascontiguousarray(array, dtype="<u2" if is_index else "<f4")
        view = {"buffer": 0, "byteOffset": len(payload), "byteLength": data.nbytes}
        doc["bufferViews"].append(view)
        payload.extend(data.tobytes())
        payload.extend(bytes(-len(payload) % 4))
        acc = {"bufferView": len(doc["bufferViews"]) - 1, "count": len(data),
               "type": "SCALAR" if is_index else "VEC" + str(data.shape[1]),
               "componentType": 5123 if is_index else 5126}
        if bounds:
            acc.update(min=data.min(axis=0).tolist(), max=data.max(axis=0).tolist())
        doc["accessors"].append(acc)
        return len(doc["accessors"]) - 1

    for mesh_index, mesh in enumerate(original["meshes"]):
        p = mesh["primitives"][0]
        domain = original_array(p["attributes"]["TEXCOORD_1"])
        rng = np.random.default_rng(808)  # attachment placement only
        roots = []
        for row in range(4):
            for col in range(9):
                target = [(col + rng.uniform(.15, .85)) / 9, (row + rng.uniform(.12, .88)) / 4]
                roots.append(np.argmin(((domain - target) ** 2).sum(axis=1)))
        def attached(index):
            return np.repeat(original_array(index)[roots], 4, axis=0)
        count = len(roots)
        corners = np.tile([[0, 1], [1, 1], [1, 0], [0, 0]], (count, 1))
        centers = attached(p["attributes"]["POSITION"])
        centers[:, :2] += (corners - .5) * [1e-3, -1e-3]
        colors = np.ones((count, 4))
        colors[:, :3] = rng.uniform(.05, .95, (count, 3))
        attrs = {"POSITION": append_array(centers, True), "NORMAL": append_array(np.tile([0, 0, 1], (count * 4, 1))),
                 "TEXCOORD_0": append_array(corners), "TEXCOORD_1": append_array(attached(p["attributes"]["TEXCOORD_1"])),
                 "COLOR_0": append_array(np.repeat(colors, 4, axis=0))}
        indices = (4 * np.arange(count)[:, None] + [0, 1, 2, 0, 2, 3]).flatten()
        primitive = {"attributes": attrs, "indices": append_array(indices),
                     "targets": [{"POSITION": append_array(attached(t["POSITION"]), True)} for t in p["targets"]]}
        doc["meshes"].append({"name": mesh["name"], "primitives": [primitive], "extras": mesh["extras"],
                              "weights": mesh["weights"]})
        doc["nodes"].append({"name": mesh["name"], "mesh": mesh_index})
    doc["buffers"] = [{"byteLength": len(payload)}]
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    chunks = struct.pack("<I4s", len(header), b"JSON") + header + struct.pack("<I4s", len(payload), b"BIN\0") + payload
    (VEIL / "thermal_wicks.glb").write_bytes(struct.pack("<4sII", b"glTF", 2, len(chunks) + 12) + chunks)


def main():
    MEDIA.mkdir(exist_ok=True)
    for name, asset in json.loads((SOURCE / "prompts.json").read_text())["assets"].items():
        path = SOURCE / asset["file"]
        assert hashlib.sha256(path.read_bytes()).hexdigest() == asset["sha256"]
        with Image.open(path) as image:
            assert image.width == image.height and 1024 <= image.width <= 2048
            bake = flipbook if name in ("fire", "steam") else surface
            bake(name, image.convert("RGB"))
    wick_carrier()


if __name__ == "__main__":
    main()
