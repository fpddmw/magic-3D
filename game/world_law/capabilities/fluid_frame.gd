extends RefCounted
## Rigid frame over a physical step. Both a moving boundary and a mouth
## need the velocity of a point, not just the translation of the origin.
var pose := Transform3D.IDENTITY
var previous := Transform3D.IDENTITY
var linear := Vector3.ZERO
var angular := Vector3.ZERO
var _started := false


## A discontinuity establishes a fresh reference without a sweep or impulse.
func sample(now: Transform3D, dt: float, max_speed: float, max_turn: float, continuous := true) -> bool:
	linear = Vector3.ZERO
	angular = Vector3.ZERO
	previous = pose
	pose = now
	var first := not _started
	_started = true
	if first or not continuous:
		previous = now
		return first
	var rotation := (now.basis * previous.basis.transposed()).get_rotation_quaternion()
	if rotation.w < 0.: rotation = -rotation
	var angle := rotation.get_angle()
	if dt <= 0. or now.origin.distance_to(previous.origin) > dt * max_speed or angle > dt * max_turn:
		previous = now
		return false
	linear = (now.origin - previous.origin) / dt
	if not is_zero_approx(angle):
		angular = rotation.get_axis() * (angle / dt)
	return true


func at(fraction: float) -> Transform3D:
	return previous.interpolate_with(pose, clampf(fraction, 0., 1.))


func velocity_at(offset: Vector3) -> Vector3:
	return linear + angular.cross(offset)
