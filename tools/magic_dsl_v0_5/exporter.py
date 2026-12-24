"""Stable JSON wire format for consuming an admitted cast with Godot JSON.parse."""

import json
from pathlib import Path

from . import flow, material_process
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
        "mechanisms": sorted(rule.mechanisms),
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


def _cast_profile(cast, nodes, contracts):
    by_id = {row["id"]: row for row in contracts}
    mechanisms = {m for rule in cast.rules for m in rule.mechanisms}
    charge_contract = None
    has_sustained_active = False
    for node in nodes:
        if any(op.get("ability") == "solidify" for op in node.get("enter", [])):
            has_sustained_active = True
        for op in node.get("active", []):
            ability = op.get("ability")
            if ability in flow.OPERATIONS or "motion" in op or op.get("selection") == "mixture":
                has_sustained_active = True
            if ability == "charge":
                charge_contract = by_id[node["contract"]]
            elif ability in ("accelerate", "freeze", "bear_load", "warm", "attenuate", "illuminate", "notify"):
                has_sustained_active = True
    max_s = max(float(row["max_s"]) for row in contracts)
    if charge_contract is not None:
        reserve = charge_contract["reserve"]
        sustain_mode = "charge_release"
        min_commit_s = float(reserve["full_charge_s"]) * float(reserve["min_release_ratio"])
        max_channel_s = float(charge_contract["max_s"])
        tier = 2
    elif has_sustained_active:
        sustain_mode = "sustained_channel"
        min_commit_s = 0.25
        max_channel_s = max_s
        tier = 3 if ("compression_collapse" in mechanisms or cast.admission_recipe["scale"] == "large") else 2
    else:
        sustain_mode = "instant"
        min_commit_s = 0.25
        max_channel_s = max_s
        tier = 2
    return {
        "sustain_mode": sustain_mode,
        "min_commit_s": min_commit_s,
        "max_channel_s": getattr(cast._admitted, "horizon", max_channel_s),
        "tier": tier,
    }


def export_dag(cast, dag_id=None):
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
            if target.type in flow.PORTS:
                inputs[port].update(medium=target.signature, right=target.right, lot=target.lot)
            edges.append({"kind": "port_binding", "type": target.type.value,
                          "from": _binding(source, target, rules),
                          "to": {"rule": rule.key, "node": rule.entry, "port": port}})
        output_types = dict(rule.output_types)
        for port, origin in rule.outputs:
            filtered = origin == rule.selector.input
            outputs[port] = {"type": output_types[port], "from_input": origin,
                             "value": "filtered" if filtered else "input"}
        ports[rule.key] = {"entry": rule.entry, "processes": list(rule.processes),
                           "completion": {"node": rule.completion[0], "event": rule.completion[1]},
                           "inputs": inputs, "outputs": outputs}
        for obligation in rule.reserves:
            reserve.append({"rule": rule.key, "port": obligation.port, "pin": _handle(obligation.address),
                            "minimum": obligation.minimum, "spend": obligation.spend})
    contracts = sorted(recipe["Contracts"], key=lambda row: row["id"])
    return {
        **({"cadence": processes["cadence"]} if "cadence" in processes else {}),
        "format": FORMAT,
        "version": "0.5",
        "id": dag_id or "_".join(rule.key for rule in cast.rules),
        "recipe_version": recipe["version"],
        "scale": recipe["scale"],
        "actor": cast.actor,
        "entry": sorted(processes["entry"]),
        "nodes": nodes,
        "edges": sorted(edges, key=_compact_json),
        "port_types": [kind.value for kind in PortType] + ([flow.FLOW.value] if recipe["version"] in (flow.EDITION, flow.ORGANIZED, material_process.EDITION) else [])
                      + ([flow.MATERIAL.value] if any(rule.selected.type == flow.MATERIAL for rule in cast.rules) else []),
        "ports": ports,
        "scope": scopes,
        "concepts": sorted(recipe["Concepts"], key=lambda row: row["id"]),
        "subjects": sorted(recipe["Subjects"], key=lambda row: row["id"]),
        "relations": sorted(recipe["Relations"], key=lambda row: row["id"]),
        "contracts": contracts,
        "expression": recipe["Expression"],
        "cast_profile": _cast_profile(cast, nodes, contracts),
        "budget": {
            **cast.budgets,
            "tariff_version": cast.quote["tariff_version"],
            "upfront_mana": cast.quote["upfront_mana"],
            "rates": cast.quote["rates"],
            "minimum_mana": cast.minimum_start_mana,
            "minimum_start_mana": cast.minimum_start_mana,
            "reserve_obligations": reserve,
            "external_reserve": reserve,
        },
    }


def _compact_json(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)


def dag_bytes(cast, dag_id=None):
    return (json.dumps(export_dag(cast, dag_id=dag_id), ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False)
            + "\n").encode("utf-8")


def fixture_casts():
    actor = "adventurer"
    rock = WorldAddress("world", "courtyard_granite", 3)
    ice = WorldAddress("world", "courtyard_ice_block", 1)
    wood = WorldAddress("world", "courtyard_fence", 1)
    aim = WorldAddress("world", "courtyard_aim", 1, "position")
    relay = WorldAddress("relation", "courtyard_suspension", 5, "members")
    held_ice = WorldAddress("body_set", "held_ice", 1, "members")
    locus = Locus((0, 0, 0))
    world = WorldSnapshot(
        [Body(rock.key, rock.generation, "rock", Locus((1, 0, 0)), controller=actor),
         Body(ice.key, ice.generation, "ice", Locus((1, 0, 1)), controller=actor),
         Body(wood.key, wood.generation, "wood", Locus((0, 0, 1)), controller=actor),
         Body(aim.key, aim.generation, "metal", Locus((0, 0, 8)))],
        {("relation", relay.key): LiveHandle(PortType.RELATION, 5, actor, (rock,), signature="mechanical"),
         ("body_set", held_ice.key): LiveHandle(PortType.BODY_SET, 1, actor, (ice,))},
        {"rubble": Knot(locus), "retained_stone": Knot(relay), "aim": Knot(aim), "held_ice": Knot(held_ice)},
    )
    library = ClauseLibrary()
    for name in ("acquire_rock", "sustain_hover", "project_body"):
        library.register(LearnedClause.load(DATA / f"{name}.json"))
    clauses_dir = DATA / "clauses"
    if clauses_dir.exists():
        for path in sorted(clauses_dir.glob("*.json")):
            library.register(LearnedClause.load(path))
    linker = ClauseLinker(library)

    def cast(*uses):
        return linker.compose(uses, world=world, actor=actor, mana_budget=300)

    def hold(source):
        return ClauseUse("hold", "sustain_hover", {"bodies": source})

    def throw(source, key="throw", modifiers=None):
        return ClauseUse(key, "project_body", {"bodies": source, "aim": WorldAddress("knot", "aim")},
                         modifiers or {"tracking": "follow"})

    get = ClauseUse("get", "acquire_rock", {"anchor": WorldAddress("knot", "rubble")})
    cases = {
        "acquire_rock": cast(get),
        "sustain_hover": cast(hold(rock)),
        "project_body": cast(throw(rock)),
        "core_chain_follow": cast(get, hold(OutputRef("get", "bodies")), throw(OutputRef("hold", "bodies"))),
        "live_handle_relay": cast(hold(WorldAddress("knot", "retained_stone")), throw(OutputRef("hold", "bodies"))),
    }
    if (clauses_dir / "arc_pressure_front.json").exists():
        front = ClauseUse("front", "arc_pressure_front", {"origin": locus, "aim": WorldAddress("knot", "aim")})
        get_ice = ClauseUse("get_ice", "acquire_ice", {"anchor": WorldAddress("knot", "rubble")})
        get_wood = ClauseUse("get_wood", "acquire_wood", {"anchor": WorldAddress("knot", "rubble")})
        cases.update({
            "arc_pressure_front": cast(front),
            "gale_pry_barricade": cast(ClauseUse("gale", "gale_pry_barricade",
                                                 {"origin": locus, "aim": WorldAddress("knot", "aim")})),
            "radial_pressure_wave": cast(ClauseUse("wave", "radial_pressure_wave",
                                                   {"origin": locus, "aim": WorldAddress("knot", "aim")})),
            "guided_rock_volley": cast(get, hold(OutputRef("get", "bodies")),
                                       ClauseUse("throw", "project_body",
                                                 {"bodies": OutputRef("hold", "bodies"),
                                                  "aim": WorldAddress("knot", "aim")},
                                                 {"tracking": "follow", "target_media": "rock"})),
            "guided_ice_volley": cast(get_ice, hold(OutputRef("get_ice", "bodies")),
                                      throw(OutputRef("hold", "bodies"))),
            "guided_wood_volley": cast(get_wood, hold(OutputRef("get_wood", "bodies")),
                                       throw(OutputRef("hold", "bodies"))),
            "freeze_water_surface": cast(ClauseUse("freeze", "freeze_water_surface", {"anchor": locus})),
            "pure_gravity_gather": cast(ClauseUse("pull", "pure_gravity_gather", {"anchor": locus})),
            "gravity_horizon_ritual": cast(ClauseUse("well", "gravity_horizon_ritual", {"anchor": locus})),
            "molten_reactor_sun": cast(ClauseUse("reactor", "molten_reactor_sun", {"anchor": locus})),
            "zero_g_lift": cast(ClauseUse("lift", "zero_g_lift", {"anchor": locus})),
            "heavy_g_crush": cast(ClauseUse("crush", "heavy_g_crush", {"anchor": locus})),
            "ward_load_barrier": cast(ClauseUse("ward", "ward_load_barrier", {"anchor": locus})),
            "thermal_warm_pulse": cast(ClauseUse("warm", "thermal_warm_pulse", {"anchor": locus})),
            "arc_heat_front": cast(front, ClauseUse("heat", "thermal_warm_pulse",
                                                     {"anchor": OutputRef("front", "impact_point")})),
            "arc_frost_front": cast(front, ClauseUse("frost", "freeze_water_surface",
                                                      {"anchor": OutputRef("front", "impact_point")})),
            "gather_ice_sustain": cast(ClauseUse("gather_ice", "gather_ice_sustain",
                                                 {"anchor": locus,
                                                  "aim": WorldAddress("knot", "aim")})),
            "project_ice_volley": cast(ClauseUse("throw", "project_ice_body",
                                                 {"bodies": WorldAddress("knot", "held_ice"),
                                                  "aim": WorldAddress("knot", "aim")})),
            "raise_ice_barrier": cast(ClauseUse("solidify_ice", "raise_ice_barrier",
                                                {"anchor": locus})),
            "raise_ice_pillar": cast(ClauseUse("solidify_pillar", "raise_ice_pillar",
                                               {"anchor": locus})),
            "condense_ice_lance": cast(ClauseUse("condense", "condense_ice_lance",
                                                 {"anchor": locus}),
                                       ClauseUse("throw", "project_ice_body",
                                                 {"bodies": OutputRef("condense", "bodies"),
                                                  "aim": WorldAddress("knot", "aim")})),
        })
    def counter(guard, media=None):
        modifiers = {"tracking": "follow", "scale": "medium"}
        if media is not None:
            modifiers["target_media"] = media
        return cast(ClauseUse("guard", guard, {"anchor": locus}),
                    ClauseUse("throw", "project_body", {"bodies": OutputRef("guard", "shards"),
                                                       "aim": WorldAddress("knot", "aim")}, modifiers))

    cases.update({
        "guard_ice_counter_volley": counter("guard_ice_barrier_shards"),
        "guard_rock_counter_volley": counter("guard_rock_barrier_shards", "rock"),
        "condense_lance_split_volley": cast(
            ClauseUse("condense", "condense_ice_lance", {"anchor": locus}),
            ClauseUse("detach", "detach_solid_shards", {"bodies": OutputRef("condense", "bodies")}),
            throw(OutputRef("detach", "shards"), modifiers={"tracking": "follow", "scale": "medium"})),
    })
    return cases


def _flow_snapshot(settings, outlet, medium="water", examples=()):
    """One motion domain, one lot. An outlet names a world pin, never a position supplied by a recipe."""
    actor = settings["actor"]
    rows = dict(settings["handles"])
    sites = {"aim": settings["aim"], **settings.get("loci", {}), **settings.get("thermal_sites", {})}
    if outlet is None and "receiver" in settings:
        sites["receiver"] = settings["receiver"]
    if outlet == "weather":
        weather = settings["weather"]
        sites["collection"] = weather["collection"]
        rows["source"] = weather["source"]
        rows["water"] = dict(rows["water"], lot=rows["source"]["lot"])
    elif outlet is not None:
        grant = settings["creation"]
        sites["outlet"] = grant["outlets"][outlet]
        rows["source"] = grant["source"]
        rows["water"] = dict(rows["water"], lot=rows["source"]["lot"])
    if medium != "water":
        if not outlet or outlet == "weather":
            raise ValueError("the studio has no reservoir or incident flux for this medium")
        rows = {port: dict(row, medium=medium, lot=medium + "/0") for port, row in rows.items()}
    pins = {port: WorldAddress("world", site["id"], site["generation"], "position")
            for port, site in sites.items()}
    bodies = [Body(pin.key, pin.generation, "site", Locus((0, 0, 0)), movable=False) for pin in pins.values()]
    # Example members check offline eligibility. Regional acquisitions
    # export a locus and predicate, never these member identities.
    bodies.extend(Body(row["key"], 1, row["medium"], Locus((0, 0, 0)), row.get("tags", []))
                  for row in examples)
    handles = {}
    for port, row in rows.items():
        pins[port] = WorldAddress("flow", row["id"], row["generation"])
        handles["flow", row["id"]] = LiveHandle(flow.FLOW, row["generation"], actor,
            signature=row["medium"], lot=row["lot"], right=row["right"],
            outlets=(pins["outlet"],) if row["right"] == "create" else ())
    domain = pins["water"]
    pins["matter"] = WorldAddress(domain.kind, domain.key, domain.generation, "material")
    return WorldSnapshot(bodies, handles), pins


def _regional_parameters(spec, parts):
    # A region is plain data, with no ability to choose a clause or endpoint.
    if type(spec) is not dict or spec.keys() != {"regions", "uses"}:
        raise ValueError("expected regions and uses")
    regions, uses = spec["regions"], spec["uses"]
    if type(regions) is not dict or type(uses) is not dict or not uses.keys() <= parts.keys():
        raise ValueError("bind regional inputs to existing occurrences")
    result = {}
    for key, params in uses.items():
        if type(params) is not dict or not params or "geometry" in params:
            raise ValueError("use a region reference and declared physical values")
        values = dict(params)
        if "region" in values:
            name = values.pop("region")
            if type(name) is not str or not name or name not in regions or type(regions[name]) is not dict:
                raise ValueError("unknown region")
            geo = dict(regions[name])
            if "radius_m" in values:
                geo["radius_m"] = values.pop("radius_m")
            values["geometry"] = geo
        result[key] = values
    return result


def flow_casts(programs=None, *, outlet=None, processes=None, aims=None, sources=None, inputs=None, organize=None):
    """Bind manual studies to a live-world snapshot using the regular linker."""
    settings = flow.read(flow.DATA / "assemblies.json")
    mechanical_samples = flow.read(DATA / "motion" / "assemblies.json")["examples"]
    actor = settings["actor"]
    library = ClauseLibrary()
    for path in sorted((flow.DATA / "clauses").glob("*.json")):
        library.register(LearnedClause.load(path))
    for clause in flow.read(DATA / "motion" / "clauses.json"):
        library.register(LearnedClause.from_dict(clause))
    linker = ClauseLinker(library)
    result = {}
    fixtures = programs is None
    studies = dict(settings["programs"]) if fixtures else programs
    if fixtures:
        organize = settings.get("organize", {})
        aims = settings.get("aims", {})
        inputs = {name: {"regions": settings["regions"], "uses": uses}
                  for name, uses in settings.get("parameters", {}).items()}
        processes = {}
        for name, item in flow.read(flow.DATA / "sequences.json").items():
            if name in studies:
                raise ValueError("duplicate assembly name")
            studies[name] = item["uses"]
            settings["bindings"][name] = item.get("outlet")
            processes[name] = item["processes"]
    elif processes is not None and (not isinstance(processes, dict)
                                    or processes.keys() != studies.keys()
                                    or any(not isinstance(v, dict) for v in processes.values())):
        raise ValueError("expected a process map for each study")
    if organize and not organize.keys() <= studies.keys():
        raise ValueError("unknown study in organize")
    if inputs and not inputs.keys() <= studies.keys():
        raise ValueError("unknown study in regional inputs")
    if aims and not aims.keys() <= studies.keys():
        raise ValueError("unknown study in aim bindings")
    if sources and (fixtures or outlet or not sources.keys() <= studies.keys()):
        raise ValueError("expected one supply binding per study")
    for name, parts in studies.items():
        sites = dict((aims or {}).get(name, {}))
        if not sites.keys() <= parts.keys():
            raise ValueError("unknown occurrence in aim bindings")
        selected = settings["bindings"].get(name) if fixtures else (sources or {}).get(name, outlet)
        values = _regional_parameters(inputs[name], parts) if inputs and name in inputs else {}
        uses_by_name = {}
        for key, value in parts.items():
            value, marked, site = value.partition("@")
            if marked:
                if key in sites or not site:
                    raise ValueError("give each occurrence one spatial reference")
                sites[key] = site
            clause, _, slots = value.partition(":")
            modifiers = {}
            for item in slots.split(",") if slots else ():
                slot, sep, choice = item.partition("=")
                if not sep or not slot or not choice or slot in modifiers:
                    raise ValueError("expected distinct slot=choice modifiers")
                modifiers[slot] = choice
            if key in values:
                if "intervention" in modifiers:
                    raise ValueError("duplicate regional inputs")
                modifiers["intervention"] = values[key]
            uses_by_name[key] = (clause, modifiers)
        media = set()
        examples = ()
        for clause, _ in uses_by_name.values():
            data = library[clause].data
            if data["scope"]["selector"]["acquire"]:
                examples = mechanical_samples
            else:
                media.update(data["scope"]["selector"]["media"])
        if len(media) > 1:
            raise ValueError("one material domain per study")
        world, pins = _flow_snapshot(settings, selected, next(iter(media), "water"), examples)
        uses = []
        for key, (clause, modifiers) in uses_by_name.items():
            ports = library[clause].data["execution_boundary"]["inputs"]
            if "collection" in ports and "collection" not in pins:
                raise ValueError("bind an existing stream with --weather")
            if "outlet" in ports and "outlet" not in pins:
                raise ValueError("bind a creation outlet explicitly with --outlet")
            bindings = {k: pins[k] for k in ports}
            if key in sites:
                # A second spatial reference is a live position, never a
                # substitute for an intake, grant, material or heat port.
                site = sites[key]
                if (site not in {"aim", *settings.get("loci", {})}
                        or ports.get("aim", {}).get("type") != "Locus"):
                    raise ValueError("invalid spatial reference")
                bindings["aim"] = pins[site]
            uses.append(ClauseUse(key, clause, bindings, modifiers))
        result[name] = linker.compose(uses, world=world, actor=actor, mana_budget=300,
                                      processes=(processes or {}).get(name), organize=(organize or {}).get(name))
    return result


def motion_casts(programs=None, *, outlet=None):
    """Motion examples use the same bindings, tariff and linker as flow."""
    if programs is not None:
        return flow_casts(programs, outlet=outlet)
    data = flow.read(DATA / "motion" / "assemblies.json")
    return flow_casts(data["programs"], sources=data.get("bindings"))


def main():
    import argparse
    import sys

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare checked-in fixtures")
    parser.add_argument("--flow", action="store_true", help="export the scoped fluid studies")
    parser.add_argument("--motion", action="store_true", help="export independent mechanical contributions")
    sources = parser.add_mutually_exclusive_group()
    sources.add_argument("--weather", action="store_true", help="bind to falling material already in the world")
    sources.add_argument("--outlet", choices=sorted(flow.read(flow.DATA / "assemblies.json")["creation"]["outlets"]),
                        help="bind a study to an authorized creation outlet and its material domain")
    parser.add_argument("--study", nargs="+", metavar="RULE=CLAUSE[:SLOT=CHOICE,...]",
                        help="with --flow, link a fresh study to the lab endpoints and emit only its DAG to stdout")
    parser.add_argument("--processes", type=Path, help="bounded process contracts by occurrence for --flow --study")
    parser.add_argument("--aim", action="append", default=[], metavar="RULE=SITE",
                        help="bind a clause's aim to an independent laboratory position")
    parser.add_argument("--inputs", type=Path, help="shared regions and bounded inputs by occurrence")
    parser.add_argument("--organize", type=Path, help="bounded organization for --flow --study")
    args = parser.parse_args()
    if args.organize and not (args.study and args.flow):
        parser.error("--organize requires --flow --study")
    if args.inputs and not (args.flow and args.study):
        parser.error("--inputs requires --flow --study")
    if args.motion and (args.flow or args.weather or args.processes or args.aim):
        parser.error("--motion uses RULE=CLAUSE[@LOCUS]")
    if args.processes and not args.study:
        parser.error("--processes requires a study")
    if args.aim and not args.study:
        parser.error("--aim requires a study")
    if (args.outlet or args.weather) and not args.study:
        parser.error("selecting a flow source requires --flow or --motion with --study")
    if args.study:
        if not (args.flow or args.motion) or args.check:
            parser.error("--study requires --flow or --motion and cannot update or check fixtures")
        parts = {}
        for text in args.study:
            key, _, clause = text.partition("=")
            if not key or not clause or key in parts:
                parser.error("give each studied clause a distinct rule key as RULE=CLAUSE")
            parts[key] = clause
        if args.motion:
            try:
                study = motion_casts({"study": parts}, outlet=args.outlet)["study"]
            except (ValueError, KeyError, OSError) as exc:
                parser.error(str(exc))
            sys.stdout.buffer.write(dag_bytes(study, dag_id="study"))
            return
        aims = {}
        for text in args.aim:
            key, _, site = text.partition("=")
            if not key or not site or key in aims:
                parser.error("give each aim a distinct occurrence as RULE=SITE")
            aims[key] = site
        try:
            study = flow_casts({"study": parts}, outlet="weather" if args.weather else args.outlet,
                               aims={"study": aims},
                               organize={"study": flow.read(args.organize)} if args.organize else None,
                               inputs={"study": flow.read(args.inputs)} if args.inputs else None,
                               processes={"study": flow.read(args.processes)} if args.processes else None)["study"]
        except (ValueError, KeyError, OSError) as exc:
            parser.error(str(exc))
        sys.stdout.buffer.write(dag_bytes(study, dag_id="study"))
        return
    output = flow.DATA / "admitted" if args.flow else DATA / "admitted_dags"
    if args.motion:
        path = DATA / "motion" / "admitted.json"
        dags = {name: export_dag(cast, name) for name, cast in motion_casts().items()}
        payload = "{\n"+",\n".join("  "+json.dumps(k)+": "+_compact_json(v) for k,v in dags.items())+"\n}\n"
        if args.check:
            if path.read_text("utf-8") != payload:
                parser.exit(1, "outdated motion export\n")
        else:
            path.write_text(payload, "utf-8")
        print(f"{len(dags)} motion DAGs {'verified' if args.check else 'exported'}")
        return
    if not args.check:
        output.mkdir(exist_ok=True)
    cases = flow_casts() if args.flow else fixture_casts()
    for name, cast in cases.items():
        path = output / f"{name}.json"
        payload = dag_bytes(cast, dag_id=name)
        if args.check:
            if not path.exists() or path.read_bytes() != payload:
                parser.exit(1, f"outdated DAG fixture {path}\n")
        else:
            path.write_bytes(payload)
    print(f"{len(cases)} DAG fixtures {'verified' if args.check else 'exported'}")


if __name__ == "__main__":
    main()
