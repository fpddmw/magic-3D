extends RefCounted
## Impulse exchange with a rotor. The averaged rim stands in for closely
## spaced buckets. The fluid retains the rest of its momentum.
var world_id: String
var center: Vector3
var radius: float
var breadth: float
var inertia: float
var drag: float
var axis := Vector3.BACK
var omega := 0.
var bearing: RigidBody3D
var impulse := 0.


func _init(id: String, r: float, depth: float, inertia_kg_m2: float, resistance: float) -> void:
	world_id = id
	radius = r
	breadth = depth
	inertia = inertia_kg_m2
	drag = resistance


func begin_step() -> void:
	impulse = 0.
	if is_instance_valid(bearing):
		center = bearing.global_position
		omega = bearing.angular_velocity.dot(axis)


func exchange(parcel: Dictionary, _dt: float) -> bool:
	var arm: Vector3 = parcel.position - center
	var along := arm.dot(axis)
	var radial := arm - axis * along
	var v: Vector3 = parcel.velocity
	if absf(along) > breadth * .5 or radial.length() > radius or radial.dot(v) >= 0.:
		return false
	var tangent := axis.cross(radial)
	var relative := v.dot(tangent.normalized()) - omega * tangent.length()
	var kg: float = parcel.mass_mg * 1e-6
	var delta := relative * .55 / (1. + kg * tangent.length_squared() / inertia)
	var dv := tangent.normalized() * delta
	impulse += kg * radial.cross(dv).dot(axis)
	# The paddle cheeks also arrest axial motion, dissipating part
	# of the impact in the bearing. Only the tangential part turns it.
	parcel.velocity = v - dv - .84 * v.dot(axis) * axis
	return true


func integrate(dt: float) -> void:
	omega = (omega + impulse / inertia) / (1. + dt * drag / inertia)
	omega = move_toward(omega, 0., dt * 3. / inertia)
	if is_instance_valid(bearing):
		var delta := omega - bearing.angular_velocity.dot(axis)
		bearing.apply_torque_impulse(axis * delta * inertia)
