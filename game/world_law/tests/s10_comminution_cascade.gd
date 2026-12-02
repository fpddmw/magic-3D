extends SceneTree

const Scenario = preload("res://art_lab/wa_s10/scenario.gd")
const Cascade = preload("res://world_law/capabilities/comminution_cascade.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Reactor = preload("res://world_law/capabilities/compression_reactor.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const STYLIZED_ROCK = preload("res://art_kit/media/rock/rock_stylized.tres")
const STYLIZED_ICE = preload("res://art_kit/media/ice/ice_surface_stylized.tres")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_fallback()
	_check_partition_material()
	var fixtures := {}
	for take in Scenario.TAKES:
		var fixture := Scenario.new()
		fixture.take = take
		fixture.position.x = fixtures.size() * 72.0
		root.add_child(fixture)
		fixtures[take] = fixture
	for _tick in Scenario.RUN_TICKS + 3:
		await physics_frame
	for take in fixtures:
		var fixture: Scenario = fixtures[take]
		var report := fixture.report()
		for key in report.checks:
			_check(take + "/" + key, report.checks[key])
		print("S10 %s %s" % [take, JSON.stringify(report)])
	print("GATE_S10_C3 %d/%d passed" % [passed, passed + failed])
	quit(0 if failed == 0 else 1)


func _check_fallback() -> void:
	var world := Node3D.new()
	world.position.x = 500.0
	root.add_child(world)
	var book := Ledger.new()
	var queue := ChannelReceipt.TickQueue.new()
	var cascade := Cascade.new(book, world, queue, "fallback")
	var reactor := Reactor.new()
	_check("fallback/reactor_attached", reactor.attach(book, "receiver", world.global_position, 4.0, 3.0, queue))
	var source := RigidBody3D.new()
	source.mass = 12.000555
	var collider := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([Vector3.LEFT * 0.19, Vector3.UP * 0.25, Vector3.RIGHT * 0.2,
		Vector3.DOWN * 0.16, Vector3.FORWARD * 0.19, Vector3.BACK * 0.23])
	collider.shape = hull
	source.add_child(collider)
	var model := Node3D.new()
	var skin := MeshInstance3D.new()
	skin.mesh = BoxMesh.new()
	skin.material_override = STYLIZED_ROCK
	model.add_child(skin)
	source.add_child(model)
	world.add_child(source)
	source.linear_velocity = Vector3(3, -1, 5)
	var lead_momentum := source.linear_velocity * source.mass
	var record := book.create_world("odd_stock", "fixture", source)
	book.issue_lot(record.world_id, "odd_a", "rock", 5_987_123)
	book.issue_lot(record.world_id, "odd_b", "ice", 6_013_432)
	var event := cascade.sample(record, 1.3, true, 0.0, Vector3.RIGHT, Vector3.FORWARD, 1.0 / 60.0)
	_check("fallback/real_local_hulls", event.get("partition") == "local_hull" and event.get("shard_ids", []).size() == 3)
	if event.is_empty():
		return
	_check_shard_surfaces("fallback", book, event, STYLIZED_ROCK, true)
	var total := 0
	var momentum := Vector3.ZERO
	for id in event.shard_ids:
		var shard := book.world(id)
		var body := shard.engine_binding as RigidBody3D
		total += Flow.total_mg(shard.content.lot)
		momentum += body.linear_velocity * body.mass
	_check("fallback/exact_multi_lot_totals", record.content.lot.is_empty() and total == 12_000_555
		and book.lot_balances().odd_a.balance_mg == 5_987_123 and book.lot_balances().odd_b.balance_mg == 6_013_432)
	_check("fallback/inherited_linear_momentum", momentum.distance_to(lead_momentum) < 0.001)
	var snapshot := cascade.readout()
	snapshot.spall_events[0].shard_ids.clear()
	_check("fallback/detached_readout", cascade.readout().spall_events[0].shard_ids.size() == 3)
	var first := book.world(event.shard_ids[0])
	var shaved := cascade.sample(first, 0.3, false, 1.2, Vector3.RIGHT, Vector3.FORWARD, 1.0 / 60.0)
	var view := cascade.readout()
	_check("fallback/no_early_ingest", shaved.get("ablation_mg", 0) > 0 and view.ablation_packets.size() == 1
		and not reactor.ingest_ablation_mg(book.world(view.ablation_packets[0].world_id)) and reactor.ingested_mass_mg == 0)
	_check("fallback/at_most_one_ablation_per_step", cascade.sample(first, 0.3, false, 1.2,
		Vector3.RIGHT, Vector3.FORWARD, 1.0 / 60.0).is_empty())


func _check_partition_material() -> void:
	var world := Node3D.new()
	world.position.x = 520.0
	root.add_child(world)
	var book := Ledger.new()
	var cascade := Cascade.new(book, world, ChannelReceipt.TickQueue.new(), "partition_material")
	var source := RigidBody3D.new()
	source.mass = 32.0
	var box := BoxShape3D.new()
	box.size = Vector3(0.54, 0.40, 0.48)
	var collider := CollisionShape3D.new()
	collider.shape = box
	source.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh.material = STYLIZED_ICE
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	source.add_child(visual)
	world.add_child(source)
	var record := book.create_world("ice_stock", "fixture", source)
	book.issue_lot(record.world_id, "ice_lot", "ice", 32_000_000)
	var event := cascade.sample(record, 1.3, true, 0.0, Vector3.RIGHT, Vector3.FORWARD, 1.0 / 60.0)
	var expected := "convex_planes" if ResourceLoader.exists(Cascade.PARTITIONER_PATH) else "local_hull"
	_check("partition_material/source_geometry_path", event.get("partition") == expected)
	_check_shard_surfaces("partition_material", book, event, STYLIZED_ICE, expected == "local_hull")


func _check_shard_surfaces(label: String, book: Ledger, event: Dictionary, parent_material: ShaderMaterial,
		check_fallback_color: bool) -> void:
	var shards: Array = event.get("shard_ids", [])
	var inherited := not shards.is_empty()
	var has_uv := inherited
	var paint_inputs := inherited
	for id in shards:
		var body := book.world(id).engine_binding
		var skin := body.get_child(1) as MeshInstance3D
		var mesh := skin.mesh as ArrayMesh
		inherited = inherited and skin.material_override == parent_material
		if not mesh or mesh.get_surface_count() == 0:
			has_uv = false
			paint_inputs = false
			continue
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var count: int = arrays[Mesh.ARRAY_VERTEX].size()
			var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
			has_uv = has_uv and (mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_TEX_UV) != 0 \
				and uv is PackedVector2Array and uv.size() == count and _usable_uv(uv)
			var colors: Variant = arrays[Mesh.ARRAY_COLOR]
			var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
			paint_inputs = paint_inputs and colors is PackedColorArray and colors.size() == count \
				and tangents is PackedFloat32Array and tangents.size() == count * 4
			if paint_inputs and check_fallback_color:
				for color: Color in colors:
					# Godot packs vertex colors into 8-bit channels.
					paint_inputs = paint_inputs and absf(color.r - 0.22) <= 1.0 / 255.0 \
						and absf(color.g - 0.08) <= 1.0 / 255.0 and absf(color.b - 0.48) <= 1.0 / 255.0 and color.a == 1.0
	_check(label + "/all_shards_inherit_shader_material_and_have_uv", inherited and has_uv)
	_check(label + "/vertex_color_and_normal_map_tangents", paint_inputs)


func _usable_uv(uv: PackedVector2Array) -> bool:
	if uv.is_empty():
		return false
	var low := uv[0]
	var high := uv[0]
	for value in uv:
		if not value.is_finite():
			return false
		low = low.min(value)
		high = high.max(value)
	return high.x > low.x and high.y > low.y


func _check(label: String, ok: bool) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("FAILED [%s]" % label)
