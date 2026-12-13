extends Node3D


## Opt-in collision for static architectural modules. Keep each mesh's own
## transform so an authored bend, lip or rebate also exists to rigid bodies.
func _ready() -> void:
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null:
			continue
		var shape := CollisionShape3D.new()
		shape.shape = piece.mesh.create_trimesh_shape()
		var solid := StaticBody3D.new()
		solid.add_child(shape)
		piece.add_child(solid)
