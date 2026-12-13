extends RefCounted
## Open channel or free fall between two water cells. Samples are indexed
## by travel time. Lots stay in transit until the packet reaches the exit.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const SAMPLES := 48

var holder: Ledger.WorldRecord
var upstream: Ledger.WorldRecord
var downstream: Ledger.WorldRecord
var flow: Flow
var origin: Vector3
var velocity: Vector3
var acceleration: Vector3
var duration: float
var elapsed := 0.0
var rates := PackedFloat32Array()
var arrived_mg := 0
var _batches: Array[Dictionary] = []


func _init(provider: Flow, id: String, src: Ledger.WorldRecord, dst: Ledger.WorldRecord,
		start: Vector3, initial_m_s: Vector3, transit_s: float, accel := Vector3.ZERO) -> void:
	flow = provider
	holder = flow.ledger.create_world(id, "open_water_reach")
	upstream = src
	downstream = dst
	origin = start
	velocity = initial_m_s
	duration = transit_s
	acceleration = accel
	rates.resize(SAMPLES)


func point(t: float) -> Vector3:
	return origin + velocity * t + 0.5 * acceleration * t * t


func step(offered_mg: int, dt: float) -> int:
	arrived_mg = 0
	if dt <= 0:
		return 0
	elapsed += dt
	var moved := flow.ledger.commit_advected_gather([upstream.world_id], holder.world_id, offered_mg, flow)
	_batches.append({"due": elapsed + duration, "lots": moved.lots, "rate": float(moved.transferred_mg) / dt})
	while not _batches.is_empty() and float(_batches[0].due) <= elapsed + 1e-8:
		var batch: Dictionary = _batches.pop_front()
		for lot: String in batch.lots:
			var mass := int(batch.lots[lot])
			if flow.ledger.split_lot(holder.world_id, downstream.world_id, lot, mass):
				arrived_mg += mass
			else:
				push_error("Water lot no longer in transit: " + lot)
	if arrived_mg > 0 and is_instance_valid(downstream.engine_binding):
		downstream.engine_binding.on_advected_water_deducted(-arrived_mg)
	# Sample the same packet train used for settlement, including any dry gaps.
	var cursor := _batches.size() - 1
	for j in SAMPLES:
		var due := elapsed + duration * (1.0 - float(j) / SAMPLES)
		while cursor >= 0 and float(_batches[cursor].due) > due + 1e-8:
			cursor -= 1
		rates[j] = float(_batches[cursor].rate) if cursor >= 0 else 0.0
	return arrived_mg


func publish(bus: Object, meta: Dictionary, dt: float) -> void:
	if not is_instance_valid(bus):
		return
	var packet := {"medium": "water", "stream_id": holder.world_id, "source_id": upstream.world_id,
		"target_id": downstream.world_id, "transferred_mg": arrived_mg,
		"in_flight_mg": Flow.total_mg(holder.content.lot), "rate_mg_s": float(arrived_mg) / dt,
		"source_point": origin, "target_point": point(duration), "launch_m_s": velocity,
		"acceleration_m_s2": acceleration, "travel_s": duration, "flow_time_s": elapsed,
		"flux_mg_s": rates.duplicate()}
	if is_instance_valid(downstream.engine_binding):
		var pool := downstream.engine_binding
		packet.receiving_level_m = pool.global_position.y + pool.waterline_y_local()
	packet.merge(meta)
	bus.publish(&"flow_transfer", packet)
