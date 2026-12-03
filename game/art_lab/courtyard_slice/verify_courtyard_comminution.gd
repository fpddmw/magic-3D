extends "res://art_lab/spell_bench/readout_verifier.gd"

const Room = preload("CourtyardSlice.tscn")
const Parts = preload("res://world_law/capabilities/shard_partitioner.gd")
const Well = preload("res://world_law/proxies/anomaly_well_proxy.gd")
var _snapshots := 0
var _packets := 0
var _valid := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var compared := 0
	var bounds_match := true
	for salt in 48:
		for size in [Vector3(1.06,.26,.94), Vector3(.2,.85,1.12), Vector3.ONE, Vector3(.036,.04,.03), Vector3(23.57,.08,8.2)]:
			for piece in Parts.partition(size, 12500000, size*.19, Vector3(1,.7,1), 4, salt):
				var shape: ConvexPolygonShape3D = piece.shape
				Parts._cache_collider_bounds(shape)
				bounds_match = bounds_match and shape.get_meta(Parts.HULL_BOUNDS) == shape.get_debug_mesh().get_aabb()
				shape.points = Transform3D(Basis.IDENTITY, Vector3.UP) * shape.points
				bounds_match = bounds_match and not shape.has_meta(Parts.HULL_BOUNDS)
				compared += 1
	expect("convex bounds stay exact and invalidate when edited", compared == 960 and bounds_match)
	var room = Room.instantiate()
	room.playable_mode = false
	root.add_child(room)
	await ticks(20)
	room.stage.readout_bus.published.connect(_observe)
	expect("compression runs as an admitted spell", room.start_spell(&"gravity_horizon_ritual", Vector3(-4.4,0.,-2.95)))
	await ticks(120)
	var provider: Node3D
	for child in room.world.get_children():
		if child is Well:
			provider = child
			break
	expect("world owns a live concrete compression capability", provider != null)
	if provider:
		# Feed a real registered lot through the capability's intake so this release
		# assertion does not depend on the time needed to ablate a particular shard.
		var body: RigidBody3D = room.world.make_body("test_release_feed", provider.global_position + Vector3.RIGHT * .42, 5.0, Vector3.ONE*.2,
			null, {"world_id":"test_release_feed"})
		var stock = room.world.ledger.create_world("test_release_feed", "fixture", body)
		stock.components.medium_profile = "rock"
		room.world.ledger.issue_lot("test_release_feed", "test_release_lot", "rock", 5_000_000)
		var ablated: Dictionary = provider.cascade.sample(stock, .81, false, 1.0, Vector3.UP,
			Vector3.RIGHT, 1.0 / 60.0)
		expect("native cascade created an ablation holder", not ablated.is_empty())
		expect("intake accepted a real mass lot", provider.reactor.absorb(stock, 180.0))
	await ticks(4)
	room.end_channel()
	await ticks(10)
	var release: Dictionary = room.stage.readout_presentation().get("last_release", {})
	expect("stream remains immutable and well-formed", _snapshots > 0 and _packets > 0 and _valid)
	expect("presentation release agrees with measured settled bill", not release.is_empty() \
		and is_equal_approx(release.get("thermal_J", -1.0), float(room.runner.last_compression_release.get("heat_micro_J", -2)) / 1.e6))
	expect("direct surface hook paints glass-free native rubble", room.props.dressed_shards > 0)
	expect("conserved lots and no new presentation objects", balanced(room.world) and pool_intact(room.stage))
	room.free()
	await process_frame
	finish("COURTYARD COMMINUTION", {"bounds":compared, "stream_snapshots":_snapshots, "ablation_packets":_packets})


func _observe(kind: StringName, packet: Dictionary) -> void:
	if kind != &"comminution_stream":
		return
	_snapshots += 1
	_valid = _valid and packet.is_read_only() and packet.has("step_id") and packet.ablation_packets.is_read_only()
	for sample in packet.ablation_packets:
		_valid = _valid and sample.is_read_only() and sample.position.is_finite() and sample.mass_mg > 0
		_packets += 1
