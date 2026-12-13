extends "res://art_lab/atomic_studio/sluice/flow_fixture.gd"
## A finite headpond and a junction. With no intervention the entire
## discharge clears the broken lip. The east outlet has no source of its own.
const Reach = preload("res://world_law/capabilities/open_water_reach.gd")
const LOWER_STOCK := 1_200_000_000_000
const DOWN := Vector3.DOWN * Stream.G_M_S2

@export var headpond_m3 := 56.0
@export var head_m := 1.8
@export var opening_m2 := 0.146
@export var rise_m := 1.48
@export var acceleration_m_s2 := 1.75
@export var pool_surface_y := -2.28
@export var gate_open := true
@export var wheel_inertia := 170.0
@export var wheel_drag := 217.0
@export var blade_radius := 1.04
@export var upper_inlet: Node3D
@export var receiving_mouth: Node3D
@export var west_lip: Node3D
@export var east_lip: Node3D
@export var axle: Node3D

var supply := Pool.new()
var receiver := Pool.new()
var tail := Pool.new()
var mill_lip := Pool.new()
var headrace: Reach
var flume: Reach
var bypass: Reach
var outfall: Reach
var free_exit: Reach
var current_m_s := 0.0
var _head_fraction := 1.0
var wheel_speed := 0.0
var released := false
var _intake_coasting := false
var _initial_stock: int
var _wheel_sample := -1


func _reach(id: String, from: Pool, to: Pool, a: Vector3, b: Vector3, speed: float) -> Reach:
	return Reach.new(flow, id, from.record, to.record, a, a.direction_to(b) * speed, a.distance_to(b) / speed)


func _fall(id: String, from: Pool, lip: Vector3, initial: Vector3) -> Reach:
	var t := (initial.y + sqrt(initial.y * initial.y + 2.0 * (lip.y - pool_surface_y) * Stream.G_M_S2)) / Stream.G_M_S2
	return Reach.new(flow, id, from.record, tail.record, lip, initial, t, DOWN)


func connect_ports(inlet: Vector3, outlet: Vector3, bus: Object, context: Dictionary) -> bool:
	_bus = bus
	_meta = context
	add_child(hall)
	hall.readout_bus = bus
	for node in [source, receiver, mill_lip, tail, supply]:
		add_child(node)
	_initial_stock = roundi(headpond_m3 * Stream.WATER_MG_M3)
	var footprint := headpond_m3 / head_m
	if not supply.configure(flow, "headpond", _initial_stock, Vector2(footprint / 4.0, 4.0)) \
			or not source.configure(flow, "intake", _initial_stock, Vector2(1, 1)) \
			or not receiver.configure(flow, "millrace", _initial_stock, Vector2(1, 1)) \
			or not mill_lip.configure(flow, "mill_lip", _initial_stock, Vector2(1, 1)) \
			or not tail.configure(flow, "lower_pool", LOWER_STOCK + _initial_stock, Vector2(120, 20)):
		return false
	if not hall.ledger.issue_lot("headpond", "snowmelt", "water", _initial_stock):
		return false
	supply.global_position = upper_inlet.global_position - Vector3(footprint / 8.0, head_m, 0)
	if not hall.ledger.issue_lot("lower_pool", "backwater", "water", LOWER_STOCK):
		return false
	tail.global_position = Vector3(0, pool_surface_y - tail.waterline_y_local(), 0)
	source.global_position = inlet
	receiver.global_position = outlet
	mill_lip.global_position = east_lip.global_position
	sink = hall.ledger.open_account("extracted_heat", "thermal_J", 1_600_000_000_000_000)
	headrace = _reach("headrace", supply, source, upper_inlet.global_position, inlet, 2.15)
	bypass = _fall("spill", source, west_lip.global_position, Vector3(1.83, 0, 0))
	flume = _reach("flume", receiver, mill_lip, outlet, east_lip.global_position, 2.22)
	free_exit = _fall("free_exit", receiver, outlet, Vector3(1.9, -1.0, 0))
	outfall = _fall("outfall", mill_lip, east_lip.global_position, Vector3(0.65, -2.03, 0))
	for j in Reach.SAMPLES:
		var at := outfall.point(outfall.duration * j / Reach.SAMPLES)
		if at.distance_to(axle.global_position) <= blade_radius:
			_wheel_sample = j
			break
	aim(inlet, outlet)
	stream.catchment = tail
	if not stream.configure(source, outlet, receiver.record.world_id):
		return false
	if not stream.constrain_section(inlet, bore_radius, rise_m):
		return false
	# Establish a real upstream history before handing the scene to the player.
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in ceili((headrace.duration + bypass.duration + dt) / dt):
		_supply_step(dt)
		bypass.step(source.total_liquid_mg(), dt)
	return true


func aim(inlet: Vector3, outlet: Vector3) -> void:
	super(inlet, outlet)
	if stream.total_drawn_mg > 0:
		return
	if free_exit:
		free_exit.origin = outlet
	if stream.source_pool:
		stream.constrain_section(inlet, bore_radius, rise_m)
		flume.origin = outlet
		outfall.origin = east_lip.global_position


func _supply_step(dt: float) -> void:
	_head_fraction = float(supply.total_liquid_mg()) / _initial_stock
	var head := head_m * _head_fraction
	var q := opening_m2 * sqrt(2.0 * Stream.G_M_S2 * head) if gate_open else 0.0
	headrace.step(roundi(Stream.WATER_MG_M3 * q * dt), dt)


func _advance_wheel(dt: float) -> void:
	var torque := 0.0
	if _wheel_sample >= 0:
		var t := outfall.duration * _wheel_sample / Reach.SAMPLES
		var lever := outfall.point(t) - axle.global_position
		var impact := outfall.velocity + outfall.acceleration * t
		var relative := -lever.cross(impact).z - wheel_speed * lever.length_squared()
		torque = float(outfall.rates[_wheel_sample]) * 1.0e-6 * maxf(relative, 0.0) * 0.19
	wheel_speed = maxf(0, wheel_speed + (torque - wheel_drag * wheel_speed - 3.0) * dt / wheel_inertia)
	axle.rotation.z -= wheel_speed * dt


func release() -> void:
	if not released and not stream.closed and stream.in_flight_mg > 0:
		released = true
		feed = false
		drive = false
		stream.release_constraint(_bus, _meta)


func step(dt: float) -> void:
	stream.arrived_mg = 0
	_supply_step(dt)
	# Pressure-limited drive, with an independent brake. All unused
	# discharge, including that refused by ice, goes over the old lip.
	var target_speed := current
	if feed and source.total_liquid_mg() > 0:
		target_speed *= sqrt(_head_fraction)
	current_m_s = move_toward(current_m_s, target_speed if drive and not released else 0.0, acceleration_m_s2 * dt)
	if not stream.closed and (feed or stream.total_drawn_mg > 0):
		stream.set_drive_speed(current_m_s)
		if drive or feed:
			_intake_coasting = feed
		var accept := feed or (_intake_coasting and not drive and current_m_s > 0.0)
		stream.advance_step(source.total_liquid_mg() if accept and not released else 0, dt)
		if stream.arrived_mg > 0:
			stream.flow_helper.commit_advected_gather([], stream.target_id, stream.arrived_mg)
		var published := false
		if cool and not released and stream.in_flight_mg > 0:
			var result := stream.apply_cooling_flux(hall, sink, "extract", roundi(extraction * 1e12 * dt),
					dt, focus, reach, {}, _bus, _meta, flow.receipts, porosity)
			published = result.has("pi_cool_mean")
		if not published:
			stream.publish_step(_bus, _meta)
	bypass.step(source.total_liquid_mg(), dt)
	flume.origin = receiving_mouth.global_position
	outfall.origin = east_lip.global_position
	var caught := stream.target_point.distance_to(flume.origin) < bore_radius
	var arrived := flume.step(receiver.total_liquid_mg() if caught else 0, dt)
	free_exit.step(receiver.total_liquid_mg(), dt)
	outfall.step(arrived, dt)
	_advance_wheel(dt)
	for reach_node: Reach in [headrace, bypass, flume, outfall, free_exit]:
		reach_node.publish(_bus, _meta, dt)
