class_name SpellReadoutBus
extends RefCounted
## Detached, recursively read-only snapshots routed orthogonally by
## phenomenon_id, world_id, and optional cast_id.
## Supports castless passive auras / terrain / anomalous weather (zero cast_id)
## and event_id one-shot deduplication without dropping continuous snapshots (P0-T05).

const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const KINDS := [
	&"anchor_pose", &"realized_extent", &"support_pressure", &"compression_phase",
	&"structural_detach", &"stored_release", &"phase_fraction", &"comminution_stream",
	&"cast_lifecycle", &"body_custody", &"contact_settlement", &"conduction_pulse",
	&"solid_establishment", &"flow_transfer", &"surface_deposit",
	&"joint_seam_state", &"relation_custody", &"perceptual_channel", &"gate_aperture",
]
const CAST_STAGES := ["windup", "omen", "active", "release", "interrupted", "completed", "tail"]
const CAST_SCOPE := &"$cast"
const PHASES := [&"bare_well", &"compacted_solid", &"molten_reactor", &"degenerate_core", &"horizon_collapsed"]
const COMPRESSION_NUMBERS := ["mass_kg", "radius_m", "horizon_radius_m", "horizon_ratio",
	"temperature_K", "density_kg_m3", "tidal_pull_2m_N", "radiative_power_W", "pressure_index"]
const ORDER_PARAMETERS := ["compaction_progress", "melt_nucleation", "degenerate_crush",
	"redshift_quench", "horizon_closure"]
const PROVENANCE_MODES := ["in_situ_transform", "advected_gather", "arcane_creation"]
const MAX_SEEN_EVENTS := 4096

signal published(kind: StringName, payload: Dictionary)

var _latest: Dictionary[StringName, Dictionary] = {}
var _by_source: Dictionary[StringName, Dictionary] = {}
var _by_phenomenon: Dictionary = {}
var _by_world: Dictionary = {}
var _contexts_by_cast: Dictionary = {}
var _contexts_by_phenomenon: Dictionary = {}
var _cast_to_phenomenon: Dictionary = {}
var _seen_event_ids: Dictionary = {}
var _seen_event_order: Array[String] = []
var duplicate_event_drops := 0


func publish(kind: StringName, payload: Dictionary) -> bool:
	if not KINDS.has(kind):
		return false
	# P0-T05: Deduplicate explicit one-shot event_id receipts without dropping continuous snapshots.
	if _strings(payload, ["event_id"]):
		var ev_id := String(payload.event_id)
		if _seen_event_ids.has(ev_id):
			duplicate_event_drops += 1
			return false

	var enriched := _enrich_identity(payload)
	var packet := pack(kind, enriched)
	if packet.is_empty():
		# Paid reserve readiness is a lifecycle observation. A reserve ratio
		# alone supplies no energy or impulse to the release effects.
		if kind == &"stored_release" and _unit_interval(enriched.get("ratio")) \
				and enriched.get("reason") in ["reserve_ready", "reserve_low"] and _strings(enriched, ["process"]):
			var ready: bool = enriched.reason == "reserve_ready"
			var lc := {
				"step_id": enriched.process,
				"stage": "release" if ready else "interrupted",
				"progress": 1.0,
				"reserve_ratio": enriched.ratio,
				"charge_ready": ready,
			}
			for id_key in ["cast_id", "phenomenon_id", "phenomenon_generation", "source_kind"]:
				if enriched.has(id_key):
					lc[id_key] = enriched[id_key]
			return publish(&"cast_lifecycle", lc)
		var translated := _runner_sample(kind, enriched)
		if not translated.is_empty():
			packet = pack(kind, translated)
	if packet.is_empty():
		return false

	if _strings(packet, ["event_id"]):
		var committed_ev := String(packet.event_id)
		if _seen_event_ids.has(committed_ev):
			duplicate_event_drops += 1
			return false
		_record_event_id(committed_ev)

	_latest[kind] = packet
	var sources: Dictionary = _by_source.get(kind, {})
	var phen_prefix := String(packet.get("phenomenon_id", ""))
	var source_key := String(packet.get("step_id", ""))
	var scoped_key := (phen_prefix + "::" + source_key) if not phen_prefix.is_empty() else source_key
	sources[scoped_key] = packet
	if not phen_prefix.is_empty():
		sources[source_key] = packet
	_by_source[kind] = sources

	if not phen_prefix.is_empty():
		var p_key := StringName(phen_prefix)
		var p_map: Dictionary = _by_phenomenon.get(p_key, {})
		p_map[kind] = packet
		_by_phenomenon[p_key] = p_map

	if _strings(packet, ["world_id"]):
		var w_key := StringName(String(packet.world_id))
		var w_map: Dictionary = _by_world.get(w_key, {})
		w_map[kind] = packet
		_by_world[w_key] = w_map

	published.emit(kind, packet)
	return true


func _record_event_id(ev_id: String) -> void:
	_seen_event_ids[ev_id] = true
	_seen_event_order.append(ev_id)
	if _seen_event_order.size() > MAX_SEEN_EVENTS:
		var oldest: String = _seen_event_order.pop_front()
		_seen_event_ids.erase(oldest)


func _enrich_identity(payload: Dictionary) -> Dictionary:
	var has_cast := _strings(payload, ["cast_id"])
	var has_phen := _strings(payload, ["phenomenon_id"])
	if not has_cast and not has_phen:
		return payload
	var cast_str := String(payload.cast_id) if has_cast else ""
	var phen_str := String(payload.phenomenon_id) if has_phen else String(_cast_to_phenomenon.get(cast_str, ""))
	if phen_str.is_empty() and has_phen:
		return payload
	if phen_str.is_empty():
		return payload
	var ctx: Dictionary = _contexts_by_phenomenon.get(phen_str, _contexts_by_cast.get(cast_str, {}))
	if has_phen and (not ctx.has("phenomenon_generation") or payload.has("phenomenon_generation")):
		return payload
	var copy := payload.duplicate()
	copy.phenomenon_id = phen_str
	if not copy.has("phenomenon_generation") and ctx.has("phenomenon_generation"):
		copy.phenomenon_generation = int(ctx.phenomenon_generation)
	return copy


func latest(kind: StringName) -> Dictionary:
	if _latest.has(kind):
		return _latest[kind]
	var empty := {}
	empty.make_read_only()
	return empty


func latest_for_phenomenon(phenomenon_id: StringName, kind: StringName) -> Dictionary:
	var p_map: Dictionary = _by_phenomenon.get(phenomenon_id, {})
	if p_map.has(kind):
		return p_map[kind]
	var empty := {}
	empty.make_read_only()
	return empty


func latest_for_world(world_id: StringName, kind: StringName) -> Dictionary:
	var w_map: Dictionary = _by_world.get(world_id, {})
	if w_map.has(kind):
		return w_map[kind]
	var empty := {}
	empty.make_read_only()
	return empty


func samples(kind: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _by_source.has(kind):
		result.assign(_by_source[kind].values())
	result.make_read_only()
	return result


## Explicit full-fixture reset only. Never invoked automatically on cast start!
func clear() -> void:
	_latest.clear()
	_by_source.clear()
	_by_phenomenon.clear()
	_by_world.clear()
	_contexts_by_cast.clear()
	_contexts_by_phenomenon.clear()
	_cast_to_phenomenon.clear()
	_seen_event_ids.clear()
	_seen_event_order.clear()


## Register bindings for a phenomenon (with or without cast_id).
func register_phenomenon_context(phenomenon_id: StringName, bindings: Dictionary, generation: int = 0) -> void:
	var phen_str := String(phenomenon_id)
	if phen_str.is_empty():
		return
	var ctx := {"phenomenon_id": phen_str, "phenomenon_generation": generation}
	if _strings(bindings, ["cast_id"]):
		var cast_str := String(bindings.cast_id)
		ctx.cast_id = cast_str
		_cast_to_phenomenon[cast_str] = phen_str
	for key in ["caster_origin", "aim_ground", "locus", "heading"]:
		var value = bindings.get(key)
		if value is Vector3 and value.is_finite():
			ctx[key] = value
	if _strings(bindings, ["source_kind"]):
		ctx.source_kind = String(bindings.source_kind)
	_contexts_by_phenomenon[phen_str] = ctx
	if ctx.has("cast_id"):
		_contexts_by_cast[ctx.cast_id] = ctx


## Backward-compatible context registration for active casts.
func set_cast_context(bindings: Dictionary) -> void:
	var cast_str := String(bindings.get("cast_id", ""))
	var phen_str := String(bindings.get("phenomenon_id", cast_str))
	var gen := int(bindings.get("phenomenon_generation", 0))
	if not phen_str.is_empty():
		register_phenomenon_context(StringName(phen_str), bindings, gen)


func retire_phenomenon_context(phenomenon_id: StringName) -> void:
	var phen_str := String(phenomenon_id)
	var ctx: Dictionary = _contexts_by_phenomenon.get(phen_str, {})
	if ctx.has("cast_id"):
		var cast_str := String(ctx.cast_id)
		_contexts_by_cast.erase(cast_str)
		if _cast_to_phenomenon.get(cast_str) == phen_str:
			_cast_to_phenomenon.erase(cast_str)
	_contexts_by_phenomenon.erase(phen_str)


func _context_for(data: Dictionary) -> Dictionary:
	if _strings(data, ["phenomenon_id"]):
		var p := String(data.phenomenon_id)
		if _contexts_by_phenomenon.has(p):
			return _contexts_by_phenomenon[p]
	if _strings(data, ["cast_id"]):
		var c := String(data.cast_id)
		if _contexts_by_cast.has(c):
			return _contexts_by_cast[c]
	return {}


func _runner_sample(kind: StringName, data: Dictionary) -> Dictionary:
	var cast_str := String(data.get("cast_id", ""))
	var phen_str := String(data.get("phenomenon_id", _cast_to_phenomenon.get(cast_str, "")))
	var process := String(data.get("process", data.get("step_id", "")))
	var source := String(data.get("source", ""))
	if process.is_empty() and not cast_str.is_empty() and source.begins_with(cast_str + "/"):
		process = source.trim_prefix(cast_str + "/").get_slice("/", 0)
	var step := StringName(process) if not process.is_empty() else CAST_SCOPE
	var sample := {"step_id": step}
	if not cast_str.is_empty():
		sample.cast_id = cast_str
	if not phen_str.is_empty():
		sample.phenomenon_id = phen_str
	for id_key in ["phenomenon_generation", "world_id", "world_generation", "source_kind", "event_id"]:
		if data.has(id_key):
			sample[id_key] = data[id_key]

	var ctx := _context_for(data)
	var anchor := {}
	if not phen_str.is_empty():
		anchor = latest_for_phenomenon(StringName(phen_str), &"anchor_pose")
	if anchor.is_empty():
		var scoped_step := (phen_str + "::" + String(step)) if not phen_str.is_empty() else String(step)
		anchor = _by_source.get(&"anchor_pose", {}).get(scoped_step, _by_source.get(&"anchor_pose", {}).get(step, latest(&"anchor_pose")))

	match kind:
		&"cast_lifecycle":
			var state: String = data.get("state", "")
			var stage: String = {"started": "windup", "active": "active", "completed": "completed",
				"aborted": "interrupted", "finished": "completed"}.get(state, "")
			if stage.is_empty():
				return {}
			sample.merge({"stage": stage, "progress": 0.0 if state == "started" else 1.0,
				"reserve_ratio": 0.0, "charge_ready": false})
		&"anchor_pose":
			var at = data.get("position")
			if not at is Vector3:
				return {}
			var caster: Vector3 = ctx.get("caster_origin", at)
			var aim: Vector3 = ctx.get("aim_ground", at)
			var heading: Vector3 = data.get("heading", ctx.get("heading", caster.direction_to(aim)))
			sample.merge({"caster": caster, "aim_ground": aim, "locus": at,
				"heading": Vector3.FORWARD if heading.is_zero_approx() else heading})
		&"realized_extent":
			if not data.get("position") is Vector3:
				return {}
			var geometry: Dictionary = data.get("geometry", {})
			var radius = data.get("distance_m", geometry.get("radius_m", geometry.get("extent_m")))
			sample.merge({"center": data.position, "radius_m": radius, "segment_states": data.get("sections", [])})
			for key in ["pose", "arc_mix", "wind", "delta_g_m_s2", "field_GM"]:
				if data.has(key):
					sample[key] = data[key]
		&"support_pressure":
			var facts: Dictionary = data.get("facts", {})
			var changes: Dictionary = data.get("changes", {})
			var locality: Dictionary = data.get("locality", {})
			if changes.get("punctured", false):
				sample.merge({"active": true, "punctured": true, "load_ratio": facts.get("load_ratio", 1.0),
					"pressure_ratio": facts.get("max_pressure_ratio", 1.0), "contact_point": locality.get("position"),
					"normal": locality.get("normal", Vector3.UP), "hole_radius_m": facts.get("contact_radius_m", .08)})
				return sample
			var fallback_pt: Variant = locality.get("position", anchor.get("locus"))
			if not fallback_pt is Vector3 or not _quantity(data.get("load_ratio")):
				return {}
			sample.merge({"active": true, "load_ratio": data.load_ratio, "pressure_ratio": data.get("max_pressure_ratio", 0.0),
				"punctured": false, "contact_point": fallback_pt, "normal": Vector3.UP})
		&"structural_detach":
			var receivers: Array = data.get("receivers", [])
			if receivers.is_empty():
				return {}
			var facts: Dictionary = data.get("facts", {})
			var changes: Dictionary = data.get("changes", {})
			var locality: Dictionary = data.get("locality", {})
			sample.merge({"world_id": receivers[0], "tier": facts.get("tier", changes.get("tier", "mortared_stone")),
				"position": locality.get("position"), "size_m": changes.get("size_m", .5),
				"weakening_factor": facts.get("thermal_weakening", 1.0)})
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
			sample.merge({"position": locality.get("position"), "normal": normal,
				"actor_hit": facts.get("actor_hit", "knight" in data.get("receivers", [])), "medium": facts.get("medium", ""),
				"event": "blocked" if changes.get("local_block", false) else "impact", "impulse_Ns": impulse})
		&"compression_phase":
			var state: Dictionary = data.get("state", {})
			sample.merge(state)
			for key in ["captured_count", "field_GM", "swirl_bodies", "field_radius_m", "position"]:
				if data.has(key):
					sample[key] = data[key]
		&"comminution_stream":
			var compression := {}
			if not phen_str.is_empty():
				compression = latest_for_phenomenon(StringName(phen_str), &"compression_phase")
			if compression.is_empty():
				compression = _by_source.get(&"compression_phase", {}).get(step, {})
			if compression.is_empty():
				return {}
			sample.assign(data)
			sample.step_id = step
			sample.merge({"center": compression.get("position"), "core_radius_m": compression.radius_m,
				"temperature_K": compression.temperature_K, "redshift_quench": compression.redshift_quench})
		_:
			return {}
	return sample


static func compression_sample(mass_mg: int, field_G: float, work_J: float, captured_count: int,
		field_GM: float, swirl_bodies: Array = []) -> Dictionary:
	var state := Scales.evaluate_compression_state(mass_mg, field_G, work_J)
	state.merge({"captured_count": captured_count, "field_GM": field_GM, "swirl_bodies": swirl_bodies})
	return pack(&"compression_phase", state)


static func pack(kind: StringName, data: Dictionary) -> Dictionary:
	if kind == &"comminution_stream":
		return _pack_stream(data)
	if not _is_value_tree(data, 0):
		return {}
	var packet := {}
	match kind:
		&"anchor_pose":
			var caster = data.get("caster")
			if not (caster is Vector3 or caster is Transform3D) or not _vectors(data, ["aim_ground", "locus", "heading"]) \
					or data.heading.is_zero_approx():
				return {}
			packet = {"caster": caster, "aim_ground": data.aim_ground, "locus": data.locus, "heading": data.heading.normalized()}
		&"realized_extent":
			if not _numbers(data, ["radius_m"]) or not data.get("segment_states", []) is Array \
					or not data.get("covered_bodies", []) is Array:
				return {}
			packet = {"radius_m": data.radius_m, "segment_states": data.get("segment_states", []),
				"covered_bodies": data.get("covered_bodies", [])}
			var sections: Array[Dictionary] = []
			for sample in packet.segment_states:
				if not sample is Dictionary or not sample.get("alive") is bool:
					return {}
				var section := {}
				section.assign(sample)
				section.merge({"disturbed": 0.0, "position": Vector3.ZERO, "normal": Vector3.ZERO})
				if not _numbers(section, ["disturbed"]) or not _vectors(section, ["position", "normal"]):
					return {}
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
					or not data.get("active") is bool or not data.get("punctured") is bool or data.normal.is_zero_approx():
				return {}
			packet = {"active": data.active, "load_ratio": data.load_ratio, "pressure_ratio": data.pressure_ratio,
				"punctured": data.punctured, "contact_point": data.contact_point, "normal": data.normal.normalized()}
			if _quantity(data.get("hole_radius_m")): packet.hole_radius_m = data.hole_radius_m
		&"compression_phase":
			var index = data.get("phase_index")
			if not index is int or index < 0 or index >= PHASES.size() or data.get("phase") != PHASES[index] \
					or not _numbers(data, COMPRESSION_NUMBERS) \
					or not ORDER_PARAMETERS.all(func(key): return _unit_interval(data.get(key))):
				return {}
			packet = {"phase": PHASES[index], "phase_index": index}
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
			if data.get("stored_release") is Dictionary:
				var offer := pack(&"stored_release", data.stored_release)
				if not offer.is_empty(): packet.stored_release = offer
		&"structural_detach":
			if not _strings(data, ["world_id", "tier"]) or not Scales.STRUCTURAL_TIERS.has(String(data.tier)) \
					or not _vectors(data, ["position"]) or not _numbers(data, ["weakening_factor"]):
				return {}
			var size = data.get("size_m")
			if not (size is Vector3 and size[size.min_axis_index()] >= 0.0) and not _quantity(size):
				return {}
			packet = {"world_id": String(data.world_id), "tier": String(data.tier), "position": data.position,
				"size_m": size, "weakening_factor": clampf(data.weakening_factor, 0.0, 1.0)}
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
			if not _strings(data, ["mode"]) or not _numbers(data, ["kinetic_J", "thermal_J", "curvature_J", "radius_m"]):
				return {}
			packet = {"mode": String(data.mode), "kinetic_J": data.kinetic_J, "thermal_J": data.thermal_J,
				"curvature_J": data.curvature_J, "radius_m": data.radius_m}
			if data.get("position") is Vector3: packet.position = data.position
		&"phase_fraction":
			if not _numbers(data, ["fraction"]) or not _vectors(data, ["bed", "footprint"]) \
					or data.footprint[data.footprint.min_axis_index()] < 0.0:
				return {}
			packet = {"fraction": clampf(data.fraction, 0.0, 1.0), "bed": data.bed, "footprint": data.footprint}
			if data.get("waterline_y") is float or data.get("waterline_y") is int:
				packet.waterline_y = float(data.waterline_y)
			if data.get("subgrid_spatial") is bool:
				packet.subgrid_spatial = data.subgrid_spatial
			if data.get("locus") is Vector3:
				packet.locus = data.locus
			if data.get("grid_dims") is Vector2i:
				packet.grid_dims = data.grid_dims
			if data.get("h_ice_field") is Array:
				packet.h_ice_field = data.h_ice_field
			for num_key in ["max_h_ice_m", "mean_h_ice_m", "bearing_capacity_N"]:
				if _quantity(data.get(num_key)):
					packet[num_key] = float(data[num_key])
			for int_key in ["ice_mass_mg", "total_mass_mg", "capped_cells"]:
				if data.get(int_key) is int and data[int_key] >= 0:
					packet[int_key] = data[int_key]
		&"cast_lifecycle":
			if not _strings(data, ["step_id"]) or data.get("stage") not in CAST_STAGES \
					or not _unit_interval(data.get("progress")) or not _unit_interval(data.get("reserve_ratio")) \
					or not data.get("charge_ready") is bool:
				return {}
			packet = {"stage": String(data.stage), "progress": data.progress,
				"reserve_ratio": data.reserve_ratio, "charge_ready": data.charge_ready}
		&"body_custody":
			if not _strings(data, ["medium", "phase"]) or not _vectors(data, ["locus", "aim"]) \
					or not data.get("bodies") is Array or not data.bodies.all(func(body): return body is Vector3):
				return {}
			if not _strings(data, ["step_id"]) and not _strings(data, ["world_id"]):
				return {}
			packet = {"medium": String(data.medium), "bodies": data.bodies, "locus": data.locus,
				"aim": data.aim, "phase": String(data.phase)}
		&"contact_settlement":
			var impulse = data.get("impulse_Ns")
			if not _strings(data, ["event"]) or not (data.get("medium") is String or data.get("medium") is StringName) \
					or not _vectors(data, ["position", "normal"]) \
					or data.normal.is_zero_approx() or not data.get("actor_hit") is bool \
					or not (_quantity(impulse) or impulse is Vector3):
				return {}
			if not _strings(data, ["step_id"]) and not _strings(data, ["world_id"]) and not _strings(data, ["phenomenon_id"]):
				return {}
			packet = {"position": data.position, "normal": data.normal.normalized(), "actor_hit": data.actor_hit,
				"medium": String(data.medium), "event": String(data.event), "impulse_Ns": impulse}
		&"conduction_pulse":
			if not _strings(data, ["step_id"]) or not data.get("nodes") is Dictionary \
					or not data.get("route") is Array or not data.get("payload") is Dictionary:
				return {}
			for node in data.nodes.values():
				if not node is Vector3 and not (node is Dictionary and node.get("position") is Vector3):
					return {}
			packet = {"nodes": data.nodes, "route": data.route, "payload": data.payload}
		&"solid_establishment":
			if not _strings(data, ["world_id", "provenance_mode"]) \
					or String(data.provenance_mode) not in PROVENANCE_MODES \
					or not data.get("mass_mg") is int or data.mass_mg < 0 \
					or not _vectors(data, ["envelope_min", "envelope_max", "center_of_mass"]):
				return {}
			packet = {
				"world_id": String(data.world_id),
				"medium": String(data.get("medium", "ice")),
				"provenance_mode": String(data.provenance_mode),
				"anchor_mode": String(data.get("anchor_mode", "ground_rooted")),
				"active": bool(data.get("active", true)),
				"mass_mg": int(data.mass_mg),
				"source_deducted_mg": int(data.get("source_deducted_mg", data.mass_mg)),
				"envelope_min": data.envelope_min,
				"envelope_max": data.envelope_max,
				"center_of_mass": data.center_of_mass,
				"headroom_blocked": bool(data.get("headroom_blocked", false)),
				"source_exhausted": bool(data.get("source_exhausted", false)),
			}
			if data.get("pose") is Transform3D: packet.pose = data.pose
			if data.get("base_position") is Vector3: packet.base_position = data.base_position
			if data.get("size_m") is Vector3: packet.size_m = data.size_m
			if data.get("inertia") is Vector3: packet.inertia = data.inertia
			if data.get("growth_axis") is Vector3: packet.growth_axis = data.growth_axis
			if _quantity(data.get("length_m")): packet.length_m = float(data.length_m)
			if data.get("pre_cut_visibility_toggles") is int:
				packet.pre_cut_visibility_toggles = int(data.pre_cut_visibility_toggles)
		&"flow_transfer":
			if not _strings(data, ["medium"]) or not data.get("transferred_mg") is int or data.transferred_mg < 0:
				return {}
			packet = {
				"medium": String(data.medium),
				"transferred_mg": int(data.transferred_mg),
				"rate_mg_s": float(data.get("rate_mg_s", 0.0)),
				"thickness_m": float(data.get("thickness_m", 0.0)),
			}
			for k in ["source_id", "target_id"]:
				if _strings(data, [k]): packet[k] = String(data[k])
		&"surface_deposit":
			if not _strings(data, ["world_id", "medium"]) or not _numbers(data, ["thickness_m"]) \
					or not data.get("mass_mg") is int or data.mass_mg < 0:
				return {}
			packet = {
				"world_id": String(data.world_id),
				"medium": String(data.medium),
				"thickness_m": float(data.thickness_m),
				"mass_mg": int(data.mass_mg),
				"remaining_stock_mg": int(data.get("remaining_stock_mg", 0)),
				"area_m2": float(data.get("area_m2", 1.0)),
			}
			if data.get("position") is Vector3:
				packet.position = data.position
		&"joint_seam_state":
			if not _strings(data, ["world_id", "seam_id"]) or not data.get("locked") is bool:
				return {}
			packet = {"world_id": String(data.world_id), "seam_id": String(data.seam_id),
				"locked": data.locked, "load_ratio": float(data.get("load_ratio", 0.0))}
		&"relation_custody":
			if not _strings(data, ["relation_id", "state"]):
				return {}
			packet = {"relation_id": String(data.relation_id), "state": String(data.state),
				"controller": String(data.get("controller", ""))}
		&"perceptual_channel":
			if not _strings(data, ["channel"]) or not _unit_interval(data.get("transmission", 1.0)):
				return {}
			packet = {"channel": String(data.channel), "transmission": float(data.get("transmission", 1.0)),
				"active": bool(data.get("active", true))}
		&"gate_aperture":
			if not _strings(data, ["portal_id"]) or not _unit_interval(data.get("open_ratio", 0.0)):
				return {}
			packet = {"portal_id": String(data.portal_id), "open_ratio": float(data.get("open_ratio", 0.0)),
				"clearance_ok": bool(data.get("clearance_ok", true))}
		_:
			return {}

	for str_key in ["step_id", "cast_id", "phenomenon_id", "world_id", "source_kind", "event_id"]:
		if _strings(data, [str_key]):
			packet[str_key] = String(data[str_key])
	for gen_key in ["phenomenon_generation", "world_generation"]:
		if data.get(gen_key) is int and int(data[gen_key]) >= 0:
			packet[gen_key] = int(data[gen_key])
	return _freeze(packet)


static func _pack_stream(data: Dictionary) -> Dictionary:
	if not data.get("ablation_packets") is Array or not data.get("spall_events") is Array \
			or not data.get("active_shards") is int or not data.get("total_in_flight_mg") is int \
			or not _numbers(data, ["active_shards", "total_in_flight_mg", "mean_stress_ratio", "core_radius_m", "temperature_K"]) \
			or not _vectors(data, ["center"]) or not _unit_interval(data.get("redshift_quench")):
		return {}
	for key in data:
		if key != "ablation_packets" and not _is_value_tree(data[key], 1):
			return {}
	var packets: Array = []
	for row in data.ablation_packets:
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
	var packet := {"ablation_packets": packets, "spall_events": _freeze(data.spall_events)}
	for key in ["active_shards", "total_in_flight_mg", "mean_stress_ratio", "center", "core_radius_m", "temperature_K", "redshift_quench"]:
		packet[key] = data[key]
	for str_key in ["step_id", "cast_id", "phenomenon_id", "world_id", "source_kind", "event_id"]:
		if _strings(data, [str_key]):
			packet[str_key] = String(data[str_key])
	for gen_key in ["phenomenon_generation", "world_generation"]:
		if data.get(gen_key) is int and int(data[gen_key]) >= 0:
			packet[gen_key] = int(data[gen_key])
	packet.make_read_only()
	return packet


static func _is_value_tree(value: Variant, depth: int) -> bool:
	if depth > 32: return false
	if value is Dictionary:
		for key in value:
			if not (key is String or key is StringName or key is int) or not _is_value_tree(value[key], depth + 1): return false
	elif value is Array:
		for entry in value:
			if not _is_value_tree(entry, depth + 1): return false
	elif value is Vector3 or value is Vector2 or value is Vector2i or value is Transform3D or value is Basis or value is Quaternion:
		return value.is_finite() if not value is Vector2i else true
	elif value is float: return is_finite(value)
	elif value is PackedStringArray or value is PackedFloat32Array or value is PackedInt64Array: return true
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
