extends RefCounted
## Recheck the opt-in fluid edition against its own tariff at the wire boundary.
## It uses the same named ports, scopes, topological checks, accounts and runner.
const ProcessAdmission = preload("res://world_law/runner_ops/process_admission.gd")
var timed := false
const TARIFF = preload("res://data/magic_v0_5/flow/tariff.json")
const MATERIALS = preload("res://data/magic_v0_5/flow/materials.json")
const SUPPLIES := {"metered_gather": "draw", "metered_create": "create", "intercept_flux": "intercept"}
const EXTRA := ["bias_growth", "exchange_heat", "intercept_flux", "metered_gather", "metered_create", "guide_velocity", "counter_gravity", "normal_boundary"]
const OPS := {
	"bias_growth": ["Constrain", "direction", "strength"],
	"exchange_heat": ["Exchange", "selection", "direction", "power_w"],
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
var _media := {}
var _debits := {}


static func _size(x: Variant, ceiling: float, lower := 0.) -> bool:
	return typeof(x) in [TYPE_FLOAT, TYPE_INT] and is_finite(x) and x > lower and x <= ceiling


static func _same(x: Variant, expected: float) -> bool:
	return typeof(x) in [TYPE_FLOAT, TYPE_INT] and is_finite(x) and absf(x - expected) < .00000051


static func _vec(v: Variant, limit: float, lower: float) -> bool:
	return v is Array and v.size() == 3 and v.all(func(x): return _size(x, limit, lower))


static func _distance(a: Array, b: Array) -> float:
	var x: float = a[0]-b[0]
	var y: float = a[1]-b[1]
	var z: float = a[2]-b[2]
	return sqrt(x*x+y*y+z*z)


func _volume(geo: Variant) -> float:
	if not geo is Dictionary: return -1.
	if geo.get("shape") in ["cylinder","path"]:
		var rounded: bool = geo.shape=="path" and geo.has("round_m")
		if rounded and not _size(geo.round_m,tariff.max_reach_m): return -1.
		if geo.size()!=3+int(rounded) or not _size(geo.get("radius_m"),tariff.max_reach_m,.015): return -1.
		var r: float = geo.radius_m
		if geo.shape=="cylinder":
			if not _size(geo.get("half_length_m"),tariff.max_reach_m,.015): return -1.
			return 2.*PI*r*r*geo.half_length_m
		if not geo.get("points_m") is Array or geo.points_m.size()<2 or geo.points_m.size()>8: return -1.
		var distance := 0.
		var last: Array = [0.,0.,0.]
		for i in geo.points_m.size():
			var item: Variant = geo.points_m[i]
			if not _vec(item,tariff.max_reach_m,-tariff.max_reach_m): return -1.
			# Keep double precision through pricing, even in float32 builds.
			if _distance(item,[0.,0.,0.])+r>tariff.max_reach_m: return -1.
			if i:
				var delta := _distance(item,last)
				if delta<.01: return -1.
				distance += delta
			last = item
		if distance>2.*tariff.max_reach_m: return -1.
		return PI*r*r*(distance+4.*r/3.)
	if geo.size()!=2: return -1.
	match geo.get("shape"):
		"sphere":
			if _size(geo.get("radius_m"), tariff.max_reach_m, .04):
				return 4. * PI * pow(geo.radius_m, 3.) / 3.
		"box", "plane":
			if _vec(geo.get("half_m"), tariff.max_reach_m, .015):
				return 8. * geo.half_m[0] * geo.half_m[1] * geo.half_m[2]
	return -1.


static func _front(f: Variant, radius: float) -> bool:
	if not f is Dictionary or not _size(f.get("count"), 16.) or f.count != floorf(f.count) \
			or not f.get("section_m") is Array or f.section_m.size() != 2 \
			or not f.section_m.all(func(v): return _size(v, 1., .009)):
		return false
	var caps := {"span_m": 2., "spread_rad": 1.4, "taper_m_inv": 4., "bend_rad_m": 6.}
	if f.has("depth_m"): caps.depth_m = 2.
	if f.has("lateral_ratio"): caps.lateral_ratio = 4.
	if not f.get("attachment","open") in ["open","solid"]: return false
	if f.size() != caps.size()+2+int(f.has("attachment")): return false
	for k in caps:
		if not _size(f.get(k), caps[k], -1.) or f[k] < 0.: return false
	if f.get("lateral_ratio",0.) > 0. and f.bend_rad_m > 0.: return false
	return Vector2(f.span_m,f.get("depth_m",0.)).length() + f.section_m[0] + f.section_m[1] <= 2. * radius \
		and (f.count > 1 or (f.span_m == 0 and f.spread_rad == 0))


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
	if concept.size() != 2 or not MATERIALS.data.has(concept.get("nature")):
		return -1.
	_concepts[subj.concept] = true
	_media[subj.id] = concept.nature
	_targets[op.target] = true
	var space: Dictionary = subj.spatial
	var ref: Variant = space.get("reference")
	var volume := _volume(space.get("geometry"))
	if volume <= 0. or not ref is Dictionary or ref.get("anchor") != "aim" \
			or ref.get("bind") not in ["live", "enter", "cast"] or space.get("carrier") != "Region" or space.size() != 3:
		return -1.
	var tracking := 0.
	if ref.has("track"):
		if ref.size()!=4 or ref.track not in ["material","surface","leading"] \
				or not _size(ref.get("seek_m"),2.,.001) or op.ability=="intercept_flux" \
				or (creating and op.has("distribution")): return -1.
		totals.live += 1
		tracking = ref.seek_m * tariff.tracking_per_m
	elif ref.size()!=2: return -1.
	totals.live += int(ref.bind == "live")
	var pump := SUPPLIES.has(op.ability)
	var signature := 3 + spec.size() + (0 if pump or op.ability in ["exchange_heat","bias_growth"] else 2)
	var conditioning := 0.
	var inlet: bool = creating or op.ability=="metered_gather"
	var aperture: bool = inlet and op.has("aperture")
	var solid: bool = inlet and (op.has("front") or op.get("entry_phase")=="solid")
	if aperture:
		var ap: Variant = op.aperture
		if not ap is Dictionary or ap.size()!=3 or op.get("entry_phase") not in ["liquid","solid"] \
				or op.get("attachment") not in ["open","solid"] or (not solid and op.attachment!="open") \
				or ((creating or solid) and op.get("launch")!="local") or op.has("width_m") or op.has("spread_rad") or op.has("distribution") or op.has("front") \
				or ap.get("shape") not in ["band","ellipse"] or ap.get("weight") not in ["uniform","center","rim"] \
				or not ap.get("size_m") is Array or ap.size_m.size()!=2 \
				or not ap.size_m.all(func(v): return _size(v,3.,.009)): return -1.
		if space.geometry.shape=="sphere" and sqrt(pow(ap.size_m[0],2)+pow(ap.size_m[1],2))>2.*space.geometry.radius_m: return -1.
		signature += 3
		volume += ap.size_m[0]*ap.size_m[1]*tariff.disc_depth_m
	var profile: Dictionary = MATERIALS.data[concept.nature]
	if solid:
		if op.get("launch") != "local" or not _same(op.get("speed_m_s"), 0.) or op.speed_m_s != 0. \
				or not _same(op.get("offset_m"),0.) or op.offset_m!=0. \
				or op.has("pulse") or op.has("distribution") or op.has("spread_rad") \
				or (not aperture and (not op.has("front") or space.geometry.shape!="sphere" or not _front(op.front,space.geometry.radius_m))):
			return -1.
		if not aperture: signature += 1
	if not pump and op.ability!="bias_growth" and op.has("phase"):
		if op.phase not in ["solid", "liquid"]: return -1.
		signature += 1
	if pump and (not creating or op.has("distribution")) and not profile.wet_surface: return -1.
	if pump and op.ability != "intercept_flux" and op.has("spread_rad"):
		if not _size(op.spread_rad, 1., -1.) or op.spread_rad < 0.: return -1.
		signature += 1
	if pump and op.ability != "intercept_flux" and op.has("pulse"):
		var valve: Variant = op.pulse
		if not valve is Dictionary or valve.size() != 2 or not _size(valve.get("period_s"), 8., .25) \
				or not _size(valve.get("open_s"), valve.period_s, .25): return -1.
		signature += 1
	if creating and op.has("width_m"):
		if solid or op.get("launch")!="local" or op.has("distribution") or space.geometry.shape!="sphere" \
				or not _size(op.width_m,2.*space.geometry.radius_m,.02): return -1.
		signature += 1
		volume += op.width_m * tariff.disc_depth_m * tariff.disc_depth_m
	if creating and op.has("distribution"):
		var footprint: Variant = op.distribution
		if not footprint is Dictionary or footprint.size() != 2 or footprint.get("shape") != "disc" \
				or op.get("launch") != "local" or space.geometry.shape != "sphere" \
				or not _size(footprint.get("radius_m"), space.geometry.radius_m, .04): return -1.
		volume += PI * footprint.radius_m * footprint.radius_m * tariff.disc_depth_m
		signature += 1
	if op.size() != signature or not spec.slice(1).all(func(k): return op.has(k)):
		return -1.
	if op.ability=="bias_growth":
		if not _size(op.strength,1.) or not _vec(op.direction,1.001,-1.001): return -1.
		var axis := Vector3(op.direction[0],op.direction[1],op.direction[2])
		if absf(axis.length_squared()-1.)>=.00001: return -1.
		totals.growth_bias = totals.get("growth_bias",0.)+op.strength
		return tracking + tariff.provider_base + tariff.growth_bias_per_unit*op.strength + volume*tariff.volume_per_m3
	if op.ability == "exchange_heat":
		if op.selection not in ["region", "material"] or op.direction not in ["supply", "extract"] \
				or not _size(op.power_w, tariff.max_heat_w):
			return -1.
		totals.heat_w = totals.get("heat_w", 0.) + op.power_w
		return tracking + tariff.provider_base + op.power_w * tariff.per_heat_w + volume * tariff.volume_per_m3
	if op.ability == "intercept_flux":
		if not op.supply is String or op.supply.is_empty() or space.geometry.shape not in ["sphere", "box"] \
				or not _size(op.rate_kg_s, tariff.max_rate_kg_s) or not _size(op.total_kg, tariff.max_mass_kg) \
				or op.total_kg < .000001: return -1.
		totals.transport_kg_s += op.rate_kg_s
		return tariff.pump_base + op.rate_kg_s * tariff.transport_per_kg + volume * tariff.volume_per_m3
	if pump:
		var local: bool = (creating or solid) and op.launch == "local"
		if (not local and op.launch not in ["direct", "low_arc"]) or not _size(op.rate_kg_s, tariff.max_rate_kg_s) \
				or (not solid and not _size(op.speed_m_s, tariff.max_speed_m_s)) \
				or not _size(op.offset_m, 2., -1.) or op.offset_m < 0 or not op.supply is String or op.supply.is_empty() \
				or (space.geometry.shape != "sphere" and not aperture):
			return -1.
		var rate: float = op.rate_kg_s
		var speed: float = op.speed_m_s
		if solid:
			if not creating:
				if (op if aperture else op.front).get("attachment")!="solid": return -1.
				speed += tariff.inherit_m_s
				if speed>tariff.max_speed_m_s: return -1.
			conditioning = rate * profile.solid_entry_j_kg
			totals.solid_entry_w = totals.get("solid_entry_w", 0.) + conditioning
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
		return tracking + tariff.pump_base + conditioning * tariff.per_heat_w + rate * (tariff.transport_per_kg + speed * tariff.momentum_per_ns \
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
			if not _vec(op.direction, 1.001, -1.001) or op.distribution not in ["uniform", "opposed", "tapered"]:
				return -1.
			var d := Vector3(op.direction[0], op.direction[1], op.direction[2])
			if absf(d.length_squared() - 1.) >= .00001: return -1.
		"guide_velocity":
			if op.mode=="circulate" and space.geometry.shape!="sphere": return -1.
			if op.mode=="along" and space.geometry.shape not in ["cylinder","path"]: return -1.
			if op.mode=="swirl" and space.geometry.shape!="cylinder": return -1.
			if op.mode not in ["approach", "slide", "align", "circulate", "entrain","along","swirl"] or not _size(op.speed_m_s, tariff.max_speed_m_s) \
					or not _size(op.reach_m, tariff.max_reach_m) or not _size(op.response_s, 5., .015):
				return -1.
			extra = tariff.guide_per_speed * op.speed_m_s * (1. + op.reach_m / tariff.max_reach_m)
			if op.mode in ["align", "circulate", "entrain", "swirl"]: extra *= tariff.alignment_factor
	return tracking + tariff.provider_base + op.max_force_n * tariff.force_per_n + op.max_accel_m_s2 * tariff.acceleration_per_unit \
		+ volume * tariff.volume_per_m3 + extra


func audit(dag: Dictionary, limits: Dictionary, subjects: Dictionary, concepts: Dictionary, contracts: Dictionary) -> bool:
	var n: int = dag.nodes.size()
	var kinds := ["Locus", "BodySet", "FieldHandle", "RelationHandle", "ReserveHandle", "FlowHandle"]
	for p in dag.ports.values():
		if not p is Dictionary or not p.get("inputs") is Dictionary: return false
		if p.inputs.values().any(func(t): return t is Dictionary and t.get("type") == "MaterialHandle"):
			kinds.append("MaterialHandle")
			break
	if dag.get("port_types") != kinds \
			or not dag.get("actor") is String or dag.actor.is_empty() or dag.budget.get("external_reserve") != [] \
			or not dag.budget.get("physics") is Dictionary \
			or dag.budget.mana.size() != 4 or dag.get("scale") != "medium" or dag.relations != [] or dag.get("expression") != [] or dag.budget.reserve_obligations != [] \
			or (not timed and n != dag.entry.size()) or n != contracts.size() or n != dag.contracts.size() or n != dag.ports.size() \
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
		if contract.size() != (5 if timed else 4) or (timed and (not contract.get("process") is Dictionary or row.active.size()!=1)) or contract.get("provider") != "@caster" or used.has(row.contract) \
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
		if timed: rate += ProcessAdmission.SPEC.data.listen_per_s
		prices[row.id] = rate * (1. + pow(contract.mass_kg / tariff.max_mass_kg, 2.))
		durations[row.id] = contract.max_s
		longest = maxf(longest, contract.max_s)
	if _targets.size()!=subjects.size() or _concepts.size()!=concepts.size(): return false
	if not timed and not _same(dag.cast_profile.max_channel_s,longest): return false
	var mana: Dictionary = dag.budget.mana
	var per_entry: float = tariff.entry + (ProcessAdmission.SPEC.data.setup_per_record if timed else 0.)
	var upfront: float = tariff.setup + n * per_entry + totals.live * tariff.binding
	if not _same(mana.upfront_mana, upfront) or mana.rates.size() != n or dag.budget.get("rates") != mana.rates \
			or not _same(dag.budget.get("upfront_mana"), upfront) or dag.budget.get("tariff_version") != (ProcessAdmission.SPEC.data.version if timed else tariff.version):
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


func capacities(physics: Dictionary) -> bool:
	if physics.size()!=totals.size() or totals.get("heat_w",0.)+totals.get("solid_entry_w",0.)>tariff.sum_heat_w \
			or totals.sustained_force_ceiling_n>tariff.sum_force_n or totals.transport_kg_s>tariff.max_rate_kg_s \
			or totals.acceleration_ceiling_m_s2>tariff.sum_accel_m_s2: return false
	for key in totals:
		if not _same(physics.get(key),totals[key]): return false
	return true


func scopes(rules: Dictionary, nodes: Dictionary) -> bool:
	for rule: Dictionary in rules.values():
		if rule.collateral != "physical_transfer" or rule.selection_type not in ["FlowHandle", "MaterialHandle"] or rule.members.size() != 1 or not rule.outputs.is_empty():
			return false
		var material: Dictionary = rule.targets[rule.input]
		if not _flow_port(material, "act") or rule.predicate != {"medium_profile": [material.medium]} \
				or material.medium in rule.excluded: return false
		var node: Dictionary = nodes[rule.entry]
		if (not timed and node.routes.size() != 2) or rule.completion[0] != rule.entry:
			return false
		for e in node.routes:
			if not timed and (e.to != null or e.event not in ["release", "timeout"] or e.when != "always"): return false
		var inputs := {rule.input: true}
		var mechanisms := {}
		for op: Dictionary in node.operations.active:
			if _media.get(op.target) != material.medium or (material.type != "MaterialHandle" \
					and (material.medium != "water" or op.has("front") or op.has("phase") or op.has("aperture") \
				or op.ability=="bias_growth" or op.subject.spatial.reference.has("track") or op.subject.spatial.geometry.shape in ["cylinder","path"])): return false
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
			if node.operations.active.size() != 1 or not _flow_port(inlet, SUPPLIES[op.ability]) or inlet.lot != material.lot or inlet.medium != material.medium:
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
	return (port.get("type") == "FlowHandle" or (right == "act" and port.get("type") == "MaterialHandle")) \
		and MATERIALS.data.has(port.get("medium")) \
		and port.get("right") == right and port.get("lot") is String and not port.lot.is_empty()
