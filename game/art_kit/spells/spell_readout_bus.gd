class_name SpellReadoutBus
extends RefCounted
## Detached, recursively read-only snapshots. Producers own all world changes.

const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const KINDS := [&"anchor_pose", &"realized_extent", &"support_pressure", &"compression_phase",
	&"structural_detach", &"stored_release", &"phase_fraction", &"comminution_stream",
	&"cast_lifecycle", &"body_custody", &"contact_settlement", &"conduction_pulse"]
const CAST_STAGES := ["windup", "omen", "active", "release", "interrupted", "completed", "tail"]
const CAST_SCOPE := &"$cast"
const PHASES := [&"bare_well", &"compacted_solid", &"molten_reactor", &"degenerate_core", &"horizon_collapsed"]
const COMPRESSION_NUMBERS := ["mass_kg", "radius_m", "horizon_radius_m", "horizon_ratio",
	"temperature_K", "density_kg_m3", "tidal_pull_2m_N", "radiative_power_W", "pressure_index"]
const ORDER_PARAMETERS := ["compaction_progress", "melt_nucleation", "degenerate_crush",
	"redshift_quench", "horizon_closure"]

signal published(kind: StringName, payload: Dictionary)

var _latest: Dictionary[StringName, Dictionary] = {}
var _by_source: Dictionary[StringName, Dictionary] = {}
var _cast_context := {}


func publish(kind: StringName, payload: Dictionary) -> bool:
	if _cast_context.has("cast_id") and payload.has("cast_id") and payload.cast_id != _cast_context.cast_id:
		return false
	var packet := pack(kind, payload)
	if packet.is_empty() and _strings(payload, ["cast_id"]):
		# Paid reserve readiness is a lifecycle observation. A reserve ratio
		# alone supplies no energy or impulse to the release effects.
		if kind == &"stored_release" and _unit_interval(payload.get("ratio")) \
				and payload.get("reason") in ["reserve_ready", "reserve_low"] and _strings(payload, ["process"]):
			var ready: bool = payload.reason == "reserve_ready"
			return publish(&"cast_lifecycle", {"cast_id":payload.cast_id, "step_id":payload.process,
				"stage":"release" if ready else "interrupted", "progress":1.0,
				"reserve_ratio":payload.ratio, "charge_ready":ready})
		packet = pack(kind, _runner_sample(kind, payload))
	if packet.is_empty(): return false
	_latest[kind] = packet
	var sources: Dictionary = _by_source.get(kind, {})
	sources[packet.get("step_id", "")] = packet
	_by_source[kind] = sources
	published.emit(kind, packet)
	return true


func latest(kind: StringName) -> Dictionary:
	if _latest.has(kind): return _latest[kind]
	var empty := {}
	empty.make_read_only()
	return empty


func samples(kind: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _by_source.has(kind): result.assign(_by_source[kind].values())
	result.make_read_only()
	return result


func clear() -> void:
	_latest.clear()
	_by_source.clear()
	_cast_context.clear()


## This boundary takes value bindings from the caller. It never inspects the
## ledger or the runtime's scene nodes to fill in missing world observations.
func set_cast_context(bindings: Dictionary) -> void:
	if _strings(bindings, ["cast_id"]):
		_cast_context.cast_id = bindings.cast_id
	for key in ["caster_origin", "aim_ground", "locus", "heading"]:
		var value = bindings.get(key)
		if value is Vector3 and value.is_finite():
			_cast_context[key] = value


func _runner_sample(kind: StringName, data: Dictionary) -> Dictionary:
	var process := String(data.get("process", data.get("step_id", "")))
	var source := String(data.get("source", ""))
	if process.is_empty() and source.begins_with(data.cast_id + "/"):
		process = source.trim_prefix(data.cast_id + "/").get_slice("/", 0)
	var step := StringName(process) if not process.is_empty() else CAST_SCOPE
	var sample := {"step_id":step, "cast_id":data.cast_id}
	var anchor: Dictionary = _by_source.get(&"anchor_pose", {}).get(step, latest(&"anchor_pose"))
	match kind:
		&"cast_lifecycle":
			var state: String = data.get("state", "")
			var stage: String = {"started":"windup", "active":"active", "completed":"completed",
				"aborted":"interrupted", "finished":"completed"}.get(state, "")
			if stage.is_empty():
				return {}
			sample.merge({"stage":stage, "progress":0.0 if state == "started" else 1.0,
				"reserve_ratio":0.0, "charge_ready":false})
		&"anchor_pose":
			var at = data.get("position")
			if not at is Vector3:
				return {}
			var caster: Vector3 = _cast_context.get("caster_origin", at)
			var aim: Vector3 = _cast_context.get("aim_ground", at)
			var heading: Vector3 = _cast_context.get("heading", caster.direction_to(aim))
			sample.merge({"caster":caster, "aim_ground":aim, "locus":at,
				"heading":Vector3.FORWARD if heading.is_zero_approx() else heading})
		&"realized_extent":
			if not data.get("position") is Vector3:
				return {}
			var geometry: Dictionary = data.get("geometry", {})
			var radius = data.get("distance_m", geometry.get("radius_m", geometry.get("extent_m")))
			sample.merge({"center":data.position, "radius_m":radius, "segment_states":data.get("sections", [])})
			for key in ["pose", "arc_mix", "wind", "delta_g_m_s2", "field_GM"]:
				if data.has(key):
					sample[key] = data[key]
		&"support_pressure":
			var facts: Dictionary = data.get("facts", {})
			var changes: Dictionary = data.get("changes", {})
			var locality: Dictionary = data.get("locality", {})
			if changes.get("punctured", false):
				sample.merge({"active":true, "punctured":true, "load_ratio":facts.get("load_ratio", 1.0),
					"pressure_ratio":facts.get("max_pressure_ratio", 1.0), "contact_point":locality.get("position"),
					"normal":locality.get("normal", Vector3.UP), "hole_radius_m":facts.get("contact_radius_m", .08)})
				return sample
			if anchor.is_empty() or not _quantity(data.get("load_ratio")):
				return {}
			sample.merge({"active":true, "load_ratio":data.load_ratio, "pressure_ratio":data.get("max_pressure_ratio", 0.0),
				"punctured":false, "contact_point":anchor.locus, "normal":Vector3.UP})
		&"structural_detach":
			var receivers: Array = data.get("receivers", [])
			if receivers.is_empty():
				return {}
			var facts: Dictionary = data.get("facts", {})
			var changes: Dictionary = data.get("changes", {})
			var locality: Dictionary = data.get("locality", {})
			sample.merge({"world_id":receivers[0], "tier":facts.get("tier", changes.get("tier", "mortared_stone")),
				"position":locality.get("position"), "size_m":changes.get("size_m", .5),
				"weakening_factor":facts.get("thermal_weakening", 1.0)})
			for key in ["cavity_locus", "stress_axis", "irregular_seed", "shard_ids"]:
				if changes.has(key) or facts.has(key) or locality.has(key):
					sample[key] = changes.get(key, facts.get(key, locality.get(key)))
		&"contact_settlement":
			var facts: Dictionary = data.get("facts", {})
			var changes: Dictionary = data.get("changes", {})
			var locality: Dictionary = data.get("locality", {})
			var impulse = changes.get("contact_impulse_Ns", changes.get("applied_impulse_Ns", changes.get("dissipated_Ns")))
			var normal: Variant = locality.get("normal")
			if not normal is Vector3 or normal.is_zero_approx():
				normal = Vector3.UP
			sample.merge({"position":locality.get("position"), "normal":normal,
				"actor_hit":facts.get("actor_hit", "knight" in data.get("receivers", [])), "medium":facts.get("medium", ""),
				"event":"blocked" if changes.get("local_block", false) else "impact", "impulse_Ns":impulse})
		&"compression_phase":
			var state: Dictionary = data.get("state", {})
			sample.merge(state)
			for key in ["captured_count", "field_GM", "swirl_bodies", "field_radius_m", "position"]:
				if data.has(key):
					sample[key] = data[key]
		&"comminution_stream":
			var compression: Dictionary = _by_source.get(&"compression_phase", {}).get(step, {})
			if compression.is_empty():
				return {}
			sample.assign(data)
			sample.step_id = step
			sample.merge({"center":compression.get("position"), "core_radius_m":compression.radius_m,
				"temperature_K":compression.temperature_K, "redshift_quench":compression.redshift_quench})
		_:
			return {}
	return sample


static func compression_sample(mass_mg: int, field_G: float, work_J: float, captured_count: int,
		field_GM: float, swirl_bodies: Array = []) -> Dictionary:
	var state := Scales.evaluate_compression_state(mass_mg, field_G, work_J)
	state.merge({"captured_count":captured_count, "field_GM":field_GM, "swirl_bodies":swirl_bodies})
	return pack(&"compression_phase", state)


static func pack(kind: StringName, data: Dictionary) -> Dictionary:
	if kind == &"comminution_stream": return _pack_stream(data)
	if not _is_value_tree(data, 0): return {}
	var packet := {}
	match kind:
		&"anchor_pose":
			var caster = data.get("caster")
			if not (caster is Vector3 or caster is Transform3D) or not _vectors(data, ["aim_ground", "locus", "heading"]) \
					or data.heading.is_zero_approx(): return {}
			packet = {"caster":caster, "aim_ground":data.aim_ground, "locus":data.locus, "heading":data.heading.normalized()}
		&"realized_extent":
			if not _numbers(data, ["radius_m"]) or not data.get("segment_states", []) is Array \
					or not data.get("covered_bodies", []) is Array: return {}
			packet = {"radius_m":data.radius_m, "segment_states":data.get("segment_states", []),
				"covered_bodies":data.get("covered_bodies", [])}
			var sections: Array[Dictionary] = []
			for sample in packet.segment_states:
				if not sample is Dictionary or not sample.get("alive") is bool: return {}
				var section := {}
				section.assign(sample)
				section.merge({"disturbed":0.0, "position":Vector3.ZERO, "normal":Vector3.ZERO})
				if not _numbers(section, ["disturbed"]) or not _vectors(section, ["position", "normal"]): return {}
				sections.append(section)
			packet.segment_states = sections
			if data.get("pose") is Transform3D: packet.pose = data.pose
			if data.get("center") is Vector3: packet.center = data.center
			if data.get("wind") is Vector3: packet.wind = data.wind
			if _quantity(data.get("field_GM")): packet.field_GM = data.field_GM
			if _unit_interval(data.get("arc_mix")): packet.arc_mix = data.arc_mix
			if data.get("delta_g_m_s2") is float or data.get("delta_g_m_s2") is int: packet.delta_g_m_s2 = data.delta_g_m_s2
		&"support_pressure":
			if not _numbers(data, ["load_ratio", "pressure_ratio"]) or not _vectors(data, ["contact_point", "normal"]) \
					or not data.get("active") is bool or not data.get("punctured") is bool or data.normal.is_zero_approx(): return {}
			packet = {"active":data.active, "load_ratio":data.load_ratio, "pressure_ratio":data.pressure_ratio,
				"punctured":data.punctured, "contact_point":data.contact_point, "normal":data.normal.normalized()}
			if _quantity(data.get("hole_radius_m")): packet.hole_radius_m = data.hole_radius_m
		&"compression_phase":
			var index = data.get("phase_index")
			if not index is int or index < 0 or index >= PHASES.size() or data.get("phase") != PHASES[index] \
					or not _numbers(data, COMPRESSION_NUMBERS) \
					or not ORDER_PARAMETERS.all(func(key): return _unit_interval(data.get(key))): return {}
			packet = {"phase":PHASES[index], "phase_index":index}
			if data.has("captured_count"):
				if not data.captured_count is int or data.captured_count < 0: return {}
				packet.captured_count = data.captured_count
			if data.has("field_GM"):
				if not _quantity(data.field_GM): return {}
				packet.field_GM = data.field_GM
			if data.has("swirl_bodies"):
				if not data.swirl_bodies is Array: return {}
				packet.swirl_bodies = data.swirl_bodies
			for key in COMPRESSION_NUMBERS + ORDER_PARAMETERS: packet[key] = data[key]
			if _quantity(data.get("field_radius_m")): packet.field_radius_m = data.field_radius_m
			if data.get("position") is Vector3: packet.position = data.position
			# An on-exit offer contains already-accounted energy, in joules.
			if data.get("stored_release") is Dictionary:
				var offer := pack(&"stored_release", data.stored_release)
				if not offer.is_empty(): packet.stored_release = offer
		&"structural_detach":
			if not _strings(data, ["world_id", "tier"]) or not Scales.STRUCTURAL_TIERS.has(String(data.tier)) \
					or not _vectors(data, ["position"]) or not _numbers(data, ["weakening_factor"]): return {}
			var size = data.get("size_m")
			if not (size is Vector3 and size[size.min_axis_index()] >= 0.0) and not _quantity(size): return {}
			packet = {"world_id":String(data.world_id), "tier":String(data.tier), "position":data.position,
				"size_m":size, "weakening_factor":clampf(data.weakening_factor, 0.0, 1.0)}
			for key in ["cavity_locus", "stress_axis"]:
				if data.has(key):
					if not data[key] is Vector3: return {}
					packet[key] = data[key]
			if data.has("irregular_seed"):
				if not data.irregular_seed is int: return {}
				packet.irregular_seed = data.irregular_seed
			if data.has("shard_ids"):
				if not data.shard_ids is Array and not data.shard_ids is PackedStringArray: return {}
				packet.shard_ids = Array(data.shard_ids)
		&"stored_release":
			if not _strings(data, ["mode"]) or not _numbers(data, ["kinetic_J", "thermal_J", "curvature_J", "radius_m"]): return {}
			packet = {"mode":String(data.mode), "kinetic_J":data.kinetic_J, "thermal_J":data.thermal_J,
				"curvature_J":data.curvature_J, "radius_m":data.radius_m}
			if data.get("position") is Vector3: packet.position = data.position
		&"phase_fraction":
			if not _numbers(data, ["fraction"]) or not _vectors(data, ["bed", "footprint"]) \
					or data.footprint[data.footprint.min_axis_index()] < 0.0: return {}
			packet = {"fraction":clampf(data.fraction, 0.0, 1.0), "bed":data.bed, "footprint":data.footprint}
		&"cast_lifecycle":
			if not _strings(data, ["step_id"]) or data.get("stage") not in CAST_STAGES \
					or not _unit_interval(data.get("progress")) or not _unit_interval(data.get("reserve_ratio")) \
					or not data.get("charge_ready") is bool:
				return {}
			packet = {"stage":String(data.stage), "progress":data.progress,
				"reserve_ratio":data.reserve_ratio, "charge_ready":data.charge_ready}
		&"body_custody":
			if not _strings(data, ["step_id", "medium", "phase"]) or not _vectors(data, ["locus", "aim"]) \
					or not data.get("bodies") is Array or not data.bodies.all(func(body): return body is Vector3):
				return {}
			packet = {"medium":String(data.medium), "bodies":data.bodies, "locus":data.locus,
				"aim":data.aim, "phase":String(data.phase)}
		&"contact_settlement":
			var impulse = data.get("impulse_Ns")
			if not _strings(data, ["step_id", "event"]) or not (data.get("medium") is String or data.get("medium") is StringName) \
					or not _vectors(data, ["position", "normal"]) \
					or data.normal.is_zero_approx() or not data.get("actor_hit") is bool \
					or not (_quantity(impulse) or impulse is Vector3):
				return {}
			packet = {"position":data.position, "normal":data.normal.normalized(), "actor_hit":data.actor_hit,
				"medium":String(data.medium), "event":String(data.event), "impulse_Ns":impulse}
		&"conduction_pulse":
			if not _strings(data, ["step_id"]) or not data.get("nodes") is Dictionary \
					or not data.get("route") is Array or not data.get("payload") is Dictionary:
				return {}
			for node in data.nodes.values():
				if not node is Vector3 and not (node is Dictionary and node.get("position") is Vector3):
					return {}
			packet = {"nodes":data.nodes, "route":data.route, "payload":data.payload}
		_: return {}
	if _strings(data, ["step_id"]): packet.step_id = String(data.step_id)
	if _strings(data, ["cast_id"]): packet.cast_id = String(data.cast_id)
	return _freeze(packet)


static func _pack_stream(data: Dictionary) -> Dictionary:
	if not data.get("ablation_packets") is Array or not data.get("spall_events") is Array \
			or not data.get("active_shards") is int or not data.get("total_in_flight_mg") is int \
			or not _numbers(data, ["active_shards", "total_in_flight_mg", "mean_stress_ratio", "core_radius_m", "temperature_K"]) \
			or not _vectors(data, ["center"]) or not _unit_interval(data.get("redshift_quench")):
		return {}
	for key in data:
		if key != "ablation_packets" and not _is_value_tree(data[key], 1): return {}
	var packets: Array = []
	for row in data.ablation_packets:
		# The provider emits flat, value-only dictionaries by the hundred.
		# Validate their leaves in-place, then detach with a single native copy.
		if row is Dictionary and row.size() == 10 and row.get("world_id") is String and row.get("source") is String \
				and row.get("medium_profile") is String and row.get("mass_mg") is int \
				and row.get("origin") is Vector3 and row.origin.is_finite() \
				and row.get("position") is Vector3 and row.position.is_finite() \
				and row.get("velocity") is Vector3 and row.velocity.is_finite() \
				and row.get("temperature_K") is float and is_finite(row.temperature_K) \
				and row.get("age_s") is float and is_finite(row.age_s) \
				and row.get("flight_s") is float and is_finite(row.flight_s):
			var copy := {}
			copy.assign(row)
			copy.make_read_only()
			packets.append(copy)
		else:
			if not _is_value_tree(row, 2): return {}
			packets.append(_freeze(row))
	packets.make_read_only()
	var packet := {"ablation_packets":packets, "spall_events":_freeze(data.spall_events)}
	for key in ["active_shards", "total_in_flight_mg", "mean_stress_ratio", "center", "core_radius_m", "temperature_K", "redshift_quench"]:
		packet[key] = data[key]
	if _strings(data, ["step_id"]): packet.step_id = String(data.step_id)
	if _strings(data, ["cast_id"]): packet.cast_id = String(data.cast_id)
	packet.make_read_only()
	return packet


static func _is_value_tree(value: Variant, depth: int) -> bool:
	if depth > 32: return false # Cycles and arbitrary node/resource refs are outside the wire contract.
	if value is Dictionary:
		for key in value:
			if not (key is String or key is StringName or key is int) or not _is_value_tree(value[key], depth + 1): return false
	elif value is Array:
		for entry in value:
			if not _is_value_tree(entry, depth + 1): return false
	elif value is Vector3 or value is Vector2 or value is Transform3D or value is Basis or value is Quaternion:
		return value.is_finite()
	elif value is float: return is_finite(value)
	elif value is PackedStringArray: return true
	else: return value == null or value is int or value is bool or value is String or value is StringName
	return true


static func _freeze(value: Variant) -> Variant:
	if value is Dictionary:
		var copy := {}
		copy.assign(value)
		for key in copy:
			var entry: Variant = copy[key]
			if entry is Dictionary or entry is Array or entry is PackedStringArray:
				copy[key] = _freeze(entry)
		copy.make_read_only()
		return copy
	if value is Array or value is PackedStringArray:
		# The public snapshot uses untyped, recursively immutable arrays.
		var copy: Array = []
		copy.assign(value if value is Array else Array(value))
		for i in copy.size():
			var entry: Variant = copy[i]
			if entry is Dictionary or entry is Array or entry is PackedStringArray:
				copy[i] = _freeze(entry)
		copy.make_read_only()
		return copy
	return value


static func _quantity(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0.0


static func _unit_interval(value: Variant) -> bool:
	return _quantity(value) and value <= 1.0


static func _numbers(data: Dictionary, keys: Array) -> bool:
	for key in keys:
		if not _quantity(data.get(key)): return false
	return true


static func _vectors(data: Dictionary, keys: Array) -> bool:
	for key in keys:
		if not data.get(key) is Vector3: return false
	return true


static func _strings(data: Dictionary, keys: Array) -> bool:
	for key in keys:
		var value: Variant = data.get(key)
		if not (value is String or value is StringName) or String(value).is_empty(): return false
	return true
