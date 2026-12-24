extends RefCounted
## Manual world-space inputs for the fitting desk. On launch each patch
## is independent of the moving subject and camera. Distances are in m.
var velocity := Vector3.ZERO
var density := 1.225
var amount := 4.0
var local_speed := 6.0
var spread := 1.0
var height := 1.16
var pulses: Array[Dictionary] = []


func cycle() -> void:
	if velocity.x == 0.0:
		velocity = Vector3.RIGHT * amount
	elif velocity.x > 0.0:
		velocity = Vector3.LEFT * amount
	else:
		velocity = Vector3.ZERO


func gust(origin: Vector3, reverse: bool) -> void:
	var direction := Vector3.LEFT if reverse else Vector3.RIGHT
	var reach := 2.0 * spread
	# A parcel of faster air translating through the room. Its amplitude
	# varies across space only. Going out of range stops adding traction.
	var drift := direction * (local_speed * 0.48)
	pulses.append({"position":origin + Vector3.UP * height - reach * direction,
			"velocity":direction * local_speed, "radius":spread,
			"drift":drift, "remaining":2.0 * reach / drift.length()})


func advance(seconds: float) -> void:
	for i in range(pulses.size() - 1, -1, -1):
		var pulse := pulses[i]
		pulse.position += pulse.drift * seconds
		pulse.remaining -= seconds
		if pulse.remaining < 0.0: pulses.remove_at(i)


func supply(field) -> void:
	field.density = density
	field.wind = velocity
	field.gusts = pulses
