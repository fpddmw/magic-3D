#!/usr/bin/env python3
"""Deterministic validator for Magic 3D v2.0 atomic presentation blueprint, registry, and coverage."""

import csv
import json
import sys
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
V2 = REPO / "docs/art_assets/v2"

VALID_LIBS = {"A", "B", "C", "D", "E"}
VALID_PHASES = {"P1", "P2", "P3"}
PHASE_RANK = {"P1": 1, "P2": 2, "P3": 3}
EXPECTED_BATCHES = {
    "GS1_ice": 9,
    "GS2_pressure": 8,
    "GS3_rock_actor": 9,
    "GS4_water_mud": 11,
    "P1_curtain_load": 8,
    "P2A_optics_fire": 14,
    "P2B_flow_join": 9,
    "P2C_core_relation_director": 20,
    "P3_multiphase_net_gate": 12,
}
VALID_DOMAINS = {
    "D_PATH_ARC",
    "D_SURFACE_CURTAIN",
    "D_CLOSED_RING",
    "D_VOLUME_CORE",
    "D_SOLID_CHUNKS",
    "D_HOST_RIGID_EDGE",
    "D_BRANCH_GRAPH",
    "D_TERRAIN_PATCH",
    "D_PORTAL_FRAME",
    "D_ACTOR_RIG",
    "D_SCENE_STAGE",
}
VALID_DEPS = {
    "verified_in_a6cd63a",
    "readout_extension",
    "world_capability_p2",
    "world_capability_p3",
}


def fail(msg: str) -> None:
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def main() -> None:
    reg_path = V2 / "registry_v2.csv"
    cov_path = V2 / "corpus_coverage_v2.json"
    bp_path = V2 / "atomic_presentation_blueprint.md"
    mx_path = V2 / "corpus_coverage_matrix.md"
    rm_path = V2 / "execution_roadmap.md"

    for p in (reg_path, cov_path, bp_path, mx_path, rm_path):
        if not p.is_file():
            fail(f"Missing required artifact: {p}")

    # 1. Validate registry_v2.csv
    with open(reg_path, encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    if len(rows) != 100:
        fail(f"Expected 100 rows in registry_v2.csv, found {len(rows)}")

    assets = {}
    for row in rows:
        aid = row["asset_id"].strip()
        if not aid or aid in assets:
            fail(f"Duplicate or empty asset_id: {aid!r}")
        if row["library"] not in VALID_LIBS:
            fail(f"{aid}: invalid library {row['library']}")
        if not aid.startswith(row["library"]):
            fail(f"{aid}: asset_id prefix mismatch with library {row['library']}")
        if row["phase"] not in VALID_PHASES:
            fail(f"{aid}: invalid phase {row['phase']}")
        if row["batch"] not in EXPECTED_BATCHES:
            fail(f"{aid}: invalid batch {row['batch']}")
        if row["world_dependency"] not in VALID_DEPS:
            fail(f"{aid}: invalid world_dependency {row['world_dependency']}")
        if row["status"] != "candidate":
            fail(f"{aid}: initial status must be 'candidate', got {row['status']!r}")
        domains = [d.strip() for d in row["spatial_domains"].split(";") if d.strip()]
        if not domains or not set(domains).issubset(VALID_DOMAINS):
            fail(f"{aid}: invalid spatial_domains {row['spatial_domains']!r}")
        for col in ("name", "required_readouts", "compatible_packs", "implementation", "acceptance_and_counterfactual", "legacy_ref"):
            if not row[col].strip():
                fail(f"{aid}: empty column {col}")
        assets[aid] = row

    lib_cnt = Counter(r["library"] for r in rows)
    phase_cnt = Counter(r["phase"] for r in rows)
    batch_cnt = Counter(r["batch"] for r in rows)

    expected_libs = {"A": 16, "B": 15, "C": 36, "D": 14, "E": 19}
    expected_phases = {"P1": 45, "P2": 43, "P3": 12}
    if dict(lib_cnt) != expected_libs:
        fail(f"Library mismatch: {dict(lib_cnt)} != {expected_libs}")
    if dict(phase_cnt) != expected_phases:
        fail(f"Phase mismatch: {dict(phase_cnt)} != {expected_phases}")
    if dict(batch_cnt) != EXPECTED_BATCHES:
        fail(f"Batch mismatch: {dict(batch_cnt)} != {EXPECTED_BATCHES}")

    print(
        "REGISTRY_OK: 100 unique assets "
        f"(A={lib_cnt['A']}, B={lib_cnt['B']}, C={lib_cnt['C']}, D={lib_cnt['D']}, E={lib_cnt['E']} | "
        f"P1={phase_cnt['P1']}, P2={phase_cnt['P2']}, P3={phase_cnt['P3']})"
    )
    batch_str = ", ".join(f"{k}={batch_cnt[k]}" for k in EXPECTED_BATCHES)
    print(f"BATCHES_OK: {batch_str}")

    # 2. Validate 52 lexemes against lexicon_v1.json
    cov = json.loads(cov_path.read_text(encoding="utf-8"))
    lex_src = json.loads((REPO / "game/data/magic_v0_5/language/lexicon_v1.json").read_text(encoding="utf-8"))
    expected_lex_ids = [x["id"] for x in lex_src["lexemes"]]
    lex_map = cov.get("lexeme_mappings", {})
    if set(lex_map.keys()) != set(expected_lex_ids) or len(lex_map) != 52:
        fail(f"Lexeme mismatch: expected 52, got {len(lex_map)}")

    for item in lex_src["lexemes"]:
        lid = item["id"]
        rec = lex_map[lid]
        if rec["label"] != item["word"] or rec["domain"] != item["scope"] or rec["tier"] != item["tier"]:
            fail(f"Lexeme metadata drift on {lid}")
        if not rec["primary_atoms"] or any(a not in assets for a in rec["primary_atoms"]):
            fail(f"Lexeme {lid} references unknown atom in {rec['primary_atoms']}")

    print("LEXEMES_OK: 52/52 lexemes from lexicon_v1.json mapped")

    # 3. Validate 47 spells against corpus_v1.json
    corp_src = json.loads((REPO / "game/data/magic_v0_5/language/corpus_v1.json").read_text(encoding="utf-8"))
    corp_spells = cov.get("corpus_spells", [])
    if [s["spell_id"] for s in corp_spells] != [e["id"] for e in corp_src["entries"]]:
        fail("corpus_spells order/IDs do not match corpus_v1.json")

    for sp, src in zip(corp_spells, corp_src["entries"]):
        sid = sp["spell_id"]
        if sp["title"] != src["title"]:
            fail(f"{sid}: title mismatch")
        src_lex = [n["lexeme"] for n in src["surface_graph"]["nodes"]]
        if sp["lexemes"] != src_lex:
            fail(f"{sid}: lexemes mismatch {sp['lexemes']} != {src_lex}")
        used = []
        for field, prefix in (("carriers_A", "A"), ("appearances_B", "B"), ("operators_C", "C"), ("feedback_D", "D"), ("director_E", "E")):
            arr = sp[field]
            if field == "operators_C" and not arr:
                fail(f"{sid}: operators_C cannot be empty")
            for aid in arr:
                if aid not in assets or not aid.startswith(prefix):
                    fail(f"{sid}: invalid atom {aid} in {field}")
                used.append(aid)
        expected_max_p = max((assets[a]["phase"] for a in used), key=lambda p: PHASE_RANK[p])
        if sp["target_phase"] != expected_max_p:
            fail(f"{sid}: target_phase {sp['target_phase']} != computed max {expected_max_p}")
        if not sp["counterfactual_behavior"].strip():
            fail(f"{sid}: empty counterfactual_behavior")

    print("CORPUS_OK: 47/47 spells from corpus_v1.json mapped with valid atoms, exact phase alignment, and counterfactuals")

    # 4. Validate 21 admitted DAGs
    dag_stems = sorted(p.stem for p in (REPO / "game/data/magic_v0_5/admitted_dags").glob("*.json"))
    dag_map = {d["dag_id"]: d for d in cov.get("admitted_dags", [])}
    if sorted(dag_map.keys()) != dag_stems or len(dag_stems) != 21:
        fail(f"Admitted DAG mismatch: {sorted(dag_map.keys())} != {dag_stems}")

    for stem in dag_stems:
        d = dag_map[stem]
        used = []
        for field, prefix in (("carriers_A", "A"), ("appearances_B", "B"), ("operators_C", "C"), ("feedback_D", "D"), ("director_E", "E")):
            for aid in d[field]:
                if aid not in assets or not aid.startswith(prefix):
                    fail(f"DAG {stem}: invalid atom {aid} in {field}")
                used.append(aid)
        expected_max_p = max((assets[a]["phase"] for a in used), key=lambda p: PHASE_RANK[p])
        if d["target_phase"] != expected_max_p:
            fail(f"DAG {stem}: target_phase {d['target_phase']} != {expected_max_p}")

    # Validate unseen cases U01-U06 and N30-N32
    unseen = cov.get("unseen_emergent_cases", [])
    if len(unseen) != 6:
        fail(f"Expected 6 unseen cases, got {len(unseen)}")
    for u in unseen:
        if any(a not in assets for a in u["atoms_used"]):
            fail(f"Unseen case {u['case_id']} references invalid atom")
    if len(cov.get("out_of_scope_boundaries", [])) != 3:
        fail("Expected 3 out_of_scope_boundaries (N30-N32)")

    print("ADMITTED_DAGS_OK: 21/21 magic_dag_v0_5 JSONs mapped")

    # 5. Cross-check Markdown 1:1 presence against CSV & JSON
    bp_text = bp_path.read_text(encoding="utf-8")
    mx_text = mx_path.read_text(encoding="utf-8")

    for aid, row in assets.items():
        token = f"| `{aid}` | `{row['phase']}` | `{row['batch']}` | **{row['name']}** |"
        if token not in bp_text:
            fail(f"atomic_presentation_blueprint.md missing or drifted row for {aid}: {token}")

    for lid in expected_lex_ids:
        if f"| `{lid}` |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing lexeme {lid}")
    for sp in corp_spells:
        if f"| `{sp['spell_id']}` | **{sp['title']}** |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing spell {sp['spell_id']}")
    for d in cov["admitted_dags"]:
        if f"| `{d['dag_id']}` |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing DAG {d['dag_id']}")

    print("MARKDOWN_SYNC_OK: blueprint & coverage matrix tables match CSV/JSON 1:1")


if __name__ == "__main__":
    main()
