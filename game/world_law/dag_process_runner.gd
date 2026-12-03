class_name DAGProcessRunner
extends Node
## Executes the JSON form of ClauseLinker's AdmittedCast. Tuple pairs serialize
## as arrays and frozensets as arrays. The recipe, quote and RulePlan records
## retain the compiler's field names. Only scoped, admitted operations execute.
const Ledger = preload("res://world_law/world_ledger.gd")
const Gravity = preload("res://world_law/proxies/pure_gravity_well_proxy.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const PORTS := ["Locus", "BodySet", "FieldHandle", "RelationHandle", "ReserveHandle"]
const PHASES := ["enter", "active", "repeat", "exit"]
const EVENTS := ["timeout", "ready", "release"]
const MICRO := 1_000_000.0

var error := ""
var running := false
var _book: Ledger
var _queue: ChannelReceipt.TickQueue
var _cast := ""
var _actor: String
var _mana_id: String
var _upfront: int
var _paid_upfront := false
var _operation := 0
var _units: Dictionary
var _limits: Dictionary
var _scale: float
var _nodes: Dictionary
var _rules: Dictionary
var _order: Array[String]
var _field_pins: Dictionary
var _owned_handles: Array[Dictionary]


func start(book: Ledger, cast_id: String, actor: String, admitted: Dictionary,
		mana_id: String, queue: ChannelReceipt.TickQueue) -> bool:
	if not _cast.is_empty() or not book or not queue or cast_id.is_empty() or actor.is_empty():
		return _fail("invalid_cast")
	var mana := book.account(mana_id)
	if not mana or mana.unit != "mana":
		return _fail("invalid_mana_account")
	_book = book
	_queue = queue
	_actor = actor
	_mana_id = mana_id
	_nodes.clear()
	_rules.clear()
	_order.clear()
	if not _parse(admitted.duplicate(true)):
		return false
	if not book.claim_cast(cast_id):
		return _fail("duplicate_cast")
	_cast = cast_id
	error = ""
	running = true
	return true


func state(node_id: String) -> String:
	return _nodes.get(node_id, {}).get("state", "")


func reason(node_id: String) -> String:
	return _nodes.get(node_id, {}).get("reason", "")


func output(rule_key: String, port: String) -> Dictionary:
	return _rules.get(rule_key, {}).get("outputs_live", {}).get(port, {}).duplicate(true)


func field_address(declaration: String) -> Dictionary:
	return _field_pins.get(declaration, {}).duplicate()


## Animation or input may signal a declared event. Physics steps settle it.
func notify(node_id: String, event: String) -> bool:
	if not running or state(node_id) != "active" or event not in ["ready", "release"] \
			or not _nodes[node_id].edges.has(event) or not _nodes[node_id].event.is_empty():
		return false
	_nodes[node_id].event = event
	return true


func cancel(why := "interrupted") -> void:
	if not running:
		return
	for id in _order:
		if state(id) in ["pending", "active"]:
			_abort(_nodes[id], why)
	_finish()


func _exit_tree() -> void:
	cancel("runner_removed")


func _parse(admitted: Dictionary) -> bool:
	var recipe: Variant = admitted.get("admission_recipe")
	var rules: Variant = admitted.get("rules")
	var quote: Variant = admitted.get("quote")
	if admitted.get("version", "0.5") != "0.5" or not recipe is Dictionary or not rules is Array \
			or rules.is_empty() or not quote is Dictionary or not quote.get("rates") is Dictionary:
		return _fail("invalid_admitted_cast")
	var tariff: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/magic_v0_3/tariff.json"))
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/magic_v0_3/registry.json"))
	_limits = registry.limits
	_units = tariff.world_units
	_scale = tariff.scale.get(recipe.get("scale"), 0)
	if _scale <= 0.0 or not _amount(quote.get("upfront_mana"), _limits.mana_upfront):
		return _fail("invalid_tariff")
	_upfront = roundi(quote.upfront_mana * MICRO)
	var graph: Variant = recipe.get("Processes")
	var contracts := _index(recipe.get("Contracts"))
	var subjects := _index(recipe.get("Subjects"))
	var concepts := _index(recipe.get("Concepts"))
	if not graph is Dictionary or not graph.get("entry") is Array or not graph.get("nodes") is Array \
			or graph.entry.is_empty() or graph.entry.size() > _limits.entry or graph.nodes.is_empty() \
			or graph.nodes.size() > _limits.nodes or contracts.is_empty():
		return _fail("invalid_graph")
	for row in graph.nodes:
		if not row is Dictionary or not _name(row.get("id")) or _nodes.has(row.id) \
				or not contracts.has(row.get("contract")) or row.get("join") not in ["all", "any"]:
			return _fail("invalid_node")
		var contract: Dictionary = contracts[row.contract]
		var rate: Variant = quote.rates.get(row.id)
		if contract.get("provider") != "@caster" or not _amount(contract.get("max_s"), _limits.duration_s) \
				or contract.max_s <= 0.0 or not _amount(rate, _limits.mana_per_s):
			return _fail("invalid_node_budget")
		if not row.get("on") is Array or row.on.is_empty():
			return _fail("invalid_transition")
		var edges := {}
		for edge in row.on:
			if not edge is Dictionary or edge.get("event") not in EVENTS or edge.get("when") != "always" \
					or not edge.get("to") is Array or not edge.get("handoff", []).is_empty() or edges.has(edge.event):
				return _fail("unsupported_transition")
			edges[edge.event] = edge.to.duplicate()
		var operations := {}
		var repeated: Variant = row.get("repeat", {})
		if not repeated is Dictionary:
			return _fail("invalid_repeat")
		if not repeated.is_empty() and (not _generation(repeated.get("times")) or repeated.times > _limits.repeats \
				or not _amount(repeated.get("interval_s"), _limits.duration_s) or repeated.interval_s <= 0.0):
			return _fail("invalid_repeat")
		for phase in PHASES:
			var ops: Variant = repeated.get("actions", []) if phase == "repeat" else row.get(phase, [])
			if not ops is Array:
				return _fail("invalid_operation")
			operations[phase] = []
			for op in ops:
				if not op is Dictionary or not subjects.has(op.get("target")) \
						or op.get("ability") not in ["form", "end", "accelerate", "project"]:
					return _fail("unsupported_operation")
				if op.ability in ["accelerate", "project"] and (op.get("op") != "Drive" \
						or op.get("axis") not in ["up", "down", "radial_in", "radial_out", "tangential", "aim"]):
					return _fail("invalid_drive")
				var descriptor: Dictionary = op.duplicate()
				descriptor.subject = subjects[op.target]
				var concept: Variant = concepts.get(descriptor.subject.get("concept"), {})
				descriptor.signature = concept.get("nature", "")
				operations[phase].append(descriptor)
		_nodes[row.id] = {"id": row.id, "join": row.join, "edges": edges, "parents": [],
			"duration": float(contract.max_s), "rate": float(rate), "repeat": repeated, "repeats": 0,
			"operations": operations, "state": "pending", "event": "", "done_event": "", "elapsed": 0.0,
			"rule": "", "fields": []}
	if not _topology(graph.entry):
		return false
	if not _parse_rules(rules):
		return false
	return true


func _topology(entries: Array) -> bool:
	for id in _nodes:
		var node: Dictionary = _nodes[id]
		for event in node.edges:
			var seen := {}
			for next in node.edges[event]:
				if not _nodes.has(next) or seen.has(next):
					return _fail("invalid_dependency")
				seen[next] = true
				_nodes[next].parents.append({"node": id, "event": event})
	var remaining := _nodes.keys()
	remaining.sort()
	var roots: Array[String] = []
	for id in remaining:
		if _nodes[id].parents.is_empty():
			roots.append(id)
	var declared := entries.duplicate()
	declared.sort()
	if declared != Array(roots):
		return _fail("invalid_graph_entries")
	while not remaining.is_empty():
		var ready: Array[String] = []
		for id in remaining:
			var blocked := false
			for edge in _nodes[id].parents:
				blocked = blocked or edge.node not in _order
			if not blocked:
				ready.append(id)
		if ready.is_empty():
			return _fail("cyclic_dependency")
		for id in ready:
			_order.append(id)
			remaining.erase(id)
	return true


func _parse_rules(rows: Array) -> bool:
	for row in rows:
		if not row is Dictionary or not _name(row.get("key")) or _rules.has(row.key) \
				or not _nodes.has(row.get("entry")) or row.get("collateral") not in ["none", "physical_transfer"] \
				or not row.get("completion") is Array or row.completion.size() != 2 \
				or not _nodes.has(row.completion[0]) or not _nodes[row.completion[0]].edges.has(row.completion[1]) \
				or not row.get("act") is Array or not row.get("reserves") is Array:
			return _fail("invalid_rule")
		var bindings := _pairs(row.get("bindings"))
		var targets := _pairs(row.get("targets"))
		var outputs := _pairs(row.get("outputs"))
		var selector: Variant = row.get("selector")
		var selected: Variant = row.get("selected")
		if bindings.is_empty() or bindings.size() != targets.size() or not selector is Dictionary \
				or not selected is Dictionary or not targets.has(selector.get("input")):
			return _fail("invalid_ports")
		for port in bindings:
			if not bindings[port] is Dictionary or not targets.get(port) is Dictionary or targets[port].get("type") not in PORTS:
				return _fail("invalid_port_type")
		for src in outputs.values():
			if not targets.has(src):
				return _fail("invalid_output")
		var radius: Variant = selector.get("radius_m")
		var target_type: String = targets[selector.input].type
		if radius != null and (not _amount(radius, _limits.extent_m) or radius <= 0.0 or target_type != "Locus"):
			return _fail("invalid_acquisition")
		var selected_type := "BodySet" if radius != null else target_type
		if selected.get("type") != selected_type or not selected.get("bodies") is Array:
			return _fail("invalid_selection")
		var media: Variant = selector.get("media")
		var excludes: Variant = selector.get("excluded_media", [])
		var tags: Variant = selector.get("tags_all", [])
		if (media != null and not media is Array) or not excludes is Array or not tags is Array \
				or (selected_type not in ["BodySet", "FieldHandle"] and (media != null or not excludes.is_empty() or not tags.is_empty())):
			return _fail("invalid_selector")
		var predicate := {}
		if media != null:
			predicate.medium_profile = media
		if not tags.is_empty():
			predicate.tags = tags
		var filter := Gravity.TargetSelector.parse(predicate)
		if not filter:
			return _fail("invalid_selector")
		var allowed := {}
		for body in selected.bodies:
			if not body is Dictionary or not _name(body.get("key")) or not _generation(body.get("generation")) or allowed.has(body.key):
				return _fail("invalid_selected_body")
			allowed[body.key] = int(body.generation)
		if allowed.size() > _limits.targets or (selected_type == "BodySet" and allowed.is_empty()):
			return _fail("invalid_selection_size")
		var completion: String = row.completion[0]
		var todo: Array = [row.entry]
		var members := {}
		while not todo.is_empty():
			var local: String = todo.pop_back()
			if members.has(local):
				continue
			if not _nodes[local].rule.is_empty():
				return _fail("ambiguous_rule_scope")
			members[local] = true
			_nodes[local].rule = row.key
			if local != completion:
				for successors in _nodes[local].edges.values():
					todo.append_array(successors)
		if not members.has(completion):
			return _fail("unreachable_completion")
		var rule := {"key": row.key, "entry": row.entry, "completion": row.completion, "members": members,
			"bindings": bindings, "targets": targets, "outputs": outputs, "input": selector.input, "filter": filter,
			"radius": radius, "excluded": excludes, "admitted_bodies": allowed, "collateral": row.collateral,
			"selection_type": selected_type, "signature": selected.get("signature"),
			"reserves": row.reserves, "inputs_live": {}, "outputs_live": {}, "selected": {}, "tickets": {},
			"references": [], "occupied": false, "cast_aim": {}, "enter_aim": {}, "reserve_floors": {}}
		_rules[row.key] = rule
		for obligation in row.reserves:
			if not obligation is Dictionary or not targets.has(obligation.get("port")) \
					or targets[obligation.port].type != "ReserveHandle" or not obligation.get("address") is Dictionary \
					or not _amount(obligation.get("minimum"), 1e12) or not _amount(obligation.get("spend"), obligation.minimum) \
					or obligation.minimum <= 0:
				return _fail("invalid_reserve")
		for act in row.act:
			if not _bind_act(rule, act):
				return false
	for node in _nodes.values():
		if node.rule.is_empty():
			return _fail("unscoped_node")
		for ops in node.operations.values():
			for op in ops:
				if op.ability in ["accelerate", "project"] and not op.has("scope"):
					return _fail("unscoped_operation")
	for rule in _rules.values():
		for port in rule.bindings:
			var binding: Dictionary = rule.bindings[port]
			if binding.has("clause"):
				if not _rules.has(binding.clause) or not _rules[binding.clause].outputs.has(binding.get("port")):
					return _fail("unknown_output")
				var producer: Dictionary = _rules[binding.clause]
				var src: String = producer.outputs[binding.port]
				var typ: String = producer.selection_type if src == producer.input else producer.targets[src].type
				if typ != rule.targets[port].type or _nodes[rule.entry].join != "all" \
						or rule.entry not in _nodes[producer.completion[0]].edges[producer.completion[1]]:
					return _fail("unbound_dependency")
		for port in rule.targets:
			if rule.targets[port].type == "ReserveHandle" and not rule.reserves.any(func(r): return r.port == port):
				return _fail("unscoped_reserve")
	return true


func _bind_act(rule: Dictionary, act: Variant) -> bool:
	if not act is Dictionary or not rule.members.has(act.get("process")) or act.get("phase") not in PHASES \
			or not _generation(act.get("index")) or act.get("selector_input") != rule.input:
		return _fail("invalid_act_address")
	var ops: Array = _nodes[act.process].operations[act.phase]
	if act.index >= ops.size():
		return _fail("invalid_act_address")
	var op: Dictionary = ops[int(act.index)]
	if op.ability not in ["accelerate", "project"] or op.has("scope"):
		return _fail("invalid_act")
	var alias: Variant = act.get("external_alias")
	var aim: Variant = act.get("aim_input")
	if (aim != null) != (op.axis == "aim") or (aim != null and (not rule.targets.has(aim) \
			or rule.targets[aim].type != "Locus" or act.get("aim_binding") not in ["cast", "enter", "live"])):
		return _fail("invalid_aim")
	if op.ability == "project":
		if rule.selection_type != "BodySet" or alias != op.target or op.subject.kind != "Material" \
				or rule.admitted_bodies.size() > int(op.subject.get("spatial", {}).get("geometry", {}).get("bodies", 0)):
			return _fail("unpriced_projection")
	elif rule.selection_type == "FieldHandle":
		if alias != op.target or op.signature != rule.signature:
			return _fail("invalid_field_alias")
	elif rule.selection_type != "BodySet" or alias != null or op.subject.kind != "Field":
		return _fail("unsupported_act_target")
	if rule.radius != null and (op.subject.get("spatial", {}).get("geometry", {}).get("shape") != "sphere" \
			or rule.radius > op.subject.spatial.geometry.extent_m):
		return _fail("unpriced_acquisition")
	op.scope = act.duplicate(true)
	if aim != null and act.aim_binding == "cast":
		var cast_target := _resolve(rule.bindings[aim], "Locus")
		if cast_target.is_empty():
			return _fail("invalid_cast_locus")
		rule.cast_aim[aim] = cast_target
	return true


func _physics_process(dt: float) -> void:
	if not running or not is_finite(dt) or dt <= 0.0:
		return
	var pending := false
	for id in _order:
		var node: Dictionary = _nodes[id]
		if node.state == "pending":
			var readiness := _readiness(node)
			if readiness < 0:
				_abort(node, "upstream_aborted")
			elif readiness > 0:
				_enter(node)
		elif node.state == "active":
			_step(node, dt)
		pending = pending or node.state in ["pending", "active"]
	if not pending:
		_finish()


func _readiness(node: Dictionary) -> int:
	if node.parents.is_empty():
		return 1
	var met := 0
	var impossible := 0
	for edge in node.parents:
		var upstream: Dictionary = _nodes[edge.node]
		if upstream.state == "completed" and upstream.done_event == edge.event:
			met += 1
		elif upstream.state in ["completed", "aborted"]:
			impossible += 1
	if node.join == "all":
		return -1 if impossible else int(met == node.parents.size())
	if met:
		return 1
	return -1 if impossible == node.parents.size() else 0


func _enter(node: Dictionary) -> void:
	var rule: Dictionary = _rules[node.rule]
	var charges := {}
	if not _paid_upfront and _upfront > 0:
		charges[_mana_id] = _upfront
	if node.id == rule.entry:
		var failure := _bind_live(rule, charges)
		if not failure.is_empty():
			_abort(node, failure)
			return
	elif not rule.occupied:
		_abort(node, "rule_inactive")
		return
	var issue := _guard(rule)
	if issue.is_empty():
		for ops in node.operations.values():
			for op in ops:
				var scope: Dictionary = op.get("scope", {})
				if scope.get("aim_binding") == "enter" and _aim(rule, scope.aim_input, "enter").is_empty():
					issue = "stale_aim"
	var actions := _plan_actions(node, rule, ["enter"], 0.0)
	if not issue.is_empty() or actions.has("error"):
		_abort(node, issue if not issue.is_empty() else actions.error)
		return
	if not _form_fields(node, rule):
		_abort(node, "field_custody_conflict")
		return
	if not _spend(node.id, charges):
		_abort(node, "reserve_depleted")
		return
	_paid_upfront = true
	node.state = "active"
	_apply(node, rule, actions.jobs)


func _bind_live(rule: Dictionary, charges: Dictionary) -> String:
	for port in rule.bindings:
		var binding: Dictionary = rule.bindings[port]
		var typ: String = rule.targets[port].type
		var target: Dictionary
		if binding.has("clause"):
			target = output(binding.clause, binding.port)
			var issue := _guard_target(target)
			if not issue.is_empty():
				return issue
		elif rule.cast_aim.has(port):
			target = rule.cast_aim[port]
		else:
			target = _resolve(binding, typ)
		if target.get("type") != typ:
			return "stale_or_uncontrolled_input"
		# A live Knot must still resolve the generation priced by the compiler.
		var admitted_pin: Variant = rule.targets[port].get("address")
		if not binding.has("clause") and admitted_pin != null and not _same_pin(target.get("pin"), admitted_pin):
			return "stale_input_generation"
		rule.inputs_live[port] = target
		var pin: Dictionary = target.get("pin", {})
		if Ledger.HANDLE_TYPES.has(pin.get("kind")):
			if not _book.retain_handle(pin, _actor, _holder(rule)):
				return "stale_handle"
			rule.references.append(pin)
	var minima := {}
	for obligation in rule.reserves:
		var reserve: Dictionary = rule.inputs_live[obligation.port]
		if not _same_pin(reserve.get("pin"), obligation.address):
			return "stale_reserve"
		var id: String = reserve.pin.key
		minima[id] = maxi(minima.get(id, 0), roundi(obligation.minimum * MICRO))
		charges[id] = charges.get(id, 0) + roundi(obligation.spend * MICRO)
	for id in minima:
		if _book.account(id).available_micro < maxi(minima[id], charges[id]):
			return "reserve_depleted"
		rule.reserve_floors[id] = maxi(0, minima[id] - charges[id])
	for id in charges:
		if _book.account(id).available_micro < charges[id]:
			return "reserve_depleted"
	var bound: Dictionary = rule.inputs_live[rule.input]
	var pins: Array = bound.get("bodies", [])
	if rule.radius != null:
		pins = []
		for id in rule.admitted_bodies:
			pins.append({"kind": "world", "key": id, "generation": rule.admitted_bodies[id], "view": "handle"})
	elif bound.type == "FieldHandle":
		var field := _book.live_handle(bound.pin, _actor)
		if not field or field.signature != rule.signature:
			return "stale_field"
		pins = field.members
	var expected := {}
	var selected: Array[Dictionary] = []
	for pin in pins:
		var body := _book.live_body(pin) as RigidBody3D
		if not body or body.freeze or not _eligible(rule, pin, body):
			if rule.radius != null or bound.get("tickets", {}).has(pin.key):
				return "selection_lost"
			continue
		if rule.radius != null and body.global_position.distance_to(bound.position) > rule.radius:
			return "selection_out_of_range"
		var ticket := _book.control_ticket(pin.key)
		if rule.radius != null and not ticket.is_empty():
			return "control_required"
		if rule.radius == null and (ticket.get("actor") != _actor or \
				(bound.has("tickets") and bound.tickets.get(pin.key) != ticket)):
			return "control_revoked"
		expected[pin.key] = ticket
		selected.append(pin.duplicate())
	if selected.is_empty() or selected.size() > _limits.targets:
		return "empty_selection"
	rule.tickets = _book.transfer_control(expected, _actor, _holder(rule))
	if rule.tickets.is_empty():
		return "control_required"
	rule.selected = {"type": rule.selection_type, "bodies": selected, "tickets": rule.tickets.duplicate(true)}
	if bound.has("position"):
		rule.selected.position = bound.position
	if bound.has("pin"):
		rule.selected.pin = bound.pin
	rule.occupied = true
	return ""


func _step(node: Dictionary, dt: float) -> void:
	var rule: Dictionary = _rules[node.rule]
	var issue := _guard(rule)
	if not issue.is_empty():
		_abort(node, issue)
		return
	if not node.event.is_empty():
		_complete(node, rule, node.event)
		return
	var step_dt := minf(dt, node.duration - node.elapsed)
	var elapsed: float = node.elapsed + step_dt
	var phases: Array[String] = ["active"]
	var repeat: Dictionary = node.repeat
	if not repeat.is_empty() and node.repeats < repeat.times \
			and elapsed + 1e-9 >= (node.repeats + 1) * repeat.interval_s:
		phases.append("repeat")
		node.repeats += 1
	var actions := _plan_actions(node, rule, phases, step_dt)
	if actions.has("error"):
		_abort(node, actions.error)
		return
	var due := roundi(node.rate * elapsed * MICRO) - roundi(node.rate * node.elapsed * MICRO)
	if due > 0 and not _spend(node.id, {_mana_id: due}):
		_abort(node, "reserve_depleted")
		return
	_apply(node, rule, actions.jobs)
	node.elapsed = elapsed
	if elapsed + 1e-9 >= node.duration:
		if node.edges.has("timeout"):
			_complete(node, rule, "timeout")
		else:
			_abort(node, "contract_timeout")


func _guard(rule: Dictionary) -> String:
	if not rule.occupied:
		return "rule_inactive"
	for target in rule.inputs_live.values():
		if target.type == "Locus":
			continue  # Aim binding controls when its locus is sampled.
		var pin: Dictionary = target.get("pin", {})
		if Ledger.HANDLE_TYPES.has(pin.get("kind")) and not _book.live_handle(pin, _actor):
			return "stale_handle"
	for id in rule.reserve_floors:
		if _book.account(id).available_micro < rule.reserve_floors[id]:
			return "reserve_depleted"
	for pin in rule.selected.bodies:
		var body := _book.live_body(pin) as RigidBody3D
		if not body or body.freeze:
			return "entity_destroyed"
		if _book.control_ticket(pin.key) != rule.tickets[pin.key]:
			return "control_revoked"
		if not _eligible(rule, pin, body):
			return "selection_lost"
		if rule.radius != null and body.global_position.distance_to(rule.selected.position) > rule.radius:
			return "selection_out_of_range"
	return ""


func _guard_target(target: Dictionary) -> String:
	if target.is_empty():
		return "upstream_output_missing"
	var handle_pin: Dictionary = target.get("pin", {})
	if Ledger.HANDLE_TYPES.has(handle_pin.get("kind")) and not _book.live_handle(handle_pin, _actor):
		return "stale_handle"
	for pin in target.get("bodies", []):
		if not _book.live_body(pin):
			return "entity_destroyed"
		if target.has("tickets") and _book.control_ticket(pin.key) != target.tickets.get(pin.key):
			return "control_revoked"
	return ""


func _eligible(rule: Dictionary, pin: Dictionary, body: RigidBody3D) -> bool:
	if rule.selection_type == "BodySet" and rule.admitted_bodies.get(pin.key) != pin.generation:
		return false
	var record := _book.world(pin.key)
	if record.components.get("medium_profile", "") in rule.excluded:
		return false
	if not record.components.has("medium_profile"):
		for lot_id in record.content.lot:
			if _book.lot_origin(lot_id).get("medium_profile") in rule.excluded:
				return false
	return rule.filter.allows(_book, body, record)


func _resolve(binding: Dictionary, expected: String) -> Dictionary:
	if binding.has("xyz"):
		var xyz: Variant = binding.xyz
		if xyz is Array and xyz.size() == 3 and xyz.all(func(v): return _amount(absf(float(v)), 1e9) if typeof(v) in [TYPE_FLOAT, TYPE_INT] else false):
			xyz = Vector3(xyz[0], xyz[1], xyz[2])
		return {"type": "Locus", "position": xyz} if expected == "Locus" and xyz is Vector3 and xyz.is_finite() else {}
	var pin := binding
	if pin.get("kind") == "knot":
		if not _name(pin.get("key")) or pin.get("generation") != null or pin.get("view", "handle") != "handle":
			return {}
		pin = _book.knot(pin.key)
		if pin.has("xyz"):
			return _resolve(pin, expected)
	if not _name(pin.get("key")) or not _generation(pin.get("generation")) \
			or (pin.get("kind") != "world" and not Ledger.HANDLE_TYPES.has(pin.get("kind"))) \
			or pin.get("view") not in ["handle", "position", "members"]:
		return {}
	if pin.kind == "world":
		var body := _book.live_body(pin)
		if not body:
			return {}
		if pin.view == "position" and expected == "Locus":
			return {"type": "Locus", "position": body.global_position, "pin": pin}
		if pin.view == "handle" and expected == "BodySet" and _book.control_ticket(pin.key).get("actor") == _actor:
			return {"type": "BodySet", "bodies": [pin], "pin": pin}
		return {}
	var handle := _book.live_handle(pin, _actor)
	if not handle:
		return {}
	if pin.view == "position":
		return {"type": "Locus", "position": handle.position, "pin": pin} \
			if expected == "Locus" and handle.position is Vector3 and handle.kind != "reserve" else {}
	if pin.view == "members" or handle.kind == "body_set":
		if expected != "BodySet" or handle.kind == "reserve" or handle.members.is_empty():
			return {}
		for member in handle.members:
			if not _book.live_body(member) or _book.control_ticket(member.key).get("actor") != _actor:
				return {}
		return {"type": "BodySet", "bodies": handle.members.duplicate(true), "pin": pin}
	var typ: String = Ledger.HANDLE_TYPES[handle.kind]
	if typ != expected:
		return {}
	var target := {"type": typ, "pin": pin}
	if handle.position is Vector3:
		target.position = handle.position
	return target


func _plan_actions(node: Dictionary, rule: Dictionary, phases: Array[String], dt: float) -> Dictionary:
	var jobs: Array[Dictionary] = []
	for phase in phases:
		for op in node.operations[phase]:
			if not op.has("scope"):
				continue
			var locus: Variant = rule.selected.get("position")
			var act: Dictionary = op.scope
			var aim: Variant = act.get("aim_input")
			if aim != null:
				var current := _aim(rule, aim, act.aim_binding)
				if current.is_empty():
					return {"error": "stale_aim"}
				locus = current.position
			for pin in rule.selected.bodies:
				var body := _book.live_body(pin) as RigidBody3D
				var delta := Vector3.ZERO if locus == null else Vector3(locus) - body.global_position
				var axis := _axis(op.axis, delta)
				if op.ability == "project" and axis.is_zero_approx():
					return {"error": "zero_projection_axis"}
				var impulse := _scale * float(_units.project_impulse)
				if op.ability == "accelerate":
					# A vertical gravitation unit is one local g. The radial
					# unit is the frozen tariff's attraction acceleration.
					var acceleration := float(_units.acceleration) * _scale
					if op.axis in ["up", "down"]:
						acceleration *= Scales.G0_M_S2
					impulse = acceleration * body.mass * dt
				jobs.append({"body": body, "id": pin.key, "impulse": axis * impulse, "ability": op.ability})
	return {"jobs": jobs}


func _aim(rule: Dictionary, port: String, binding: String) -> Dictionary:
	if binding == "cast":
		return rule.cast_aim.get(port, {})
	if binding == "enter" and rule.enter_aim.has(port):
		return {"position": rule.enter_aim[port]}
	var address: Dictionary = rule.bindings[port]
	var target: Dictionary
	if address.has("clause"):
		target = rule.inputs_live[port]
	else:
		target = _resolve(address, "Locus")
	if target.is_empty() or (rule.targets[port].get("address") != null \
			and not _same_pin(target.get("pin"), rule.targets[port].address)):
		return {}
	if binding == "enter":
		rule.enter_aim[port] = target.position
	return target


func _apply(node: Dictionary, rule: Dictionary, jobs: Array) -> void:
	var serial := 0
	for job in jobs:
		if job.impulse.is_zero_approx():
			continue
		job.body.apply_central_impulse(job.impulse)
		serial += 1
		var receipt := ChannelReceipt.committed("%s/%s/%d/%d/%d" % [_cast, node.id, Engine.get_physics_frames(), _operation, serial],
			_cast, job.id, job.ability, "mechanical", {"position": job.body.global_position},
			{"process": node.id, "collateral": rule.collateral}, {"applied_impulse_Ns": job.impulse})
		receipt.account_refs.append(_mana_id)
		_queue.enqueue(receipt)
	_operation += 1


func _form_fields(node: Dictionary, rule: Dictionary) -> bool:
	for op in node.operations.enter:
		if op.ability != "form" or op.subject.kind != "Field" or rule.selection_type == "FieldHandle":
			continue
		var pin := _book.open_handle("field", _cast + "/" + op.target, _actor, rule.selected.bodies,
			rule.selected.get("position"), op.signature)
		if pin.is_empty():
			return false
		_field_pins[op.target] = pin
		node.fields.append(pin)
	return true


func _complete(node: Dictionary, rule: Dictionary, event: String) -> void:
	var actions := _plan_actions(node, rule, ["exit"], 0.0)
	if actions.has("error"):
		_abort(node, actions.error)
		return
	_apply(node, rule, actions.jobs)
	node.state = "completed"
	node.done_event = event
	_drop_fields(node)
	if [node.id, event] == rule.completion:
		for port in rule.outputs:
			var src: String = rule.outputs[port]
			var value: Dictionary = rule.selected.duplicate(true) if src == rule.input else rule.inputs_live[src].duplicate(true)
			if value.type == "BodySet":
				var pin := _book.open_handle("body_set", _cast + "/" + rule.key + "/" + port, _actor, value.bodies,
					value.get("position"))
				if not pin.is_empty():
					value.pin = pin
					_owned_handles.append(pin)
			rule.outputs_live[port] = value


func _abort(node: Dictionary, why: String) -> void:
	node.state = "aborted"
	node.reason = why
	_drop_fields(node)
	var rule: Dictionary = _rules[node.rule]
	_release_rule(rule)
	for id in rule.members:
		if _nodes[id].state in ["pending", "active"]:
			_nodes[id].state = "aborted"
			_nodes[id].reason = why
			_drop_fields(_nodes[id])


func _drop_fields(node: Dictionary) -> void:
	for pin in node.fields:
		_book.retire_handle(pin, _actor)
	node.fields.clear()


func _release_rule(rule: Dictionary) -> void:
	for id in rule.tickets:
		_book.revoke_control(id, rule.tickets[id])
	rule.tickets.clear()
	for pin in rule.references:
		_book.release_handle(pin, _holder(rule))
	rule.references.clear()
	rule.occupied = false


func _finish() -> void:
	for rule in _rules.values():
		_release_rule(rule)
	for pin in _owned_handles:
		_book.retire_handle(pin, _actor)
	running = false


func _holder(rule: Dictionary) -> String:
	return _cast + "/" + rule.key


func _spend(node_id: String, charges: Dictionary) -> bool:
	for id in charges.keys():
		if charges[id] == 0:
			charges.erase(id)
	if charges.is_empty():
		return true
	_operation += 1
	return _book.spend_runtime_batch("%s/%s/debit/%d" % [_cast, node_id, _operation], charges)


func _fail(why: String) -> bool:
	error = why
	return false


static func _axis(axis: String, delta: Vector3) -> Vector3:
	match axis:
		"up": return Vector3.UP
		"down": return Vector3.DOWN
		"radial_out": return -delta.normalized()
		"tangential": return delta.cross(Vector3.UP).normalized()
		_: return delta.normalized()


static func _name(value: Variant) -> bool:
	return value is String and not value.is_empty()


static func _amount(value: Variant, ceiling: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(value) and value >= 0 and value <= ceiling


static func _generation(value: Variant) -> bool:
	return _amount(value, 1e12) and int(value) == value


static func _same_pin(a: Variant, b: Variant) -> bool:
	return a is Dictionary and b is Dictionary and a.get("kind") == b.get("kind") \
		and a.get("key") == b.get("key") and a.get("view") == b.get("view") \
		and a.get("generation") == b.get("generation")


static func _index(rows: Variant) -> Dictionary:
	var result := {}
	if not rows is Array:
		return result
	for row in rows:
		if not row is Dictionary or not _name(row.get("id")) or result.has(row.id):
			return {}
		result[row.id] = row
	return result


static func _pairs(rows: Variant) -> Dictionary:
	var result := {}
	if not rows is Array:
		return result
	for pair in rows:
		if not pair is Array or pair.size() != 2 or not _name(pair[0]) or result.has(pair[0]):
			return {}
		result[pair[0]] = pair[1]
	return result
