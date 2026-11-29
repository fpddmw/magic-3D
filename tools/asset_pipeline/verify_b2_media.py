# /// script
# requires-python = "==3.11.*"
# dependencies = [
#   "bpy==4.5.3", "numpy==1.26.4", "manifold3d==3.5.5", "scipy==1.15.3",
#   "pillow==13.0.0", "jsonschema==4.26.0", "lark", "PyOpenGL==3.1.10; sys_platform == 'darwin'",
# ]
# ///
"""Read-only B2-L3 audit. Requires gdparse (gdtoolkit 4.5) on PATH.
Shader bodies compile with glslangValidator or macOS offscreen OpenGL, without a game import.
Run: uv run --no-project --script tools/asset_pipeline/verify_b2_media.py
"""
import hashlib
import contextlib
import ctypes as ct
import ctypes.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

# Local helper imports must not create __pycache__ in the shared tools directory.
sys.dont_write_bytecode = True
import numpy as np
from lark import Lark
from PIL import Image
from build_b1_chunks import GLB, edge_uses, solid, weld
from verify_b1_media import check_json, check_wave, exact_object, resource

GAME = Path(__file__).resolve().parents[2] / "game"
MEDIA = GAME / "art_kit/media"
FAMILIES = GAME / "art_kit/families"
PILLAR = FAMILIES / "F11_ice_pillar"
VEIL = FAMILIES / "F08_open_veil"
CORE = FAMILIES / "F01_core"
SOURCE = GAME / "assets/vfx_source/media_water_thermal"
SLOTS = {
    "water": {"materials": "exterior veil wet_film freeze_front", "particles": "attach trail burst ripple",
              "audio": "wave drop pour", "decals": "wet_film"},
    "thermal": {"materials": "core veil heat_haze scorch freeze_front", "particles": "attach burst melt_drip",
                "audio": "fire scorch steam", "decals": "scorch"},
}


def medium(name):
    # Exact commissioned subset of Batch 0 contracts.gd::_medium and _fields.
    fields = {"id": name, "nature": "water" if name == "water" else "fire",
              "presentation": "media_" + name, "kind": "material" if name == "water" else "effect"}
    if name == "water":
        fields.update(state="liquid", density_kg_m3=998.0)
    check_json(MEDIA / name / "profile.json", exact_object(**{k: {"const": v} for k, v in fields.items()}))
    extensions = {"materials": "tres", "particles": "tscn", "audio": "wav", "decals": "tscn"}
    sections = {}
    for group, keys in SLOTS[name].items():
        uri = {"type": "string", "pattern": r"^res://art_kit/media/(water|thermal)/[\w/]+\." + extensions[group] + "$"}
        sections[group] = exact_object(**dict.fromkeys(keys.split(), uri))
    data = check_json(MEDIA / name / "behavior.json", exact_object(id={"const": "media_" + name}, **sections))
    for group in sections:
        for uri in data[group].values():
            resource(uri)
    return data


def images(name):
    folder = MEDIA / name / "textures"
    required = {
        "water": {"wave_normal", "current", "shore", "wet_albedo", "wet_orm", "foam", "ripple"},
        "thermal": {"convection", "ember_crust", "scorch", "rime", "steam", "flame"},
    }
    assert required[name] <= {p.stem for p in folder.glob("*.png")}, (name, "missing texture")
    release = json.loads((GAME.parent / "docs/art_assets/evidence/lookdev/ld_gate1_audit.json").read_text())
    updated = folder if name == "water" else MEDIA / "thermal/lookdev"
    prefix = updated.relative_to(GAME).as_posix() + "/"
    inventory = {GAME / key: entry for key, entry in release["assets"]["runtime_textures"].items()
                 if key.startswith(prefix)}
    assert inventory and set(inventory) == set(updated.glob("*.png")), updated
    for path, entry in inventory.items():
        assert hashlib.sha256(path.read_bytes()).hexdigest() == entry["sha256"], path
        with Image.open(path) as image:
            assert list(image.size) == entry["pixels"]
    if name == "water":
        return
    for path in sorted(folder.glob("*.png")):
        with Image.open(path) as img, Image.open(SOURCE / path.name) as master:
            img.load()
            master.load()
            assert master.size == (1024, 1024) and master.mode == img.mode
            expected = master.resize(img.size, Image.Resampling.LANCZOS)
            assert np.array_equal(img, expected), path
            data = np.asarray(img) / 255.
            assert img.width == img.height and img.width in (128, 256, 512, 1024)
            assert data.ndim == 3 and data.std(axis=(0, 1)).max() > .006, path
            if img.mode == "RGBA":
                alpha = data[:, :, 3]
                assert alpha.max() > .35 and not alpha[[0, -1], :].any() and not alpha[:, [0, -1]].any(), path
            else:
                for axis in (0, 1):
                    seam = abs(data.take(0, axis) - data.take(-1, axis)).mean()
                    assert seam < 3 * abs(np.diff(data, axis=axis)).mean() + 2 / 255, path
            if path.stem == "wave_normal":
                assert np.max(abs(np.linalg.norm(2 * data - 1, axis=2) - 1)) < .008
                assert data[:, :, 2].min() > .5
    with Image.open(SOURCE / "water_height16.png") as height:
        assert height.size == (1024, 1024) and np.asarray(height).max() > 32768


# Parse the Godot 4 text-resource syntax used by these files, including nested Variants,
# dictionaries, array constructors, NodePaths and StringName animation-library keys.
RESOURCE_GRAMMAR = Lark(r"""
    start: section+
    section: "[" NAME attribute* "]" attribute*
    attribute: KEY "=" value
    ?value: SIGNED_NUMBER | ESCAPED_STRING | "&" ESCAPED_STRING | "true" | "false" | "null"
          | NAME "(" [values] ")" | "[" [values] "]" | "{" [pairs] "}"
    values: value ("," value)*
    pairs: value ":" value ("," value ":" value)*
    KEY: /[\w\/]+/
    %import common.CNAME -> NAME
    %import common.SIGNED_NUMBER
    %import common.ESCAPED_STRING
    %import common.WS
    %ignore WS
""", parser="lalr")
EXT = re.compile(r'^\[ext_resource type="(\w+)" path="([^"]+)" id="([^"]+)"\]', re.M)


def shader_source(path):
    return re.sub(r'^#include "([^"]+)"', lambda m: shader_source(resource(m[1])), path.read_text(), flags=re.M)


def text_resource(path):
    body = path.read_text()
    try:
        RESOURCE_GRAMMAR.parse(body)
    except Exception as exc:
        raise ValueError(f"Invalid resource syntax in {path}") from exc
    refs = {}
    for kind, uri, key in EXT.findall(body):
        dest = resource(uri)
        assert key not in refs, (path, key)
        refs[key] = dest
        if dest.suffix == ".tres":
            actual = re.match(r'\[gd_resource type="(\w+)"', dest.read_text())[1]
            assert actual == kind or (kind == "Material" and actual in {"ShaderMaterial", "StandardMaterial3D", "ORMMaterial3D"}), (path, uri, kind)
    subs = re.findall(r'^\[sub_resource type="\w+" id="([^"]+)"\]', body, re.M)
    assert len(subs) == len(set(subs)), path
    assert set(re.findall(r'ExtResource\("([^"]+)"\)', body)) == set(refs), path
    assert set(re.findall(r'SubResource\("([^"]+)"\)', body)) == set(subs), path
    assert int(re.search(r'load_steps=(\d+)', body)[1]) == 1 + len(refs) + len(subs), path
    if body.startswith('[gd_resource type="ShaderMaterial"'):
        shader = shader_source(refs[re.search(r'shader = ExtResource\("([^"]+)"\)', body)[1]])
        textures = re.findall(r'uniform sampler2D (\w+)\s*:\s*([^;]+);', shader)
        bound = set(re.findall(r'^shader_parameter/(\w+)', body, re.M))
        for name, hints in textures:
            if "hint_depth_texture" not in hints and "hint_screen_texture" not in hints:
                assert name in bound, (path, name)
        assert bound <= set(re.findall(r'uniform \w+ (\w+)', shader)), path
    return set(refs.values())


def particles(data):
    for key, uri in data["particles"].items():
        path = resource(uri)
        expected = {
            "media_water": {"attach": "foam_attach", "trail": "melt_drip", "burst": "water_pour_splash", "ripple": "ripple"},
            "media_thermal": {"attach": "ember_ignite", "burst": "steam_evaporate", "melt_drip": "melt_drip"},
        }
        assert path.stem == expected[data["id"]][key], (uri, key)
        body = path.read_text()
        emitters = re.findall(r'^\[node name="([^"]+)" type="GPUParticles3D"[^\]]*\]\n([^\[]+)', body, re.M)
        assert emitters and all("draw_pass_1 = ExtResource" in p and "process_material = SubResource" in p
                                for _, p in emitters), path
        assert all(f'local_coords = {"true" if key == "attach" else "false"}' in p for _, p in emitters), path
        if key in ("burst", "ripple"):
            assert all("one_shot = true" in p and "emitting = true" in p for _, p in emitters)
            root = emitters[0][0]
            tails = {("." if n == root else n): float(re.search(r'lifetime = ([\d.]+)', p)[1])
                     * (2 - float(re.search(r'explosiveness = ([\d.]+)', p)[1])) for n, p in emitters}
            finish = re.search(r'\[connection signal="finished" from="([^"]+)" to="\." method="queue_free"', body)
            assert finish and tails[finish[1]] == max(tails.values()), path
        if key in ("trail", "melt_drip"):
            assert "emitting = false" in body and 'method="queue_free"' in body
            binding = next(resource(uri) for typ, uri, _ in EXT.findall(body) if typ == "Script")
            assert "tree_exiting.connect(release" in binding.read_text()


def check_solid(vertices, indices):
    positions, tris = weld(vertices, indices)
    for incidence in edge_uses(tris).values():
        assert len(incidence) == 2 and incidence[0][1] != incidence[1][1], "unpaired or inverted edge"
    a, b, c = positions[tris].transpose(1, 0, 2)
    normals = np.cross(b - a, c - a)
    assert np.linalg.norm(normals, axis=1).min() > 1e-13, "degenerate face"
    volume = np.einsum("ij,ij->", a, normals) / 6
    assert volume > 0, volume
    mesh = solid(positions, tris)
    assert len(mesh.decompose()) == 1 and mesh.genus() == 0 and np.isclose(volume, mesh.volume())
    return mesh


def chunk_overlap(rest, manifest, frame):
    """Compare both registered F11 rest solids with actual on-disk B1 shards, including COM offsets."""
    parts = json.loads(manifest.read_text())
    chunks = GLB(resource(parts["mesh"]))
    volume = 0.
    intersection = 0.
    for shard in parts["chunks"]:
        surfaces, center = chunks.mesh(shard["mesh_node"])
        vertices, faces = [], []
        for p in surfaces:
            points = chunks.array(p["attributes"]["POSITION"]) + center
            faces.extend(len(vertices) + chunks.array(p["indices"]).reshape(-1, 3).astype(int))
            vertices.extend(points @ frame[:, :3].T + frame[:, 3])
        shard_mesh = solid(*weld(vertices, faces))
        volume += shard_mesh.volume()
        intersection += (rest ^ shard_mesh).volume()
    difference = (volume + rest.volume() - 2 * intersection) / rest.volume()
    assert abs(difference) < 3e-6, (manifest, difference)
    return len(parts["chunks"]), difference


def geometry():
    spec = json.loads((PILLAR / "spec.json").read_text())
    glb = GLB(resource(spec["carrier"]))
    assert {m["name"] for m in glb.doc["meshes"]} == set(spec["configurations"])
    scene = resource(spec["scene"]).read_text()
    for mesh in glb.doc["meshes"]:
        form = mesh["name"]
        config = spec["configurations"][form]
        [p], origin = glb.mesh(form)
        assert not origin.any() and mesh["extras"]["targetNames"] == spec["shape_keys"]
        attrs = p["attributes"]
        pos, uv, uv2 = (glb.array(attrs[k]).astype(float) for k in ("POSITION", "TEXCOORD_0", "TEXCOORD_1"))
        assert np.isfinite(uv).all() and np.ptp(uv, axis=0).min() > 0.5
        assert np.allclose(uv2.min(axis=0), 0) and np.allclose(uv2.max(axis=0), 1)
        assert np.allclose(uv2[:, 0], (pos[:, 1] - pos[:, 1].min()) / np.ptp(pos[:, 1]), atol=2e-6)
        indices = glb.array(p["indices"]).reshape(-1, 3)
        rest = check_solid(pos, indices)
        grow, freeze = (glb.array(t["POSITION"]) for t in p["targets"])
        assert np.max(abs(grow[:, 1])) > 1 and np.max(abs(freeze[:, [0, 2]])) > .12
        for f in (.015, .25, .55, .85):
            shape = check_solid(pos + grow * min((1 - f) / .985, 1) + freeze * (1 - f), indices)
            assert 0 < shape.volume() < rest.volume()
        if form == "Column":
            cap_y = config["walkable_cap_y_m"]
            size = config["rest_size_m"]
            assert np.allclose(np.ptp(pos, axis=0), size)
            top = pos[indices[np.isclose(pos[indices, 1], cap_y).all(axis=1)]]
            areas = np.cross(top[:, 1] - top[:, 0], top[:, 2] - top[:, 0]) / 2
            assert len(top) and (areas[:, 1] > 0).all() and np.isclose(sum(areas[:, 1]), size[0] * size[2])
        marker = re.search(r'\[node name="' + config["chunk_frame"] + r'" type="Marker3D".*?\]\n([^\[]*)', scene)
        assert marker
        transform = re.search(r'transform = Transform3D\(([^)]+)\)', marker[1])
        frame = np.eye(4)[:3]
        if transform:
            values = np.fromstring(transform[1], sep=",")
            frame = np.column_stack((values[:9].reshape(3, 3).T, values[9:]))
        n, diff = chunk_overlap(rest, resource(config["chunk_manifest"]), frame)
        print(f"{form}: {len(indices)} triangles, closed/rest {rest.volume():.7f} m³, {n} shards, relative difference {diff:.2g}")


@contextlib.contextmanager
def shader_compiler():
    executable = shutil.which("glslangValidator")
    if executable:
        def compile_glsl(src, stage):
            proc = subprocess.run([executable, "--stdin", "-S", stage], input=src, text=True, capture_output=True)
            if proc.returncode:
                raise ValueError(proc.stdout + proc.stderr)
        yield compile_glsl
        return
    if sys.platform != "darwin":
        raise RuntimeError("Install glslangValidator for the offline shader syntax check")
    from OpenGL import GL
    lib = ct.CDLL(ctypes.util.find_library("OpenGL"))
    # Create a headless OpenGL 4.1 core-profile compiler context via CGL.
    pix, ctx, count = ct.c_void_p(), ct.c_void_p(), ct.c_int()
    attrs = (ct.c_int * 3)(99, 0x4100, 0)
    assert lib.CGLChoosePixelFormat(attrs, ct.byref(pix), ct.byref(count)) == 0
    try:
        assert lib.CGLCreateContext(pix, None, ct.byref(ctx)) == 0
        assert lib.CGLSetCurrentContext(ctx) == 0

        def compile_glsl(src, stage):
            handle = GL.glCreateShader(GL.GL_VERTEX_SHADER if stage == "vert" else GL.GL_FRAGMENT_SHADER)
            try:
                GL.glShaderSource(handle, src)
                GL.glCompileShader(handle)
                if not GL.glGetShaderiv(handle, GL.GL_COMPILE_STATUS):
                    raise ValueError(GL.glGetShaderInfoLog(handle).decode())
            finally:
                GL.glDeleteShader(handle)
        yield compile_glsl
    finally:
        lib.CGLSetCurrentContext(None)
        if ctx:
            lib.CGLDestroyContext(ctx)
        lib.CGLDestroyPixelFormat(pix)


def compile_shader(path, compile_glsl):
    # Retain the actual shader functions and uniforms. Stand in for Godot's spatial
    # built-ins and validate the Godot-only declarations before removing their hints.
    src = re.sub(r'//[^\n]*', '', shader_source(path))
    assert src.count("shader_type spatial;") == 1
    src = src.replace("shader_type spatial;", "")
    src = re.sub(r"\bpatch\b", "surface_patch", src)  # GLSL tessellation reserves this Godot identifier.
    modes = re.search(r'render_mode ([\w, ]+);', src)
    assert modes and set(modes[1].replace(" ", "").split(",")) <= {
        "cull_back", "specular_disabled", "blend_mix", "unshaded", "depth_draw_never",
        "specular_schlick_ggx", "fog_disabled", "diffuse_burley", "depth_test_disabled", "blend_mul", "cull_disabled"}
    src = src.replace(modes[0], "")
    hint = r'(?:repeat_enable|repeat_disable|filter_linear_mipmap_anisotropic|filter_linear_mipmap|filter_linear|filter_nearest|source_color|hint_normal|hint_screen_texture|hint_depth_texture|hint_range\([\d., ]+\)|instance_index\(\d+\))'
    src = re.sub(r'(uniform \w+ \w+)\s*:\s*' + hint + r'(?:\s*,\s*' + hint + r')*', r'\1', src)
    src = src.replace("instance uniform", "uniform")
    # Separate entry points at matching braces. Unbalanced braces must fail validation.
    stages = {}
    for m in re.finditer(r'void (vertex|fragment|light)\s*\(\s*\)\s*\{', src):
        level = 1
        for i in range(m.end(), len(src)):
            level += (src[i] == "{") - (src[i] == "}")
            if level == 0:
                stages[m[1]] = src[m.start():i + 1]
                break
        assert level == 0, path
    assert "fragment" in stages
    for fn in stages.values():
        src = src.replace(fn, "")
    # Godot emits only reachable functions into each stage; fragment-only derivatives
    # in shared includes must not be emitted into a vertex translation unit.
    helpers = {}
    for m in re.finditer(r'(?m)^(?:float|vec[234]|mat[234]|bool|void) (\w+)\([^;{}]*?\)\s*\{', src):
        level = 1
        for i in range(m.end(), len(src)):
            level += (src[i] == "{") - (src[i] == "}")
            if level == 0:
                helpers[m[1]] = src[m.start():i+1]
                break
    builtins = """#version 410 core
const float TAU = 6.283185307;
const float PI = 3.14159265;
uniform mat4 MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX, INV_PROJECTION_MATRIX;
mat4 MODELVIEW_MATRIX;
mat3 MODELVIEW_NORMAL_MATRIX;
uniform vec4 INSTANCE_CUSTOM, COLOR;
uniform vec3 VIEW, CAMERA_POSITION_WORLD, LIGHT, LIGHT_COLOR;
uniform float ATTENUATION;
uniform vec2 SCREEN_UV, UV, UV2, VIEWPORT_SIZE;
vec3 NORMAL, TANGENT, BINORMAL;
uniform float TIME;
vec3 VERTEX;
"""
    for stage, fn in stages.items():
        vertex = stage == "vertex"
        source = builtins
        if not vertex:
            source += "vec3 ALBEDO, EMISSION, NORMAL_MAP; float ROUGHNESS, SPECULAR, ALPHA, NORMAL_MAP_DEPTH, AO, CLEARCOAT, CLEARCOAT_ROUGHNESS; vec3 DIFFUSE_LIGHT;\n"
        reachable = fn
        used = set()
        while True:
            extra = [k for k in helpers if k not in used and re.search(r"\b"+k+r"\s*\(",reachable)]
            if not extra: break
            used.update(extra)
            reachable += "".join(helpers[k] for k in extra)
        stage_source = src
        for k, body in helpers.items():
            if k not in used: stage_source = stage_source.replace(body,"")
        source += stage_source.replace("varying ", "out " if vertex else "in ")
        source += fn.replace("void " + stage, "void main", 1)
        try:
            compile_glsl(source, "vert" if vertex else "frag")
        except Exception as exc:
            raise ValueError(f"{path.name} / {stage}: {exc}") from exc


def main():
    dependencies = set()
    for name in SLOTS:
        d = medium(name)
        images(name)
        particles(d)
        cues = [resource(uri) for uri in d["audio"].values()]
        assert set(cues) == set((MEDIA / name / "audio").glob("*.wav"))
        assert len({round(check_wave(wav)) for wav in cues}) == len(cues), cues
        print(f"{name}: schemas, published Gate 1 textures, material bindings and PCM checks passed")
    paths = [path for folder in (PILLAR, VEIL, MEDIA / "water", MEDIA / "thermal")
             for path in sorted(folder.iterdir()) if path.suffix in (".tscn", ".tres")]
    for path in paths:
        dependencies.update(text_resource(path))
    thermal_art = set((MEDIA / "thermal/lookdev").glob("*.png"))
    assert thermal_art <= dependencies
    assert set((MEDIA / "water/textures").glob("*.png")) <= dependencies
    for name in ("scorch.png", "rime.png"):
        assert MEDIA / "thermal/textures" / name in dependencies
    shaders = sorted((MEDIA / "water").glob("*.gdshader")) + sorted((MEDIA / "thermal").glob("*.gdshader")) + [VEIL / "veil.gdshader"]
    with shader_compiler() as compiler:
        for path in shaders:
            compile_shader(path, compiler)
    gdparse = shutil.which(os.environ.get("GDPARSE", "gdparse"))
    if not gdparse:
        raise RuntimeError("Set GDPARSE to gdtoolkit 4.5's gdparse, or put it on PATH")
    subprocess.run([gdparse, CORE / "core.gd", VEIL / "veil.gd", PILLAR / "pillar.gd"], check=True)
    print(f"{len(paths)} Godot text resources, {len(shaders)} shaders, 3 GDScripts parsed offline")
    geometry()


if __name__ == "__main__":
    main()
