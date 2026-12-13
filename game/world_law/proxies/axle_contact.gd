extends RigidBody3D
## The broad contact envelope of a rotor, about its local Z axle.
## Jolt receives the water torque and also resolves ordinary body impacts.
func _ready() -> void:
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null:
			continue
		var collision := CollisionShape3D.new()
		collision.shape = piece.mesh.create_convex_shape(true, false)
		collision.transform = global_transform.affine_inverse() * piece.global_transform
		add_child(collision)
