class_name SpellReadoutBus
extends RefCounted
## Detached, recursively read-only snapshots routed orthogonally by
## phenomenon_id, world_id, and optional cast_id.
## Supports castless passive auras / terrain / anomalous weather (zero cast_id)
## and event_id one-shot deduplication without dropping continuous snapshots (P0-T05).

const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const KINDS := [
	&"thermal_field", &"gas_release", &"surface_motion",
	&"anchor_pose", &"realized_extent", &"support_pressure", &"compression_phase",
	&"structural_detach", &"stored_release", &"phase_fraction", &"comminution_stream",
	&"cast_lifecycle", &"body_custody", &"contact_settlement", &"conduction_pulse",
	&"solid_establishment", &"flow_transfer", &"surface_deposit",
	&"joint_seam_state", &"relation_custody", &"perceptual_channel", &"gate_aperture",
]
const MODULATED_KINDS := [&"solid_establishment", &"flow_transfer", &"phase_fraction", &"structural_detach", &"contact_settlement", &"surface_deposit"]
const MODULATION_KEYS := [&"sigma_mass", &"sigma_flux", &"sigma_impulse", &"porosity_air"]
const CAST_STAGES := ["windup", "omen", "active", "release", "interrupted", "completed", "tail"]
const CAST_SCOPE := &"$cast"
const PHASES := [&"bare_well", &"compacted_solid", &"molten_reactor", &"degenerate_core", &"horizon_collapsed"]
const COMPRESSION_NUMBERS := ["mass_kg", "radius_m", "horizon_radius_m", "horizon_ratio",
	"temperature_K", "density_kg_m3", "tidal_pull_2m_N", "radiative_power_W", "pressure_index"]
const ORDER_PARAMETERS := ["compaction_progress", "melt_nucleation", "degenerate_crush",
	"redshift_quench", "horizon_closure"]
const PROVENANCE_MODES := ["in_situ_transform", "advected_gather", "arcane_creation"]
const MAX_SEEN_EVENTS := 4096

static var _modulation_uniforms: Dictionary = {}
static var _cache_owners := 0


static func clear_static_caches() -> void:
	_modulation_uniforms.clear()


static func acquire_cache_owner() -> void:
	_cache_owners += 1


static func release_cache_owner() -> void:
	_cache_owners = maxi(0, _cache_owners - 1)
	if _cache_owners == 0:
		clear_static_caches()

signal published(kind: StringName, payload: Dictionary)

const FilmRows = preload("res://art_kit/stage/film_rows.gd")
var _film_rows := FilmRows.new()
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


var _thermal_frames := {}
var _last_thermal_active := false


func record_thermal_emitter(emitter: Dictionary) -> void:
	if not _valid_emitter(emitter):
		return
	var frame := Engine.get_physics_frames()
	begin_thermal_frame()
	_thermal_frames[frame].append(emitter.duplicate())


func begin_thermal_frame() -> void:
	var frame := Engine.get_physics_frames()
	if not _thermal_frames.has(frame):
		_thermal_frames[frame] = []
		_flush_thermal_frame.call_deferred(frame)


func _flush_thermal_frame(frame: int) -> void:
	if not _thermal_frames.has(frame):
		return
	var emitters: Array = _thermal_frames[frame]
	_thermal_frames.erase(frame)
	if not emitters.is_empty() or _last_thermal_active:
		publish(&"thermal_field", {"emitters": emitters, "physics_frame": frame})
	_last_thermal_active = not emitters.is_empty()


static func _valid_emitter(value: Variant) -> bool:
	return value is Dictionary and value.size() == 4 and _vectors(value, ["center"]) 		and _quantity(value.get("radius_m")) and typeof(value.get("flux_w")) == TYPE_FLOAT 		and is_finite(value.flux_w) and typeof(value.get("source_world_id")) == TYPE_STRING_NAME 		and not value.source_world_id.is_empty()


func publish(kind: StringName, payload: Dictionary) -> bool:
	if not KINDS.has(kind):
		return false
	# P0-T05: Deduplicate explicit one-shot event_id receipts without dropping continuous snapshots.
	if _strings(payload, ["event_id"]):
		var ev_id := String(payload.event_id)
		if _seen_event_ids.has(ev_id):
			duplicate_event_drops += 1
			return false

	var enriched := payload if kind == &"thermal_field" else _enrich_identity(payload)
	var packet := _pack(kind, enriched, _film_rows)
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
	_film_rows = FilmRows.new()
	_thermal_frames.clear()
	_last_thermal_active = false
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
			var radius = data.get("radius_m", data.get("distance_m", geometry.get("radius_m", geometry.get("extent_m"))))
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
				"punctured": false, "contact_point": fallback_pt, "normal": locality.get("normal", Vector3.UP)})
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
			for key in ["cavity_locus", "stress_axis", "irregular_seed", "shard_ids", "retained_mass_mg",
				"released_mass_mg", "anchor_mode", "medium_profile", "punctured", "parent_pose",
				"parent_envelope_min", "parent_envelope_max", "stump_cut_planes", "shard_cut_planes", "shard_centroids_local",
				"stump_plane_cells", "shard_bases_parent_local"]:
				if changes.has(key) or facts.has(key) or locality.has(key):
					sample[key] = changes.get(key, facts.get(key, locality.get(key)))
		&"contact_settlement":
			var facts: Dictionary = data.get("facts", {})
			var changes: Dictionary = data.get("changes", {})
			var locality: Dictionary = data.get("locality", {})
			var impulse = changes.get("contact_impulse_Ns", changes.get("applied_impulse_Ns", changes.get("dissipated_Ns",
				changes.get("impulse_Ns", facts.get("estimated_normal_impulse_Ns", 0.0)))))
			var normal: Variant = locality.get("normal")
			if not normal is Vector3 or normal.is_zero_approx():
				normal = Vector3.UP
			sample.merge({"position": locality.get("position"), "normal": normal,
				"actor_hit": facts.get("actor_hit", false), "medium": facts.get("medium", facts.get("medium_profile", "")),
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
	if kind in MODULATED_KINDS:
		var facts: Dictionary = data.get("facts", {})
		var changes: Dictionary = data.get("changes", {})
		for key in ["mass_mg", "original_mass_mg", "latent_flux_w", "porosity_air", "impulse_ns", "impulse_Ns", "estimated_normal_impulse_Ns"]:
			var value: Variant = data.get(key, changes.get(key, facts.get(key)))
			if value != null and not sample.has(key):
				sample[key] = value
	return sample


static func compression_sample(mass_mg: int, field_G: float, work_J: float, captured_count: int,
		field_GM: float, swirl_bodies: Array = []) -> Dictionary:
	var state := Scales.evaluate_compression_state(mass_mg, field_G, work_J)
	state.merge({"captured_count": captured_count, "field_GM": field_GM, "swirl_bodies": swirl_bodies})
	return pack(&"compression_phase", state)


static func pack(kind: StringName, data: Dictionary) -> Dictionary:
	return _pack(kind, data, null)


static func _pack(kind: StringName, data: Dictionary, film_rows: FilmRows) -> Dictionary:
	if kind == &"comminution_stream":
		return _pack_stream(data)
	if not _is_value_tree(data, 0):
		return {}
	var packet := {}
	match kind:
		&"gas_release":
			if not data.get("bounds") is AABB or not _strings(data,["world_id"]) or not data.get("step") is int \
					or not data.get("ground") is bool or not _numbers(data,["pitch","dt"]) or data.pitch<.04 or data.dt<=0. or data.dt>.101: return {}
			var n: Vector3 = (data.bounds.size/data.pitch).round()
			if n.x<4 or n.y<4 or n.z<4 or n.x*n.y*n.z>262144: return {}
			if not data.get("field") is PackedByteArray or data.field.size()!=int(n.x*n.y*n.z)*64 \
					or not data.get("lights") is PackedByteArray or data.lights.size()%16 \
					or not data.get("fragments") is PackedByteArray or data.fragments.size()%32: return {}
			var emissions: Variant = data.get("emissions",PackedByteArray())
			if not emissions is PackedByteArray: return {}
			var points := 0
			var has_cover := false
			if not emissions.is_empty():
				var count := int(n.x*n.y*n.z)
				var prefix := ((count>>2)+1)*16
				if emissions.size()<prefix or emissions.decode_u32(0)!=0: return {}
				points = emissions.decode_u32(4*count)
				# Optional 4³ visibility mask per host cell, padded in pairs.
				var tail: int = emissions.size()-prefix-32*points
				has_cover = tail==((count+1)>>1)*16
				if tail!=0 and not has_cover: return {}
			packet = {"bounds":data.bounds,"ground":data.ground,"pitch":data.pitch,"step":data.step,"dt":data.dt,
				"field":data.field,"emissions":emissions,"emission_count":points,"has_cover":has_cover,
				"lights":data.lights,"fragments":data.fragments}
			for field in ["thermal_j","soot_mg","steam_mg","peak_m_s"]:
				if not data.has(field): continue
				if not _numbers(data,[field]): return {}
				packet[field] = data[field]
		&"thermal_field":
			if not data.get("emitters") is Array or not data.emitters.all(_valid_emitter):
				return {}
			var sample := {"emitters": data.emitters}
			if data.get("physics_frame") is int and data.physics_frame >= 0:
				sample.physics_frame = data.physics_frame
			return _freeze(sample)
		&"anchor_pose":
			var caster = data.get("caster")
			if not (caster is Vector3 or caster is Transform3D) or not _vectors(data, ["aim_ground", "locus", "heading"]) \
					or data.heading.is_zero_approx():
				return {}
			packet = {"caster": caster, "aim_ground": data.aim_ground, "locus": data.locus, "heading": data.heading.normalized()}
		&"realized_extent":
			var raw_sections = data.get("segment_states", data.get("sections", []))
			if not _numbers(data, ["radius_m"]) or not raw_sections is Array \
					or not data.get("covered_bodies", []) is Array:
				return {}
			packet = {"radius_m": data.radius_m, "segment_states": raw_sections,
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
			elif data.get("position") is Vector3: packet.center = data.position
			if data.get("wind") is Vector3 and data.wind.is_finite():
				packet.wind = data.wind
				if _finite_scalar(data.get("wind_path_m")):
					packet.wind_path_m = data.wind_path_m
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
			if _quantity(data.get("contact_radius_m")): packet.contact_radius_m = float(data.contact_radius_m)
			if _quantity(data.get("reaction_N")): packet.reaction_N = float(data.reaction_N)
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
			for key in ["cavity_locus", "stress_axis", "normal"]:
				if data.has(key):
					if not data[key] is Vector3: return {}
					packet[key] = data[key]
			if data.has("irregular_seed"):
				if not data.irregular_seed is int: return {}
				packet.irregular_seed = data.irregular_seed
			if data.has("shard_ids"):
				if not data.shard_ids is Array and not data.shard_ids is PackedStringArray: return {}
				packet.shard_ids = Array(data.shard_ids)
			for key in ["retained_mass_mg", "released_mass_mg"]:
				if data.get(key) is int and data[key] >= 0:
					packet[key] = data[key]
			for key in ["anchor_mode", "medium_profile", "medium", "fracture_mode", "detached_world_id"]:
				if _strings(data, [key]):
					packet[key] = String(data[key])
			if data.get("punctured") is bool:
				packet.punctured = data.punctured
			if data.get("parent_pose") is Transform3D:
				packet.parent_pose = data.parent_pose
			for key in ["parent_envelope_min", "parent_envelope_max"]:
				if data.get(key) is Vector3:
					packet[key] = data[key]
			if data.has("stump_cut_planes"):
				if not _plane_list(data.stump_cut_planes):
					return {}
				packet.stump_cut_planes = data.stump_cut_planes
			if data.has("shard_cut_planes"):
				if not data.shard_cut_planes is Dictionary or not data.shard_cut_planes.values().all(_plane_list):
					return {}
				packet.shard_cut_planes = data.shard_cut_planes
			if data.has("shard_centroids_local"):
				if not data.shard_centroids_local is Dictionary \
						or not data.shard_centroids_local.values().all(func(point): return point is Vector3):
					return {}
				packet.shard_centroids_local = data.shard_centroids_local
			if data.has("stump_plane_cells"):
				if not data.stump_plane_cells is Array or not data.stump_plane_cells.all(_plane_list):
					return {}
				packet.stump_plane_cells = data.stump_plane_cells
			if data.has("shard_bases_parent_local"):
				if not data.shard_bases_parent_local is Dictionary \
						or not data.shard_bases_parent_local.values().all(func(basis): return basis is Basis):
					return {}
				packet.shard_bases_parent_local = data.shard_bases_parent_local
			if data.get("stump_mount") is int and data.stump_mount > 0:
				packet.stump_mount = data.stump_mount
			if data.get("shard_mounts") is Dictionary and data.shard_mounts.values().all(func(id): return id is int and id > 0):
				packet.shard_mounts = data.shard_mounts
			if data.get("shard_geometry") is Dictionary:
				var geometry: Dictionary = data.shard_geometry
				if not geometry.values().all(func(part):
					return part is Dictionary and part.get("vertices") is PackedVector3Array 						and part.get("tags") is Array and part.vertices.size() == part.tags.size() 						and part.vertices.size() % 3 == 0 and part.tags.all(func(tag): return tag in [0, 1])):
					return {}
				packet.shard_geometry = geometry
			if data.get("pool_partition") is bool:
				packet.pool_partition = data.pool_partition
		&"stored_release":
			if not _strings(data, ["mode"]) or not _numbers(data, ["kinetic_J", "thermal_J", "curvature_J", "radius_m"]):
				return {}
			packet = {"mode": String(data.mode), "kinetic_J": data.kinetic_J, "thermal_J": data.thermal_J,
				"curvature_J": data.curvature_J, "radius_m": data.radius_m}
			if data.get("position") is Vector3: packet.position = data.position
		&"phase_fraction":
			if data.has("moving_phase") and not _moving_valid(data): return {}
			var bed_v: Variant = data.get("bed", data.get("position"))
			var fp_v: Variant = data.get("footprint", Vector3(0.4, 0.4, 0.4) if String(data.get("mode", "")) == "melt" else null)
			if not _numbers(data, ["fraction"]) or not bed_v is Vector3 or not (bed_v as Vector3).is_finite() \
					or not fp_v is Vector3 or not (fp_v as Vector3).is_finite() \
					or fp_v[fp_v.min_axis_index()] < 0.0:
				return {}
			packet = {"fraction": clampf(data.fraction, 0.0, 1.0), "bed": bed_v, "footprint": fp_v}
			if data.has("moving_phase"): packet.moving_phase = data.moving_phase
			if data.has("liquid_m3") or data.has("solid_m3"):
				if not _quantity(data.get("liquid_m3")) or not _quantity(data.get("solid_m3")) \
						or not _numbers(data, ["angle_rad", "angular_speed_rad_s"]) or not _vectors(data, ["velocity"]):
					return {}
				for key in ["liquid_m3", "solid_m3", "angle_rad", "angular_speed_rad_s", "velocity"]:
					packet[key] = data[key]
			if data.get("delta_ice_mg") is int:
				packet.delta_ice_mg = data.delta_ice_mg
			if _quantity(data.get("dt_s")):
				packet.dt_s = float(data.dt_s)
			if data.get("waterline_y") is float or data.get("waterline_y") is int:
				packet.waterline_y = float(data.waterline_y)
			if data.get("subgrid_spatial") is bool:
				packet.subgrid_spatial = data.subgrid_spatial
			if data.get("grid_dims") is Vector2i and (data.grid_dims as Vector2i).x > 0 and (data.grid_dims as Vector2i).y > 0:
				packet.grid_dims = data.grid_dims
			for field_key in ["h_ice_field", "h_water_field", "dry_cells", "broken_cells"]:
				if data.get(field_key) is Array:
					packet[field_key] = data[field_key]
			if data.get("locus") is Vector3:
				packet.locus = data.locus
			if data.get("heat_locus_world") is Vector3:
				packet.heat_locus_world = data.heat_locus_world
			if data.get("position") is Vector3:
				packet.position = data.position
			if _strings(data, ["mode"]):
				packet.mode = String(data.mode)
			for num_key in ["max_h_ice_m", "mean_h_ice_m", "bearing_capacity_N", "melt_progress", "slump_progress", "drip_rate_mg_s", "heat_radius_m"]:
				if _quantity(data.get(num_key)):
					packet[num_key] = float(data[num_key])
			if data.get("neck_locus_world") is Vector3 and (data.neck_locus_world as Vector3).is_finite():
				packet.neck_locus_world = data.neck_locus_world
			for arr_key in ["part_neck_ratios", "part_wet_sheen"]:
				if data.get(arr_key) is PackedFloat32Array or data.get(arr_key) is Array:
					packet[arr_key] = PackedFloat32Array(data[arr_key])
			if _unit_interval(data.get("partition_mass_fraction")):
				packet.partition_mass_fraction = float(data.partition_mass_fraction)
			for int_key in ["ice_mass_mg", "total_mass_mg", "capped_cells", "initial_mass_mg", "remaining_mass_mg", "melted_delta_mg"]:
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
			if data.has("velocities") or data.has("masses_kg"):
				var velocities: Variant = data.get("velocities")
				var masses: Variant = data.get("masses_kg")
				if not velocities is Array or velocities.size() != data.bodies.size() \
						or not velocities.all(func(v): return v is Vector3 and v.is_finite()) \
						or not masses is Array or masses.size() != data.bodies.size() or not masses.all(_quantity):
					return {}
				packet.velocities = velocities
				packet.masses_kg = masses
			if data.has("members"):
				if not data.members is Array or data.members.size() != data.bodies.size() \
						or not packet.has("masses_kg") or not data.get("physics_tick") is int:
					return {}
				var seen := {}
				var members := []
				for member in data.members:
					if not member is Dictionary or not _strings(member, ["world_id"]) \
							or seen.has(member.world_id) or not member.get("world_generation") is int \
							or member.world_generation < 1 or not member.get("applied_impulse_Ns") is Vector3 \
							or not member.applied_impulse_Ns.is_finite():
						return {}
					seen[member.world_id] = true
					members.append({"world_id": String(member.world_id), "world_generation": member.world_generation,
						"medium": String(member.get("medium", "")), "applied_impulse_Ns": member.applied_impulse_Ns})
				packet.members = members
				packet.physics_tick = data.physics_tick
				var ends: Variant = data.get("support_ends")
				if ends is PackedVector3Array and ends.size()==2 and ends[0].is_finite() and ends[1].is_finite() \
						and _quantity(data.get("support_radius")):
					packet.support_ends = ends
					packet.support_radius = data.support_radius
			if _strings(data, ["custody_subphase"]): packet.custody_subphase = String(data.custody_subphase)
			if data.get("launch_impulse_dir") is Vector3: packet.launch_impulse_dir = data.launch_impulse_dir
			if data.get("angular_velocity") is Vector3 and (data.angular_velocity as Vector3).is_finite():
				packet.angular_velocity = data.angular_velocity
			if data.get("spine_points") is Array or data.get("spine_points") is PackedVector3Array:
				var sp_arr: Array = []
				for pt in data.spine_points:
					if pt is Vector3 and (pt as Vector3).is_finite():
						sp_arr.append(pt)
				if not sp_arr.is_empty():
					packet.spine_points = sp_arr
			for f_key in ["tube_radii_m", "tube_shell_ice", "tube_frazil_slush", "tube_core_lock", "tube_turbulence", "tube_flow_phase", "tube_stress_ratio"]:
				if data.get(f_key) is PackedFloat32Array or data.get(f_key) is Array:
					packet[f_key] = PackedFloat32Array(data[f_key])
		&"surface_motion":
			if not _strings(data,["world_id"]) or not data.get("world_generation") is int or data.world_generation<0 \
					or not data.get("revision") is int or data.revision<0 or not data.get("omitted") is int or data.omitted<0 \
					or not data.get("bed_y") is float or not _quantity(data.get("dt_s")) or data.dt_s<=0. or data.dt_s>.1 or not _vectors(data,["gravity"]) \
					or not data.get("sites") is Array or data.sites.size()>48 or not data.get("poses") is Dictionary or data.poses.size()>48:
				return {}
			for key in data.poses:
				var item: Variant = data.poses[key]
				if not key is String or key.is_empty() or not item is Dictionary or item.size()!=3 \
						or not item.get("pose") is Transform3D or not _vectors(item,["linear","spin"]): return {}
			for hit in data.sites:
				if not hit is Dictionary or hit.size()!=11 or not _strings(hit,["material"]) or not hit.get("owner") is String \
						or (hit.owner and not data.poses.has(hit.owner)) or not hit.get("bed") is bool or not _unit_interval(hit.get("wet")) \
						or not _vectors(hit,["at","normal","slip"]) or not hit.normal.is_normalized(): return {}
				for k in ["normal_ns","shear_ns","impact_j","rub_j"]:
					if not _quantity(hit.get(k)): return {}
			packet = {"dt_s":data.dt_s,"revision":data.revision,"gravity":data.gravity,"bed_y":data.bed_y,
				"sites":data.sites,"poses":data.poses,"omitted":data.omitted}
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
			if _strings(data, ["response"]):
				packet.response = String(data.response)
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
			if _quantity(data.get("max_length_m")): packet.max_length_m = float(data.max_length_m)
			if _quantity(data.get("load_stress_ratio")): packet.load_stress_ratio = float(data.load_stress_ratio)
			if _unit_interval(data.get("freeze_front_progress")): packet.freeze_front_progress = float(data.freeze_front_progress)
			if data.get("carrier_handed_off") is bool: packet.carrier_handed_off = data.carrier_handed_off
			if data.get("surge_direction") is Vector3: packet.surge_direction = data.surge_direction
		&"flow_transfer":
			if not _strings(data, ["medium"]) or not data.get("transferred_mg") is int or data.transferred_mg < 0:
				return {}
			packet = {
				"medium": String(data.medium),
				"transferred_mg": int(data.transferred_mg),
				"rate_mg_s": float(data.get("rate_mg_s", 0.0)),
				"thickness_m": float(data.get("thickness_m", 0.0)),
			}
			if data.has("outlet_id"):
				if not _strings(data, ["world_id", "outlet_id", "provenance_mode"]) \
						or not _numbers(data, ["radius_m", "rate_mg_s", "dt_s"]) \
						or not _vectors(data, ["launch_m_s"]) or not data.get("pose") is Transform3D \
						or not data.pose.is_finite() or data.pose.basis.determinant() < .000001 \
						or data.radius_m <= 0. or data.dt_s <= 0. or data.transferred_mg <= 0 \
						or not is_equal_approx(data.dt_s * data.rate_mg_s, float(data.transferred_mg)):
					return {}
				for k in ["outlet_id", "provenance_mode", "pose", "radius_m", "launch_m_s", "dt_s"]:
					packet[k] = data[k]
			if data.has("sections") and not _read_open_sections(data, packet):
				return {}
			if data.has("dispersed"):
				if not _read_dispersed(data): return {}
				packet.dispersed = data.dispersed
				packet.revision = data.revision
				packet.bed_y = data.bed_y
				packet.lot = data.lot
				packet.dt_s = data.dt_s
			if data.has("liquid_samples") and not _read_liquid_samples(data, packet):
				return {}
			if data.get("flux_mg_s") is PackedFloat32Array and _vectors(data, ["launch_m_s", "acceleration_m_s2"]) \
					and _quantity(data.get("travel_s")) and _quantity(data.get("flow_time_s")):
				packet.flux_mg_s = data.flux_mg_s
				if data.get("receiving_level_m") is float and is_finite(data.receiving_level_m):
					packet.receiving_level_m = data.receiving_level_m
				for key in ["launch_m_s", "acceleration_m_s2", "travel_s", "flow_time_s"]:
					packet[key] = data[key]
			if data.get("surface_velocity") is Vector3 and data.surface_velocity.is_finite():
				packet.surface_velocity = data.surface_velocity
			if data.get("surface_impacts") is Array:
				if data.has("dt_s"):
					if not _quantity(data.dt_s): return {}
					packet.dt_s = float(data.dt_s)
				packet.surface_impacts = data.surface_impacts.filter(func(impact):
					return impact is Dictionary and _vectors(impact, ["position"]) and _quantity(impact.get("speed_m_s")) \
					and _quantity(impact.get("footprint_m", 0.)))
			if data.get("suction_sinks") is Array:
				packet.suction_sinks = data.suction_sinks.filter(func(sink):
					return sink is Dictionary and _vectors(sink, ["world_pt"]) 						and _numbers(sink, ["flux_mg_s", "dt_s"]) and sink.flux_mg_s > 0.0 and sink.dt_s > 0.0)
			for k in ["source_id", "target_id", "target_medium", "stream_id", "catchment_id"]:
				if _strings(data, [k]): packet[k] = String(data[k])
			for key in ["source_point", "arch_point", "target_point", "plug_position"]:
				if data.get(key) is Vector3 and (data[key] as Vector3).is_finite(): packet[key] = data[key]
			for f_key in ["arc_length_m", "turbulence_mean", "pi_cool_mean"]:
				if _quantity(data.get(f_key)): packet[f_key] = float(data[f_key])
			if data.get("plug_blocked") is bool: packet.plug_blocked = data.plug_blocked
			if data.get("exact_occupancy") is bool: packet.exact_occupancy = data.exact_occupancy
			var extent = data.get("mobile_extent")
			if extent is Vector2 and _unit_interval(extent.x) and _unit_interval(extent.y) and extent.x <= extent.y:
				packet.mobile_extent = extent
			if data.get("in_flight_mg") is int and data.in_flight_mg >= 0: packet.in_flight_mg = data.in_flight_mg
			if _unit_interval(data.get("progress")): packet.progress = float(data.progress)
			if data.get("active") is bool: packet.active = data.active
			if data.get("spine_points") is Array or data.get("spine_points") is PackedVector3Array:
				var sp_list: Array = []
				for pt in data.spine_points:
					if pt is Vector3 and (pt as Vector3).is_finite():
						sp_list.append(pt)
				if not sp_list.is_empty():
					packet.spine_points = sp_list
			for bin_k in ["bin_r_m", "bin_core_r_m", "bin_core_fill", "bin_speed_m_s", "bin_shell_ice", "bin_frazil_slush", "bin_core_lock", "bin_turbulence", "bin_flow_phase", "bin_stress_ratio", "bin_alive_mask"]:
				if data.get(bin_k) is PackedFloat32Array or data.get(bin_k) is Array:
					packet[bin_k] = PackedFloat32Array(data[bin_k])
			if data.get("ballistic_parcels") is Array:
				var clean_bp: Array = []
				for bp in data.ballistic_parcels:
					if bp is Dictionary and bp.get("position") is Vector3 and (bp.position as Vector3).is_finite() \
							and bp.get("velocity") is Vector3 and (bp.velocity as Vector3).is_finite() \
							and bp.get("mass_mg") is int and int(bp.mass_mg) >= 0 and _quantity(bp.get("radius_m", 0.05)):
						var bp_entry := {
							"position": bp.position,
							"velocity": bp.velocity,
							"mass_mg": int(bp.mass_mg),
							"radius_m": float(bp.get("radius_m", 0.05)),
						}
						if bp.get("origin_kind") is String or bp.get("origin_kind") is StringName:
							bp_entry.origin_kind = String(bp.origin_kind)
						if bp.get("chain_id") is int:
							bp_entry.chain_id = int(bp.chain_id)
						if _numbers(bp, ["chain_u"]):
							bp_entry.chain_u = float(bp.chain_u)
						clean_bp.append(bp_entry)
				packet.ballistic_parcels = clean_bp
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
			if data.get("response") is String: packet.response = data.response
			for str_k in ["source_world_id", "mode", "optical_id"]:
				if _strings(data, [str_k]): packet[str_k] = String(data[str_k])
			for num_k in ["frost_coverage", "radius_m", "wet_slush_ratio", "transmission", "slump_progress"]:
				if num_k == "transmission":
					if _unit_interval(data.get(num_k)): packet[num_k] = float(data[num_k])
				elif _quantity(data.get(num_k)):
					packet[num_k] = float(data[num_k])
			for int_k in ["delta_snow_mg", "delta_rime_mg", "delta_wet_mg", "melted_mg", "wet_mass_mg", "vapor_mass_mg"]:
				if data.get(int_k) is int and data[int_k] >= 0: packet[int_k] = int(data[int_k])
			for vec_k in ["wind_dir", "sweep_from"]:
				if data.get(vec_k) is Vector3: packet[vec_k] = data[vec_k]
			if data.has("film_grid"):
				if not _read_film(data, packet, film_rows): return {}
			if data.has("depth_grid"):
				var g: Variant = data.depth_grid
				if not g is Dictionary or not g.get("lower") is Vector3 or not g.lower.is_finite() \
						or not _quantity(g.get("pitch")) or g.pitch<=0. or not g.get("shape") is Vector2i \
						or g.shape.x<1 or g.shape.y<1 or g.shape.x>128 or g.shape.y>128 \
						or not g.get("depths") is PackedFloat32Array or g.get("channels",2) not in [2,4] or g.depths.size()!=g.get("channels",2)*g.shape.x*g.shape.y:
					return {}
				for h in g.depths:
					if not _quantity(h): return {}
				packet.depth_grid = g
			if data.get("support_cells") is Array and data.support_cells.all(func(p): return p is Vector3):
				packet.support_cells = data.support_cells
			if data.get("h_snow_m") is Array and data.h_snow_m.all(_quantity):
				packet.h_snow_m = data.h_snow_m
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
			if _strings(data, ["optical_id"]): packet.optical_id = String(data.optical_id)
			if data.get("position") is Vector3: packet.position = data.position
			if _quantity(data.get("radius_m")): packet.radius_m = float(data.radius_m)
			if data.get("remaining_vapor_mg") is int and data.remaining_vapor_mg >= 0:
				packet.remaining_vapor_mg = int(data.remaining_vapor_mg)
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
	if kind in [&"solid_establishment", &"body_custody", &"phase_fraction", &"structural_detach"]:
		if data.get("body_mount") is int and data.body_mount > 0:
			packet.body_mount = data.body_mount
	if kind in [&"body_custody", &"structural_detach"]:
		for key in ["solid_tube", "stump_tube", "detached_tube"]:
			if data.get(key) is Dictionary and not data[key].is_empty() and _is_value_tree(data[key], 0):
				packet[key] = data[key]
	if kind in MODULATED_KINDS:
		_pack_modulation(kind, data, packet)
	return _freeze(packet)


static func _pack_modulation(kind: StringName, data: Dictionary, packet: Dictionary) -> void:
	var mass: Variant = data.get("mass_mg")
	if mass == null:
		match kind:
			&"phase_fraction": mass = data.get("ice_mass_mg", 0)
			&"flow_transfer": mass = int(data.transferred_mg) + int(data.get("in_flight_mg", 0))
			&"structural_detach":
				mass = data.get("original_mass_mg", _mass_mg(data.get("retained_mass_mg")) + _mass_mg(data.get("released_mass_mg")))
			_: mass = 0
	var flux := _measure(data.get("latent_flux_w"))
	var impulse_raw: Variant = data.get("impulse_ns", data.get("impulse_Ns", data.get("estimated_normal_impulse_Ns", 0.0)))
	var impulse: float = impulse_raw.length() if impulse_raw is Vector3 and impulse_raw.is_finite() else _measure(impulse_raw)
	var phi := clampf(_measure(data.get("porosity_air")), 0.0, 0.90)
	packet.mass_mg = _mass_mg(mass)
	packet.latent_flux_w = flux
	packet.impulse_ns = impulse
	packet.porosity_air = phi
	packet.modulation = {
		"sigma_mass": _log_response(float(packet.mass_mg), 2_000_000.0, 600_000_000.0),
		"sigma_flux": _log_response(flux, 15_000.0, 2_500_000.0),
		"sigma_impulse": _log_response(impulse, 80.0, 8000.0),
		"porosity_air": phi,
	}


static func warm_modulation(material: Material) -> void:
	if not material is ShaderMaterial or not material.shader:
		return
	var shader_id: int = material.shader.get_instance_id()
	if _modulation_uniforms.has(shader_id):
		return
	var names: Array[StringName] = []
	for uniform: Dictionary in material.shader.get_shader_uniform_list():
		if uniform.name in MODULATION_KEYS and uniform.type == TYPE_FLOAT:
			names.append(StringName(uniform.name))
	_modulation_uniforms[shader_id] = names


static func forward_modulation(material: Material, modulation: Dictionary) -> void:
	if not material is ShaderMaterial or not material.shader:
		return
	for uniform: StringName in _modulation_uniforms.get(material.shader.get_instance_id(), []):
		material.set_shader_parameter(uniform, float(modulation.get(uniform, 0.0)))


static func _mass_mg(value: Variant) -> int:
	return maxi(0, value) if value is int else int(_measure(value))


static func _measure(value: Variant) -> float:
	return maxf(0.0, float(value)) if _quantity(value) else 0.0


static func _log_response(value: float, pivot: float, ceiling: float) -> float:
	return clampf(log(1.0 + value / pivot) / log(1.0 + ceiling / pivot), 0.0, 1.0)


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
	elif value is Plane: return value.normal.is_finite() and is_finite(value.d)
	elif value is Rect2i: return true
	elif value is AABB: return value.position.is_finite() and value.size.is_finite()
	elif value is float: return is_finite(value)
	elif value is PackedStringArray or value is PackedFloat32Array or value is PackedInt64Array or value is PackedInt32Array or value is PackedVector2Array or value is PackedVector3Array or value is PackedVector4Array or value is PackedByteArray: return true
	else: return value == null or value is int or value is bool or value is String or value is StringName
	return true


static func _freeze(value: Variant) -> Variant:
	if value is Dictionary:
		var copy := {}
		copy.assign(value)
		for key in copy:
			var entry: Variant = copy[key]
			if entry is Dictionary or entry is Array or entry is PackedStringArray or entry is PackedFloat32Array or entry is PackedInt64Array or entry is PackedInt32Array or entry is PackedVector2Array or entry is PackedVector3Array or entry is PackedVector4Array or entry is PackedByteArray:
				copy[key] = _freeze(entry)
		copy.make_read_only()
		return copy
	if value is PackedFloat32Array or value is PackedInt64Array or value is PackedInt32Array or value is PackedVector2Array or value is PackedVector3Array or value is PackedVector4Array or value is PackedByteArray:
		return value.duplicate()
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


static func _plane_list(value: Variant) -> bool:
	return value is Array and value.all(func(plane): return plane is Plane)


static func _read_film(data: Dictionary, packet: Dictionary, rows: FilmRows) -> bool:
	if data.medium != "water" or not data.film_grid is Dictionary: return false
	var f: Dictionary = data.film_grid
	if not f.get("dims") is Vector2i or mini(f.dims.x, f.dims.y) < 1 or maxi(f.dims.x, f.dims.y) > 512 \
			or not f.get("origin") is Vector3 or not f.origin.is_finite() \
			or not f.get("cells_mg") is PackedInt32Array or f.cells_mg.size() != f.dims.x * f.dims.y \
			or not f.get("capacity_mg") is int or f.capacity_mg <= 0 \
			or not _numbers(f, ["pitch_m", "density_kg_m3"]) or f.pitch_m < .01 or f.pitch_m > 1. \
			or f.density_kg_m3 <= 0. or f.capacity_mg > 2000. * f.pitch_m * f.pitch_m * f.density_kg_m3:
		return false
	if not rows: rows = FilmRows.new()
	if not rows.validate(f, data.mass_mg): return false
	packet.film_grid = f
	return true


## A single-lot readout. Identity is (world, generation, lot, serial).
## A closed batch may omit serials and retain fixed indices. Metered
## batches can retire samples after a deposit but never recycle serials.
## Bounded read-only distribution snapshots. Splitting a sample for
## display is never a material transfer or a new source.
static func _read_dispersed(data: Dictionary) -> bool:
	if not _strings(data, ["world_id", "lot"]) or not _finite_scalar(data.get("bed_y")) \
			or not _finite_scalar(data.get("dt_s")) \
			or data.medium not in ["water","snow"] or data.dt_s <= 0. or data.dt_s > .1 \
			or not data.get("world_generation") is int or data.world_generation < 1 \
			or not data.get("revision") is int or data.revision < 0 \
			or not data.dispersed is Array or data.dispersed.size() > 3 or data.transferred_mg != 0: return false
	# The shared projection has 768 rows. A return from a distributed
	# phase change may occupy the unused rows of either other group.
	var room := 768
	var seen := {}
	for s in data.dispersed:
		if not s is Dictionary or not s.get("mass_mg") is int or not s.get("masses_mg") is PackedInt64Array \
				or not s.get("radii_m") is PackedFloat32Array or not s.get("seeds") is PackedInt64Array: return false
		var count: int = s.masses_mg.size()
		room -= count
		if room<0 or s.radii_m.size() != count or s.seeds.size() != count: return false
		for k in ["position", "previous", "earlier", "velocity"]:
			if not s.get(k) is PackedVector3Array or s[k].size() != count: return false
		var total := 0
		for i in count:
			if s.masses_mg[i] <= 0 or s.masses_mg[i] > s.mass_mg - total or s.seeds[i] < 1 or seen.has(s.seeds[i]) \
					or not s.position[i].is_finite() or not s.previous[i].is_finite() \
					or not s.earlier[i].is_finite() or not s.velocity[i].is_finite() \
					or not is_finite(s.radii_m[i]) or s.radii_m[i] <= 0.: return false
			seen[s.seeds[i]] = true
			total += int(s.masses_mg[i])
		if total != s.mass_mg: return false
	return true


## Packed vectors need their own finite check before the recursive detach.
static func _read_liquid_samples(data: Dictionary, packet: Dictionary) -> bool:
	if not MediumPhysicsRegistry.PHASE_PAIRS.data.has(data.medium) or data.transferred_mg != 0 or data.has("sections") or data.has("flux_mg_s") \
			or not _strings(data, ["world_id", "stream_id"]) or data.stream_id != data.world_id \
			or not data.get("world_generation") is int or data.world_generation < 1 or data.has("spine_points") \
			or not data.get("active") is bool or not data.liquid_samples is Dictionary:
		return false
	var s: Dictionary = data.liquid_samples
	if not _strings(s, ["lot"]) or not s.get("mass_mg") is int or not s.get("bed_y") is float or not is_finite(s.bed_y) \
			or not s.get("revision") is int or s.revision < 0 or not s.get("position") is PackedVector3Array \
			or not s.get("velocity") is PackedVector3Array or not s.get("contact") is PackedByteArray \
			or not s.get("links") is PackedInt64Array:
		return false
	var count: int = s.position.size()
	if s.has("temperature_k"):
		if not s.temperature_k is PackedFloat32Array or s.temperature_k.size() != count: return false
		for t: float in s.temperature_k:
			if t <= 0. or not is_finite(t): return false
	if s.has("unit_mg") and (not s.unit_mg is int or s.unit_mg < 0):
		return false
	if count > 128: return false
	if s.has("masses_mg") and not s.masses_mg is PackedInt64Array: return false
	if s.get("unit_mg", 0) > 0:
		if not s.has("serials"): return false
		if s.has("masses_mg"):
			if s.masses_mg.size() != count: return false
			var total := 0
			for mg in s.masses_mg:
				if mg < 1 or mg > s.unit_mg or mg > s.mass_mg - total: return false
				total += mg
			if total != s.mass_mg: return false
		elif count > 0:
			@warning_ignore("integer_division")
			if s.mass_mg / count != s.unit_mg or s.mass_mg % count != 0: return false
	elif s.has("masses_mg") and not s.masses_mg.is_empty():
		return false
	if s.has("density_kg_m3") and (not _quantity(s.density_kg_m3) or s.density_kg_m3 == 0.):
		return false
	if s.has("gravity_m_s2") and (not s.gravity_m_s2 is Vector3 or not s.gravity_m_s2.is_finite()):
		return false
	if s.has("parent_serials"):
		if not s.parent_serials is PackedInt64Array or s.parent_serials.size() != count \
				or not s.get("serials") is PackedInt64Array or s.serials.size() != count: return false
		for i in count:
			if s.parent_serials[i] < 0 or s.parent_serials[i] >= s.serials[i]: return false
	if s.has("intervals_s"):
		if not s.intervals_s is PackedFloat32Array or s.intervals_s.size() != count: return false
		for duration in s.intervals_s:
			if not _quantity(duration) or duration > .100001: return false
	if s.has("predecessors"):
		if not s.predecessors is PackedInt64Array or s.predecessors.size() != count \
				or not s.has("intervals_s") or not s.has("serials") or not s.serials is PackedInt64Array \
				or s.serials.size() != count: return false
		for i in count:
			if s.predecessors[i] == 0: continue
			if not i or s.predecessors[i] != s.serials[i-1] or s.intervals_s[i] <= 0. or s.intervals_s[i-1] <= 0.:
				return false
	if s.has("support_y"):
		if not s.support_y is PackedFloat32Array or s.support_y.size() != count:
			return false
		for height in s.support_y:
			if not is_finite(height) or height < s.bed_y-.00001: return false
	if s.has("boundaries"):
		if not s.boundaries is Array or s.boundaries.size() > 16: return false
		for box in s.boundaries:
			if not box is AABB or not box.is_finite() or not box.has_volume(): return false
	if s.has("vacant") and (not s.vacant is bool or (s.vacant and (count or s.get("unit_mg", 0) <= 0))):
		return false
	if s.has("serials") or s.has("issued"):
		if not s.get("serials") is PackedInt64Array or s.serials.size() != count \
				or not s.get("issued") is int or s.issued < count:
			return false
		var prev := 0
		for key in s.serials:
			if key <= prev or key > s.issued: return false
			prev = key
	if s.has("bound_serials"):
		if not s.bound_serials is PackedInt64Array or not s.has("serials") or s.bound_serials.size()+count > 128:
			return false
		var lower := 0
		for key: int in s.bound_serials:
			if key <= lower or key > s.issued or key in s.serials: return false
			lower = key
	if s.has("dt_s") and (not _quantity(s.dt_s) or s.dt_s > .1):
		return false
	if data.active != (count > 0) or s.mass_mg < count or (count == 0 and s.mass_mg != 0) \
			or s.velocity.size() != count or s.contact.size() != count \
			or s.links.size() % 2 != 0 or s.links.size() > count * (count - 1):
		return false
	for i in count:
		if not s.position[i].is_finite() or not s.velocity[i].is_finite() or s.contact[i] > 1:
			return false
	var last := -1
	for k in range(0, s.links.size(), 2):
		var i: int = s.links[k]
		var j: int = s.links[k+1]
		if i >= count or j < 0 or j >= i or i * count + j <= last:
			return false
		last = i * count + j
	packet.liquid_samples = s
	return true


## An open reach has signed velocities and elevations. Older transfer
## readouts have no sections and retain their original schema.
static func _read_open_sections(data: Dictionary, packet: Dictionary) -> bool:
	if not data.sections is Array or not _strings(data, ["stream_id", "catchment_id"]):
		return false
	if not _quantity(data.get("dt_s")) or data.dt_s <= 0.0 or not _finite_scalar(data.get("receiving_level_m")):
		return false
	for strip in data.sections:
		if not strip is Array or strip.size() < 2:
			return false
		for row in strip:
			if not row is Dictionary or not _vectors(row, ["position", "axis"]):
				return false
			if not row.position.is_finite() or not row.axis.is_finite() or row.axis.is_zero_approx():
				return false
			if not _numbers(row, ["width", "depth", "signal_s", "churn"]):
				return false
			if not _finite_scalar(row.get("speed")) or not _finite_scalar(row.get("bank_m")):
				return false
	if not data.get("surface_impacts") is Array or not data.get("drifters", []) is Array:
		return false
	for hit in data.surface_impacts:
		if not hit is Dictionary or not _strings(hit, ["receiver_id"]) or not _vectors(hit, ["velocity", "position"]):
			return false
		if not hit.position.is_finite() or not hit.velocity.is_finite() or not hit.get("mass_mg") is int:
			return false
		if hit.mass_mg < 0 or not _numbers(hit, ["speed_m_s"]) or not _quantity(hit.get("impulse_Ns", 0)):
			return false
	packet.sections = data.sections
	packet.drifters = data.get("drifters", []).filter(func(item):
		return item is Dictionary and _vectors(item, ["position", "velocity"]) \
				and item.position.is_finite() and item.velocity.is_finite() \
				and item.get("id") is int and _finite_scalar(item.get("s")))
	packet.dt_s = data.dt_s
	packet.receiving_level_m = data.receiving_level_m
	return true


static func _finite_scalar(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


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

static func _moving_valid(data: Dictionary) -> bool:
	var s: Variant = data.moving_phase
	if not s is Dictionary or not MediumPhysicsRegistry.PHASE_PAIRS.data.has(s.get("substance","water")) \
			or not _numbers(s,["melting_k"]) or s.melting_k <= 0. \
			or not s.get("revision") is int or s.revision < 0 or not _strings(s,["lot"]) \
			or not s.get("solid") is Dictionary or not s.get("aerosol") is Dictionary \
			or not _numbers(s,["bed_y"]) or not _strings(data,["world_id"]) or not data.get("world_generation") is int \
			or data.world_generation < 1 or not s.get("liquid_mg") is int or s.liquid_mg < 0 \
			or not s.get("solid_mg") is int or s.solid_mg != data.get("ice_mass_mg") or s.solid_mg < 0: return false
	if s.has("vents") or s.has("vent_velocity"):
		if not s.has("resolved") or not s.get("vents") is PackedVector4Array \
				or not s.get("vent_velocity") is PackedVector3Array or s.vents.size()!=s.vent_velocity.size(): return false
		for i in s.vents.size():
			if not s.vents[i].is_finite() or s.vents[i].w<=0. or not s.vent_velocity[i].is_finite(): return false
	if s.has("resolved"):
		var q: Variant = s.resolved
		if not q is Dictionary or not q.get("samples") is PackedByteArray \
				or not q.get("count") is int or q.count<0 or q.count>32768 or q.samples.size()!=q.count*64 \
				or not _vectors(q,["lower","upper"]) or not _numbers(q,["spacing_m","density_kg_m3","solid_density"]) \
				or minf(q.spacing_m,minf(q.density_kg_m3,q.solid_density))<=0. \
				or not s.solid.is_empty() or (q.count==0)!=(s.liquid_mg+s.solid_mg==0):
			return false
		if q.has("survey"):
			if not q.survey is PackedByteArray or q.survey.size()!=q.count*32 \
					or not q.get("changes") is PackedByteArray or q.changes.size()%48 or q.changes.size()>q.count*48 \
					or not q.get("impacts") is Array or not _vectors(q,["gravity"]) \
					or not _numbers(q,["dt_s","capacity_j_kg_k","fusion_j_kg"]) or q.dt_s<0. \
					or q.capacity_j_kg_k<=0. or q.fusion_j_kg<=0.: return false
			if q.has("bounds"):
				if not q.bounds is PackedVector3Array or q.bounds.size() not in [0,4,6]: return false
				for i in range(0,q.bounds.size(),2):
					var lo: Vector3 = q.bounds[i]
					var hi: Vector3 = q.bounds[i+1]
					if not lo.is_finite() or not hi.is_finite() or lo.min(hi)!=lo: return false
			for contact in q.impacts:
				if not contact is Dictionary or not _vectors(contact,["position","impulse"]): return false
				if contact.has("normal") and not _vectors(contact,["normal"]): return false
				if contact.has("velocity") and not _vectors(contact,["velocity"]): return false
		elif q.has("changes") or q.has("impacts"):
			return false
		if q.has("damage_field") and (not q.damage_field is PackedByteArray or q.damage_field.size()<q.count*48 \
				or q.damage_field.size()>32768*240 or (q.damage_field.size()-q.count*48)%32):
			return false
		if q.has("facets"):
			if not q.facets is PackedByteArray or q.facets.size()<16: return false
			var regions: int = q.facets.decode_u32(0)
			var vertices: int = q.facets.decode_u32(4)
			var contacts: int = q.facets.decode_u32(12)
			if q.has("corner_k") and (not q.corner_k is PackedByteArray or q.corner_k.size()!=4*vertices): return false
			if regions<1 or regions>512 or vertices>regions*504+contacts*168 or vertices%3!=0 \
					or not q.get("sections") is PackedByteArray or contacts>regions*q.count or q.sections.size()!=40*contacts \
					or regions+q.facets.decode_u32(8)!=q.count or q.facets.size()!=16+512*regions+40*vertices:
				return false
	for group in ["solid","aerosol"]:
		var p: Dictionary = s[group]
		var rigid: bool = group == "solid"
		if rigid and p.is_empty() and (s.solid_mg == 0 or s.has("resolved")): continue
		if not p.get("position") is PackedVector3Array or not p.get("velocity") is PackedVector3Array \
				or not p.get("serials") is PackedInt64Array or not p.get("masses_mg") is PackedInt64Array \
				or not p.get("radii") is PackedFloat32Array: return false
		var count: int = p.position.size()
		if count > (128 if rigid else 4096) or p.velocity.size()!=count or p.serials.size()!=count or p.radii.size()!=count \
				or p.masses_mg.size()!=count: return false
		if rigid:
			if not p.get("stretch") is PackedVector3Array or p.stretch.size() != count \
					or not p.get("seams") is PackedInt64Array: return false
			if not p.get("seam_m2") is PackedFloat32Array or p.seam_m2.size() != p.seams.size() \
					or p.seams.size() > (count*(count-1) >> 1): return false
			var living := {}
			for i in count:
				var axes: Vector3 = p.stretch[i]
				if not axes.is_finite() or minf(axes.x,minf(axes.y,axes.z)) <= 0. \
						or absf(axes.x*axes.y*axes.z-1.) > .001: return false
				living[p.serials[i]] = true
			var seams := {}
			for e in p.seams.size():
				var edge: int = p.seams[e]
				if not _quantity(p.seam_m2[e]) or p.seam_m2[e] <= 0.: return false
				var a := edge >> 32
				var b := edge & 0xffffffff
				if a >= b or not living.has(a) or not living.has(b) or seams.has(edge): return false
				seams[edge] = true
			if p.has("section_m"):
				if not p.get("shoulders") is PackedVector2Array or not p.get("grain_ids") is PackedInt64Array or not p.get("profiles") is PackedVector3Array \
						or not p.get("offsets") is PackedVector3Array: return false
				if not p.section_m is PackedVector3Array or not p.get("orientation") is PackedVector4Array \
						or not p.get("island") is PackedInt32Array or not p.get("predecessors") is PackedInt64Array \
						or not p.get("bound_fraction") is PackedFloat32Array: return false
				for key in ["section_m","orientation","island","predecessors","bound_fraction","grain_ids","profiles","offsets","shoulders"]:
					if p[key].size() != count: return false
				for i in count:
					var m: Vector3 = p.section_m[i]
					var shape: Vector3 = p.profiles[i]
					var ridge: Vector2 = p.shoulders[i]
					if not shape.is_finite() or not p.offsets[i].is_finite() or shape.y <= 0. or shape.y > 1. \
							or not ridge.is_finite() or ridge.x < 0. or ridge.x >= 1. or ridge.y < 0. or ridge.y > 1. \
							or (ridge.x > 0. and ridge.y+.000001 < lerpf(1.,shape.y,ridge.x)) \
							or p.grain_ids[i] < 0 or (p.grain_ids[i] and m.y <= 0.): return false
					if not m.is_finite() or (m != Vector3.ZERO and minf(m.x,minf(m.y,m.z)) <= 0.) \
							or not p.orientation[i].is_finite() or absf(p.orientation[i].length_squared()-1.) > .001 \
							or p.island[i] < 0 or p.predecessors[i] < 0 or p.predecessors[i] >= p.serials[i] \
							or (p.predecessors[i] != 0 and not seams.has(p.predecessors[i] << 32 | p.serials[i])) \
							or not _quantity(p.bound_fraction[i]) or p.bound_fraction[i] > 1.: return false
			if not p.get("spin") is PackedVector4Array or p.spin.size()!=count \
					or not p.get("rest") is PackedVector3Array or not p.get("fracture") is PackedByteArray \
					or not p.get("piece") is PackedInt32Array or p.rest.size()!=count or p.fracture.size()!=count \
					or p.piece.size()!=count: return false
		elif not p.get("rest") is PackedVector3Array or p.rest.size()!=count or not p.get("wet") is PackedFloat32Array or p.wet.size()!=count or not p.get("mist_mg") is int:
			return false
		var total := 0
		var previous := 0
		for i in count:
			if not p.position[i].is_finite() or not p.velocity[i].is_finite() or not is_finite(p.radii[i]) \
					or p.radii[i] <= 0. or p.serials[i] <= previous or p.masses_mg[i] <= 0: return false
			if rigid:
				if not p.spin[i].is_finite() or not p.rest[i].is_finite() or p.fracture[i] > 1: return false
			elif not p.rest[i].is_finite() or not _quantity(p.wet[i]) or p.wet[i]>1.: return false
			total += p.masses_mg[i]
			previous = p.serials[i]
		if total != (s.solid_mg if rigid else p.get("mass_mg")): return false
		if not rigid and (p.mist_mg < 0 or p.mist_mg > total): return false
	return true
