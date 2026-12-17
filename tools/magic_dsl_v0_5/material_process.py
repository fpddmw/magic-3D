"""Finite control over already learned operations. No changes to clause identity.

The assembly syntax refers to occurrences. It is erased into ordinary DAG
dependencies and node contracts before the complete graph is admitted.
"""
from copy import deepcopy
from itertools import combinations
from math import isfinite
from pathlib import Path

from tools.magic_dsl_v0_3.admission import check
from tools.magic_dsl_v0_3.schema import REG, read

SPEC = read(Path(__file__).resolve().parents[2] / "game/data/magic_v0_5/flow/process_contract.json")
EDITION = SPEC["edition"]


def duration(x, limit, low=0):
    return type(x) in (int, float) and low < x <= limit and isfinite(x)


def arrange(recipe, plans, instructions):
    path = "Processes"
    check(type(instructions) is dict and instructions.keys() == plans.keys(),
          path, "every clause needs exactly one bounded process")
    nodes = {node["id"]: node for node in recipe[path]["nodes"]}
    contracts = {c["id"]: c for c in recipe["Contracts"]}
    sites = set()
    recipe["version"] = EDITION
    for key, plan in plans.items():
        target = plan.selected
        check(target.address and target.address.kind == "flow", path, "a live material domain is required")
        sites.add((target.address.key, target.address.generation, target.lot, target.signature))
        check(len(plan.processes) == 1 and not plan.outputs and type(instructions[key]) is dict,
              path, "require a single admitted contribution")
        spec = deepcopy(instructions[key])
        node = nodes[plan.entry]
        contract = contracts[node["contract"]]
        lifetime = spec.pop("duration_s", None)
        check(duration(lifetime, contract["max_s"]), key, "duration exceeds learned lifetime")
        contract["max_s"] = lifetime
        mass = spec.pop("mass_kg", contract["mass_kg"])
        check(duration(mass, contract["mass_kg"]), key, "mass exceeds learned limit")
        contract["mass_kg"] = mass
        after = spec.pop("after", {})
        check(type(after) is dict and after.keys() <= plans.keys(), key, "unknown predecessor")
        if after:
            recipe[path]["entry"].remove(plan.entry)
        if "until" in spec:
            node["on"].append({"event": "ready", "when": "always", "to": []})
        for ref in ("selected_by", "frame_from"):
            if ref in spec:
                check(type(spec[ref]) is str and spec[ref] in plans, key, "unbound process reference")
                spec[ref] = plans[spec[ref]].entry
        contract["process"] = spec
    check(len(sites) == 1, path, "processes cannot silently bind a second lot")
    for key, spec in instructions.items():
        for parent, event in spec.get("after", {}).items():
            routes = nodes[plans[parent].entry]["on"]
            edge = next((e for e in routes if e["event"] == event), None)
            check(edge is not None, key, "parent cannot emit this completion")
            edge["to"].append(plans[key].entry)


def _fact(fact, allowed, path):
    check(type(fact) is dict and type(fact.get("fact")) is str, path, "expected a typed observation")
    key = fact["fact"]
    cap = SPEC["measures"].get(key)
    if cap is not None:
        check(duration(fact.get("at"), cap), path, "invalid threshold")
        allowed = allowed | {"at"}
    else:
        check(key in SPEC["signals"], path, "unsupported world fact")
    check(fact.keys() == (allowed | {"fact"}), path, "unexpected observation fields")


def audit(nodes, entries, contracts, subjects, supplies, path, totals):
    parents = {key: set() for key in nodes}
    for key, node in nodes.items():
        c = contracts[node["contract"]]
        p, limit = c["process"], c["max_s"]
        check(type(p) is dict and p.keys() <= set(SPEC["fields"]) and len(node["active"]) == 1,
              key, "unknown or ambiguous process")
        op = node["active"][0]
        ability = op["ability"]
        supply = ability in supplies
        spatial = subjects[op["target"]]["spatial"]
        for name in ("delay_s", "rise_s", "fade_s", "on_s", "period_s"):
            check(name not in p or duration(p[name], limit), key, "invalid envelope")
        check(duration(p.get("gain", 1), 1) and p.get("delay_s", 0) < limit and
              ("period_s" in p) == ("on_s" in p) and
              ("period_s" not in p or (SPEC["min_interval_s"] <= p["period_s"] and
               p["on_s"] <= p["period_s"] and limit <= p["period_s"] * SPEC["max_events"])),
              key, "unbounded pulse train or effort")
        if "until" in p:
            _fact(p["until"], set(), key)
        if "when" in p:
            w = p["when"]
            check(type(w) is dict and w.get("mode") in ("first", "each", "while"), key, "unknown listening mode")
            extra = {"mode"}
            if w["mode"] != "while":
                check(duration(w.get("hold_s"), limit), key, "invalid hold")
                extra.add("hold_s")
            if w["mode"] == "each":
                check(type(w.get("times")) is int and 1 <= w["times"] <= SPEC["max_events"] and
                      duration(w.get("gap_s"), limit) and w["gap_s"] >= SPEC["min_interval_s"],
                      key, "event limit or interval missing")
                extra.update(("times", "gap_s"))
            _fact(w, extra, key)
        for name in ("until", "when"):
            fact = p.get(name, {}).get("fact")
            check(fact not in ("received_kg", "exhausted") or supply, key, "requires a metered inlet")
        check("incident" not in p or (ability == "intercept_flux" and p["incident"] == "present"),
              key, "only in-flight material can be intercepted")
        use_set = "select" in p or "selected_by" in p
        check(not use_set or ("select" in p) != ("selected_by" in p), key, "multiple selectors")
        if "select" in p:
            check(p["select"] in SPEC["selection"] and (p["select"] == "delivered") == supply and
                  not (supply and (op.get("entry_phase") == "solid" or "front" in op)),
                  key, "incompatible selection")
        check(not use_set or (ability != "bias_growth" and op.get("selection") != "material" and
              (not supply or "select" in p)), key, "cannot replace existing membership")
        if "direction" in p:
            check(p["direction"] in SPEC["directions"] and ability == "bias_growth", key, "invalid local direction")
        frame = p.get("frame")
        check(("frame" not in p or frame in SPEC["frames"]) and
              ("frame_from" in p) == (frame in ("origin", "last", "velocity", "trace", "span")) and
              ("speed_m_s" in p) == (frame == "front") and
              ("frame" not in p or (frame is not None and not supply and "track" not in spatial["reference"])),
              key, "ambiguous reference")
        if frame == "front":
            check(duration(p["speed_m_s"], SPEC["max_speed_m_s"]) and spatial["geometry"]["shape"] == "sphere",
                  key, "a moving front needs a bounded speed and support radius")
        if frame in ("span", "trail", "trace"):
            check(spatial["geometry"]["shape"] == "path", key, "dynamic sweep requires a priced path")
        if frame == "impact":
            check(p.get("when", {}).get("fact") in ("contact", "separate", "enter", "exit", "fracture"),
                  key, "no local evidence")
        if "via" in p or "flux_w_m2" in p:
            via = p.get("via")
            check(ability == "exchange_heat" and via in SPEC["interfaces"], key, "unknown exchange interface")
            check(("flux_w_m2" not in p if via == "volume" else
                   duration(p.get("flux_w_m2"), SPEC["max_flux_w_m2"])), key, "interface requires a positive area limit")
            if via == "contact":
                when = p.get("when", {})
                check(frame == "impact" and when.get("mode") == "while" and when.get("fact") == "contact"
                      and spatial["geometry"]["shape"] == "sphere", key, "a continuous contact needs a live footprint")
        events = {"timeout", "release"} | ({"ready"} if "until" in p else set())
        check(type(node["on"]) is list and len(node["on"]) == len(events), key, "undeclared completion")
        for e in node["on"]:
            check(type(e) is dict and e.keys() == {"event", "when", "to"} and e["when"] == "always" and
                  type(e["event"]) is str and e["event"] in events and type(e["to"]) is list,
                  key, "invalid transition")
            events.remove(e["event"])
            for dest in e["to"]:
                check(type(dest) is str and dest in nodes and key not in parents[dest], key, "invalid successor")
                parents[dest].add(key)
    roots = {key for key in nodes if not parents[key]}
    check(set(entries) == roots and len(entries) == len(roots), path, "entry mismatch")
    remaining, ancestors, ends = set(nodes), {}, {}
    while remaining:
        ready = {k for k in remaining if not parents[k] & remaining}
        check(ready, path, "cyclic process", "UNBOUNDED_GRAPH")
        for key in ready:
            c = contracts[nodes[key]["contract"]]
            p = c["process"]
            ancestors[key] = parents[key].union(*(ancestors[k] for k in parents[key]))
            ends[key] = c["max_s"] + max((ends[k] for k in parents[key]), default=0)
            check(ends[key] <= REG["limits"]["duration_s"], key, "process horizon too long")
            if "selected_by" in p:
                src = p["selected_by"]
                check(type(src) is str and src in parents[key] and
                      "select" in contracts[nodes[src]["contract"]]["process"], key, "missing selection output")
            if "frame_from" in p:
                src = p["frame_from"]
                check(type(src) is str and src != key and
                      (src in nodes if p["frame"] == "span" else src in parents[key]),
                      key, "frame must be live or explicitly passed by a predecessor")
        remaining -= ready
    for key, node in nodes.items():
        spec = contracts[node["contract"]]["process"]
        if spec.get("frame") == "span":
            peer = spec["frame_from"]
            check(key not in ancestors[peer] and peer not in ancestors[key], key, "span requires two live peers")
    # Only an antichain can issue work in the same step. Upper-bound
    # branches sharing different events conservatively as simultaneous.
    caps = {"sustained_force_ceiling_n": "max_force_n", "acceleration_ceiling_m_s2": "max_accel_m_s2"}
    if "heat_w" in totals:
        caps["heat_w"] = "power_w"
    for k in caps:
        totals[k] = 0
    for count in range(1, len(nodes)+1):
        for subset in combinations(nodes, count):
            if any(ancestors[k].intersection(subset) for k in subset):
                continue
            check(count <= REG["limits"]["entry"], path, "too many concurrent contributors")
            for name, field in caps.items():
                peak = sum(nodes[k]["active"][0].get(field, 0) for k in subset)
                totals[name] = max(totals[name], peak)
    return max(ends.values())
