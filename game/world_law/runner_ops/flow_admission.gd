extends RefCounted
## Recheck the opt-in fluid edition against its own tariff at the wire boundary.
## It uses the same named ports, scopes, topological checks, accounts and runner.
const TARIFF = preload("res://data/magic_v0_5/flow/tariff.json")
const SUPPLIES := {"metered_gather": "draw", "metered_create": "create", "intercept_flux": "intercept"}
const EXTRA := ["intercept_flux", "metered_gather", "metered_create", "guide_velocity", "counter_gravity", "normal_boundary"]
const OPS := {
	"intercept_flux": ["Transport", "supply", "rate_kg_s", "total_kg"],
	"metered_gather": ["Transport", "supply", "rate_kg_s", "speed_m_s", "offset_m", "launch"],
	"metered_create": ["Create", "supply", "rate_kg_s", "speed_m_s", "offset_m", "launch", "outlet", "total_kg"],
	"counter_gravity": ["Drive"],
	"accelerate": ["Drive", "direction", "distribution"],
	"guide_velocity": ["Drive", "mode", "reach_m", "speed_m_s", "response_s"],
	"normal_boundary": ["Constrain", "allowed_side", "tangent"],
}
var tariff: Dictionary = TARIFF.data
var totals := {"transport_kg_s": 0., "launch_ns_s": 0., "launch_j_s": 0., "live": 0,
	"sustained_force_ceiling_n": 0., "acceleration_ceiling_m_s2": 0.}
var _targets := {}
var _concepts := {}
var _debits := {}


static func _size(x: Variant, ceiling: float, lower := 0.) -> bool:
	return typeof(x) in [TYPE_FLOAT, TYPE_INT] and is_finite(x) and x > lower and x <= ceiling


static func _same(x: Variant, expected: float) -> bool:
	return typeof(x) in [TYPE_FLOAT, TYPE_INT] and is_finite(x) and absf(x - expected) < .00000051


static func _vec(v: Variant, limit: float, lower: float) -> bool:
	return v is Array and v.size() == 3 and v.all(func(x): return _size(x, limit, lower))


func _volume(geo: Variant) -> float:
	if not geo is Dictionary or geo.size() != 2: return -1.
	match geo.get("shape"):
		"sphere":
			if _size(geo.get("radius_m"), tariff.max_reach_m, .04):
				return 4. * PI * pow(geo.radius_m, 3.) / 3.
		"box", "plane":
			if _vec(geo.get("half_m"), tariff.max_reach_m, .015):
				return 8. * geo.half_m[0] * geo.half_m[1] * geo.half_m[2]
	return -1.


func _price(op: Dictionary, subjects: Dictionary, concepts: Dictionary) -> float:
	var creating: bool = op.get("ability") == "metered_create"
	var origin := {"kind": "Create", "ref": "@caster"} if creating else {"kind": "Borrow", "ref": "@flow"}
	var spec: Array = OPS.get(op.get("ability"), [])
	var subj: Dictionary = subjects.get(op.get("target"), {})
	if spec.is_empty() or op.get("op") != spec[0] or op.get("axis") != "aim" or subj.size() != 5 \
			or subj.get("kind") != "Material" or subj.get("source") != origin \
			or _targets.has(op.get("target")) or not subj.get("spatial") is Dictionary:
		return -1.
	var concept: Dictionary = concepts.get(subj.get("concept"), {})
	if concept.size() != 2 or concept.get("nature") != "water":
		return -1.
	_concepts[subj.concept] = true
	_targets[op.target] = true
	var space: Dictionary = subj.spatial
	var ref: Variant = space.get("reference")
	var volume := _volume(space.get("geometry"))
	if volume <= 0. or not ref is Dictionary or ref.size() != 2 or ref.get("anchor") != "aim" \
			or ref.get("bind") not in ["live", "enter", "cast"] or space.get("carrier") != "Region" or space.size() != 3:
		return -1.
	totals.live += int(ref.bind == "live")
	var pump := SUPPLIES.has(op.ability)
	var signature := 3 + spec.size() + (0 if pump else 2)
	if pump and op.ability != "intercept_flux" and op.has("spread_rad"):
		if not _size(op.spread_rad, 1., -1.) or op.spread_rad < 0.: return -1.
		signature += 1
	if pump and op.ability != "intercept_flux" and op.has("pulse"):
		var valve: Variant = op.pulse
		if not valve is Dictionary or valve.size() != 2 or not _size(valve.get("period_s"), 8., .25) \
				or not _size(valve.get("open_s"), valve.period_s, .25): return -1.
		signature += 1
	if creating and op.has("distribution"):
		var footprint: Variant = op.distribution
		if not footprint is Dictionary or footprint.size() != 2 or footprint.get("shape") != "disc" \
				or op.get("launch") != "local" or space.geometry.shape != "sphere" \
				or not _size(footprint.get("radius_m"), space.geometry.radius_m, .04): return -1.
		volume += PI * footprint.radius_m * footprint.radius_m * tariff.disc_depth_m
		signature += 1
	if op.size() != signature or not spec.slice(1).all(func(k): return op.has(k)):
		return -1.
	if op.ability == "intercept_flux":
		if not op.supply is String or op.supply.is_empty() or space.geometry.shape not in ["sphere", "box"] \
				or not _size(op.rate_kg_s, tariff.max_rate_kg_s) or not _size(op.total_kg, tariff.max_mass_kg) \
				or op.total_kg < .000001: return -1.
		totals.transport_kg_s += op.rate_kg_s
		return tariff.pump_base + op.rate_kg_s * tariff.transport_per_kg + volume * tariff.volume_per_m3
	if pump:
		var local: bool = creating and op.launch == "local"
		if (not local and op.launch not in ["direct", "low_arc"]) or not _size(op.rate_kg_s, tariff.max_rate_kg_s) \
				or not _size(op.speed_m_s, tariff.max_speed_m_s) \
				or not _size(op.offset_m, 2., -1.) or op.offset_m < 0 or not op.supply is String or op.supply.is_empty() \
				or space.geometry.shape != "sphere":
			return -1.
		var rate: float = op.rate_kg_s
		var speed: float = op.speed_m_s
		if creating:
			if not op.outlet is String or op.outlet.is_empty() or not _size(op.total_kg, tariff.max_mass_kg) \
					or op.total_kg < .000001 or (local and op.offset_m != 0.): return -1.
			speed += tariff.inherit_m_s
			if speed > tariff.max_speed_m_s: return -1.
			totals.live += 1
			totals.creation_kg_s = totals.get("creation_kg_s", 0.) + rate
			totals.creation_kg = totals.get("creation_kg", 0.) + op.total_kg
		totals.transport_kg_s += rate
		totals.launch_ns_s += rate * speed
		totals.launch_j_s += .5 * rate * speed * speed
		return tariff.pump_base + rate * (tariff.transport_per_kg + speed * tariff.momentum_per_ns \
			+ .5 * speed * speed * tariff.work_per_j) + volume * tariff.volume_per_m3
	if not _size(op.get("max_force_n"), tariff.max_force_n) or not _size(op.get("max_accel_m_s2"), tariff.max_accel_m_s2):
		return -1.
	totals.sustained_force_ceiling_n += op.max_force_n
	totals.acceleration_ceiling_m_s2 += op.max_accel_m_s2
	var extra := 0.
	match op.ability:
		"normal_boundary":
			if op.allowed_side not in ["inside", "outside"] or op.tangent != "free": return -1.
		"accelerate":
			if not _vec(op.direction, 1.001, -1.001) or op.distribution not in ["uniform", "opposed"]:
				return -1.
			var d := Vector3(op.direction[0], op.direction[1], op.direction[2])
			if absf(d.length_squared() - 1.) >= .00001: return -1.
		"guide_velocity":
			if op.mode not in ["approach", "slide", "align"] or not _size(op.speed_m_s, tariff.max_speed_m_s) \
					or not _size(op.reach_m, tariff.max_reach_m) or not _size(op.response_s, 5., .015):
				return -1.
			extra = tariff.guide_per_speed * op.speed_m_s * (1. + op.reach_m / tariff.max_reach_m)
			if op.mode == "align": extra *= tariff.alignment_factor
	return tariff.provider_base + op.max_force_n * tariff.force_per_n + op.max_accel_m_s2 * tariff.acceleration_per_unit \
		+ volume * tariff.volume_per_m3 + extra


func audit(dag: Dictionary, limits: Dictionary, subjects: Dictionary, concepts: Dictionary, contracts: Dictionary) -> bool:
	var n: int = dag.nodes.size()
	if dag.get("port_types") != ["Locus", "BodySet", "FieldHandle", "RelationHandle", "ReserveHandle", "FlowHandle"] \
			or not dag.get("actor") is String or dag.actor.is_empty() or dag.budget.get("external_reserve") != [] \
			or not dag.budget.get("physics") is Dictionary \
			or dag.budget.mana.size() != 4 or dag.get("scale") != "medium" or dag.relations != [] or dag.get("expression") != [] or dag.budget.reserve_obligations != [] \
			or n != dag.entry.size() or n != contracts.size() or n != dag.contracts.size() or n != dag.ports.size() \
			or subjects.size() != dag.subjects.size() or subjects.size() > limits.subjects or subjects.is_empty() \
			or concepts.size() != dag.concepts.size() or dag.cast_profile.sustain_mode != "sustained_channel":
		return false
	var declared := {}
	for row in dag.subjects + dag.concepts + dag.contracts + dag.nodes:
		if not row is Dictionary or not row.get("id") is String or declared.has(row.id): return false
		declared[row.id] = true
	var used := {}
	var prices := {}
	var durations := {}
	var longest := 0.
	for row in dag.nodes:
		if not row is Dictionary or row.size() != 6 or row.get("join") != "all" or not row.get("id") is String \
				or row.get("enter") != [] or row.get("exit") != [] or not row.get("active") is Array or row.active.is_empty():
			return false
		var contract: Dictionary = contracts.get(row.get("contract"), {})
		if contract.size() != 4 or contract.get("provider") != "@caster" or used.has(row.contract) \
				or not _size(contract.get("mass_kg"), tariff.max_mass_kg) \
				or not _size(contract.get("max_s"), limits.duration_s, .249):
			return false
		used[row.contract] = true
		var rate := 0.
		for op in row.active:
			if not op is Dictionary: return false
			var price := _price(op, subjects, concepts)
			if price < 0.: return false
			rate += price
		prices[row.id] = rate * (1. + pow(contract.mass_kg / tariff.max_mass_kg, 2.))
		durations[row.id] = contract.max_s
		longest = maxf(longest, contract.max_s)
	if dag.budget.physics.size() != totals.size() or _targets.size() != subjects.size() or _concepts.size() != concepts.size() \
			or totals.sustained_force_ceiling_n > tariff.sum_force_n or totals.transport_kg_s > tariff.max_rate_kg_s \
			or totals.acceleration_ceiling_m_s2 > tariff.sum_accel_m_s2 or not _same(dag.cast_profile.max_channel_s, longest):
		return false
	for key in totals:
		if not _same(dag.budget.physics.get(key), totals[key]): return false
	var mana: Dictionary = dag.budget.mana
	var upfront: float = tariff.setup + n * tariff.entry + totals.live * tariff.binding
	if not _same(mana.upfront_mana, upfront) or mana.rates.size() != n or dag.budget.get("rates") != mana.rates \
			or not _same(dag.budget.get("upfront_mana"), upfront) or dag.budget.get("tariff_version") != tariff.version:
		return false
	var paid: float = upfront + totals.get("creation_kg", 0.) * tariff.creation_micro_per_mg
	var rate_sum: float = totals.get("creation_kg_s", 0.) * tariff.creation_micro_per_mg
	for key in prices:
		var rate: float = prices[key] * (1. + tariff.superposition * (subjects.size() - 1))
		if not _same(mana.rates.get(key), rate): return false
		rate_sum += mana.rates[key]
		paid += round(mana.rates[key] * durations[key] * 1.e6) * 1.e-6
	return rate_sum <= limits.mana_per_s and _same(mana.max_paid_mana, paid) \
		and _size(dag.budget.get("minimum_start_mana"), 1.e6, paid - .00000051) \
		and dag.budget.get("minimum_mana") == dag.budget.minimum_start_mana


func scopes(rules: Dictionary, nodes: Dictionary) -> bool:
	for rule: Dictionary in rules.values():
		if rule.collateral != "physical_transfer" or rule.selection_type != "FlowHandle" or rule.members.size() != 1 or not rule.outputs.is_empty() \
				or rule.predicate != {"medium_profile": ["water"]} or "water" in rule.excluded:
			return false
		var material: Dictionary = rule.targets[rule.input]
		if not _flow_port(material, "act"): return false
		var node: Dictionary = nodes[rule.entry]
		if node.routes.size() != 2 or rule.completion[0] != rule.entry:
			return false
		for e in node.routes:
			if e.to != null or e.event not in ["release", "timeout"] or e.when != "always": return false
		var inputs := {rule.input: true}
		var mechanisms := {}
		for op: Dictionary in node.operations.active:
			var scope: Dictionary = op.scope
			if scope.get("external_alias") != null or not scope.aim_input is String \
					or scope.aim_binding != op.subject.spatial.reference.bind:
				return false
			inputs[scope.aim_input] = true
			mechanisms["flow_drive" if op.ability == "accelerate" else op.ability] = true
			if not SUPPLIES.has(op.ability): continue
			if op.ability == "metered_create":
				var mouth: Dictionary = rule.bindings.get(op.outlet, {})
				mouth = mouth.get("pin", mouth)
				if op.outlet == scope.aim_input or mouth.get("kind") != "world" or mouth.get("view") != "position":
					return false
				inputs[op.outlet] = true
			var inlet: Dictionary = rule.targets.get(op.supply, {})
			if node.operations.active.size() != 1 or not _flow_port(inlet, SUPPLIES[op.ability]) or inlet.lot != material.lot:
				return false
			inputs[op.supply] = true
			for port in [op.supply, rule.input]:
				var binding: Dictionary = rule.bindings[port]
				var key: String = binding.get("pin", binding).get("key", "")
				if key.is_empty() or _debits.has(key): return false
				_debits[key] = true
		if rule.targets.size() != inputs.size() or mechanisms.size() != rule.mechanisms.size() \
				or not mechanisms.keys().all(func(m): return m in rule.mechanisms):
			return false
	return true


static func _flow_port(port: Dictionary, right: String) -> bool:
	return port.get("type") == "FlowHandle" and port.get("medium") == "water" \
		and port.get("right") == right and port.get("lot") is String and not port.lot.is_empty()
