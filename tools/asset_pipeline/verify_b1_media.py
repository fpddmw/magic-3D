"""Offline B1-L2 data and channel checks. Run build_b1_chunks.py --verify-only for mesh QA.

uv run --python 3.11 --with jsonschema --with numpy --with pillow python tools/asset_pipeline/verify_b1_media.py
"""

import json
import re
import wave
from pathlib import Path

import numpy as np
from jsonschema import Draft202012Validator
from PIL import Image

GAME = Path(__file__).resolve().parents[2] / "game"
MEDIA = GAME / "art_kit/media"
RATIO = {"type": "number", "minimum": 0, "maximum": 1}
POSITIVE = {"type": "number", "exclusiveMinimum": 0}
LINK = {"type": "string", "pattern": r"^res://art_kit/"}
VECTOR = {"type": "array", "minItems": 3, "maxItems": 3, "items": {"type": "number"}}


def exact_object(**properties):
    return {
        "type": "object",
        "properties": properties,
        "required": list(properties),
        "additionalProperties": False,
    }


def check_json(path, schema):
    def reject_nonfinite(token):
        raise ValueError(f"{path}: invalid JSON number {token}")

    data = json.loads(path.read_text(), parse_constant=reject_nonfinite)
    Draft202012Validator.check_schema(schema)
    Draft202012Validator(schema).validate(data)
    return data


def resource(uri):
    path = GAME / uri.removeprefix("res://")
    assert uri.startswith("res://") and path.is_file(), uri
    return path


def check_text_resource(path):
    body = path.read_text()
    refs = dict(
        re.findall(
            r'^\[ext_resource type="[^"]+" path="([^"]+)" id="([^"]+)"\]',
            body,
            re.MULTILINE,
        )
    )
    sub_ids = re.findall(
        r'^\[sub_resource type="[^"]+" id="([^"]+)"\]', body, re.MULTILINE
    )
    assert int(re.search(r"load_steps=(\d+)", body)[1]) == 1 + len(refs) + len(
        sub_ids
    ), path
    assert len(set(sub_ids)) == len(sub_ids)
    assert set(re.findall(r'ExtResource\("([^"]+)"\)', body)) == set(refs.values())
    assert set(re.findall(r'SubResource\("([^"]+)"\)', body)) == set(sub_ids)
    for uri in refs:
        resource(uri)
    if 'type="ShaderMaterial"' in body.splitlines()[0]:
        shader = next(
            resource(uri).read_text() for uri in refs if uri.endswith(".gdshader")
        )
        bound = set(re.findall(r"^shader_parameter/(\w+)", body, re.MULTILINE))
        textures = re.findall(r"uniform sampler2D (\w+)\s*:\s*([^;]+);", shader)
        for name, hints in textures:
            if "hint_screen_texture" not in hints:
                assert name in bound, (path, name)
        for param in bound:
            assert re.search(r"\buniform \w+ " + param + r"\b", shader)
    if path.suffix == ".tscn":
        emitters = re.findall(
            r'^\[node [^\n]*type="GPUParticles3D"[^\n]*\]\n([^\[]+)', body, re.MULTILINE
        )
        assert emitters
        for emitter in emitters:
            assert "process_material = SubResource(" in emitter
            assert "draw_pass_1 = ExtResource(" in emitter
            assert (
                "local_coords = true"
                if path.stem == "frost_attach"
                else "local_coords = false"
            ) in emitter
            if "burst" in path.stem:
                assert "one_shot = true" in emitter
        if "burst" in path.stem:
            assert len(emitters) == 2 and 'method="queue_free"' in body


def check_image(path):
    with Image.open(path) as image:
        image.load()
        p = np.asarray(image) / 255.0
        if path.stem == "powder":
            assert image.size == (1024, 1024) and image.mode == "RGBA"
            assert (
                p[:, :, 3].max() > 0.35
                and not p[[0, -1], :, 3].any()
                and not p[:, [0, -1], 3].any()
            )
            return
        assert image.size == (1024, 1024) and image.mode == "RGB"
        assert p.std(axis=(0, 1)).max() > 0.012
        # Crossing a tile border should not introduce a stronger line than interior neighbours.
        for axis in [0, 1]:
            seam = np.abs(p.take(0, axis=axis) - p.take(-1, axis=axis)).mean()
            typical = np.abs(np.diff(p, axis=axis)).mean()
            assert seam < 3 * typical + 2 / 255, (path, axis, seam, typical)
        if "normal" in path.stem:
            length = np.linalg.norm(2 * p - 1, axis=2)
            assert np.max(abs(length - 1)) < 0.008 and p[:, :, 2].min() > 0.5


def check_wave(path):
    with wave.open(str(path), "rb") as clip:
        assert (clip.getnchannels(), clip.getsampwidth(), clip.getframerate()) == (
            1,
            2,
            48000,
        )
        data = (
            np.frombuffer(clip.readframes(clip.getnframes()), dtype="<i2").astype(float)
            / 32768
        )
    assert 0.5 < len(data) / 48000 < 2 and 0.45 < abs(data).max() < 0.95
    assert 0.012 < np.sqrt(np.mean(data**2)) < 0.35
    assert max(abs(data[:10])) < 0.02 and max(abs(data[-20:])) < 0.02
    energy = abs(np.fft.rfft(data)) ** 2
    bins = np.fft.rfftfreq(len(data), 1.0 / 48000)
    return float(np.sum(energy * bins) / np.sum(energy))


def medium(m, nature, density):
    folder = MEDIA / m
    # contracts.gd::_medium accepts material + named state, with finite positive density.
    # These two commissioned profiles additionally pin density, nature and presentation ID.
    profile = exact_object(
        id={"const": m},
        kind={"const": "material"},
        nature={"const": nature},
        state={"const": "solid"},
        density_kg_m3={"const": density},
        presentation={"const": "media_" + m},
    )
    check_json(folder / "profile.json", profile)
    text = {"type": "string", "minLength": 1}
    reference = exact_object(
        status={"const": "candidate_for_gate_calibration"},
        observable=text,
        unit=text,
        chip_onset=POSITIVE,
        partition_onset=POSITIVE,
        reference_geometry=text,
    )
    mechanical = exact_object(
        hardness_tier=text,
        stiffness_grade={"type": "integer", "minimum": 0, "maximum": 2},
        fracture_mode={"const": "brittle"},
        brittle_reference=reference,
    )
    optical = {"reference_thickness_m": POSITIVE, "default_visible_transmission": RATIO}
    thermal = {
        "reference_pressure_pa": POSITIVE,
        "reference_temperature_k": POSITIVE,
        "specific_heat_j_kg_k": POSITIVE,
    }
    particles = {"burst": LINK}
    if m == "ice":
        optical.update(index_of_refraction=POSITIVE, frosted_visible_transmission=RATIO)
        thermal.update(
            surface_wet_onset_k=POSITIVE,
            melting_point_k=POSITIVE,
            latent_heat_fusion_j_kg=POSITIVE,
        )
        particles.update(attach=LINK, trail=LINK)
    else:
        optical.update(dry_surface_roughness=RATIO)
        thermal.update(
            surface_water_boiling_point_k=POSITIVE,
            phase_change_model=text,
            thermal_shock_reference=exact_object(
                status=text, surface_core_delta_k=POSITIVE
            ),
        )
    behavior = check_json(
        folder / "behavior.json",
        exact_object(
            id={"const": "media_" + m},
            reference_condition=text,
            mechanical=mechanical,
            optical=exact_object(**optical),
            thermal=exact_object(**thermal),
            materials=exact_object(exterior=LINK, fracture=LINK),
            particles=exact_object(**particles),
            audio=exact_object(impact=LINK, scrape=LINK, fracture=LINK),
        ),
    )
    thresholds = behavior["mechanical"]["brittle_reference"]
    assert thresholds["chip_onset"] < thresholds["partition_onset"]
    for group in ("materials", "particles", "audio"):
        for uri in behavior[group].values():
            assert resource(uri).is_relative_to(folder)
    for path in sorted([*folder.glob("*.tres"), *folder.glob("*.tscn")]):
        check_text_resource(path)
    for path in sorted((folder / "textures").glob("*.png")):
        check_image(path)
    centroids = {
        key: check_wave(resource(uri)) for key, uri in behavior["audio"].items()
    }
    print(
        f"{m}: schema OK, {len(behavior['particles'])} emitter scenes, "
        f"{len(centroids)} mono WAVs, texture channels and material bindings OK"
    )
    return centroids


def manifests():
    chunk = exact_object(
        id={"type": "string", "pattern": "^chunk_[0-9]{2}$"},
        mesh_node={"type": "string"},
        mass_ratio=POSITIVE,
        volume_m3=POSITIVE,
        center_of_mass=VECTOR,
        collision_shape=LINK,
    )
    edge = exact_object(
        a={"type": "string"}, b={"type": "string"}, area_m2=POSITIVE, center=VECTOR
    )
    for name, lo, hi in [
        ("F03_arc_chunks", 6, 8),
        ("F08_panel_chunks", 8, 10),
        ("H01_block_chunks", 4, 6),
    ]:
        source = {
            "oneOf": [
                exact_object(primitive={"const": "unit_box"}, size_m=VECTOR),
                exact_object(
                    scene=LINK,
                    mesh_node={"type": "string"},
                    pose={"const": "rest"},
                    morph_weights={"const": 0},
                ),
            ]
        }
        schema = exact_object(
            id={"const": name},
            source=source,
            frame={"type": "string"},
            geometry_origin={"type": "string"},
            mesh=LINK,
            material_slots={"const": ["exterior", "fracture"]},
            volume_m3=POSITIVE,
            chunks={"type": "array", "minItems": lo, "maxItems": hi, "items": chunk},
            edges={
                "type": "array",
                "minItems": lo - 1,
                "uniqueItems": True,
                "items": edge,
            },
        )
        data = check_json(GAME / "art_kit/chunks" / name / "manifest.json", schema)
        ids = {p["id"] for p in data["chunks"]}
        assert (
            len(ids) == len(data["chunks"])
            and sum(p["mass_ratio"] for p in data["chunks"]) == 1.0
        )
        resource(data["mesh"])
        for p in data["chunks"]:
            assert p["id"] == p["mesh_node"] and p["mass_ratio"] < 1
            resource(p["collision_shape"])
        reached = {data["chunks"][0]["id"]}
        for _ in ids:
            for e in data["edges"]:
                pair = {e["a"], e["b"]}
                assert len(pair) == 2 and pair <= ids
                if reached & pair:
                    reached.update(pair)
        assert reached == ids
        print(f"{name}: manifest schema and connected seam graph OK")


if __name__ == "__main__":
    ice = medium("ice", "water", 917.0)
    rock = medium("rock", "earth", 2650.0)
    for key in ice:
        assert ice[key] > rock[key], (key, ice[key], rock[key])
    manifests()
