extends RefCounted
## Decodes the exported wire format into typed runtime nodes and rule scopes.
const Gravity = preload("res://world_law/proxies/pure_gravity_well_proxy.gd")
const FlowAdmission = preload("res://world_law/runner_ops/flow_admission.gd")
var fluid: FlowAdmission
const PORTS := ["Locus", "BodySet", "FieldHandle", "RelationHandle", "ReserveHandle"]
const PHASES := ["enter", "active", "repeat", "exit"]
const ABILITIES := ["form", "end", "handoff_world", "charge", "impulse", "sustain_force",
	"accelerate", "project", "freeze", "solidify", "fracture", "melt", "bear_load", "warm",
	"attenuate", "illuminate", "notify", "conduct"]
const EVENTS := ["timeout", "ready", "release", "interrupt", "complete", "contact"]
const AXES := ["up", "down", "radial_in", "radial_out", "tangential", "aim"]
const TARIFF := preload("res://data/magic_v0_3/tariff.json")
const REGISTRY := preload("res://data/magic_v0_3/registry.json")

var error := ""
var order: Array[String]
var nodes: Dictionary
var rules: Dictionary
var limits: Dictionary
var units: Dictionary
var profile: Dictionary
var mana: Dictionary
var physics: Dictionary
var scale: float


func decode(dag: Dictionary) -> bool:
	if dag.get("format") != "magic_dag_v0_5" or dag.get("version") != "0.5":
		return fail("invalid_admitted_cast")
	for key in ["entry", "nodes", "edges", "contracts", "subjects", "concepts", "relations"]:
		if not dag.get(key) is Array:
			return fail("invalid_graph")
	for key in ["budget", "ports", "scope", "cast_profile"]:
		if not dag.get(key) is Dictionary:
			return fail("invalid_graph")
	var tariff: Dictionary = TARIFF.data
	var edition: Variant = dag.get("recipe_version")
	var version: String = tariff.get("edition_versions", {}).get(edition, tariff.get("version"))
	if edition!=FlowAdmission.ORGANIZED and dag.has("cadence"): return fail("unexpected_cadence")
	if edition in [FlowAdmission.TARIFF.data.edition,FlowAdmission.ProcessAdmission.SPEC.data.edition,FlowAdmission.ORGANIZED]:
		fluid = FlowAdmission.new()
		fluid.timed = edition==FlowAdmission.ProcessAdmission.SPEC.data.edition
		fluid.organized = edition==FlowAdmission.ORGANIZED
		version = FlowAdmission.ProcessAdmission.SPEC.data.version if fluid.timed else fluid.tariff.version
	limits = REGISTRY.data.limits
	units = tariff.world_units
	scale = tariff.scale.get(dag.get("scale"), 0)
	profile = dag.cast_profile
	if profile.get("sustain_mode") not in ["instant", "charge_release", "sustained_channel"] \
			or not amount(profile.get("min_commit_s"), limits.duration_s) \
			or not amount(profile.get("max_channel_s"), limits.duration_s):
		return fail("invalid_cast_profile")
	if not dag.budget.get("mana") is Dictionary or not dag.budget.get("reserve_obligations") is Array:
		return fail("invalid_budget")
	mana = dag.budget.mana
	if not dag.budget.get("physics", {}) is Dictionary:
		return fail("invalid_physics_budget")
	physics = dag.budget.get("physics", {})
	if not amount(physics.get("sustained_force_ceiling_n", 0), 1e9):
		return fail("invalid_physics_budget")
	if scale <= 0 or mana.get("tariff_version") != version \
			or not mana.get("rates") is Dictionary or not amount(mana.get("upfront_mana"), limits.mana_upfront) \
			or not amount(mana.get("max_paid_mana"), 1e6) or mana.max_paid_mana < mana.upfront_mana \
			or not amount(mana.get("reserve_capacity", 0), limits.mana_upfront) \
			or not amount(mana.get("total_impulse_budget", 0), 1e9):
		return fail("invalid_tariff")
	if dag.nodes.is_empty() or dag.nodes.size() > limits.nodes or dag.entry.is_empty() or dag.entry.size() > limits.entry:
		return fail("invalid_graph_size")
	var subjects := index(dag.subjects)
	var concepts := index(dag.concepts)
	var relations := index(dag.relations)
	var contracts := index(dag.contracts)
	if fluid and not fluid.audit(dag, limits, subjects, concepts, contracts):
		return fail("invalid_flow_contract")
	for row in dag.nodes:
		if not row is Dictionary or not name_valid(row.get("id")) or nodes.has(row.id) \
				or not contracts.has(row.get("contract")) or row.get("join") not in ["all", "any"]:
			return fail("invalid_node")
		if not parse_node(row, contracts[row.contract], subjects, concepts, relations):
			return false
	if not parse_edges(dag.edges) or not topology(dag.entry):
		return false
	if not parse_rules(dag.ports, dag.scope, dag.edges, dag.budget.reserve_obligations):
		return false
	if fluid and not fluid.scopes(rules, nodes):
		return fail("invalid_flow_scope")
	if fluid and fluid.timed and not FlowAdmission.ProcessAdmission.validate(rules,nodes,order,limits,profile.max_channel_s,fluid.totals):
		return fail("invalid_material_process")
	if fluid and fluid.organized and not fluid.check_cadence(dag,nodes,rules): return fail("invalid_motion_cadence")
	if fluid and not fluid.capacities(physics): return fail("invalid_flow_capacity")
	return true


func parse_node(row: Dictionary, contract: Dictionary, subjects: Dictionary,
		concepts: Dictionary, relations: Dictionary) -> bool:
	var rate: Variant = mana.rates.get(row.id)
	if contract.get("provider") != "@caster" or not amount(contract.get("max_s"), limits.duration_s) \
			or contract.max_s <= 0.0 or not amount(rate, limits.mana_per_s):
		return fail("invalid_node_budget")
	var reserve: Variant = contract.get("reserve", {})
	if not reserve is Dictionary or (not reserve.is_empty() and (
			not amount(reserve.get("full_charge_s"), contract.max_s) or reserve.full_charge_s <= 0 \
			or not amount(reserve.get("min_release_ratio"), 1.0))):
		return fail("invalid_charge_contract")
	var repeat: Variant = row.get("repeat", {})
	if not repeat is Dictionary or (not repeat.is_empty() and (
			not integer(repeat.get("times"), limits.repeats) or not amount(repeat.get("interval_s"), contract.max_s) \
			or repeat.interval_s <= 0)):
		return fail("invalid_repeat")
	var operations := {}
	for phase in PHASES:
		var ops: Variant = repeat.get("actions", []) if phase == "repeat" else row.get(phase, [])
		if not ops is Array:
			return fail("invalid_operation")
		operations[phase] = []
		for op in ops:
			if not op is Dictionary or (op.get("ability") not in ABILITIES and not (fluid and op.get("ability") in FlowAdmission.EXTRA)) or not name_valid(op.get("target")):
				return fail("unsupported_operation")
			if op.ability in ["accelerate", "project", "impulse", "sustain_force"] and op.get("axis") not in AXES:
				return fail("invalid_drive")
			var relation: Dictionary = relations.get(op.target, {})
			var subject: Dictionary = subjects.get(relation.get("from", op.target), {})
			if subject.is_empty() and relation.is_empty() and op.target != "@reserve" and op.ability != "handoff_world":
				return fail("unknown_subject")
			var descriptor: Dictionary = op.duplicate()
			descriptor.subject = subject
			descriptor.relation = relation
			descriptor.signature = concepts.get(subject.get("concept"), {}).get("nature", "")
			operations[phase].append(descriptor)
	nodes[row.id] = {"id": row.id, "join": row.join, "routes": [], "parents": [],
		"duration": float(contract.max_s), "rate": float(rate), "repeat": repeat, "repeats": 0, "reserve": reserve,
		"operations": operations, "state": "pending", "event": "", "done_event": "", "done_guard": "",
		"elapsed": 0.0, "rule": "", "fields": {}, "providers": {}, "charge_micro": 0, "impact": null,
		"contract": contract}
	return true


func parse_edges(edges: Array) -> bool:
	for edge in edges:
		if not edge is Dictionary:
			return fail("invalid_edge")
		if edge.get("kind") == "port_binding":
			continue
		if edge.get("kind") != "dependency" or not nodes.has(edge.get("from")) or not edge.has("to") \
				or (edge.to != null and not nodes.has(edge.to)) or edge.get("event") not in EVENTS \
				or edge.get("when") not in ["always", "reserve_ready", "reserve_low"] or not edge.get("handoff") is Array:
			return fail("invalid_dependency")
		if (edge.to == null and not edge.handoff.is_empty()) or not edge.handoff.all(name_valid) \
				or (edge.when != "always" and (edge.event != "release" or nodes[edge.from].reserve.is_empty())):
			return fail("invalid_handoff_or_guard")
		var routes: Array = nodes[edge.from].routes
		if routes.any(func(r): return r.to == edge.to and r.event == edge.event and r.when == edge.when):
			return fail("duplicate_dependency")
		routes.append(edge)
		if edge.to != null:
			nodes[edge.to].parents.append(edge)
	for node in nodes.values():
		if node.routes.is_empty():
			return fail("missing_terminal_event")
	return true


func topology(entries: Array) -> bool:
	var remaining := nodes.keys()
	remaining.sort()
	var roots := remaining.filter(func(id): return nodes[id].parents.is_empty())
	var declared := entries.duplicate()
	if not declared.all(name_valid):
		return fail("invalid_graph_entries")
	declared.sort()
	if declared != roots:
		return fail("invalid_graph_entries")
	while not remaining.is_empty():
		var ready := remaining.filter(func(id): return nodes[id].parents.all(func(e): return e.from in order))
		if ready.is_empty():
			return fail("cyclic_dependency")
		for id in ready:
			order.append(id)
			remaining.erase(id)
	return true


func parse_rules(ports: Dictionary, scopes: Dictionary, edges: Array, obligations: Array) -> bool:
	if ports.is_empty() or ports.size() != scopes.size():
		return fail("invalid_rule")
	for key in ports:
		var port: Variant = ports[key]
		var scope: Variant = scopes.get(key)
		if not name_valid(key) or not port is Dictionary or not scope is Dictionary or not parse_rule(key, port, scope):
			return fail(error if not error.is_empty() else "invalid_rule")
	for edge in edges:
		if edge.kind == "port_binding" and not bind_port(edge):
			return false
	for obligation in obligations:
		if not obligation is Dictionary or not rules.has(obligation.get("rule")):
			return fail("invalid_reserve")
		var rule: Dictionary = rules[obligation.rule]
		var pin := address(obligation.get("pin"))
		if rule.targets.get(obligation.get("port"), {}).get("type") != "ReserveHandle" or pin.get("kind") != "reserve" \
				or not amount(obligation.get("minimum"), 1e12) or obligation.minimum <= 0 \
				or not amount(obligation.get("spend"), obligation.minimum):
			return fail("invalid_reserve")
		rule.reserves.append({"port": obligation.port, "address": pin, "minimum": obligation.minimum, "spend": obligation.spend})
	for rule in rules.values():
		if rule.bindings.size() != rule.targets.size():
			return fail("missing_port_binding")
		for port in rule.targets:
			if rule.targets[port].type == "ReserveHandle" and not rule.reserves.any(func(r): return r.port == port):
				return fail("unscoped_reserve")
	for node in nodes.values():
		if node.rule.is_empty():
			return fail("unscoped_node")
		for ops in node.operations.values():
			for op in ops:
				if op.ability not in ["form", "end", "charge", "handoff_world"] and not op.has("scope"):
					return fail("unscoped_operation")
	return true


func parse_rule(key: String, port: Dictionary, scope: Dictionary) -> bool:
	var completion: Variant = port.get("completion")
	if not nodes.has(port.get("entry")) or not port.get("processes") is Array or not port.get("inputs") is Dictionary \
			or not port.get("outputs") is Dictionary or not completion is Dictionary or not nodes.has(completion.get("node")) \
			or not nodes[completion.node].routes.any(func(e): return e.event == completion.get("event")):
		return fail("invalid_rule_ports")
	var selector: Variant = scope.get("filter")
	var collateral: Variant = scope.get("collateral")
	if not selector is Dictionary or not port.inputs.has(selector.get("input")) or not scope.get("mechanisms") is Array \
			or not scope.mechanisms.all(name_valid) or not collateral is Dictionary or collateral.get("direct_targets") != false \
			or collateral.get("mode") not in ["none", "physical_transfer"] or not scope.get("act") is Array:
		return fail("invalid_rule_scope")
	var targets: Dictionary = port.inputs.duplicate(true)
	for input in targets.values():
		if not input is Dictionary or (input.get("type") not in PORTS and not (fluid and input.get("type") in ["FlowHandle", "MaterialHandle"])):
			return fail("invalid_port_type")
		if fluid and ((input.type in ["FlowHandle", "MaterialHandle"] and input.size() != 4) or (input.type == "Locus" and input.size() != 1)):
			return fail("invalid_flow_signature")
	var bound_type: String = targets[selector.input].type
	var radius: Variant = selector.get("radius_m")
	var selection_type: String = selector.get("target_type", "")
	if radius != null:
		if selector.get("mode") != "acquire" or selector.get("control") != "claimable" or bound_type != "Locus" \
				or selection_type != "BodySet" or not amount(radius, limits.extent_m) or radius <= 0:
			return fail("invalid_acquisition")
	elif selector.get("mode") != "bound" or selector.get("control") != "checked_binding" or bound_type != selection_type:
		return fail("invalid_selection")
	var media: Variant = selector.get("media")
	var excluded: Variant = selector.get("excluded_media")
	var tags: Variant = selector.get("tags_all")
	if (media != null and (not media is Array or not media.all(name_valid))) \
			or not excluded is Array or not excluded.all(name_valid) or not tags is Array or not tags.all(name_valid):
		return fail("invalid_selector")
	var predicate := {}
	if media != null:
		predicate.medium_profile = media
	if not tags.is_empty():
		predicate.tags = tags
	var filter := Gravity.TargetSelector.parse(predicate)
	if not filter:
		return fail("invalid_selector")
	var members := {}
	for id in port.processes:
		if not nodes.has(id) or not nodes[id].rule.is_empty():
			return fail("ambiguous_rule_scope")
		members[id] = true
		nodes[id].rule = key
	if not members.has(port.entry) or not members.has(completion.node):
		return fail("invalid_rule_members")
	var reachable := {port.entry: true}
	for id in order:
		if not reachable.has(id) or not members.has(id):
			continue
		for edge in nodes[id].routes:
			if members.has(edge.to):
				reachable[edge.to] = true
	if reachable.size() != members.size():
		return fail("unreachable_rule_member")
	var solidifies_body := false
	for ops_list: Array in nodes[port.entry].operations.values():
		for op: Dictionary in ops_list:
			if op.get("ability") == "solidify" and op.get("subject", {}).get("spatial", {}).get("carrier") == "Body":
				solidifies_body = true
				break
	var outputs := {}
	for output in port.outputs:
		var spec: Variant = port.outputs[output]
		if not spec is Dictionary or not targets.has(spec.get("from_input")) or spec.get("value") not in ["filtered", "input"]:
			return fail("invalid_output")
		var filtered: bool = spec.value == "filtered"
		var expected_out: String = selection_type if filtered else String(targets[spec.from_input].type)
		if filtered and solidifies_body and spec.get("type") == "BodySet":
			expected_out = "BodySet"
		if (filtered and spec.from_input != selector.input) or spec.get("type") != expected_out:
			return fail("invalid_output_type")
		outputs[output] = spec
	var rule := {"key": key, "entry": port.entry, "completion": [completion.node, completion.event], "members": members,
		"bindings": {}, "targets": targets, "outputs": outputs, "input": selector.input, "filter": filter,
		"predicate": predicate, "radius": radius, "excluded": excluded, "collateral": collateral.mode,
		"selection_type": selection_type, "mechanisms": scope.mechanisms, "reserves": [], "inputs_live": {},
		"outputs_live": {}, "selected": {}, "tickets": {}, "references": [], "occupied": false,
		"cast_aim": {}, "enter_aim": {}, "reserve_floors": {}}
	rules[key] = rule
	for act in scope.act:
		if not bind_act(rule, act):
			return false
	return true


func bind_act(rule: Dictionary, act: Variant) -> bool:
	if not act is Dictionary or not rule.members.has(act.get("node")) or act.get("phase") not in PHASES \
			or act.get("filter_input") != rule.input:
		return fail("invalid_act_address")
	var ops: Array = nodes[act.node].operations[act.phase]
	if not integer(act.get("index"), ops.size() - 1):
		return fail("invalid_act_address")
	var op: Dictionary = ops[int(act.index)]
	var aim: Variant = act.get("aim_port")
	if op.has("scope") or (aim != null) != (op.get("axis") == "aim") \
			or (aim != null and (rule.targets.get(aim, {}).get("type") != "Locus" \
			or act.get("aim_binding") not in ["cast", "enter", "live"])):
		return fail("invalid_aim")
	var alias: Variant = act.get("external_alias")
	if alias != null and (not alias is Dictionary or alias.get("symbol") != op.target or alias.get("port") != rule.input \
			or alias.get("form") != "bind_existing" or alias.get("end") != "close_local_binding" or not alias.get("endpoints") is Dictionary):
		return fail("invalid_alias")
	if op.ability == "project" and (rule.selection_type != "BodySet" or alias == null or op.subject.get("kind") != "Material"):
		return fail("unpriced_projection")
	if op.ability == "fracture":
		if op.subject.get("kind") != "Material" or op.subject.get("spatial", {}).get("carrier") != "Body":
			return fail("invalid_fracture_subject")
		if alias == null:
			var handed_off: bool = nodes[act.node].parents.any(func(edge):
				if edge.event not in ["contact", "release"] or op.target not in edge.handoff:
					return false
				return nodes[edge.from].operations.enter.any(func(source):
					return source.ability == "solidify" and source.target == op.target))
			if rule.selection_type != "Locus" or not handed_off:
				return fail("invalid_fracture_handoff")
		elif rule.selection_type != "BodySet":
			return fail("invalid_fracture_selection")
	if rule.selection_type == "FieldHandle" and op.ability == "accelerate" and alias == null:
		return fail("invalid_field_alias")
	if rule.radius != null and op.ability == "accelerate":
		var geometry: Dictionary = op.subject.get("spatial", {}).get("geometry", {})
		var reach := float(geometry.get("extent_m", geometry.get("radius_m", 0)))
		if fluid and op.has("motion"): reach = FlowAdmission._reach(geometry)
		if rule.radius > reach+.0000005:
			return fail("unpriced_acquisition")
	op.scope = act.duplicate()
	op.scope.aim_input = aim
	if not rule.has("anchor"):
		rule.anchor = op.subject.get("spatial", {}).get("reference", {}).get("anchor", "")
	return true


func bind_port(edge: Dictionary) -> bool:
	var to: Variant = edge.get("to")
	var source: Variant = edge.get("from")
	if not to is Dictionary or not source is Dictionary or not rules.has(to.get("rule")):
		return fail("invalid_port_binding")
	var rule: Dictionary = rules[to.rule]
	var port: Variant = to.get("port")
	if to.get("node") != rule.entry or not rule.targets.has(port) or rule.bindings.has(port) \
			or edge.get("type") != rule.targets[port].type:
		return fail("invalid_port_binding")
	var binding := address(source)
	if source.get("kind") == "output":
		var producer: Dictionary = rules.get(source.get("rule"), {})
		if producer.is_empty() or producer.completion != [source.get("node"), source.get("event")] \
				or producer.outputs.get(source.get("port"), {}).get("type") != edge.type \
				or not nodes[rule.entry].parents.any(func(e): return e.from == source.node and e.event == source.event):
			return fail("unbound_dependency")
		binding = {"clause": source.rule, "port": source.port}
	elif source.get("kind") == "knot":
		var pin := address(source.get("pin"))
		if pin.is_empty() or not name_valid(source.get("name")):
			return fail("invalid_knot_pin")
		binding = {"kind": "knot", "key": source.name, "pin": pin}
		if not pin.has("xyz"):
			rule.targets[port].address = pin
	elif binding.is_empty():
		return fail("invalid_port_source")
	if not binding.has("clause"):
		var declared_pin: Dictionary = binding.pin if binding.get("kind") == "knot" else binding
		if _address_type(declared_pin) != edge.type:
			return fail("invalid_port_address_type")
	rule.bindings[port] = binding
	return true


static func _address_type(pin: Dictionary) -> String:
	if pin.get("kind") == "flow":
		return {"handle": "FlowHandle", "material": "MaterialHandle"}.get(pin.get("view"), "")
	if pin.has("xyz") or pin.get("view") == "position":
		return "Locus" if pin.get("kind") != "reserve" else ""
	if pin.get("view") == "members":
		return "BodySet" if pin.get("kind") in ["body_set", "field", "relation"] else ""
	match pin.get("kind"):
		"world", "body_set": return "BodySet"
		"field": return "FieldHandle"
		"relation": return "RelationHandle"
		"reserve": return "ReserveHandle"
	return ""


func fail(why: String) -> bool:
	error = why
	return false


static func address(source: Variant) -> Dictionary:
	if not source is Dictionary:
		return {}
	if source.get("kind") == "locus":
		var xyz: Variant = source.get("xyz_m")
		if xyz is Array and xyz.size() == 3 and xyz.all(func(v): return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(v)):
			return {"xyz": Vector3(xyz[0], xyz[1], xyz[2])}
		return {}
	if source.get("kind") == "world_handle" and source.get("namespace") in ["world", "body_set", "field", "relation", "reserve", "flow"] \
			and name_valid(source.get("id")) and (source.get("view") in ["position", "members", "handle"] \
			or (source.namespace == "flow" and source.get("view") == "material")):
		var value: Variant = source.get("generation")
		if value is String and value.is_valid_int() and int(value) > 0 and str(int(value)) == value:
			return {"kind": source.namespace, "key": source.id, "generation": int(value), "view": source.view}
	return {}


static func name_valid(value: Variant) -> bool:
	return (value is String or value is StringName) and not String(value).is_empty()


static func amount(value: Variant, ceiling: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value) and value >= 0 and value <= ceiling


static func integer(value: Variant, ceiling: int) -> bool:
	return amount(value, ceiling) and int(value) == value


static func index(rows: Array) -> Dictionary:
	var result := {}
	for row in rows:
		if not row is Dictionary or not name_valid(row.get("id")) or result.has(row.id):
			return {}
		result[row.id] = row
	return result
