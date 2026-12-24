class_name DAGProcessRunner
extends Node3D
## Executes a canonical admitted DAG against shared WorldLaw capabilities.
const Ledger = preload("res://world_law/world_ledger.gd")
const Graph = preload("res://world_law/runner_ops/admitted_graph.gd")
const Operators = preload("res://world_law/runner_ops/world_capabilities.gd")
const MotionOperations = preload("res://world_law/runner_ops/motion_operations.gd")
const MaterialProcess = preload("res://world_law/runner_ops/material_process.gd")
const MICRO := 1_000_000.0

var readout_bus: Object:
	set(value):
		readout_bus = value
		_subscribe_readout()
var ledger: Ledger:
	get: return _book
var cast_id: String:
	get: return _cast
var sustain_mode: String:
	get: return _graph.profile.sustain_mode if _graph else ""
var min_commit_s: float:
	get: return float(_graph.profile.get("min_commit_s", 0.0)) if _graph else 0.0
var max_channel_s: float:
	get: return float(_graph.profile.get("max_channel_s", 0.0)) if _graph else 0.0
var last_compression_release: Dictionary = {}
var _graph: Graph
var _ops: Operators
var _bindings: Dictionary
var _release_requested := ""
var _release_consumed := false
var _exit_reason := ""
var _started := false
var _spent_mana_micro := 0
var _budget_cap_micro := 0
var error := ""
var running := false
var _book: Ledger
var _queue: ChannelReceipt.TickQueue
var _cast := ""
var _phenomenon_id := ""
var _phenomenon_generation := 0
var phenomenon_id: String:
	get: return _phenomenon_id
var phenomenon_generation: int:
	get: return _phenomenon_generation
var _actor: String
var _mana_id: String
var _upfront: int
var _paid_upfront := false
var _operation := 0
var _flow_controls: Dictionary = {}
var _motion: MotionOperations
var _flow_span := 1.
var flow_span: float:
	get: return _flow_span


var _units: Dictionary
var _limits: Dictionary
var _scale := 1.0
var _nodes: Dictionary
var _rules: Dictionary
var _order: Array[String]
var _field_pins: Dictionary
var units: Dictionary:
	get: return _units
var optical: Dictionary
var _owned_handles: Array[Dictionary]
var _reserved_handoff_knots: Array[String] = []


## Choose a smaller local working volume once, before the first paid
## step. Never scales range, acceleration, duration, force limits or price.
func set_flow_span(fraction: float) -> bool:
	if not running or not _graph.fluid or _paid_upfront or not is_finite(fraction) \
			or fraction <= 0. or fraction > 1.:
		return false
	_flow_span = fraction
	return true


## Inputs can only reduce admitted capacity or reverse an authorised offset.
## Callers cannot supply a new operation, force, target, rate or duration.
func set_flow_input(rule: String, gain: float, bias := 0.) -> bool:
	if not running or not _graph.fluid or not _rules.has(rule) or not is_finite(gain) or not is_finite(bias) \
			or gain < 0. or gain > 1. or absf(bias) > 1.:
		return false
	# A Vector2 stores float32 in standard builds. Quantizing the valve
	# there can add or lose whole milligrams over a long metered draw.
	_flow_controls[rule] = {"gain": gain, "bias": bias}
	return true


## A host may expose its own movable pin. Never infer it from the
## recipe name or from which downstream field happens to be present.
func flow_outlet() -> String:
	if not _graph or not _graph.fluid: return ""
	for rule in _rules.values():
		for op in _nodes[rule.entry].operations.active:
			if op.has("outlet"):
				var binding: Dictionary = rule.bindings[op.outlet]
				return binding.get("pin", binding).key
	return ""


func flow_input(rule: String) -> Vector2:
	# Keep the vector view for spatial input. Billing uses the scalar.
	if not _flow_controls.has(rule): return Vector2(1., 0.)
	var control: Dictionary = _flow_controls[rule]
	return Vector2(control.gain, control.bias)


func start(book: Ledger, cast_id: String, actor: String, admitted: Dictionary,
		mana_id: String, queue: ChannelReceipt.TickQueue, runtime_bindings: Dictionary = {}) -> bool:
	if not _cast.is_empty() or not book or not queue or cast_id.is_empty() or actor.is_empty():
		return _fail("invalid_cast")
	var mana := book.account(mana_id)
	if not mana or mana.unit != "mana":
		return _fail("invalid_mana_account")
	_book = book
	_queue = queue
	_actor = actor
	_mana_id = mana_id
	_bindings = runtime_bindings.duplicate(true)
	if not _parse(admitted.duplicate(true)):
		return false
	if _graph.fluid and (admitted.get("actor") != actor or mana.available_micro < roundi(admitted.budget.minimum_start_mana * MICRO)):
		return _fail("flow_principal_or_budget")
	if _graph.fluid:
		# Fail before the first node can spend. Occupancy and authority
		# are checked again on entry and during each paid step.
		for rule: Dictionary in _rules.values():
			for port in rule.bindings:
				var spec: Dictionary = rule.targets[port]
				var live := _resolve_port(rule, port)
				if live.get("type") != spec.type: return _fail("stale_or_uncontrolled_input")
				if spec.type in ["FlowHandle", "MaterialHandle"]:
					var endpoint := book.live_handle(live.pin, actor)
					if not endpoint or endpoint.signature != spec.medium or endpoint.right != spec.right or endpoint.lot != spec.lot:
						return _fail("flow_signature_mismatch")
					if endpoint.right=="act" and _graph.fluid.timed:
						var domain = endpoint.endpoint.get_ref()
						var n: Dictionary = _nodes[rule.entry]
						var recipe: Dictionary = n.contract.process
						if (recipe.has("select") or recipe.has("selected_by")) and not domain.phase:
							return _fail("selection_unavailable")
						var route: String = recipe.get("via","volume")
						if route=="contact" and not is_instance_valid(domain.solids):
							return _fail("missing_contact_provider")
						var resolved: bool = recipe.get("frame","")=="front" or route!="volume"
						if not domain.quadrature and (rule.selection_type=="MaterialHandle" or resolved):
							n.refine = Operators.FlowOps.can_refine(n,_nodes)
							if resolved and not n.refine:
								return _fail("incompatible_transfer_resolution")
					if endpoint.right=="act" and not _nodes[rule.entry].get("refine",false) and not Operators.FlowOps.supported(endpoint.endpoint.get_ref(),_nodes[rule.entry].operations.active):
						return _fail("incompatible_transfer_resolution")
					if endpoint.right == "create":
						var op: Dictionary = _nodes[rule.entry].operations.active[0]
						var binding: Dictionary = rule.bindings[op.outlet]
						if (binding.get("kind") == "knot" and book.is_mutable_knot(binding.key)) \
								or not Operators.FlowOps.permitted(endpoint.endpoint.get_ref(), mana_id, binding.get("pin", binding)):
							return _fail("unauthorized_outlet")
	if not book.claim_cast(cast_id):
		return _fail("duplicate_cast")
	_cast = cast_id
	_phenomenon_id = String(_bindings.get("phenomenon_id", ""))
	_phenomenon_generation = int(_bindings.get("phenomenon_generation", 0))
	last_compression_release = {}
	_ops = Operators.new(self)
	if _rules.values().any(func(rule): return rule.has("regional")):
		_motion = MotionOperations.new(self)
	_started = not bool(_bindings.get("wait_for_beat", false))
	_reserved_handoff_knots.clear()
	if not _started:
		for rule: Dictionary in _rules.values():
			for binding: Dictionary in rule.bindings.values():
				if binding.get("kind") == "knot":
					var k_id := String(binding.get("key", ""))
					if _book.reserve_handoff_windup(k_id, _actor, 0.90) and k_id not in _reserved_handoff_knots:
						_reserved_handoff_knots.append(k_id)
	_release_requested = ""
	_exit_reason = ""
	error = ""
	running = true
	_subscribe_readout()
	publish_readout("cast_lifecycle", {"state": "started", "sustain_mode": _graph.profile.sustain_mode})
	return true


func reset() -> void:
	if running:
		cancel("reset")
	_cast = ""
	_phenomenon_id = ""
	_phenomenon_generation = 0
	_graph = null
	_motion = null
	_ops = null
	_nodes = {}
	_rules = {}
	_order = []
	_field_pins = {}
	_owned_handles = []
	_reserved_handoff_knots.clear()
	_spent_mana_micro = 0
	_budget_cap_micro = 0
	_paid_upfront = false
	_operation = 0
	_flow_controls.clear()
	_flow_span = 1.
	_release_requested = ""
	_exit_reason = ""
	_started = false
	error = ""
	last_compression_release = {}
	optical = {}
	_units = {}
	_limits = {}
	_scale = 1.0
	_book = null
	_queue = null
	_bindings = {}
	_actor = ""
	_mana_id = ""
	_upfront = 0


func support_status(rule_key: String) -> Dictionary:
	var owner = _rules.get(rule_key,{}).get("share")
	return owner.status() if owner else {}


func motion_readings() -> Array:
	return _motion.latest.duplicate(true) if _motion and running else []


func state(node_id: String) -> String:
	return _nodes.get(node_id, {}).get("state", "")


## Entry can bind a domain before the first active interval samples it.
## An input client can hold its initial reference until that interval,
## including a miss. No dependency on a hit or a nonzero receipt.
func has_active_interval() -> bool:
	for id in _order:
		if _nodes[id].elapsed > 0.: return true
	return false


## Normalized feedback from the ledger-backed meter, when a port has
## one. The observer must not refill, price or time the intervention.
func delivery_status(port: String) -> Dictionary:
	if not running or not _graph.fluid or not _rules.has(port): return {}
	var node: Dictionary = _nodes[_rules[port].entry]
	var limit: int = node.get("delivery_limit",0)
	if limit<=0: return {}
	return {"remaining":1.-float(node.get("released",0))/limit,"refused":node.delivery_refused}


## Inspector only. Return scalars, never a live provider or a material
## token. This is the admitted effort, not proof of a world transfer.
func process_status(rule_key: String) -> Dictionary:
	if not _graph or not _graph.fluid or not _graph.fluid.timed or not _rules.has(rule_key): return {}
	var item: Dictionary = _nodes[_rules[rule_key].entry]
	var op: Dictionary = item.operations.active[0]
	var action: String = op.ability
	if action=="exchange_heat": action = op.direction
	if action=="guide_velocity": action = op.mode
	var memory = item.get("memory")
	return {"state":item.state,"completion":item.get("done_event",""),"action":action,
		"via":item.contract.process.get("via","volume") if op.ability=="exchange_heat" else "",
		"fraction":item.get("flow_gain",0.) if item.state=="active" else 0.,
		"fired":memory.fired if memory else 0,"received_mg":memory.received if memory else 0,
		"selected_mg":memory.sample.get("mg",0) if memory else 0,
		"stopped":memory.stopped if memory else false,"charge_micro":item.get("step_paid_micro",0)}


func failure_reason() -> String:
	if not error.is_empty(): return error
	for id in _order:
		if state(id) == "aborted": return reason(id)
	return ""


func reason(node_id: String) -> String:
	return _nodes.get(node_id, {}).get("reason", "")


func output(rule_key: String, port: String) -> Dictionary:
	return _rules.get(rule_key, {}).get("outputs_live", {}).get(port, {}).duplicate(true)


func field_address(declaration: String) -> Dictionary:
	return _field_pins.get(declaration, {}).duplicate()


## Animation or input may signal a declared event. Physics steps settle it.
func notify(node_id: String, event: String) -> bool:
	if not running or (_graph.fluid and (_graph.fluid.timed or _graph.fluid.organized)) or state(node_id) != "active" or event in ["timeout", "interrupt", "contact"] \
			or not _has_event(_nodes[node_id], event) or not _nodes[node_id].event.is_empty():
		return false
	_nodes[node_id].event = event
	return true


func notify_beat(beat: StringName, payload := {}) -> void:
	if not running:
		return
	for key in ["aim_ground", "caster_origin", "heading", "locus", "override_loci"]:
		if payload.has(key):
			_bindings[key] = payload[key]
	match beat:
		&"commit", &"cast", &"release", &"channel_start", &"charge_start":
			_started = true
	if beat in [&"release", &"channel_end"]:
		request_release(String(payload.get("reason", "released")))
	elif beat == &"interrupt":
		cancel(String(payload.get("reason", "interrupted")))
	elif payload.has("node_id"):
		notify(String(payload.node_id), String(beat))


func request_release(why := "released") -> void:
	if running and _release_requested.is_empty():
		_release_requested = why
		_exit_reason = why


func cancel(why := "interrupted") -> void:
	if not running:
		return
	_exit_reason = why
	for k: String in _reserved_handoff_knots:
		if _book:
			_book.clear_knot(k)
	_reserved_handoff_knots.clear()
	for id in _order:
		if state(id) in ["pending", "active"]:
			_abort(_nodes[id], why)
	_finish()


func _exit_tree() -> void:
	cancel("runner_removed")


func _parse(dag: Dictionary) -> bool:
	_graph = Graph.new()
	if not _graph.decode(dag):
		return _fail(_graph.error)
	_nodes = _graph.nodes
	_rules = _graph.rules
	_order = _graph.order
	_limits = _graph.limits
	_units = _graph.units
	_scale = _graph.scale
	for node in _nodes.values():
		var rule: Dictionary = _rules[node.rule]
		for ops in node.operations.values():
			for op in ops:
				var act: Dictionary = op.get("scope", {})
				if act.get("aim_binding") != "cast" or rule.bindings[act.aim_input].has("clause"):
					continue
				var target := _resolve_port(rule, act.aim_input)
				if target.is_empty():
					return _fail("invalid_cast_locus")
				rule.cast_aim[act.aim_input] = target
	_upfront = roundi(_graph.mana.upfront_mana * MICRO)
	_budget_cap_micro = roundi(float(_graph.mana.get("max_paid_mana", 0)) * MICRO)
	return true


func _physics_process(dt: float) -> void:
	advance(dt)


## A host coordinating several contributors may disable automatic physics
## and advance them explicitly before the shared medium integrates.
func advance(dt: float) -> void:
	if not running or not _started or not is_finite(dt) or dt <= 0.0:
		return
	if _graph.fluid and dt > .1:
		# LiquidParcels cannot integrate a longer step. Do not meter water
		# or charge a world interval the receiver must refuse.
		cancel("invalid_fluid_step")
		return
	if _graph.fluid and not _release_requested.is_empty() and not _paid_upfront:
		# A tap released before activation never acquires material or mana.
		cancel(_release_requested)
		return
	if _graph.fluid and _graph.fluid.timed and _paid_upfront and _release_requested.is_empty():
		# Sample only the previous committed state. Resolve representation
		# changes before ANY contributor quotes or posts an operation.
		for id in _order:
			var item: Dictionary = _nodes[id]
			if item.state!="active" or not item.get("refine",false): continue
			var rule: Dictionary = _rules[item.rule]
			var lot = rule.selected.endpoint
			if not _guard(rule).is_empty(): continue
			if not lot.quadrature and not lot.refine_mobile(lot.refinement_accuracy):
				_abort(item,"unavailable_continuous_share")
				continue
			item.refine = false
		for id in _order:
			var item: Dictionary = _nodes[id]
			if item.state!="active": continue
			var rule: Dictionary = _rules[item.rule]
			if not _guard(rule).is_empty(): continue
			if not Operators.FlowOps.supported(rule.selected.endpoint,item.operations.active):
				_abort(item,"incompatible_transfer_resolution")
				continue
			if not item.memory.sample_step(self,item,rule.selected.endpoint,dt):
				_abort(item,"material_observation_unavailable")
	if _graph.fluid and _paid_upfront and _release_requested.is_empty() and not _fundable_flow(dt):
		cancel("reserve_depleted")
		return
	_release_consumed = false
	var pending := false
	for id in _order:
		var node: Dictionary = _nodes[id]
		if node.state == "pending":
			var readiness := _readiness(node)
			if readiness < 0:
				var bypass: bool = _graph.fluid!=null and (_graph.fluid.timed or _graph.fluid.organized) and not node.parents.any(
					func(e): return _nodes[e.from].state=="aborted")
				node.state = "skipped" if bypass else "aborted"
				node.reason = "other_completion" if bypass else "upstream_aborted"
				_drop_fields(node)
			elif readiness > 0:
				if node.has("follow_release"):
					var source: Dictionary = _nodes[node.follow_release]
					var origin: Dictionary = _rules[source.rule]
					var op: Dictionary = node.operations.active[0]
					# Timeout, an unopened control or a stale host grants no follow-through.
					if not source.has("last_drive") or not is_equal_approx(source.last_drive,source.elapsed) \
							or _release_requested.is_empty() or not _guard(origin).is_empty():
						node.state = "skipped"
						continue
					# Post windows have local time but never extend the original horizon.
					node.duration = minf(node.duration,_graph.profile.max_channel_s-source.elapsed)
					if op.has("window_s"): node.duration = minf(node.duration,op.window_s[1])
					if op.ability=="impulse": node.duration = minf(node.duration,dt)
					if node.duration<=0.:
						node.state = "skipped"
						continue
					node.retained = {}
					for s in origin.samples: node.retained[s.pin.key] = s.pin
				_enter(node)
		elif node.state == "active":
			_step(node, dt)
		pending = pending or node.state in ["pending", "active"]
	# A release belongs to the active frontier. Consuming it inside the
	# first node used to leave its parallel siblings active and charging.
	if _release_consumed:
		_release_requested = ""
	if not pending:
		_finish()


## All active contributors to a flow channel quote the same world step
## before anyone changes the lot. Do not let iteration order spend the last
## fraction on one contributor or keep a closed tap channeling indefinitely.
func _fundable_flow(dt: float) -> bool:
	# Resolve every reference and formation field against the same
	# pre-transfer state. No graph ordering may grant free growth bias.
	var formation := {}
	for id in _order:
		var node: Dictionary = _nodes[id]
		if node.state!="active" or not node.event.is_empty(): continue
		var rule: Dictionary = _rules[node.rule]
		if not _guard(rule).is_empty(): continue
		if not rule.has("regional"): Operators.FlowOps.prepare(node,rule,_flow_controls,self,formation,dt)
	var total := 0
	for id in _order:
		var node: Dictionary = _nodes[id]
		if node.state != "active" or not node.event.is_empty(): continue
		var rule: Dictionary = _rules[node.rule]
		if not _guard(rule).is_empty(): continue
		var prior: float = node.get("effort_s", 0.)
		var delta := minf(dt, node.duration - node.elapsed)
		if rule.has("regional"):
			node.flow_gain = _motion.prepare(node,rule,_flow_controls,dt)
		else: node.flow_gain = Operators.FlowOps.gain(node, rule, _flow_controls, delta, self,formation)
		var effort: float = node.flow_gain
		if _graph.fluid.timed:
			# One bounded monitor remains live through quiet intervals.
			# Only the balance of the admitted tariff scales with effort.
			var monitor := float(MaterialProcess.SPEC.data.listen_per_s)
			effort = lerpf(minf(1.,monitor/node.rate),1.,effort)
		node.next_effort_s = prior + delta * effort
		node.flow_due = roundi(node.rate * node.next_effort_s * MICRO) - roundi(node.rate * prior * MICRO)
		total += int(node.flow_due) + int(node.issue_micro)
	if _motion: _motion.reconcile(_nodes)
	return _book.account(_mana_id).available_micro >= maxi(1, total) \
		and _spent_mana_micro + total <= _budget_cap_micro


## The common step preflight covers effort and issuance together. Only
## the ledger can issue the latter. Never send it through _spend a second time.
func issue_flow(node: Dictionary, issuer: String, batch: String, mg: int) -> bool:
	var amount: int = node.issue_micro
	if amount <= 0 or _spent_mana_micro + amount > _budget_cap_micro \
			or _book.account(_mana_id).available_micro < amount:
		return false
	_operation += 1
	var key := "%s/%s/issue/%d" % [_cast, node.id, _operation]
	var result := _book.commit_arcane_creation(_mana_id, key, issuer, batch, _book.lot_origin(batch).medium_profile, mg,
		int(_graph.fluid.tariff.creation_micro_per_mg))
	if result.created_mg != mg or result.spent_micro != amount: return false
	_spent_mana_micro += amount
	node.step_paid_micro += amount
	return true


func _readiness(node: Dictionary) -> int:
	if node.parents.is_empty():
		return 1
	# Parallel routes from the same predecessor are alternative events/guards.
	var parents := {}
	for edge in node.parents:
		var upstream: Dictionary = _nodes[edge.from]
		var status := 0
		if upstream.state == "completed" and upstream.done_event == edge.event \
				and (edge.when == "always" or upstream.done_guard == edge.when):
			status = 1
		elif upstream.state in ["completed", "aborted", "skipped"]:
			status = -1
		parents[edge.from] = maxi(parents.get(edge.from, -1), status)
	var outcomes := parents.values()
	if node.join == "all":
		return -1 if -1 in outcomes else int(0 not in outcomes)
	return 1 if 1 in outcomes else (-1 if 0 not in outcomes else 0)


static func _has_event(node: Dictionary, event: String) -> bool:
	return node.routes.any(func(route): return route.event == event)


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
	if _graph.fluid and _graph.fluid.timed:
		node.memory = MaterialProcess.new()
		if not node.memory.enter(self,node,rule.selected.endpoint):
			_abort(node,"invalid_process_reference")
			return
	if not _spend(node.id, charges):
		_abort(node, "reserve_depleted")
		return
	_paid_upfront = true
	node.state = "active"
	publish_readout("cast_lifecycle", {"state": "active", "process": node.id, "contract": node.contract})
	_apply(node, rule, actions.jobs, 0.0)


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
		else:
			target = _resolve_port(rule, port)
		if target.get("type") != typ:
			return "stale_or_uncontrolled_input"
		# A live Knot must still resolve the generation priced by the compiler,
		# except live mutable handoff knots which bind verified member handles.
		var admitted_pin: Variant = rule.targets[port].get("address")
		var is_mut_knot: bool = binding.get("kind") == "knot" and _book.is_mutable_knot(String(binding.get("key", "")))
		if not binding.has("clause") and admitted_pin != null and not is_mut_knot \
				and not _same_pin(target.get("pin"), admitted_pin):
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
	if rule.has("regional"): return _motion.bind(rule,_nodes[rule.entry])
	if rule.selection_type in ["FlowHandle", "MaterialHandle"]:
		return Operators.FlowOps.bind(_book, _actor, rule, _holder(rule))
	var bound: Dictionary = rule.inputs_live[rule.input]
	if _ops.area_gravity(rule) or (bound.type != "Locus" and rule.selection_type not in ["BodySet", "FieldHandle"]):
		rule.selected = bound.duplicate(true)
		rule.selected.bodies = []
		rule.occupied = true
		return ""
	var pins: Array = bound.get("bodies", [])
	if rule.radius != null:
		pins = _acquire(rule, bound.position)
	elif bound.type == "FieldHandle":
		var field := _book.live_handle(bound.pin, _actor)
		if not field:
			return "stale_field"
		for id in rule.members:
			for ops in _nodes[id].operations.values():
				for op in ops:
					if op.ability == "accelerate" and op.signature != field.signature:
						return "stale_field_signature"
		pins = field.members
	elif bound.type != "BodySet":
		rule.selected = bound.duplicate(true)
		rule.selected.bodies = []
		rule.occupied = true
		return ""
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
	if selected.size() > _limits.targets:
		return "selection_limit"
	if selected.is_empty() and (rule.radius == null or not _ops.area_gravity(rule)):
		return "empty_selection"
	if not expected.is_empty():
		rule.tickets = _book.transfer_control(expected, _actor, _holder(rule))
		if rule.tickets.is_empty():
			return "control_required"
	for b: Dictionary in rule.bindings.values():
		if b.get("kind") == "knot":
			var k_id := String(b.get("key", ""))
			if _book.is_mutable_knot(k_id):
				_book.consume_handoff_lease(k_id, _actor)
				_reserved_handoff_knots.erase(k_id)
	rule.selected = {"type": rule.selection_type, "bodies": selected, "tickets": rule.tickets.duplicate(true)}
	if bound.has("position"):
		rule.selected.position = bound.position
	if bound.has("pin"):
		rule.selected.pin = bound.pin
	rule.occupied = true
	_sync_output_knots(rule)
	publish_body_custody(rule.entry, rule, "acquire")
	return ""


func publish_body_custody(process_id: String, rule: Dictionary, phase: String,
		locus_override: Variant = null, aim_override: Variant = null, delivered := {}) -> void:
	if not has_readout():
		return
	var positions: Array[Vector3] = []
	var velocities: Array[Vector3] = []
	var masses_kg: Array[float] = []
	var members: Array[Dictionary] = []
	var medium := ""
	for pin in rule.selected.bodies:
		var body := _book.live_body(pin) as RigidBody3D
		if not body:
			continue
		if positions.is_empty():
			medium = _book.world(pin.key).components.get("medium_profile", "")
		positions.append(body.global_position)
		velocities.append(body.linear_velocity)
		masses_kg.append(body.mass)
		members.append({"world_id": pin.key, "world_generation": pin.generation,
			"medium": _book.world(pin.key).components.get("medium_profile", ""),
			"applied_impulse_Ns": delivered.get(body.get_instance_id(), Vector3.ZERO)})
	if positions.is_empty() and phase != "release":
		return
	if medium.is_empty():
		var media: Variant = rule.get("predicate", {}).get("media", [])
		medium = media[0] if media is Array and media.size() == 1 and media[0] is String else "rock"
	var fallback: Variant = positions[0] if not positions.is_empty() else _bindings.get("locus", _bindings.get("aim_ground", Vector3.ZERO))
	var origin: Variant = locus_override if locus_override is Vector3 else rule.selected.get("position", fallback)
	var locus: Vector3 = origin if origin is Vector3 else Vector3.ZERO
	var target: Variant = aim_override if aim_override is Vector3 else _bindings.get("aim_ground", locus)
	var aim: Vector3 = target if target is Vector3 else locus
	publish_readout("body_custody", {"step_id": process_id, "process": process_id, "medium": medium,
		"phase": phase, "locus": locus, "aim": aim, "bodies": positions,
		"velocities": velocities, "masses_kg": masses_kg, "members": members,
		"physics_tick": Engine.get_physics_frames()})


func _acquire(rule: Dictionary, center: Vector3) -> Array:
	var pins := []
	for record in _book.bound_worlds():
		if not record.engine_binding is RigidBody3D or record.engine_binding.freeze \
				or record.engine_binding.global_position.distance_squared_to(center) > rule.radius * rule.radius \
				or not _book.control_ticket(record.world_id).is_empty():
			continue
		var pin := _book.world_address(record.world_id)
		if _eligible(rule, pin, record.engine_binding):
			pins.append(pin)
	pins.sort_custom(func(a, b): return a.key < b.key)
	return pins.slice(0, _limits.targets)


func _step(node: Dictionary, dt: float) -> void:
	var rule: Dictionary = _rules[node.rule]
	var issue := _guard(rule)
	if issue.is_empty():
		for provider in node.providers.values():
			if provider.kind == "projection" and _aim(rule, provider.op.scope.aim_input, provider.op.scope.aim_binding).is_empty():
				issue = "stale_aim"
	if not issue.is_empty():
		_abort(node, issue)
		return
	if not node.event.is_empty():
		_complete(node, rule, node.event)
		return
	if not _release_requested.is_empty() and not _ops.propagating(node):
		if _has_event(node, "release"):
			_complete(node, rule, "release")
			return
		if _graph.profile.sustain_mode == "sustained_channel":
			_withdraw_channel(node, rule)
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
	if _graph.fluid:
		if not node.flow_error.is_empty():
			_abort(node, node.flow_error)
			return
		node.effort_s = node.next_effort_s
		due = node.flow_due
	node.step_paid_micro = maxi(0, due)
	if due > 0 and not _spend(node.id, {_mana_id: due}):
		_abort(node, "reserve_depleted")
		return
	node.elapsed = elapsed
	_sync_output_knots(rule)
	if not _apply(node, rule, actions.jobs, step_dt):
		return
	if _ops.advance(node, step_dt) and _has_event(node, "release"):
		_complete(node, rule, "release")
	elif elapsed + 1e-9 >= node.duration:
		if _has_event(node, "timeout"):
			_complete(node, rule, "timeout")
		elif _has_event(node, "release"):
			_complete(node, rule, "release")
		else:
			_abort(node, "contract_timeout")


func _guard(rule: Dictionary) -> String:
	if not rule.occupied:
		return "rule_inactive"
	for port in rule.inputs_live:
		if port == rule.input and rule.get("fracture_input_consumed", false):
			continue
		var target: Dictionary = rule.inputs_live[port]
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


func _eligible(rule: Dictionary, pin: Dictionary, body: Node3D) -> bool:
	var record := _book.world(pin.key)
	if not record:
		return false
	if record.components.get("medium_profile", "") in rule.excluded:
		return false
	if not record.components.has("medium_profile"):
		for lot_id in record.content.lot:
			if _book.lot_origin(lot_id).get("medium_profile") in rule.excluded:
				return false
	return rule.filter.allows(_book, body, record)


func _resolve_port(rule: Dictionary, port: String) -> Dictionary:
	var binding: Dictionary = rule.bindings[port]
	var expect: String = rule.targets[port].type
	if expect == "Locus":
		# A pinned world position must survive, follow and expire with its
		# declared entity. Session cursor defaults apply to free loci only.
		if binding.get("kind") == "world":
			return _resolve(binding, expect)
		var overrides: Variant = _bindings.get("override_loci", {})
		if overrides is Dictionary:
			var override: Variant = overrides.get(rule.key + "/" + port, overrides.get(port))
			if override is Vector3 and override.is_finite():
				var pin: Variant = rule.targets[port].get("address")
				if pin != null:
					var live := _resolve(binding, expect)
					if not live.is_empty():
						live.position = override
						return live
					if port != "aim" or not _book.knot(binding.key).is_empty():
						return {}
					return {"type": "Locus", "position": override, "pin": pin}
				return {"type": "Locus", "position": override}
		if binding.has("xyz"):
			var locus: Variant = _bindings.get("locus", _bindings.get("aim_ground"))
			if port == "origin" or (port == rule.input and rule.get("anchor") == "caster" and not _bindings.has("locus")):
				var caster: Variant = _bindings.get("caster_node")
				locus = _bindings.get("caster_origin", caster.global_position if is_instance_valid(caster) \
					and caster is Node3D and caster.is_inside_tree() else locus)
			if locus is Vector3 and locus.is_finite():
				return {"type": "Locus", "position": locus}
		if binding.get("kind") == "knot" and _book.knot(binding.key).is_empty():
			# Project the cast's positional inputs into this scene. Entity
			# knots always require a live handle of the admitted generation.
			var locus: Variant = _bindings.get("aim_ground" if port == "aim" else "locus",
				_bindings.get("aim_ground"))
			if locus is Vector3 and locus.is_finite() and (binding.pin.has("xyz") or port == "aim"):
				return {"type": "Locus", "position": locus, "pin": binding.pin}
	return _resolve(binding, expect)


func _resolve(binding: Dictionary, expected: String) -> Dictionary:
	if binding.has("xyz"):
		var xyz: Variant = binding.xyz
		return {"type": "Locus", "position": xyz} if expected == "Locus" and xyz is Vector3 and xyz.is_finite() else {}
	var pin := binding
	if pin.get("kind") == "knot":
		var knot_name := String(binding.get("key", ""))
		var is_mut := _book.is_mutable_knot(knot_name)
		pin = _book.knot(knot_name)
		if binding.pin.has("xyz"):
			# Without a scene override or live knot, the admitted locus is fixed.
			return _resolve(binding.pin if pin.is_empty() else pin, expected)
		if is_mut:
			if pin.is_empty() or pin.get("kind") != binding.pin.get("kind") or pin.get("view") != binding.pin.get("view"):
				return {}
		elif not _same_pin(pin, binding.pin):
			return {}
	if not _name(pin.get("key")) or not _generation(pin.get("generation")) \
			or (pin.get("kind") != "world" and not Ledger.HANDLE_TYPES.has(pin.get("kind"))) \
			or pin.get("view") not in ["handle", "position", "members", "material"]:
		return {}
	if pin.kind == "world":
		var body := _book.live_body(pin)
		if not body:
			return {}
		if pin.view == "position" and expected == "Locus":
			return {"type": "Locus", "position": body.global_position, "frame": body.global_basis.orthonormalized(), "pin": pin}
		if pin.view == "handle" and expected == "BodySet" and _book.control_ticket(pin.key).get("actor") == _actor:
			return {"type": "BodySet", "bodies": [pin], "pin": pin}
		return {}
	var handle := _book.live_handle(pin, _actor)
	if not handle:
		return {}
	if pin.view == "material":
		return {"type": expected, "pin": pin} if expected == "MaterialHandle" and handle.kind == "flow" and handle.right == "act" else {}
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
			var location: Variant = rule.selected.get("position")
			var target: Variant = null
			var frame := Basis.IDENTITY
			var scope: Dictionary = op.get("scope", {})
			var port: Variant = scope.get("aim_input")
			if port != null:
				var current := _aim(rule, port, scope.aim_binding)
				if current.is_empty():
					return {"error": "stale_aim"}
				target = current.position
				frame = current.get("frame", Basis.IDENTITY)
			if op.ability == "project":
				var cap: int = int(op.subject.get("spatial", {}).get("geometry", {}).get("bodies", 0))
				if rule.selected.bodies.size() > cap:
					return {"error": "unpriced_projection"}
				for pin in rule.selected.bodies:
					var body := _book.live_body(pin)
					if not body or (target is Vector3 and body.global_position.is_equal_approx(target)):
						return {"error": "zero_projection_axis"}
			jobs.append({"op": op, "location": location, "aim": target, "frame": frame, "phase": phase, "dt": dt})
	return {"jobs": jobs}


func _aim(rule: Dictionary, port: String, binding: String) -> Dictionary:
	if binding == "cast" and rule.cast_aim.has(port):
		return rule.cast_aim[port]
	if binding == "enter" and rule.enter_aim.has(port):
		return rule.enter_aim[port]
	var address: Dictionary = rule.bindings[port]
	var target: Dictionary = rule.inputs_live.get(port, {}) if address.has("clause") else _resolve_port(rule, port)
	if target.is_empty() or (rule.targets[port].get("address") != null \
			and not _same_pin(target.get("pin"), rule.targets[port].address)):
		return {}
	if binding == "enter":
		rule.enter_aim[port] = target.duplicate()
	return target


func _apply(node: Dictionary, rule: Dictionary, jobs: Array, dt: float) -> bool:
	for job in jobs:
		var op: Dictionary = job.op
		var result := ""
		match op.ability:
			"form":
				if not _form_handle(node, rule, op):
					result = "handle_custody_conflict"
			"end":
				if job.phase != "exit":
					_end_symbol(node, op.target)
			"handoff_world":
				if not node.fields.has(op.target) and Operators.subject_providers(node, op.target).is_empty():
					result = "handoff_source_missing"
				else:
					node.get_or_add("transfer_required", {})[op.target] = true
			"charge":
				_record_charge(node)
			_:
				if rule.has("regional"): result = _motion.apply(node,job)
				else: result = _ops.apply(node, rule, job, dt)
		if not result.is_empty():
			_abort(node, result)
			return false
	return true


func _form_handle(node: Dictionary, rule: Dictionary, op: Dictionary) -> bool:
	if node.fields.has(op.target) or op.subject.is_empty():
		return true
	var kind := ""
	match op.subject.get("kind"):
		"Field":
			if rule.selection_type != "FieldHandle":
				kind = "field"
		"Material":
			if rule.selection_type == "BodySet" and not rule.selected.bodies.is_empty():
				kind = "body_set"
	if kind.is_empty():
		return true
	var pin := _book.open_handle(kind, _cast + "/" + op.target, _actor, rule.selected.bodies,
		rule.selected.get("position"), op.signature)
	if pin.is_empty():
		return false
	if kind == "field":
		_field_pins[op.target] = pin
	node.fields[op.target] = pin
	return true


func _end_symbol(node: Dictionary, symbol: String) -> void:
	if node.fields.has(symbol):
		_book.retire_handle(node.fields[symbol], _actor)
		node.fields.erase(symbol)
	for key in Operators.subject_providers(node, symbol):
		_ops.release_provider(node.providers[key])
		node.providers.erase(key)


func _charge_capacity(node: Dictionary) -> int:
	var cap := float(_graph.mana.get("reserve_capacity", 0.0))
	return roundi(minf(cap, float(node.rate) * float(node.reserve.get("full_charge_s", 0.0))) * MICRO)


func _record_charge(node: Dictionary) -> void:
	var cap := _charge_capacity(node)
	var paid := mini(node.charge_micro, cap)
	if paid <= 0:
		return
	var charge: Ledger.EffectRecord = node.get("stored_charge")
	if not charge:
		charge = _book.create_effect(_cast + "/" + node.id + "/stored_charge", node.id, "arcane", "mana", paid)
		if charge:
			charge.geometry = {"capacity_micro": cap, "process": node.id}
			node.stored_charge = charge
	else:
		charge.remaining_micro = paid


func _withdraw_channel(node: Dictionary, rule: Dictionary) -> void:
	var actions := _plan_actions(node, rule, ["exit"], 0.0)
	if actions.has("error"):
		_abort(node, actions.error)
		return
	if not _apply(node, rule, actions.jobs, 0.0):
		return
	node.state = "completed"
	node.done_event = "release"
	node.reason = _release_requested
	_drop_fields(node)
	publish_readout("cast_lifecycle", {"state": "completed", "process": node.id,
		"event": "release", "reason": _release_requested})


func _complete(node: Dictionary, rule: Dictionary, event: String) -> void:
	var guard := "always"
	if event == "release" and not node.reserve.is_empty():
		var ratio := clampf(node.elapsed / float(node.reserve.full_charge_s), 0.0, 1.0)
		guard = "reserve_ready" if ratio + 1e-9 >= float(node.reserve.min_release_ratio) else "reserve_low"
		var capacity := _charge_capacity(node)
		var stored: Ledger.EffectRecord = node.get("stored_charge")
		var paid := stored.remaining_micro if stored else 0
		var ratio_paid := clampf(minf(ratio, float(paid) / maxi(capacity, 1)), 0.0, 1.0) if guard == "reserve_ready" else 0.0
		if stored:
			stored.remaining_micro = 0
		var total_capacity := maxf(float(_graph.mana.get("reserve_capacity", 0)) * MICRO, 1.0)
		var total_impulse := float(_graph.mana.get("total_impulse_budget", 0))
		node.paid_release = {"impulse_Ns": total_impulse * ratio_paid * capacity / total_capacity}
		var release := {"process": node.id, "reason": guard, "release_reason": _release_requested,
			"paid_reserve_micro": paid, "ratio": ratio_paid}
		_ops.emit(_cast + "/" + node.id + "/stored_charge", _cast, "stored_release", "arcane",
			rule.selected.get("position", Vector3.ZERO), release, {"reserve_closed": true}, _mana_id)
		publish_readout("stored_release", release)
	if event == "release":
		_release_consumed = true
	if not node.routes.any(func(e): return e.event == event and e.when in ["always", guard]):
		_abort(node, "undeclared_transition")
		return
	var actions := _plan_actions(node, rule, ["exit"], 0.0)
	if actions.has("error"):
		_abort(node, actions.error)
		return
	if not _apply(node, rule, actions.jobs, 0.0) or not _handoff(node, event, guard):
		if node.state != "aborted":
			_abort(node, "invalid_handoff")
		return
	node.state = "completed"
	node.done_event = event
	node.done_guard = guard
	_drop_fields(node)
	publish_readout("cast_lifecycle", {"state": "completed", "process": node.id, "event": event, "guard": guard})
	if [node.id, event] == rule.completion:
		for port in rule.outputs:
			var spec: Dictionary = rule.outputs[port]
			var value: Dictionary = rule.selected.duplicate(true) if spec.value == "filtered" else rule.inputs_live[spec.from_input].duplicate(true)
			if value.type == "Locus" and node.impact is Vector3 and spec.from_input == node.get("impact_port"):
				value.position = node.impact
			if value.type == "BodySet":
				var pin := _book.open_handle("body_set", _cast + "/" + rule.key + "/" + port, _actor, value.bodies,
					value.get("position"))
				if not pin.is_empty():
					value.pin = pin
					_owned_handles.append(pin)
			rule.outputs_live[port] = value


func _handoff(node: Dictionary, event: String, guard: String) -> bool:
	var moves := {}
	for edge in node.routes:
		if edge.to == null or edge.event != event or edge.when not in ["always", guard]:
			continue
		for symbol in edge.handoff:
			if moves.has(symbol) or (not node.fields.has(symbol) and Operators.subject_providers(node, symbol).is_empty()):
				return false
			moves[symbol] = _nodes[edge.to]
	for required in node.get("transfer_required", {}):
		if not moves.has(required):
			return false
	for symbol in moves:
		var next: Dictionary = moves[symbol]
		if next.fields.has(symbol) or not Operators.subject_providers(next, symbol).is_empty():
			return false
	for symbol in moves:
		var next: Dictionary = moves[symbol]
		if node.fields.has(symbol):
			next.fields[symbol] = node.fields[symbol]
			node.fields.erase(symbol)
		for key in Operators.subject_providers(node, symbol):
			next.providers[key] = node.providers[key]
			node.providers.erase(key)
	var paid: Dictionary = node.get("paid_release", {})
	if float(paid.get("impulse_Ns", 0.0)) > 0.0:
		for edge in node.routes:
			if edge.to != null and edge.event == event and edge.when in ["always", guard] \
					and _nodes[edge.to].rule == node.rule:
				# Parallel successors share one spendable reserve snapshot.
				_nodes[edge.to].paid_release = paid
	return true


func _abort(node: Dictionary, why: String) -> void:
	node.state = "aborted"
	node.reason = why
	publish_readout("cast_lifecycle", {"state": "aborted", "process": node.id, "reason": why})
	_drop_fields(node)
	var rule: Dictionary = _rules[node.rule]
	_release_rule(rule)
	for id in rule.members:
		if _nodes[id].state in ["pending", "active"]:
			_nodes[id].state = "aborted"
			_nodes[id].reason = why
			_drop_fields(_nodes[id])


func _drop_fields(node: Dictionary) -> void:
	var charge: Ledger.EffectRecord = node.get("stored_charge")
	if charge:
		charge.remaining_micro = 0
	_ops.cleanup(node)
	for pin in node.fields.values():
		_book.retire_handle(pin, _actor)
	node.fields.clear()


func _release_rule(rule: Dictionary) -> void:
	if _motion and rule.has("regional") and rule.occupied:
		_motion.release(rule,_nodes[rule.entry].state=="completed")
	var knot_handles: Variant = rule.get("knot_handles", {})
	if knot_handles is Dictionary:
		for h_pin: Dictionary in (knot_handles as Dictionary).values():
			_book.retire_handle(h_pin, _actor)
		(knot_handles as Dictionary).clear()
	var named_body_knots: Array[String] = []
	for out_port: String in rule.outputs:
		if out_port != "bodies" and rule.outputs[out_port].get("type") == "BodySet":
			named_body_knots.append(out_port)
	var bodies: Array = rule.selected.get("bodies", [])
	var staged_handoff := false
	if rule.occupied and not bodies.is_empty():
		publish_body_custody(rule.entry, rule, "release")
		if _exit_reason == "handoff" and not named_body_knots.is_empty():
			for knot_id in named_body_knots:
				if not _book.stage_body_set_handoff(knot_id, _actor, bodies, 0.45, rule.tickets).is_empty():
					staged_handoff = true
	if staged_handoff:
		rule.tickets.clear()
	else:
		for id in rule.tickets:
			_book.revoke_control(id, rule.tickets[id])
		rule.tickets.clear()
		for knot_id in named_body_knots:
			_book.clear_knot(knot_id)
	for pin in rule.references:
		_book.release_handle(pin, _holder(rule))
	rule.references.clear()
	rule.occupied = false


func _sync_output_knots(rule: Dictionary) -> void:
	var bodies: Array = rule.selected.get("bodies", [])
	if bodies.is_empty():
		return
	for out_port: String in rule.outputs:
		if out_port == "bodies" or rule.outputs[out_port].get("type") != "BodySet":
			continue
		var handles: Dictionary = rule.get_or_add("knot_handles", {})
		var existing: Dictionary = handles.get(out_port, {})
		if not existing.is_empty() and _book.live_handle(existing, _actor) != null:
			continue
		var handle_key := "%s/out/%s/%d" % [_cast, out_port, handles.size() + 1]
		var h_pin := _book.open_handle("body_set", handle_key, _actor, bodies)
		if h_pin.is_empty():
			continue
		h_pin.view = "members"
		handles[out_port] = h_pin
		_book.rebind_knot(out_port, h_pin)


func _finish() -> void:
	for node in _nodes.values():
		if node.has("memory"): node.memory.window = null
	var projected_mutable_knots: Array[String] = []
	for rule in _rules.values():
		var has_project := false
		for nid: String in rule.members:
			var n: Dictionary = _nodes[nid]
			for ops_arr: Array in n.operations.values():
				for op: Dictionary in ops_arr:
					if op.get("ability") == "project":
						has_project = true
		if has_project:
			for b in rule.bindings.values():
				if b.get("kind") == "knot" and _book.is_mutable_knot(String(b.get("key", ""))):
					projected_mutable_knots.append(String(b.key))
		_release_rule(rule)
	for k in projected_mutable_knots:
		_book.clear_knot(k)
	for pin in _owned_handles:
		_book.retire_handle(pin, _actor)
	_reserved_handoff_knots.clear()
	if _queue.committed_receipt.is_connected(_observe_receipt):
		_queue.committed_receipt.disconnect(_observe_receipt)
	running = false
	publish_readout("cast_lifecycle", {"state": "finished", "paid_mana_micro": _spent_mana_micro})


func _holder(rule: Dictionary) -> String:
	return _cast + "/" + rule.key


func _spend(node_id: String, charges: Dictionary) -> bool:
	for id in charges.keys():
		if charges[id] == 0:
			charges.erase(id)
	if charges.is_empty():
		return true
	var due: int = charges.get(_mana_id, 0)
	if _budget_cap_micro > 0 and _spent_mana_micro + due > _budget_cap_micro:
		return false
	_operation += 1
	if not _book.spend_runtime_batch("%s/%s/debit/%d" % [_cast, node_id, _operation], charges):
		return false
	_spent_mana_micro += due
	var node: Dictionary = _nodes[node_id]
	if not _paid_upfront:
		due -= _upfront
	if not node.reserve.is_empty():
		node.charge_micro += due
	return true


func _fail(why: String) -> bool:
	error = why
	return false


static func _name(value: Variant) -> bool:
	return value is String and not value.is_empty()


static func _generation(value: Variant) -> bool:
	return typeof(value) == TYPE_INT and value > 0


static func _same_pin(a: Variant, b: Variant) -> bool:
	return a is Dictionary and b is Dictionary and a.get("kind") == b.get("kind") \
		and a.get("key") == b.get("key") and a.get("view") == b.get("view") \
		and a.get("generation") == b.get("generation")


func has_readout() -> bool:
	return is_instance_valid(readout_bus) and readout_bus.has_method("publish")


func _subscribe_readout() -> void:
	if not running or not _queue:
		return
	var connected := _queue.committed_receipt.is_connected(_observe_receipt)
	if has_readout() and not connected:
		_queue.committed_receipt.connect(_observe_receipt)
	elif not has_readout() and connected:
		_queue.committed_receipt.disconnect(_observe_receipt)


func publish_readout(kind: String, data: Dictionary) -> void:
	if has_readout():
		var snapshot := data.duplicate(true)
		snapshot.cast_id = _cast
		if not _phenomenon_id.is_empty():
			snapshot.phenomenon_id = _phenomenon_id
		if _phenomenon_generation > 0:
			snapshot.phenomenon_generation = _phenomenon_generation
		_read_only(snapshot)
		readout_bus.publish(kind, snapshot)


static func _read_only(data: Variant) -> void:
	if data is Dictionary:
		for value in data.values():
			_read_only(value)
		data.make_read_only()
	elif data is Array:
		for value in data:
			_read_only(value)
		data.make_read_only()


func _observe_receipt(receipt: ChannelReceipt) -> void:
	if receipt.facts.get("world_readout", false):
		return
	if receipt.source != _cast and not receipt.source.begins_with(_cast + "/") \
			and not receipt.receipt_id.begins_with(_cast + "/"):
		return
	var kind := ""
	match receipt.capability:
		"mechanical_support", "contact_puncture", "structural_puncture": kind = "support_pressure"
		"structural_detachment": kind = "structural_detach"
		"surface_deposit": kind = "surface_deposit"
		"rigid_contact": kind = "contact_settlement"
		"impulse_delivery", "front_propagation", "world_contact": kind = "contact_settlement"
	if kind == "surface_deposit":
		var sample := receipt.changes.duplicate()
		sample.event_id = receipt.receipt_id
		publish_readout(kind, sample)
		return
	if not kind.is_empty():
		var payload := {"source": receipt.source, "receivers": receipt.receivers,
			"locality": receipt.locality, "facts": receipt.facts, "changes": receipt.changes}
		if kind in ["structural_detach", "contact_settlement"]:
			payload.event_id = receipt.receipt_id
		if kind == "structural_detach" or receipt.facts.has("load_ratio"):
			payload.world_id = receipt.receivers[0]
			payload.position = receipt.locality.get("position", Vector3.ZERO)
			payload.normal = receipt.locality.get("normal", Vector3.UP)
			payload.merge(receipt.facts)
			payload.merge(receipt.changes)
			payload.medium = payload.get("medium_profile", "rock")
			if kind == "contact_settlement":
				payload.actor_hit = false
			var source_parts := receipt.source.split("/")
			if source_parts.size() > 1:
				payload.step_id = source_parts[1]
		publish_readout(kind, payload)
