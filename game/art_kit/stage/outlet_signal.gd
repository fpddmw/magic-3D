extends RefCounted
## One read-only envelope per consumer, bound to one emitting world object.
## The port can change between casts. Never interpolate across distinct pins.
var pose := Transform3D.IDENTITY
var launch := Vector3.ZERO
var strength := 0.
var radius := 0.
var phase := 0.
var delivered_kg := 0.
var _pin := ""
var _sample: Dictionary


func read(kind: StringName, packet: Dictionary, subject: String) -> void:
	if kind == &"flow_transfer" and packet.has("outlet_id") and packet.world_id == subject:
		_sample = packet


func advance(dt: float) -> bool:
	delivered_kg = 0.
	var target := 0.
	if not _sample.is_empty():
		if _sample.outlet_id != _pin:
			strength = 0.
			radius = 0.
			_pin = _sample.outlet_id
		pose = _sample.pose
		launch = _sample.launch_m_s
		delivered_kg = _sample.transferred_mg / 1.e6
		var flux: float = _sample.rate_mg_s / 1.e6
		target = sqrt(flux / (flux + 8.))
		radius = lerpf(radius, _sample.radius_m, 1. - exp(-dt * 38.))
		phase = fposmod(phase + dt * target * (1.4 + .66 * launch.length()), TAU * 20.)
		_sample = {}
	strength = lerpf(strength, target, 1. - exp(-dt * (30. if target > strength else 19.)))
	if target == 0. and strength < .004:
		strength = 0.
		radius = 0.
		return false
	return true


## The carrier is authored with its long axis along Y, sockets emit along -Z.
func frame() -> Basis:
	return pose.basis * Basis(Vector3.RIGHT, -.5 * PI)


func size() -> Vector3:
	var r := sqrt(maxf(0., radius))
	var opening := smoothstep(0., .75, strength)
	var broad := (.105 + 2.86 * r) * (.32 + .68 * opening)
	return Vector3(broad, (.14 + 1.97 * r) * (.51 + .49 * sqrt(strength)), broad)
