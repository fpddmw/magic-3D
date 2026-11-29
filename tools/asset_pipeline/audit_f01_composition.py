"""Cross-check mounted scenes, Jolt events, fixed-tick aperture and the delivered footage."""
import hashlib
import json
import re
from pathlib import Path
import subprocess

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
KIT = ROOT/"game/art_kit"


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def scene_references(value):
    if isinstance(value, dict):
        value = list(value.values())
    if isinstance(value, list):
        return {path for child in value for path in scene_references(child)}
    return {value} if isinstance(value,str) and value.endswith(".tscn") else set()


def measured_hold(video, ffmpeg, start, end):
    # Accumulate slow motion against the last changed frame. Scaling and area
    # thresholds suppress individual encoding speckles. No overlays in the hall.
    cmd = [ffmpeg, "-v", "error", "-i", str(video), "-vf", "scale=384:216:flags=area",
           "-an", "-pix_fmt", "rgb24", "-f", "rawvideo", "-"]
    frames = np.frombuffer(subprocess.check_output(cmd), np.uint8).reshape(-1,216,384,3)
    anchor = round(start*30)
    longest = 0
    for i in range(anchor+1, min(round(end*30)+1,len(frames))):
        delta = np.abs(frames[i].astype(np.int16)-frames[anchor])
        if (delta.max(axis=2)>4).sum() >= 24:
            anchor = i
        longest = max(longest, i-anchor)
    return longest/30


def audit(proof, ffmpeg):
    bench = proof.with_name("F01_atoms")
    gate = json.loads((bench/"gate1.json").read_text())
    cuts = json.loads((bench/"f01_interrupt_trace.json").read_text())
    scenes = sorted(p.relative_to(ROOT/"game").as_posix() for p in (KIT/"families/F01_core").rglob("*.tscn"))
    assert scenes == ["art_kit/families/F01_core/F01_core.tscn"]
    assert not (KIT/"families/F01_core/accretion").exists()
    assert not (ROOT/"tools/asset_pipeline/build_f01_accretion.py").exists()
    lab = ROOT/"game/art_lab/f01"
    hall = (lab/"hall.gd").read_text()
    # The only variant literal selects the CLI default. Scene factories belong to the JSON.
    assert not re.search(r"""["']v[123]["']""", hall.replace('options.get("recipe","v1")', ''))
    assert "res://art_kit/families/" not in hall and "res://art_kit/effects/" not in hall
    report = {"gate1_sha256":sha256(bench/"gate1.json"), "hall_sha256":sha256(lab/"hall.gd"),
              "contract_sha256":sha256(ROOT/"docs/art_assets/thin_contract.md"),
              "variant_literals_outside_default":0, "gate1": "../F01_atoms/gate1.json", "family_scenes": scenes,
              "entry_state_max_delta": max(c["max_entry_delta"] for c in cuts),
              "entry_rgb8_max_delta": max(c["entry_rgb8_max"] for c in cuts),
              "interrupt_cases": len(cuts), "variants": {}}
    assert gate["passed"] and len(cuts)==108 and report["entry_state_max_delta"]==report["entry_rgb8_max_delta"]==0
    report["hold_measurement"] = {"source": "decoded hall MP4, after carrier opening through end_s",
        "fps": 30, "downsample": [384,216], "changed_if": "at least 24 pixels differ by >4 RGB8 levels from last changed frame"}
    approved = {g.removeprefix("game/") for g in gate["source_sha256"] if g.endswith(".tscn")}
    for key in ("v1","v2","v3"):
        recipe = json.loads((ROOT/f"game/art_lab/f01/recipes/{key}.json").read_text())
        expr = recipe["Expression"]
        trace = json.loads((proof/f"f01_trace_{key}.json").read_text())
        slots = {name:expr[name] for name in ("birth_atom","carrier_atom","sustain_atoms","impact_atom","extent_atom")}
        atoms = [slots["birth_atom"],slots["carrier_atom"],slots["extent_atom"],*slots["sustain_atoms"]]
        if slots["impact_atom"]: atoms.append(slots["impact_atom"])
        expected = {a["scene"] for a in atoms}
        mounted = {m["scene"] for m in trace["mounts"]}
        assert scene_references(recipe)==expected
        assert mounted==expected and all(p.removeprefix("res://") in approved for p in expected)
        assert trace["opening_curve"]==slots["carrier_atom"]["curve_id"]
        assert trace["birth_preset"]==slots["birth_atom"]["params"]["preset"]
        assert trace["carrier_pack"]==slots["carrier_atom"]["pack"]
        curve = trace["opening_curve"].removeprefix("res://")
        assert "game/"+curve in gate["source_sha256"]
        opening = slots["carrier_atom"]["phases"][0]
        stable = round(opening[0]+opening[2],4)
        dead = measured_hold(proof/f"f01_hall_{key}.mp4",ffmpeg,stable,recipe["Processes"]["end_s"])
        assert dead <= .30, (key,"post-birth hold",dead)
        entry = {"recipe_sha256":sha256(lab/f"recipes/{key}.json"),"movie_sha256":sha256(proof/f"f01_hall_{key}.mp4"),
                 "slots":slots,"mounted_scenes":sorted(mounted),"public_scenes_only":True,
                 "max_post_open_hold_s":round(dead,4),"delivered_impulses":trace["delivered_impulses"]}
        report["variants"][key] = entry
        ticks = np.array(trace["ticks"])
        events = trace["events"]
        if key=="v1":
            early = ticks[ticks[:,0]<48]
            capture = ticks[(ticks[:,0]>=63)&(ticks[:,0]<270)]
            assert np.all(early[:,1]==8) and np.all(capture[:,1]==8)
            assert np.all(early[:,5]==0) and ticks[48,5]==1
            peak = float(np.max(ticks[48:61,3]))
            assert 1.11<peak<=1.121 and ticks[60,3]==1.
            contacts = [e for e in events if e.get("receipt")=="ground_contact"]
            assert len({e["body"] for e in contacts})==8
            assert all(e["normal"][1]>.65 and e["down_m_s"]>1.4 and e["scene"]==expr["impact_atom"]["scene"] for e in contacts)
            field = next(e["t"] for e in events if e.get("field")=="confinement")
            sustain = next(e["t"] for e in events if e.get("emitting"))
            assert field==sustain==1.05
            kick = [m for m in trace["mounts"] if m["scene"]==expr["birth_atom"]["params"]["ground_kick"]
                    and m["time_s"] < field]
            assert len(kick)==1 and kick[0]["time_s"]==.8
            # After initial settling, test the horizontal tremor of each actual body.
            pre = np.array([s["bodies_x_v"] for s in trace["samples"] if .1999 <= s["t"] <= .8001])
            horizontal = pre[:,:,0,:][:,:,[0,2]]
            drifts = np.linalg.norm(horizontal-horizontal[0],axis=2).max(axis=0)
            assert np.all((drifts>.001)&(drifts<.10))
            def heights(t):
                row = next(s for s in trace["samples"] if abs(s["t"]-t)<.001)
                return np.array([pv[0][1] for pv in row["bodies_x_v"]])
            lift = heights(1.20)-heights(1.00)
            assert min(lift)>.20
            entry.update(ground_kick_s=kick[0]["time_s"],
                         tremor_horizontal_excursion_m=[round(float(x),4) for x in drifts],
                         minimum_lift_by_1_20s_m=round(float(min(lift)),4))
            entry.update(tremor_start_s=0, pre_release_receivers_per_tick=8, snap_start_s=opening[0],
                         snap_duration_s=opening[2], observed_opening_peak=peak, sustained_field_start_s=field,
                         handoff_delay_after_birth_s=round(field-1.05,4), contact_count=len(contacts),
                         floor_contact_s=[min(e["t"] for e in contacts),max(e["t"] for e in contacts)])
        elif key=="v2":
            fronts=[e for e in events if e.get("receipt")=="field_front"]
            assert len(fronts)==1 and fronts[0]["delivered"]==8
            entry["pressure_front_receipt"] = fronts[0]
        else:
            assert trace["delivered_impulses"]==0 and expr["impact_atom"] is None
    report["passed"] = True
    (proof/"f01_composition_audit.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n")
