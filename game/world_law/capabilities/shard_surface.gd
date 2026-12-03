extends RefCounted
## A newly mounted shard can be styled by its owning world.

static func apply(body: RigidBody3D) -> void:
	var owner := body.get_parent()
	while owner:
		if owner.has_method("apply_shard_surface"):
			owner.apply_shard_surface(body)
			return
		owner = owner.get_parent()
