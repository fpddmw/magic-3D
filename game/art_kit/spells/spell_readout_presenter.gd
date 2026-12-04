extends RefCounted
## Multi-phenomenon readout presenter + persistent World Entity Presentation Binder
## + phenomenon-keyed global director arbitration proxy (P0-T01..T04, P0-T10).
const Spec = preload("spell_presentation_spec.gd")
const Bus = preload("spell_readout_bus.gd")
const Media = preload("medium_material_library.gd")
const FormPool = preload("form_carrier_pool.gd")
const EffectPool = preload("lifecycle_effect_pool.gd")
const Audio = preload("spell_audio_player.gd")

class PhenomenonTrack:
	var phenomenon_id: StringName
	var generation := 1
	var cast_id: StringName
	var source_kind := "active_cast"
	var plan: Spec
	var anchor := {}
	var anchors := {}
	var stages := {}
	var fields := {}
	var extents := {}
	var contact_marks := {}
	var carrier_leases := {}
	var quench := 0.0
	var active := true

var _host: WeakRef
var _forms: FormPool
var _effects: EffectPool
var _audio: Audio
var _lights: Node3D
var _camera_rig: Node3D
var _camera: Camera3D
var _camera_base := 0.0
var _fallback_shake := 0.0
var _clock := 0.0
var light_scale := 1.0

var _phenomena: Dictionary = {}
var _cast_to_phenomenon: Dictionary = {}
var _default_phenomenon_id: StringName = &""
var _world_bound_entities: Dictionary = {}
var stale_world_events_dropped := 0
var _contact_media := {}
var _state := {}


func warmup(host: Node3D, forms: FormPool, effects: EffectPool, audio: Audio, camera: Camera3D) -> void:
	_host = weakref(host)
	_forms = forms
	_effects = effects
	_audio = audio
	_camera = camera
	if is_instance_valid(camera):
		_camera_base = camera.v_offset
	_reset_observation_state()


func _reset_observation_state() -> void:
	_state = {
		"radiative_light_energy": 0.0,
		"lens_absorption": 0.0,
		"core_scale": 0.0,
		"redshift_quench": 0.0,
		"front_radius_m": 0.0,
		"visible_segments": 0,
		"visible_bodies": 0,
		"release_events": 0,
		"detach_events": 0,
		"last_release": {},
		"radiative_light_color": Color.BLACK,
		"audio_cutoff_hz": Audio.cutoff_hz(),
		"active_phenomena": 0,
		"world_bound_entities": 0,
	}


func bind_environment(lights: Node3D, lens: Node3D) -> void:
	_lights = lights
	_camera_rig = lens
	if is_instance_valid(lens) and lens.get("camera") is Camera3D:
		_camera = lens.camera
		_camera_base = _camera.v_offset


func prepare_media() -> void:
	for key in Media.PROFILES:
		_contact_media[key] = Media.appearance(key)


func begin_phenomenon(phenomenon_id: StringName, generation: int, plan: Spec = null,
		cast_id := StringName(), source_kind := "active_cast") -> PhenomenonTrack:
	var track := PhenomenonTrack.new()
	track.phenomenon_id = phenomenon_id
	track.generation = maxi(1, generation)
	track.cast_id = cast_id
	track.source_kind = source_kind
	track.plan = plan
	_phenomena[phenomenon_id] = track
	if not cast_id.is_empty():
		_cast_to_phenomenon[cast_id] = phenomenon_id
	_default_phenomenon_id = phenomenon_id
	if _state.is_empty():
		_reset_observation_state()
	_state.active_phenomena = _phenomena.size()
	return track


## Backward-compatible entry point.
func begin(plan: Spec, cast_id: StringName, phenomenon_id := StringName(), generation := 1) -> PhenomenonTrack:
	var p_id := phenomenon_id if not phenomenon_id.is_empty() else (cast_id if not cast_id.is_empty() else &"phen_default")
	return begin_phenomenon(p_id, generation, plan, cast_id, "active_cast")


func has_phenomenon(phenomenon_id: StringName) -> bool:
	return _phenomena.has(phenomenon_id)


func active_phenomenon_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_phenomena.keys())
	return out


func world_entity_binding(world_id: StringName) -> Dictionary:
	if not _world_bound_entities.has(world_id):
		return {}
	var copy: Dictionary = _world_bound_entities[world_id].duplicate(true)
	copy.make_read_only()
	return copy


func world_bound_count() -> int:
	return _world_bound_entities.size()


func _resolve_track(kind: StringName, packet: Dictionary) -> PhenomenonTrack:
	var phen_str := String(packet.get("phenomenon_id", ""))
	var cast_str := String(packet.get("cast_id", ""))
	if not phen_str.is_empty():
		var p_key := StringName(phen_str)
		if _phenomena.has(p_key):
			var existing: PhenomenonTrack = _phenomena[p_key]
			var pkt_gen := int(packet.get("phenomenon_generation", 0))
			if pkt_gen > 0 and pkt_gen < existing.generation:
				return null
			return existing
		# Auto-create castless phenomenon track for passive auras / terrain / anomalous climate!
		if cast_str.is_empty() and kind != &"cast_lifecycle":
			var gen := maxi(1, int(packet.get("phenomenon_generation", 1)))
			var src_kind := String(packet.get("source_kind", "castless_phenomenon"))
			return begin_phenomenon(p_key, gen, null, &"", src_kind)
	if not cast_str.is_empty():
		var c_key := StringName(cast_str)
		if _cast_to_phenomenon.has(c_key):
			var mapped: StringName = _cast_to_phenomenon[c_key]
			if _phenomena.has(mapped):
				return _phenomena[mapped]
	if not _default_phenomenon_id.is_empty() and _phenomena.has(_default_phenomenon_id) and cast_str.is_empty():
		return _phenomena[_default_phenomenon_id]
	# Also route if a single legacy fixture cast is active and cast_id wasn't registered via begin_presentation.
	if not _default_phenomenon_id.is_empty() and _phenomena.has(_default_phenomenon_id):
		var def_track: PhenomenonTrack = _phenomena[_default_phenomenon_id]
		if def_track.cast_id.begins_with("$cast_"):
			return def_track
	return null


## Returns the phenomenon_id whose cast scope completed/interrupted (or &"" if still active).
func apply(kind: StringName, packet: Dictionary) -> StringName:
	var track := _resolve_track(kind, packet)
	var world_handled := _apply_world_entity_binder(kind, packet, track)
	if track == null:
		if world_handled:
			_state.world_bound_entities = _world_bound_entities.size()
		return &""

	var source := StringName(packet.get("step_id", Bus.CAST_SCOPE))
	var medium := _medium_for(track, source, &"", packet)
	match kind:
		&"anchor_pose":
			track.anchors[source] = packet
			if source == Bus.CAST_SCOPE or track.anchor.is_empty():
				track.anchor = packet
		&"cast_lifecycle":
			if _lifecycle(track, source, packet, medium):
				return track.phenomenon_id
			return &""
		&"contact_settlement":
			if not world_handled:
				_contact(track, source, packet, medium)
		&"structural_detach":
			if not world_handled:
				_state.detach_events += 1
				_effects.atom(&"irregular_cavity", packet.get("cavity_locus", packet.position), Vector3.UP, medium, 1.35,
					track.phenomenon_id, track.generation)
				_effects.atom(medium.debris, packet.position, Vector3.UP, medium, 1.45,
					track.phenomenon_id, track.generation)
		&"stored_release":
			_stored_release(track, source, packet, medium)
		&"comminution_stream":
			if packet.total_in_flight_mg > 0 and not track.contact_marks.has(source):
				track.contact_marks[source] = true
				_effects.fluid(packet.center, maxf(.45, packet.core_radius_m * 2.2), medium, Spec.Motion.GATHER, .90,
					track.phenomenon_id, track.generation)
		&"realized_extent", &"compression_phase":
			if kind == &"realized_extent":
				track.extents[source] = packet
			var field := _field_plan(track, source)
			if not field.is_empty() or packet.has("wind") or packet.has("delta_g_m_s2") or packet.has("field_GM"):
				track.fields[source] = packet
			if kind == &"compression_phase":
				_radiation(track, source, packet)
		&"perceptual_channel":
			if String(packet.get("channel", "")) == "audio" and _audio:
				var atten := (1.0 - float(packet.get("transmission", 1.0)))
				_audio.acquire_quench_token(track.phenomenon_id, atten * 0.75, track.generation, -18.0 * atten)
		&"surface_deposit":
			if not world_handled and String(packet.get("medium", "")) == "steam" and int(packet.get("mass_mg", 0)) > 0:
				var steam_mark := StringName(String(source) + "/steam")
				if not track.contact_marks.has(steam_mark):
					track.contact_marks[steam_mark] = true
					var s_pos: Vector3 = packet.get("position", _origin(track, source, &"locus"))
					var s_size := clampf(float(packet.get("thickness_m", 1.8)) * 0.75, 0.9, 2.4)
					var steam_med: Dictionary = _contact_media.get(Media.key_for("water"), medium)
					_effects.atom(&"steam", s_pos, Vector3.UP, steam_med, s_size, track.phenomenon_id, track.generation)
					_effects.fluid(s_pos + Vector3.UP * 0.18, s_size * 0.85, steam_med, Spec.Motion.DISPERSE, 0.88,
						track.phenomenon_id, track.generation)

	if track.plan:
		for form in track.plan.carrier_forms:
			if kind in form.readouts and (source == Bus.CAST_SCOPE or form.step_id == source or form.id == source):
				_sample_form(track, form, kind, packet, _medium_for(track, form.step_id, form.id, packet))
	else:
		_sample_castless_form(track, kind, source, packet, medium)

	_state.active_phenomena = _phenomena.size()
	_state.world_bound_entities = _world_bound_entities.size()
	return &""


## World Entity Presentation Binder (P0-T03):
## Maintains persistent world_id + generation presentation bindings that outlive
## cast_id and continue responding to fracture (C10), re-grab (C16/C09), and melt (C21).
func _apply_world_entity_binder(kind: StringName, packet: Dictionary, track: PhenomenonTrack) -> bool:
	var wid_str := String(packet.get("world_id", ""))
	if wid_str.is_empty():
		return false
	var wid := StringName(wid_str)
	var pkt_gen := int(packet.get("world_generation", 0))
	if _world_bound_entities.has(wid):
		var existing: Dictionary = _world_bound_entities[wid]
		var cur_gen := int(existing.get("generation", 0))
		if pkt_gen > 0 and cur_gen > 0 and pkt_gen < cur_gen:
			stale_world_events_dropped += 1
			return true
		if pkt_gen > cur_gen and cur_gen > 0:
			var old_lease: Dictionary = existing.get("carrier_lease", {})
			if not old_lease.is_empty():
				_forms.transition_lease(old_lease, &"destroy")
			existing.carrier_lease = {}
			existing.generation = pkt_gen

	var medium_key := String(packet.get("medium", ""))
	if medium_key.is_empty():
		if kind == &"phase_fraction":
			medium_key = "ice"
		elif _world_bound_entities.has(wid):
			medium_key = String(_world_bound_entities[wid].get("medium_name", "rock"))
		else:
			medium_key = "ice" if String(packet.get("tier", "")) == "loose" else "rock"
	var medium: Dictionary = _contact_media.get(Media.key_for(medium_key), Media.appearance(medium_key))

	var entry: Dictionary = _world_bound_entities.get(wid, {
		"world_id": wid,
		"generation": maxi(1, pkt_gen),
		"medium_name": medium_key,
		"carrier_kind": &"",
		"carrier_lease": {},
		"detach_count": 0,
		"custody_updates": 0,
		"phase_updates": 0,
		"contact_count": 0,
		"shard_ids": [],
	})
	if pkt_gen > int(entry.generation):
		entry.generation = pkt_gen
	entry.medium_name = medium_key
	var w_gen := int(entry.generation)
	var owner_phen := track.phenomenon_id if track else &""
	var owner_gen := track.generation if track else 0
	var has_plan := track != null and track.plan != null

	match kind:
		&"solid_establishment":
			var at: Vector3 = packet.get("base_position", packet.get("pose", Transform3D.IDENTITY).origin)
			var lease: Dictionary = entry.get("carrier_lease", {})
			if lease.is_empty() or _forms.validate_lease(lease) == null:
				lease = _forms.bind_lease(&"solid_accretion", wid, wid, at, owner_phen, owner_gen, wid, w_gen)
				entry.carrier_lease = lease
				entry.carrier_kind = &"solid_accretion"
			if not lease.is_empty():
				_forms.sample_lease(lease, kind, packet, medium)
			entry.last_packet = packet
			_world_bound_entities[wid] = entry
			return not has_plan

		&"phase_fraction":
			entry.phase_updates = int(entry.phase_updates) + 1
			entry.last_packet = packet
			if not has_plan:
				# Castless (aura/terrain/climate) or post-cast phase_fraction update (C20/C21).
				if packet.fraction <= 0.0 and not _forms.has_sheet_at(packet.bed) and entry.get("carrier_lease", {}).is_empty():
					_world_bound_entities.erase(wid)
					return true
				var sheet_slot := _forms.borrow(&"surface_sheet", wid, wid, packet.bed, owner_phen, owner_gen, wid, w_gen)
				if sheet_slot:
					var first := sheet_slot.age == 0.0
					_forms.paint(sheet_slot, medium)
					sheet_slot.root.global_position = packet.bed
					var wl_h := float(packet.footprint.y) * 0.85
					if packet.has("waterline_y"):
						wl_h = maxf(0.001, float(packet.waterline_y) - float(packet.bed.y))
					sheet_slot.body.install_waterline_sheet(packet.footprint, wl_h)
					sheet_slot.body.set_phase_fraction(packet.fraction)
					sheet_slot.body.visible = not bool(packet.get("subgrid_spatial", false))
					entry.carrier_lease = sheet_slot.lease_token()
					entry.carrier_kind = &"surface_sheet"
					if first and packet.fraction > 0.0:
						var wl: Vector3 = Vector3(packet.locus.x, float(packet.bed.y) + wl_h, packet.locus.z) if packet.get("locus") is Vector3 else (packet.bed + Vector3.UP * wl_h)
						_effects.fluid(wl, packet.footprint.x, medium, Spec.Motion.HOLD, 1.15, owner_phen, owner_gen)
						_effects.mark(wl, packet.footprint.x, medium, .72, owner_phen, owner_gen)
				if packet.fraction <= 0.0:
					_world_bound_entities.erase(wid)
				else:
					_world_bound_entities[wid] = entry
				return true
			_world_bound_entities[wid] = entry
			return false

		&"body_custody":
			entry.custody_updates = int(entry.custody_updates) + 1
			entry.last_packet = packet
			_world_bound_entities[wid] = entry
			if not has_plan:
				var c_slot := _forms.borrow(&"body_cluster", wid, wid, packet.locus, owner_phen, owner_gen, wid, w_gen)
				if c_slot:
					_forms.paint(c_slot, medium)
					_forms.bodies(c_slot, packet, "arc", 1.5)
					_state.visible_bodies = mini(packet.bodies.size(), FormPool.SEGMENTS)
					entry.carrier_lease = c_slot.lease_token()
					entry.carrier_kind = &"body_cluster"
					if packet.phase in ["release", "custody_released"]:
						_forms.transition_lease(entry.carrier_lease, &"custody_release")
						entry.carrier_lease = {}
				_world_bound_entities[wid] = entry
				return true
			return false

		&"structural_detach":
			entry.detach_count = int(entry.detach_count) + 1
			var shards: Array = packet.get("shard_ids", [])
			entry.shard_ids = shards
			for shard_id in shards:
				var s_key := StringName(String(shard_id))
				if not _world_bound_entities.has(s_key):
					_world_bound_entities[s_key] = {
						"world_id": s_key,
						"generation": 1,
						"medium_name": medium_key,
						"carrier_kind": &"",
						"carrier_lease": {},
						"detach_count": 0,
						"custody_updates": 0,
						"phase_updates": 0,
						"contact_count": 0,
						"shard_ids": [],
					}
			var cur_lease: Dictionary = entry.get("carrier_lease", {})
			if not cur_lease.is_empty() and entry.get("carrier_kind") == &"solid_accretion":
				_forms.transition_lease(cur_lease, &"destroy")
				entry.carrier_lease = {}
			_world_bound_entities[wid] = entry
			if not has_plan:
				_state.detach_events += 1
				_effects.atom(&"irregular_cavity", packet.get("cavity_locus", packet.position), Vector3.UP, medium, 1.35)
				_effects.atom(medium.debris, packet.position, Vector3.UP, medium, 1.45)
				var host_node: Node = _host.get_ref() if _host else null
				if is_instance_valid(host_node):
					host_node.audio_cue.emit(&"impact", medium.audio_family, packet.position)
				return true
			return false

		&"contact_settlement":
			entry.contact_count = int(entry.contact_count) + 1
			_world_bound_entities[wid] = entry
			if not has_plan:
				var impulse: float = packet.impulse_Ns.length() if packet.impulse_Ns is Vector3 else float(packet.impulse_Ns)
				var size := clampf(.6 + sqrt(impulse) * .06, .6, 2.6)
				_effects.atom(medium.debris, packet.position, packet.normal, medium, size)
				_effects.fluid(packet.position + packet.normal * .1, size, medium, Spec.Motion.DISPERSE, .88)
				if not packet.actor_hit:
					_effects.mark(packet.position, size, medium, .7)
				var host_node: Node = _host.get_ref() if _host else null
				if is_instance_valid(host_node):
					host_node.audio_cue.emit(&"impact", medium.audio_family, packet.position)
				return true
			return false

		&"surface_deposit":
			entry.last_packet = packet
			_world_bound_entities[wid] = entry
			if not has_plan and packet.mass_mg > 0:
				var pos: Vector3 = packet.get("position", Vector3.ZERO)
				if String(packet.get("medium", "")) == "steam":
					var steam_med: Dictionary = _contact_media.get(Media.key_for("water"), medium)
					_effects.atom(&"steam", pos, Vector3.UP, steam_med, clampf(float(packet.thickness_m) * 0.75, 0.9, 2.4))
				else:
					_effects.mark(pos, sqrt(maxf(0.1, float(packet.area_m2))), medium, clampf(float(packet.thickness_m) * 120.0, 0.25, 0.95))
				return true
			return false

	_world_bound_entities[wid] = entry
	return false


func _sample_castless_form(track: PhenomenonTrack, kind: StringName, source: StringName,
		packet: Dictionary, medium: Dictionary) -> void:
	match kind:
		&"realized_extent":
			var at: Vector3 = packet.get("pose", Transform3D.IDENTITY).origin if packet.has("pose") else packet.get("center", Vector3.ZERO)
			var slot := _forms.borrow(&"arc_front" if packet.has("arc_mix") else &"radial_wave",
				source, source, at, track.phenomenon_id, track.generation)
			if slot:
				_forms.paint(slot, medium)
				var pose: Transform3D = packet.get("pose", Transform3D(Basis.IDENTITY, at))
				_forms.front(slot, pose, packet.radius_m, float(packet.get("arc_mix", 0.6)), packet.segment_states)
				_state.front_radius_m = packet.radius_m
		&"phase_fraction":
			if packet.has("world_id"):
				return
			if packet.fraction <= 0.0 and not _forms.has_sheet_at(packet.bed):
				return
			var slot := _forms.borrow(&"surface_sheet", source, source, packet.bed, track.phenomenon_id, track.generation)
			if slot:
				_forms.paint(slot, medium)
				slot.root.global_position = packet.bed
				var wl_h := float(packet.footprint.y) * 0.85
				if packet.has("waterline_y"):
					wl_h = maxf(0.001, float(packet.waterline_y) - float(packet.bed.y))
				slot.body.install_waterline_sheet(packet.footprint, wl_h)
				slot.body.set_phase_fraction(packet.fraction)


func _medium_for(track: PhenomenonTrack, source: StringName, form_id: StringName, packet: Dictionary) -> Dictionary:
	if track and track.plan:
		var by_step := track.plan.medium_appearance
		return by_step.get(form_id, by_step.get(source, by_step.get(Bus.CAST_SCOPE, Media.appearance("air"))))
	var med_str := String(packet.get("medium", ""))
	if med_str.is_empty():
		med_str = "ice" if packet.has("fraction") or packet.has("h_ice_field") else "air"
	return _contact_media.get(Media.key_for(med_str), Media.appearance(med_str))


func _origin(track: PhenomenonTrack, source: StringName, anchor: StringName) -> Vector3:
	var pose: Dictionary = track.anchors.get(source, track.anchor)
	match anchor:
		&"locus": return pose.get("locus", Vector3.ZERO)
		&"aim": return pose.get("aim_ground", Vector3.ZERO)
	var caster = pose.get("caster", Vector3.ZERO)
	return caster.origin if caster is Transform3D else caster


func _pose(track: PhenomenonTrack, source: StringName) -> Transform3D:
	var anchor: Dictionary = track.anchors.get(source, track.anchor)
	var heading: Vector3 = anchor.get("heading", Vector3.FORWARD)
	var up := Vector3.RIGHT if absf(heading.dot(Vector3.UP)) > .99 else Vector3.UP
	return Transform3D(Basis.looking_at(heading, up), anchor.get("locus", Vector3.ZERO))


func _lifecycle(track: PhenomenonTrack, source: StringName, packet: Dictionary, medium: Dictionary) -> bool:
	var previous: String = track.stages.get(source, "")
	var phase: String = packet.stage
	track.stages[source] = phase
	var origin := _origin(track, source, &"caster")
	var focus := not _field_plan(track, source).is_empty()
	var cue := {}
	if track.plan:
		cue = track.plan.lifecycle.get(source, track.plan.lifecycle.get(Bus.CAST_SCOPE, {}))
	var motion: int = cue.get("motion", Spec.Motion.HOLD)
	if phase in ["windup", "omen", "active"]:
		var floor_pt := _origin(track, source, &"aim") if focus else origin
		_effects.guide(source, floor_pt, cue.get("guide_width", 2.4), medium, motion, packet.progress, focus,
			track.phenomenon_id, track.generation)
		if phase == "omen" and track.plan and track.plan.tier == 3 and is_instance_valid(_camera_rig) \
				and _camera_rig.has_method("acquire_pitch_token"):
			_camera_rig.acquire_pitch_token(track.phenomenon_id, 35.0, 1.0, track.generation, 0.0)
	if phase == "windup" and track.plan:
		for form in track.plan.carrier_forms:
			if form.kind != &"arc_front" or (source != Bus.CAST_SCOPE and form.step_id != source \
					and form.step_id not in cue.get("preview_steps", [])):
				continue
			var silhouette := _pose(track, form.step_id)
			var at := origin - silhouette.basis.z * .83 + Vector3.UP * .90
			var preview := _forms.borrow(form.kind, form.id, form.step_id, at, track.phenomenon_id, track.generation)
			if preview:
				_forms.paint(preview, _medium_for(track, form.step_id, form.id, packet))
				_forms.front(preview, Transform3D(silhouette.basis, at), form.width_m * .5, form.arc_mix, [])
				preview.body.prepare(packet.reserve_ratio, packet.progress)
	if phase == previous:
		return false
	var at := _origin(track, source, &"locus")
	_cue_feedback(track, cue, phase, at, medium)
	var event_audio: Dictionary = cue.get("audio", {})
	var authored: StringName = event_audio.get(phase, &"")
	var host_node: Node = _host.get_ref() if _host else null
	if not authored.is_empty() and is_instance_valid(host_node):
		host_node.authored_audio.emit(StringName(phase), authored, at)
	match phase:
		"windup":
			_effects.atom(&"birth", origin, Vector3.UP, medium, 1.0, track.phenomenon_id, track.generation)
			if authored.is_empty() and is_instance_valid(host_node):
				host_node.audio_cue.emit(&"draw", medium.audio_family, origin)
		"omen":
			_effects.fluid(at, 1.35, medium, motion, .86, track.phenomenon_id, track.generation)
		"release":
			if authored.is_empty() and is_instance_valid(host_node):
				host_node.audio_cue.emit(&"launch", medium.audio_family, at)
		"completed", "interrupted", "tail":
			var target_owner := source if source != Bus.CAST_SCOPE else &""
			_forms.retire(target_owner, track.phenomenon_id, track.generation)
			_effects.retire(target_owner, track.phenomenon_id, track.generation)
			track.fields.erase(source)
			track.extents.erase(source)
			if authored.is_empty() and is_instance_valid(host_node):
				host_node.audio_cue.emit(&"tail", medium.audio_family, at)
			if source == Bus.CAST_SCOPE:
				if phase != "tail":
					retire_phenomenon(track.phenomenon_id, track.generation)
					return true
	return false


func _sample_form(track: PhenomenonTrack, form: Dictionary, kind: StringName,
		packet: Dictionary, medium: Dictionary) -> void:
	var at := _origin(track, form.step_id, &"locus")
	var w_id := StringName(String(packet.get("world_id", "")))
	var w_gen := int(packet.get("world_generation", 0))
	match kind:
		&"phase_fraction":
			if packet.fraction <= 0.0 and (form.kind != &"surface_sheet" or not _forms.has_sheet_at(packet.bed)):
				return
			at = packet.bed
		&"body_custody":
			at = packet.locus
		&"support_pressure":
			at = packet.contact_point
			if not packet.active and _forms.find(form.id, null, track.phenomenon_id, w_id) == null:
				return
		&"realized_extent":
			if packet.has("pose"):
				at = packet.pose.origin
			else:
				at = packet.get("center", at)
		&"compression_phase":
			if packet.get("position") is Vector3:
				at = packet.position
		&"solid_establishment":
			at = packet.get("base_position", at)

	var first := _forms.find(form.id, at, track.phenomenon_id, w_id) == null
	var slot := _forms.borrow(form.kind, form.id, form.step_id, at, track.phenomenon_id, track.generation, w_id, w_gen)
	if slot == null:
		return
	track.carrier_leases[form.id] = slot.lease_token()
	_forms.paint(slot, medium)
	match form.kind:
		&"arc_front", &"radial_wave":
			var pose := _pose(track, form.step_id)
			pose.origin = at
			if kind == &"phase_fraction":
				var wl_offset := float(packet.footprint.y) + .045
				if packet.has("waterline_y"):
					wl_offset = maxf(0.0, float(packet.waterline_y) - float(packet.bed.y)) + .045
				pose.origin.y += wl_offset
				var wet_radius := maxf(.12, packet.footprint.x * packet.fraction * .42)
				_forms.front(slot, pose, wet_radius, 1.0, [])
			else:
				pose = packet.get("pose", pose)
				_forms.front(slot, pose, packet.radius_m, packet.get("arc_mix", form.arc_mix), packet.segment_states)
				_state.front_radius_m = packet.radius_m
				var alive := 0
				for section in packet.segment_states:
					if section.alive:
						alive += 1
				_state.visible_segments = alive
		&"surface_sheet":
			slot.root.global_position = at
			var wl_h := float(packet.footprint.y) * .85
			if packet.has("waterline_y"):
				wl_h = maxf(0.001, float(packet.waterline_y) - float(packet.bed.y))
			slot.body.install_waterline_sheet(packet.footprint, wl_h)
			slot.body.set_phase_fraction(packet.fraction)
			slot.body.visible = not bool(packet.get("subgrid_spatial", false))
			if not w_id.is_empty() and _world_bound_entities.has(w_id):
				_world_bound_entities[w_id].carrier_lease = slot.lease_token()
				_world_bound_entities[w_id].carrier_kind = &"surface_sheet"
			if first and packet.fraction > 0.0:
				var waterline: Vector3 = Vector3(packet.locus.x, float(packet.bed.y) + wl_h, packet.locus.z) if packet.get("locus") is Vector3 else (packet.bed + Vector3.UP * wl_h)
				_effects.fluid(waterline, packet.footprint.x, medium, Spec.Motion.HOLD, 1.15, track.phenomenon_id, track.generation)
				_effects.mark(waterline, packet.footprint.x, medium, .72, track.phenomenon_id, track.generation)
		&"body_cluster":
			_forms.bodies(slot, packet, form.layout, form.width_m)
			_state.visible_bodies = mini(packet.bodies.size(), FormPool.SEGMENTS)
		&"open_veil":
			var pose := _pose(track, form.step_id)
			pose.origin = at
			slot.root.global_transform = pose
			if first:
				slot.body.enter("F08-01", .38, null, true)
			var load_ratio: float = packet.get("load_ratio", 0.0)
			slot.body.set_support_state(packet.get("active", true), load_ratio)
			if (packet.get("punctured", false) or load_ratio > .05) and not track.contact_marks.has(form.id):
				track.contact_marks[form.id] = true
				_effects.atom(&"load_cracks", at, packet.normal, medium, 1.25, track.phenomenon_id, track.generation)
		&"branch_filament":
			_forms.filament(slot, packet)
		&"core_orb":
			slot.root.global_position = at
			var absorption: float = packet.horizon_closure
			var size: float = packet.radius_m * packet.compaction_progress * (1.0 - absorption)
			slot.root.visible = size > 0.0
			slot.body.scale = Vector3.ONE * maxf(.001, size)
			_state.core_scale = size
		&"optical_lens":
			var radius: float = packet.get("field_radius_m", track.extents.get(form.step_id, {}).get("radius_m", form.width_m))
			slot.root.global_position = at
			_forms.optics(slot, packet, medium.core, radius)
			_state.lens_absorption = packet.get("horizon_closure", 0.0)
		&"solid_accretion":
			_forms.solid_envelope(slot, packet, medium)


func _contact(track: PhenomenonTrack, source: StringName, packet: Dictionary, planned: Dictionary) -> void:
	var medium: Dictionary = planned if packet.medium.is_empty() else _contact_media.get(Media.key_for(packet.medium), planned)
	var impulse: float = packet.impulse_Ns.length() if packet.impulse_Ns is Vector3 else float(packet.impulse_Ns)
	var size := clampf(.6 + sqrt(impulse) * .06, .6, 2.6)
	_effects.atom(medium.debris, packet.position, packet.normal, medium, size, track.phenomenon_id, track.generation)
	if planned.get("medium") == "fire" and medium.mist == &"steam":
		_effects.atom(medium.mist, packet.position, packet.normal, medium, size, track.phenomenon_id, track.generation)
	_effects.fluid(packet.position + packet.normal * .1, size, medium, Spec.Motion.DISPERSE, .88, track.phenomenon_id, track.generation)
	var cue := {}
	if track.plan:
		cue = track.plan.lifecycle.get(source, track.plan.lifecycle.get(Bus.CAST_SCOPE, {}))
	_cue_feedback(track, cue, "impact", packet.position, medium)
	if not packet.actor_hit:
		_effects.mark(packet.position, size, medium, .7, track.phenomenon_id, track.generation)
	else:
		_push_camera_shake(track, float(cue.get("shake", 0.0)))
	var authored: StringName = cue.get("audio", {}).get("impact", &"")
	var host_node: Node = _host.get_ref() if _host else null
	if is_instance_valid(host_node):
		if authored.is_empty():
			host_node.audio_cue.emit(&"impact", medium.audio_family, packet.position)
		else:
			host_node.authored_audio.emit(&"impact", authored, packet.position)


func _cue_feedback(track: PhenomenonTrack, cue: Dictionary, phase: String, at: Vector3, medium: Dictionary) -> void:
	if cue.get("camera", {}).get(phase) == &"local_impact":
		_push_camera_shake(track, .18)
	if cue.get("light", {}).has(phase):
		_effects.radiation(&"", at, 3.8, medium.core, 1.1, .32, track.phenomenon_id, track.generation)
		_acquire_light(track, at, medium.core, 1.1, 3.8)


func _push_camera_shake(track: PhenomenonTrack, amplitude: float) -> void:
	if amplitude <= 0.0:
		return
	if is_instance_valid(_camera_rig) and _camera_rig.has_method("push_impulse_token"):
		_camera_rig.push_impulse_token(track.phenomenon_id, amplitude, 0.24, track.generation)
	else:
		_fallback_shake = maxf(_fallback_shake, amplitude)


func _radiation(track: PhenomenonTrack, source: StringName, packet: Dictionary) -> void:
	var energy := 9.0 * (1.0 - exp(-float(packet.radiative_power_W) * .001 / 9.0))
	var warmth := smoothstep(880.0, 4600.0, packet.temperature_K)
	var color := Color("#a93415").lerp(Color("#ffdba6"), warmth * .45 + packet.melt_nucleation * .55)
	color = color.lerp(Color("#b9ddff"), packet.degenerate_crush).lerp(Color("#58201c"), packet.redshift_quench)
	var at: Vector3 = packet.get("position", _origin(track, source, &"locus"))
	if is_instance_valid(_lights):
		if energy > .001:
			_acquire_light(track, at, color, energy, 7.0)
		else:
			_release_light(track)
	else:
		_effects.radiation(source, at, 7.0, color, energy, -1.0, track.phenomenon_id, track.generation)
	track.quench = float(packet.redshift_quench)
	if _audio:
		_audio.acquire_quench_token(track.phenomenon_id, track.quench, track.generation)
	_state.radiative_light_energy = energy
	_state.radiative_light_color = color
	_state.redshift_quench = packet.redshift_quench


func _stored_release(track: PhenomenonTrack, source: StringName, packet: Dictionary, medium: Dictionary) -> void:
	var at: Vector3 = packet.get("position", _origin(track, source, &"locus"))
	var radius := maxf(.35, float(packet.radius_m))
	_effects.atom(&"dust_ring", at, Vector3.UP, medium, radius, track.phenomenon_id, track.generation)
	_effects.fluid(at, radius * 1.4, medium, Spec.Motion.DISPERSE, 1.12, track.phenomenon_id, track.generation)
	_effects.radiation(source, at, radius * 2.0, medium.core,
		clampf(sqrt(float(packet.thermal_J + packet.curvature_J)) * .07, 0.0, 3.2), .45,
		track.phenomenon_id, track.generation)
	_state.release_events += 1
	_state.last_release = packet


func _acquire_light(track: PhenomenonTrack, at: Vector3, color: Color, energy: float, radius: float) -> void:
	if not is_instance_valid(_lights) or light_scale <= 0.0:
		return
	if _lights.has_method("acquire_light_token"):
		_lights.acquire_light_token(track.phenomenon_id, at, color, energy * light_scale, radius, 0.28, 1.0, track.generation)
	elif _lights.has_method("begin_takeover"):
		_lights.begin_takeover(at, color, energy * light_scale, radius)


func _release_light(track: PhenomenonTrack) -> void:
	if not is_instance_valid(_lights):
		return
	if _lights.has_method("release_phenomenon_tokens"):
		_lights.release_phenomenon_tokens(track.phenomenon_id, track.generation)


func _release_director_tokens(track: PhenomenonTrack) -> void:
	_release_light(track)
	if is_instance_valid(_camera_rig) and _camera_rig.has_method("release_phenomenon_tokens"):
		_camera_rig.release_phenomenon_tokens(track.phenomenon_id, track.generation)
	if _audio:
		_audio.retire_phenomenon_voices(track.phenomenon_id, track.generation)


func _field_plan(track: PhenomenonTrack, source: StringName) -> Dictionary:
	if not track or not track.plan:
		return {}
	for form in track.plan.carrier_forms:
		if form.kind == &"optical_lens" and (source == Bus.CAST_SCOPE or form.step_id == source or form.id == source):
			return form
	return {}


func field_wind(at: Vector3) -> Vector3:
	if not at.is_finite():
		return Vector3.ZERO
	var result := Vector3.ZERO
	for track: PhenomenonTrack in _phenomena.values():
		for source in track.fields:
			var packet: Dictionary = track.fields[source]
			var form := _field_plan(track, source)
			var center: Vector3 = packet.get("center", packet.get("position", _origin(track, source, &"locus")))
			var offset := center - at
			var reach: float = packet.get("field_radius_m", track.extents.get(source, {}).get("radius_m", packet.get("radius_m", 0.0)))
			if reach <= 0.0:
				continue
			var envelope := 1.0 - smoothstep(0.0, reach, offset.length())
			if packet.has("wind"):
				result += (packet.wind as Vector3) * envelope
			elif packet.has("delta_g_m_s2"):
				result += Vector3.UP * clampf(packet.delta_g_m_s2, -1.8, 1.8) * envelope
			elif packet.has("field_GM"):
				var axis: Vector3 = offset.normalized()
				match form.get("axis", ""):
					"up": axis = Vector3.UP
					"down": axis = Vector3.DOWN
					"radial_out": axis = -axis
					"tangential": axis = Vector3.UP.cross(axis)
				var gain: float = packet.field_GM / maxf(.5, offset.length_squared())
				result += axis * clampf(gain, -1.8, 1.8) * envelope
	return result.limit_length(1.8)


func observations() -> Dictionary:
	var report := {}
	report.assign(_state)
	report.make_read_only()
	return report


func advance(dt: float) -> void:
	_clock += dt
	if _audio:
		_audio.advance_tokens(dt)
		if not _state.is_empty():
			_state.audio_cutoff_hz = Audio.cutoff_hz()
	if is_instance_valid(_camera_rig) and _camera_rig.has_method("advance_tokens"):
		_camera_rig.advance_tokens(dt, _clock)
	elif is_instance_valid(_camera):
		_fallback_shake = move_toward(_fallback_shake, 0.0, dt)
		_camera.v_offset = _camera_base + sin(_clock * 107.0) * _fallback_shake * .16


## Retire ONLY a single phenomenon's transient visual leases and director tokens.
## Never resets other active phenomena or world-bound entities (P0-T02, P0-T03)!
func retire_phenomenon(phenomenon_id: StringName, generation: int = -1) -> bool:
	if not _phenomena.has(phenomenon_id):
		return false
	var track: PhenomenonTrack = _phenomena[phenomenon_id]
	if generation >= 0 and track.generation != generation:
		return false
	_release_director_tokens(track)
	_forms.retire(&"", track.phenomenon_id, track.generation)
	_effects.retire(&"", track.phenomenon_id, track.generation)
	track.fields.clear()
	track.extents.clear()
	if not track.cast_id.is_empty() and _cast_to_phenomenon.get(track.cast_id) == phenomenon_id:
		_cast_to_phenomenon.erase(track.cast_id)
	_phenomena.erase(phenomenon_id)
	if _default_phenomenon_id == phenomenon_id:
		_default_phenomenon_id = _phenomena.keys().back() if not _phenomena.is_empty() else &""
	if not _state.is_empty():
		_state.active_phenomena = _phenomena.size()
	return true


## Retire all phenomena (stage exit / full fixture reset).
func retire() -> void:
	var ids := active_phenomenon_ids()
	for p_id in ids:
		retire_phenomenon(p_id)


func shutdown() -> void:
	retire()
	_world_bound_entities.clear()
	if is_instance_valid(_camera):
		_camera.v_offset = _camera_base
	_host = null
	_camera = null
	_camera_rig = null
	_lights = null
	_audio = null
