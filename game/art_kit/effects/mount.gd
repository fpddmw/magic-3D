extends RefCounted


# Same PackedScene/params convention as the F01 hall. Set properties before _ready.
static func attach(
	parent: Node3D, config: Dictionary, local_pose := Transform3D.IDENTITY
) -> Node3D:
	var scene: PackedScene = config.scene if config.scene is PackedScene else load(config.scene)
	var atom: Node3D = scene.instantiate()
	for key in config.get("params", {}):
		var value = config.params[key]
		assert(key in atom)
		atom.set(key, load(value) if value is String and value.begins_with("res://") else value)
	atom.transform = local_pose
	parent.add_child(atom)
	return atom


static func at_contact(
	parent: Node3D, config: Dictionary, point: Vector3, normal: Vector3
) -> Node3D:
	var basis := Basis(Quaternion(Vector3.UP, normal.normalized()))
	var pose := Transform3D(basis, point + normal * config.get("offset_m", 0.))
	return attach(parent, config, parent.global_transform.affine_inverse() * pose)
