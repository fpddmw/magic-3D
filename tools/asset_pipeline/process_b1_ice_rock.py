"""Rebake the B1 solid media sources, texture channels, dust card and six mono Foley cues.

uv run --python 3.11 --with numpy --with scipy --with pillow python tools/asset_pipeline/process_b1_ice_rock.py
"""

import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage, signal
from scipy.spatial import cKDTree

GAME = Path(__file__).resolve().parents[2] / "game"
MEDIA = GAME / "art_kit/media"
MASTERS = GAME / "assets/vfx_source/media_ice_rock"
N = 1024
Y, X = np.mgrid[0:N, 0:N] / N
RATE = 48000


def save(path, values):
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.uint8(np.clip(values, 0, 1) * 255 + 0.5)).save(path)


def field(rng, scale, x=X, y=Y):
    grid = rng.normal(size=(scale, scale))
    return ndimage.map_coordinates(
        grid, [y * scale, x * scale], order=3, mode="grid-wrap"
    )


def crystal_field(rng, count, x, y):
    # Periodic Voronoi planes. Solve the distance to the bisector in metres of UV.
    seeds = rng.random((count, 2))
    xy = np.stack([x % 1, y % 1], axis=-1)
    d, ids = cKDTree(seeds, boxsize=1).query(xy, k=2)
    delta = seeds[ids[:, :, 1]] - seeds[ids[:, :, 0]]
    spacing = np.linalg.norm(delta - np.round(delta), axis=-1)
    edge = (d[:, :, 1] ** 2 - d[:, :, 0] ** 2) / (2 * spacing)
    face = ids[:, :, 0]
    off = xy - seeds[face]
    off -= np.round(off)
    slopes = rng.uniform(-1, 1, (count, 2))
    tilt = (off * slopes[face]).sum(axis=2)
    return edge, tilt, rng.random(count)[face]


def tangent_normal(height, strength):
    # Green is tangent +V (up the image); PNG row indices increase downwards.
    du = np.roll(height, -1, 1) - np.roll(height, 1, 1)
    dv = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    n = np.stack([-du * strength, dv * strength, np.ones_like(du)], axis=2)
    return 0.5 + 0.5 * n / np.linalg.norm(n, axis=2, keepdims=True)


def tint(a, b, t):
    return np.asarray(a) + (np.asarray(b) - a) * np.clip(t, 0, 1)[:, :, None]


def bubbles(rng, warp):
    # Air trapped in inclined freeze bands: clear scalloped hollows with a thin pale meniscus.
    image = Image.new("L", (N, N))
    pen = ImageDraw.Draw(image)
    for _ in range(750):
        x, y = rng.integers(0, N, 2)
        if rng.random() > 0.13 + 0.65 * warp[y, x]:
            continue
        rx = rng.choice([0.6, 1.0, 1.4, 2.3, 3.6], p=[0.22, 0.28, 0.28, 0.17, 0.05])
        ry = rx * rng.uniform(0.55, 1.0)
        rim = int(rng.integers(115, 210))
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                box = (x + ox - rx, y + oy - ry, x + ox + rx, y + oy + ry)
                pen.ellipse(box, fill=42, outline=rim)
    return ndimage.gaussian_filter(np.asarray(image) / 255.0, 0.46, mode="wrap")


def slip_planes(rng, corrugation):
    """Buried lens-shaped flaws. Parallel partial crescents catch light on one edge."""
    slip = np.zeros((N, N))
    for _ in range(15):
        center = rng.random(2)
        angle = rng.uniform(-0.9, 0.2) + rng.choice([0.0, 1.4])
        cs, sn = np.cos(angle), np.sin(angle)
        for _ in range(rng.integers(2, 5)):
            cx, cy = center + rng.normal([0, 0], [0.024, 0.016])
            x, y = (X - cx + 0.5) % 1 - 0.5, (Y - cy + 0.5) % 1 - 0.5
            u = (x * cs + y * sn) / rng.uniform(0.045, 0.16)
            v = (-x * sn + y * cs) / rng.uniform(0.003, 0.017)
            arched = v + 0.65 * u * u + 0.09 * corrugation
            lip = np.exp(-np.abs(arched - 0.40) / 0.15)
            flank = np.exp(-np.abs(arched) / 0.85)
            etching = 0.5 + 0.5 * np.sin(31 * u + 4 * arched + corrugation)
            slip += np.maximum(1 - u * u, 0) ** 1.8 * (
                0.60 * lip + 0.28 * flank * etching**3
            )
    return np.clip(slip, 0, 1)


def ice():
    rng = np.random.default_rng(3017)
    broad = field(rng, 4)
    ripples = field(rng, 13)
    wx = X + 0.014 * broad + 0.0028 * ripples
    wy = Y + 0.017 * field(rng, 5)
    edge, tilt, facet = crystal_field(rng, 21, wx, wy)
    bevel, minor_tilt, mica = crystal_field(rng, 102, wx + 0.013 * field(rng, 8), wy)
    scatter = np.clip(0.28 + 0.19 * field(rng, 5) + 0.09 * field(rng, 18), 0, 1)
    crests = np.exp(-edge / 0.0017) * np.clip(
        0.48 + 0.27 * ripples + 0.24 * facet, 0, 1
    )
    fissure = np.exp(-bevel / 0.00095) * np.clip(
        0.06 + 0.46 * field(rng, 6) + 0.33 * scatter, 0, 1
    )
    # Subordinate flow lines cross larger facets, fading in and out below the polished skin.
    folds = 2 * np.pi * (3 * X + 5 * Y + 0.44 * broad + 0.13 * ripples)
    sheets = (0.5 + 0.5 * np.cos(folds)) ** 13 * scatter
    air = bubbles(rng, scatter)
    slip = slip_planes(rng, ripples)
    grain = 0.53 * field(rng, 40) + 0.24 * field(rng, 105) + 0.11 * field(rng, 238)
    hoar = scatter**2 * np.clip(0.51 + 0.42 * grain, 0, 1)
    interior = np.clip(
        0.10
        + 0.52 * scatter
        + 0.76 * tilt
        + 0.068 * facet
        + 0.25 * sheets
        + 0.081 * grain,
        0,
        1,
    )
    pigment = tint([0.132, 0.205, 0.239], [0.46, 0.59, 0.61], interior)
    pigment += (
        crests * 0.13 + fissure * 0.12 + air * 0.32 + hoar * 0.13 + slip * 0.34
    )[:, :, None] * [0.86, 0.94, 0.91]
    relief = (
        0.46 * tilt + 0.012 * ripples + 0.005 * grain + 0.035 * crests + 0.015 * air
    )
    cleavage = (
        0.90 * minor_tilt
        + 0.56 * tilt
        + 0.014 * mica
        + 0.011 * grain
        + 0.048 * fissure
        + 0.039 * slip
    )
    rough = np.clip(
        0.135
        + 0.20 * scatter
        + 0.16 * hoar
        + 0.26 * crests
        + 0.16 * air
        + 0.03 * grain,
        0.095,
        0.68,
    )
    dest = MEDIA / "ice/textures"
    master = np.dstack(
        [
            crests + fissure + 0.7 * slip,
            scatter * 0.64 + air * 0.55,
            facet * 0.54 + minor_tilt * 3 + 0.18,
        ]
    )
    save(MASTERS / "ice_crystal_layers.png", master)
    path = MASTERS / "ice_cleavage_height.png"
    Image.fromarray(np.uint16(np.clip(0.5 + 2.3 * cleavage, 0, 1) * 65535)).save(path)
    save(dest / "ice_body.png", pigment)
    save(dest / "ice_normal.png", tangent_normal(relief, 6.4))
    save(dest / "cleavage_normal.png", tangent_normal(cleavage, 8.2))
    save(
        dest / "ice_optics.png",
        np.dstack(
            [
                rough,
                hoar + air * 0.57 + sheets * 0.30,
                0.73 * crests
                + 0.55 * fissure
                + 0.22 * mica
                + 0.12 * sheets
                + 0.45 * slip,
            ]
        ),
    )


def periodic_tile(arr):
    # Overlap only the border strips; leave the photographic centre in focus.
    def blend(a, axis):
        n = a.shape[axis]
        t = np.minimum(np.arange(n), np.arange(n)[::-1]) / (n * 0.095)
        w = np.clip(t, 0, 1)
        w = (w * w * (3 - 2 * w)).reshape((-1, 1, 1) if axis == 0 else (1, -1, 1))
        return a * w + np.roll(a, n // 2, axis=axis) * (1 - w)

    return blend(blend(arr, 0), 1)


def rock():
    rng = np.random.default_rng(4813)
    atlas = Image.open(
        GAME / "assets/vfx_source/H01_rubble/masonry_oak_atlas.png"
    ).convert("RGB")
    w, h = atlas.size
    granite = atlas.crop((4, h // 2 + 4, w // 2 - 4, h - 4)).resize(
        (N, N), Image.Resampling.LANCZOS
    )
    photo = periodic_tile(np.asarray(granite) / 255.0)
    lum = photo @ [0.2126, 0.7152, 0.0722]
    grain = rng.normal(0, 0.008, (N, N))
    edge, tilt, plate = crystal_field(
        rng, 102, X + 0.003 * field(rng, 9), Y + 0.002 * field(rng, 15)
    )
    granular = 0.5 * field(rng, 85) + 0.24 * field(rng, 205)
    inclusions = np.clip((granular - 0.3) * 0.84, 0, 1)
    relief = ndimage.gaussian_filter(lum, 0.72, mode="wrap")
    rough = np.clip(0.81 + 0.14 * (0.5 - lum) + 0.035 * field(rng, 22), 0.64, 0.98)
    quarry = lum - ndimage.gaussian_filter(lum, 12, mode="wrap")
    # Fresh spall: unweathered feldspar, platy grey faces and discontinuous mica.
    split = np.exp(-edge / 0.0018)
    mineral = np.clip(
        0.39
        + 0.19 * plate
        + 1.8 * tilt
        + 0.095 * granular
        + 1.05 * quarry
        + 0.07 * field(rng, 7),
        0,
        1,
    )
    face = tint([0.169, 0.176, 0.177], [0.624, 0.609, 0.555], mineral)
    face += (0.10 * inclusions - 0.058 * split + grain)[:, :, None]
    cut_height = (
        0.31 * relief + 0.56 * tilt + 0.042 * plate - 0.035 * split + 0.015 * granular
    )
    dest = MEDIA / "rock/textures"
    save(
        MASTERS / "rock_fresh_split_layers.png", np.dstack([plate, inclusions, mineral])
    )
    save(dest / "granite_body.png", photo)
    save(dest / "granite_normal.png", tangent_normal(relief, 1.6))
    save(
        dest / "rock_roughness.png",
        np.dstack(
            [
                rough,
                np.clip(0.75 + 0.12 * plate - 0.19 * inclusions + 0.08 * split, 0, 1),
                0.95 - 0.17 * split,
            ]
        ),
    )
    save(dest / "fresh_split.png", face)
    save(dest / "fresh_split_normal.png", tangent_normal(cut_height, 3.2))


def dust_cards():
    rng = np.random.default_rng(927)
    size = 128
    y, x = np.mgrid[0:size, 0:size] / (size - 1)
    cloud = np.zeros_like(x)
    for _ in range(21):
        cx, cy = rng.normal(0.5, 0.115, 2)
        radius = rng.uniform(0.055, 0.18)
        cloud += rng.uniform(0.25, 0.85) * np.exp(
            -((x - cx) ** 2 + (y - cy) ** 2) / (2 * radius**2)
        )
    veil = np.clip(
        cloud / 3.6 * (0.73 + 0.22 * field(rng, 8, x, y) + 0.1 * field(rng, 23, x, y)),
        0,
        1,
    )
    rim = np.clip(1 - ((x - 0.5) ** 2 + (y - 0.5) ** 2) * 4.4, 0, 1) ** 2
    for medium, color in [("ice", [0.85, 0.91, 0.91]), ("rock", [0.62, 0.60, 0.55])]:
        save(
            MEDIA / medium / "textures/powder.png",
            np.dstack([np.full_like(x, c) for c in color] + [veil * rim]),
        )


def foley(medium, action, duration, seed):
    rng = np.random.default_rng(seed)
    ice_cue = medium == "ice"
    t = np.arange(round(RATE * duration)) / RATE
    mix = np.zeros_like(t)
    modes = [404, 973, 1679, 3307, 5471] if ice_cue else [63, 117, 223, 376, 682]

    def strike(start, gain, pitch, decay):
        a = int(start * RATE)
        tt = t[: min(len(t) - a, int((0.035 + decay * 8) * RATE))]
        voice = np.zeros_like(tt)
        for k, hz in enumerate(modes):
            length = decay / (1 + k * 0.34)
            voice += (
                np.exp(-tt / length)
                * np.sin(2 * np.pi * hz * pitch * tt)
                / (1 + k * 0.71)
            )
        noise = rng.normal(size=len(tt))
        band = [1750, 9600] if ice_cue else [180, 4200]
        transient = signal.sosfilt(
            signal.butter(2, band, btype="bandpass", fs=RATE, output="sos"), noise
        )
        voice += transient * np.exp(-tt / (0.007 if ice_cue else 0.023)) * 1.7
        mix[a : a + len(tt)] += gain * (1 - np.exp(-tt / 0.00085)) * voice

    if action == "scrape":
        motion = np.sin(np.pi * t / duration) ** 1.45 * (
            0.71 + 0.29 * np.cos(2 * np.pi * (t * 1.8 + t * t * 0.6))
        )
        noise = rng.normal(size=len(t))
        band = [1250, 6500] if ice_cue else [70, 1650]
        friction = signal.sosfilt(
            signal.butter(3, band, btype="bandpass", fs=RATE, output="sos"), noise
        )
        chatter = np.sin(2 * np.pi * np.cumsum(148 + 27 * np.sin(t * 13)) / RATE)
        mix += motion * (friction * 0.36 + (0.10 if ice_cue else 0.035) * chatter**5)
        for x in np.sort(rng.uniform(0.015, duration - 0.06, 125 if ice_cue else 87)):
            strike(
                x,
                motion[int(x * RATE)] * rng.uniform(0.025, 0.20),
                rng.uniform(0.7, 1.6),
                0.009,
            )
    elif action == "impact":
        strike(0.008, 1.0, 1.0, 0.092 if ice_cue else 0.085)
        for x in [0.029, 0.062, 0.127, 0.208]:
            strike(x, 0.22 * np.exp(-x * 7), rng.uniform(0.81, 1.40), 0.037)
    else:
        for x, g in [(0.006, 0.28), (0.041, 0.46), (0.089, 1.0), (0.102, 0.62)]:
            strike(x, g, rng.uniform(0.60, 1.0), 0.11 if ice_cue else 0.095)
        for x in np.sort(0.10 + rng.exponential(0.19, 48)):
            if x < duration - 0.13:
                strike(
                    x,
                    0.29 * rng.uniform(0.21, 1) * np.exp(-x * 2.7),
                    rng.uniform(1.0, 3.1),
                    0.033,
                )
    mix = signal.sosfilt(
        signal.butter(2, 40, fs=RATE, btype="highpass", output="sos"), mix
    )
    mix[-960:] *= np.linspace(1, 0, 960)
    peak = {"impact": 0.81, "scrape": 0.60}.get(action, 0.89)
    path = MEDIA / medium / "audio" / f"{medium}_{action}.wav"
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(
            np.rint(32767 * peak * mix / np.max(abs(mix))).astype("<i2").tobytes()
        )


if __name__ == "__main__":
    MASTERS.mkdir(parents=True, exist_ok=True)
    ice()
    rock()
    dust_cards()
    for idx, (medium, action, seconds) in enumerate(
        [
            ("ice", "impact", 0.81),
            ("ice", "scrape", 1.38),
            ("ice", "shatter", 1.18),
            ("rock", "impact", 0.70),
            ("rock", "scrape", 1.56),
            ("rock", "fracture", 1.24),
        ]
    ):
        foley(medium, action, seconds, 7282 + idx)
