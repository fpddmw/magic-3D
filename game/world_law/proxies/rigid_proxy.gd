extends RigidBody3D
## A material lot bound to Jolt. Authored sections locate contact on a compound;
## newly exposed surfaces are cut from the struck convex domain at settlement.
const Ledger = preload("res://world_law/world_ledger.gd")
const Brittle = preload("res://world_law/capabilities/brittle_response.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const Pressure = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
signal contact_committed(observation: Dictionary, partition: bool)
signal fragment_spawned(piece: RigidBody3D, section: int)

var ledger: Ledger
var record: Ledger.WorldRecord
var receipts := ChannelReceipt.TickQueue.new()
var failure_threshold := 7.
var fracture_capacity_N := 0.0
var fracture_moment_Nm := 0.0
var puncture_limit_Pa := 0.0
var _parts: Array[Dictionary]
var _seams: Array[Vector2i]
var control_grant: Ledger.RelationRecord
var _partition_pending := false
var _touching := {}
var _can_fracture := true
var _preimpact_spin := Vector3.ZERO
var _fracture_serial := 0
var _bearing := {}


static func box_part(size: Vector3, frame: Transform3D) -> Dictionary:
	var shape := BoxShape3D.new()
	shape.size = size
	var mesh := BoxMesh.new()
	mesh.size = size
	return {"shape": shape, "mesh": mesh, "frame": frame, "weight": size.x * size.y * size.z}


## For a found or manifested solid, issue its unique original lot once.
## Cut frames are local mass centers. An ordered strip defaults to i/i+1 seams.
## Panels and blocks can supply their baked adjacency as pairs of cut indices.
func register_solid(book: Ledger, id: String, origin: String, medium: String, mass_mg: int,
		cuts: Array[Dictionary], grade := 1, seams: Array[Vector2i] = []) -> bool:
	if record or cuts.is_empty() or cuts.size() > 16 or mass_mg < cuts.size() or medium.is_empty():
		return false
	for part in cuts:
		if not part.has_all(["shape", "frame", "weight"]) or not (part.shape is BoxShape3D
				or part.shape is CapsuleShape3D or part.shape is CylinderShape3D or part.shape is SphereShape3D
				or part.shape is ConvexPolygonShape3D):
			return false
		if not part.frame is Transform3D or not is_finite(part.weight) or part.weight <= 0.:
			return false
	for seam in seams:
		if seam.x == seam.y or mini(seam.x, seam.y) < 0 or maxi(seam.x, seam.y) >= cuts.size():
			return false
	var lot_id := id + "/lot"
	if not book.lot_origin(lot_id).is_empty():
		return false
	var holder := book.create_world(id, origin, self)
	if not holder:
		return false
	book.issue_lot(id, lot_id, medium, mass_mg)
	_seams = seams.duplicate()
	if _seams.is_empty():
		for i in cuts.size() - 1:
			_seams.append(Vector2i(i, i + 1))
	_bind(book, holder, cuts, mass_mg, grade, medium)
	return true


func _bind(book: Ledger, holder: Ledger.WorldRecord, cuts: Array[Dictionary], mass_mg: int, grade: int, medium: String) -> void:
	ledger = book
	record = holder
	_parts = cuts.duplicate(true)
	set_meta("world_id", record.world_id)
	set_meta("stiffness_grade", clampi(grade, 0, 2))
	record.geometry = {"carrier": "Body", "sections": cuts.size(), "seams": _seams.duplicate()}
	record.components = {"motion": "jolt", "medium_profile": medium, "structure": {"broken_edges": []}}
	record.natural_capabilities = ["rigid_contact", "brittle_response"]
	mass = mass_mg / 1000000.
	contact_monitor = true
	max_contacts_reported = 16
	continuous_cd = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = .45
	for i in _parts.size():
		_parts[i].section = _parts[i].get("section", i)
		_mount_part(_parts[i])
	_update_center()
	add_to_group("world_body")


func _mount_part(part: Dictionary) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = part.shape
	collision.transform = part.frame
	add_child(collision)
	part.collider = collision
	if part.get("mesh") is Mesh:
		var visual := MeshInstance3D.new()
		visual.mesh = part.mesh
		visual.transform = part.frame * Transform3D(part.get("mesh_basis", Basis.IDENTITY.scaled(Vector3.ONE * part.get("mesh_scale", 1.))), Vector3.ZERO)
		visual.material_override = part.get("material_override")
		add_child(visual)
		part.visual = visual
	part.radius_m = _extent(part.shape).size.length() * 0.5


func _update_center() -> void:
	var weight := 0.0
	var centroid := Vector3.ZERO
	for part in _parts:
		weight += part.weight
		centroid += part.frame.origin * part.weight
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = centroid / weight


func take_control(controller_id: String) -> bool:
	if not record or (control_grant and ledger.relation(control_grant.relation_id) == control_grant):
		return false
	var id := "%s/guides/%s" % [controller_id, record.world_id]
	var endpoints: Dictionary[String, String] = {"controller": controller_id, "body": record.world_id}
	var link := ledger.create_relation(id, endpoints, "mechanical", "kinetic", 0, [], [controller_id])
	if not link:
		return false
	control_grant = link
	record.grants.append(id)
	return true


func release_control(expected: Ledger.RelationRecord = null) -> void:
	if not control_grant or (expected and expected != control_grant):
		return
	if ledger.relation(control_grant.relation_id) == control_grant:
		ledger.remove_relation(control_grant.relation_id)
	control_grant = null


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not record or _partition_pending or freeze:
		return
	if state.get_contact_count() == 0:
		_preimpact_spin = state.angular_velocity
		_touching.clear()
		return
	var contacts := {}
	var peak := {}
	var local := {}
	var limits := _load_limits(state.step)
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i) as PhysicsBody3D
		if not body or not is_instance_valid(body):
			continue
		var receiver := ChannelReceipt.body_id(body)
		var hit := Brittle.observe(state, i, get_meta("stiffness_grade"),
			clampi(body.get_meta("stiffness_grade", 1), 0, 2), failure_threshold)
		hit.collider_id = receiver
		hit.collider_instance = body.get_instance_id()
		var other_mass := mass
		if body is RigidBody3D and not body.freeze:
			other_mass = 1.0 / (state.inverse_mass + 1.0 / body.mass)
		hit.load_N = other_mass * hit.v_n / state.step
		hit.moment = (hit.position - state.transform.origin - state.center_of_mass).cross(hit.stress_axis * hit.load_N)
		hit.section_index = _section_for_shape(hit.shape_index)
		var target_radius := Pressure.contact_radius(ledger, body, hit.other_shape_index, hit.normal)
		var own_radius := Pressure.contact_radius(ledger, self, hit.shape_index, hit.normal)
		hit.contact_radius_m = minf(target_radius, own_radius)
		var pressure_force := maxf(hit.load_N, hit.estimated_normal_impulse_Ns / state.step)
		hit.pressure_Pa = PhysicsScalesV04.contact_pressure_Pa(pressure_force, hit.contact_radius_m)
		hit.incident_linear_velocity = hit.incident_velocity - _preimpact_spin.cross(
			hit.position - state.transform.origin - state.center_of_mass)
		if not contacts.has(receiver) or hit.load_score > contacts[receiver].load_score:
			contacts[receiver] = hit
		if hit.failed and (peak.is_empty() or hit.load_N > peak.load_N):
			peak = hit
		if hit.v_n > 0.25 and hit.contact_radius_m > 0.0 and hit.section_index >= 0 and hit.pressure_Pa > limits.pressure:
			if local.is_empty() or hit.pressure_Pa > local.pressure_Pa:
				local = hit
	var combined_load := 0.0
	var combined_moment := Vector3.ZERO
	for hit: Dictionary in contacts.values():
		combined_load += hit.load_N
		combined_moment += hit.moment
	var failure := {}
	if _can_fracture and not peak.is_empty() and (combined_load > limits.load or combined_moment.length() > limits.moment):
		failure = peak.duplicate()
		failure.fracture_mode = "collapse"
	elif _can_fracture and not local.is_empty():
		failure = local.duplicate()
		failure.fracture_mode = "puncture"
	for receiver: String in contacts:
		var hit: Dictionary = contacts[receiver]
		hit.make_read_only()
		if not _touching.has(receiver) and hit.velocity_changed:
			var changes := {"velocity_changed": true}
			if hit.deflected:
				changes.deflected = true
			_contact_receipt(receiver, hit, "mechanical", changes)
			if failure.is_empty() or failure.collider_id != receiver:
				contact_committed.emit.call_deferred(hit, false)
	if not failure.is_empty():
		failure.capacity_N = limits.load
		failure.puncture_limit_Pa = limits.pressure
		failure.combined_load_N = combined_load
		failure.combined_moment_Nm = combined_moment.length()
		_partition_pending = true
		_partition.call_deferred(failure, state.transform, state.transform.origin + state.center_of_mass,
			state.linear_velocity, state.angular_velocity)
	_preimpact_spin = state.angular_velocity
	_touching = contacts


func _physics_process(dt: float) -> void:
	if not record or not freeze or not _can_fracture or _partition_pending:
		return
	_bearing = Brittle.bearing_contacts(self, ledger, _bearing, max_contacts_reported, false)
	if _bearing.is_empty():
		return
	var limits := _load_limits(dt)
	var center := to_global(center_of_mass)
	var moment := Vector3.ZERO
	var total := 0.0
	var peak := {}
	var local := {}
	for hit: Dictionary in _bearing.values():
		total += hit.impact_force_N
		moment += (hit.position - center).cross(hit.stress_axis * hit.impact_force_N)
		if peak.is_empty() or hit.impact_force_N > peak.impact_force_N:
			peak = hit
		if hit.pressure_Pa > limits.pressure and hit.contact_radius_m > 0.0 and hit.get("section_shape", -1) >= 0:
			if local.is_empty() or hit.pressure_Pa > local.pressure_Pa:
				local = hit
	var collapse: bool = total > limits.load or moment.length() > limits.moment
	var selected := peak if collapse else local
	if selected.is_empty():
		return
	var hit := selected.duplicate()
	var shape_index: int = hit.get("section_shape", -1)
	hit.merge({"fracture_mode": "collapse" if collapse else "puncture", "threshold": failure_threshold,
		"load_score": hit.impact_force_N * dt / mass, "capacity_N": limits.load, "puncture_limit_Pa": limits.pressure,
		"combined_load_N": total, "combined_moment_Nm": moment.length(), "deflected": false,
		"section_index": _section_for_shape(shape_index) if shape_index >= 0 else -1,
		"v_n": 0.0, "tangent_m_s": 0.0, "estimated_normal_impulse_Ns": 0.0,
		"stiffness_grades": [get_meta("stiffness_grade"), 1]})
	if collapse or hit.section_index >= 0:
		_partition_pending = true
		_partition.call_deferred(hit, global_transform, center, Vector3.ZERO, Vector3.ZERO)


func _section_for_shape(index: int) -> int:
	var owner := shape_owner_get_owner(shape_find_owner(index))
	for i in _parts.size():
		if _parts[i].collider == owner:
			return i
	return -1


func _load_limits(step: float) -> Dictionary:
	var capacity := fracture_capacity_N if fracture_capacity_N > 0.0 else mass * failure_threshold / step
	var lever := 0.25
	for part in _parts:
		lever = maxf(lever, (part.frame.origin - center_of_mass).length() + part.radius_m)
	return {"load": capacity, "moment": fracture_moment_Nm if fracture_moment_Nm > 0.0 else capacity * lever,
		"pressure": puncture_limit_Pa if puncture_limit_Pa > 0.0 else Brittle.puncture_limit(record.components.medium_profile)}


func _contact_receipt(receiver: String, hit: Dictionary, channel: String, changes: Dictionary) -> void:
	var id := "%s/%s/%s/%d" % [record.world_id, channel, receiver, Engine.get_physics_frames()]
	var facts := {"contact": true, "collider_id": hit.collider_id, "v_n": hit.v_n, "tangent_m_s": hit.tangent_m_s,
		"estimated_normal_impulse_Ns": hit.estimated_normal_impulse_Ns, "stiffness_grades": hit.stiffness_grades,
		"load_score": hit.load_score, "threshold": hit.threshold}
	if channel == "structure":
		for field in ["pressure_Pa", "puncture_limit_Pa", "capacity_N", "combined_load_N", "combined_moment_Nm"]:
			facts[field] = hit[field]
	var receipt := ChannelReceipt.committed(id, record.world_id, receiver,
		"brittle_response" if channel == "structure" else "rigid_contact", channel,
		{"region_key": "body", "position": hit.position, "normal": hit.normal}, facts, changes)
	receipts.enqueue(receipt)


func _extent(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		return AABB(-shape.size * 0.5, shape.size)
	return shape.get_debug_mesh().get_aabb()


func _section_masses(total_mg: int) -> Array[int]:
	var total_weight := 0.0
	for part in _parts:
		total_weight += part.weight
	var masses: Array[int] = []
	var weight := 0.0
	var moved := 0
	for i in _parts.size():
		weight += _parts[i].weight
		var boundary := total_mg if i == _parts.size() - 1 else clampi(roundi(total_mg * weight / total_weight),
			moved + 1, total_mg - (_parts.size() - i - 1))
		masses.append(boundary - moved)
		moved = boundary
	return masses


## Contiguous rectangles are one volume. Preserve the registration's per-section
## mass quotas, even when the replacement plane crosses the authored seam.
func _continuous_box() -> AABB:
	if _parts.size() < 2 or _parts.size() > 5:
		return AABB()
	var boxes: Array[AABB] = []
	var combined := AABB()
	for part in _parts:
		if not part.shape is BoxShape3D or not part.frame.basis.is_equal_approx(Basis.IDENTITY):
			return AABB()
		var bounds := _extent(part.shape as Shape3D)
		bounds.position += part.frame.origin
		for other in boxes:
			if bounds.intersection(other).get_volume() > 0.0000001:
				return AABB()
		combined = bounds if boxes.is_empty() else combined.merge(bounds)
		boxes.append(bounds)
	var covered := 0.0
	for box in boxes:
		covered += box.get_volume()
	return combined if is_equal_approx(covered, combined.get_volume()) else AABB()


func _shard_parts(shards: Array[Dictionary], parent_part: Dictionary, frame: Transform3D) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var material: Material = parent_part.get("fragment_material")
	if not material and is_instance_valid(parent_part.get("visual")):
		material = parent_part.visual.get_active_material(0)
	for shard in shards:
		shard.frame = frame.translated_local(shard.offset_local)
		shard.weight = float(shard.mass_mg)
		shard.section = parent_part.section
		shard.fragment_material = material
		shard.material_override = material
		parts.append(shard)
	return parts


func _fracture_plan(hit: Dictionary, frame: Transform3D, masses: Array[int], total: int, seed: int) -> Dictionary:
	var point: Vector3 = frame.affine_inverse() * hit.position
	var axis: Vector3 = (frame.basis.inverse() * hit.stress_axis).normalized()
	var medium: String = record.components.medium_profile
	var pieces: Array[Dictionary] = []
	var residual: Array[Dictionary] = []
	var full: bool = hit.fracture_mode == "collapse"
	var bounds := _continuous_box() if full else AABB()
	if bounds.has_volume():
		var box := BoxShape3D.new()
		box.size = bounds.size
		var cells := Partitioner.partition_shape(box, total, point - bounds.get_center(), axis,
			_parts.size(), seed, medium, [], Vector3.ONE, masses)
		if not cells.is_empty():
			for i in cells.size():
				var one: Array[Dictionary] = [cells[i]]
				pieces.append_array(_shard_parts(one, _parts[i], Transform3D(Basis.IDENTITY, bounds.get_center())))
			return {"pieces": pieces, "residual": residual, "replace": _parts.duplicate()}
	var replace: Array[Dictionary] = []
	for i in _parts.size():
		var part := _parts[i]
		var section_frame: Transform3D = part.frame
		var clip: Array = part.get("clip_planes", [])
		if not full and i != hit.section_index:
			var remainder := part.duplicate()
			remainder.weight = float(masses[i])
			residual.append(remainder)
			continue
		replace.append(part)
		var local_point: Vector3 = section_frame.affine_inverse() * point
		var local_axis := (section_frame.basis.inverse() * axis).normalized()
		if not full and (masses[i] > total * 0.55 or _parts.size() == 1):
			var opening := Partitioner.puncture_shape(part.shape, masses[i], local_point, local_axis,
				hit.contact_radius_m, seed, medium, clip)
			if opening.is_empty():
				return {}
			pieces.append_array(_shard_parts(opening.shards, part, section_frame))
			residual.append_array(_shard_parts(opening.retained, part, section_frame))
			continue
		# Put the most cuts into the struck section; every section is still
		# cut across a new plane in a full collapse.
		var count := mini(masses[i], 3 if not full or _parts.size() == 1 else 2)
		var shards := Partitioner.partition_shape(part.shape, masses[i], local_point, local_axis,
			count, seed + i, medium, clip)
		if shards.is_empty():
			return {}
		pieces.append_array(_shard_parts(shards, part, section_frame))
	return {"pieces": pieces, "residual": residual, "replace": replace}


func _partition(hit: Dictionary, parent_frame: Transform3D, center: Vector3, velocity: Vector3, spin: Vector3) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var lots: Dictionary = record.content.lot
	var total := Flow.total_mg(lots)
	var seed := hash([record.world_id, _fracture_serial, hit.section_index, hit.position])
	if total < maxi(2, _parts.size()):
		_partition_pending = false
		return
	var plan := _fracture_plan(hit, parent_frame, _section_masses(total), total, seed)
	if plan.is_empty():
		_partition_pending = false
		return
	var cuts: Array[Dictionary] = plan.pieces
	var masses: Array[int] = []
	var ids: Array[String] = []
	var released := 0
	for cut in cuts:
		masses.append(cut.mass_mg)
		released += cut.mass_mg
		var id := "%s/part/%d" % [record.world_id, ids.size()]
		while ledger.world(id) or ledger.effect(id):
			id += "/part"
		ids.append(id)
	var remaining := total - released
	if remaining > 0:
		masses.append(remaining)
	var shares := Partitioner.apportion_lots(lots, masses, total)
	var broken_edges := _broken_seams(cuts, ids)
	var pieces: Array[RigidBody3D] = []
	var partial := remaining > 0
	var retained_velocity := velocity
	var shard_velocity := velocity
	if partial and not freeze:
		# Jolt already resolved the impact on the compound. Give unstruck
		# material its share of incident motion while preserving settled momentum.
		var recovered: Vector3 = hit.incident_linear_velocity - velocity
		retained_velocity += recovered * minf(1.0, float(released) / remaining)
		shard_velocity -= (retained_velocity - velocity) * (float(remaining) / released)
	for i in cuts.size():
		var part := cuts[i]
		var frame: Transform3D = parent_frame * part.frame
		part.frame = Transform3D.IDENTITY
		var piece = get_script().new()
		var child := ledger.create_world(ids[i], "partition:" + record.world_id, piece)
		for lot: String in shares[i]:
			ledger.split_lot(record.world_id, ids[i], lot, shares[i][lot])
		var single: Array[Dictionary] = [part]
		piece._bind(ledger, child, single, masses[i], get_meta("stiffness_grade"), record.components.medium_profile)
		child.geometry.parent_section = part.section
		child.geometry.clip_planes = part.clip_planes
		child.geometry.volume_m3 = part.volume_m3
		for edge in broken_edges:
			if ids[i] in edge:
				child.components.structure.broken_edges.append(edge.duplicate())
		piece.set_meta("phase", get_meta("phase", "solid"))
		piece.receipts = receipts
		piece._can_fracture = false
		piece.physics_material_override = physics_material_override
		piece.collision_layer = collision_layer
		piece.collision_mask = collision_mask
		piece.gravity_scale = gravity_scale
		piece.linear_damp_mode = linear_damp_mode
		piece.linear_damp = linear_damp
		piece.angular_damp_mode = angular_damp_mode
		piece.angular_damp = angular_damp
		piece.transform = get_parent().global_transform.affine_inverse() * frame
		piece.linear_velocity = shard_velocity + spin.cross(frame.origin - center)
		piece.angular_velocity = spin
		pieces.append(piece)
	record.components.structure.broken_edges.append_array(broken_edges)
	if partial:
		for part: Dictionary in plan.replace:
			_unmount_part(part)
		_parts = plan.residual
		for part: Dictionary in _parts:
			if not part.has("collider"):
				_mount_part(part)
		record.geometry.sections = _parts.size()
		mass = float(remaining) / Flow.MG_PER_KG
		_update_center()
		linear_velocity = retained_velocity + spin.cross(to_global(center_of_mass) - center)
		angular_velocity = spin
	else:
		release_control()
		record.engine_binding = null
		remove_from_group("world_body")
		collision_layer = 0
		collision_mask = 0
		hide()
	for piece in pieces:
		get_parent().add_child(piece)
		preload("res://world_law/capabilities/shard_surface.gd").apply(piece)
	var changes := {"partitioned": ids, "shard_ids": ids, "broken_edges": broken_edges,
		"cavity_locus": hit.position, "stress_axis": hit.stress_axis, "irregular_seed": seed,
		"medium_profile": record.components.medium_profile, "fracture_mode": hit.fracture_mode,
		"retained_mass_mg": remaining, "released_mass_mg": released, "punctured": partial, "support_collapsed": not partial}
	_contact_receipt(record.world_id, hit, "structure", changes)
	hit.merge(changes)
	hit.make_read_only()
	contact_committed.emit(hit, true)
	for i in pieces.size():
		fragment_spawned.emit(pieces[i], cuts[i].section)
	_fracture_serial += 1
	_partition_pending = false
	if not partial:
		queue_free()


func _broken_seams(cuts: Array[Dictionary], ids: Array[String]) -> Array:
	var by_section := {}
	for i in cuts.size():
		if not by_section.has(cuts[i].section):
			by_section[cuts[i].section] = ids[i]
	var broken := []
	for seam in _seams:
		if by_section.has(seam.x) or by_section.has(seam.y):
			broken.append([by_section.get(seam.x, record.world_id), by_section.get(seam.y, record.world_id)])
	return broken


func _unmount_part(part: Dictionary) -> void:
	for key in ["collider", "visual"]:
		var node: Node = part.get(key)
		if is_instance_valid(node):
			remove_child(node)
			node.queue_free()
