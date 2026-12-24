"""Production front end to F6–F10 in studio.command. All builds create a distinct folder."""

import argparse
import os
from pathlib import Path
import re
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from finishing import surface as api
from finishing import bake, pigment

APP = os.environ.get("GODOT", str(api.ROOT / ".local/godot/Godot.app/Contents/MacOS/Godot"))
GAME = api.ROOT / "game"
ROOM = "res://art_lab/old_sea/motion/finishing/"


def identifier(k):
    if not re.fullmatch("[A-Za-z][A-Za-z0-9_]{0,39}", k):
        raise ValueError(f"部件与材料键限 40 个 ASCII 字母、数字、下划线，首字符用字母。{k}")


def load_recipe(path):
    spec = api.read(path)
    if spec["schema"] != 1 or not 0 < len(spec["parts"]) <= 254:
        raise ValueError("检查工艺版次与材料域数")
    if spec["size"] not in [512, 1024, 2048, 4096] or not 4 <= spec["padding"] <= spec["size"] // 16:
        raise ValueError("检查图集分辨率与岛间留边")
    if "library" in spec:
        paints = api.read((path.parent / spec.pop("library")).resolve())
        paints.update(spec.get("materials", {}))
    else:
        paints = spec["materials"]
    spec["materials"] = {
        k: paints[k]
        for k in dict.fromkeys([p["material"] for p in spec["parts"]] + spec.get("alternates", []))
    }
    seen = set()
    for part in spec["parts"]:
        key = part["id"]
        identifier(key)
        if key.lower() in seen:
            raise ValueError("部件键重复 " + key)
        if "trace" in part and part["trace"]["on"].lower() not in seen:
            raise ValueError("织边须列在所属表面之后")
        seen.add(key.lower())
    for key, mat in spec["materials"].items():
        identifier(key)
        if not mat["thread"] > 0 or not all(
            0 <= mat[k] <= 1 for k in ("rough", "sheen", "metal", "specular", "hair", "grain")
        ):
            raise ValueError("检查材料 " + key)
        if not all(re.fullmatch("[0-9a-f]{6}", mat[k]) for k in ("base", "tint")):
            raise ValueError("用六位小写 sRGB 色值 " + key)
    return spec


def publish(folder):
    spec = load_recipe(folder / "recipe.json")
    forms = api.read(folder / "forms.json")
    if [p["id"] for p in spec["parts"]] != [p["id"] for p in forms["objects"]]:
        raise ValueError("图集与源件不匹配")
    pigment.exchange(folder / "exchange.mtlx", spec["materials"])
    baked = bake.generate(folder)
    pigment.tiles(folder, spec["materials"])
    files = sorted((folder / "maps").glob("*.png"))
    subprocess.run(
        [APP, "--headless", "--path", str(GAME), "--script", ROOM + "press.gd", "--", *map(str, files)],
        check=True,
    )
    resources = {}
    for file in files:
        width = spec["size"] if not file.stem.startswith("grain_") else 512
        resources[file.stem] = {"size": width, "mip_bytes": file.with_suffix(".bc7").stat().st_size}
    runtime = ["recipe.json", "forms.json", "bake.json", "hi.glb", "near.glb", "far.glb"]
    runtime.extend(str(p.relative_to(folder)) for p in sorted((folder / "maps").iterdir()))
    origin = ["source.blend", "source_map.npz", "exchange.mtlx"]
    origin.extend(str(p.relative_to(folder)) for p in sorted((folder / "forms").glob("*.npz")))
    api.dump(
        folder / "edition.json",
        dict(
            schema=1,
            resources=resources,
            runtime={p: api.sha(folder / p) for p in runtime},
            origin={p: api.sha(folder / p) for p in origin},
            sources=dict(
                blender=forms["blender"],
                uv=api.LOCK,
                materialx="1.39.6",
                desk={p.name: api.sha(p) for p in sorted(api.HERE.glob("*.py"))},
                bridge=api.sha(api.HERE / "surface.cpp"),
            ),
        ),
    )
    print(f"{spec['title']} · {baked['pixels']} texels · {folder}")


def setup():
    api.native()
    # Isolated, user-requested installation. No automatic downloads on file open.
    wheel = api.WORK / "research/materialx-1.39.6-cp311-cp311-macosx_11_0_arm64.whl"
    local = (
        sys.platform == "darwin"
        and os.uname().machine == "arm64"
        and sys.version_info[:2] == (3, 11)
        and wheel.exists()
        and api.sha(wheel) == "6f8bb3e1116f97e38b57962135a5330e3dddaec813265516bd2002eca1bef7ed"
    )
    subprocess.run(
        [
            "uv",
            "pip",
            "install",
            "--python",
            sys.executable,
            "--target",
            str(api.WORK / "modules"),
            "--only-binary",
            ":all:",
            "--no-deps",
            str(wheel) if local else "materialx==1.39.6",
        ],
        check=True,
    )


def main():
    cli = argparse.ArgumentParser(prog="studio.command finish", description=__doc__)
    cmd = cli.add_subparsers(dest="task", required=True)
    cmd.add_parser("setup", help="compile the adapters and install MaterialX locally")
    spec = cmd.add_parser("build", help="start from control nets or a sculpted blend")
    spec.add_argument("recipe", type=Path)
    spec.add_argument("folder", type=Path)
    spec.add_argument("--edit", type=Path, help="copy selected grids from this Blender file")
    spec.add_argument(
        "--materialx", type=Path, help="replace basic constants before laying out the material"
    )
    cmd.add_parser("view", help="interactive Godot material desk").add_argument("folder", type=Path)
    options = cli.parse_args()
    if options.task == "setup":
        setup()
        return
    folder = options.folder.resolve()
    if options.task == "view":
        if not (folder / "edition.json").is_file():
            raise ValueError("未完成发布的工艺版次")
        os.execv(APP, [APP, "--path", str(GAME), ROOM + "Finish.tscn", "--", str(folder)])
    spec = load_recipe(options.recipe.resolve())
    if options.materialx:
        spec["materials"] = pigment.exchange(options.materialx.resolve(), spec["materials"], load=True)
    args = [str(api.WB / "studio.command"), "finish-forge", str(folder)]
    if options.edit:
        args.extend(["--source", str(options.edit.resolve())])
    folder.mkdir(parents=True, exist_ok=False)
    api.dump(folder / "recipe.json", spec)
    api.dump(
        folder / "parent.json",
        dict(
            input=api.sha(options.recipe),
            source=api.sha(options.edit) if options.edit else None,
            materialx=api.sha(options.materialx) if options.materialx else None,
        ),
    )
    subprocess.run(args, check=True)
    publish(folder)


if __name__ == "__main__":
    main()
