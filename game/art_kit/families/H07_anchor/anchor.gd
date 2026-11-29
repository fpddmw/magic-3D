extends Node3D

# Read-only intersection of RealizedExtent with a horizontal receiver plane.
func field_reading(center: Vector3, radius: float, floor_y: float, funded: float) -> void:
	var r := sqrt(maxf(0.,radius*radius-pow(center.y-floor_y,2.)))
	var decal: Decal = $FieldNotches
	decal.global_position = Vector3(center.x,floor_y+.03,center.z)
	decal.size = Vector3(maxf(.01,2*r),.32,maxf(.01,2*r))
	decal.modulate.a = clampf(funded,0.,1.)
	decal.visible = r > 0. and funded > 0.
