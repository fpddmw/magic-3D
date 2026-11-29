"""Build the A+B gate records from Godot readbacks and review logs."""

import argparse
import hashlib
import json
import re
import shutil
import subprocess

import numpy as np
from ab_boards import PROOF, ROOT, board
from PIL import Image

GAME = ROOT / "game"
KIT = GAME / "art_kit"
ATOMS = PROOF / "exp_ab_atoms"
WORK = ROOT / ".local/ab-atoms"
CURVES = KIT / "curves"
F03 = KIT / "families/F03_arc_blade"
F04 = KIT / "families/F04_wave"
B1 = KIT / "families/F10_array/b1.json"
RECIPES = {p.stem: p for p in sorted((F03 / "recipes").glob("v*.json"))}
RECIPES.update(a4=F04 / "recipes/a4.json", b1=B1)


def read(path):
    return json.loads(path.read_text())


def save(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def log_rows(path, prefix):
    body = path.read_text()
    assert "ERROR:" not in body and "SCRIPT ERROR" not in body, path
    rows = [
        json.loads(s[len(prefix) :]) for s in body.splitlines() if s.startswith(prefix)
    ]
    assert rows, (path, prefix)
    return rows


def path_for(uri):
    assert uri.startswith("res://art_kit/")
    path = GAME / uri.removeprefix("res://")
    assert path.is_file(), path
    return path


def sources():
    paths = set(RECIPES.values())
    for folder in [
        KIT / "effects",
        KIT / "environment",
        CURVES,
        F03,
        F04,
        KIT / "hosts/H01",
        KIT / "families/F10_array",
        GAME / "art_lab/ab_atoms",
    ]:
        paths.update(
            p
            for p in folder.rglob("*")
            if p.is_file()
            and not p.name.startswith(".")
            and p.suffix not in {".uid", ".import"}
        )
    paths.update(
        GAME / f
        for f in [
            "art_lab/asset_viewer/viewer.gd",
            "world_law/arc_front.gd",
            "world_law/host_array.gd",
            "runtime/arc_cast.gd",
            "runtime/wave_cast.gd",
            "runtime/hall.gd",
            "runtime/cast.gd",
        ]
    )
    return {str(p.relative_to(ROOT)): digest(p) for p in sorted(paths)}


def shared_base():
    base = "10f8f5c"
    folders = [
        "game/art_kit/" + s
        for s in (
            "effects/X07_pressure_dust_ring",
            "effects/X01_X02_inflow_birth",
            "effects/dust",
            "environment",
            "curves",
        )
    ]
    rows = subprocess.check_output(
        ["git", "ls-tree", "-r", base, "--", *folders], cwd=ROOT, text=True
    )
    extended = {
        f"game/art_kit/effects/X07_pressure_dust_ring/{n}"
        for n in ("impact.gd", "ejecta.gdshader", "spec.json")
    }
    changed = []
    for row in rows.splitlines():
        metadata, path = row.split("\t")
        data = (ROOT / path).read_bytes()
        blob = hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()
        if blob != metadata.split()[-1]:
            changed.append(path)
    assert set(changed) == extended
    return {
        "commit": base,
        "checked_blobs": len(rows.splitlines()),
        "extensions": sorted(changed),
    }


def gate1():
    (report,) = log_rows(WORK / "bench.log", "AB GATE1 ")
    assert not report["failures"]
    samples = {r["frame"]: r for r in report["samples"]}
    layouts = [
        (
            "atom_x06_x07_reuse.jpg",
            [
                ("X06_contact_spark", "X06  /  isolated contact"),
                ("blade_contact", "F03  /  swept blade against pier"),
                ("stone_contact", "H01  /  Jolt contact point"),
                ("X07_pressure_dust_ring", "X07  /  isolated pressure ring"),
                ("front_wave", "F04  /  advancing front"),
                ("stone_dust", "H01  /  same stone, ground impact"),
            ],
        ),
        (
            "atom_support_wake.jpg",
            [
                ("X03_ground_fissure", "X03  /  isolated surface mark"),
                ("support_floor", "F04  /  queried floor"),
                ("lift_mark", "H01  /  former support"),
                ("X05_motion_wake", "X05  /  isolated wake"),
                ("blade_wake", "F03  /  blade in flight"),
                ("host_shed", "H01  /  material shed at handoff"),
            ],
        ),
    ]
    for name, cells in layouts:
        for row in (cells[:3], cells[3:]):
            entries = [samples[key] for key, _ in row]
            assert len({r["scene"] for r in entries}) == 1
            assert len({r["carrier"].split(".")[0] for r in entries}) == 3
        board(
            [(label, Image.open(WORK / "stills" / (k + ".png"))) for k, label in cells],
            3,
            ATOMS / name,
            490,
        )
    cuts = {
        family: log_rows(WORK / (family + ".viewer.log"), "AB CUTS ")[0]
        for family in ("F03", "F04")
    }
    cuts["B"] = report.pop("host_cuts")
    for family, stages in [("F03", 6), ("F04", 3), ("B", 3)]:
        entries = cuts[family]
        assert len(entries) == 3 * stages
        assert len({(e["stage"], e["fraction"]) for e in entries}) == 3 * stages
        assert all(e["state_equal"] and e["rgb8_equal"] for e in entries)
        assert {e["fraction"] for e in entries} == {0.25, 0.55, 0.85}
        if family == "B":
            assert all(e["members"] == 8 for e in entries)
    report.update(
        passed=True,
        sources=sources(),
        shared_base=shared_base(),
        cuts=cuts,
        engine="Godot 4.5.1 / Metal Forward+ / Jolt 60 Hz",
        frame_comparison="RGB8 viewport readbacks at identical simulation time across the cut",
        boards={n: digest(ATOMS / n) for n, _ in layouts},
    )
    save(ATOMS / "gate1_ab.json", report)


def ffmpeg():
    return shutil.which("ffmpeg") or str(
        next((ROOT / ".local/art_lab/venv").rglob("ffmpeg-macos*"))
    )


def frame_holds(video, windows, frame_count):
    # Same thresholds as the F01 audit. Measure from the last changed frame to
    # accumulate slow motion. Windows cover the cast through its visible tail.
    raw = subprocess.check_output(
        [
            ffmpeg(),
            "-v",
            "error",
            "-i",
            str(video),
            "-vf",
            "scale=384:216:flags=area",
            "-an",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-",
        ]
    )
    images = np.frombuffer(raw, np.uint8).reshape(-1, 216, 384, 3)
    assert frame_count == len(images)
    holds = []
    for start, end in [*windows, [0, (frame_count - 1) / 30]]:
        anchor = round(start * 30)
        last = round(end * 30)
        assert 0 <= anchor < last < len(images), (video, windows, len(images))
        longest = 0
        for i in range(anchor + 1, last + 1):
            diff = np.abs(images[i].astype(np.int16) - images[anchor])
            if (diff.max(axis=2) > 4).sum() >= 24:
                anchor = i
            longest = max(longest, i - anchor)
        holds.append(round(longest / 30, 4))
    return max(holds[:-1]), holds[-1]


def audio_peak(video):
    pcm = subprocess.check_output(
        [ffmpeg(), "-v", "error", "-i", str(video), "-map", "0:a:0", "-f", "f32le", "-"]
    )
    peak = float(np.max(np.abs(np.frombuffer(pcm, np.float32))))
    assert peak > 0.001, video
    return round(peak, 5)


def public_graph(expr):
    roots = {v["scene"] for v in expr.values() if isinstance(v, dict) and "scene" in v}
    roots.add(expr["carrier_scene"])
    graph = set(roots)
    pending = list(roots)
    while pending:
        scene = path_for(pending.pop())
        for nested in re.findall(r'path="(res://[^"]+\.tscn)"', scene.read_text()):
            if nested not in graph:
                graph.add(nested)
                pending.append(nested)
    return roots, graph


def gate2():
    gate = read(ATOMS / "gate1_ab.json")
    assert gate["passed"] and gate["sources"] == sources(), (
        "rerun Gate 1 on these assets"
    )
    assert all(digest(ATOMS / name) == sha for name, sha in gate["boards"].items())
    drivers = [GAME / "runtime" / f for f in ("arc_cast.gd", "wave_cast.gd")]
    drivers += [KIT / "hosts/H01/host.gd", F03 / "arc_blade.gd", F04 / "wave.gd"]
    normal = "\n".join(p.read_text() for p in drivers)
    assert not re.search(
        r"""["'](?:v[123]|a4|b1|X0[3567]|F0[34])["']""", normal, re.IGNORECASE
    )
    factory = (
        (GAME / "runtime/hall.gd")
        .read_text()
        .split("func cast_entry(", 1)[1]
        .split("\nfunc ", 1)[0]
    )
    assert "FRONT_DRIVERS[entry.trial.binding.driver]" in factory
    assert not re.search(r"""["'](?:v[123]|a4|b1|F0[34])["']""", factory, re.IGNORECASE)
    assert not re.search(r"res://art_kit/effects/[^\s\"]+\.tscn", normal)
    assert not re.search(r"(?:GPUParticles3D|ParticleProcessMaterial)\.new\(", normal)
    assert set(F03.rglob("*.tscn")) == {F03 / "F03_arc_blade.tscn"}
    assert set(F04.rglob("*.tscn")) == {F04 / "F04_wave.tscn"}
    assert not list((KIT / "families/F10_array").rglob("*.tscn"))
    assert set((KIT / "hosts/H01").rglob("*.tscn")) == {KIT / "hosts/H01/H01.tscn"}
    assert not any(
        f.exists() for f in [F04 / "dust.gdshader", KIT / "hosts/H01/dust.gdshader"]
    )
    # The 96-section sweep and actual exported blade must match the flight-plane repair.
    for path in (F03 / "F03_arc_blade.glb", GAME / "world_law/arc_front.gd"):
        original = subprocess.check_output(
            ["git", "show", "f9919a3:" + str(path.relative_to(ROOT))], cwd=ROOT
        )
        assert path.read_bytes() == original
    flight = PROOF / "F03/flight_plane.log"
    assert (
        len(log_rows(flight, "F03 PLANE ")) == 10
        and "FLIGHT_PLANE PASS" in flight.read_text()
    )
    hall_cuts_path = ATOMS / "hall_cuts.log"
    (actual,) = log_rows(hall_cuts_path, "AB HALL CUTS ")
    assert len(actual["cases"]) == 24 and not actual["failures"]
    expected = {
        (str(p.relative_to(GAME)), phase, f)
        for k, p in RECIPES.items()
        if k != "b1"
        for phase in ("prepare", "flight")
        for f in (0.25, 0.55, 0.85)
    }
    assert expected == {
        (c["recipe"].removeprefix("res://"), c["phase"], c["fraction"])
        for c in actual["cases"]
        if c["state_equal"]
    }
    public = {r["scene"] for r in gate["samples"]} | {
        "res://art_kit/environment/D01.tscn",
        "res://art_kit/effects/X01_X02_inflow_birth/X01_X02_inflow_birth.tscn",
        "res://art_kit/families/F03_arc_blade/F03_arc_blade.tscn",
        "res://art_kit/families/F04_wave/F04_wave.tscn",
        "res://art_kit/hosts/H01/H01.tscn",
    }
    report = {
        "gate1_sha256": digest(ATOMS / "gate1_ab.json"),
        "source_commit_shared": "10f8f5c",
        "flight_plane_base": "f9919a3",
        "flight_tests": 30,
        "flight_log_sha256": digest(flight),
        "public_scenes_only": True,
        "variant_branches": 0,
        "bench_interrupt_cases": sum(map(len, gate["cuts"].values())),
        "hall_interrupt_cases": 24,
        "hall_cut_log_sha256": digest(hall_cuts_path),
        "max_interrupt_state_delta": 0,
        "max_interrupt_rgb8_delta": 0,
        "hold_measurement": "30 fps, decoded 384x216. Change = at least 24 pixels differ by >4 RGB8. max_hold_s covers the action windows. full_movie_max_hold_s includes every decoded frame, including setup and rest.",
        "takes": {},
    }
    takes = [("F03", v) for v in ("v1", "v2", "v3")] + [("F04", "a4")]
    takes += [("B", v) for v in ("b1_stone", "b1_timber", "b1_32")]
    for family, name in takes:
        folder = PROOF / family
        log = folder / (name + ".log")
        video = folder / (name + ".mp4")
        assert (
            "Metal" in log.read_text()
            and "30 FPS" in log.read_text()
            and "1920x1080" in log.read_text()
        )
        recipe_file = RECIPES["b1" if family == "B" else name]
        recipe = read(recipe_file)
        expr = recipe["Expression"] if family == "B" else recipe["art"]
        roots, allowed = public_graph(expr)
        (mounted,) = log_rows(log, "AB MOUNTS ")
        assert roots <= public
        absent = roots - mounted.keys()
        if family == "F03":
            events = [
                json.loads(s[4:])
                for s in log.read_text().splitlines()
                if s.startswith("F03 {")
            ]
            launches = [e for e in events if e["event"] == "launch"]
            hits = [e for e in events if e["event"] == "contact"]
            contact = expr["contact_atom"]["scene"]
            assert mounted.get(contact, 0) == len(hits) == (1 if name == "v1" else 0)
            assert not log_rows(log, "F03 RESULT ")[0]["failures"]
            assert absent == (set() if hits else {contact})
            assert len(launches) == (2 if name == "v1" else 1)
            assert all(
                e["curve"] == expr["curve_id"]
                for e in events
                if e["event"] == "prepare"
            )
            duration = launches[0]["age"]
            starts = [e["tick"] for e in events if e["event"] == "prepare"]
            ends = [e["tick"] for e in events if e["event"] == "exit"]
            windows = [
                [(a - 1) / 60, (b - 1) / 60 + expr["tail_s"] * 0.90]
                for a, b in zip(starts, ends)
            ]
            outcome = {
                "receipts": len(hits),
                "curve": expr["curve_id"],
                "prepare_s": duration,
            }
        elif family == "F04":
            (result,) = log_rows(log, "A4 RESULT ")
            duration = float(re.search(r"A4 COMMIT age=([\d.]+)", log.read_text())[1])
            assert (
                result["curve"] == "res://art_kit/curves/" + expr["curve_id"] + ".tres"
            )
            assert (
                result["ok"] and result["contacts"] == 8 and result["front_steps"] > 0
            )
            assert result["max_front_error_m"] < 1e-5 and not absent
            assert mounted[expr["front_atom"]["scene"]] == 2
            windows = [
                [0.80, 0.80 + duration + 6.5 / recipe["front"]["speed_m_s"] + 0.75]
            ]
            outcome = dict(result, prepare_s=duration, curve=expr["curve_id"])
        else:
            (result,) = log_rows(log, "B1 RESULT ")
            (actors,) = log_rows(log, "B1 HOSTS ")
            (run,) = log_rows(log, "B1 RUN ")
            assert (
                result["ok"]
                and result["support_marks"] == result["count"]
                and not absent
            )
            assert run["recipe_sha256"] == digest(recipe_file)
            assert (
                mounted[expr["contact_atom"]["scene"]] == result["contact_events"] > 0
            )
            assert mounted[expr["ground_atom"]["scene"]] > result["support_marks"]
            duration = max(a["first_rise_s"] for a in actors)
            windows = [[0.95, 9.35]]
            outcome = dict(result, last_first_rise_s=duration)
        assert set(mounted).issubset(allowed) and all(c > 0 for c in mounted.values())
        if family != "B":
            assert 0.8 <= duration <= 1.6
        else:
            assert 0 < duration <= 1.6
        frame_count = int(re.search(r"(\d+) frames at 30 FPS", log.read_text())[1])
        hold, full_hold = frame_holds(video, windows, frame_count)
        assert full_hold < 0.8, (name, full_hold)
        assert hold <= 0.30, (name, windows, hold)
        report["takes"][name] = {
            "recipe_sha256": digest(recipe_file),
            "video_sha256": digest(video),
            "log_sha256": digest(log),
            "declared": sorted(roots),
            "mounted": mounted,
            "hold_windows_s": windows,
            "max_hold_s": hold,
            "full_movie_max_hold_s": full_hold,
            "frames": frame_count,
            "audio_peak": audio_peak(video),
            "public_scenes_only": True,
            "world": outcome,
        }
    report.update(passed=True, dead_waits=False)
    save(PROOF / "exp_ab_composition_audit.json", report)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gate", choices=["gate1", "gate2"])
    args = parser.parse_args()
    (gate1 if args.gate == "gate1" else gate2)()
