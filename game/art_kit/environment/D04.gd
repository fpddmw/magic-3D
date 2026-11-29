extends RefCounted

var amplitude := 0.

func kick(weight: float) -> void:
	amplitude = maxf(amplitude, weight)

func sample(camera: Camera3D, time: float, dt: float) -> void:
	camera.h_offset = amplitude * sin(time * 89.)
	camera.v_offset = amplitude * cos(time * 73.)
	amplitude *= exp(-dt * 13.)
