extends Node3D
## Courtyard bindings for ledger-backed v0.4 providers and their readouts.
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")
const Zone = preload("res://world_law/proxies/gravity_zone_proxy.gd")
const Screen = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Finish = preload("courtyard_surface_finish.gd")
const PIECE_PATH := "res://world_law/proxies/detachable_piece_proxy.gd"
const CASCADE_PATH := "res://world_law/capabilities/comminution_cascade.gd"
const MANA_MICRO := 64_000_000_000
const G := PhysicsScalesV04.G0_M_S2
const SCREEN_POINT := Vector3(-2.47, 1.12, -3.05)
const STOCK_POINT := Vector3(-4.15, .34, 5.75)

var court
var law
var mana
var structures: Dictionary
var screen: Screen
var screen_enabled := false
var stock: RigidBody3D
var _mantle: Array[RigidBody3D]
var well: Well
var zone: Zone
var last_product: RigidBody3D
var last_release: Dictionary
var live := false
var channel_spec
var _started := false
var _age := 0.0
var _thermal_records: Array
var _zone_size := Vector3.ZERO
var _zone_center := Vector3.ZERO
var _well_radius := 0.0
var _field_G := 0.0
var _channel_id := ""
var _last_phase := -1
var _pushed := false
var _wind_hits: Dictionary
var _cascade: Object
var _stream_context: Dictionary
var _pending_spalls: Array[Dictionary]
var _last_stream_frame := -1
var _headless := DisplayServer.get_name() == "headless"
var _stone_templates: Array[Mesh]
var _paving: Mesh
var _timber: Mesh
var dressed_shards := 0
var dressed_rims := 0


func bind(scene, encounter) -> void:
	court = scene
	law = encounter
	process_physics_priority = -90
	set_physics_process(false)
	set_process(false)
	for body: RigidBody3D in court.rocks:
		for part in body.get_children():
			if part is MeshInstance3D and part.mesh and part.mesh not in _stone_templates:
				_stone_templates.append(part.mesh)
	_paving = Finish.template(Finish.PAVING)
	_timber = Finish.template(Finish.TIMBER)
	get_tree().node_added.connect(_on_material_node)
	mana = court.world.ledger.open_account("courtyard/caster/mana", "mana", MANA_MICRO)
	_install_piece("west_fence_south", "timber_light", Vector3(-6.35,.58,1.76), Vector3(.21,1.16,.67), 3_500_000, "wood")
	_install_piece("west_fence_north", "timber_light", Vector3(-6.35,.53,1.06), Vector3(.21,1.06,.69), 3_200_000, "wood")
	_install_piece("west_tile_a", "mortared_stone", Vector3(-6.37,.035,-4.4), Vector3(.65,.07,.61), 12_000_000, "rock")
	_install_piece("west_tile_b", "mortared_stone", Vector3(-6.40,.035,-5.14), Vector3(.58,.07,.62), 11_000_000, "rock")
	screen = Screen.new()
	screen.position = SCREEN_POINT
	add_child(screen)
	var record = court.world.ledger.create_world("courtyard_puncture_screen", "courtyard", screen)
	var dimensions := Vector3(.77,.085,1.05)
	if screen.configure(court.world.ledger, record.world_id, dimensions, 2200., 48_000., law.receipts):
		record.engine_binding = screen.surface
		Finish.mounted(_paving, Finish.FLAGSTONE, dimensions, Vector3.DOWN * dimensions.y * .5, screen.surface)
		set_screen_enabled(false)
	stock = _put_load("courtyard_ballast", STOCK_POINT, Vector3(.66,.62,.61),450.,"ballast")
	_mantle.append(_put_load("west_rubble_feed_a",Vector3(-5.02,.16,-3.15),Vector3(.32,.31,.34),24.,"rock"))
	_mantle.append(_put_load("west_rubble_feed_b",Vector3(-3.59,.17,-3.58),Vector3(.31,.29,.36),23.,"rock"))


func _install_piece(id: String, tier: String, at: Vector3, size: Vector3, mg: int, medium: String) -> void:
	if not ResourceLoader.exists(PIECE_PATH, "Script"):
		return
	var script := load(PIECE_PATH) as Script
	if not script or not script.can_instantiate():
		return
	var piece = script.new()
	if not piece.has_method("configure") or not piece.has_method("apply_structural_load") \
			or not piece.call("configure", court.world.ledger, law.receipts, id, tier, size, mg, medium):
		piece.free()
		return
	piece.position = at
	for view in piece.static_body.find_children("*", "MeshInstance3D", true, false):
		if medium == "wood":
			view.mesh = Finish.fence(_timber, size)
			Finish.apply(view, Finish.WALNUT)
		else:
			view.mesh = _paving
			view.transform = Finish.fit(_paving,size,Vector3.ZERO)
			Finish.apply(view, Finish.FLAGSTONE)
	add_child(piece)
	structures[id] = piece
	Thermal.configure(piece.record, 288., mg / 1.e6 * (1600. if medium == "wood" else 760.))
	_thermal_records.append(piece.record)


func _put_load(id: String, point: Vector3, size: Vector3, kg: float, medium: String) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = point
	body.mass = kg
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.
	body.continuous_cd = true
	body.set_meta("world_id", id)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	var template_index := 0 if medium == "ballast" else _mantle.size() + 1
	Finish.mounted(_stone_templates[template_index % _stone_templates.size()], Finish.STONE, size, Vector3.ZERO, body)
	var record = court.world.ledger.create_world(id, "courtyard", body)
	record.geometry.comminution_span_m = size[size.max_axis_index()]
	record.components.medium_profile = "compression_feed" if medium == "rock" else medium
	court.world.ledger.issue_lot(id, id + "/lot", medium, roundi(kg * 1.e6))
	return body


func open(spec) -> void:
	channel_spec = spec
	_age = 0.0
	_started = false
	_last_phase = -1
	_pushed = false
	live = true


func advance(dt: float) -> void:
	_sync_screen()
	if not live:
		return
	_age += dt
	if not _started and _age + .000001 >= channel_spec.min_commit_s:
		_started = true
		if mana.available_micro <= 0:
			court.end_channel("depleted")
			return
		for capability in channel_spec.capability_steps():
			match capability.kind:
				"compression_field": _attach_well(capability.params)
				"gravity_counteract": _attach_zone(capability.params)
		if not is_instance_valid(well) and not is_instance_valid(zone):
			court.end_channel("unavailable")
			return
	if is_instance_valid(well):
		_sample_well()
		if not well.active:
			court.end_channel("depleted")
	elif is_instance_valid(zone):
		law.audit.mana_spent_micro = zone.spent_micro
		if not zone.active:
			court.end_channel("depleted")


func set_screen_enabled(enabled: bool) -> bool:
	if not is_instance_valid(screen) or not is_instance_valid(screen.surface) or screen.collapsed:
		return false
	screen_enabled = enabled
	screen.surface.collision_layer = 1 if enabled else 0
	screen.surface.collision_mask = 1 if enabled else 0
	screen.surface.visible = enabled
	screen.set_physics_process(enabled)
	return true


func _sync_screen() -> void:
	if screen_enabled and is_instance_valid(screen) and screen.collapsed:
		screen_enabled = false
		screen.surface.hide()
		screen.set_physics_process(false)


func _attach_well(params: Dictionary) -> void:
	_channel_id = "courtyard/%d/compression" % law.serial
	_well_radius = params.radius_m
	_field_G = params.field_G
	var center: Vector3 = court.stage.aim_ground + Vector3.UP * .36
	var provider := Well.new()
	add_child(provider)
	var targets: Array = structures.values() if params.get("detach_capable", false) else []
	if mana.available_micro <= 0 or not provider.attach(court.world, _channel_id, center, _field_G, _well_radius,
			params.swirl_ratio, mana, law.receipts, targets, _thermal_records):
		provider.queue_free()
		return
	well = provider
	for material in _mantle:
		if is_instance_valid(material):
			material.add_to_group("world_body")
	law.audit.phase_order = []
	law.audit.compression_readouts = 0
	law.audit.radiative_peak_W = 0.
	law.audit.compression_center = [center.x,center.y,center.z]
	_push(&"anchor_pose", {"caster":court.stage.ground_origin, "aim_ground":court.stage.aim_ground,
		"locus":center, "heading":court.heading})
	# Optional upstream cascade ports have their own mass/work accounting.
	_cascade = null
	if ResourceLoader.exists(CASCADE_PATH, "Script") and "cascade" in well:
		var port: Variant = well.get("cascade")
		if port is Object and port.has_method("readout"):
			_cascade = port
			_cascade.connect(&"spall_committed", _collect_spall)
			_last_stream_frame = -1
			set_process(true)
	var bindings: Array[Dictionary] = court.stage.track.readout_bindings
	for i in range(bindings.size() - 1, -1, -1):
		var binding := bindings[i]
		if binding.renderer == "clipped_shards" and is_instance_valid(_cascade):
			# The courtyard can see the actual clipped rigid bodies from this
			# provider. Leave the gravel stream active and draw each shard once.
			bindings.remove_at(i)
		elif binding.renderer == "radiation":
			# Meter the lighting for the chapel's matte pigments. The readout's
			# watts, temperature and energy balance are still the native values.
			binding.max_energy = minf(binding.get("max_energy",9.0),3.4)
			binding.energy_per_W = minf(binding.get("energy_per_W",.001),.00060)


func _sample_well() -> void:
	# The provider returns a detached readout.
	var state := well.state
	if state.is_empty():
		return
	var trapped := 0
	var swirl: Array[Vector3] = []
	for row in law._within(well.global_position, _well_radius, 16, false, true):
		swirl.append(row.body.global_position)
	var balances: Dictionary = well.reactor.core.content.lot
	trapped = balances.size()
	state.merge({"field_GM":_field_G, "captured_count":trapped, "swirl_bodies":swirl, "step_id":_channel_id}, true)
	_push(&"compression_phase", state)
	law.audit.compression_readouts += 1
	law.audit.mana_spent_micro = well.mana_spent_micro
	law.audit.compression_mass_mg = well.ingested_mass_mg
	law.audit.radiative_peak_W = maxf(law.audit.radiative_peak_W, state.radiative_power_W)
	if _last_phase != state.phase_index:
		_last_phase = state.phase_index
		law.audit.phase_order.append(String(state.phase))
	if is_instance_valid(_cascade):
		var totals: Dictionary = _cascade.step_totals()
		law.audit.peak_shards = maxi(law.audit.get("peak_shards",0), totals.active_shards)
		law.audit.peak_in_flight_mg = maxi(law.audit.get("peak_in_flight_mg",0), totals.total_in_flight_mg)
		_stream_context = {"step_id":_channel_id, "shard_positions":swirl, "center":well.global_position,
			"core_radius_m":state.radius_m, "temperature_K":state.temperature_K,
			"redshift_quench":state.get("redshift_quench",0.)}


func _collect_spall(event: Dictionary) -> void:
	_pending_spalls.append(event)


func _process(_delta: float) -> void:
	_flush_stream(false)


func _flush_stream(ending: bool) -> void:
	if not is_instance_valid(_cascade) or _stream_context.is_empty():
		return
	# A drawable can have several physics steps or multiple idle callbacks
	# when drawing is suspended. Keep events in commit order across both.
	var frame := Engine.get_process_frames() if _headless else Engine.get_frames_drawn()
	var stream: Dictionary
	if frame != _last_stream_frame:
		stream = _cascade.readout()
		_last_stream_frame = frame
	elif ending and not _pending_spalls.is_empty():
		# Input can end a hold after this frame's presentation callback. Carry
		# its last positions with the final events until the release takes over.
		var previous: Dictionary = court.stage.readout_bus.latest(&"comminution_stream")
		stream = _cascade.step_totals()
		stream.ablation_packets = previous.get("ablation_packets", [])
		stream.shard_positions = []
	else:
		return
	if not stream.shard_positions.is_empty():
		_stream_context.erase("shard_positions")
	stream.merge(_stream_context, true)
	stream.spall_events = _pending_spalls
	_pending_spalls = []
	_stream_context = {}
	_push(&"comminution_stream", stream)


func _attach_zone(params: Dictionary) -> void:
	_channel_id = "courtyard/%d/gravity" % law.serial
	var down: bool = params.delta_g_vec.y < 0.
	var volume: float = params.volume_m3
	if down:
		_zone_size = Vector3(1.52, 1.75, volume / (1.52 * 1.75))
		_zone_center = court.stage.aim_ground + Vector3.UP * .84
	else:
		_zone_size = Vector3(2.50, .90, volume / (2.50 * .90))
		_zone_center = court.stage.aim_ground + Vector3.UP * .45
	var provider := Zone.new()
	add_child(provider)
	if mana.available_micro <= 0 or not provider.attach(court.world.ledger, _channel_id, _zone_center,
			_zone_size, params.delta_g_vec, mana, law.receipts):
		provider.queue_free()
		return
	zone = provider
	set_physics_process(down)
	law.audit.zone_volume_m3 = zone.volume_m3
	law.audit.delta_g_m_s2 = zone.delta_g_vec.y
	law.audit.zone_mana_rate_micro_s = zone.mana_rate_micro_s
	_push(&"realized_extent", {"radius_m":maxf(_zone_size.x,_zone_size.z) * .5,
		"delta_g_m_s2":zone.delta_g_vec.y, "step_id":_channel_id})


func _physics_process(_dt: float) -> void:
	if not is_instance_valid(zone) or not zone.active or zone.delta_g_vec.y >= 0.:
		return
	var knight: CharacterBody3D = court.knight
	if knight.is_on_floor() and _covers(knight.global_position + Vector3.UP * .4):
		# CharacterBody3D has no dynamic floor friction. Scale its consumed drive
		# by the normal acceleration ratio before its native movement step.
		var ratio := G / (G + absf(zone.delta_g_vec.y))
		knight._drive *= ratio
		law.audit.heavy_g_drive_steps = int(law.audit.get("heavy_g_drive_steps",0)) + 1
		_push(&"support_pressure", {"active":true,"punctured":false,"load_ratio":1./ratio,
			"pressure_ratio":1./ratio,"contact_point":knight.global_position,"normal":Vector3.UP,"step_id":_channel_id})


func _covers(point: Vector3) -> bool:
	return AABB(_zone_center - _zone_size * .5, _zone_size).has_point(point)


func light_push(toward: Vector3) -> bool:
	if not is_instance_valid(zone) or not zone.active or zone.delta_g_vec.y <= 0. or _pushed \
			or not is_instance_valid(stock) or not _covers(stock.global_position) or not toward.is_finite():
		return false
	var direction := (toward - stock.global_position).slide(Vector3.UP).normalized()
	if direction.is_zero_approx():
		direction = court.heading
	# A small upward component frees the bottom contact before the horizontal drift.
	var impulse := (direction + Vector3.UP * .19).normalized() * 180.
	if not court.world.deliver(stock, impulse):
		return false
	_pushed = true
	var id := ChannelReceipt.body_id(stock)
	law.receipts.enqueue(ChannelReceipt.committed(_channel_id + "/light_push", "caster", id,
		"light_wind_impulse", "mechanical", {"position":stock.global_position},
		{"zone_id":_channel_id}, {"applied_impulse_Ns":impulse}))
	law.audit.light_push_Ns = impulse.length()
	law.audit.light_push_body = id
	return true


func end(reason: String) -> void:
	if not live:
		return
	live = false
	set_physics_process(false)
	law.audit.channel_end_reason = reason
	if is_instance_valid(well):
		_sample_well()
		_flush_stream(true)
		if is_instance_valid(_cascade):
			_cascade.disconnect(&"spall_committed", _collect_spall)
		var outcome := well.release(reason)
		last_product = outcome.get("body")
		last_release = outcome.duplicate()
		last_release.erase("body")
		law.audit.compression_release = last_release.duplicate()
		if is_instance_valid(last_product):
			_dress_product(last_product, well.state)
		if outcome.get("mass_mg",0) > 0:
			var mode: String = court.stage.track.release_modes.get(String(outcome.phase), "cold_impact") if court.stage.track else "cold_impact"
			_push(&"stored_release", {"mode":mode,"kinetic_J":0.0,"thermal_J":outcome.heat_micro_J/1.e6,
				"curvature_J":outcome.shock_micro_J/1.e6,"radius_m":well.state.radius_m,
				"position":well.global_position,"step_id":_channel_id})
		for material in _mantle:
			if is_instance_valid(material) and material.is_in_group("world_body"):
				material.remove_from_group("world_body")
		well.queue_free()
		well = null
	if is_instance_valid(zone):
		zone.release()
		law.audit.mana_spent_micro = zone.spent_micro
		zone.queue_free()
		zone = null
	_retire_optical_passes()
	set_process(false)
	_stream_context.clear()
	_pending_spalls.clear()
	_cascade = null


func _retire_optical_passes() -> void:
	for node in court.stage.shapes.find_children("*", "Node3D", true, false):
		if not node.has_method("sync_camera") or not "effect" in node:
			continue
		var pass_effect = node.get("effect") as CompositorEffect
		if pass_effect:
			pass_effect.enabled = false
		node.hide()
		node.call("sync_camera")


func _dress_product(body: RigidBody3D, state: Dictionary) -> void:
	if not body.find_children("*","MeshInstance3D",true,false).is_empty():
		return
	var radius := maxf(.04, state.radius_m)
	Finish.mounted(_stone_templates[0], Finish.STONE, Vector3.ONE * (2. * radius), Vector3.ZERO, body)


func _on_material_node(node: Node) -> void:
	# WorldLaw creates the mesh and ledger entry before admitting the body.
	# Finish it in that tree event, before a render can see its default material.
	var body := node as PhysicsBody3D
	if not body or not court or not is_instance_valid(court.world):
		return
	if not court.world.is_ancestor_of(body) and not is_ancestor_of(body):
		return
	var book = court.world.ledger
	if body is RigidBody3D:
		var record = book.world(ChannelReceipt.body_id(body))
		if not record or record.engine_binding != body:
			return
		var source: String = record.geometry.get("source_body", "")
		if source.is_empty() and not record.components.has("comminution_parent") \
				and not record.components.get("comminution_grit",false):
			return
		var finish: ShaderMaterial = Finish.STONE
		if record.components.get("medium_profile") == "wood":
			finish = Finish.WALNUT
		elif structures.has(source):
			finish = Finish.FLAGSTONE
		var collider: CollisionShape3D
		if (record.components.has("comminution_parent") or record.components.get("comminution_grit", false)) and body.get_child_count() == 2:
			collider = body.get_child(0) as CollisionShape3D
		for view in body.find_children("*", "MeshInstance3D", true, false):
			Finish.cut_surface(view,finish,collider)
			dressed_shards += 1
	elif body.name == &"FracturedHostRim" and is_ancestor_of(body):
		var host := body.get_parent()
		var record = host.get("record")
		if not record or not structures.has(record.world_id):
			return
		for view in body.find_children("*", "MeshInstance3D", true, false):
			Finish.cut_surface(view,Finish.WALNUT if record.components.medium_profile == "wood" else Finish.RIM)
			dressed_rims += 1


func wind_contact(step: Dictionary, receipt: ChannelReceipt) -> void:
	var id := receipt.receivers[0]
	var piece = structures.get(id)
	var force: float = step.get("structural_force_N",0.)
	if not is_instance_valid(piece) or force <= 0. or _wind_hits.get(id) == step.process:
		return
	_wind_hits[id] = step.process
	for method in piece.get_method_list():
		if method.name == &"apply_structural_load" and method.args.size() >= 5:
			piece.call("apply_structural_load", court.heading * force, "shear", .25, step.process,receipt.locality.position)
			return
	piece.call("apply_structural_load", court.heading * force, "shear", .25, step.process)


func observe(item: ChannelReceipt) -> void:
	match item.capability:
		"mechanical_support":
			if item.source == "courtyard_puncture_screen" and item.facts.has("pressure_Pa"):
				law.audit.screen_pressure_Pa = item.facts.pressure_Pa
				law.audit.screen_receivers = item.receivers.duplicate()
		"structural_detachment":
			var id := item.receivers[0]
			var piece = structures.get(id)
			if not is_instance_valid(piece):
				return
			var pos: Vector3 = item.locality.get("position",piece.global_position)
			var packet := {"world_id":id,"tier":piece.binding.tier,"position":pos,
				"size_m":piece.record.geometry.size_m,"weakening_factor":item.facts.get("thermal_weakening",1.),
				"step_id":id}
			for key in ["cavity_locus","stress_axis","irregular_seed","shard_ids"]:
				if item.changes.has(key):
					packet[key] = item.changes[key]
			_push(&"structural_detach", packet)
		"structural_puncture":
			law.audit.puncture_receivers = item.receivers.duplicate()
			law.audit.puncture_tick = item.commit_tick
			law.audit.puncture_pressure_Pa = item.facts.pressure_Pa
			_push(&"support_pressure", {"active":true,"punctured":true,"load_ratio":item.facts.load_ratio,
				"pressure_ratio":item.facts.max_pressure_ratio,"contact_point":item.locality.position,
				"normal":item.locality.normal,"hole_radius_m":item.facts.contact_radius_m,"step_id":item.source})


func _push(kind: StringName, packet: Dictionary) -> void:
	if court.stage.has_method("push_readout"):
		court.stage.call("push_readout", kind, packet)
