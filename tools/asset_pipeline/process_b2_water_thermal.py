"""Bake periodic relief/flow fields, cutout cards, contact decals and mono 48 kHz Foley."""
from pathlib import Path
import wave

import numpy as np
from PIL import Image
from scipy import ndimage, signal

from process_b1_ice_rock import field, crystal_field, tangent_normal

GAME = Path(__file__).resolve().parents[2] / "game"
SOURCE = GAME / "assets/vfx_source/media_water_thermal"
MEDIA = GAME / "art_kit/media"
Y, X = np.mgrid[:1024, :1024] / 1024.0
TAU = 2 * np.pi
RATE = 48000


def unit(x):
    return np.clip(x, 0, 1)


def rgb(*channels):
    return np.stack(np.broadcast_arrays(*channels), axis=-1)


def bake(medium, name, pixels, size=512):
    image = Image.fromarray(np.uint8(unit(pixels) * 255 + .5))
    image.save(SOURCE / (name + ".png"))
    image.resize((size, size), Image.Resampling.LANCZOS).save(
        MEDIA / medium / "textures" / (name + ".png")
    )


def textures():
    rng = np.random.default_rng(8102)
    broad = field(rng, 4)
    detail = field(rng, 17)
    # Crossed swell trains with a displaced phase; every input wraps at one tile.
    phase = TAU * (2 * X + 4 * Y + .19 * broad + .031 * detail)
    cross = np.sin(TAU * (5 * X - 2 * Y) + broad)
    height = .46 * np.sin(phase) + .17 * cross + .054 * np.cos(2 * phase + detail)
    Image.fromarray(np.uint16(unit(.5 + .55 * height) * 65535)).save(SOURCE / "water_height16.png")
    # Derive the tangent slope at the *delivery* resolution, then normalize.
    normals = tangent_normal(height, 13)
    bake("water", "wave_normal", normals, 1024)
    currents = rgb(.5 + .25 * np.sin(phase), .69 + .21 * cross,
                   unit(.4 + .33 * np.sin(phase) + .14 * detail))
    bake("water", "current", currents)

    x, y = 2 * X - 1, 2 * Y - 1
    radius = np.hypot(x * 1.15, y * 1.33)
    shore = radius + .10 * broad + .038 * detail
    basin = unit((.82 - shore) * 10)
    rim = np.exp(-((shore - .77) / .047) ** 2)
    glints = (.5 + .5 * np.cos(phase + 2.3 * cross)) ** 9
    bake("water", "shore", rgb(basin, rim, glints))
    bake("water", "wet_albedo", rgb(.16 + .12 * rim, .20 + .14 * rim, .21 + .14 * rim, basin * .74))
    bake("water", "wet_orm", rgb(1., .09 + .19 * rim + .06 * glints, .025))
    foam = np.exp(-((radius + .045 * detail - .55) / .12) ** 2)
    bake("water", "foam", rgb(.83, .87, .84, foam * unit(.56 + .3 * detail)), 128)
    rings = np.exp(-((radius - .70 - .009 * broad) / .026) ** 2)
    rings += .45 * np.exp(-((radius - .51) / .019) ** 2)
    bake("water", "ripple", rgb(.66, .79, .80, rings * (.78 + .17 * cross)), 256)

    # Updraft filaments shear across a slower soot field. RG encode a signed
    # distortion vector, B the fuel tongues; all three can travel without seams.
    warp = field(rng, 5)
    u = X + .045 * warp + .012 * detail
    tongue = .5 + .5 * np.cos(TAU * (6 * u + Y + .15 * broad))
    fuel = unit(.25 + .69 * tongue ** 2 + .12 * warp - .13 * detail)
    bake("thermal", "convection", rgb(.5 + .26 * np.sin(TAU * 3 * u),
                                        .5 + .23 * np.cos(phase + warp), fuel))
    edge, tilt, face = crystal_field(rng, 57, (X + .012 * warp) % 1, Y)
    fissure = np.exp(-edge / .008) * (.57 + .36 * fuel)
    bake("thermal", "ember_crust", rgb(fissure, unit(.32 + .35 * face + .12 * detail),
                                        unit(.24 + .48 * fuel + .8 * tilt)))
    border = unit((.97 - np.maximum(abs(x), abs(y))) * 12)
    char = unit((.88 - radius + .12 * broad + .035 * detail) * 4.0) * border
    ash = unit(.24 + .19 * detail + .17 * fuel) * (.45 + .55 * radius)
    bake("thermal", "scorch", rgb(.09 + .20 * ash, .085 + .14 * ash, .08 + .10 * ash, char * .91))
    # A tapered tongue with an offset crown and gaps along the wick.
    width = .33 * (.12 + Y) ** .78
    flame = unit(1 - abs(x + .12 * np.sin(8 * Y) + .075 * broad) / width)
    flame *= unit(Y * 9) * unit((1 - Y) * 12) * border
    bake("thermal", "flame", rgb(.56 + .40 * flame, .29 + .49 * flame ** 2,
                                  .18 + .40 * flame ** 3, flame * (.51 + .49 * fuel)), 256)
    cloud = unit(1.0 - np.hypot(x, y) * 1.35 + .13 * broad + .052 * detail)
    feather = unit((1 - np.maximum(abs(x), abs(y))) * 6)
    bake("thermal", "steam", rgb(.84 + .12 * cloud, .86 + .12 * cloud,
                                  .86 + .13 * cloud, cloud ** 1.35 * feather), 256)
    branch = np.exp(-edge / .0032) * unit(.66 + .23 * warp)
    bake("thermal", "rime", rgb(branch, unit(.5 + .30 * tilt + .19 * detail), face))


def foley(name, medium, duration, rng):
    t = np.arange(round(duration * RATE)) / RATE
    white = rng.normal(size=len(t))

    def band(low, high):
        sos = signal.butter(3, (low, high), btype="bandpass", fs=RATE, output="sos")
        return signal.sosfilt(sos, white)

    def droplets(count, pitch):
        out = np.zeros_like(t)
        for start in np.sort(rng.uniform(.016, duration * .73, count)):
            dt = t - start
            active = (dt >= 0) & (dt < .21)
            u = dt[active]
            f = rng.uniform(.66, 1.48) * pitch
            out[active] += rng.uniform(.18, .74) * np.exp(-u * 36) * np.sin(TAU * f * (u + 2.2 * u ** 2))
        return out

    def cinders(count):
        out = np.zeros_like(t)
        for start in rng.integers(0, len(t) - 800, count):
            u = np.arange(800) / RATE
            out[start:start + 800] += rng.uniform(.20, .85) * np.exp(-u * rng.uniform(320, 950)) * white[start:start + 800]
        return out

    if name == "wave":
        swell = np.sin(np.pi * t / duration) ** 1.55
        sound = swell * (1.6 * band(75, 520) + .32 * band(1500, 5200)) + .11 * droplets(42, 590)
    elif name == "drop":
        strike = np.exp(-np.maximum(t - .045, 0) * 25) * (t >= .045)
        sound = strike * (.32 * band(700, 4200) + np.sin(TAU * (690 * t + 940 * t ** 2))) + .31 * droplets(3, 1060)
    elif name == "pour":
        body = np.minimum(t * 8, 1) * unit((duration - t) * 2.9)
        sound = body * (.72 * band(230, 2000) + .35 * band(1900, 6900)) + .35 * droplets(83, 750)
    elif name == "fire":
        bellows = .64 + .24 * np.cos(t * 5.2) + .10 * np.sin(t * 11)
        sound = bellows * (2.1 * band(62, 330) + .33 * band(360, 1300)) + .65 * cinders(33)
    elif name == "scorch":
        sound = np.exp(-1.7 * t) * (.65 * band(510, 2900) + .85 * cinders(70))
    else:
        plume = (1 - np.exp(-t * 42)) * np.exp(-2.8 * t)
        sound = plume * (band(1900, 8700) + .38 * band(520, 1400)) + .09 * droplets(15, 1240)
    sound *= unit(t / .014) * unit((duration - t) / .10)
    pcm = np.int16(sound / max(abs(sound)) * 25000)
    with wave.open(str(MEDIA / medium / "audio" / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(pcm.astype("<i2").tobytes())


if __name__ == "__main__":
    SOURCE.mkdir(parents=True, exist_ok=True)
    for dest in ("water", "thermal"):
        for folder in ("textures", "audio"):
            (MEDIA / dest / folder).mkdir(parents=True, exist_ok=True)
    textures()
    for seed, (medium, name, seconds) in enumerate([
        ("water", "wave", 1.9), ("water", "drop", .67), ("water", "pour", 1.68),
        ("thermal", "fire", 1.92), ("thermal", "scorch", .94), ("thermal", "steam", 1.38)
    ]):
        foley(name, medium, seconds, np.random.default_rng(2990 + seed))
