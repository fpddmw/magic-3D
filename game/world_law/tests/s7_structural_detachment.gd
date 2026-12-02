extends SceneTree

const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")

var _arena: Node3D
var _ledger := Ledger.new()
var _queue := ChannelReceipt.TickQueue.new()
var _checks := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	_checks[label] = ok
	if not ok:
		printerr("S7 FAIL ", label)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _piece(id: String, tier: String, pos: Vector3, size: Vector3, mg: int,
		medium := "rock") -> DetachablePieceProxy:
	var piece := DetachablePieceProxy.new()
	piece.position = pos
	_check(id + "/configured", piece.configure(_ledger, _queue, id, tier, size, mg, medium))
	_arena.add_child(piece)
	return piece


func _body(body: PhysicsBody3D, shape: Shape3D, pos: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.position = pos
	body.add_child(collision)
	_arena.add_child(body)


func _floor(pos: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(StaticBody3D.new(), shape, pos)


func _ball(pos: Vector3, speed: float, gravity: float, radius := 0.1) -> RigidBody3D:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var ball := RigidBody3D.new()
	ball.gravity_scale = gravity
	ball.continuous_cd = true
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_body(ball, shape, pos)
	ball.linear_velocity.x = speed
	return ball


func _custody(piece: DetachablePieceProxy, mg: int) -> bool:
	var id := piece.record.world_id
	var lot := id + "/lot"
	var held := {}
	var sum_mg := 0
	if not piece.record.content.lot.is_empty() or not _convex_shards(piece):
		return false
	if piece.shard_bodies.size() != piece.binding.fracture_shard_count(piece.record.components.medium_profile):
		return false
	for i in piece.shard_bodies.size():
		var shard := piece.shard_bodies[i]
		var shard_id := "dynamic_piece_%s_shard_%d" % [id, i]
		var shard_record := _ledger.world(shard_id)
		if not shard_record or shard_record.engine_binding != shard or not shard.is_inside_tree():
			return false
		var share: int = shard_record.content.lot.get(lot, 0)
		if share <= 0 or roundi(shard.mass * 1.0e6) != share:
			return false
		held[shard_id] = share
		sum_mg += share
	var balance: Dictionary = _ledger.lot_balances()[lot]
	return sum_mg == mg and balance.issued_mg == mg and balance.holders_mg == held


func _convex_shards(piece: DetachablePieceProxy) -> bool:
	var extents: Array[Vector3] = []
	for shard in piece.shard_bodies:
		var mesh: Mesh = shard.get_child(1).mesh
		var shape: Shape3D = shard.get_child(0).shape
		if not mesh is ArrayMesh or not shape is ConvexPolygonShape3D or shape.points.size() < 4:
			return false
		var size := mesh.get_aabb().size
		if extents.any(func(old): return old.is_equal_approx(size)):
			return false
		extents.append(size)
	return extents.size() >= 3 and extents.size() <= 5


func _centroid(piece: DetachablePieceProxy) -> Vector3:
	var center := Vector3.ZERO
	var mass := 0.0
	for shard in piece.shard_bodies:
		center += shard.position * shard.mass
		mass += shard.mass
	return center / mass if mass > 0.0 else Vector3.ZERO


func _wind() -> void:
	_floor(Vector3(0, -0.1, 0), Vector3(8, 0.2, 6))
	var fence := _piece("fence", "timber_light", Vector3(0, 0.7, 0), Vector3(0.16, 1.4, 1.6), 4_000_000, "wood")
	var wall := _piece("wall", "mortared_stone", Vector3(0, 0.7, 2), Vector3(0.4, 1.4, 1.6), 45_000_000)
	var weak := Vector3.RIGHT * 400.0
	var fence_weak := fence.apply_structural_load(weak, "shear")
	var wall_weak := wall.apply_structural_load(weak, "shear")
	_check("S7-1/400N_holds_both", not fence_weak.detached and not wall_weak.detached
		and fence_weak.threshold == 620.0 and wall_weak.threshold == 2800.0)
	var projectile := _ball(Vector3(-1.2, 0.65, 0), 5.0, 0.0)
	await _ticks(23)
	_check("S7-1/closed_path_blocks_projectile", projectile.position.x < -0.1)
	projectile.free()
	var strong := Vector3.RIGHT * 950.0
	var contact := Vector3(-0.08, 0.84, 0.18)
	var fence_hit := fence.apply_structural_load(strong, "shear", 0.25, "wind", contact, 701)
	var wall_hit := wall.apply_structural_load(strong, "shear", 0.25, "wind")
	_check("S7-1/950N_detaches_only_wood", fence_hit.detached and not wall_hit.detached
		and is_equal_approx(fence_hit.load_ratio, 950.0 / 620.0))
	await _ticks(76)
	_check("S7-1/irregular_rim_and_real_gap", is_instance_valid(fence.cavity_body) and fence.static_body.collision_layer == 0
		and fence.static_body.collision_mask == 0 and fence.static_body.get_child(0).disabled
		and not fence.static_body.get_child(1).is_visible_in_tree()
		and fence.cavity_body.get_child(0).shape is ConcavePolygonShape3D
		and fence.cavity_body.get_child(1).mesh is ArrayMesh)
	_check("S7-1/jolt_knocks_down_fence", _centroid(fence).y < 0.4 and _centroid(fence).x > 0.25
		and wall.static_body.position == Vector3.ZERO)
	_check("S7-1/zero_box_mesh_in_wood_shards", _convex_shards(fence))
	projectile = _ball(Vector3(-1.2, 0.65, 0), 5.0, 0.0)
	await _ticks(23)
	_check("S7-1/open_path_passes_projectile", projectile.position.x > 0.5)
	var receipts := _queue.drain()
	_check("S7-1/exact_custody_and_single_receipt", _custody(fence, 4_000_000) and receipts.size() == 1
		and receipts[0].is_valid() and receipts[0].capability == "structural_detachment"
		and receipts[0].channel == "mechanical" and receipts[0].source == "wind"
		and receipts[0].facts.source_id == "wind" and receipts[0].receivers == ["fence"]
		and receipts[0].changes.original_mass_mg == 4_000_000
		and receipts[0].changes.shard_ids == fence_hit.shard_ids
		and receipts[0].changes.impulse_Ns.is_equal_approx(Vector3.RIGHT * 330.0 / Engine.physics_ticks_per_second))
	_check("S7-1/C1C2_snapshot", receipts.size() == 1 and receipts[0].locality.contact_locus == contact
		and receipts[0].changes.cavity_locus == Vector3(0, 0.7, 0) and receipts[0].changes.stress_axis == Vector3.RIGHT
		and receipts[0].changes.irregular_seed == 701 and receipts[0].changes.tier == "timber_light"
		and receipts[0].changes.size_m == Vector3(0.16, 1.4, 1.6) and receipts[0].changes.weakening_factor == 1.0
		and receipts[0].changes.cavity_outline_local.size() == 16)


func _tiles() -> void:
	_floor(Vector3(-1.46, -0.1, 0.45), Vector3(2, 0.2, 1.8))
	_floor(Vector3(0.45, -1.3, 0.45), Vector3(1.8, 0.2, 1.8))
	var tiles: Array[DetachablePieceProxy] = []
	for i in 4:
		var pos := Vector3((i % 2) * 0.9, -0.09, floori(i / 2.0) * 0.9)
		tiles.append(_piece("tile_%d" % i, "mortared_stone", pos, Vector3(0.88, 0.18, 0.88), 2_500_000))
	_check("S7-2/no_loose_bodies", _arena.find_children("*", "RigidBody3D", false, false).is_empty())
	var low := 0
	for tile in tiles:
		var response := tile.apply_structural_load(Vector3.UP * 1500.0, "tensile")
		low += int(response.detached)
	_check("S7-2/1500N_releases_zero_tiles", low == 0 and _queue.drain().is_empty())
	var roller := _ball(Vector3(-0.8, 0.105, 0), 1.4, 1.0)
	await _ticks(34)
	_check("S7-2/original_tile_supports_roller", roller.position.x > -0.3 and roller.position.y > 0.075)
	roller.free()
	var high := 0
	for i in tiles.size():
		var direction := Vector3(0, 1, -0.45 if i < 2 else 0.45).normalized()
		var response := tiles[i].apply_structural_load(direction * 4200.0, "tensile", 0.25, "traction")
		high += int(response.detached and response.threshold == 3400.0)
	_check("S7-2/4200N_releases_four_tiles", high == 4)
	roller = _ball(Vector3(-0.8, 0.105, 0), 1.4, 1.0)
	await _ticks(16)
	_check("S7-2/all_four_physically_airborne", tiles.all(func(tile):
		return not tile.shard_bodies.is_empty() and tile.shard_bodies.all(func(shard):
			return shard.position.y > 0.35 and shard.linear_velocity.y > 0.0)))
	await _ticks(26)
	_check("S7-2/roller_falls_below_old_floor", roller.position.x > -0.34 and roller.position.y < -0.25)
	_check("S7-2/four_exact_mg_transfers", _queue.drain().size() == 4 and tiles.all(func(tile):
		return _custody(tile, 2_500_000)))


func _thermal() -> void:
	var pillar := _piece("pillar", "monolith_armor", Vector3(0, 1.5, 0), Vector3(0.8, 2.0, 0.8), 20_000_000)
	pillar.binding.base_shear_N = 9200.0
	var strike := Vector3.RIGHT * 4500.0
	var cold := pillar.apply_structural_load(strike, "shear")
	_check("S7-3/4500N_ambient_holds", pillar.binding.temp_K == 293.15 and cold.threshold == 9200.0 and not cold.detached)
	_check("S7-3/thermal_configured", Thermal.configure(pillar.record, 293.15, 100.0))
	var exchange := Thermal.new(Flow.new(_ledger, _queue))
	var fire := _ledger.open_account("fire", "thermal_J", 48_685_000_000)
	var ice := _ledger.open_account("ice_water", "thermal_J", 50_700_000_000)
	_check("S7-3/heat_exchanged", exchange.exchange("pillar", "fire", "heating", fire.available_micro) == "committed")
	pillar.record_thermal_state(pillar.record.components.thermal.temperature_K)
	_check("S7-3/780K_hot_control_holds", pillar.binding.temp_K == 780.0
		and not pillar.apply_structural_load(strike, "shear").detached)
	_check("S7-3/heat_exported", exchange.exchange("pillar", "ice_water", "quench", -ice.available_micro) == "committed")
	pillar.record_thermal_state(pillar.record.components.thermal.temperature_K)
	_check("S7-3/thermal_shock_retains_peak", pillar.binding.temp_K == 273.0 and pillar.binding.peak_temp_K == 780.0
		and pillar.binding.shock_delta_K == 507.0 and is_equal_approx(pillar.binding.weakening_factor, 0.35))
	var quenched := pillar.apply_structural_load(strike, "shear", 0.25, "impact")
	_check("S7-3/same_strike_exceeds_3220N", quenched.detached and is_equal_approx(quenched.threshold, 3220.0))
	await _ticks(15)
	var receipts := _queue.drain()
	var sensible_micro_J := 0
	var same_temperature := true
	for id: String in quenched.get("shard_ids", []):
		var state: Dictionary = _ledger.world(id).components.thermal
		sensible_micro_J += state.sensible_micro_J
		same_temperature = same_temperature and is_equal_approx(state.temperature_K, 273.0)
	_check("S7-3/rigid_dynamics_and_thermal_history", _custody(pillar, 20_000_000) and _centroid(pillar).x > 0.1
		and same_temperature and sensible_micro_J == 27_300_000_000)
	_check("S7-3/two_thermal_one_mechanical_receipt", receipts.size() == 3
		and receipts[0].channel == "thermal" and receipts[1].channel == "thermal"
		and receipts[2].channel == "mechanical" and is_equal_approx(receipts[2].facts.thermal_weakening, 0.35))


func _ladder() -> void:
	var tiers := ["loose", "timber_light", "mortared_stone", "monolith_armor"]
	var pieces: Array[DetachablePieceProxy] = []
	for i in tiers.size():
		pieces.append(_piece(tiers[i], tiers[i], Vector3(i, 0.45, 0), Vector3(0.5, 0.7, 0.5), 6_000_000))
	var zero := pieces[0].apply_structural_load(Vector3.ZERO, "tensile")
	_check("S7-4/zero_does_not_release_loose", not zero.detached and zero.load_ratio == 0.0 and zero.threshold == 0.0)
	var forces := [644.0, 1809.0, 4631.0]
	for phase in forces.size():
		for piece in pieces:
			piece.apply_structural_load(Vector3.UP * forces[phase], "tensile", 0.25, "tide")
		await _ticks(5)
		var released := pieces.filter(func(piece): return piece.binding.detached)
		var expected := pieces[phase]
		var receipts := _queue.drain()
		_check("S7-4/phase_%d_single_next_tier" % (phase + 1), released == pieces.slice(0, phase + 1)
			and receipts.size() == 1 and receipts[0].receivers == [tiers[phase]]
			and _custody(expected, 6_000_000) and expected.shard_bodies.all(func(shard): return shard.linear_velocity.y > 0.0))
	_check("S7-4/monolith_stays_attached", pieces[3].static_body.collision_layer != 0
		and not pieces[3].binding.detached and _ledger.world("dynamic_piece_monolith_armor_shard_0") == null)


func _puncture() -> void:
	var board := _piece("chandelier_beam", "timber_light", Vector3(0, 2, 0),
		Vector3(1.2, 0.22, 0.27), 5_000_011, "wood")
	board.ceiling_mounted = true
	var custom := StructuralBinding.new("monolith_armor", {"shear_limit_N": 9200.0})
	_check("override/only_supplied_limit_changes", custom.base_shear_N == 9200.0
		and custom.base_tensile_N == 9200.0 and custom.base_puncture_Pa == 520000.0
		and StructuralBinding.new("monolith_armor").base_shear_N == 7600.0)
	var force := Vector3.DOWN * 600.0
	var broad := board.apply_structural_load(force, "puncture", 0.1)
	var invalid := board.apply_structural_load(force, "puncture", -1.0)
	_check("puncture/broad_contact_holds", not broad.detached and broad.threshold == 48000.0
		and is_equal_approx(broad.load_ratio, PhysicsScalesV04.contact_pressure_Pa(600.0, 0.1) / 48000.0))
	_check("puncture/invalid_contact_is_inert", not invalid.detached and invalid.has("error"))
	var equality := board.apply_structural_load(Vector3.RIGHT * 620.0, "shear")
	_check("overload/strictly_above_limit", not equality.detached and equality.load_ratio == 1.0)
	var sharp := board.apply_structural_load(force, "puncture", 0.04)
	board.apply_structural_load(force, "puncture", 0.04)
	await _ticks(4)
	var receipts := _queue.drain()
	var net_force := 600.0 - 48000.0 * PI * 0.04 * 0.04
	_check("puncture/narrow_contact_releases_once", sharp.detached and receipts.size() == 1
		and receipts[0].changes.impulse_Ns.is_equal_approx(Vector3.DOWN * net_force / Engine.physics_ticks_per_second)
		and _custody(board, 5_000_011))
	var released := board.shard_bodies.duplicate()
	board.free()
	_check("puncture/detached_beam_survives_attachment_removal", released.size() == 3 and released.all(func(shard):
		return is_instance_valid(shard) and shard.is_inside_tree() and shard.linear_velocity.y < 0.0))


func _volume_check(shards: Array[Dictionary], size: Vector3, mg: int) -> bool:
	var ratio_sum := 0.0
	var volume_sum := 0.0
	var mass_sum := 0
	var balance := Vector3.ZERO
	for shard in shards:
		var arrays: Array = shard.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var volume := 0.0
		var center := Vector3.ZERO
		for i in range(0, vertices.size(), 3):
			var a := vertices[i]
			var b := vertices[i + 1]
			var c := vertices[i + 2]
			if (c - a).cross(b - a).dot(normals[i]) < -0.000001:
				return false
			var tetra := absf(a.dot(b.cross(c))) / 6.0
			center += (a + b + c) * (tetra * 0.25)
			volume += tetra
		if volume <= 0.0 or not is_equal_approx(volume, shard.volume_m3) or (center / volume).length() > 0.0001:
			return false
		if not shard.clip_planes.all(func(plane):
			for point: Vector3 in shard.shape.points:
				if plane.distance_to(point) > 0.00005:
					return false
			return true):
			return false
		mass_sum += shard.mass_mg
		ratio_sum += shard.volume_ratio
		volume_sum += volume
		balance += shard.offset_local * shard.volume_ratio
	return (mass_sum == mg and is_equal_approx(ratio_sum, 1.0)
		and is_equal_approx(volume_sum, size.x * size.y * size.z) and balance.length() < 0.0001)


func _geometry() -> void:
	var size := Vector3(1.65, 0.51, 0.92)
	var contact := Vector3(-0.68, 0.10, 0.29)
	var mg := 12_345_679
	var a := Partitioner.partition(size, mg, contact, Vector3.RIGHT, 5, 71, "rock")
	var b := Partitioner.partition(size, mg, contact, Vector3.UP, 5, 71, "rock")
	var c := Partitioner.partition(size, mg, contact, Vector3.RIGHT, 5, 141, "rock")
	var replay := Partitioner.partition(size, mg, contact, Vector3.RIGHT, 5, 71, "rock")
	var from_other_face := Partitioner.partition(size, mg, -contact, Vector3.RIGHT, 5, 71, "rock")
	var two := Partitioner.partition(size, 11, contact, Vector3.FORWARD, 2, 19, "ice")
	var dimensions := func(shards: Array[Dictionary]): return shards.map(func(shard): return shard.size_m)
	_check("C1C2/direction_changes_shape_at_same_seed", a.size() == 5 and b.size() == 5 and dimensions.call(a) != dimensions.call(b))
	_check("C1C2/seed_changes_shape_at_same_direction", c.size() == 5 and dimensions.call(a) != dimensions.call(c))
	_check("C1C2/contact_changes_shape", from_other_face.size() == 5 and dimensions.call(a) != dimensions.call(from_other_face))
	_check("C1C2/same_inputs_replay_identical_hulls", replay.size() == a.size() and a.size() == 5 and a[0].vertices == replay[0].vertices)
	_check("C1C2/closed_outward_centered_volume_and_exact_mg", _volume_check(a, size, mg)
		and _volume_check(b, size, mg) and _volume_check(c, size, mg) and _volume_check(two, size, 11))


func _generic_shatter() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 0.9, 0.65)
	var source := RigidBody3D.new()
	source.gravity_scale = 0.0
	source.rotation.y = 0.38
	source.mass = 5.0
	_body(source, box, Vector3(3, 2, -1))
	source.linear_velocity = Vector3.BACK * 2.0
	var record := _ledger.create_world("generic", "world", source)
	_ledger.issue_lot("generic", "rock_a", "rock", 4_652_301)
	_ledger.issue_lot("generic", "rock_b", "rock", 347_699)
	var before := source.global_position
	var outcome := Partitioner.shatter_body(_ledger, _queue, record, Vector3.RIGHT * 300.0, before, 3, 486)
	if outcome.has("error"):
		_check("C1C2/generic_shatters_native_box", false)
		return
	await _ticks(4)
	var first: RigidBody3D = outcome.bodies[0]
	_check("C1C2/generic_shatters_native_box", source.freeze and source.collision_layer == 0 and outcome.bodies.size() == 3
		and first.linear_velocity.z > 1.0 and record.content.lot.is_empty())
	var child_record := _ledger.world(outcome.shard_ids[0])
	var recursive := Partitioner.shatter_body(_ledger, _queue, child_record, Vector3.UP * 180.0, first.global_position, 2, 864)
	await _ticks(3)
	var exact := true
	for lot: Dictionary in _ledger.lot_balances().values():
		exact = exact and lot.issued_mg == lot.balance_mg
	var events := _queue.drain()
	_check("C1C2/seven_arg_api_refractures_actual_convex_hull", recursive.get("bodies", []).size() == 2
		and first.freeze and exact and child_record.content.lot.is_empty() and events.size() == 2)
	var final_ids: Array = outcome.shard_ids.slice(1)
	final_ids.append_array(recursive.get("shard_ids", []))
	var total_mg := 0
	var consistent := true
	for id: String in final_ids:
		var shard := _ledger.world(id)
		var body := shard.engine_binding as RigidBody3D
		var mg := Flow.total_mg(shard.content.lot)
		consistent = consistent and mg > 0 and roundi(body.mass * 1.0e6) == mg
		total_mg += mg
	_check("C1C2/mixed_lots_match_native_masses_after_refracture", consistent and final_ids.size() == 4 and total_mg == 5_000_000)


func _run() -> void:
	for scenario: Callable in [_wind, _tiles, _thermal, _ladder, _puncture, _geometry, _generic_shatter]:
		_arena = Node3D.new()
		root.add_child(_arena)
		_ledger = Ledger.new()
		_queue = ChannelReceipt.TickQueue.new()
		await scenario.call()
		_arena.free()
		await _ticks(2)
	var passed := _checks.values().count(true)
	print("S7 STRUCTURAL DETACHMENT %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() else 1)
