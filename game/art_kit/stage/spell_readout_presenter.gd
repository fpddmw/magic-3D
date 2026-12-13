extends RefCounted
## Multi-phenomenon readout presenter + persistent World Entity Presentation Binder
## + phenomenon-keyed global director arbitration proxy (P0-T01..T04, P0-T10).
const Spec = preload("res://art_kit/stage/spell_presentation_spec.gd")
const Bus = preload("res://art_kit/stage/spell_readout_bus.gd")
const Media = preload("res://art_kit/B_media/medium_material_library.gd")
const FormPool = preload("res://art_kit/A_carriers/form_carrier_pool.gd")
const EffectPool = preload("res://art_kit/D_events/lifecycle_effect_pool.gd")
const Audio = preload("res://art_kit/stage/spell_audio_player.gd")
const Fracture = preload("res://art_kit/C_dynamics/medium_fracture_presenter.gd")
const WaterStream = preload("res://art_kit/A_carriers/water_volumetric_stream_v2.gd")
const CanalAtom = preload("res://art_kit/A_carriers/ice/canal_phase_field_atom.gd")
const TerrainAtom = preload("res://art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd")
const NON_EMISSIVE_MEDIA := ["ice", "water", "snow", "frost", "rime", "rock", "wood", "air", "mist", "steam"]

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
	var wind_pulses := {}
	var contact_marks := {}
	var carrier_leases := {}
	var quench := 0.0
	var modulation := {}
	var impact_cooldown_until := 0.0
	var flow_shear := {}
	var phase_cue_until := 0.0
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
var _stress_cues := {}
var _state := {}
var _fracture: Fracture
var _stage: Node3D
var _terrain_overlay: TerrainAtom
var _canal_fields: Dictionary = {}
var _solid_mats_by_world: Dictionary = {}
var _dressed_shards := 0
var _dressed_stumps := 0


func set_stage(stage_node: Node3D) -> void:
	_stage = stage_node


func set_terrain_overlay(overlay: TerrainAtom) -> void:
	_terrain_overlay = overlay


func register_canal_field(world_id: String, atom: CanalAtom) -> void:
	if not world_id.is_empty() and is_instance_valid(atom):
		_canal_fields[world_id] = atom


func warmup(host: Node3D, forms: FormPool, effects: EffectPool, audio: Audio, camera: Camera3D, prepare_fracture := true) -> void:
	_host = weakref(host)
	_forms = forms
	_effects = effects
	_audio = audio
	_camera = camera
	if is_instance_valid(camera):
		_camera_base = camera.v_offset
	if prepare_fracture:
		_fracture = Fracture.new()
		host.add_child(_fracture)
		_fracture.warmup(host)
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
	if kind == &"flow_transfer":
		# Fixed reaches already have a terrain carrier. Their endpoints
		# must not borrow slots from the mobile stream pool.
		if packet.has("flux_mg_s") or packet.has("sections") or packet.has("liquid_samples"):
			return &""
		var f_wid := String(packet.get("world_id", packet.get("source_id", "")))
		var canal: CanalAtom = _canal_fields.get(f_wid)
		if canal:
			if packet.has("surface_velocity"):
				var vel: Vector3 = packet.surface_velocity
				canal.set_flow_velocity(Vector2(vel.x, vel.z))
			for sink: Dictionary in packet.get("suction_sinks", []):
				var pt: Vector3 = sink.get("world_pt", Vector3.ZERO)
				canal.add_ripple(Vector2(pt.x, pt.z), 0.32, -clampf(float(sink.get("flux_mg_s", 0.0)) * float(sink.get("dt_s", 0.016)) / 2.5e8, 0.0, 0.025))
			for imp: Dictionary in packet.get("surface_impacts", []):
				var pt_i: Vector3 = imp.get("position", Vector3.ZERO)
				canal.add_ripple(Vector2(pt_i.x, pt_i.z), 0.28, -clampf(float(imp.get("speed_m_s", 1.0)) * 0.022, 0.015, 0.09))
		if packet.has("spine_points") or packet.has("ballistic_parcels") \
				or (packet.has("source_point") and packet.has("target_point")):
			var owner_phen := track.phenomenon_id if track else &""
			var owner_gen := track.generation if track else 0
			var stream_key := StringName(String(packet.get("stream_id", packet.get("world_id", "stream_0"))))
			var w_id := StringName(String(packet.get("world_id", "")))
			var w_gen := int(packet.get("world_generation", 0))
			var f_slot := _forms.borrow(&"fluid_arch", stream_key, stream_key,
				packet.get("source_point", Vector3.ZERO), owner_phen, owner_gen, w_id, w_gen)
			if f_slot:
				_forms.fluid_arch(f_slot, packet)
		if track != null and packet.has("modulation"):
			var f_src := StringName(packet.get("step_id", Bus.CAST_SCOPE))
			_modulate_director(track, f_src, kind, packet, _medium_for(track, f_src, &"", packet))
		return &""
	if kind == &"phase_fraction":
		if packet.get("mode") == "partition_melt":
			var remaining := pow(float(packet.get("partition_mass_fraction", 1.0)), 1.0 / 3.0)
			_fracture.sample_partition_phase(int(packet.get("body_mount", 0)), Vector3.ONE * remaining)
			return &""
		if packet.get("mode", "") in ["melt", "snow_slump"]:
			_apply_solid_phase(packet)
			return &""
		if packet.has("h_water_field") and packet.has("h_ice_field") and packet.has("grid_dims") and is_instance_valid(_stage):
			var p_wid := String(packet.get("world_id", "pool"))
			var bed: Vector3 = packet.get("bed", Vector3.ZERO)
			var fp3: Vector3 = packet.get("footprint", Vector3(2.8, 0.4, 11.0))
			var fp2 := Vector2(maxf(0.2, fp3.x), maxf(0.2, fp3.z))
			var canal: CanalAtom = _stage.ensure_canal_field(p_wid, Vector2(bed.x, bed.z) - fp2 * 0.5, fp2, float(packet.get("waterline_y", bed.y)))
			canal.set_mass_grid(packet.h_ice_field, packet.h_water_field, packet.get("broken_cells", []), packet.get("dry_cells", []),
				packet.grid_dims, float(packet.get("waterline_y", bed.y)), int(packet.get("total_mass_mg", 1)),
				int(packet.get("ice_mass_mg", 0)), packet.get("locus", Vector3.INF))
			return &""
		if packet.get("mode") in ["pool_phase", "surface_film"]:
			return &""
	if kind == &"surface_deposit":
		# A resolved footprint belongs to the wet receiver. Do not stamp a
		# second, averaged patch at the grid origin.
		if packet.has("film_grid"): return &""
		var surf_med := String(packet.get("medium", ""))
		var pos: Vector3 = packet.get("position", Vector3.ZERO)
		var pos_xz := Vector2(pos.x, pos.z)
		var from_v: Variant = packet.get("sweep_from")
		var from_xz := Vector2((from_v as Vector3).x, (from_v as Vector3).z) if from_v is Vector3 and (from_v as Vector3).is_finite() else Vector2.INF
		var rad := maxf(0.45, float(packet.get("radius_m", sqrt(maxf(0.25, float(packet.get("area_m2", 1.0)))) * 0.55)))
		if is_instance_valid(_terrain_overlay):
			var mode_s := String(packet.get("mode", ""))
			if surf_med == "frost":
				var cov := float(packet.get("frost_coverage", 0.0))
				if mode_s == "sublimation":
					_terrain_overlay.apply_frost_sublimation(pos_xz, rad, cov, from_xz)
				elif packet.has("frost_coverage") and cov > 0.001:
					_terrain_overlay.apply_dry_frost(pos_xz, rad, maxf(0.18, cov), from_xz)
			elif surf_med == "water":
				if mode_s == "glaze_melt":
					_terrain_overlay.apply_glaze(pos_xz, rad, false, 0.0, from_xz)
				elif mode_s != "snow_melt":
					var wet_amt := clampf(float(packet.get("delta_wet_mg", packet.get("mass_mg", 400_000))) / 250_000.0, 0.38, 1.0)
					_terrain_overlay.paint_wet_water(from_xz if from_xz.is_finite() else pos_xz, pos_xz, rad, wet_amt)
			elif surf_med == "ice":
				var frac := clampf(float(packet.get("mass_mg", 100_000)) / maxf(1.0, float(packet.get("mass_mg", 100_000) + packet.get("remaining_stock_mg", 0))), 0.35, 1.0)
				_terrain_overlay.apply_glaze(pos_xz, rad, mode_s != "glaze_melt", 1.0 - frac if mode_s == "glaze_melt" else frac, from_xz)
			elif surf_med == "snow":
				var wind_v := field_wind(pos)
				_terrain_overlay.sync_snow_deposit(packet.get("support_cells", []), packet.get("h_snow_m", []),
					int(packet.get("melted_mg", 0)), pos_xz, rad, String(packet.get("world_id", "snow_0")), Vector2(wind_v.x, wind_v.z))
			elif surf_med == "rime":
				var r_wid := String(packet.get("world_id", ""))
				for sm: ShaderMaterial in _solid_mats_by_world.get(r_wid, []):
					if is_instance_valid(sm):
						sm.set_shader_parameter("rime_coat_weight", 0.5)
						sm.set_shader_parameter("rime_wind_dir_world", packet.get("wind_dir", Vector3.RIGHT))
		if surf_med == "steam":
			_effects.sample_vapor(packet)
		if surf_med in ["frost", "water", "ice", "snow", "rime", "steam"]:
			return &""
	if kind == &"thermal_field":
		return &""
	if kind == &"perceptual_channel" and packet.get("channel", "") == "steam_sight":
		_effects.sample_vapor(packet)
		return &""
	if kind == &"contact_settlement":
		if packet.get("event") == "dry_phase":
			_forms.retire_solid_shell(&"", track.phenomenon_id if track else StringName(packet.get("phenomenon_id", "")),
				track.generation if track else int(packet.get("phenomenon_generation", -1)))
			return &""
	if kind == &"structural_detach":
		var pt_d: Vector3 = packet.get("position", Vector3.ZERO)
		for canal: CanalAtom in _canal_fields.values():
			if is_instance_valid(canal) and canal.contains_xz(Vector2(pt_d.x, pt_d.z)):
				canal.add_ripple(Vector2(pt_d.x, pt_d.z), 0.35, -0.085)
		var d_wid := String(packet.get("world_id", ""))
		if not d_wid.is_empty():
			_solid_mats_by_world.erase(d_wid)
	if kind == &"body_custody" and packet.has("solid_tube") and packet.has("body_mount"):
		_dress_solid_tube_mount(int(packet.body_mount), packet.solid_tube, String(packet.get("world_id", "")))
	if kind == &"support_pressure":
		_sample_solid_stress(packet, track)
	var world_handled := _apply_world_entity_binder(kind, packet, track)
	if track == null:
		if world_handled:
			_state.world_bound_entities = _world_bound_entities.size()
		return &""

	var source := StringName(packet.get("step_id", Bus.CAST_SCOPE))
	var medium := _medium_for(track, source, &"", packet)
	var phase_medium: String = packet.get("medium", packet.get("medium_profile", "water" if kind in [&"phase_fraction", &"flow_transfer"] else ""))
	if packet.has("modulation") and phase_medium in ["ice", "water", "snow"]:
		_modulate_director(track, source, kind, packet, medium)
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
				_present_detach(packet, medium, track.phenomenon_id, track.generation)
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

	var medium_key := String(packet.get("medium", packet.get("medium_profile", "")))
	if medium_key.is_empty():
		if kind == &"phase_fraction":
			medium_key = "ice"
		elif _world_bound_entities.has(wid):
			medium_key = String(_world_bound_entities[wid].get("medium_name", "rock"))
		else:
			medium_key = "ice" if String(packet.get("tier", "")) in ["loose", "crystalline_ice"] else "rock"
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
			if not has_plan:
				var lease: Dictionary = entry.get("carrier_lease", {})
				if lease.is_empty() or _forms.validate_lease(lease) == null:
					lease = _forms.bind_lease(&"solid_accretion", wid, wid, at, owner_phen, owner_gen, wid, w_gen)
					entry.carrier_lease = lease
					entry.carrier_kind = &"solid_accretion"
				if not lease.is_empty():
					_forms.sample_lease(lease, kind, packet, medium)
					var s_slot := _forms.validate_lease(lease)
					if s_slot and not s_slot.active_ice_materials.is_empty():
						_solid_mats_by_world[String(wid)] = s_slot.active_ice_materials
			entry.last_packet = packet
			_world_bound_entities[wid] = entry
			return not has_plan

		&"phase_fraction":
			entry.phase_updates = int(entry.phase_updates) + 1
			entry.last_packet = packet
			_world_bound_entities[wid] = entry
			return not has_plan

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
			_forms.retire_solid_shell(wid, owner_phen, owner_gen)
			_solid_mats_by_world.erase(String(wid))
			if entry.get("carrier_kind") == &"solid_accretion":
				entry.carrier_lease = {}
			_world_bound_entities[wid] = entry
			_present_detach(packet, medium, owner_phen, owner_gen)
			return true

		&"contact_settlement":
			entry.contact_count = int(entry.contact_count) + 1
			_world_bound_entities[wid] = entry
			# The liquid carrier already supplies real ballistic parcels. A wet
			# contact has no rigid debris to instantiate.
			if packet.get("event") == "supported" or packet.get("response") == "water_splash":
				return true
			if not has_plan:
				var impulse: float = packet.impulse_Ns.length() if packet.impulse_Ns is Vector3 else float(packet.impulse_Ns)
				var size := clampf(.6 + sqrt(impulse) * .06, .6, 2.6)
				_effects.atom(medium.debris, packet.position, packet.normal, medium, size)
				var host_node: Node = _host.get_ref() if _host else null
				if is_instance_valid(host_node):
					host_node.audio_cue.emit(&"impact", medium.audio_family, packet.position)
				return true
			return false

		&"surface_deposit":
			entry.last_packet = packet
			_world_bound_entities[wid] = entry
			if String(packet.get("medium", "")) == "snow" and packet.get("response") == "yield":
				var former := StringName(packet.get("source_world_id", ""))
				if not former.is_empty():
					_forms.retire_solid_shell(former, owner_phen, owner_gen)
					_world_bound_entities.erase(former)
				return true
			return false

	_world_bound_entities[wid] = entry
	return false


func _present_detach(packet: Dictionary, medium: Dictionary, phenomenon: StringName, generation: int) -> void:
	_state.detach_events += 1
	var stump: bool = not packet.get("stump_cut_planes", []).is_empty() or not packet.get("stump_plane_cells", []).is_empty()
	var host_node: Node = _host.get_ref() if _host else null
	_forward_fracture(packet)
	if not stump or int(packet.get("retained_mass_mg", 1)) <= 0:
		_effects.atom(&"irregular_cavity", packet.get("cavity_locus", packet.position), Vector3.UP, medium, 1.35,
			phenomenon, generation)
	var normal: Vector3 = packet.get("stress_axis", Vector3.UP)
	var stress_norm := Vector3.UP if normal.is_zero_approx() else normal.normalized()
	var size: Variant = packet.get("size_m", .5)
	var span: float = size[size.max_axis_index()] if size is Vector3 else float(size)
	_effects.atom(medium.debris, packet.position, stress_norm, medium, clampf(span, .35, 2.0), phenomenon, generation)
	if is_instance_valid(host_node):
		host_node.audio_cue.emit(&"impact", medium.audio_family, packet.position)


func _forward_fracture(packet: Dictionary) -> void:
	var stump := instance_from_id(int(packet.get("stump_mount", 0))) as RigidBody3D
	var shards: Array[RigidBody3D] = []
	var mounts: Dictionary = packet.get("shard_mounts", {})
	for shard_id in packet.get("shard_ids", []):
		var body := instance_from_id(int(mounts.get(shard_id, 0))) as RigidBody3D
		if is_instance_valid(body):
			shards.append(body)
	var parent := instance_from_id(int(packet.get("body_mount", 0))) as RigidBody3D
	var clipped := false
	if is_instance_valid(parent) and packet.has("shard_cut_planes"):
		var uncut := parent.get_node_or_null("VolumetricTubeVisualV2") as MeshInstance3D
		clipped = is_instance_valid(uncut) and _fracture.dress_cut_surface(uncut, shards, packet)
	if packet.has("stump_tube") and is_instance_valid(stump):
		_dress_solid_tube_mount(stump.get_instance_id(), packet.stump_tube, String(packet.get("world_id", "")))
	if clipped:
		_dressed_shards += shards.size()
		return
	if packet.has("detached_tube") and not shards.is_empty():
		_dress_solid_tube_mount(shards[0].get_instance_id(), packet.detached_tube, String(packet.get("detached_world_id", "")))
	if packet.get("fracture_mode") == "melt_sever":
		return
	if not packet.get("shard_cut_planes", {}).is_empty() 			and _fracture.dress_fracture_commit(null, stump, shards, packet):
		_dressed_shards += shards.size()
		_dressed_stumps += int(is_instance_valid(stump))
		return
	var shards_geometry: Dictionary = packet.get("shard_geometry", {})
	for body in shards:
		var geometry: Dictionary = shards_geometry.get(String(body.get_meta("world_id", "")), {})
		if not geometry.is_empty() and _fracture.dress_partition_skin(body, geometry):
			_dressed_shards += 1
		elif geometry.is_empty() and _fracture.dress_collider(body, String(packet.get("medium", ""))):
			# Physical partitions without a pre-cut skin still have closed
			# convex faces that the material presenter can dress.
			_dressed_shards += 1


func _dress_solid_tube_mount(mount_id: int, tube_dict: Dictionary, world_id: String) -> void:
	var mount := instance_from_id(mount_id) as Node3D
	if not is_instance_valid(mount) or (mount.has_meta(&"solid_rmf_tube_dressed") and not tube_dict.has("bin_alive_mask")):
		return
	for child in mount.get_children():
		if child is MeshInstance3D:
			child.hide()
	var vis := WaterStream.build_solid_rmf_tube_visual(mount, tube_dict)
	if is_instance_valid(vis):
		vis.show()
		mount.set_meta(&"solid_rmf_tube_dressed", true)
		if not world_id.is_empty() and vis.material_override is ShaderMaterial:
			_solid_mats_by_world[world_id] = [vis.material_override as ShaderMaterial]


func _apply_solid_phase(packet: Dictionary) -> void:
	var id := StringName(packet.get("world_id", ""))
	var slot := _forms.find(id, null, &"", id)
	if slot and slot.kind == &"solid_accretion" and int(packet.get("remaining_mass_mg", 1)) <= 0:
		_forms.retire_solid_shell(id, &"", -1)
		_solid_mats_by_world.erase(String(id))


func _sample_solid_stress(packet: Dictionary, track: PhenomenonTrack) -> void:
	var world_id := StringName(packet.get("world_id", ""))
	var ratio := float(packet.get("load_ratio", 0.0))
	var canal: CanalAtom = _canal_fields.get(String(world_id))
	if canal:
		canal.set_load_stress(Vector2(packet.contact_point.x, packet.contact_point.z), ratio)
	if ratio <= 0.0 or not _forms.load_solid_shell(world_id, ratio) or ratio < 0.70:
		return
	var phen := track.phenomenon_id if track else StringName(packet.get("phenomenon_id", ""))
	var generation := track.generation if track else int(packet.get("phenomenon_generation", 0))
	var step := String(packet.get("step_id", ""))
	var key := [phen if not phen.is_empty() else world_id, step]
	if _clock < float(_stress_cues.get(key, -1.0)):
		return
	_stress_cues[key] = _clock + 0.25
	var at: Vector3 = packet.contact_point
	var medium: Dictionary = Media.appearance(_world_bound_entities.get(world_id, {}).get("medium_name", "rock"))
	_effects.atom(&"load_cracks", at, packet.normal, medium, 1.25, phen, generation)
	var host_node: Node = _host.get_ref() if _host else null
	if is_instance_valid(host_node):
		host_node.audio_cue.emit(&"strain", medium.audio_family, at)


func _sample_castless_form(track: PhenomenonTrack, kind: StringName, source: StringName,
		packet: Dictionary, medium: Dictionary) -> void:
	match kind:
		&"realized_extent":
			if packet.get("segment_states", []).is_empty() and not packet.has("arc_mix"):
				return
			var at: Vector3 = packet.get("pose", Transform3D.IDENTITY).origin if packet.has("pose") else packet.get("center", Vector3.ZERO)
			var slot := _forms.borrow(&"arc_front" if packet.has("arc_mix") else &"radial_wave",
				source, source, at, track.phenomenon_id, track.generation)
			if slot:
				_forms.paint(slot, medium)
				var pose: Transform3D = packet.get("pose", Transform3D(Basis.IDENTITY, at))
				if _has_pressure_wind(packet):
					_present_pressure(track, slot, pose, packet)
				else:
					_forms.front(slot, pose, packet.radius_m, float(packet.get("arc_mix", 0.6)), packet.segment_states)
				_state.front_radius_m = packet.radius_m
		&"body_custody":
			if packet.has("world_id"):
				return
			if packet.phase in ["release", "custody_released"]:
				var previous := _forms.find(source, null, track.phenomenon_id)
				if previous:
					_forms.transition_lease(previous.lease_token(), &"custody_release")
				return
			var cluster := _forms.borrow(&"body_cluster", source, source, packet.locus, track.phenomenon_id, track.generation)
			if cluster:
				_forms.paint(cluster, medium)
				_forms.bodies(cluster, packet, "arc", 1.5)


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
		if phase == "omen" and packet.charge_ready and float(packet.reserve_ratio) >= 0.60 and is_instance_valid(_camera_rig) \
				and _camera_rig.has_method("acquire_pitch_token"):
			_camera_rig.acquire_pitch_token(track.phenomenon_id, 35.0, 1.0, track.generation, 0.0)
	if phase == "windup" and track.plan:
		for form in track.plan.carrier_forms:
			if form.kind != &"arc_front" or form.get(Spec.PRESSURE_LAUNCH, false) \
					or (source != Bus.CAST_SCOPE and form.step_id != source \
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
	if String(medium.get("medium", "")) not in NON_EMISSIVE_MEDIA:
		_cue_feedback(track, cue, phase, at, medium)
	var event_audio: Dictionary = cue.get("audio", {})
	var authored: StringName = event_audio.get(phase, &"")
	var host_node: Node = _host.get_ref() if _host else null
	if not authored.is_empty() and is_instance_valid(host_node):
		host_node.authored_audio.emit(StringName(phase), authored, at)
	match phase:
		"windup":
			if authored.is_empty() and is_instance_valid(host_node):
				host_node.audio_cue.emit(&"draw", medium.audio_family, origin)
		"omen":
			pass
		"release":
			if authored.is_empty() and is_instance_valid(host_node):
				host_node.audio_cue.emit(&"launch", medium.audio_family, at)
		"completed", "interrupted", "tail":
			var target_owner := source if source != Bus.CAST_SCOPE else &""
			_forms.retire(target_owner, track.phenomenon_id, track.generation)
			_effects.retire(target_owner, track.phenomenon_id, track.generation)
			track.fields.erase(source)
			track.extents.erase(source)
			track.wind_pulses.erase(source)
			if authored.is_empty() and is_instance_valid(host_node):
				host_node.audio_cue.emit(&"tail", medium.audio_family, at)
			if source == Bus.CAST_SCOPE:
				if phase != "tail":
					retire_phenomenon(track.phenomenon_id, track.generation)
					return true
	return false


func _sample_form(track: PhenomenonTrack, form: Dictionary, kind: StringName,
		packet: Dictionary, medium: Dictionary) -> void:
	if form.kind == Spec.FLUID_ARCH:
		return
	var pressure: bool = form.get(Spec.PRESSURE_LAUNCH, false)
	if pressure and not _has_pressure_wind(packet):
		return
	var at := _origin(track, form.step_id, &"locus")
	var w_id := StringName(String(packet.get("world_id", "")))
	var w_gen := int(packet.get("world_generation", 0))
	match kind:
		&"phase_fraction":
			if packet.fraction <= 0.0:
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
				if pressure:
					_present_pressure(track, slot, pose, packet)
				else:
					pose = packet.get("pose", pose)
					_forms.front(slot, pose, packet.radius_m, packet.get("arc_mix", form.arc_mix), packet.segment_states)
				_state.front_radius_m = packet.radius_m
				var alive := 0
				for section in packet.segment_states:
					if section.alive:
						alive += 1
				_state.visible_segments = alive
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
			if (packet.get("punctured", false) or load_ratio >= 0.70) and not track.contact_marks.has(form.id):
				track.contact_marks[form.id] = true
				_effects.atom(&"load_cracks", at, packet.normal, medium, 1.25, track.phenomenon_id, track.generation)
		&"branch_filament":
			_forms.filament(slot, packet)
		&"core_orb":
			_state.core_scale = _forms.core_orb(slot, packet)
		&"optical_lens":
			var radius: float = packet.get("field_radius_m", track.extents.get(form.step_id, {}).get("radius_m", form.width_m))
			slot.root.global_position = at
			_forms.optics(slot, packet, medium.core, radius)
			_state.lens_absorption = packet.get("horizon_closure", 0.0)
		&"solid_accretion":
			_forms.solid_envelope(slot, packet, medium)
			if not w_id.is_empty() and not slot.active_ice_materials.is_empty():
				_solid_mats_by_world[String(w_id)] = slot.active_ice_materials


static func _has_pressure_wind(packet: Dictionary) -> bool:
	return packet.has("arc_mix") and packet.get("wind") is Vector3 and not packet.wind.is_zero_approx()


func _present_pressure(track: PhenomenonTrack, slot: FormPool.Slot, pose: Transform3D, packet: Dictionary) -> void:
	var wind: Vector3 = packet.wind
	track.wind_pulses[slot.owner] = _clock + .30
	var direction := wind.normalized()
	if packet.has("pose"):
		pose = packet.pose
	else:
		var up := Vector3.RIGHT if absf(direction.y) > .98 else Vector3.UP
		pose.basis = Basis.looking_at(direction, up)
		pose.origin = packet.get("center", pose.origin)
	if slot.age >= slot.next_splash_s:
		slot.next_splash_s = slot.age + .24
		_effects.fluid(pose.origin + direction * (packet.radius_m * .40),
			clampf(packet.radius_m * .58, .38, 1.8), _contact_media["air"], Spec.Motion.DIRECT, .40,
			track.phenomenon_id, track.generation, Color("#c6d1d8"))
	_forms.pressure_launch(slot, pose, packet.radius_m, packet.arc_mix, packet.segment_states, wind)


func _contact(track: PhenomenonTrack, source: StringName, packet: Dictionary, planned: Dictionary) -> void:
	var medium: Dictionary = planned if packet.medium.is_empty() else _contact_media.get(Media.key_for(packet.medium), planned)
	var impulse: float = packet.impulse_Ns.length() if packet.impulse_Ns is Vector3 else float(packet.impulse_Ns)
	var size := clampf(.6 + sqrt(impulse) * .06, .6, 2.6)
	_effects.atom(medium.debris, packet.position, packet.normal, medium, size, track.phenomenon_id, track.generation)
	var cue := {}
	if track.plan:
		cue = track.plan.lifecycle.get(source, track.plan.lifecycle.get(Bus.CAST_SCOPE, {}))
	var non_emissive := String(medium.get("medium", "")) in NON_EMISSIVE_MEDIA or String(packet.get("medium", "")) in NON_EMISSIVE_MEDIA
	if not non_emissive:
		_cue_feedback(track, cue, "impact", packet.position, medium)
	if packet.actor_hit and not non_emissive:
		_push_camera_shake(track, float(cue.get("shake", 0.0)))
	var authored: StringName = cue.get("audio", {}).get("impact", &"")
	var host_node: Node = _host.get_ref() if _host else null
	if is_instance_valid(host_node):
		if authored.is_empty():
			host_node.audio_cue.emit(&"impact", medium.audio_family, packet.position)
		else:
			host_node.authored_audio.emit(&"impact", authored, packet.position)


func _modulate_director(track: PhenomenonTrack, source: StringName, kind: StringName,
		packet: Dictionary, medium: Dictionary) -> void:
	var m: Dictionary = packet.modulation
	var flux := smoothstep(0.12, 0.94, float(m.sigma_flux))
	var impulse := smoothstep(0.08, 0.95, float(m.sigma_impulse))
	var weight := 1.0 - (1.0 - flux) * (1.0 - impulse * 0.72)
	track.modulation[source] = m
	if kind == &"flow_transfer":
		if packet.get("active", true) and packet.has("source_point") and packet.has("target_point"):
			track.flow_shear[source] = {"start": packet.source_point, "target": packet.target_point,
				"weight": weight, "valid_until": _clock + 0.25}
		else:
			track.flow_shear.erase(source)
	var at: Vector3 = packet.get("position", packet.get("target_point", packet.get("bed", _origin(track, source, &"locus"))))
	if kind == &"solid_establishment":
		at = packet.get("base_position", at)
	var med_key := String(packet.get("medium", packet.get("medium_profile", medium.get("medium", ""))))
	var emissive := not med_key.is_empty() and Media.key_for(med_key) not in NON_EMISSIVE_MEDIA
	if weight > 0.001 and emissive:
		track.phase_cue_until = _clock + lerpf(0.24, 0.55, weight)
		if is_instance_valid(_lights) and light_scale > 0.0 and _lights.has_method("acquire_light_token"):
			_lights.acquire_light_token(track.phenomenon_id, at, medium.core, (0.3 + 2.7 * weight) * light_scale,
				lerpf(2.4, 7.0, weight), 1.0, weight, track.generation)
			if _lights.has_method("acquire_sky_dim_token"):
				_lights.acquire_sky_dim_token(track.phenomenon_id, lerpf(1.0, 0.62, weight), weight, track.generation)
	if kind in [&"contact_settlement", &"structural_detach", &"surface_deposit"] and _clock >= track.impact_cooldown_until and impulse > 0.0:
		_push_camera_shake(track, 0.24 * impulse * lerpf(0.55, 1.0, flux))
		track.impact_cooldown_until = _clock + lerpf(0.28, 0.10, weight)
	if float(m.sigma_flux) >= 0.86 and is_instance_valid(_camera_rig) and _camera_rig.has_method("acquire_pitch_token"):
		_camera_rig.acquire_pitch_token(track.phenomenon_id, 35.0, smoothstep(0.86, 1.0, float(m.sigma_flux)), track.generation, 0.0)


func _cue_feedback(track: PhenomenonTrack, cue: Dictionary, phase: String, at: Vector3, medium: Dictionary) -> void:
	if cue.get("camera", {}).get(phase) == &"local_impact":
		_push_camera_shake(track, .18)
	var med_key := String(medium.get("medium", ""))
	if cue.get("light", {}).has(phase) and med_key not in NON_EMISSIVE_MEDIA:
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
	var rad_energy := clampf(sqrt(float(packet.thermal_J + packet.curvature_J)) * .07, 0.0, 3.2)
	if rad_energy > 0.01 and String(medium.get("medium", "")) not in NON_EMISSIVE_MEDIA:
		_effects.radiation(source, at, radius * 2.0, medium.core, rad_energy, .45,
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
		for shear: Dictionary in track.flow_shear.values():
			if float(shear.valid_until) <= _clock:
				continue
			var nearest := Geometry3D.get_closest_point_to_segment(at, shear.start, shear.target)
			var envelope := 1.0 - smoothstep(0.0, 1.4, nearest.distance_to(at))
			result += (shear.start as Vector3).direction_to(shear.target) * (float(shear.weight) * envelope * 1.35)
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
				var pulse := 1.0
				if track.wind_pulses.has(source):
					pulse = smoothstep(0.0, .30, float(track.wind_pulses[source]) - _clock)
				var tuning: Dictionary = track.modulation.get(source, {})
				var gain := 1.0 if tuning.is_empty() else lerpf(0.25, 1.0,
					smoothstep(0.0, 1.0, maxf(float(tuning.sigma_flux), float(tuning.sigma_impulse))))
				result += (packet.wind as Vector3) * envelope * pulse * gain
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
	_state.dressed_shards = _dressed_shards
	_state.dressed_stumps = _dressed_stumps
	var report := {}
	report.assign(_state)
	report.make_read_only()
	return report


func advance(dt: float) -> void:
	if _fracture:
		_fracture.advance_mounts()
	_clock += dt
	for track: PhenomenonTrack in _phenomena.values():
		if track.phase_cue_until > 0.0 and _clock >= track.phase_cue_until:
			track.phase_cue_until = 0.0
			_release_light(track)
			if is_instance_valid(_camera_rig) and _camera_rig.has_method("release_pitch_token"):
				_camera_rig.release_pitch_token(track.phenomenon_id, track.generation)
	for key in _stress_cues.keys():
		if _clock >= _stress_cues[key]:
			_stress_cues.erase(key)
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
	track.wind_pulses.clear()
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
