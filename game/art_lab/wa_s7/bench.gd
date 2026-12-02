extends Node3D
## Four separate graybox stations with real colliders and physical witnesses.

const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const FLOOR_COLOR := Color(0.31, 0.32, 0.35)
const WITNESS_COLOR := Color(0.82, 0.53, 0.24)

var ledger := Ledger.new()
var receipts := ChannelReceipt.TickQueue.new()
var _rooms: Dictionary[String, Node3D]
var _labels: Dictionary[String, Label3D]
var _titles: Dictionary[String, String]
var _fence: DetachablePieceProxy
var _wall: DetachablePieceProxy
var _tiles: Array[DetachablePieceProxy] = []
var _pillar: DetachablePieceProxy
var _ladder: Array[DetachablePieceProxy] = []
var _setup_ok := true
var _ran := false


func _ready() -> void:
	var wind := _room("S7-1", "Wind shear", Vector3(-2.75, 0, -2.05))
	_floor(wind, Vector3(0, -0.1, 0), Vector3(5.0, 0.2, 3.6))
	_fence = _piece(wind, "wood_fence", "timber_light", Vector3(0, 0.7, -0.75),
		Vector3(0.16, 1.4, 1.25), 4_000_000, "wood")
	_wall = _piece(wind, "stone_wall", "mortared_stone", Vector3(0, 0.55, 0.85),
		Vector3(0.36, 1.1, 1.25), 60_000_000)

	var ground := _room("S7-2", "Paving pull", Vector3(2.65, 0, -2.05))
	_floor(ground, Vector3(-1.46, -0.1, 0.45), Vector3(2.0, 0.2, 1.8))
	_floor(ground, Vector3(0.45, -1.3, 0.45), Vector3(1.8, 0.2, 1.8))
	for i in 4:
		var pos := Vector3((i % 2) * 0.9, -0.09, floori(i / 2.0) * 0.9)
		_tiles.append(_piece(ground, "paver_%d" % (i + 1), "mortared_stone", pos,
			Vector3(0.88, 0.18, 0.88), 2_500_000))

	var quench := _room("S7-3", "Thermal shock", Vector3(-2.75, 0, 2.1))
	_floor(quench, Vector3(0, -0.1, 0), Vector3(5.0, 0.2, 3.6))
	_pillar = _piece(quench, "quench_pillar", "monolith_armor", Vector3(0, 1.15, 0),
		Vector3(0.8, 2.15, 0.8), 20_000_000)
	if _pillar.binding:
		_pillar.binding.base_shear_N = 9200.0

	var tide := _room("S7-4", "Tensile ladder", Vector3(2.65, 0, 2.1))
	_floor(tide, Vector3(0, -0.1, 0), Vector3(5.0, 0.2, 3.6))
	var tiers := ["loose", "timber_light", "mortared_stone", "monolith_armor"]
	var sizes := [Vector3(0.54, 0.35, 0.5), Vector3(0.56, 1.1, 0.5),
		Vector3(0.76, 0.22, 0.72), Vector3(0.72, 1.67, 0.64)]
	for i in tiers.size():
		var size: Vector3 = sizes[i]
		_ladder.append(_piece(tide, "ladder_" + tiers[i], tiers[i],
			Vector3(-1.55 + i * 1.03, size.y * 0.5, 0), size, 5_000_000 + i * 1_000_000,
			"wood" if i == 1 else "rock"))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()
	elif event.physical_keycode == KEY_SPACE and not _ran:
		run_scenarios(52)


func _room(id: String, title: String, pos: Vector3) -> Node3D:
	var room := Node3D.new()
	room.name = id
	room.position = pos
	add_child(room)
	var label := Label3D.new()
	label.position = Vector3(0, 0.18, 1.65)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 38
	label.pixel_size = 0.004
	room.add_child(label)
	_rooms[id] = room
	_labels[id] = label
	_titles[id] = "%s  %s" % [id, title]
	_status(id, "Ready")
	return room


func _status(id: String, detail: String) -> void:
	_labels[id].text = _titles[id] + "\n" + detail


func _piece(room: Node3D, id: String, tier: String, pos: Vector3, size: Vector3,
		mg: int, medium := "rock") -> DetachablePieceProxy:
	var piece := DetachablePieceProxy.new()
	piece.name = id
	piece.position = pos
	if not piece.configure(ledger, receipts, id, tier, size, mg, medium):
		_setup_ok = false
		push_error("Could not configure S7 fixture " + id)
	room.add_child(piece)
	return piece


func _shaped_body(room: Node3D, body: PhysicsBody3D, pos: Vector3, shape: Shape3D,
		mesh: Mesh, color: Color) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	visual.material_override = material
	body.add_child(visual)
	body.position = pos
	room.add_child(body)


func _floor(room: Node3D, pos: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var mesh := BoxMesh.new()
	mesh.size = size
	_shaped_body(room, StaticBody3D.new(), pos, shape, mesh, FLOOR_COLOR)


func _witness(room: Node3D, pos: Vector3, speed: float, gravity: float) -> RigidBody3D:
	var shape := SphereShape3D.new()
	shape.radius = 0.1
	var mesh := SphereMesh.new()
	mesh.radius = shape.radius
	mesh.height = 2.0 * shape.radius
	var ball := RigidBody3D.new()
	ball.gravity_scale = gravity
	ball.continuous_cd = true
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_shaped_body(room, ball, pos, shape, mesh, WITNESS_COLOR)
	ball.linear_velocity.x = speed
	return ball


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _mass_error_mg() -> int:
	var error_mg := 0
	for balance: Dictionary in ledger.lot_balances().values():
		error_mg += absi(balance.issued_mg - balance.balance_mg)
	return error_mg


func _has_custody(piece: DetachablePieceProxy) -> bool:
	var id := piece.record.world_id
	var lot := id + "/lot"
	var issued_mg: int = ledger.lot_origin(lot).issued_mg
	if not piece.record.content.lot.is_empty() or piece.shard_bodies.size() != piece.binding.fracture_shard_count(piece.record.components.medium_profile):
		return false
	var received := 0
	for i in piece.shard_bodies.size():
		var shard := piece.shard_bodies[i]
		var holder := ledger.world("dynamic_piece_%s_shard_%d" % [id, i])
		if not holder or holder.engine_binding != shard or not shard.is_inside_tree():
			return false
		var share: int = holder.content.lot.get(lot, 0)
		if share <= 0 or not is_equal_approx(shard.mass, float(share) / 1.0e6):
			return false
		received += share
	return received == issued_mg


func _has_gap(piece: DetachablePieceProxy) -> bool:
	return (piece.static_body.collision_layer == 0 and piece.static_body.collision_mask == 0
		and piece.static_body.get_child(0).disabled and not piece.static_body.get_child(1).is_visible_in_tree()
		and is_instance_valid(piece.cavity_body) and piece.cavity_body.get_child(0).shape is ConcavePolygonShape3D
		and piece.cavity_body.get_child(1).mesh is ArrayMesh)


func _rim_blocks_ray(piece: DetachablePieceProxy) -> bool:
	if not _has_gap(piece):
		return false
	var rim := piece.cavity_body
	var mesh: ArrayMesh = rim.get_child(1).mesh
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var point := rim.to_global((vertices[0] + vertices[1] + vertices[2]) / 3.0)
	var normal := rim.global_basis.y.normalized() * 0.006
	var ray := PhysicsRayQueryParameters3D.create(point + normal, point - normal, rim.collision_layer)
	var excluded: Array[RID] = []
	for shard in piece.shard_bodies:
		excluded.append(shard.get_rid())
	ray.exclude = excluded
	return rim.get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == rim


func _centroid(piece: DetachablePieceProxy, velocity := false) -> Vector3:
	var sum := Vector3.ZERO
	var mass := 0.0
	for shard in piece.shard_bodies:
		sum += (shard.linear_velocity if velocity else shard.global_position) * shard.mass
		mass += shard.mass
	return sum / mass if mass > 0.0 else Vector3.ZERO


func run_scenarios(pause_ticks := 0) -> Dictionary:
	if _ran or not _setup_ok:
		return {}
	_ran = true
	await _ticks(3)
	var result := {}
	result["S7-1"] = await _run_wind(pause_ticks)
	result["S7-2"] = await _run_paving(pause_ticks)
	result["S7-3"] = await _run_quench(pause_ticks)
	result["S7-4"] = await _run_ladder(pause_ticks)
	result["C1/C2"] = _fracture_audit()
	return result


func _run_wind(pause: int) -> Dictionary:
	var room := _rooms["S7-1"]
	_status("S7-1", "400 N · both attached")
	var origin := Vector3(-1.2, 0.65, -0.75)
	var wall_position := _wall.static_body.global_position
	var wood := _fence.apply_structural_load(Vector3.RIGHT * 400.0, "shear")
	var stone := _wall.apply_structural_load(Vector3.RIGHT * 400.0, "shear")
	var before := _witness(room, origin, 5.0, 0.0)
	await _ticks(23 + pause)
	var blocked_x := before.position.x
	before.free()
	_status("S7-1", "950 N · fence split")
	var contact := _fence.static_body.to_global(Vector3(-0.08, 0.14, 0.18))
	var strong := _fence.apply_structural_load(Vector3.RIGHT * 950.0, "shear", 0.25, "wind", contact, 701)
	var control := _wall.apply_structural_load(Vector3.RIGHT * 950.0, "shear", 0.25, "wind")
	await _ticks(76)
	var after := _witness(room, origin, 5.0, 0.0)
	await _ticks(23)
	var fence_position := room.to_local(_centroid(_fence))
	var events := receipts.drain()
	var snapshot: Dictionary = events[0].changes if events.size() == 1 else {}
	var outline: PackedVector3Array = snapshot.get("cavity_outline_local", PackedVector3Array())
	return {
		"checks": {"weak_holds_both": not wood.detached and not stone.detached and wood.threshold == 620.0 and stone.threshold == 2800.0,
			"strong_releases_only_wood": strong.detached and not control.detached and _wall.static_body.global_position == wall_position,
			"physical_fall_and_gap": _has_gap(_fence) and fence_position.x > 0.25 and fence_position.y < 0.4,
			"projectile_crosses_new_gap": blocked_x < -0.1 and after.position.x > 0.5,
			"one_receipt_and_exact_mass": events.size() == 1 and events[0].source == "wind" and _has_custody(_fence),
			"c1c2_snapshot": snapshot.has_all(["cavity_locus", "stress_axis", "irregular_seed", "tier", "size_m", "shard_ids", "weakening_factor"])
				and outline.size() == 16 and snapshot.stress_axis == Vector3.RIGHT and snapshot.irregular_seed == 701
				and snapshot.shard_ids == strong.get("shard_ids", []) and events[0].locality.contact_locus == contact},
		"projectile_blocked_x_m": blocked_x, "projectile_open_x_m": after.position.x,
		"wood_threshold_N": wood.threshold, "stone_threshold_N": stone.threshold,
		"fence_final_local_x_m": fence_position.x, "fence_final_y_m": fence_position.y,
		"cavity_outline_local_m": Array(outline).map(func(point: Vector3): return [point.x, point.y, point.z]),
	}


func _run_paving(pause: int) -> Dictionary:
	var room := _rooms["S7-2"]
	var loose := room.find_children("*", "RigidBody3D", false, false).size()
	var weak_count := 0
	for tile in _tiles:
		weak_count += int(tile.apply_structural_load(Vector3.UP * 1500.0, "tensile").detached)
	_status("S7-2", "1,500 N · four tiles hold")
	var origin := Vector3(-0.8, 0.105, 0)
	var before := _witness(room, origin, 1.4, 1.0)
	await _ticks(34)
	var supported := before.position.x > -0.3 and before.position.y > 0.075
	var supported_y := before.position.y
	before.free()
	await _ticks(pause)
	_status("S7-2", "4,200 N · paving lifts")
	var strong_count := 0
	for i in _tiles.size():
		var pull := Vector3(0, 1, -0.45 if i < 2 else 0.45).normalized() * 4200.0
		var outcome := _tiles[i].apply_structural_load(pull, "tensile", 0.25, "traction")
		strong_count += int(outcome.detached and outcome.threshold == 3400.0)
	var after := _witness(room, origin, 1.4, 1.0)
	await _ticks(16)
	var airborne := 0
	var shard_flight := []
	for tile in _tiles:
		shard_flight.append(tile.shard_bodies.map(func(shard):
			return {"height_y_m": shard.global_position.y, "velocity_y_m_s": shard.linear_velocity.y}))
		if not tile.shard_bodies.is_empty() and tile.shard_bodies.all(func(shard):
			return shard.global_position.y > 0.35 and shard.linear_velocity.y > 0.0):
			airborne += 1
	await _ticks(26)
	var mass_error := _mass_error_mg()
	var events := receipts.drain()
	return {
		"checks": {"no_loose_rocks": loose == 0, "weak_holds_all": weak_count == 0 and supported,
			"four_tiles_physically_lift": strong_count == 4 and airborne == 4,
			"roller_enters_missing_floor": after.position.x > -0.34 and after.position.y < -0.25 and _tiles.all(_has_gap),
			"zero_mg_error": mass_error == 0 and events.size() == 4 and _tiles.all(_has_custody)},
		"initial_loose_body_count": loose, "weak_release_count": weak_count, "strong_release_count": strong_count,
		"airborne_count": airborne, "roller_supported_y_m": supported_y, "roller_in_gap_y_m": after.position.y,
		"shard_flight_by_tile": shard_flight,
		"lot_mass_error_mg": mass_error,
	}


func _run_quench(pause: int) -> Dictionary:
	var strike := Vector3.RIGHT * 4500.0
	var cold := _pillar.apply_structural_load(strike, "shear")
	_status("S7-3", "293.15 K · 4,500 N holds")
	await _ticks(pause)
	var configured := Thermal.configure(_pillar.record, 293.15, 100.0)
	var exchange := Thermal.new(Flow.new(ledger, receipts))
	var fire := ledger.open_account("lab_fire", "thermal_J", 48_685_000_000)
	var ice := ledger.open_account("lab_ice_water", "thermal_J", 50_700_000_000)
	var id := _pillar.record.world_id
	var heated := exchange.exchange(id, "lab_fire", "heat", fire.available_micro)
	_pillar.record_thermal_state(_pillar.record.components.thermal.temperature_K)
	var hot := _pillar.apply_structural_load(strike, "shear")
	_status("S7-3", "780 K · 4,500 N still holds")
	await _ticks(pause)
	var cooled := exchange.exchange(id, "lab_ice_water", "quench", -ice.available_micro)
	_pillar.record_thermal_state(_pillar.record.components.thermal.temperature_K)
	var quenched := _pillar.apply_structural_load(strike, "shear", 0.25, "impact")
	_status("S7-3", "273 K · 4,500 N releases")
	await _ticks(6)
	var early_speed := _centroid(_pillar, true).x
	var events := receipts.drain()
	var bond := _pillar.binding
	return {
		"checks": {"ambient_holds": not cold.detached and cold.threshold == 9200.0,
			"heat_alone_holds": configured and heated == "committed" and not hot.detached,
			"quench_degrades_threshold": cooled == "committed" and bond.temp_K == 273.0 and bond.peak_temp_K == 780.0
				and bond.shock_delta_K == 507.0 and is_equal_approx(bond.weakening_factor, 0.35) and is_equal_approx(quenched.threshold, 3220.0),
			"same_strike_now_releases": quenched.detached and early_speed > 0.5
				and _has_gap(_pillar) and _has_custody(_pillar),
			"thermal_then_mechanical_receipts": events.size() == 3 and events[0].channel == "thermal"
				and events[1].channel == "thermal" and events[2].channel == "mechanical"},
		"peak_K": bond.peak_temp_K, "quenched_K": bond.temp_K, "shock_delta_K": bond.shock_delta_K,
		"weakening": bond.weakening_factor, "shear_threshold_N": quenched.threshold,
		"release_speed_x_m_s": early_speed,
	}


func _run_ladder(pause: int) -> Dictionary:
	var forces := [644.0, 1809.0, 4631.0]
	var tiers := ["loose", "timber_light", "mortared_stone"]
	var checks := {}
	var measured := []
	for i in forces.size():
		for piece in _ladder:
			piece.apply_structural_load(Vector3.UP * forces[i], "tensile", 0.25, "tide")
		var next := _ladder[i]
		_status("S7-4", "%d N · %s released" % [forces[i], tiers[i].replace("_", " ")])
		await _ticks(6)
		var released := _ladder.filter(func(piece): return piece.binding.detached)
		var states := released.map(func(piece): return piece.binding.tier)
		var events := receipts.drain()
		checks["phase_%d_strict_order" % (i + 1)] = (states == tiers.slice(0, i + 1)
			and events.size() == 1 and events[0].receivers == [next.record.world_id]
			and _has_custody(next) and next.shard_bodies.all(func(shard): return shard.linear_velocity.y > 0) and _has_gap(next))
		measured.append({"force_N": forces[i], "released_tiers": states})
		await _ticks(pause)
	checks.monolith_remains_attached = not _ladder[3].binding.detached and _ladder[3].static_body.collision_layer != 0
	return {"checks": checks, "phases": measured}


func _fracture_audit() -> Dictionary:
	var released: Array[DetachablePieceProxy] = [_fence, _pillar]
	released.append_array(_tiles)
	released.append_array(_ladder.slice(0, 3))
	var convex_count := 0
	var box_count := 0
	var shard_origins := {}
	var distinct_extents := true
	var total := 0
	for piece in released:
		var extents: Array[Vector3] = []
		var masses: Array[int] = []
		for shard in piece.shard_bodies:
			var shape: Shape3D = shard.get_child(0).shape
			var mesh: Mesh = shard.get_child(1).mesh
			var extent := mesh.get_aabb().size
			total += 1
			convex_count += int(shape is ConvexPolygonShape3D and mesh is ArrayMesh)
			box_count += int(mesh is BoxMesh)
			distinct_extents = distinct_extents and not extents.any(func(old): return old.is_equal_approx(extent))
			extents.append(extent)
			masses.append(Flow.total_mg(ledger.world(ChannelReceipt.body_id(shard)).content.lot))
		shard_origins[piece.record.world_id] = masses
	var size := Vector3(0.77, 0.32, 1.02)
	var locus := Vector3(-0.21, 0.06, 0.4)
	var mass := 5_123_457
	var baseline := Partitioner.partition(size, mass, locus, Vector3.UP, 5, 940, "ice")
	var turned := Partitioner.partition(size, mass, locus, Vector3.LEFT, 5, 940, "ice")
	var reseeded := Partitioner.partition(size, mass, locus, Vector3.UP, 5, 1253, "ice")
	var shape_signature := func(shards: Array[Dictionary]): return shards.map(func(shard): return Array(shard.vertices))
	var mass_error := _mass_error_mg()
	return {"checks": {
		"all_live_shards_are_convex_array_meshes": total > 0 and box_count == 0 and convex_count == total and distinct_extents,
		"direction_changes_geometry_at_constant_seed": baseline.size() == 5 and turned.size() == 5
			and shape_signature.call(baseline) != shape_signature.call(turned),
		"seed_changes_geometry_at_constant_direction": baseline.size() == 5 and reseeded.size() == 5
			and shape_signature.call(baseline) != shape_signature.call(reseeded),
		"all_shard_masses_close_exactly": mass_error == 0 and released.all(_has_custody),
		"all_hosts_keep_colliding_rims": released.all(_has_gap),
		"jolt_ray_hits_generated_rim": _rim_blocks_ray(_fence),
	}, "shard_count": total, "convex_array_mesh_count": convex_count, "dynamic_box_mesh_count": box_count,
		"lot_mass_error_mg": mass_error, "shard_masses_by_origin_mg": shard_origins}
