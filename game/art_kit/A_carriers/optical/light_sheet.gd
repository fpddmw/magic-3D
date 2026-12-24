extends "res://art_kit/A_carriers/hydric/part.gd"
## One finite plane from HallWorld.optical. A blank in the ornament is not
## an aperture in the attenuation layer. No flight outlet or receipt drain.


func observe(layer: Dictionary) -> void:
	if layer.is_empty() or layer.get("volumetric",false):
		hide()
		return
	var radius: float = layer.radius
	var normal: Vector3 = layer.normal.normalized()
	if radius <= 0. or normal.is_zero_approx():
		hide()
		return
	var up := Vector3.RIGHT if absf(normal.y) > .999 else Vector3.UP
	var x := up.cross(normal).normalized()
	var frame := Basis(x, normal, x.cross(normal))
	global_transform = Transform3D(frame.scaled(Vector3.ONE * (2.*radius)),layer.center)
	paint.set_shader_parameter("transmission",layer.transmission)
	paint.set_shader_parameter("light_level",layer.light_level)
	visible = layer.transmission < 1. or layer.light_level > 0.
