extends RefCounted
## Dispatch a measured contact through the registered world's physical ports.
const Ledger = preload("res://world_law/world_ledger.gd")


static func settle(book: Ledger, queue: ChannelReceipt.TickQueue, body: PhysicsBody3D,
		impulse: Vector3, point: Vector3, radius: float, source: String, serial: String,
		mode := "puncture", engine_settled := false, dt := 0.0) -> bool:
	if not is_instance_valid(body) or not impulse.is_finite() or impulse.is_zero_approx():
		return false
	var record := book.record_for_body(body)
	var id := record.world_id if record else ChannelReceipt.body_id(body)
	var binding: Node3D
	if record and is_instance_valid(record.engine_binding):
		var candidate := record.engine_binding
		if candidate == body or candidate.is_ancestor_of(body):
			binding = candidate
		elif body.is_ancestor_of(candidate):
			binding = candidate
		if binding == body and not binding.has_method("apply_structural_load") and not binding.has_method("apply_world_impulse"):
			var parent := body.get_parent()
			if parent is Node3D and parent.has_method("apply_structural_load"):
				binding = parent
	var changes := {}
	var can_fracture := not binding is RigidBody3D or (binding as RigidBody3D).freeze
	if is_instance_valid(binding) and can_fracture and binding.has_method("apply_structural_load"):
		var step := dt if dt > 0.0 else 1.0 / Engine.physics_ticks_per_second
		var result: Variant = binding.apply_structural_load(impulse / step, mode, radius, source, point)
		changes = {"structural_load_N": impulse / step, "result": result}
	elif is_instance_valid(binding) and binding.has_method("apply_world_impulse"):
		# Jolt has already moved a contacted rigid body. The gameplay port
		# still receives its measured load for poise and contact response.
		var drive := Vector3.ZERO if engine_settled and body is RigidBody3D else impulse
		binding.apply_world_impulse(drive, point, impulse.length())
		changes = {"applied_impulse_Ns": drive, "contact_impulse_Ns": impulse}
	elif not engine_settled and body is RigidBody3D and not body.freeze:
		body.apply_impulse(impulse, point - body.global_position)
		return true
	if changes.is_empty():
		return false
	if queue:
		queue.enqueue(ChannelReceipt.committed(source + "/contact/" + serial, source, id,
			"world_contact", "mechanical", {"position": point, "contact_radius_m": radius},
			{"engine_settled": engine_settled, "mode": mode}, changes))
	return true
