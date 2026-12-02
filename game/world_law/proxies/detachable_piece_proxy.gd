class_name DetachablePieceProxy
extends Node3D
## An intact collider owns the lot until an overload releases it into Jolt.

const WorldLedger = preload("res://world_law/world_ledger.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const CAPABILITY := "structural_detachment"

var binding: StructuralBinding
var record: WorldLedger.WorldRecord
var static_body: StaticBody3D
var shard_bodies: Array[RigidBody3D] = []
var cavity_body: StaticBody3D
var ceiling_mounted := false
var _ledger: WorldLedger
var _queue: ChannelReceipt.TickQueue


func configure(ledger: WorldLedger, queue: ChannelReceipt.TickQueue, piece_id: String,
		tier: String, size_m: Vector3, mass_mg: int, medium_profile := "rock") -> bool:
	if record or not ledger or not queue or piece_id.is_empty() or medium_profile.is_empty():
		return false
	if not PhysicsScalesV04.STRUCTURAL_TIERS.has(tier) or mass_mg <= 0:
		return false
	if not size_m.is_finite() or size_m[size_m.min_axis_index()] <= 0.0:
		return false
	var lot_id := piece_id + "/lot"
	if not ledger.lot_origin(lot_id).is_empty():
		return false
	record = ledger.create_world(piece_id, "world")
	if not record:
		return false
	ledger.issue_lot(piece_id, lot_id, medium_profile, mass_mg)
	_ledger = ledger
	_queue = queue
	binding = StructuralBinding.new(tier)
	record.geometry = {"carrier": "Body", "size_m": size_m}
	record.components = {"structural_binding": binding, "medium_profile": medium_profile}
	record.natural_capabilities = ["structural_binding"]

	static_body = StaticBody3D.new()
	static_body.name = "AttachedBody"
	static_body.set_meta("world_id", piece_id)
	var box := BoxShape3D.new()
	box.size = size_m
	var collider := CollisionShape3D.new()
	collider.shape = box
	static_body.add_child(collider)
	var box_mesh := BoxMesh.new()
	box_mesh.size = size_m
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("8a6a4e") if medium_profile == "wood" else Color("827f7b")
	var visual := MeshInstance3D.new()
	visual.mesh = box_mesh
	visual.material_override = material
	static_body.add_child(visual)
	record.engine_binding = static_body
	add_child(static_body)
	return true


func record_thermal_state(new_temp_K: float) -> void:
	if binding:
		binding.record_thermal_state(new_temp_K)


## A load is a force sample for one physics tick. Only its excess over the
## attachment's limit is delivered as impulse. Callers choose the load mode.
func apply_structural_load(force_vec: Vector3, mode: String, contact_radius_m := 0.25,
		source_id := "world", locus_world := Vector3.INF, seed_val: Variant = null) -> Dictionary:
	if not binding or not is_inside_tree():
		return {"detached": false, "error": "inactive_piece"}
	if binding.detached:
		return {"detached": true, "shard_ids": binding.shard_ids.duplicate()}
	var force_N := force_vec.length()
	if not is_finite(force_N) or source_id.is_empty() or (seed_val != null and not seed_val is int):
		return {"detached": false, "error": "invalid_load"}
	if locus_world != Vector3.INF and not locus_world.is_finite():
		return {"detached": false, "error": "invalid_contact_locus"}
	var load := force_N
	var threshold: float
	match mode:
		"tensile":
			threshold = binding.effective_tensile_N()
		"shear":
			threshold = binding.effective_shear_N()
		"puncture":
			if not is_finite(contact_radius_m) or contact_radius_m < 0.0:
				return {"detached": false, "error": "invalid_contact_radius"}
			load = PhysicsScalesV04.contact_pressure_Pa(force_N, contact_radius_m)
			threshold = binding.effective_puncture_Pa()
		_:
			return {"detached": false, "error": "invalid_mode"}
	var result := {"detached": false, "load_ratio": 0.0, "threshold": threshold}
	if threshold > 0.0:
		result.load_ratio = load / threshold
	elif load > 0.0:
		result.load_ratio = INF
	if load <= threshold:
		return result
	# The overload fraction also converts excess pressure back to excess force.
	var impulse := force_vec * ((1.0 - threshold / load) / Engine.physics_ticks_per_second)
	var seed: int = hash([record.world_id, source_id]) if seed_val == null else seed_val
	return _detach(force_vec, impulse, mode, source_id, locus_world, seed, result)


func _detach(force: Vector3, impulse: Vector3, mode: String, source_id: String,
		locus_world: Vector3, seed: int, result: Dictionary) -> Dictionary:
	var initial_pose := static_body.global_transform
	var size: Vector3 = record.geometry.size_m
	var local_force := (initial_pose.basis.inverse() * force).normalized()
	if locus_world == Vector3.INF:
		# Callers without point contacts load the face upstream of the force.
		var incoming := local_force.abs() / size
		locus_world = initial_pose * (-local_force * (0.5 / incoming[incoming.max_axis_index()]))
	var rim := _cavity_outline(size, local_force, seed)
	var count := binding.fracture_shard_count(record.components.medium_profile)
	var mesh := _cavity_mesh(rim)
	var outcome := Partitioner.shatter_body(_ledger, _queue, record, force, locus_world, count, seed, {
		"capability": CAPABILITY, "source_id": source_id, "impulse_Ns": impulse, "shard_parent": get_parent(),
		"facts": {"source_id": source_id, "mode": mode, "load_ratio": result.load_ratio,
			"thermal_weakening": binding.weakening_factor},
		"changes": {"cavity_locus": initial_pose.origin, "tier": binding.tier, "size_m": size,
			"weakening_factor": binding.weakening_factor, "cavity_outline_local": rim.inner},
		"after_retire": _install_cavity.bind(mesh, static_body.collision_layer, static_body.collision_mask),
	})
	if outcome.has("error"):
		result.error = outcome.error
		return result
	shard_bodies = outcome.bodies
	binding.shard_ids = outcome.shard_ids
	binding.detached = true
	result.detached = true
	result.shard_ids = binding.shard_ids.duplicate()
	return result


## The collar is the surrounding host, outside the released box footprint.
## The box's entire mass is in the shards, including the material at its foot.
func _cavity_outline(size: Vector3, stress: Vector3, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var half := size * 0.5
	var corners := [Vector3(-half.x, 0, -half.z), Vector3(half.x, 0, -half.z),
		Vector3(half.x, 0, half.z), Vector3(-half.x, 0, half.z)]
	var side := -1.0 if ceiling_mounted else 1.0
	var footprint := minf(size.x, size.z)
	var width := clampf(footprint * 0.20, 0.018, 0.14)
	# Flush plates open into a recess below the bed. A raised collar would
	# penetrate adjacent plates which share the same surface level.
	var recess := width if size.y < footprint * 0.30 else 0.0
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	for edge in corners.size():
		var start: Vector3 = corners[edge]
		var end: Vector3 = corners[(edge + 1) % corners.size()]
		var outward := Vector3.UP.cross((end - start).normalized())
		for tooth in 4:
			var point := start.lerp(end, float(tooth) / 4.0)
			var radial := outward
			if tooth == 0:
				radial = Vector3(signf(start.x), 0, signf(start.z))
			var reach := clampf(rng.randf_range(0.10, 0.66) + 0.09 * stress.dot(outward), 0.05, 0.80)
			point.y = -side * (half.y + recess)
			inner.append(point + radial * width * reach + Vector3.UP * side * width * rng.randf_range(0.14, 0.60))
			outer.append(point + radial * width + Vector3.UP * side * width * 0.13)
	return {"inner": inner, "outer": outer, "depth": side * width * 0.9}


func _cavity_mesh(rim: Dictionary) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var inner: PackedVector3Array = rim.inner
	var outer: PackedVector3Array = rim.outer
	var depth := Vector3.DOWN * float(rim.depth)
	for i in inner.size():
		var j := (i + 1) % inner.size()
		for quad in [[inner[i], inner[j], outer[j], outer[i]],
				[inner[j], inner[i], inner[i] + depth, inner[j] + depth],
				[outer[i], outer[j], outer[j] + depth, outer[i] + depth]]:
			var order := [0, 1, 2, 0, 2, 3] if not ceiling_mounted else [0, 2, 1, 0, 3, 2]
			for index in order:
				surface.add_vertex(quad[index])
	surface.generate_normals()
	return surface.commit()


func _install_cavity(mesh: ArrayMesh, layer: int, mask: int) -> void:
	cavity_body = StaticBody3D.new()
	cavity_body.name = "FracturedHostRim"
	cavity_body.transform = static_body.transform
	cavity_body.collision_layer = layer
	cavity_body.collision_mask = mask
	var collision := CollisionShape3D.new()
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	collision.shape = shape
	cavity_body.add_child(collision)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("605044") if record.components.medium_profile == "wood" else Color("4c4b49")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	visual.material_override = material
	cavity_body.add_child(visual)
	add_child(cavity_body)
