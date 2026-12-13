extends "res://art_kit/A_carriers/hydric/part.gd"
## An open load diagram attached to the reaction plane of a supported body.
func read(kind: StringName, p: Dictionary) -> void:
	if kind != &"support_pressure" or p.get("world_id") != subject:
		return
	visible = p.active and p.get("reaction_N", 0.) > 0. and p.get("contact_radius_m", 0.) > 0.
	if not visible:
		return
	var up: Vector3 = p.normal
	var tangent := up.cross(Vector3.FORWARD if absf(up.z) < .95 else Vector3.RIGHT).normalized()
	var basis_at_load := Basis(tangent, up, tangent.cross(up))
	global_transform = Transform3D(basis_at_load.scaled(Vector3.ONE * p.contact_radius_m), p.contact_point)
	paint.set_shader_parameter("pressure", clampf(p.pressure_ratio, 0., 1.))
