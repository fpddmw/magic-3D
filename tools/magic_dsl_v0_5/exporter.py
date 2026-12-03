"""Stable JSON wire format for consuming an admitted cast with Godot JSON.parse."""

import json
from pathlib import Path

from .linker import AdmittedCast, ClauseLinker, ClauseUse, OutputRef
from .schema import ClauseLibrary, LearnedClause, PortType
from .world import Body, Knot, LiveHandle, Locus, WorldAddress, WorldSnapshot

FORMAT = "magic_dag_v0_5"
DATA = Path(__file__).resolve().parents[2] / "game/data/magic_v0_5"


def _handle(address):
    # Godot's JSON parser represents numbers as floats. Keep ledger generations exact.
    return {"kind": "world_handle", "namespace": address.kind, "id": address.key,
            "generation": str(address.generation), "view": address.view}


def _binding(source, resolved, rules):
    if isinstance(source, OutputRef):
        upstream = rules[source.clause]
        return {"kind": "output", "rule": source.clause, "port": source.port,
                "node": upstream.completion[0], "event": upstream.completion[1]}
    if isinstance(source, Locus):
        return {"kind": "locus", "xyz_m": list(source.xyz)}
    if source.kind == "knot":
        pin = (_handle(resolved.address) if resolved.address is not None
               else {"kind": "locus", "xyz_m": list(resolved.position.xyz)})
        return {"kind": "knot", "name": source.key, "pin": pin}
    return _handle(source)


def _scope(rule):
    selector = rule.selector
    acquire = selector.radius_m is not None
    acts = []
    for act in rule.act:
        alias = None
        if act.external_alias is not None:
            alias = {"symbol": act.external_alias, "port": act.selector_input,
                     "endpoints": dict(act.alias_endpoints),
                     "form": "bind_existing", "end": "close_local_binding"}
        acts.append({"node": act.process, "phase": act.phase, "index": act.index,
                     "filter_input": act.selector_input, "aim_port": act.aim_input,
                     "aim_binding": act.aim_binding, "external_alias": alias})
    return {
        "filter": {"input": selector.input, "mode": "acquire" if acquire else "bound",
                   "target_type": rule.selected.type.value,
                   "radius_m": selector.radius_m,
                   "media": None if selector.media is None else sorted(selector.media),
                   "excluded_media": sorted(selector.excluded_media),
                   "tags_all": sorted(selector.tags_all),
                   "control": "claimable" if acquire else "checked_binding"},
        "act": acts,
        "collateral": {"mode": rule.collateral, "direct_targets": False},
    }


def export_dag(cast):
    """Serialize an admitted graph. Resolve live ports again at execution time."""
    if not isinstance(cast, AdmittedCast):
        raise TypeError("export_dag requires an AdmittedCast from ClauseLinker")
    recipe = cast.admission_recipe
    processes = recipe["Processes"]
    rules = {rule.key: rule for rule in cast.rules}
    nodes = []
    edges = []
    for process in sorted(processes["nodes"], key=lambda row: row["id"]):
        for route in process.pop("on"):
            # A null destination retains terminal events. Routes sharing the same
            # source/event/guard fire together, including every parallel successor.
            for dest in sorted(route["to"]) or [None]:
                handoff = sorted(h["handle"] for h in route.get("handoff", []) if h["to"] == dest)
                edges.append({"kind": "dependency", "from": process["id"], "to": dest,
                              "event": route["event"], "when": route["when"], "handoff": handoff})
        nodes.append(process)
    scopes = {}
    ports = {}
    reserve = []
    for rule in cast.rules:
        scopes[rule.key] = _scope(rule)
        targets = dict(rule.targets)
        inputs, outputs = {}, {}
        for port, source in rule.bindings:
            target = targets[port]
            inputs[port] = {"type": target.type.value}
            edges.append({"kind": "port_binding", "type": target.type.value,
                          "from": _binding(source, target, rules),
                          "to": {"rule": rule.key, "node": rule.entry, "port": port}})
        for port, origin in rule.outputs:
            filtered = origin == rule.selector.input
            target = rule.selected if filtered else targets[origin]
            outputs[port] = {"type": target.type.value, "from_input": origin,
                             "value": "filtered" if filtered else "input"}
        ports[rule.key] = {"entry": rule.entry, "processes": list(rule.processes),
                           "completion": {"node": rule.completion[0], "event": rule.completion[1]},
                           "inputs": inputs, "outputs": outputs}
        for obligation in rule.reserves:
            reserve.append({"rule": rule.key, "port": obligation.port, "pin": _handle(obligation.address),
                            "minimum": obligation.minimum, "spend": obligation.spend})
    return {
        "format": FORMAT,
        "recipe_version": recipe["version"],
        "scale": recipe["scale"],
        "actor": cast.actor,
        "entry": sorted(processes["entry"]),
        "nodes": nodes,
        "edges": sorted(edges, key=_compact_json),
        "port_types": [kind.value for kind in PortType],
        "ports": ports,
        "scope": scopes,
        "concepts": sorted(recipe["Concepts"], key=lambda row: row["id"]),
        "subjects": sorted(recipe["Subjects"], key=lambda row: row["id"]),
        "relations": sorted(recipe["Relations"], key=lambda row: row["id"]),
        "contracts": sorted(recipe["Contracts"], key=lambda row: row["id"]),
        "expression": recipe["Expression"],
        "budget": {**cast.budgets, "minimum_start_mana": cast.minimum_start_mana,
                   "external_reserve": reserve},
    }


def _compact_json(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)


def dag_bytes(cast):
    return (json.dumps(export_dag(cast), ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False)
            + "\n").encode("utf-8")


def fixture_casts():
    actor = "adventurer"
    rock = WorldAddress("world", "courtyard_granite", 3)
    aim = WorldAddress("world", "courtyard_aim", 1, "position")
    relay = WorldAddress("relation", "courtyard_suspension", 5, "members")
    locus = Locus((0, 0, 0))
    world = WorldSnapshot(
        [Body(rock.key, rock.generation, "rock", Locus((1, 0, 0)), controller=actor),
         Body(aim.key, aim.generation, "metal", Locus((0, 0, 8)))],
        {("relation", relay.key): LiveHandle(PortType.RELATION, 5, actor, (rock,), signature="mechanical")},
        {"rubble": Knot(locus), "retained_stone": Knot(relay), "aim": Knot(aim)},
    )
    library = ClauseLibrary()
    for name in ("acquire_rock", "sustain_hover", "project_body"):
        library.register(LearnedClause.load(DATA / f"{name}.json"))
    linker = ClauseLinker(library)

    def cast(*uses):
        return linker.compose(uses, world=world, actor=actor, mana_budget=100)

    def hold(source):
        return ClauseUse("hold", "sustain_hover", {"bodies": source})

    def throw(source):
        return ClauseUse("throw", "project_body", {"bodies": source, "aim": WorldAddress("knot", "aim")},
                         {"tracking": "follow"})

    get = ClauseUse("get", "acquire_rock", {"anchor": WorldAddress("knot", "rubble")})
    return {
        "acquire_rock": cast(get),
        "sustain_hover": cast(hold(rock)),
        "project_body": cast(throw(rock)),
        "core_chain_follow": cast(get, hold(OutputRef("get", "bodies")), throw(OutputRef("hold", "bodies"))),
        "live_handle_relay": cast(hold(WorldAddress("knot", "retained_stone")), throw(OutputRef("hold", "bodies"))),
    }


def main():
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare checked-in fixtures")
    args = parser.parse_args()
    output = DATA / "admitted_dags"
    if not args.check:
        output.mkdir(exist_ok=True)
    cases = fixture_casts()
    for name, cast in cases.items():
        path = output / f"{name}.json"
        payload = dag_bytes(cast)
        if args.check:
            if not path.exists() or path.read_bytes() != payload:
                parser.exit(1, f"outdated DAG fixture {path}\n")
        else:
            path.write_bytes(payload)
    print(f"{len(cases)} DAG fixtures {'verified' if args.check else 'exported'}")


if __name__ == "__main__":
    main()
