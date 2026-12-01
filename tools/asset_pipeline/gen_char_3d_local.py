"""Generate raw 3D character and weapon GLBs locally on Apple Silicon (MPS) via Hunyuan3D-2.

Usage:
    PYTORCH_ENABLE_MPS_FALLBACK=1 .local/char3d/venv/bin/python tools/asset_pipeline/gen_char_3d_local.py
"""

import os
import sys
import time
from pathlib import Path

os.environ.setdefault("PYTORCH_ENABLE_MPS_FALLBACK", "1")

ROOT = Path(__file__).resolve().parents[2]
HY3D_DIR = ROOT / ".local/char3d/Hunyuan3D-2"
if str(HY3D_DIR) not in sys.path:
    sys.path.insert(0, str(HY3D_DIR))

import numpy as np
import torch
from PIL import Image
import trimesh

from hy3dgen.shapegen import Hunyuan3DDiTFlowMatchingPipeline

VIEWS = ROOT / "game/assets/character_concepts/views"
OUT_DIR = ROOT / ".local/char3d/raw_meshes"


def print_mesh_stats(name: str, mesh: trimesh.Trimesh, out_path: Path) -> None:
    verts = np.asarray(mesh.vertices)
    faces = np.asarray(mesh.faces)
    assert len(verts) > 100 and len(faces) > 100, f"{name} produced empty mesh"
    assert np.isfinite(verts).all(), f"{name} vertices contain NaN/Inf"
    bmin, bmax = mesh.bounds
    size = bmax - bmin
    components = len(mesh.split(only_watertight=False))
    print(
        f"[{name}] saved={out_path.relative_to(ROOT)} | "
        f"verts={len(verts)} faces={len(faces)} | "
        f"bbox=({size[0]:.3f}, {size[1]:.3f}, {size[2]:.3f}) | "
        f"watertight={mesh.is_watertight} components={components}",
        flush=True,
    )


def load_mv_pipeline(device: str, dtype: torch.dtype) -> Hunyuan3DDiTFlowMatchingPipeline:
    print(f"Loading Hunyuan3D-2mv (hunyuan3d-dit-v2-mv-turbo) on {device} ({dtype})...", flush=True)
    pipeline = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained(
        "tencent/Hunyuan3D-2mv",
        subfolder="hunyuan3d-dit-v2-mv-turbo",
        variant="fp16",
        device=device,
        dtype=dtype,
    )
    pipeline.enable_flashvdm(mc_algo="mc")
    if dtype == torch.float32:
        pipeline.to(device=device, dtype=torch.float32)
    return pipeline


def load_mini_pipeline(device: str, dtype: torch.dtype) -> Hunyuan3DDiTFlowMatchingPipeline:
    print(f"Loading Hunyuan3D-2mini (hunyuan3d-dit-v2-mini-turbo) on {device} ({dtype})...", flush=True)
    pipeline = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained(
        "tencent/Hunyuan3D-2mini",
        subfolder="hunyuan3d-dit-v2-mini-turbo",
        use_safetensors=False,
        device=device,
        dtype=dtype,
    )
    pipeline.enable_flashvdm(topk_mode="merge", mc_algo="mc")
    if dtype == torch.float32:
        pipeline.to(device=device, dtype=torch.float32)
    return pipeline


def run_job(pipeline, name: str, image_arg, out_path: Path, steps: int, octree: int) -> None:
    if out_path.exists() and out_path.stat().st_size > 4096:
        mesh = trimesh.load(out_path, force="mesh")
        if len(mesh.vertices) > 100 and len(mesh.faces) > 100:
            print(f"[{name}] already exists and valid; skipping.", flush=True)
            print_mesh_stats(name, mesh, out_path)
            return

    t0 = time.time()
    print(f"Generating {name}...", flush=True)
    mesh = pipeline(
        image=image_arg,
        num_inference_steps=steps,
        octree_resolution=octree,
        num_chunks=16000,
        mc_algo="mc",
        generator=torch.Generator(device="cpu").manual_seed(4201),
        output_type="trimesh",
    )[0]
    mesh.export(out_path)
    print(f"[{name}] finished in {time.time() - t0:.1f}s", flush=True)
    print_mesh_stats(name, mesh, out_path)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    device = "mps" if torch.backends.mps.is_available() else "cpu"
    dtype = torch.float16 if device == "mps" else torch.float32
    print(f"Device={device}, dtype={dtype}", flush=True)

    mv_jobs = [
        (
            "mage_body",
            {
                "front": Image.open(VIEWS / "mage_front.png").convert("RGBA"),
                "right": Image.open(VIEWS / "mage_side.png").convert("RGBA"),
                "back": Image.open(VIEWS / "mage_back.png").convert("RGBA"),
            },
            OUT_DIR / "mage_body_raw.glb",
            12,
            320,
        ),
        (
            "stone_knight_body",
            {
                "front": Image.open(VIEWS / "knight_front.png").convert("RGBA"),
                "right": Image.open(VIEWS / "knight_side.png").convert("RGBA"),
                "back": Image.open(VIEWS / "knight_back.png").convert("RGBA"),
            },
            OUT_DIR / "stone_knight_body_raw.glb",
            12,
            320,
        ),
    ]
    prop_jobs = [
        ("mage_staff", VIEWS / "mage_staff.png", OUT_DIR / "mage_staff_raw.glb"),
        ("stone_greatsword", VIEWS / "knight_sword.png", OUT_DIR / "stone_greatsword_raw.glb"),
    ]

    try:
        mv_pipe = load_mv_pipeline(device, dtype)
        for name, images, out_path, steps, octree in mv_jobs:
            run_job(mv_pipe, name, images, out_path, steps, octree)
    except Exception as exc:
        print(f"Multiview {dtype} failed ({type(exc).__name__}: {exc}); retrying float32...", flush=True)
        if device == "mps":
            torch.mps.empty_cache()
        mv_pipe = load_mv_pipeline(device, torch.float32)
        for name, images, out_path, steps, octree in mv_jobs:
            run_job(mv_pipe, name, images, out_path, steps, octree)

    # First try reusing already-loaded mv_pipe with {"front": img} for props; fallback to 2mini if needed.
    missing_props = []
    for name, img_path, out_path in prop_jobs:
        try:
            img = Image.open(img_path).convert("RGBA")
            run_job(mv_pipe, name, {"front": img}, out_path, 10, 300)
        except Exception as exc:
            print(f"[{name}] single-view via 2mv failed ({exc}); queueing 2mini fallback.", flush=True)
            missing_props.append((name, img_path, out_path))

    del mv_pipe
    if device == "mps":
        torch.mps.empty_cache()

    if missing_props:
        try:
            mini_pipe = load_mini_pipeline(device, dtype)
            for name, img_path, out_path in missing_props:
                run_job(mini_pipe, name, Image.open(img_path).convert("RGBA"), out_path, 10, 300)
        except Exception as exc:
            print(f"Props {dtype} failed ({type(exc).__name__}: {exc}); retrying float32...", flush=True)
            if device == "mps":
                torch.mps.empty_cache()
            mini_pipe = load_mini_pipeline(device, torch.float32)
            for name, img_path, out_path in missing_props:
                run_job(mini_pipe, name, Image.open(img_path).convert("RGBA"), out_path, 10, 300)


if __name__ == "__main__":
    main()
