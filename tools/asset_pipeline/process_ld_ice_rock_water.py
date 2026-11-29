"""Build the look-dev maps from the original ImageGen PNGs (Pillow and NumPy)."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GAME = Path(__file__).resolve().parents[2] / "game"
SOURCE = GAME / "assets/vfx_source/lookdev_ice_rock_water"
MEDIA = GAME / "art_kit/media"
SIZE = 1024
OVERLAP = 96


def pixels(values):
    return np.rint(np.clip(values, 0, 1) * 255).astype(np.uint8)


def master(name, tile=True):
    span = SIZE + OVERLAP if tile else SIZE
    with Image.open(SOURCE / f"{name}.png") as src:
        if min(src.size) < SIZE or src.width != src.height:
            raise ValueError(f"{name} requires a square master of at least {SIZE}px")
        img = src.convert("RGB").resize((span, span), Image.Resampling.LANCZOS)
    data = np.asarray(img, dtype=np.float32) / 255
    if tile:
        # Blend the overhanging strips back into their periodic neighbours.
        ramp = np.linspace(0, 1, OVERLAP, dtype=np.float32)[:, None, None]
        weight = ramp * ramp * (3 - 2 * ramp)
        for axis in (0, 1):
            strip = data.swapaxes(0, axis)
            cut = strip[OVERLAP:].copy()
            cut[-OVERLAP:] += weight * (strip[:OVERLAP] - cut[-OVERLAP:])
            data = cut.swapaxes(0, axis)
    return data


def luminance(color):
    return color @ np.array([.2126, .7152, .0722], dtype=np.float32)


def grades(values, low=4, high=99):
    floor, ceiling = np.percentile(values, (low, high))
    return np.clip((values - floor) / max(ceiling - floor, 1 / 255), 0, 1)


def blur(values, radius):
    # Pad before filtering, including the corners of periodic height maps.
    pad = int(3 * radius + 1)
    image = Image.fromarray(pixels(np.pad(values, pad, mode="wrap")))
    filtered = np.asarray(image.filter(ImageFilter.GaussianBlur(radius)), dtype=np.float32)
    return filtered[pad:-pad, pad:-pad] / 255


def normal(height, strength):
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    vector = np.dstack((-dx * strength, dy * strength, np.ones_like(height)))
    return vector / np.linalg.norm(vector, axis=2, keepdims=True) * 0.5 + 0.5


def save(medium, name, values):
    Image.fromarray(pixels(values)).save(MEDIA / medium / "textures" / (name + ".png"))


def particle_card(alpha, feather=.18):
    # A soft crop around the photographed filaments, with a completely clear margin.
    coord = np.linspace(-1, 1, SIZE, dtype=np.float32)
    radius = np.hypot(coord[:, None], coord[None, :])
    coverage = np.clip((1 - radius) / feather, 0, 1)
    white = np.ones_like(alpha)
    return np.dstack((white, white, white, alpha * coverage ** 2))


def ice(write):
    fissures = master("ice_fissures")
    cracks = grades(luminance(fissures), 32, 99.8)
    bubbles = grades(luminance(master("ice_bubbles")), 55, 99.93)
    frost = grades(luminance(master("ice_hoarfrost")), 22, 99.4)
    write("ice", "ice_optics", np.dstack((bubbles, frost, cracks)))
    # Body pigmentation must not duplicate the sharp, moving buried fissures.
    write("ice", "ice_body", np.stack([blur(c, 14) for c in fissures.transpose(2, 0, 1)], axis=2))
    write("ice", "ice_normal", normal(blur(frost, 1.2), 2.0))
    write("ice", "cleavage_normal", normal(.7 * blur(cracks, 2) + .3 * frost, 4.2))
    write("ice", "powder", particle_card(.70 * frost + .30 * blur(frost, 6), .42))


def stone_orm(height, split):
    # Horizon visibility of the inferred relief, sampled in eight azimuths.
    # Larger steps catch vesicles and overhang lips; shorter ones catch grain pits.
    obscurance = np.zeros_like(height)
    for dx, dy in ((1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)):
        horizon = np.zeros_like(height)
        for step in (2, 6, 16, 36):
            neighbour = np.roll(height, (dy * step, dx * step), axis=(0, 1))
            slope = (neighbour - height) * 25 / (step * np.hypot(dx, dy))
            horizon = np.maximum(horizon, slope)
        obscurance += horizon / np.sqrt(1 + horizon ** 2)
    ao = 1 - .77 * obscurance / 8
    roughness = (.45 if split else .68) + .18 * (1 - ao) + .15 * height
    return np.dstack((ao, roughness, np.zeros_like(height)))


def rock(write):
    for split, source, pigment, relief, orm in (
        (False, "rock_basalt", "granite_body", "granite_normal", "rock_roughness"),
        (True, "rock_split", "fresh_split", "fresh_split_normal", "fresh_split_orm"),
    ):
        body = master(source)
        height = grades(luminance(body), 1, 99)
        planes = blur(height, 3)
        height = .68 * planes + .32 * height
        write("rock", pigment, body)
        write("rock", relief, normal(height, 6.5 if split else 5.2))
        write("rock", orm, stone_orm(height, split))
        if not split:
            write("rock", "powder", particle_card(blur(planes, 5) * .8, .74))


def water(write):
    wave = grades(luminance(master("water_ripples")))
    foam = grades(luminance(master("water_foam")), 10, 99.5)
    ripple = grades(luminance(master("water_impact", tile=False)), 45, 99.96)
    footprint = luminance(master("water_footprint", tile=False))
    wave_relief = normal(.65 * blur(wave, 2) + .35 * wave, 5.0)
    write("water", "wave_normal", wave_relief)
    currents = normal(blur(wave, 6), 18)
    write("water", "current", np.dstack((currents[:, :, :2], blur(wave, 4))))
    write("water", "shore", np.dstack((blur(foam, 12), foam, wave)))
    write("water", "foam", particle_card(.70 * foam + .30 * blur(foam, 9), .48))
    write("water", "ripple", particle_card(ripple))
    mask = np.clip((.64 * footprint + .36 * blur(footprint, 3) - .025) / .39, 0, 1)
    black = np.zeros_like(mask)
    write("water", "wet_albedo", np.dstack((black, black, black, mask)))
    write("water", "wet_orm", np.dstack((.93 + .07 * wave, .08 + .06 * wave, black)))


def verify_map(medium, name, values):
    path = MEDIA / medium / "textures" / (name + ".png")
    with Image.open(path) as image:
        data = np.asarray(image)
        if image.size != (SIZE, SIZE) or not np.array_equal(data, pixels(values)):
            raise ValueError(f"{path} differs from the master-derived 1K map")
    samples = data.astype(np.float32) / 255
    if data.shape[2] == 4:
        alpha = data[:, :, 3]
        if alpha[[0, -1], :].any() or alpha[:, [0, -1]].any():
            raise ValueError(f"{path} has an opaque card border")
    else:
        for axis in (0, 1):
            seam = abs(samples.take(0, axis=axis) - samples.take(-1, axis=axis)).mean()
            adjacent = abs(np.diff(samples, axis=axis)).mean()
            if seam > 3 * adjacent + 2 / 255:
                raise ValueError(f"{path} has a discontinuous repeat on axis {axis}")
    if "normal" in name and np.max(abs(np.linalg.norm(samples * 2 - 1, axis=2) - 1)) > .008:
        raise ValueError(f"{path} contains a non-unit normal")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verify originals and derived maps without writing")
    args = parser.parse_args()
    for name, metadata in json.loads((SOURCE / "prompts.json").read_text())["masters"].items():
        if hashlib.sha256((SOURCE / name).read_bytes()).hexdigest() != metadata["sha256"]:
            raise ValueError(f"{name} does not match the recorded original")
    write = verify_map if args.check else save
    for process in (ice, rock, water):
        process(write)
        print(process.__name__, "verified" if args.check else "written")


if __name__ == "__main__":
    main()
