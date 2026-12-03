extends SceneTree

const Hall = preload("res://world_law/hall_world.gd")
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")
const Template = preload("res://runtime/solid_template.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")

class Walker extends CharacterBody3D:
	var speed := 0.0
	var reported_weight_N := 0.0
	var floor_frames := 0

	func _physics_process(dt: float) -> void:
		velocity += get_gravity() * dt
		velocity.x = speed
		move_and_slide()
		if is_on_floor():
			for i in get_slide_collision_count():
				var hit := get_slide_collision(i)
				var provider := hit.get_collider()
				if provider is Pool and hit.get_normal().y > 0.5:
					provider.character_contact(self, 75.0, hit.get_position(), hit.get_normal())
					reported_weight_N = 75.0 * get_gravity().length()
					floor_frames += 1
					break

var _world: Hall
var _checks := {}
var _shader: ShaderMaterial


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = null) -> void:
	_checks[label] = ok
	if not ok:
		printerr("S11 FAIL ", label, " ", detail)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _body(body: PhysicsBody3D, shape: Shape3D, point: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = point
	_world.add_child(body)


func _box(size: Vector3) -> BoxShape3D:
	var box := BoxShape3D.new()
	box.size = size
	return box


func _wedge(size: Vector3, origin: Vector3, weight: float) -> Dictionary:
	# A beveled trapezoid, with no stored cuts on the bevel or between faces.
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for y in [-0.5, 0.5]:
		for corner in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.34, 0.5), Vector2(-0.40, 0.5)]:
			points.append(Vector3(corner.x, y, corner.y) * size)
	shape.points = points
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _shader
	return {"shape": shape, "frame": Transform3D(Basis.IDENTITY, origin), "weight": weight,
		"mesh": mesh, "fragment_material": _shader}


func _structure(queue: ChannelReceipt.TickQueue) -> Array[ChannelReceipt]:
	return queue.drain().filter(func(r): return r.channel == "structure")


func _schema(event: ChannelReceipt, medium: String, mode: String) -> bool:
	return (event.is_valid() and event.capability == "brittle_response"
		and event.changes.has_all(["cavity_locus", "stress_axis", "irregular_seed", "shard_ids", "medium_profile"])
		and event.changes.medium_profile == medium and event.changes.fracture_mode == mode
		and event.changes.shard_ids == event.changes.partitioned
		and event.changes.cavity_locus.is_finite() and event.changes.stress_axis.is_normalized()
		and event.changes.irregular_seed is int)


func _mass_error(lot: String) -> int:
	var balance: Dictionary = _world.ledger.lot_balances()[lot]
	return absi(balance.balance_mg - balance.issued_mg)


func _shards(event: ChannelReceipt, lot: String, material: ShaderMaterial) -> bool:
	var sum_mg := 0
	var sizes: Array[Vector3] = []
	for id: String in event.changes.shard_ids:
		var record := _world.ledger.world(id)
		if not record or not record.engine_binding is RigidBody3D:
			return false
		var body := record.engine_binding as RigidBody3D
		if not body.is_inside_tree() or body.freeze:
			return false
		var shape: ConvexPolygonShape3D
		var mesh: ArrayMesh
		for node in body.get_children():
			if node is CollisionShape3D:
				shape = node.shape as ConvexPolygonShape3D
			if node is MeshInstance3D:
				mesh = node.mesh as ArrayMesh
				if not mesh or node.get_active_material(0) != material:
					return false
		if not shape or not mesh or shape.points.size() < 4:
			return false
		var arrays := mesh.surface_get_arrays(0)
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		if arrays[Mesh.ARRAY_TEX_UV].size() != count or arrays[Mesh.ARRAY_TANGENT].size() != count * 4:
			return false
		if not Array(arrays[Mesh.ARRAY_COLOR]).any(func(color: Color): return color.r < 0.55):
			return false
		var extent := mesh.get_aabb().size
		if sizes.any(func(size): return size.is_equal_approx(extent)):
			return false
		sizes.append(extent)
		var share: int = record.content.lot.get(lot, 0)
		if share <= 0 or not is_equal_approx(body.mass, float(share) / 1.0e6):
			return false
		sum_mg += share
	return sum_mg == event.changes.released_mass_mg and _mass_error(lot) == 0


func _f03() -> void:
	var column := StaticBody3D.new()
	column.set_meta("world_id", "column")
	column.set_meta("stiffness_grade", 2)
	_body(column, _box(Vector3(7.0, 2.0, 0.24)), Vector3(0.0, 2.0, 1.02))
	var cuts: Array[Dictionary] = [_wedge(Vector3(0.62, 0.19, 0.8), Vector3(0, 0, -0.42), 2.0),
		_wedge(Vector3(0.45, 0.12, 0.67), Vector3(0, 0, 0.37), 1.0)]
	var seams: Array[Vector2i] = [Vector2i(0, 1)]
	const MASS := 8_000_003
	var blade := Template.spawn_prepared(_world, "blade", "manifested", "ice",
		Transform3D(Basis.IDENTITY, Vector3(-2.5, 2.0, 0)), MASS, {"cuts": cuts, "seams": seams}, {})
	_check("F03/prepared_ice_manifest", blade != null)
	if not blade:
		return
	var queue := blade.receipts
	var original := blade.record
	var contacts := []
	var spawned := []
	blade.contact_committed.connect(func(hit, parted):
		if parted:
			contacts.append(hit))
	blade.fragment_spawned.connect(func(piece, section): spawned.append([piece, section]))
	blade.gravity_scale = 0.0
	blade.linear_velocity = Vector3(17.0, 0.0, 3.35)
	await _ticks(24)
	var fractures := _structure(queue)
	_check("F03/one_local_wing_break", fractures.size() == 1 and _schema(fractures[0], "ice", "puncture"),
		fractures.map(func(r): return [r.facts, r.changes]))
	if fractures.size() != 1:
		return
	var split := fractures[0]
	_check("F03/high_pressure_below_total_capacity", split.facts.pressure_Pa > split.facts.puncture_limit_Pa
		and split.facts.combined_load_N < split.facts.capacity_N and split.facts.tangent_m_s > split.facts.v_n, split.facts)
	_check("F03/true_clipped_ice_and_exact_mg", _shards(split, "blade/lot", _shader)
		and split.changes.retained_mass_mg + split.changes.released_mass_mg == MASS)
	_check("F03/only_wing_section_emits_compatible_signals", spawned.size() == 3 and contacts.size() == 1
		and spawned.all(func(entry): return entry[1] == 1) and contacts[0].shard_ids == split.changes.shard_ids)
	_check("F03/untouched_spine_continues_flying", is_instance_valid(blade) and blade.global_position.x > 1.0
		and blade.linear_velocity.x > 8.0 and original.engine_binding == blade and original.geometry.sections == 1
		and original.content.lot["blade/lot"] == split.changes.retained_mass_mg)


func _j08() -> void:
	const MASS := 1_478_937_600
	var flow := Flow.new(_world.ledger)
	var bridge := Pool.new()
	bridge.configure(flow, "bridge", MASS, Vector2(4.2, 3.2))
	bridge.set_ice_material(_shader)
	_world.add_child(bridge)
	_world.ledger.issue_lot("bridge", "meltwater", "water", MASS)
	_world.ledger.open_account("freeze_sink", "thermal_J", MASS * Phase.FUSION_UJ_PER_MG)
	_check("J08/phase_exchange_forms_bearing_ice", Phase.freeze(bridge, "meltwater", MASS, "freeze_sink", "freeze") == "committed")
	flow.receipts.drain()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.115
	var core := RigidBody3D.new()
	core.mass = 54.0
	core.continuous_cd = true
	core.set_meta("world_id", "dense_core")
	_body(core, sphere, Vector3(0, 0.7, 0))
	_world.ledger.create_world("dense_core", "found", core).components.contact_radius_m = sphere.radius
	core.linear_velocity = Vector3.DOWN * 7.0
	await _ticks(32)
	var punctures := _structure(flow.receipts)
	_check("J08/dense_impact_punches_only_local_cell", punctures.size() == 1 and _schema(punctures[0], "ice", "puncture"),
		[core.position, punctures.map(func(r): return [r.facts, r.changes])])
	if punctures.size() != 1 or not punctures[0].changes.get("punctured", false):
		return
	var hole := punctures[0]
	_check("J08/local_pressure_and_remaining_lot", hole.facts.pressure_Pa > hole.facts.puncture_limit_Pa
		and hole.facts.load_N < hole.facts.capacity_N and hole.changes.retained_mass_mg > MASS * 0.8
		and hole.changes.shard_ids.size() in [2, 3, 4] and _shards(hole, "meltwater", _shader))
	var space := bridge.get_world_3d().direct_space_state
	var through := PhysicsRayQueryParameters3D.create(Vector3(0, 0.25, 0), Vector3(0, -0.04, 0))
	var around := PhysicsRayQueryParameters3D.create(Vector3(0, 0.25, 0.94), Vector3(0, -0.04, 0.94))
	_check("J08/hole_has_no_hidden_floor_and_core_falls", core.global_position.y < -0.15
		and space.intersect_ray(through).is_empty() and space.intersect_ray(around).get("collider") == bridge, core.position)
	var walker := Walker.new()
	walker.set_meta("world_id", "walker75")
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.18
	capsule.height = 0.9
	_body(walker, capsule, Vector3(-1.65, 0.72, 0.94))
	await _ticks(18)
	walker.speed = 2.7
	await _ticks(70)
	walker.speed = 0.0
	_check("J08/seventy_five_kg_character_crosses_surviving_span", walker.is_on_floor() and walker.position.x > 1.35
		and walker.floor_frames > 60 and absf(walker.reported_weight_N - 735.0) < 1.0, walker.position)
	var ballast := RigidBody3D.new()
	ballast.mass = 2100.0
	ballast.set_meta("world_id", "wide_ballast")
	_body(ballast, _box(Vector3(2.4, 0.5, 1.5)), Vector3(0.0, 0.38, 0.68))
	await _ticks(40)
	var collapses := _structure(flow.receipts)
	_check("J08/broad_overload_collapses_entire_span", collapses.size() == 1 and _schema(collapses[0], "ice", "collapse"),
		[ballast.position, collapses.map(func(r): return [r.facts, r.changes])])
	if collapses.size() != 1 or not collapses[0].changes.get("support_collapsed", false):
		return
	var fall := collapses[0]
	_check("J08/collapse_is_total_load_and_conserves_every_mg", fall.facts.load_N > fall.facts.capacity_N
		and fall.changes.retained_mass_mg == 0 and bridge.record.content.lot.is_empty()
		and _shards(fall, "meltwater", _shader) and _mass_error("meltwater") == 0)
	_check("J08/loss_of_support_is_physical", ballast.position.y < -0.17 and walker.position.y < 0.2,
		[ballast.position, walker.position, walker.is_on_floor()])


func _j09() -> void:
	const MASS := 85_000_042
	var parts: Array[Dictionary] = [_wedge(Vector3(0.32, 1.5, 1.45), Vector3.ZERO, 1.0)]
	var seams: Array[Vector2i] = []
	var wall := Template.spawn_prepared(_world, "wall", "manifested", "rock",
		Transform3D(Basis(Vector3.UP, -0.52), Vector3(0, 2, 0)), MASS, {"cuts": parts, "seams": seams}, {})
	_check("J09/prepared_stone_manifest", wall != null)
	if not wall:
		return
	wall.freeze = true
	var queue := wall.receipts
	var original := wall.record
	var striker := RigidBody3D.new()
	striker.mass = 680.0
	striker.gravity_scale = 0.0
	striker.continuous_cd = true
	striker.set_meta("world_id", "oblique_striker")
	_body(striker, _box(Vector3(0.45, 0.68, 0.45)), Vector3(-2.4, 2.25, -0.44))
	striker.linear_velocity = Vector3(29.0, 0.0, 7.0)
	await _ticks(23)
	var events := _structure(queue)
	_check("J09/oblique_impact_breaks_wall", events.size() == 1 and _schema(events[0], "rock", "collapse"),
		events.map(func(r): return [r.facts, r.changes]))
	if events.size() != 1:
		return
	var split := events[0]
	var axis: Vector3 = split.changes.stress_axis
	_check("J09/actual_oblique_stress_and_off_center_contact", absf(axis.x) > 0.2 and absf(axis.z) > 0.2
		and split.changes.cavity_locus.distance_to(Vector3(0, 2, 0)) > 0.12, [axis, split.changes.cavity_locus])
	_check("J09/convex_stone_grain_and_exact_mg", _shards(split, "wall/lot", _shader)
		and split.changes.released_mass_mg == MASS and original.engine_binding == null)


func _run() -> void:
	_shader = ShaderMaterial.new()
	_shader.shader = Shader.new()
	_shader.shader.code = "shader_type spatial; void fragment() { ALBEDO = COLOR.rgb; }"
	for run: Callable in [_f03, _j08, _j09]:
		_world = Hall.new()
		root.add_child(_world)
		await run.call()
		_world.free()
		await _ticks(2)
	var passed := _checks.values().count(true)
	print("S11 SOLID FRACTURE ROLLOUT %d/%d passed" % [passed, _checks.size()])
	quit(0 if passed == _checks.size() else 1)
