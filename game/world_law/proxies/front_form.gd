extends RefCounted
## Local geometry shared by the F03 flight providers. Metres, +X from left to right.
var pose := Transform3D.IDENTITY
var heading := Vector3.FORWARD
var distance := 0.
var speed: float
var limit: float
var half_width: float
var arc_mix: float
var bank: float


func configure(_arena, law: Dictionary, max_distance: float) -> void:
	distance = 0.
	speed = maxf(.01, law.speed_m_s)
	limit = clampf(law.get("range_m", max_distance), 0., max_distance)
	half_width = clampf(law.get("width_m", 1.), .2, 7.) * .5
	arc_mix = inverse_lerp(45., 160., clampf(law.get("span_deg", 45.), 45., 160.))
	bank = deg_to_rad(law.get("roll_deg", law.get("bank_deg", 0.)))


func attach(socket: Transform3D) -> void:
	var flight_basis := socket.basis.orthonormalized()
	heading = -flight_basis.z
	pose = Transform3D(flight_basis * Basis(Vector3.FORWARD, bank), socket.origin)


func edge(s: float, angle: float) -> Vector3:
	var theta := (2. * s - 1.) * angle
	return Vector3(sin(theta), 0., cos(angle) - cos(theta)) / sin(angle)


func arc_point(s: float) -> Vector3:
	return half_width * edge(s, deg_to_rad(22.5)).lerp(edge(s, deg_to_rad(80.)), arc_mix)
