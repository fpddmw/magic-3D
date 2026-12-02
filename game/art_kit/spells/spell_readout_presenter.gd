extends RefCounted
## The adapters consume sampled geometry and budgets. They never change a world body.
const ChannelAudio = preload("spell_channel_audio.gd")

var stage
var _nodes: Dictionary[String, Node3D]
var _core_lights: Dictionary[String, OmniLight3D]
var _anchors: Dictionary[String, String]
var _delivered_tears := {}
var _events: Dictionary
var _state: Dictionary
var _audio_sources: Dictionary[String, Node]
var _byproduct_stamps: Dictionary[String, int]


func begin(host: Node3D) -> void:
	stage = host
	_events.clear()
	_delivered_tears.clear()
	_byproduct_stamps.clear()
	_state = {"phase_index":-1, "radiative_light_energy":0.0, "lens_absorption":0.0, "core_scale":0.0,
		"redshift_quench":0.0, "audio_cutoff_hz":ChannelAudio.cutoff_hz(), "audio_duck_db":0.0,
		"radiative_light_color":Color.BLACK, "core_visible":false, "detach_events":0, "release_events":0,
		"comminution_samples":0, "cavity_events":0, "spall_events":0}


func snapshot() -> Dictionary:
	var result := _state.duplicate(true)
	result.make_read_only()
	return result


func move_anchors() -> void:
	for key in _anchors:
		if is_instance_valid(_nodes.get(key)): _nodes[key].global_position = stage.anchor_point(_anchors[key])


func apply(kind: StringName, packet: Dictionary) -> void:
	var source: String = packet.get("step_id", "")
	var bindings := stage.track.bindings_for(kind, source) as Array
	if kind == &"structural_detach":
		# Let the surface event supply dust and audio before the cavity is opened.
		bindings = bindings.filter(func(b): return b.renderer == "tear") + bindings.filter(func(b): return b.renderer != "tear")
	for binding: Dictionary in bindings:
		var key := String(binding.get("id", "%s/%s" % [binding.renderer, source]))
		var carrier_id := String(binding.get("carrier_id", source if not source.is_empty() else "main"))
		match binding.renderer:
			"lens", "matter_core", "byproducts": _sample_optical(key, binding, kind, packet)
			"radiation": _sample_light(key, binding, packet)
			"front": _sample_front(carrier_id, binding, packet)
			"support": stage.support_sample(packet.active, packet.load_ratio, packet.contact_point, packet.normal, carrier_id)
			"pressure_dust": _sample_pressure(key, binding, packet)
			"phase":
				if packet.fraction > 0.0 and not stage.atom_for("floe", carrier_id).is_empty():
					stage.freeze_sample(packet.fraction, packet.bed, packet.footprint, null, carrier_id)
			"tear": _sample_tear(key, binding, kind, packet)
			"irregular_cavity": _sample_cavity(key, binding, packet)
			"comminution": _sample_comminution(key, binding, packet)
			"clipped_shards": _sample_shards(key, binding, packet)
			"release": _sample_release(key, binding, packet)


func _sample_front(id: String, binding: Dictionary, state: Dictionary) -> void:
	var front: Node3D = stage.carrier_nodes.get(id)
	if state.radius_m <= 0.0 or state.segment_states.is_empty():
		if is_instance_valid(front): front.hide()
		return
	if stage.atom_for("wave", id).is_empty() and stage.atom_for("crescent", id).is_empty(): return
	var pose: Transform3D = state.get("pose", Transform3D(Basis.looking_at(stage.direction), stage.center))
	if not is_instance_valid(front):
		stage.front_started(pose, binding.get("arc_mix", .82), id)
		front = stage.carrier_nodes.get(id)
	if not is_instance_valid(front): return
	front.show()
	var sections: Array[Dictionary] = []
	sections.assign(state.segment_states)
	stage.front_sample(pose, sections, id)
	if front.has_method("realized"):
		front.realized(state.radius_m, binding.get("opening", .94), binding.get("dust_weight", .55))
	elif not stage.atom_for("crescent", id).is_empty() and is_instance_valid(front.get("blade")):
		front.blade.scale = Vector3.ONE * state.radius_m
	var dust: Node = stage._channels.get(stage._channel_key("dust_ring", id))
	if is_instance_valid(dust) and dust.has_method("realized"): dust.realized(state.radius_m, 1.0)
	_state.front_radius_m = state.radius_m
	_state.visible_segments = state.segment_states.filter(func(segment): return segment.alive).size()


func _sample_optical(key: String, binding: Dictionary, kind: StringName, packet: Dictionary) -> void:
	var absorption: float = packet.get("horizon_closure", 0.0)
	# Modulate physical radius at both endpoints so even the first committed kg
	# and the last visible mantle sample have vanishing projected area.
	var scale_m: float = packet.get("radius_m", 0.0) * packet.get("compaction_progress", 0.0) * (1.0 - absorption)
	if kind == &"compression_phase":
		_state.phase_index = packet.phase_index  # Diagnostic only.
		_state.lens_absorption = absorption
		_state.core_scale = scale_m
		_state.core_visible = scale_m > 0.0
		_state.redshift_quench = packet.redshift_quench
	var core: bool = binding.renderer == "matter_core"
	if core and scale_m <= 0.0 and not _nodes.has(key): return
	var atom: String = {"matter_core":"compressed_matter_core", "lens":"optical_field_lens", "byproducts":"byproducts"}[binding.renderer]
	var body := _node(key, atom, binding)
	if not is_instance_valid(body): return
	_anchors[key] = binding.get("anchor", "locus")
	body.global_position = stage.anchor_point(_anchors[key])
	var presentation := packet.duplicate()
	presentation["absorption"] = absorption
	presentation["lens_absorption"] = absorption
	presentation["core_scale"] = scale_m
	presentation["tint"] = binding.tint
	presentation["lens_extent_m"] = binding.get("radius_m", maxf(packet.get("radius_m", 0.0), 1.0))
	var bound := _deliver(body, kind, presentation)
	if core:
		_state.core_bound = bound
		body.visible = scale_m > 0.0 or absorption > 0.0
		# Older C1 packages expose their visual shell under body. New C1 can
		# use core_scale in its packet-aware adapter or set_compression_state().
		if not body.has_method("apply_readout") and not body.has_method("set_compression_state"):
			var shell := body.get("body") as Node3D
			if is_instance_valid(shell):
				shell.visible = scale_m > 0.0
				shell.scale = Vector3.ONE * maxf(.000001, scale_m)
		var light := body.get_node_or_null("Radiation") as OmniLight3D
		if is_instance_valid(light): _core_lights[String(packet.get("step_id", ""))] = light
	elif binding.renderer == "lens":
		_state.lens_bound = bound
	else:
		_state.byproducts_bound = bound


func _sample_pressure(key: String, binding: Dictionary, packet: Dictionary) -> void:
	if not packet.active or packet.pressure_ratio <= 0.0:
		if is_instance_valid(_nodes.get(key)): _nodes[key].hide()
		return
	var dust := _node(key, "dust_ring", binding)
	if not is_instance_valid(dust): return
	dust.show()
	dust.global_position = packet.contact_point
	if dust.has_method("realized"):
		dust.realized(binding.get("radius_m", 1.25), clampf(packet.pressure_ratio, 0.0, 1.0))


func _sample_light(key: String, binding: Dictionary, packet: Dictionary) -> void:
	var source: String = packet.get("step_id", "")
	var light: OmniLight3D = _core_lights.get(source)
	if not is_instance_valid(light): light = _nodes.get(key) as OmniLight3D
	# WorldLaw has already applied the C1 radiation rise and redshift quench.
	var limit := maxf(.001, binding.get("max_energy", 9.0))
	var energy := limit * (1.0 - exp(-packet.radiative_power_W * float(binding.get("energy_per_W", .001)) / limit))
	var warmth := smoothstep(880.0, 4600.0, packet.temperature_K)
	var blackbody := Color("#a93415").lerp(Color("#ffdba6"), warmth * .45 + packet.melt_nucleation * .55)
	var color := blackbody.lerp(Color("#b9ddff"), packet.degenerate_crush).lerp(Color("#58201c"), packet.redshift_quench)
	if not is_instance_valid(light) and energy > 0.0:
		light = OmniLight3D.new()
		light.name = "ReadoutRadiation"
		stage.shapes.add_child(light)
		_nodes[key] = light
		_anchors[key] = binding.get("anchor", "locus")
	if is_instance_valid(light):
		light.global_position = stage.anchor_point(binding.get("anchor", "locus"))
		light.omni_range = binding.get("range_m", 7.0)
		light.light_color = color
		light.light_energy = energy
		light.visible = energy > 0.0
	_state.radiative_light_energy = energy
	_state.radiative_light_color = color
	var audio: Node = _audio_sources.get(source)
	if not is_instance_valid(audio):
		audio = ChannelAudio.new()
		stage.add_child(audio)
		_audio_sources[source] = audio
	audio.apply_quench(packet.redshift_quench)
	_state.audio_cutoff_hz = ChannelAudio.cutoff_hz()
	_state.audio_duck_db = ChannelAudio.MAX_DUCK_DB * packet.redshift_quench


func _sample_comminution(key: String, binding: Dictionary, packet: Dictionary) -> void:
	_state.comminution_samples += 1
	_state.active_shards = packet.active_shards
	_state.total_in_flight_mg = packet.total_in_flight_mg
	var stream := _node(key, "comminution", binding)
	if is_instance_valid(stream):
		stream.global_position = packet.center
		var view := packet.duplicate()
		view.tint = binding.tint
		_state.comminution_bound = _deliver(stream, &"comminution_stream", view)
		if _state.comminution_bound: return
	var intensity: float = smoothstep(0.0, 4_000_000.0, float(packet.total_in_flight_mg)) * (1.0 - packet.redshift_quench)
	var dust: Node3D = _nodes.get(key + "/dust")
	if intensity > 0.0 and not is_instance_valid(dust):
		var fallback := {"properties":{"follow_front":true, "density":.28}}
		dust = _node(key + "/dust", "dust_ring", fallback)
	if is_instance_valid(dust):
		dust.visible = intensity > 0.0
		dust.global_position = packet.center
		if dust.has_method("realized"): dust.realized(maxf(.2, packet.core_radius_m * 2.0), intensity)
		_state.comminution_fallback = true


func _sample_cavity(key: String, binding: Dictionary, packet: Dictionary) -> void:
	var event: String = key + "/" + packet.world_id
	if _events.has(event): return
	_events[event] = true
	_state.cavity_events += 1
	var locus: Vector3 = packet.get("cavity_locus", packet.position)
	var axis: Vector3 = packet.get("stress_axis", Vector3.UP)
	var descriptor := binding.duplicate(true)
	var identity := [packet.get("step_id",""), packet.world_id]
	if _delivered_tears.has(identity):
		var properties: Dictionary = descriptor.get("properties", {}).duplicate()
		properties["emit_tear_debris"] = false
		descriptor["properties"] = properties
	_state.cavity_bound = _event_atom("irregular_cavity", descriptor, &"structural_detach", packet, locus, axis)


func _sample_shards(key: String, binding: Dictionary, packet: Dictionary) -> void:
	for event in packet.spall_events:
		if not event is Dictionary: continue
		var identity := str(event.get("event_id", event.get("id", event.get("shard_ids", event))))
		var event_key := key + "/" + identity
		if _events.has(event_key): continue
		_events[event_key] = true
		_state.spall_events += 1
		var view: Dictionary = event.duplicate()
		view.temperature_K = packet.temperature_K
		view.redshift_quench = packet.redshift_quench
		var position: Vector3 = event.get("position", event.get("center", packet.center))
		if _event_atom("clipped_shards", binding, &"comminution_stream", view, position):
			_state.clipped_shards_bound = true
		else:
			stage._spawn_atom({"kind":"rock_chips", "life_s":1.7}, stage._residuals(), position)


func _sample_tear(key: String, binding: Dictionary, kind: StringName, packet: Dictionary) -> void:
	if kind == &"support_pressure" and not packet.punctured:
		_events.erase(key)
		return
	var event := key + String(packet.get("world_id", ""))
	if _events.has(event): return
	_events[event] = true
	_state.detach_events += 1
	if _event_atom("structural_tear_puncture", binding, kind, packet,
			packet.get("position", packet.get("contact_point", stage.center)), packet.get("normal", Vector3.UP)):
		_state.tear_atom_triggered = true
		if kind == &"structural_detach": _delivered_tears[[packet.get("step_id",""), packet.world_id]] = true


func _sample_release(key: String, binding: Dictionary, packet: Dictionary) -> void:
	if _events.has(key) or packet.kinetic_J + packet.thermal_J + packet.curvature_J <= 0.0: return
	_events[key] = true
	_state.release_events += 1
	_state.last_release = packet
	_state.release_atom_triggered = _event_atom("energy_release_shock", binding, &"stored_release", packet, packet.get("position", stage.center))


func _event_atom(atom: String, binding: Dictionary, kind: StringName, packet: Dictionary, at: Vector3, normal := Vector3.UP) -> bool:
	var descriptor := binding.duplicate()
	descriptor.kind = atom
	if not descriptor.has("life_s"): descriptor.life_s = 2.35
	var body: Node = stage._spawn_atom(descriptor, stage._residuals(), at, normal)
	if not is_instance_valid(body): return false
	var view := packet.duplicate()
	view.tint = binding.tint
	if kind == &"stored_release": view.ground_y = stage.aim_ground.y
	if kind == &"support_pressure":
		var id: String = binding.get("carrier_id", packet.get("step_id", "main"))
		var carrier: Node3D = stage.carrier_nodes.get(id)
		if is_instance_valid(carrier) and body.has_method("bind_receiver"):
			var surface := carrier.get("cloth") as MeshInstance3D
			if is_instance_valid(surface): body.call("bind_receiver", surface)
		view.hole_radius_m = packet.get("hole_radius_m", binding.get("hole_radius_m", .15))
	return _deliver(body, kind, view)


func _node(key: String, atom: String, binding: Dictionary) -> Node3D:
	if not _nodes.has(key):
		var descriptor := binding.duplicate()
		descriptor.kind = atom
		_nodes[key] = stage._spawn_atom(descriptor, stage.shapes, stage.center) as Node3D
	return _nodes[key]


func _deliver(node: Node, kind: StringName, packet: Dictionary) -> bool:
	packet.make_read_only()
	if kind == &"compression_phase": node.set_meta("spell_compression_readout", packet)
	if node.has_method("apply_readout"):
		node.call("apply_readout", kind, packet)
		return true
	if kind == &"comminution_stream" and node.has_method("set_comminution_state"):
		node.call("set_comminution_state", packet)
		return true
	if kind == &"comminution_stream" and node.has_method("update_stream"):
		var shards: Array = []
		if packet.has("shard_positions"): shards.assign(packet.shard_positions)
		var ablation: Array = []
		if packet.has("ablation_packets"): ablation.assign(packet.ablation_packets)
		node.call("update_stream", packet.get("center", stage.center), float(packet.get("core_radius_m", 0.12)),
			shards, ablation, float(packet.get("temperature_K", 293.15)), float(packet.get("redshift_quench", 0.0)))
		return true
	if kind == &"comminution_stream" and node.has_method("apply_spall"):
		node.call("apply_spall", packet)
		return true
	if kind == &"comminution_stream" and node.has_method("configure"):
		var ids: Array = packet.get("shard_ids", []) if packet.get("shard_ids") is Array else []
		var count := maxi(2, ids.size())
		var seed_val := int(packet.get("irregular_seed", absi(hash(str(ids if not ids.is_empty() else packet)))))
		var span_m := clampf(pow(maxf(0.1, float(packet.get("mass_mg", 2_000_000)) / 2_400_000.0), 1.0 / 3.0) * 0.45, 0.14, 0.65)
		var axis: Vector3 = packet.get("stress_axis", Vector3.UP) if packet.get("stress_axis") is Vector3 else Vector3.UP
		var medium := String(packet.get("medium_profile", "stone"))
		var group := "timber" if medium in ["wood", "timber"] else ("ice" if medium in ["ice", "water"] else "stone")
		node.call("configure", seed_val, count, span_m, axis, group, true)
		return true
	if kind == &"compression_phase" and node.has_method("set_interphase_state"):
		node.call("set_interphase_state", packet)
		return true
	if kind == &"compression_phase" and node.has_method("update_state"):
		var stamp_key := str(node.get_instance_id())
		var now_us := Time.get_ticks_usec()
		var dt := 1.0 / 60.0
		if _byproduct_stamps.has(stamp_key):
			dt = clampf(float(now_us - _byproduct_stamps[stamp_key]) / 1_000_000.0, 1.0 / 120.0, 0.25)
		_byproduct_stamps[stamp_key] = now_us
		node.call("update_state", packet, dt)
		return true
	if kind == &"compression_phase" and node.has_method("set_compression_state"):
		node.call("set_compression_state", packet)
		var count: int = packet.swirl_bodies.size() if not packet.swirl_bodies.is_empty() else packet.captured_count
		if node.has_method("add_orbit_shards") and node.get_meta("spell_swirl_count", -1) != count:
			node.set_meta("spell_swirl_count", count)
			node.call("add_orbit_shards", count, packet.temperature_K)
		return true
	if kind == &"realized_extent" and packet.has("delta_g_m_s2") and node.has_method("set_wave_state"):
		node.call("set_wave_state", packet.radius_m, packet.lens_extent_m, packet.delta_g_m_s2)
		return true
	if kind in [&"compression_phase", &"realized_extent", &"anchor_pose"] and node.has_method("set_field_state"):
		node.call("set_field_state", packet.get("field_GM", 0.0), packet.get("horizon_radius_m", 0.0),
			packet.get("horizon_ratio", 0.0), packet.lens_extent_m, packet.tint)
		return true
	if kind == &"structural_detach" and node.has_method("trigger_tear"):
		var size: Vector3 = packet.size_m if packet.size_m is Vector3 else Vector3.ONE * float(packet.size_m)
		var max_args := 3
		for method in node.get_method_list():
			if method.name == &"trigger_tear":
				max_args = method.args.size()
				break
		if max_args >= 5:
			node.call("trigger_tear", packet.get("cavity_locus", packet.position), size, packet.tier,
				packet.get("stress_axis", Vector3.UP), maxi(1, int(packet.get("irregular_seed", 1))))
		else:
			node.call("trigger_tear", packet.position, size, packet.tier)
		return true
	if kind == &"structural_detach" and node.has_method("apply_detachment"):
		node.call("apply_detachment", packet)
		return true
	if kind == &"support_pressure" and node.has_method("trigger_puncture") and is_instance_valid(node.get("receiver")):
		node.call("trigger_puncture", packet.contact_point, packet.normal, packet.hole_radius_m, packet.tint)
		return true
	if kind == &"stored_release" and node.has_method("trigger_release"):
		var mode: String = {"kinetic":"cold_impact", "thermal":"molten_burst", "curvature":"horizon_collapse"}.get(packet.mode, packet.mode)
		if mode not in ["cold_impact", "molten_burst", "horizon_collapse"]: return false
		var release := packet.duplicate()
		release.mode = mode
		release.make_read_only()
		node.call("trigger_release", release)
		return true
	return false


func finish() -> void:
	for node in _nodes.values():
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	_nodes.clear()
	_core_lights.clear()
	_anchors.clear()
	_byproduct_stamps.clear()
	for audio in _audio_sources.values():
		if is_instance_valid(audio): audio.retire()
	_audio_sources.clear()
	_state.radiative_light_energy = 0.0
