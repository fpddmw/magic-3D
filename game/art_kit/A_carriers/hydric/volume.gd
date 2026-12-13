extends "res://art_kit/A_carriers/hydric/part.gd"
## Volume-normalised Blender meshes. Rotating bodies use the integrated
## material frame. A bed-mounted solid grows from its base, independently.
@export var rooted := false


func read(kind: StringName, p: Dictionary) -> void:
	if kind != &"phase_fraction" or p.get("world_id") != subject or not p.has("solid_m3"):
		return
	var v: float = p.solid_m3 if rooted else p.solid_m3 + p.liquid_m3
	visible = v > 0.
	if not visible:
		return
	var size := pow(v, 1. / 3.)
	var equator := 1. if rooted else 1. + .14 * (1. - exp(-.16 * absf(p.angular_speed_rad_s)))
	global_transform = Transform3D(Basis(Vector3.UP, 0. if rooted else p.angle_rad).scaled(
		Vector3(equator, 1. / (equator * equator), equator) * size), p.bed)
	paint.set_shader_parameter("linear_scale", size)
	paint.set_shader_parameter("solid_fraction", p.solid_m3 / v)
	paint.set_shader_parameter("spin", p.angular_speed_rad_s)
