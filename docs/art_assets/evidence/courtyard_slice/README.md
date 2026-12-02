# Ruined Chapel Courtyard · Stage 2B

## Play the 60–90 second encounter

From the repository root, launch the scene directly. Movement follows the camera. Move with **WASD**, roll with **Space**, and point at the flagstones to aim. **1–4** select and cast F03, B1, J08 and T3. **RMB** repeats the selection at the cursor. **Esc** cancels the ritual. **R** resets the room. **H** toggles the encounter HUD.

```sh
GODOT=.local/godot/Godot.app/Contents/MacOS/Godot
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

1. From the south entry, let the knight approach and roll at the end of the windup.
2. Keep the fractured pillar on the right edge of F03 and aim at the knight beyond it. When the knight approaches the west rubble, aim B1 where you want the nearby stones to land. B1 selects rubble within 4.5 m of that aim point.
3. Aim J08 into the water channel and walk over the ice. Return along the west bank. A cast on dry flagstones leaves local rime.
4. Aim T3 at the west rubble from the nave. The local 38° lens shows the core 3.6 m above the aimed spot and the umbra beneath it. Press Esc to recover the normal camera, then continue to the north altar threshold near Z = −8.2 m. The scars, frozen channel and displaced stone remain in the room.

For an interactive 90-second video, start native screen recording just before launching the scene. The main-display recording goes to the Stage 2B scratch directory.

```sh
mkdir -p .local/courtyard_build/stage2b
/usr/sbin/screencapture -v -V 90 -D 1 "$PWD/.local/courtyard_build/stage2b/playtest.mov" &
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/courtyard_slice/CourtyardSlice.tscn
```

## Live tuning

The workbench mounts the same scene, cast coordinator and actors with pursuit and the encounter HUD off. Tweak the eight sliders, cast from the ritual buttons and use **重置** to restore the encounter state. **载入预设** recalls the Gate #1 still settings.

```sh
"$GODOT" --path game --rendering-method forward_plus --rendering-driver metal \
  --resolution 1920x1080 res://art_lab/asset_viewer/CourtyardWorkbench.tscn
```

## Walkthrough and regression checks

The scripted route used camera-relative movement inputs, both cleave outcomes and a viewport-local right-click. A waypoint directs the knight's normal approach controller to the signed blade lane for the F03 shot. The camera pans at the basin and altar edges during play. The route around the settled rubble uses current Jolt colliders and walks each turn through the normal movement controls. The authored F03/B1/J08/T3 sequence shares the pool, all eight bodies and the same ledger. A repeated front and an explicit reset are tested after the exit. Persistent marks are the committed surface traces. The active sigil and omen circle recede at ritual end.

The current headless and Metal routes ran **63.18 s** and measured the mage at **121.3 px**. The exit retained **11,297,439,976 mg** of ice, **seven displaced rocks** and **17 committed ground marks**. The walkthrough passed **55/55** headless and **65/65** on Metal. The Stage 2A draft capture rerun passed **23/23** using a scratch copy with its output path relocated. The frozen standalone runner activates the legacy Gate preview, where an omitted aim allows the original 35° north-arch framing. Ordinary `start_spell(id, aim)` uses the spatial runtime.

- `actors` · 51/51 · 0 errors · 0 warnings
- `batch1` · 35/35 · 0 errors · 0 warnings
- `batch2_thermal` · 39/39 · 0 errors · 0 warnings
- `batch2_support` · 70/70 · 0 errors · 1 warning
- `spell_bench` · 40/40 · 0 errors · 1 warning

[Walkthrough and validation JSON](courtyard_slice_audit.json)

## Spatial spells and DSL

| Probe | Result |
|---|---|
| T3 at southwest, west rubble and east bank | Core and field coincide at all three aims. Caster, umbra and core project between 21.8% and 65.4% of viewport height. |
| T3 west rubble versus southwest | West rubble rose 3.70 m on Metal. Southwest delivered zero rubble receipts. |
| J08 dry versus wet | Dry cast froze 0 mg. Wet cast froze 11,297,439,976 mg and recorded 41 contacts across the ice. |
| B1 far versus near | Far cast selected zero bodies. Near cast selected seven ledger-bound rocks, lifted them up to 1.67 m and released them to Jolt. |
| Frozen v0.3 JSON | Five fixtures cast live. The gold F08 ward admitted a mechanical grant, heat transferred 5,400 J, the pressure front paid 100% of its charge reserve, water front fed F04 from committed ice growth, and gravity delivered upward impulses. Combined support and thermal steps each committed on one cast. |

`cast_dsl(recipe_path, aim)` accepts a `res://data/magic_v0_3/recipes/` path and a world-space point from a gameplay caller. `DslSpellAdapter.compile_presentation(document)` also supports composition before `cast_presentation(spec, aim)`. The bridge compiled all ten frozen catalog recipes in the descriptor checks and exercised the five operations above in the courtyard. Capabilities that require a scene binding use available ledger records. The electric fixture reports a missing live conductor in this courtyard. The adapter preserves graph metadata for the consumer and schedules the supported capabilities from the caster's animation beats.

Spatial probes passed **43/43** headless and **56/56** on Metal. The atom and DSL descriptor suite passed **37/37**.

## Stage 2B Apple M6 1080p Metal timing baseline

The timing table and Gate comparison boards document Stage 2B. This spatial update supplies a fresh walkthrough and 2×3 proof board.

Every tier began and ended sampling with the console locked. The window had no focus on the sampled frames. The focused desktop budget remains unverified. An earlier locked B1 sample with the same peak draw and primitive counts measured 14.490 ms median. The table shows the final run. Each row uses 120 warmup and 360 sampled frames with VSync disabled and the frame rate uncapped. The two static tiers retain the baked indirect lighting and mute visible atmospheric layers. Each ritual row sustains its actual committed peak state while rendering the full room. Draw calls, primitives and video memory are the maximum observed during the sample window. Per-frame focus counts and console lock readings at both sample boundaries are in the JSON.

| Tier | Median ms | P95 ms | P99 ms | Peak MiB | Peak draws | Peak primitives | Presentation |
|---|---:|---:|---:|---:|---:|---:|---|
| static_only | 8.433 | 11.275 | 12.943 | 351.42 | 77 | 139,053 | locked |
| static_plus_actors | 8.569 | 15.021 | 29.499 | 351.42 | 91 | 221,953 | locked |
| still_full | 12.409 | 14.013 | 15.431 | 396.61 | 170 | 237,707 | locked |
| f03 | 13.320 | 15.858 | 19.065 | 397.02 | 202 | 249,341 | locked |
| b1 | 80.477 | 273.554 | 395.346 | 396.58 | 189 | 242,923 | locked |
| j08 | 16.444 | 190.656 | 268.233 | 403.08 | 158 | 243,344 | locked |
| t3 | 15.816 | 218.587 | 306.831 | 413.47 | 209 | 345,387 | locked |

[Native performance JSON](courtyard_slice_perf.json)

## Evidence and reproduction

- [Gate #1 still](courtyard_gate_01_still.jpg)
- [Gate #1 F03 release](courtyard_gate_02_f03.jpg)
- [Gate #1 T3 omen](courtyard_gate_03_t3.jpg)
- [Spatial spell atoms Metal proof](courtyard_spatial_atoms_proof.jpg)
- [Eight frames from one continuous walkthrough](courtyard_walkthrough_strip.jpg)
- [Live CourtyardWorkbench](courtyard_workbench_live.jpg)

```sh
STAGE="$PWD/.local/courtyard_build/atom_fix"
VERIFY=res://art_lab/courtyard_slice/verify_courtyard_slice.gd
mkdir -p "$STAGE"
"$GODOT" --headless --path game --fixed-fps 60 --script "$VERIFY" -- headless "$STAGE/walk-headless"
"$GODOT" --headless --path game --fixed-fps 60 --script "$VERIFY" -- atoms-proof "$STAGE/atoms-headless"
"$GODOT" --headless --path game --fixed-fps 60 --script res://art_lab/spell_bench/verify_spell_atoms.gd \
  -- "$STAGE/spell_atoms.json"
for mode in atoms-proof metal-walkthrough; do
  output=metal-atoms
  if [ "$mode" = metal-walkthrough ]; then output=metal-walk; fi
  "$GODOT" --path game --rendering-method forward_plus --rendering-driver metal --disable-vsync \
    --max-fps 0 --resolution 1920x1080 --position 0,0 --audio-driver Dummy --script "$VERIFY" -- "$mode" "$STAGE/$output"
done
"$GODOT" --headless --path game --fixed-fps 60 --script res://runtime/courtyard_actors/test_courtyard_actors.gd \
  > "$STAGE/actors.log" 2>&1
for suite in batch1 batch2_thermal batch2_support; do
  "$GODOT" --headless --path game --fixed-fps 60 --script "res://world_law/tests/$suite.gd" > "$STAGE/$suite.log" 2>&1
done
"$GODOT" --headless --path game --fixed-fps 60 --script res://art_lab/spell_bench/verify_spell_bench.gd \
  -- "$STAGE/spell_bench" > "$STAGE/spell_bench.log" 2>&1
python3 -B game/art_lab/courtyard_slice/assemble_courtyard_evidence.py --publish-spatial --scratch "$STAGE"
```
