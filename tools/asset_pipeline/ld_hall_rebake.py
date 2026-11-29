"""Gate 2 provenance and like-for-like timing comparisons for the two hall audits."""
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE = "cc9b3ba608ef817fea6664fa5132151504293c21"


def archived(commit, batch):
    path = f"docs/art_assets/evidence/wa_{batch}/wa_{batch}_audit.json"
    return json.loads(subprocess.check_output(["git", "show", f"{commit}:{path}"], cwd=ROOT))


def comparison(current, previous, memory_key):
    assert current.keys() == previous.keys()
    result = {}
    for name, now in current.items():
        old = previous[name]
        assert now["vsync_mode"] == 0
        assert now.get("viewport_px") == [1920, 1080] or now.get("viewport") == "(1920.0, 1080.0)"
        result[name] = {
            "prior_mean_fps": old["mean_fps"], "current_mean_fps": now["mean_fps"],
            "delta_fps": now["mean_fps"] - old["mean_fps"],
            "delta_p95_ms": now["p95_ms"] - old["p95_ms"],
            "delta_max_ms": now["max_ms"] - old["max_ms"],
            "delta_peak_render_bytes": now[memory_key] - old[memory_key],
        }
    return result


def rebake(batch, recordings, realtime):
    protected = ["game/world_law", "docs/art_assets/evidence/lookdev"]
    for args in [["diff", "--name-only", BASE], ["ls-files", "--others", "--exclude-standard"]]:
        assert not subprocess.check_output(["git", *args, "--", *protected], cwd=ROOT)
    commit = "70e52e0" if batch == "b1" else BASE
    prior = archived(commit, batch)
    assert recordings.keys() == (prior["headless"] if batch == "b1" else prior["takes"]).keys()
    for take, recorded in recordings.items():
        checks = prior["headless"][take] if batch == "b1" else prior["takes"][take]["headless_checks"]
        assert all(recorded["checks"].get(k) is True for k in checks), take
        stage = recorded.get("audit", recorded)["stage"]
        assert stage["probes"] == 2 and stage["sconces"] == 14
    if batch == "b1":
        deltas = comparison(realtime, prior["unpaced_render_runs"], "peak_renderer_bytes")
    else:
        old = {take: data["realtime"] for take, data in prior["takes"].items()}
        deltas = comparison(realtime, old, "render_bytes_peak")
    return {
        "gate": "WA-LD-Gate2-HallRebake",
        "source_baseline": BASE,
        "world_law_changed_paths": [],
        "gate1_visual_review": "accepted by user",
        "hall_visual_review": "pending",
        "prior_assertions_preserved": True,
        "performance_reference_commit": commit,
        "target_mean_fps": 60,
        "takes_below_60_fps": [take for take, run in realtime.items() if run["mean_fps"] < 60],
        "like_for_like": deltas,
    }
