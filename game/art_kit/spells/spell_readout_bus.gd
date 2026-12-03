class_name SpellReadoutBus
extends RefCounted
## Detached, recursively read-only snapshots. Producers own all world changes.

const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const KINDS := [&"anchor_pose", &"realized_extent", &"support_pressure", &"compression_phase",
	&"structural_detach", &"stored_release", &"phase_fraction", &"comminution_stream"]
const PHASES := [&"bare_well", &"compacted_solid", &"molten_reactor", &"degenerate_core", &"horizon_collapsed"]
const COMPRESSION_NUMBERS := ["mass_kg", "radius_m", "horizon_radius_m", "horizon_ratio",
	"temperature_K", "density_kg_m3", "tidal_pull_2m_N", "radiative_power_W", "pressure_index"]
const ORDER_PARAMETERS := ["compaction_progress", "melt_nucleation", "degenerate_crush",
	"redshift_quench", "horizon_closure"]

signal published(kind: StringName, payload: Dictionary)

var _latest: Dictionary[StringName, Dictionary] = {}
var _by_source: Dictionary[StringName, Dictionary] = {}


func publish(kind: StringName, payload: Dictionary) -> bool:
	var packet := pack(kind, payload)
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
				var section: Dictionary = sample.duplicate()
				section.merge({"disturbed":0.0, "position":Vector3.ZERO, "normal":Vector3.ZERO})
				if not _numbers(section, ["disturbed"]) or not _vectors(section, ["position", "normal"]): return {}
				sections.append(section)
			packet.segment_states = sections
			if data.get("pose") is Transform3D: packet.pose = data.pose
			if _quantity(data.get("field_GM")): packet.field_GM = data.field_GM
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
					or not _numbers(data, COMPRESSION_NUMBERS + ["field_GM", "captured_count"]) \
					or not data.captured_count is int or not data.get("swirl_bodies", []) is Array \
					or not ORDER_PARAMETERS.all(func(key): return _unit_interval(data.get(key))): return {}
			packet = {"phase":PHASES[index], "phase_index":index, "captured_count":data.captured_count,
				"field_GM":data.field_GM, "swirl_bodies":data.get("swirl_bodies", [])}
			for key in COMPRESSION_NUMBERS + ORDER_PARAMETERS: packet[key] = data[key]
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
		_: return {}
	if _strings(data, ["step_id"]): packet.step_id = String(data.step_id)
	return _freeze(packet)


static func _pack_stream(data: Dictionary) -> Dictionary:
	if not data.get("ablation_packets") is Array or not data.get("spall_events") is Array \
			or not data.get("active_shards") is int or not data.get("total_in_flight_mg") is int \
			or not _numbers(data, ["active_shards", "total_in_flight_mg", "mean_stress_ratio", "core_radius_m", "temperature_K"]) \
			or not _vectors(data, ["center"]) or not _unit_interval(data.get("redshift_quench")):
		return {}
	var header := data.duplicate()
	header.erase("ablation_packets")
	if not _is_value_tree(header, 0): return {}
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
