"""Deterministic assembly of studied rules with scoped, live bindings."""

from copy import deepcopy
from dataclasses import dataclass, replace
from graphlib import CycleError, TopologicalSorter
from math import dist

from tools.magic_dsl_v0_3.schema import REG

from . import flow, legacy, material_process
from .schema import PortType, amount, identifier, port_type, require
from .world import Body, Locus, Target


@dataclass(frozen=True)
class OutputRef:
    clause: str
    port: str


@dataclass(frozen=True)
class ClauseUse:
    key: str
    clause: str
    inputs: dict
    modifiers: dict = None


@dataclass(frozen=True)
class Constraints:
    only_media: frozenset = frozenset()
    excluded_media: frozenset = frozenset()
    only_mechanisms: frozenset = frozenset()
    excluded_mechanisms: frozenset = frozenset()


@dataclass(frozen=True)
class Selection:
    input: str
    media: frozenset
    excluded_media: frozenset
    tags_all: frozenset
    radius_m: float = None

    def includes(self, body):
        return (self.media is None or body.medium in self.media) and (
            body.medium not in self.excluded_media and self.tags_all <= body.tags)

    def accepts(self, upstream):
        if upstream.media is None:
            allowed = self.media is None and self.excluded_media <= upstream.excluded_media
        else:
            allowed = all((self.media is None or m in self.media) and m not in self.excluded_media
                          for m in upstream.media - upstream.excluded_media)
        return allowed and self.tags_all <= upstream.tags_all


@dataclass(frozen=True)
class Act:
    process: str
    phase: str
    index: int
    selector_input: str
    aim_input: str = None
    aim_binding: str = None
    external_alias: str = None  # Bind the priced declaration to the actual target.
    alias_endpoints: tuple = ()  # (relation role, declaration), resolved through the live relation.


@dataclass(frozen=True)
class ReserveObligation:
    port: str
    address: object
    minimum: float
    spend: float


@dataclass(frozen=True)
class RulePlan:
    key: str
    entry: str
    completion: tuple
    bindings: tuple  # (input port, original WorldAddress, Locus, or OutputRef)
    targets: tuple   # (input port, checked target at link time)
    selector: Selection
    selected: Target
    act: tuple
    collateral: str
    outputs: tuple   # (output port, originating input port)
    reserves: tuple
    processes: tuple = ()
    mechanisms: tuple = ()
    output_types: tuple = ()


@dataclass(frozen=True)
class AdmittedCast:
    _admitted: object
    rules: tuple
    actor: str = ""
    minimum_start_mana: float = 0

    @property
    def admission_recipe(self):
        """Six faces used for proof and pricing. Execution requires the scoped rules."""
        return deepcopy(self._admitted.data)

    @property
    def quote(self):
        return deepcopy(self._admitted.quote)

    @property
    def budgets(self):
        return deepcopy(self._admitted.budgets)


def _effective_selector(data, modifiers, restrictions):
    source = data["scope"]["selector"]
    semantic = data["semantic_boundary"]
    allowed = None
    for group in (source["media"], semantic["allowed_media"], restrictions.only_media):
        if group:
            allowed = frozenset(group) if allowed is None else allowed & frozenset(group)
    excluded = frozenset(semantic["excluded_media"]) | restrictions.excluded_media
    mode = scale = None
    flow_slots = {}
    slots = data["execution_boundary"]["modifier_slots"]
    require(type(modifiers) is dict and all(isinstance(name, str) for name in modifiers),
            "modifiers", "expected named modifier attachments", "INVALID_MODIFIER")
    regional = {}
    for name, choice in sorted(modifiers.items()):
        if name in slots and slots[name]["kind"] == "regional_inputs":
            require(type(choice) is dict and choice and choice.keys() <= set(slots[name]["fields"]),
                    name, "undeclared regional parameter", "INVALID_MODIFIER")
            regional = choice
            continue
        require(name in slots and isinstance(choice, str) and choice in slots[name]["choices"],
                name, "modifier is absent from the declared slot", "INVALID_MODIFIER")
        slot = slots[name]
        effect = slot["choices"][choice]
        if slot["kind"] in flow.FLOW_SLOTS:
            require(not (flow_slots.keys() & effect.keys()), name, "overlapping material modifiers", "INVALID_MODIFIER")
            flow_slots.update(deepcopy(effect))
        elif slot["kind"] == "media_filter":
            allowed = frozenset(effect) if allowed is None else allowed & frozenset(effect)
        elif slot["kind"] == "recipe_scale":
            require(scale is None or scale == effect, name, "conflicting scale modifiers", "INVALID_MODIFIER")
            scale = effect
        else:
            require(mode is None or mode == effect, name, "conflicting aim binding modifiers",
                    "INVALID_MODIFIER")
            mode = effect
    if allowed is not None:
        allowed -= excluded
        require(allowed, source["input"], "selector and restrictions admit no common media",
                "SEMANTIC_CONFLICT")
    return Selection(source["input"], allowed, excluded, frozenset(source["tags_all"]),
                     source.get("radius_m")), mode, scale, flow_slots, regional


def _forbidden_mechanisms(data, restrictions):
    for _, op in legacy.delivery_ops(data["recipe"]):
        mechanism = legacy.mechanism(op)
        require((not restrictions.only_mechanisms or mechanism in restrictions.only_mechanisms)
                and mechanism not in restrictions.excluded_mechanisms,
                "semantic_boundary", f"explicit player restrictions exclude {mechanism}", "SEMANTIC_CONFLICT")


def _merge(parts, order, links):
    first = parts[order[0]]
    combined = {"version": first["version"], "scale": first["scale"], "name": "v0.5 scoped cast",
                **{face: [] for face in legacy.FACES}, "Expression": [],
                "Processes": {"entry": [], "nodes": []}}
    incoming = set()
    for origin, destination, event, terminal, entry in sorted(links):
        node = next(row for row in parts[origin]["Processes"]["nodes"] if row["id"] == terminal)
        edge = next(edge for edge in node["on"] if edge["event"] == event and edge["when"] == "always")
        if entry not in edge["to"]:
            edge["to"].append(entry)
        incoming.add(destination)
    for name in order:
        part = parts[name]
        require((part["version"], part["scale"]) == (first["version"], first["scale"]),
                name, "one frozen six-face recipe must share edition and scale", "INCOMPATIBLE_SCALE")
        for face in (*legacy.FACES, "Expression"):
            combined[face].extend(part[face])
        processes = part["Processes"]
        if name in incoming:
            entry = processes["entry"][0]
            next(node for node in processes["nodes"] if node["id"] == entry)["join"] = "all"
        else:
            combined["Processes"]["entry"].extend(processes["entry"])
        combined["Processes"]["nodes"].extend(processes["nodes"])
    return combined


class ClauseLinker:
    def __init__(self, library):
        self.library = library

    def compose(self, uses, *, world, actor, mana_budget, context="combat",
                constraints=Constraints(), co_groups=(), processes=None, organize=None):
        if co_groups:
            require(False, "CoGroup",
                    "unstudied semantic fusion requires altar study; invoke the resulting learned clause",
                    "ALTAR_STUDY_REQUIRED")
        amount(mana_budget, "mana_budget")
        require(isinstance(actor, str) and actor, "actor", "a ledger principal is required", "CONTROL_REQUIRED")
        by_key = {}
        clauses = {}
        for use in uses:
            identifier(use.key, "uses.key")
            require(use.key not in by_key, use.key, "duplicate clause occurrence", "DUPLICATE_USE")
            by_key[use.key] = use
            clauses[use.key] = self.library[use.clause].data
        require(0 < len(by_key) <= 8, "uses", "expected one to eight clause occurrences", "OVER_BUDGET")

        parents = {}
        for key in sorted(by_key):
            data = clauses[key]
            exe = data["execution_boundary"]
            bindings = by_key[key].inputs
            require(isinstance(bindings, dict) and bindings.keys() == exe["inputs"].keys(), key,
                    "every declared input needs an explicit binding; unknown ports are forbidden",
                    "UNBOUND_PORT")
            require(context in data["semantic_boundary"]["contexts"], key,
                    "clause is outside its studied context", "SEMANTIC_CONFLICT")
            _forbidden_mechanisms(data, constraints)
            references = [binding for binding in bindings.values() if isinstance(binding, OutputRef)]
            for reference in references:
                identifier(reference.clause, "link.clause")
                identifier(reference.port, "link.port")
            parents[key] = sorted({reference.clause for reference in references})
            require(set(parents[key]) <= by_key.keys(), key, "unknown upstream clause", "UNBOUND_PORT")
        try:
            order = tuple(TopologicalSorter(parents).static_order())
        except CycleError:
            require(False, "CausalChain", "cyclic clause dependency", "UNBOUNDED_GRAPH")

        ancestors = {}
        parts = {}
        plans = {}
        produced = {}
        links = []
        writes = {}
        intakes = set()
        reserve_key = None
        spent = 0
        reserve_users = set()
        for ordinal, key in enumerate(order):
            use, data = by_key[key], clauses[key]
            exe = data["execution_boundary"]
            # Compact names keep even long authored IDs inside the frozen wire limit.
            id_map = {row["id"]: f"c{ordinal}_d{i}" for i, row in enumerate(
                sorted(legacy.declarations(data["recipe"]), key=lambda row: row["id"]))}
            parts[key] = legacy.rename(data["recipe"], id_map.__getitem__)
            ancestors[key] = set(parents[key]).union(*(ancestors[p] for p in parents[key]))
            for prior in plans:
                prior_conflicts = clauses[prior]["execution_boundary"]["conflicts"]
                if (self.library.matches(use.clause, prior_conflicts) or
                        self.library.matches(by_key[prior].clause, exe["conflicts"])):
                    require(False, key, "clauses have a declared execution conflict", "CLAUSE_CONFLICT")

            selection, aim_mode, scale, flow_slots, regional = _effective_selector(
                data, use.modifiers if use.modifiers is not None else {}, constraints)
            if flow_slots:
                # Operate on the renamed private copy only. The normal
                # combined six-face admission prices the result below.
                flow.apply_flow_slots(parts[key], next(legacy.delivery_ops(parts[key]))[1], flow_slots)
            if regional:
                require(not (flow_slots.keys() & regional.keys()), key, "overlapping inputs", "INVALID_MODIFIER")
                op = next(legacy.delivery_ops(parts[key]))[1]
                reach = flow.apply_regional(parts[key], op, regional)
                selection = replace(selection, radius_m=reach)
            if scale is not None:
                parts[key]["scale"] = scale
            targets = {}
            guarantees = {}
            for port, spec in sorted(exe["inputs"].items()):
                binding = use.inputs[port]
                kind = port_type(spec["type"])
                if isinstance(binding, OutputRef):
                    endpoint = (binding.clause, binding.port)
                    require(endpoint in produced, port, "upstream output is unavailable", "UNBOUND_PORT")
                    target, prior_selection = produced[endpoint]
                    require(target.type == kind, port, "upstream and downstream port types differ",
                            "PORT_TYPE_MISMATCH")
                    if prior_selection is not None and port == selection.input:
                        require(selection.accepts(prior_selection), port,
                                "producer selection does not guarantee the receiving selector",
                                "SELECTOR_MISMATCH")
                    prior = plans[binding.clause]
                    guarantees[port] = prior_selection
                    links.append((binding.clause, key, prior.completion[1], prior.completion[0],
                                  id_map[exe["entry"]]))
                else:
                    target = world.resolve(binding, kind, actor)
                targets[port] = target

            source = targets[selection.input]
            if selection.radius_m is not None:
                candidates = world.acquire(source.position, selection.radius_m, actor)
                selected = Target(PortType.BODY_SET, position=source.position, address=source.address)
            else:
                candidates = source.bodies
                selected = source
            mechanical = (data["recipe"]["version"] == flow.EDITION and selected.type == PortType.BODY_SET)
            if selected.type == PortType.BODY_SET:
                bodies = tuple(body for body in candidates if selection.includes(body))
                waiting = False
                if mechanical:
                    operation = next(legacy.delivery_ops(data["recipe"]))[1]
                    policy = ({"selection": "once", "members": 1} if operation.get("selection") == "mixture"
                              else operation["motion"])
                    bodies = tuple(body for body in bodies if body.movable
                                   and (body.medium != "air" or selection.media == {"air"}))
                    if selection.radius_m is not None:
                        # The ceiling bounds participants, not the population
                        # in the sphere. An open region can start out empty.
                        waiting = policy["selection"] == "entering"
                        bodies = tuple(sorted(bodies, key=lambda b: (
                            dist(b.position.xyz, selected.position.xyz), b.key))[:policy["members"]])
                    else:
                        require(len(bodies) <= policy["members"], key,
                                "explicit body set exceeds the member limit", "OVER_BUDGET")
                require(bodies or waiting, key, "no eligible live bodies match the selector", "EMPTY_SELECTION")
                require(len(bodies) <= REG["limits"]["targets"], key,
                        "selection exceeds the frozen target ceiling", "OVER_BUDGET")
                selected = Target(PortType.BODY_SET, bodies, selected.position, selected.address)
            elif selected.type in flow.PORTS:
                require(selected.right == "act" and selected.signature in (selection.media or ()),
                        key, "flow selection is not controlled or is out of scope", "CONTROL_REQUIRED")
                for _, op in legacy.delivery_ops(data["recipe"]):
                    if op["ability"] not in flow.SUPPLIES:
                        continue
                    inlet = targets[op["supply"]]
                    require(inlet.right == flow.SUPPLIES[op["ability"]] and inlet.signature == selected.signature
                            and inlet.lot == selected.lot and inlet.address != selected.address,
                            key, "incompatible liquid supply", "HANDLE_SIGNATURE_MISMATCH")
                    if op["ability"] == flow.CREATE:
                        mouth = targets[op["outlet"]].address
                        require(mouth and mouth.kind == "world" and mouth.view == "position"
                                and mouth in inlet.outlets, key, "outlet outside issuance grant", "CONTROL_REQUIRED")
                    require(inlet.address not in intakes and selected.address not in intakes, key,
                            "two parallel intakes share a material endpoint", "PARALLEL_HANDLE_CONFLICT")
                    intakes.update((inlet.address, selected.address))
            elif selection.media is not None or constraints.excluded_media:
                require(False, key, "material restrictions need an inspectable body selection",
                        "SEMANTIC_CONFLICT")

            resources = {("world", body.key, body.generation) for body in selected.bodies}
            address = selected.address
            # Only paid contributions in the flow edition share a body set.
            # Retain all conflicts for destructive or transferring operations.
            if mechanical:
                resources.clear()
            if not mechanical and address and selected.type not in (PortType.LOCUS, *flow.PORTS) and selection.radius_m is None:
                resources.add((address.kind, address.key, address.generation))
            for prior, claimed in writes.items():
                require(prior in ancestors[key] or not resources & claimed, key,
                        "parallel clauses cannot share a writable handle", "PARALLEL_HANDLE_CONFLICT")
            writes[key] = resources

            obligations = []
            for port, spec in sorted(exe["reserves"].items()):
                reserve = targets[port]
                addr = reserve.address
                require(reserve_key is None or reserve_key == addr, port,
                        "one recipe may address only one external reserve", "RESERVE_CONFLICT")
                require(not (reserve_users - ancestors[key] - {key}), port,
                        "parallel clauses cannot share a reserve", "RESERVE_CONFLICT")
                require(reserve.available - spent >= spec["minimum"], port,
                        "live reserve cannot cover this stage", "RESERVE_DEPLETED")
                reserve_key = addr
                spent += spec["spend"]
                reserve_users.add(key)
                obligations.append(ReserveObligation(port, addr, spec["minimum"], spec["spend"]))

            authored_names = {name: local for local, name in id_map.items()}
            scoped = {(act["node"], act["phase"], act["index"]): act for act in data["scope"]["act"]}
            part = parts[key]
            subjects = {row["id"]: row for row in part["Subjects"]}
            concepts = {row["id"]: row["nature"] for row in part["Concepts"]}
            relations = {row["id"]: row for row in part["Relations"]}
            acts = []
            for (node, phase, index), op in legacy.delivery_ops(parts[key]):
                # Nodes were renamed, but authored operation ordering remains unchanged.
                scoped_act = scoped[authored_names[node], phase, index]
                subj = subjects.get(op["target"])
                bind = None
                if "aim" in scoped_act:
                    bind = aim_mode or (subj["spatial"]["reference"]["bind"] if subj else "enter")
                    if aim_mode:
                        subj["spatial"]["reference"]["bind"] = aim_mode
                alias = None
                endpoints = ()
                if selected.type == PortType.FIELD:
                    require(selected.signature == concepts[subj["concept"]], key,
                            "active field nature differs from the admitted target", "HANDLE_SIGNATURE_MISMATCH")
                    alias = op["target"]
                elif selected.type == PortType.RELATION:
                    relation = relations[op["target"]]
                    require(selected.signature == relation["channel"], key,
                            "active relation channel differs from the admitted target", "HANDLE_SIGNATURE_MISMATCH")
                    alias = op["target"]
                    endpoints = tuple((role, relation[role]) for role in ("from", "to"))
                if op["ability"] == "project" or (op["ability"] == "fracture" and selected.type == PortType.BODY_SET):
                    alias = op["target"]
                    limit = subj["spatial"]["geometry"].get("bodies", 0)
                    require(len(selected.bodies) <= limit, key, "selected bodies exceed priced capacity",
                            "OVER_BUDGET")
                acts.append(Act(node, phase, index, selection.input, scoped_act.get("aim"), bind, alias, endpoints))

            fracture_limit = next((
                subjects[op["target"]]["spatial"]["geometry"]["bodies"]
                for _, op in legacy.delivery_ops(part) if op["ability"] == "fracture"
            ), 0)
            completion = (id_map[exe["completion"]["node"]], exe["completion"]["event"])
            emitted_solid_medium = None
            if source.type == PortType.LOCUS and selection.radius_m is None and any(
                spec["from_input"] == selection.input and spec["type"] == PortType.BODY_SET.value
                for spec in exe["outputs"].values()
            ):
                for _, op in legacy.delivery_ops(part):
                    subj = subjects.get(op["target"], {})
                    if op.get("ability") == "solidify" and subj.get("spatial", {}).get("carrier") == "Body":
                        nature = concepts.get(subj.get("concept", ""), "water")
                        emitted_solid_medium = {"water": "ice", "earth": "rock", "wood": "wood"}.get(nature, nature)
                        break
            solid_target = None
            if emitted_solid_medium is not None:
                count = fracture_limit or 1
                symbolic_bodies = tuple(
                    Body(f"{key}_solid_{i}" if fracture_limit else f"{key}_solid", 1, emitted_solid_medium,
                         source.position or Locus((0, 0, 0)), controller=actor)
                    for i in range(count)
                )
                solid_target = Target(PortType.BODY_SET, symbolic_bodies, source.position, source.address)
            elif fracture_limit and selected.type == PortType.BODY_SET:
                require(len(selected.bodies) * 2 <= fracture_limit, key,
                        "fracture cannot return at least two pieces per controlled body", "OVER_BUDGET")
                # These placeholders are used only to price downstream capacity.
                symbolic_bodies = tuple(
                    Body(f"{key}_piece_{i}", 1, selected.bodies[i % len(selected.bodies)].medium,
                         selected.bodies[i % len(selected.bodies)].position, controller=actor)
                    for i in range(fracture_limit)
                )
                solid_target = Target(PortType.BODY_SET, symbolic_bodies, selected.position, selected.address)
            output_ports = []
            for port, spec in sorted(exe["outputs"].items()):
                input_port = spec["from_input"]
                if solid_target is not None and input_port == selection.input and spec["type"] == PortType.BODY_SET.value:
                    target = solid_target
                else:
                    target = selected if input_port == selection.input else targets[input_port]
                guarantee = guarantees.get(input_port)
                if guarantee is None and input_port == selection.input and target.type == PortType.BODY_SET:
                    if emitted_solid_medium is not None:
                        guarantee = Selection(
                            selection.input,
                            frozenset({emitted_solid_medium}),
                            frozenset(),
                            frozenset(),
                            None,
                        )
                    else:
                        guarantee = selection
                produced[key, port] = target, guarantee
                output_ports.append((port, input_port))
            plans[key] = RulePlan(key, id_map[exe["entry"]], completion,
                                  tuple(sorted(use.inputs.items())), tuple(sorted(targets.items())),
                                  selection, selected, tuple(acts), data["scope"]["collateral"],
                                  tuple(output_ports), tuple(obligations),
                                  tuple(node["id"] for node in part["Processes"]["nodes"]),
                                  tuple(sorted(data["semantic_boundary"]["allowed_mechanisms"])),
                                  tuple((port, produced[key, port][0].type.value) for port, _ in output_ports))

        recipe = _merge(parts, order, links)
        if processes is not None:
            require(recipe["version"] == flow.EDITION, "processes", "expected learned material operations")
            material_process.arrange(recipe, plans, processes)
        if organize is not None:
            require(processes is None and recipe["version"] == flow.EDITION and not links,
                    "organize", "requires independent admitted motion clauses")
            flow.organize(recipe, plans, organize)
        admitted = legacy.admit(recipe, "composed")
        require(reserve_key is None or admitted.charge_node is None, "reserves",
                "one recipe cannot use both internal charge and a live reserve", "RESERVE_CONFLICT")
        floor = max(data["execution_boundary"]["minimum_mana"] for data in clauses.values())
        required = max(floor, admitted.quote["max_paid_mana"])
        require(mana_budget >= required, "mana_budget", f"composed recipe requires {required:g} mana",
                "OVER_BUDGET")
        return AdmittedCast(admitted, tuple(plans[key] for key in order), actor, required)
