extends "res://art_lab/atomic_studio/sluice/water_fixture.gd"
## Bench wiring. The channel owns the fluxes, the rotor owns its motion.
const Reach = preload("res://world_law/capabilities/shallow_reach.gd")
const Rotor = preload("res://world_law/capabilities/paddle_load.gd")
@export var waypoints: Array[Node3D]
@export var free_start: Marker3D
@export var free_end: Marker3D
@export var outlet: Node3D
@export var axle: RigidBody3D
@export var shutter: Node3D
@export var sill_m := .12
@export var lift_m := .425
@export var withdrawal_radius_m := .82
@export_range(.1, 500., .1, "suffix:m³") var volume := 60.
@export var head_m := 1.55
@export var gate_area := .135
@export var gate_speed := 1.75
@export var discharge_factor := .42
@export var prior_flow_s := 4.25
@export var wheel_radius := 1.064
@export var wheel_width := .77
@export var axle_drag := 155.
@export var breadth := 1.04
@export var side_limit_m := .277
@export var pool_y := -2.27
@export var guided := false
@export var opening := 1.0
@export var wind_m_s := 2.4
var sink_pool := Pool.new()
var gap := Vector2i.ZERO
var water: Reach
var wheel: Rotor
var _origin: Vector3
var gate_lift := 1.
var _stock := 0
var _moved := Vector3.ZERO
var _withdrawal := Vector3.INF
var _spacing := .18


func connect_ports(_a: Vector3, _b: Vector3, bus: Object, context: Dictionary) -> bool:
	if waypoints.size() < 3 or head_m <= 0. or breadth <= 0. or not outlet or not axle:
		return false
	if waypoints.find(free_start) < 0 or waypoints.find(free_end) <= waypoints.find(free_start):
		return false
	_bus = bus
	_meta = context
	add_child(hall)
	hall.readout_bus = bus
	add_child(source)
	add_child(sink_pool)
	_stock = roundi(volume * Stream.WATER_MG_M3)
	if (
		not source.configure(flow, "source", _stock, Vector2(volume / head_m / 4, 4))
		or not sink_pool.configure(flow, "basin", _stock + 1200000000000, Vector2(120, 20))
	):
		return false
	if (
		not hall.ledger.issue_lot("source", "snowmelt", "water", _stock)
		or not hall.ledger.issue_lot("basin", "tailwater", "water", 1200000000000)
	):
		return false
	source.global_position = waypoints[0].global_position
	sink_pool.global_position = Vector3.UP * (pool_y - sink_pool.waterline_y_local())
	_origin = outlet.global_position
	var edges := PackedVector3Array()
	var profiles := PackedVector3Array()
	var profile := Vector3(INF, INF, 0.)
	for i in waypoints.size() - 1:
		profile = waypoints[i].get_meta(&"banks_m", profile)
		var a := waypoints[i].global_position
		var b := waypoints[i + 1].global_position
		var n := maxi(1, roundi(a.distance_to(b) / _spacing))
		if waypoints[i] == free_start:
			gap.x = edges.size()
		if waypoints[i] == free_end:
			gap.y = edges.size()
		for j in n:
			profiles.append(profile)
			edges.append(a.lerp(b, float(j) / n))
	edges.append(waypoints.back().global_position)
	water = Reach.new(flow, "course", source.record, sink_pool.record, edges[0], Vector3.ZERO, 0.)
	water.survey(edges, breadth)
	for i in profiles.size():
		var c := water.bed[i]
		c.banks = Vector2(profiles[i].x, profiles[i].y)
		c.coping_width = profiles[i].z
	wheel = Rotor.new("rotor", wheel_radius, wheel_width, axle.inertia.z, axle_drag)
	wheel.center = axle.global_position
	hall.ledger.create_world(wheel.world_id, "rotor", axle)
	water.loads.append(wheel)
	center = free_start.global_position.lerp(free_end.global_position, .5)
	_set_support()
	var dt := 1. / Engine.physics_ticks_per_second
	gate_lift = opening
	water.wind_m_s = wind_m_s
	for i in ceili(prior_flow_s / dt):
		_supply(dt)
		water.step(_offered(dt), dt)
	axle.angular_velocity = wheel.axis * wheel.omega
	wheel.bearing = axle
	return true


func _supply(dt: float) -> void:
	gate_lift = move_toward(gate_lift, opening, dt * gate_speed)
	if shutter:
		shutter.position.y = sill_m + lift_m * gate_lift


func _offered(dt: float) -> int:
	var head := head_m * float(source.total_liquid_mg()) / _stock
	var v := sqrt(2. * Stream.G_M_S2 * head)
	water.throat_m_s = discharge_factor * v
	return roundi(gate_lift * gate_area * v * dt * Stream.WATER_MG_M3)


func _set_support() -> void:
	water.set_support(gap, guided, side_limit_m, _withdrawal, withdrawal_radius_m)


func interrupt_at(at: Vector3) -> void:
	_withdrawal = at


func resist_near(at: Vector3) -> void:
	water.resistance_at = at


func drop_leaf() -> bool:
	return water.seed_tracer(.72, .27)


func step(dt: float) -> void:
	_set_support()
	_supply(dt)
	water.wind_m_s = wind_m_s
	var offset := outlet.global_position - _origin
	if not offset.is_equal_approx(_moved):
		water.translate_range(gap.y, water.bed.size() - gap.y, offset - _moved)
		_moved = offset
	water.step(_offered(dt), dt)
	water.publish(_bus, _meta, dt)
