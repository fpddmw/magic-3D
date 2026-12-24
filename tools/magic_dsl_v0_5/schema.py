"""Explicit altar proposals and their static compiler contract."""

from copy import deepcopy
from dataclasses import dataclass
from enum import Enum
from hashlib import sha256
from math import isfinite
import json
import re

from tools.magic_dsl_v0_3.admission import Diagnostic, check
from tools.magic_dsl_v0_3.schema import read

from . import flow, legacy


class PortType(str, Enum):
    LOCUS = "Locus"
    BODY_SET = "BodySet"
    FIELD = "FieldHandle"
    RELATION = "RelationHandle"
    RESERVE = "ReserveHandle"


def port_type(value):
    return flow.FlowPort(value) if value in flow.PORTS else PortType(value)


def require(condition, path, message, code="INVALID_CLAUSE"):
    check(condition, path, message, code)


def identifier(value, path):
    require(isinstance(value, str) and re.fullmatch(r"[a-z][a-z0-9_]{0,39}", value),
            path, "expected a lowercase identifier")


def fields(value, path, required, optional=()):
    require(type(value) is dict, path, "expected an object")
    require(set(required) <= value.keys() <= set(required) | set(optional),
            path, "missing or unexpected fields")


def labels(value, path, *, nonempty=False):
    require(type(value) is list and (value or not nonempty), path, "expected a list of identifiers")
    for item in value:
        identifier(item, path)
    require(len(value) == len(set(value)), path, "duplicate identifiers")


def amount(value, path):
    require(type(value) in (int, float) and 0 <= value <= 10**15 and isfinite(value),
            path, "expected a finite nonnegative resource quantity")


def strict_json(value, path="clause"):
    if type(value) is dict:
        for key, item in value.items():
            require(isinstance(key, str), path, "expected string keys")
            strict_json(item, f"{path}.{key}")
    elif type(value) is list:
        for item in value:
            strict_json(item, path)
    else:
        require(value is None or type(value) in (str, int, bool)
                or type(value) is float and isfinite(value), path, "expected a finite JSON value")


@dataclass(frozen=True)
class LearnedClause:
    _data: dict
    normalization_hash: str

    @classmethod
    def from_dict(cls, value):
        data = deepcopy(value)
        validate_clause(data)
        return cls(data, _canonical_hash(data))

    @classmethod
    def load(cls, path):
        return cls.from_dict(read(path))

    @property
    def data(self):
        return deepcopy(self._data)


def validate_clause(data):
    strict_json(data)
    fields(data, "clause", ("version", "id", "label", "proposal", "semantic_boundary",
                            "execution_boundary", "scope", "recipe"))
    require(data["version"] == "0.5", "version", "expected clause version 0.5")
    identifier(data["id"], "id")
    require(isinstance(data["label"], str) and data["label"].strip(), "label", "missing clause label")
    proposal = data["proposal"]
    fields(proposal, "proposal", ("origin", "study", "intent"))
    require(proposal["origin"] == "explicit_altar_proposal", "proposal.origin",
            "clause requires an explicit altar proposal")
    for key in ("study", "intent"):
        require(isinstance(proposal[key], str) and proposal[key].strip(), f"proposal.{key}",
                "missing proposal provenance")

    sem = data["semantic_boundary"]
    fields(sem, "semantic_boundary", ("contexts", "allowed_media", "excluded_media",
                                      "allowed_mechanisms", "excluded_mechanisms"))
    for key, value in sem.items():
        labels(value, f"semantic_boundary.{key}", nonempty=key in ("contexts", "allowed_mechanisms"))
    for axis in ("media", "mechanisms"):
        require(not set(sem[f"allowed_{axis}"]) & set(sem[f"excluded_{axis}"]),
                "semantic_boundary", "allowlist and exclusions overlap")

    exe = data["execution_boundary"]
    fields(exe, "execution_boundary", ("inputs", "outputs", "entry", "completion",
                                      "minimum_mana", "reserves", "modifier_slots", "conflicts"))
    fluid = type(data["recipe"]) is dict and data["recipe"].get("version") == flow.EDITION
    types = [member.value for member in PortType] + ([p.value for p in flow.PORTS] if fluid else [])
    for direction in ("inputs", "outputs"):
        ports = exe[direction]
        require(type(ports) is dict, direction, "expected named ports")
        for port, spec in ports.items():
            identifier(port, direction)
            fields(spec, port, ("type",) if direction == "inputs" else ("type", "from_input"))
            require(spec["type"] in types, port, "unknown port type")
    amount(exe["minimum_mana"], "minimum_mana")
    labels(exe["conflicts"], "conflicts")
    fields(exe["completion"], "completion", ("node", "event"))
    require(exe["completion"]["event"] in ("timeout", "release", "ready", "contact"),
            "completion.event", "completion requires a declared delivery event")
    require(type(exe["reserves"]) is dict, "reserves", "expected named reserve obligations")
    reserve_inputs = {p for p, spec in exe["inputs"].items() if spec["type"] == PortType.RESERVE}
    require(exe["reserves"].keys() == reserve_inputs, "reserves",
            "each external reserve obligation must have an explicit ReserveHandle port")
    for port, obligation in exe["reserves"].items():
        fields(obligation, port, ("minimum", "spend"))
        amount(obligation["minimum"], port)
        amount(obligation["spend"], port)
        require(0 < obligation["minimum"] and obligation["spend"] <= obligation["minimum"], port,
                "spend must be covered by the minimum declared reserve")

    scope = data["scope"]
    fields(scope, "scope", ("selector", "act", "collateral"))
    selector = scope["selector"]
    fields(selector, "selector", ("input", "media", "tags_all", "acquire"), ("radius_m",))
    labels(selector["media"], "selector.media")
    labels(selector["tags_all"], "selector.tags_all")
    require(type(selector["acquire"]) is bool, "selector.acquire", "expected boolean")
    inputs = exe["inputs"]
    source = selector["input"]
    require(isinstance(source, str) and source in inputs, "selector.input",
            "selector must reference a declared input")
    typ = inputs[source]["type"]
    require(typ != PortType.RESERVE, "selector.input", "reserve is a resource, not a target")
    if selector["acquire"]:
        require(typ == PortType.LOCUS and "radius_m" in selector, "selector",
                "acquisition requires a locus and bounded radius")
        amount(selector["radius_m"], "selector.radius_m")
        require(selector["radius_m"] > 0, "selector.radius_m", "acquisition radius must be positive")
        typ = PortType.BODY_SET
    else:
        require("radius_m" not in selector, "selector.radius_m", "radius belongs to locus acquisition")
    mechanical = fluid and typ == PortType.BODY_SET
    if mechanical:
        require(not reserve_inputs and not exe["outputs"] and scope["collateral"] == "physical_transfer",
                "selector", "mechanical contributions cannot transfer ownership")
    elif fluid:
        require(typ in flow.PORTS and len(selector["media"]) == 1 and selector["media"][0] in flow.MATERIALS and not selector["tags_all"]
                and not selector["acquire"] and not reserve_inputs and not exe["outputs"]
                and scope["collateral"] == "physical_transfer",
                "selector", "flow clauses require a bound material lot and independent inputs")
    require(typ in (PortType.BODY_SET, *flow.PORTS) or not (selector["media"] or selector["tags_all"]), "selector",
            "material and tag filters apply to body targets")
    allowed = set(sem["allowed_media"])
    media = set(selector["media"])
    require(not media & set(sem["excluded_media"]) and (not allowed or not media - allowed),
            "selector.media", "selector exceeds its semantic boundary")

    for port, spec in exe["outputs"].items():
        upstream = spec["from_input"]
        require(isinstance(upstream, str) and upstream in inputs, port, "output has no declared source")
    require(scope["collateral"] in ("none", "physical_transfer"), "collateral",
            "collateral must follow physical transfer or be absent")

    admitted = legacy.admit(data["recipe"])
    recipe = admitted.data
    if fluid:
        expected_media = {"inertia"} if mechanical else media
        if mechanical and media == {"air"}:
            op = next(legacy.delivery_ops(recipe))[1]
            if op.get("selection") == "mixture":
                expected_media = {("flame" if "power_w" in op else "volatile") if op["op"] == "Create" else "air"}
        require({c["nature"] for c in recipe["Concepts"]} == expected_media, "selector", "mismatched material")
    require(recipe["Processes"]["entry"] == [exe["entry"]], "entry",
            "the local graph must have one declared entry")
    completion = exe["completion"]
    node = admitted.nodes.get(completion["node"]) if isinstance(completion["node"], str) else None
    require(node is not None and any(edge["event"] == completion["event"] and
                                   edge["when"] == "always" and not edge["to"] for edge in node["on"]),
            "completion", "completion must be an exposed terminal event")

    require(type(scope["act"]) is list and scope["act"], "act", "expected explicit scoped operations")
    delivery = dict(legacy.delivery_ops(recipe))
    solidifies_body = typ == PortType.LOCUS and not selector["acquire"] and any(
        isinstance(act, dict)
        and (op := delivery.get((act.get("node"), act.get("phase"), act.get("index")))) is not None
        and op.get("ability") == "solidify"
        and admitted.subjects.get(op["target"], {}).get("spatial", {}).get("carrier") == "Body"
        for act in scope["act"]
    )
    for port, spec in exe["outputs"].items():
        upstream = spec["from_input"]
        expected = typ if upstream == source else inputs[upstream]["type"]
        if upstream == source and solidifies_body and spec["type"] == PortType.BODY_SET:
            expected = PortType.BODY_SET
        require(expected == spec["type"], port, "output type differs from its source")
    scoped_ops = {}
    aliased_bodies = set()
    scoped_materials = set()
    relayed_relations = set()
    acted_relations = set()
    for act in scope["act"]:
        fields(act, "act", ("node", "phase", "index"), ("aim",))
        identifier(act["node"], "act.node")
        require(act["phase"] in ("enter", "active", "repeat", "exit") and
                type(act["index"]) is int, "act", "invalid operation address")
        key = (act["node"], act["phase"], act["index"])
        require(key in delivery and key not in scoped_ops, "act", "duplicate or missing delivery operation")
        scoped_ops[key] = act
        op = delivery[key]
        require(legacy.mechanism(op) in sem["allowed_mechanisms"], "act", "act exceeds allowed mechanisms")
        if "aim" in act:
            require(isinstance(act["aim"], str) and inputs.get(act["aim"], {}).get("type") == PortType.LOCUS
                    and op.get("axis") == "aim", "act.aim", "aim must be an explicit Locus for an aimed act")
        else:
            require(op.get("axis") != "aim", "act.aim", "aimed act requires an explicit Locus")
        if fluid:
            scoped_materials.add(op["target"])
            mixture = op.get("selection") == "mixture"
            require(mechanical == ("motion" in op or mixture), "act", "bounded world selection required")
            if mixture:
                geo = admitted.subjects[op["target"]]["spatial"]["geometry"]
                require(media == {"air"} and selector["acquire"] and act["aim"] == source
                        and abs(selector["radius_m"] - flow.region_radius(geo)) < 1.e-6,
                        "selector", "gas feeds require a matching bounded air acquisition")
            elif mechanical:
                if "channel" in op["motion"]:
                    require(media == {"air"}, "selector", "mobile motion requires an air domain")
                if "air" in media:
                    law = op["motion"]
                    require(media == {"air"} and selector["acquire"] and law["members"] == 1
                            and law["support"] == "distributed" and law["allocation"] == "mass"
                            and "follow" not in law and op.get("mode") != "attitude" and act["aim"] == source
                            and abs(selector["radius_m"] - flow.region_radius(admitted.subjects[op["target"]]["spatial"]["geometry"])) < 1.e-6,
                            "selector", "air acts on distributed mass at one bounded locus")
                require(selector["acquire"] or op["motion"]["selection"] == "once",
                        "selector", "ongoing acquisition requires a bounded region")
            require(mechanical or typ == flow.MATERIAL or not flow.requires_material(op, admitted.subjects[op["target"]]["spatial"]) and media == {"water"},
                    "act", "phase-aware operations require MaterialHandle")
            if op["ability"] in flow.SUPPLIES:
                require(op["supply"] != source and inputs.get(op["supply"], {}).get("type") == flow.FLOW,
                        "act.supply", "metered transfer needs a separate supply handle")
        if op["ability"] == "project" or (op["ability"] == "fracture" and typ == PortType.BODY_SET):
            aliased_bodies.add(op["target"])
            require(typ == PortType.BODY_SET, "act", "material relay needs a controlled BodySet")
            subject = admitted.subjects.get(op["target"], {})
            require(subject.get("kind") == "Material" and subject.get("spatial", {}).get("carrier") == "Body",
                    "act", "material relay must bind a priced Material Body")
            require(all(other["ability"] in ("form", "end", op["ability"])
                        for process in admitted.nodes.values()
                        for _, _, other in legacy.operations(process) if other["target"] == op["target"]),
                    "act", "an aliased material subject cannot carry independent world effects")
        elif op["ability"] == "fracture":
            subject = admitted.subjects.get(op["target"], {})
            require(typ == PortType.LOCUS and not selector["acquire"]
                    and subject.get("spatial", {}).get("carrier") == "Body"
                    and any(
                        any(action["ability"] == "solidify" and action["target"] == op["target"]
                            for action in source["enter"])
                        and any(edge["event"] in ("contact", "release")
                                and {"handle": op["target"], "to": act["node"]} in edge.get("handoff", [])
                                for edge in source["on"])
                        for source in admitted.nodes.values()
                    ), "act", "local fracture needs an established Body handoff")
        if op["ability"] in ("freeze", "solidify", "melt", "fracture", "grow"):
            scoped_materials.add(op["target"])
        if op["target"] in admitted.relations:
            acted_relations.add(op["target"])
        if typ == PortType.FIELD:
            require(admitted.subjects.get(op["target"], {}).get("kind") == "Field", "act",
                    "FieldHandle relay requires a matching frozen field target")
        if typ == PortType.RELATION:
            require(op["target"] in admitted.relations, "act",
                    "RelationHandle relay requires a matching frozen relation target")
            relayed_relations.add(op["target"])
        if fluid and mechanical and media != {"air"}:
            require(admitted.subjects[op["target"]]["spatial"]["geometry"]["shape"] == "sphere"
                    and not ({"line_weights", "window_s", "holding"} & op.keys()), "act", "regional motion requires air")
        if selector["acquire"] and not (fluid and mechanical and media == {"air"}):
            geometry = admitted.subjects.get(op["target"], {}).get("spatial", {}).get("geometry", {})
            require(geometry.get("shape") == "sphere" and geometry["radius_m" if mechanical else "extent_m"] >= selector["radius_m"],
                    "selector.radius_m", "acquisition exceeds the priced spherical extent")
    require(scoped_ops.keys() == delivery.keys(), "act", "every delivered world operation must be scoped")
    # The frozen recipe may name the endpoints of an aliased/acted relation or
    # a borrowed environmental medium for signature checking.
    endpoints = {admitted.relations[r][end] for r in (relayed_relations | acted_relations) for end in ("from", "to")}
    borrowed_refs = {
        admitted.subjects[sid]["source"]["ref"]
        for sid in scoped_materials
        if admitted.subjects.get(sid, {}).get("source", {}).get("kind") == "Borrow"
    }
    require(all(s["kind"] != "WorldRef" or sid in (endpoints | borrowed_refs)
                for sid, s in admitted.subjects.items()),
            "recipe.Subjects", "world references need an explicit typed relay")
    require(all(s["kind"] != "Material" or sid in (aliased_bodies | scoped_materials)
                for sid, s in admitted.subjects.items()),
            "recipe.Subjects", "scoped material acts must bind existing bodies")
    if reserve_inputs:
        require(admitted.charge_node is None, "reserves",
                "a clause cannot combine an internal charge with a live reserve")
    used_inputs = {source, *reserve_inputs, *(act["aim"] for act in scope["act"] if "aim" in act)}
    if fluid:
        for op in delivery.values():
            if op["ability"] == flow.CREATE:
                port = op["outlet"]
                require(inputs.get(port, {}).get("type") == PortType.LOCUS
                        and all(act.get("aim") != port for act in scope["act"]),
                        "act.outlet", "creation requires a separate outlet locus")
                used_inputs.add(port)
        used_inputs.update(op["supply"] for op in delivery.values() if op["ability"] in flow.SUPPLIES)
        require(len(admitted.nodes) == 1 and (set(sem["allowed_mechanisms"]) ==
                {legacy.mechanism(op) for op in delivery.values()}), "act", "flow scope must match exactly")
        require(not any(op["ability"] in flow.SUPPLIES for op in delivery.values()) or len(delivery) == 1,
                "act", "metered transport has its own independently priced process")
    require(used_inputs == inputs.keys(), "inputs", "declared inputs must have an actual use")

    slots = exe["modifier_slots"]
    require(type(slots) is dict, "modifier_slots", "expected named modifier slots")
    for name, spec in slots.items():
        identifier(name, "modifier_slots")
        if type(spec) is dict and spec.get("kind") == "regional_inputs":
            fields(spec, name, ("kind", "fields"))
            require(name == "intervention" and fluid and mechanical and media == {"air"} and len(delivery) == 1
                    and type(spec["fields"]) is list and all(type(k) is str for k in spec["fields"])
                    and len(set(spec["fields"])) == len(spec["fields"]) > 0
                    and set(spec["fields"]) <= flow.regional_fields(next(iter(delivery.values()))),
                    name, "expected declared bounded regional inputs")
            continue
        fields(spec, name, ("kind", "choices"))
        require(spec["kind"] in ("media_filter", "aim_binding", "recipe_scale", *flow.FLOW_SLOTS), name, "unsupported modifier kind")
        choices = spec["choices"]
        require(type(choices) is dict and choices, name, "expected named choices")
        for choice, effect in choices.items():
            identifier(choice, name)
            if spec["kind"] in flow.FLOW_SLOTS:
                mechanical_slot = spec["kind"] in ("motion_material", "motion_members", "motion_receiver")
                require(fluid and (mechanical if mechanical_slot else typ == flow.MATERIAL)
                        and len(delivery) == 1 and type(effect) is dict
                        and effect.keys() == flow.FLOW_SLOTS[spec["kind"]], name, "invalid material modifier")
                variant = deepcopy(recipe)
                op = next(legacy.delivery_ops(variant))[1]
                if mechanical_slot:
                    require("motion" in op, name, "mechanical contribution required")
                    if spec["kind"] == "motion_receiver":
                        require(media == {"air"}, name, "receiver needs a bounded air selection")
                    if spec["kind"] == "motion_members":
                        require(type(effect["members"]) is int and 0 < effect["members"] <= op["motion"]["members"],
                                name, "a slot may only narrow the member limit")
                elif spec["kind"] == "guide_response":
                    require(op["ability"] == "guide_velocity", name, "no velocity guide")
                elif spec["kind"] == "inlet_speed":
                    require(op["ability"] in (flow.CREATE, flow.PUMP) and "aperture" in op
                            and op.get("entry_phase") == "liquid", name, "no liquid inlet")
                elif spec["kind"] == "phase_filter":
                    # A declared restriction may narrow an unqualified force.
                    # It cannot change the donor of a heat or supply operation.
                    require(op["ability"] in ("normal_boundary", "guide_velocity", "counter_gravity", "accelerate")
                            and "phase" not in op and effect["phase"] in ("solid", "liquid"),
                            name, "phase filtering requires an unrestricted material force")
                elif spec["kind"] == "boundary_side":
                    require(op["ability"] == "normal_boundary", name, "no normal boundary")
                elif spec["kind"] not in ("spatial_extent", "material_reference"):
                    require(op["ability"] in (flow.CREATE, flow.PUMP) and ("front" in op or "aperture" in op),
                            name, "no finite inlet")
                flow.apply_flow_slots(variant, op, effect)
                legacy.admit(variant, name)
            elif spec["kind"] == "media_filter":
                require(typ == PortType.BODY_SET, name, "media modifier requires body targeting")
                labels(effect, name, nonempty=True)
            elif spec["kind"] == "recipe_scale":
                require(effect in ("small", "medium", "large") and typ == PortType.BODY_SET,
                        name, "scale choices require a controlled BodySet")
            else:
                require(effect in ("cast", "enter", "live") and all(
                    "aim" in act and delivery[key]["target"] in admitted.subjects
                    for key, act in scoped_ops.items()), name, "binding modifier requires aimed subject operations")


def _json(value):
    def ordered(x):
        if type(x) is dict:
            return {k: ordered(v) for k, v in x.items()}
        if type(x) is list:
            return [ordered(v) for v in x]
        return int(x) if type(x) is float and x.is_integer() else x
    return json.dumps(ordered(value), sort_keys=True, ensure_ascii=False, separators=(",", ":"))


def _canonical_hash(data):
    definition = {k: data[k] for k in ("version", "semantic_boundary", "execution_boundary", "scope")}
    recipe = deepcopy(data["recipe"])
    recipe["name"] = ""
    recipe["Expression"] = []
    ids = [row["id"] for row in legacy.declarations(recipe)]

    def render(names):
        result = deepcopy(definition)
        lowered = legacy.rename(recipe, names.__getitem__)
        result["recipe"] = lowered
        lowered["Processes"]["entry"].sort()
        for node in lowered["Processes"]["nodes"]:
            for edge in node["on"]:
                edge["to"].sort()
                if edge.get("handoff"):
                    edge["handoff"].sort(key=_json)
                else:
                    edge.pop("handoff", None)
            node["on"].sort(key=_json)
        for subject in lowered["Subjects"]:
            if "properties" in subject:
                subject["properties"].sort(key=_json)
        for face in legacy.FACES:
            lowered[face].sort(key=_json)
        lowered["Processes"]["nodes"].sort(key=_json)
        for values in result["semantic_boundary"].values():
            values.sort()
        exe = result["execution_boundary"]
        exe["entry"] = names[exe["entry"]]
        exe["completion"]["node"] = names[exe["completion"]["node"]]
        exe["conflicts"].sort()
        for slot in exe["modifier_slots"].values():
            if slot["kind"] == "media_filter":
                for media in slot["choices"].values():
                    media.sort()
        for key in ("media", "tags_all"):
            result["scope"]["selector"][key].sort()
        for act in result["scope"]["act"]:
            act["node"] = names[act["node"]]
        result["scope"]["act"].sort(key=_json)
        return _json(result)

    # Refine equivalent names using their roles in the complete labelled graph.
    # Only unresolved symmetries require branching.
    raw = render({key: key for key in ids})

    def canonical(partition):
        while True:
            colors = {key: f"p{i}" for i, group in enumerate(partition) for key in group}
            refined = []
            for group in partition:
                signatures = {}
                for key in group:
                    signature = render({**colors, key: "marked"})
                    signatures.setdefault(signature, []).append(key)
                refined.extend(signatures[sig] for sig in sorted(signatures))
            if len(refined) == len(partition):
                break
            partition = refined
        for i, group in enumerate(partition):
            if len(group) > 1:
                first = group[0]
                candidates = [first]
                for key in group[1:]:
                    swap = {k: k for k in ids}
                    swap[key], swap[first] = first, key
                    if render(swap) != raw:
                        candidates.append(key)
                return min(canonical(partition[:i] + [[key], [k for k in group if k != key]]
                                     + partition[i + 1:]) for key in candidates)
        return render({group[0]: f"d{i}" for i, group in enumerate(partition)})

    return sha256(canonical([ids]).encode()).hexdigest()


class ClauseLibrary:
    def __init__(self):
        self._by_hash = {}
        self._names = {}

    def register(self, proposal):
        clause = LearnedClause.from_dict(proposal.data if isinstance(proposal, LearnedClause) else proposal)
        name = clause.data["id"]
        key = clause.normalization_hash
        require(name not in self._names or self._names[name] == key, name,
                "clause id is already registered with different behavior", "CLAUSE_ID_CONFLICT")
        self._names[name] = key
        return self._by_hash.setdefault(key, clause)

    def __getitem__(self, name):
        identifier(name, "clause")
        require(name in self._names, name, "clause requires explicit altar study", "ALTAR_STUDY_REQUIRED")
        return self._by_hash[self._names[name]]

    def __len__(self):
        return len(self._by_hash)

    def matches(self, name, choices):
        key = self._names.get(name)
        return name in choices or (key is not None and any(self._names.get(choice) == key for choice in choices))
