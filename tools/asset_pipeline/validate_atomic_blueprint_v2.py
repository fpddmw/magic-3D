#!/usr/bin/env python3
"""Deterministic L1+L2 validator for Magic 3D v2.0 atomic presentation blueprint, registry, coverage, and roadmap."""

import argparse
import csv
import json
import re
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
VALID_STATE_KINDS = {
    "SolidState",
    "RigidCustodyState",
    "ArticulatedCustodyState",
    "FlowState",
    "FrontState",
    "OpticalPerceptualState",
    "ThermalFlameState",
    "PhaseState",
    "SeamBindingState",
    "CompressionState",
    "StoredAccountState",
    "RelationState",
    "ConductionState",
    "PortalState",
    "ActorState",
    "ContactEvent",
    "SceneEnvironmentState",
}
VALID_DEPS = {
    "verified_in_a6cd63a",
    "readout_extension",
    "world_capability_gs1_solid",
    "world_capability_p2",
    "world_capability_p3",
}
VALID_STATUSES = {
    "candidate",
    "art_approved",
    "world_integrated",
    "production_ready",
    "deprecated",
}
CASTER_ACTION_CLIPS = {"E01", "E02", "E03", "E04", "E05", "E06", "E07", "E08", "E16"}
FORBIDDEN_PHASE_PERCENT_TOKENS = ("25%", "55%", "85%", "realized_sections")


def fail(msg: str) -> None:
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def parse_sub_atoms(raw: str, aid: str) -> dict[str, str]:
    raw = raw.strip()
    if raw == "-":
        return {}
    out: dict[str, str] = {}
    for part in raw.split(";"):
        part = part.strip()
        m = re.match(rf"^(atom\.{re.escape(aid)}\.[a-z]+):.*?\((P[123])\)$", part)
        if not m:
            fail(f"{aid}: malformed sub_atom entry {part!r}")
        out[m.group(1)] = m.group(2)
    return out


def check_l2_compatibility(
    label: str,
    assets: dict[str, dict[str, str]],
    subatom_phases: dict[str, str],
    ca: list[str],
    ba: list[str],
    cc: list[str],
    fd: list[str],
    de: list[str],
    used_subs: list[str],
    declared_phase: str,
) -> None:
    all_used = ca + ba + cc + fd + de
    for field, prefix, items in (
        ("carriers_A", "A", ca),
        ("appearances_B", "B", ba),
        ("operators_C", "C", cc),
        ("feedback_D", "D", fd),
        ("director_E", "E", de),
    ):
        if field == "operators_C" and not items:
            fail(f"{label}: operators_C cannot be empty")
        for aid in items:
            if aid not in assets or not aid.startswith(prefix):
                fail(f"{label}: invalid atom {aid!r} in {field}")

    for aid in cc + fd:
        row = assets[aid]
        compat = {x.strip() for x in row["compatible_packs"].split(";") if x.strip()}
        compat_a = {x for x in compat if x.startswith("A")}
        compat_b = {x for x in compat if x.startswith("B")}
        if compat_a and not (compat_a & set(ca)):
            fail(f"{label}: {aid} ({row['name']}) requires A in {sorted(compat_a)}, plan has {ca}")
        if compat_b and not (compat_b & set(ba)):
            fail(f"{label}: {aid} ({row['name']}) requires B in {sorted(compat_b)}, plan has {ba}")

    for sub_id in used_subs:
        if sub_id not in subatom_phases:
            fail(f"{label}: unknown sub_atom {sub_id!r}")
        base_aid = sub_id.split(".")[1]
        if base_aid not in all_used:
            fail(f"{label}: sub_atom {sub_id!r} listed without base atom {base_aid!r}")

    ranks = [PHASE_RANK[assets[a]["phase"]] for a in all_used]
    ranks.extend(PHASE_RANK[subatom_phases[s]] for s in used_subs)
    expected_rank = max(ranks)
    expected_phase = next(p for p, r in PHASE_RANK.items() if r == expected_rank)
    if declared_phase != expected_phase:
        fail(f"{label}: declared target_phase {declared_phase} != computed max {expected_phase}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--require-baseline-candidate",
        action="store_true",
        help="Enforce all 100 assets are still in initial 'candidate' status.",
    )
    args = parser.parse_args()

    reg_path = V2 / "registry_v2.csv"
    cov_path = V2 / "corpus_coverage_v2.json"
    bp_path = V2 / "atomic_presentation_blueprint.md"
    mx_path = V2 / "corpus_coverage_matrix.md"
    rm_path = V2 / "execution_roadmap.md"
    rn_path = V2 / "p0a_revision_notes.md"

    for p in (reg_path, cov_path, bp_path, mx_path, rm_path, rn_path):
        if not p.is_file():
            fail(f"Missing required artifact: {p}")

    # 1. Validate registry_v2.csv (100 units + typed contract columns + status machine)
    with open(reg_path, encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    if len(rows) != 100:
        fail(f"Expected 100 rows in registry_v2.csv, found {len(rows)}")

    assets: dict[str, dict[str, str]] = {}
    subatom_phases: dict[str, str] = {}

    for row in rows:
        aid = row["asset_id"].strip()
        if not aid or aid in assets:
            fail(f"Duplicate or empty asset_id: {aid!r}")
        if row["canonical_id"] != f"atom.{aid}":
            fail(f"{aid}: canonical_id {row['canonical_id']!r} != 'atom.{aid}'")
        if row["library"] not in VALID_LIBS or not aid.startswith(row["library"]):
            fail(f"{aid}: library mismatch {row['library']!r}")
        if row["phase"] not in VALID_PHASES:
            fail(f"{aid}: invalid phase {row['phase']!r}")
        if row["batch"] not in EXPECTED_BATCHES:
            fail(f"{aid}: invalid batch {row['batch']!r}")
        if row["world_dependency"] not in VALID_DEPS:
            fail(f"{aid}: invalid world_dependency {row['world_dependency']!r}")

        status = row["status"].strip()
        if status not in VALID_STATUSES:
            fail(f"{aid}: invalid status {status!r}")
        if args.require_baseline_candidate and status != "candidate":
            fail(f"{aid}: baseline status must be 'candidate', got {status!r}")
        if status in ("world_integrated", "production_ready") and row["world_dependency"].startswith("world_capability_"):
            fail(f"{aid}: cannot be {status!r} while world_dependency is still {row['world_dependency']!r}")
        if status in ("art_approved", "production_ready") and not row["signoff_ref"].strip():
            fail(f"{aid}: status {status!r} requires non-empty signoff_ref")

        domains = [d.strip() for d in row["spatial_domains"].split(";") if d.strip()]
        if not domains or not set(domains).issubset(VALID_DOMAINS):
            fail(f"{aid}: invalid spatial_domains {row['spatial_domains']!r}")

        state_kinds = [s.strip() for s in row["accepts_state_kind"].split(";") if s.strip()]
        if not state_kinds or not set(state_kinds).issubset(VALID_STATE_KINDS):
            fail(f"{aid}: invalid accepts_state_kind {row['accepts_state_kind']!r}")

        for col in (
            "name",
            "produces_visual_kind",
            "required_readouts",
            "optional_readouts",
            "conditional_readouts",
            "visual_lanes",
            "compatible_packs",
            "implementation",
            "acceptance_and_counterfactual",
            "legacy_ref",
        ):
            if not row[col].strip():
                fail(f"{aid}: empty required column {col}")

        parsed_subs = parse_sub_atoms(row["sub_atoms"], aid)
        subatom_phases.update(parsed_subs)
        assets[aid] = row

    lib_cnt = Counter(r["library"] for r in rows)
    phase_cnt = Counter(r["phase"] for r in rows)
    batch_cnt = Counter(r["batch"] for r in rows)

    if dict(lib_cnt) != {"A": 16, "B": 15, "C": 36, "D": 14, "E": 19}:
        fail(f"Library count mismatch: {dict(lib_cnt)}")
    if dict(phase_cnt) != {"P1": 45, "P2": 43, "P3": 12}:
        fail(f"Phase count mismatch: {dict(phase_cnt)}")
    if dict(batch_cnt) != EXPECTED_BATCHES:
        fail(f"Batch count mismatch: {dict(batch_cnt)}")

    print(
        "REGISTRY_OK: 100 atom.* investment units "
        f"(A={lib_cnt['A']}, B={lib_cnt['B']}, C={lib_cnt['C']}, D={lib_cnt['D']}, E={lib_cnt['E']} | "
        f"P1={phase_cnt['P1']}, P2={phase_cnt['P2']}, P3={phase_cnt['P3']})"
    )

    # 1b. Guard A & B: source-agnostic decoupling + anti-puzzle / anti-percentage continuity guards
    for aid, row in assets.items():
        req_ro = {x.strip() for x in row["required_readouts"].split(";") if x.strip()}
        lanes = {x.strip() for x in row["visual_lanes"].split(";") if x.strip()}
        if "cast_lifecycle" in req_ro and aid not in CASTER_ACTION_CLIPS:
            fail(f"{aid}: non-caster atom must NOT require cast_lifecycle in required_readouts (breaks aura/climate/terrain reuse)")
        if "solid_section_visibility" in lanes and aid != "C10":
            fail(f"{aid}: solid_section_visibility is strictly restricted to atom.C10 fracture handoff")
        row_blob = " ".join(row[col] for col in ("name", "visual_lanes", "implementation", "acceptance_and_counterfactual"))
        for tok in FORBIDDEN_PHASE_PERCENT_TOKENS:
            if tok in row_blob:
                fail(f"{aid}: contains forbidden stage/chunk-popping token {tok!r}")

    cov_raw = cov_path.read_text(encoding="utf-8")
    for tok in FORBIDDEN_PHASE_PERCENT_TOKENS:
        if tok in cov_raw:
            fail(f"corpus_coverage_v2.json contains forbidden stage/chunk-popping token {tok!r}")

    for aid in ("C01", "C02", "C03", "C13", "C15", "C20", "C21", "C22", "C33"):
        impl_text = assets[aid]["implementation"]
        if not any(kw in impl_text for kw in ("封顶", "守恒", "耗尽", "冰尽", "水尽")):
            fail(f"{aid}: phase/growth/mud/burn atom must declare explicit mass/fuel cap in implementation")

    b03_impl = assets["B03"]["implementation"] + " " + assets["B03"]["acceptance_and_counterfactual"]
    if not all(kw in b03_impl for kw in ("E13", "浅水", "镜面")) or "严禁写死 TIME" not in b03_impl:
        fail("B03: must enforce FlowState + E13 wind + shallow-water motion wave coupling and forbid hardcoded TIME scrolling")
    e13_impl = assets["E13"]["implementation"] + " " + assets["E13"]["visual_lanes"]
    if "water_wind_shear" not in e13_impl or "B03" not in e13_impl:
        fail("E13: must declare water_wind_shear and B03 coupling so wind drives both cloth/dust and water ripples")

    print("SOURCE_AGNOSTIC_AND_CONTINUITY_GUARDS_OK: 91 non-caster atoms decoupled from cast_lifecycle; mass caps + wind/motion water-wave coupling enforced")

    # 2. Validate 52 lexemes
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

    # 3. Validate 47 corpus spells (L1 + L2 compatibility + sub-atoms + counterfactual fidelity)
    corp_src = json.loads((REPO / "game/data/magic_v0_5/language/corpus_v1.json").read_text(encoding="utf-8"))
    corp_spells = cov.get("corpus_spells", [])
    if [s["spell_id"] for s in corp_spells] != [e["id"] for e in corp_src["entries"]]:
        fail("corpus_spells order/IDs do not match corpus_v1.json")

    for sp, src in zip(corp_spells, corp_src["entries"]):
        sid = sp["spell_id"]
        if sp["title"] != src["title"]:
            fail(f"{sid}: title mismatch")
        if sp["lexemes"] != [n["lexeme"] for n in src["surface_graph"]["nodes"]]:
            fail(f"{sid}: lexemes mismatch")
        if sp.get("coverage_tier") != "L2_contract_verified":
            fail(f"{sid}: coverage_tier must be L2_contract_verified, got {sp.get('coverage_tier')!r}")
        if sp.get("source_expected_outcome") != src["expected_outcome"]:
            fail(f"{sid}: source_expected_outcome drifted from corpus_v1.json")
        if sp.get("source_counterfactual_change") != src["counterfactual"]["change"]:
            fail(f"{sid}: source_counterfactual_change drifted from corpus_v1.json")
        if sp.get("source_counterfactual_outcome") != src["counterfactual"]["outcome"]:
            fail(f"{sid}: source_counterfactual_outcome drifted from corpus_v1.json")
        nv = sp.get("normal_visual_behavior", "").strip()
        cv = sp.get("counterfactual_visual_behavior", "").strip()
        if not nv or not cv or nv == cv:
            fail(f"{sid}: normal_visual_behavior and counterfactual_visual_behavior must be non-empty and distinct")

        check_l2_compatibility(
            sid,
            assets,
            subatom_phases,
            sp["carriers_A"],
            sp["appearances_B"],
            sp["operators_C"],
            sp["feedback_D"],
            sp["director_E"],
            sp.get("sub_atoms", []),
            sp["target_phase"],
        )

    print("CORPUS_L1_L2_OK: 47/47 spells pass L1+L2 compatibility, sub-atom phase checks, and verbatim counterfactual fidelity")

    # 4. Validate admitted DAGs (L2)
    expected_dags = cov["summary"]["total_admitted_dags"]
    dag_stems = sorted(p.stem for p in (REPO / "game/data/magic_v0_5/admitted_dags").glob("*.json"))
    dag_map = {d["dag_id"]: d for d in cov.get("admitted_dags", [])}
    if sorted(dag_map.keys()) != dag_stems or len(dag_stems) != expected_dags:
        fail("Admitted DAG mismatch")

    for stem in dag_stems:
        d = dag_map[stem]
        if d.get("coverage_tier") != "L2_contract_verified":
            fail(f"DAG {stem}: coverage_tier must be L2_contract_verified")
        check_l2_compatibility(
            f"DAG:{stem}",
            assets,
            subatom_phases,
            d["carriers_A"],
            d["appearances_B"],
            d["operators_C"],
            d["feedback_D"],
            d["director_E"],
            d.get("sub_atoms", []),
            d["target_phase"],
        )

    print(f"ADMITTED_DAGS_L2_OK: {len(dag_stems)}/{len(dag_stems)} magic_dag_v0_5 JSONs pass L2 compatibility")

    # 5. Validate 8 unseen cases (L2 + sub-atoms + ontological guard against FlowState using rigid C16/C34)
    unseen = cov.get("unseen_emergent_cases", [])
    if len(unseen) != 8:
        fail(f"Expected 8 unseen cases (U01-U08), got {len(unseen)}")
    for u in unseen:
        arr = u["atoms_used"]
        ca = [x for x in arr if x.startswith("A")]
        ba = [x for x in arr if x.startswith("B")]
        cc = [x for x in arr if x.startswith("C")]
        fd = [x for x in arr if x.startswith("D")]
        de = [x for x in arr if x.startswith("E")]
        check_l2_compatibility(
            f"UNSEEN:{u['case_id']}",
            assets,
            subatom_phases,
            ca,
            ba,
            cc,
            fd,
            de,
            u.get("sub_atoms", []),
            u["target_phase"],
        )
        if u["case_id"] == "U01" and ({"C16", "C34"} & set(arr)):
            fail("U01 mud case must not invoke rigid-only operators C16/C34")

    if len(cov.get("out_of_scope_boundaries", [])) != 3:
        fail("Expected 3 out_of_scope_boundaries (N30-N32)")

    print("UNSEEN_CASES_L2_OK: 8/8 unseen cases pass L2 compatibility (including sub-atoms) with 0 ontological violations")

    # 6. Markdown 1:1 full-column sync & execution_roadmap.md P1_CORPUS_SPELLS + P0a-P0d + P0-T01..T10 + AGENTS.md check
    bp_text = bp_path.read_text(encoding="utf-8")
    mx_text = mx_path.read_text(encoding="utf-8")
    rm_text = rm_path.read_text(encoding="utf-8")
    agents_path = REPO / "AGENTS.md"
    if not agents_path.is_file() or "docs/art_assets/v2/README.md" not in agents_path.read_text(encoding="utf-8"):
        fail("AGENTS.md missing authoritative docs/art_assets/v2/README.md entrypoint")

    for aid, row in assets.items():
        name_tok = f"**{row['name']}**" if row["sub_atoms"] == "-" else f"**{row['name']}**<br>子原子：`{row['sub_atoms']}`"
        io_tok = f"`{row['accepts_state_kind']}` → `{row['produces_visual_kind']}`"
        ro_tok = f"必:`{row['required_readouts']}`<br>选:`{row['optional_readouts']}`<br>条:`{row['conditional_readouts']}`"
        expected_line = (
            f"| `{aid}` (`{row['canonical_id']}`) | `{row['phase']}` / `{row['batch']}` | {name_tok} | "
            f"`{row['spatial_domains']}` | {io_tok} | {ro_tok} | `{row['visual_lanes']}` | `{row['compatible_packs']}` | "
            f"{row['implementation'].replace('|', chr(92) + '|')} | {row['acceptance_and_counterfactual'].replace('|', chr(92) + '|')} |"
        )
        if expected_line not in bp_text:
            fail(f"atomic_presentation_blueprint.md full-row mismatch for {aid}")

    for lid in expected_lex_ids:
        if f"| `{lid}` |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing lexeme {lid}")
    for sp in corp_spells:
        if f"| `{sp['spell_id']}` | **{sp['title']}** |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing spell {sp['spell_id']}")
    for d in cov["admitted_dags"]:
        if f"| `{d['dag_id']}` |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing DAG {d['dag_id']}")
    for u in unseen:
        if f"| `{u['case_id']}` |" not in mx_text:
            fail(f"corpus_coverage_matrix.md missing unseen case {u['case_id']}")

    m = re.search(r"P1_CORPUS_SPELLS:\s*\[([^\]]+)\]", rm_text)
    if not m:
        fail("execution_roadmap.md missing P1_CORPUS_SPELLS marker")
    rm_p1 = [x.strip() for x in m.group(1).split(",") if x.strip()]
    expected_p1 = [s["spell_id"] for s in corp_spells if s["target_phase"] == "P1"]
    if rm_p1 != expected_p1:
        fail(f"execution_roadmap.md P1_CORPUS_SPELLS {rm_p1} != computed {expected_p1}")

    for gate in ("P0a", "P0b", "P0c", "P0d", "GS1-WL") + tuple(f"P0-T{i:02d}" for i in range(1, 11)):
        if gate not in rm_text:
            fail(f"execution_roadmap.md missing required marker {gate}")

    print("MARKDOWN_AND_ROADMAP_SYNC_OK: blueprint (full-row 100/100), matrix, AGENTS.md, P1_CORPUS_SPELLS, P0a-P0d, and P0-T01..P0-T10 synchronized")


if __name__ == "__main__":
    main()
