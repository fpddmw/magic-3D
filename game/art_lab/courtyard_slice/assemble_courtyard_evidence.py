#!/usr/bin/env python3
"""Publish the courtyard's native render captures, timing samples and walkthrough checks."""
import argparse
import hashlib
import json
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[3]
SCRATCH = ROOT / ".local/courtyard_build/stage2b"
EVIDENCE = ROOT / "docs/art_assets/evidence/courtyard_slice"
REFERENCES = EVIDENCE.parent / "courtyard_style_frames"
GATES = (
    ("01_still", "Still courtyard", "style_01_still_b.png", "gate_still"),
    ("02_f03", "Arc blade release", "style_02_f03_release_a.png", "gate_f03"),
    ("03_t3", "Dark moon omen", "style_03_t3_omen_semantic_b.png", "gate_t3"),
)
WALK = (
    ("walk_01_entry", "Entry"),
    ("walk_02_dodge", "Cleave and dodge"),
    ("walk_03_front", "Pillar cut and stagger"),
    ("walk_04_rubble", "Boulder lift and throw"),
    ("walk_05_freeze", "Water freezes"),
    ("walk_06_ice", "Walking on frozen ice"),
    ("walk_07_omen", "35° dark moon omen"),
    ("walk_08_exit", "North exit and aftermath"),
)
TIERS = ("static_only", "static_plus_actors", "still_full", "f03", "b1", "j08", "t3")
SUITES = ("actors", "batch1", "batch2_thermal", "batch2_support", "spell_bench")
BACKGROUND = "#141e24"
INK = "#e8e5da"
MUTED = "#aebfc4"


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def image(path, native=False):
    with Image.open(path) as source:
        if native and source.size != (1920, 1080):
            raise ValueError(f"Expected 1920×1080 Metal capture, got {source.size} in {path}")
        return source.convert("RGB")


def font(size, serif=False):
    name = "Georgia.ttf" if serif else "Arial.ttf"
    return ImageFont.truetype(f"/System/Library/Fonts/Supplemental/{name}", size)


def panel(board, source, xy, size):
    fitted = ImageOps.contain(source, size, method=Image.Resampling.LANCZOS)
    x, y = xy
    board.paste(fitted, (x + (size[0] - fitted.width) // 2, y + (size[1] - fitted.height) // 2))


def gate_board(name, title, signed, live):
    board = Image.new("RGB", (1920, 680), BACKGROUND)
    draw = ImageDraw.Draw(board)
    draw.text((38, 26), title, font=font(43, serif=True), fill=INK)
    for index, (label, frame) in enumerate((("Gate #1 reference", signed), ("CourtyardSlice · Metal", live))):
        x = 38 + index * 936
        panel(board, frame, (x, 101), (908, 511))
        draw.text((x, 627), label, font=font(23), fill=MUTED)
    board.save(EVIDENCE / f"courtyard_gate_{name}.jpg", quality=95, subsampling=0)


def walkthrough_board(metal, stamps, seconds, spatial=False):
    board = Image.new("RGB", (2560, 928), BACKGROUND)
    draw = ImageDraw.Draw(board)
    draw.text((38, 26), "A single encounter", font=font(45, serif=True), fill=INK)
    draw.text((41, 85), f"{seconds:.1f} seconds · one HallWorld and WorldLedger", font=font(23), fill=MUTED)
    for index, (name, label) in enumerate(WALK):
        if spatial and name == "walk_07_omen":
            label = "38° local dark moon omen"
        x, y = 38 + index % 4 * 631, 132 + index // 4 * 397
        panel(board, image(metal / f"{name}.png", native=True), (x, y), (592, 333))
        draw.text((x, y + 346), f"{index + 1:02d}   {label}", font=font(23), fill=INK)
        stamp = f"{stamps[name]:.1f} s"
        draw.text((x + 591 - draw.textlength(stamp, font=font(20)), y + 348),
                  stamp, font=font(20), fill=MUTED)
    board.save(EVIDENCE / "courtyard_walkthrough_strip.jpg", quality=95, subsampling=0)


def spatial_atoms_board(metal, walk_dir, report):
    metrics = report["walkthrough"]
    sites = (
        ("southwest", "Southwest floor", "0 rubble contacts"),
        ("west_rubble", "West rubble", f"{metrics['spatial']['west_rubble']['law']['field_rock_ascent_m']:.2f} m rubble lift"),
        ("east_bank", "East bank", "Ground umbra under the aimed core"),
    )
    board = Image.new("RGB", (2880, 1360), BACKGROUND)
    draw = ImageDraw.Draw(board)
    draw.text((40, 26), "Aimed spell atoms", font=font(48, serif=True), fill=INK)
    draw.text((43, 92), "CourtyardSlice · 1920 × 1080 Metal captures · 2.5D perspective", font=font(24), fill=MUTED)
    for index, (name, label, detail) in enumerate(sites):
        x = 40 + index * 944
        draw.text((x, 143), f"T3 / {label}", font=font(28), fill=INK)
        panel(board, image(metal / f"atom_{name}.png", native=True), (x, 184), (912, 513))
        delta = metrics["spatial"][name]["delta_m"]
        draw.text((x, 707), f"{detail} · {delta:.3f} m core-to-field separation", font=font(22), fill=MUTED)
    groups = (
        ("J08 / Floor versus water", (
            ("dry", "Dry rime · 0 mg frozen"), ("water", "Water · 11.3 billion mg frozen"),
            ("walk_06_ice", "Walking on the solid bridge"))),
        ("B1 / Out of reach versus in reach", (
            ("b1_far", "Far bank · 0 rocks selected"),
            ("b1_near", f"West rubble · {len(metrics['b1_near']['guided_ids'])} rocks selected"))),
        ("Magic DSL v0.3 / Capability-driven visuals", (
            ("dsl_bear_load", "bear_load · F08 ward"), ("dsl_heat", "heat · fire and thermal receipt"),
            ("dsl_pressure_wind", "pressure_wind · F04 wave"), ("dsl_water_front", "water_front · liquid phase change"))),
    )
    for index, (title, photos) in enumerate(groups):
        x = 40 + index * 944
        draw.text((x, 766), title, font=font(28), fill=INK)
        for slot, (name, label) in enumerate(photos):
            px, py = x + slot % 2 * 461, 807 + slot // 2 * 265
            path = walk_dir / f"{name}.png" if name.startswith("walk_") else metal / f"atom_{name}.png"
            panel(board, image(path, native=True), (px, py), (450, 231))
            draw.text((px + 20, py + 233), label, font=font(19), fill=MUTED)
    guide = metrics["b1_near"]
    draw.text((520, 1135), f"{metrics['wet_phase']['foot_contacts']} sampled foot contacts on ice",
              font=font(22), fill=MUTED)
    draw.text((1004, 1135), f"{guide['guide_radius_m']:.1f} m query radius · {guide['rock_peak_lift_m']:.2f} m peak lift",
              font=font(24), fill=INK)
    draw.text((1004, 1180), "The original bodies fall back to the courtyard through Jolt.",
              font=font(20), fill=MUTED)
    board.save(EVIDENCE / "courtyard_spatial_atoms_proof.jpg", quality=95, subsampling=0)


def publish_spatial(scratch):
    metal = scratch / "metal-atoms"
    walk_dir = scratch / "metal-walk"
    headless = read_json(scratch / "walk-headless/courtyard_slice_audit.json")
    native = read_json(walk_dir / "courtyard_slice_audit.json")
    atoms = {"headless": read_json(scratch / "atoms-headless/courtyard_atoms_audit.json"),
             "native": read_json(metal / "courtyard_atoms_audit.json"),
             "descriptor_checks": read_json(scratch / "spell_atoms.json")}
    regressions = suite_results(scratch)
    if (not all(report["passed"] for report in (headless, native, *atoms.values()))
            or set(regressions) != set(SUITES)
            or not all(row["passed"] == row["total"] and row["errors"] == 0 for row in regressions.values())):
        raise ValueError("Passing spatial, walkthrough, descriptor and regression audits are required.")
    spatial_atoms_board(metal, walk_dir, atoms["native"])
    story = native["walkthrough"]
    walkthrough_board(walk_dir, story["frames"], story["session_seconds"], spatial=True)
    audit = read_json(EVIDENCE / "courtyard_slice_audit.json")
    audit.update(headless=headless, native_walkthrough=native, spatial_atoms=atoms, regressions=regressions)
    compatibility = scratch / "compat/draft_metrics.json"
    if compatibility.exists():
        audit["stage2a_draft_capture_checks"] = read_json(compatibility)["checks"]
    audit["boards_sha256"] = {path.name: hashlib.sha256(path.read_bytes()).hexdigest()
                              for path in sorted(EVIDENCE.glob("*.jpg"))}
    write_json(EVIDENCE / "courtyard_slice_audit.json", audit)
    write_json(EVIDENCE.parent / "spell_bench/spell_atoms_audit.json", atoms["descriptor_checks"])


def suite_results(logs):
    results = {}
    for name in SUITES:
        path = logs / f"{name}.log"
        if not path.exists():
            continue
        log = path.read_text(encoding="utf-8")
        payloads = re.findall(r"RESULT(?: \d+/\d+)? (\{[^\n]+\})", log)
        if not payloads:
            continue
        checks = json.loads(payloads[-1])
        results[name] = {"passed": sum(value is True for value in checks.values()),
                         "total": len(checks),
                         "errors": len(re.findall(r"(?m)^(?:SCRIPT )?ERROR:", log)),
                         "warnings": len(re.findall(r"(?m)^WARNING:", log))}
    return results


def report_readme(audit, perf):
    walkthrough = audit["headless"]["walkthrough"]
    rows = []
    for name in TIERS:
        row = perf["tiers"][name]
        rows.append(f"| {name} | {row['median_ms']:.3f} | {row['p95_ms']:.3f} | {row['p99_ms']:.3f} | "
                    f"{row['peak_vram_mib']:.2f} | {row['peak_draw_calls']:,} | {row['peak_primitives']:,} | "
                    f"{row['presentation']} |")
    checks = []
    for name, suite in audit["regressions"].items():
        checks.append(f"- `{name}` · {suite['passed']}/{suite['total']} · {suite['errors']} errors · {suite['warnings']} warnings")
    headless = audit["headless"]
    metal = audit["native_walkthrough"]
    render_checks = audit["native_gate_and_performance_checks"]
    compatibility = audit.get("stage2a_draft_capture_checks", {})
    legacy_note = ""
    if compatibility:
        legacy_note = (f"Stage 2A's draft capture passed **{sum(compatibility.values())}/{len(compatibility)}** checks "
                       "using a scratch copy with the output path relocated.")
    focus = ("Every sampled tier ran on the unlocked desktop with focus." if perf["all_tiers_focused_unlocked"]
             else "Presentation state varies by tier. Only rows marked `desktop_focused` qualify as unlocked, focused desktop timings.")
    if all(perf["tiers"][name]["presentation"] == "locked" for name in TIERS):
        focus = "Every tier began and ended sampling with the console locked. The window had no focus on the sampled frames. The focused desktop budget remains unverified."
    comparison = perf.get("earlier_locked_b1")
    if comparison:
        focus += (f" An earlier locked B1 sample with the same peak draw and primitive counts measured "
                  f"{comparison['median_ms']:.3f} ms median. The table shows the final run.")
    text = f"""# Ruined Chapel Courtyard · Stage 2B

## Play the 60–90 second encounter

From the repository root, launch the scene directly. Movement follows the camera. Move with **WASD**, roll with **Space**, and point at the flagstones to aim. **1–4** select and cast F03, B1, J08 and T3. **RMB** repeats the selection at the cursor. **Esc** cancels the ritual. **R** resets the room. **H** toggles the encounter HUD.

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \\
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

1. From the south entry, let the knight approach and roll at the end of the windup.
2. Keep the fractured pillar on the right edge of F03 and aim at the knight beyond it. Aim B1 at the knight to send the rubble down that lane.
3. Use J08 at the channel and walk over the ice. Return along the west bank.
4. Cast T3 from the nave and let the lens reach the north arch. Press Esc to recover the normal camera, then continue to the north altar threshold near Z = −8.2 m. The scars, frozen channel and displaced stone remain in the room.

For an interactive 90-second video, start native screen recording just before launching the scene. The main-display recording goes to the Stage 2B scratch directory.

```sh
mkdir -p .local/courtyard_build/stage2b
/usr/sbin/screencapture -v -V 90 -D 1 "$PWD/.local/courtyard_build/stage2b/playtest.mov" &
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \\
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

## Live tuning

The workbench mounts the same scene, cast coordinator and actors with pursuit and the encounter HUD off. Tweak the eight sliders, cast from the ritual buttons and use **重置** to restore the encounter state. **载入预设** recalls the Gate #1 still settings.

```sh
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \\
  --resolution 1920x1080 res://art_lab/asset_viewer/CourtyardWorkbench.tscn
```

## Walkthrough and regression checks

The scripted route used camera-relative movement inputs, both cleave outcomes and a viewport-local right-click. A waypoint directs the knight's normal approach controller to the signed blade lane for the F03 shot. The camera pans at the basin and altar edges during play. The route around the settled rubble uses current Jolt colliders and walks each turn through the normal movement controls. The authored F03/B1/J08/T3 sequence shares the pool, all eight bodies and the same ledger. A repeated front and an explicit reset are tested after the exit. Persistent marks are the committed surface traces. The active sigil and omen circle recede at ritual end.

The headless timeline ran **{walkthrough['session_seconds']:.2f} s** and measured the mage at **{walkthrough['mage_px_height_1080p']:.1f} px**. The exit retained **{walkthrough['exit_ice_mg']:,} mg** of ice and **{walkthrough['exit_mark_count']}** committed ground marks. Headless **{sum(headless['checks'].values())}/{headless['check_count']}**. Native walkthrough and workbench **{sum(metal['checks'].values())}/{metal['check_count']}**. Native Gate captures and sample conditions **{sum(render_checks.values())}/{len(render_checks)}**. {legacy_note}

{chr(10).join(checks)}

[Walkthrough and validation JSON](courtyard_slice_audit.json)

## Apple M6 1080p Metal

{focus} Each row uses 120 warmup and 360 sampled frames with VSync disabled and the frame rate uncapped. The two static tiers retain the baked indirect lighting and mute visible atmospheric layers. Each ritual row sustains its actual committed peak state while rendering the full room. Draw calls, primitives and video memory are the maximum observed during the sample window. Per-frame focus counts and console lock readings at both sample boundaries are in the JSON.

| Tier | Median ms | P95 ms | P99 ms | Peak MiB | Peak draws | Peak primitives | Presentation |
|---|---:|---:|---:|---:|---:|---:|---|
{chr(10).join(rows)}

[Native performance JSON](courtyard_slice_perf.json)

## Evidence and reproduction

- [Gate #1 still](courtyard_gate_01_still.jpg)
- [Gate #1 F03 release](courtyard_gate_02_f03.jpg)
- [Gate #1 T3 omen](courtyard_gate_03_t3.jpg)
- [Eight frames from one continuous walkthrough](courtyard_walkthrough_strip.jpg)
- [Live CourtyardWorkbench](courtyard_workbench_live.jpg)

```sh
STAGE="$PWD/.local/courtyard_build/stage2b"
VERIFY=res://art_lab/courtyard_slice/verify_courtyard_slice.gd
"$GODOT" --headless --path game --fixed-fps 60 --script "$VERIFY" -- headless "$STAGE/headless"
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal --disable-vsync \\
  --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script "$VERIFY" -- metal "$STAGE/metal"
"$GODOT" --headless --path game --script res://runtime/courtyard_actors/test_courtyard_actors.gd > "$STAGE/actors.log" 2>&1
for suite in batch1 batch2_thermal batch2_support; do
  "$GODOT" --headless --path game --fixed-fps 60 --script "res://world_law/tests/$suite.gd" > "$STAGE/$suite.log" 2>&1
done
"$GODOT" --headless --path game --fixed-fps 60 --script res://art_lab/spell_bench/verify_spell_bench.gd \\
  -- "$STAGE/spell" > "$STAGE/spell_bench.log" 2>&1
.local/char3d/venv/bin/python -B game/art_lab/courtyard_slice/assemble_courtyard_evidence.py
```
"""
    (EVIDENCE / "README.md").write_text(text, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scratch", type=Path, default=SCRATCH)
    parser.add_argument("--metal-dir", type=Path, help="Native capture directory, if moved after capture")
    parser.add_argument("--walkthrough-dir", type=Path, help="Separate continuous Metal walkthrough capture")
    parser.add_argument("--publish-spatial", action="store_true", help="Publish spatial proof and the current walkthrough")
    args = parser.parse_args()
    if args.publish_spatial:
        publish_spatial(args.scratch)
        return
    metal = args.metal_dir or args.scratch / "metal"
    walk_dir = args.walkthrough_dir or metal
    headless = read_json(args.scratch / "headless/courtyard_slice_audit.json")
    render = read_json(metal / "courtyard_slice_audit.json")
    native = read_json(walk_dir / "courtyard_slice_audit.json")
    render_checks = {label: passed for label, passed in render["checks"].items()
                     if label.startswith(("native ", "capture is HUD-free ", "ritual capture is HUD-free ", "1080p image gate_"))}
    perf = read_json(metal / "courtyard_slice_perf.json")
    if set(perf["tiers"]) != set(TIERS) or perf["driver"] != "metal" or perf["viewport"] != [1920, 1080]:
        raise ValueError("The native captures and all seven 1080p Metal tiers are required.")
    regressions = suite_results(args.scratch)
    if set(regressions) != set(SUITES):
        raise ValueError("All five regression logs are required.")
    perf["all_recorded_medians_within_budget"] = all(perf["tiers"][name]["budget_ok"] for name in TIERS)
    prior = args.scratch / "metal/courtyard_slice_perf.json"
    if prior.exists() and prior.resolve() != (metal / "courtyard_slice_perf.json").resolve():
        earlier = read_json(prior)["tiers"]["b1"]
        workload = ("peak_draw_calls", "peak_primitives")
        if earlier["screen_locked"] and all(earlier[key] == perf["tiers"]["b1"][key] for key in workload):
            perf["earlier_locked_b1"] = {key: earlier[key] for key in
                (*workload, "median_ms", "p95_ms", "p99_ms", "screen_locked", "window_focused")}
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    for name, title, reference, capture in GATES:
        gate_board(name, title, image(REFERENCES / reference), image(metal / f"{capture}.png", native=True))
    story = native["walkthrough"]
    walkthrough_board(walk_dir, story["frames"], story["session_seconds"])
    image(walk_dir / "workbench_live.png", native=True).save(
        EVIDENCE / "courtyard_workbench_live.jpg", quality=95, subsampling=0)
    write_json(EVIDENCE / "courtyard_slice_perf.json", perf)
    audit = {
        "passed": headless["passed"] and native["passed"] and all(render_checks.values()) and all(
            row["passed"] == row["total"] and row["errors"] == 0 for row in regressions.values()),
        "desktop_performance_verified": all(perf["tiers"][name]["desktop_budget_verified"] for name in TIERS),
        "headless": headless,
        "native_walkthrough": native,
        "native_gate_and_performance_checks": render_checks,
        "regressions": regressions,
        "boards_sha256": {path.name: hashlib.sha256(path.read_bytes()).hexdigest()
                          for path in sorted(EVIDENCE.glob("*.jpg"))},
    }
    compatibility = args.scratch / "compat/draft_metrics.json"
    if compatibility.exists():
        audit["stage2a_draft_capture_checks"] = read_json(compatibility)["checks"]
    write_json(EVIDENCE / "courtyard_slice_audit.json", audit)
    report_readme(audit, perf)


if __name__ == "__main__":
    main()
