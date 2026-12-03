extends SceneTree
## Run at --fixed-fps 15 to exercise four 60 Hz physics steps per idle frame.
const Room = preload("CourtyardSlice.tscn")
const Parts = preload("res://world_law/capabilities/shard_partitioner.gd")
var room
var cascade
var committed: Array = []
var presented: Array = []
var snapshots := 0
var packets_checked := 0
var repeated_frames := 0
var incorrect_packets := 0
var last_frame := -1

func _initialize() -> void:
	call_deferred("_run")

func _check_bounds() -> Dictionary:
	var count := 0
	var different := 0
	var invalidated := true
	for salt in 48:
		for size: Vector3 in [Vector3(1.06,.26,.94), Vector3(.2,.85,1.12), Vector3.ONE,
				Vector3(.036,.04,.03), Vector3(23.57,.08,8.2)]:
			for piece in Parts.partition(size, 12500000, size*.19, Vector3(1,.7,1), 4, salt):
				var shape: ConvexPolygonShape3D = piece.shape
				Parts._cache_collider_bounds(shape)
				if shape.get_meta(Parts.HULL_BOUNDS) != shape.get_debug_mesh().get_aabb():
					different += 1
				shape.points = Transform3D(Basis.IDENTITY, Vector3.UP) * shape.points
				invalidated = invalidated and not shape.has_meta(Parts.HULL_BOUNDS)
				count += 1
	return {"compared":count,"mismatched":different,"invalidated_on_edit":invalidated}

func _on_spall(event: Dictionary) -> void:
	committed.append(event)

func _on_packet(kind: StringName, packet: Dictionary) -> void:
	if kind == &"compression_phase" and cascade == null:
		cascade = room.law.arsenal._cascade
		if cascade != null:
			cascade.spall_committed.connect(_on_spall)
	if kind != &"comminution_stream": return
	presented.append_array(packet.spall_events)
	var frame := Engine.get_process_frames()
	if frame == last_frame:
		repeated_frames += 1
	last_frame = frame
	snapshots += 1
	# Compare the presented stream to the live physics holders before the
	# next tick, without generating a second position snapshot on this frame.
	if not cascade or packet.ablation_packets.size() != cascade._packets.size():
		incorrect_packets += 1
		return
	for i in packet.ablation_packets.size():
		var src: Dictionary = cascade._packets[i]
		var out: Dictionary = packet.ablation_packets[i]
		if src.holder.world_id != out.world_id or src.position != out.position or src.age_s != out.age_s or src.mass_mg != out.mass_mg:
			incorrect_packets += 1
		packets_checked += 1

func _run() -> void:
	var bounds := _check_bounds()
	room = Room.instantiate()
	root.add_child(room)
	room.knight.target = null
	room.set_playable(false)
	for i in 60: await physics_frame
	room.stage.readout_bus.published.connect(_on_packet)
	var opened: bool = room.start_spell(&"gravity_horizon_ritual", Vector3(-4.4,0.,-2.95))
	for i in 315: await physics_frame
	if room.channel_live(): room.end_channel()
	await process_frame
	var steps: int = room.law.audit.get("compression_readouts",0)
	var unbalanced := 0
	for lot in room.world.ledger.lot_balances().values():
		if lot.balance_mg != lot.issued_mg: unbalanced += 1
	var report := {"bounds":bounds,"physics_readouts":steps,"presentation_snapshots":snapshots,
		"duplicate_frames":repeated_frames,"packets_checked":packets_checked,"incorrect_packets":incorrect_packets,
		"committed_spalls":committed.size(),"presented_spalls":presented.size(),"spalls_equal":committed==presented,
		"unbalanced_lots":unbalanced}
	print(JSON.stringify(report))
	if not OS.get_cmdline_user_args().is_empty():
		var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
		file.store_string(JSON.stringify(report,"  ")+"\n")
	room.free()
	room = null
	cascade = null
	for i in 4: await process_frame
	quit(0 if opened and bounds.compared==960 and bounds.mismatched==0 and bounds.invalidated_on_edit and
			not committed.is_empty() and committed==presented and unbalanced==0 and snapshots>0 and
			snapshots<steps and repeated_frames==0 and packets_checked>0 and incorrect_packets==0 else 1)
