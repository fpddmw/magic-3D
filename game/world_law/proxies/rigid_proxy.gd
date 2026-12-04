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
var _establishment := {}
var _last_partition_pieces: Array[RigidBody3D] = []
var pre_cut_visibility_toggles := 0


static func default_density_mg_m3(medium: String) -> float:
	match medium:
		"ice": return 917_000_000.0
		"wood": return 700_000_000.0
		"metal": return 7_800_000_000.0
	return 2_600_000_000.0


static func _axis_basis(axis: Vector3) -> Basis:
	var up := axis.normalized()
	if up.is_zero_approx():
		up = Vector3.UP
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := up.cross(ref).normalized()
	var z_axis := x_axis.cross(up).normalized()
	return Basis(x_axis, up, z_axis)


static func _compute_box_inertia(mass_kg: float, size_m: Vector3, part_basis: Basis) -> Vector3:
	if mass_kg <= 0.0:
		return Vector3(1.0e-6, 1.0e-6, 1.0e-6)
	var ix := (1.0 / 12.0) * mass_kg * (size_m.y * size_m.y + size_m.z * size_m.z)
	var iy := (1.0 / 12.0) * mass_kg * (size_m.x * size_m.x + size_m.z * size_m.z)
	var iz := (1.0 / 12.0) * mass_kg * (size_m.x * size_m.x + size_m.y * size_m.y)
	var diag := Vector3(maxf(1.0e-6, ix), maxf(1.0e-6, iy), maxf(1.0e-6, iz))
	var bx := part_basis.x.abs()
	var by := part_basis.y.abs()
	var bz := part_basis.z.abs()
	return Vector3(
		bx.x * bx.x * diag.x + by.x * by.x * diag.y + bz.x * bz.x * diag.z,
		bx.y * bx.y * diag.x + by.y * by.y * diag.y + bz.y * bz.y * diag.z,
		bx.z * bx.z * diag.x + by.z * by.z * diag.y + bz.z * bz.z * diag.z
	)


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
	_last_partition_pieces = pieces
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


## Begin a continuous solid accretion envelope (GS1-WL).
## Never pre-slices hidden chunks: maintains a single continuous convex/box hull
## whose mass, center_of_mass, inertia, and collider update synchronously each step.
func begin_continuous_establishment(book: Ledger, id: String, origin: String, medium: String,
		config: Dictionary) -> bool:
	if record or not book or id.is_empty() or origin.is_empty() or medium.is_empty():
		return false
	var provenance: String = config.get("provenance_mode", "advected_gather")
	if provenance not in ["advected_gather", "arcane_creation"]:
		return false
	var anchor_mode: String = config.get("anchor_mode", "ground_rooted")
	if anchor_mode not in ["ground_rooted", "airborne_custody"]:
		return false
	var cross: Vector2 = config.get("cross_section_m", Vector2(0.36, 0.36))
	var max_len := float(config.get("max_length_m", 2.0))
	var axis: Vector3 = config.get("growth_axis_local", Vector3.UP)
	if not cross.is_finite() or cross.x <= 0.0 or cross.y <= 0.0 or not is_finite(max_len) or max_len <= 0.0 \
			or not axis.is_finite() or axis.is_zero_approx():
		return false
	var holder := book.create_world(id, origin, self)
	if not holder:
		return false
	var axis_norm := axis.normalized()
	var part_basis := _axis_basis(axis_norm)
	var init_size := Vector3(cross.x, 0.001, cross.y)
	var single := box_part(init_size, Transform3D(part_basis, Vector3.ZERO))
	if config.get("material_override") is Material:
		single.material_override = config.material_override
		single.fragment_material = config.material_override
	_seams.clear()
	var cuts: Array[Dictionary] = [single]
	_bind(book, holder, cuts, 1, int(config.get("grade", 1)), medium)
	_parts[0].collider.disabled = true
	if is_instance_valid(_parts[0].get("visual")):
		_parts[0].visual.hide()
	freeze = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = Vector3(1.0e-6, 1.0e-6, 1.0e-6)
	_establishment = {
		"active": true,
		"provenance_mode": provenance,
		"anchor_mode": anchor_mode,
		"growth_axis_local": axis_norm,
		"part_basis": part_basis,
		"cross_section_m": cross,
		"max_length_m": max_len,
		"current_length_m": 0.0,
		"density_mg_m3": float(config.get("density_mg_m3", default_density_mg_m3(medium))),
		"established_mass_mg": 0,
		"source_deducted_mg": 0,
		"source_ids": Array(config.get("source_ids", [])),
		"flow_helper": config.get("flow_helper"),
		"creation_account_id": String(config.get("creation_account_id", "")),
		"micro_per_mg": maxi(1, int(config.get("micro_per_mg", 1))),
		"headroom_blocked": false,
		"source_exhausted": false,
		"blocker_id": "",
		"step_serial": 0,
	}
	record.geometry.merge({
		"continuous_establishment": true,
		"provenance_mode": provenance,
		"anchor_mode": anchor_mode,
		"cross_section_m": cross,
		"max_length_m": max_len,
	}, true)
	return true


func established_mass_mg() -> int:
	if not _establishment.is_empty():
		return int(_establishment.get("established_mass_mg", 0))
	return Flow.total_mg(record.content.lot) if record else 0


func establishment_snapshot() -> Dictionary:
	if not record or _establishment.is_empty():
		return {}
	var length_m := float(_establishment.current_length_m)
	var cross: Vector2 = _establishment.cross_section_m
	var axis: Vector3 = _establishment.growth_axis_local
	var size_m := Vector3(cross.x, length_m, cross.y)
	var env_aabb := collider_local_aabb()
	return {
		"world_id": record.world_id,
		"world_generation": ledger.current_world_generation(record.world_id) if ledger else 1,
		"medium": String(record.components.get("medium_profile", "ice")),
		"provenance_mode": String(_establishment.provenance_mode),
		"anchor_mode": String(_establishment.anchor_mode),
		"active": bool(_establishment.active),
		"mass_mg": int(_establishment.established_mass_mg),
		"source_deducted_mg": int(_establishment.source_deducted_mg),
		"length_m": length_m,
		"max_length_m": float(_establishment.max_length_m),
		"size_m": size_m,
		"growth_axis": (global_basis * axis).normalized() if is_inside_tree() else axis,
		"base_position": global_position if is_inside_tree() else position,
		"pose": global_transform if is_inside_tree() else transform,
		"envelope_min": env_aabb.position,
		"envelope_max": env_aabb.end,
		"center_of_mass": center_of_mass,
		"inertia": inertia,
		"headroom_blocked": bool(_establishment.headroom_blocked),
		"source_exhausted": bool(_establishment.source_exhausted),
		"blocker_id": String(_establishment.blocker_id),
		"pre_cut_visibility_toggles": pre_cut_visibility_toggles,
		"part_count": _parts.size(),
	}


func collider_local_aabb() -> AABB:
	if _parts.is_empty() or _establishment.get("established_mass_mg", 1) <= 0:
		return AABB(Vector3.ZERO, Vector3.ZERO)
	var shape_box := _parts[0].shape as BoxShape3D
	if not shape_box:
		return _extent(_parts[0].shape)
	var frame: Transform3D = _parts[0].frame
	var half := shape_box.size * 0.5
	var first := true
	var bounds := AABB()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var pt := frame * Vector3(half.x * sx, half.y * sy, half.z * sz)
				if first:
					bounds = AABB(pt, Vector3.ZERO)
					first = false
				else:
					bounds = bounds.expand(pt)
	return bounds


## Advance continuous establishment by up to requested_mg, enforcing overhead/forward
## headroom clearance (J08) and exact source-pool or paid-creation caps.
func step_continuous_establishment(requested_mg: int, operation_prefix := "",
		readout_bus: Object = null, readout_meta: Dictionary = {}) -> Dictionary:
	if not record or _establishment.is_empty() or not _establishment.get("active", false) or requested_mg <= 0:
		return establishment_snapshot()
	_establishment.step_serial = int(_establishment.step_serial) + 1
	var cross: Vector2 = _establishment.cross_section_m
	var area := cross.x * cross.y
	var rho := float(_establishment.density_mg_m3)
	var cur_mg := int(_establishment.established_mass_mg)
	var cur_len := float(_establishment.current_length_m)
	var max_len := float(_establishment.max_length_m)
	var target_len := minf(max_len, float(cur_mg + requested_mg) / (rho * area))

	# Headroom / obstacle clearance check along growth_axis (e.g. J08 overhead stone slab).
	var axis_local: Vector3 = _establishment.growth_axis_local
	var part_basis: Basis = _establishment.part_basis
	if is_inside_tree() and get_world_3d() and target_len > cur_len + 1.0e-6:
		var space := get_world_3d().direct_space_state
		var excluded: Array[RID] = [get_rid()]
		for src_id in _establishment.source_ids:
			var src_rec := ledger.world(String(src_id))
			if src_rec and is_instance_valid(src_rec.engine_binding) and src_rec.engine_binding is CollisionObject3D:
				excluded.append((src_rec.engine_binding as CollisionObject3D).get_rid())
		var offsets := [
			Vector3.ZERO,
			part_basis.x * (cross.x * 0.42) + part_basis.z * (cross.y * 0.42),
			-part_basis.x * (cross.x * 0.42) + part_basis.z * (cross.y * 0.42),
			part_basis.x * (cross.x * 0.42) - part_basis.z * (cross.y * 0.42),
			-part_basis.x * (cross.x * 0.42) - part_basis.z * (cross.y * 0.42),
		]
		var start_along := maxf(0.002, cur_len - 0.002)
		var allowed_len := target_len
		var hit_blocker := ""
		for lateral: Vector3 in offsets:
			var from_w := to_global(lateral + axis_local * start_along)
			var to_w := to_global(lateral + axis_local * target_len)
			var ray := PhysicsRayQueryParameters3D.create(from_w, to_w)
			ray.exclude = excluded
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				var hit_local := to_local(hit.position)
				var clear_d := clampf(hit_local.dot(axis_local), cur_len, target_len)
				if clear_d < allowed_len:
					allowed_len = clear_d
					hit_blocker = ChannelReceipt.body_id(hit.collider)
		if allowed_len < target_len - 1.0e-5:
			_establishment.headroom_blocked = true
			_establishment.blocker_id = hit_blocker
			target_len = allowed_len

	var max_total_mg := roundi(target_len * area * rho)
	var allowed_delta_mg := mini(requested_mg, maxi(0, max_total_mg - cur_mg))
	var actual_mg := 0
	var op_id := "%s/est/%s/%d" % [record.world_id, operation_prefix if not operation_prefix.is_empty() else "step", int(_establishment.step_serial)]

	if allowed_delta_mg > 0:
		if _establishment.provenance_mode == "advected_gather":
			var gather := ledger.commit_advected_gather(_establishment.source_ids, record.world_id,
				allowed_delta_mg, _establishment.get("flow_helper"))
			actual_mg = int(gather.transferred_mg)
			_establishment.source_deducted_mg = int(_establishment.source_deducted_mg) + actual_mg
			if gather.source_exhausted:
				_establishment.source_exhausted = true
		else:
			var create := ledger.commit_arcane_creation(_establishment.creation_account_id, op_id,
				record.world_id, record.world_id + "/lot", String(record.components.medium_profile),
				allowed_delta_mg, int(_establishment.micro_per_mg))
			actual_mg = int(create.created_mg)
			_establishment.source_deducted_mg = int(_establishment.source_deducted_mg) + actual_mg
			if create.quota_exhausted:
				_establishment.source_exhausted = true

	var new_total_mg := cur_mg + actual_mg
	_establishment.established_mass_mg = new_total_mg
	var new_len := float(new_total_mg) / (rho * area)
	_establishment.current_length_m = new_len

	var part := _parts[0]
	if new_total_mg > 0:
		var size_m := Vector3(cross.x, maxf(0.0005, new_len), cross.y)
		var com_local := axis_local * (new_len * 0.5)
		(part.shape as BoxShape3D).size = size_m
		if part.get("mesh") is BoxMesh:
			(part.mesh as BoxMesh).size = size_m
		part.frame = Transform3D(part_basis, com_local)
		part.weight = float(new_total_mg)
		part.radius_m = size_m.length() * 0.5
		part.collider.transform = part.frame
		part.collider.disabled = false
		if is_instance_valid(part.get("visual")):
			part.visual.transform = part.frame
			if not part.visual.visible:
				part.visual.show()
		var mass_kg := float(new_total_mg) / 1_000_000.0
		mass = mass_kg
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = com_local
		inertia = _compute_box_inertia(mass_kg, size_m, part_basis)
		record.geometry.size_m = size_m
		record.geometry.established_length_m = new_len

	var snap := establishment_snapshot()
	var receipt := ChannelReceipt.committed(op_id, record.world_id, record.world_id,
		"solid_establishment", "material",
		{"region_key": record.world_id, "position": global_position if is_inside_tree() else position},
		{"provenance_mode": _establishment.provenance_mode, "anchor_mode": _establishment.anchor_mode,
			"requested_mg": requested_mg},
		{"added_mass_mg": actual_mg, "mass_mg": new_total_mg, "length_m": new_len,
			"center_of_mass": center_of_mass, "inertia": inertia,
			"headroom_blocked": _establishment.headroom_blocked,
			"source_exhausted": _establishment.source_exhausted})
	receipts.enqueue(receipt)
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		var pkt := snap.duplicate(true)
		pkt.merge(readout_meta, true)
		readout_bus.publish(&"solid_establishment", pkt)
	return snap


func finish_continuous_establishment(interrupted := false, launch_impulse := Vector3.ZERO,
		readout_bus: Object = null, readout_meta: Dictionary = {}) -> Dictionary:
	if not record or _establishment.is_empty():
		return {}
	_establishment.active = false
	if _establishment.anchor_mode == "ground_rooted":
		freeze = true
	elif _establishment.anchor_mode == "airborne_custody":
		release_control()
		if _establishment.established_mass_mg > 0:
			freeze = false
			if not interrupted and not launch_impulse.is_zero_approx():
				apply_central_impulse(launch_impulse)
	var snap := establishment_snapshot()
	snap.interrupted = interrupted
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		var pkt := snap.duplicate(true)
		pkt.merge(readout_meta, true)
		readout_bus.publish(&"solid_establishment", pkt)
	return snap


## Explicit fracture/detach entry point (atom.C10 / T05).
## Calls ShardPartitioner ONLY at the real fracture/detach instant against the
## currently established mass and envelope.
func detach_established(locus_world: Vector3, stress_axis_world := Vector3.DOWN, shard_count := 2) -> bool:
	if not record or not is_inside_tree() or is_queued_for_deletion() or _partition_pending:
		return false
	var total := Flow.total_mg(record.content.lot)
	if total < maxi(2, shard_count):
		return false
	if not _establishment.is_empty():
		_establishment.active = false
	var axis := stress_axis_world.normalized()
	if axis.is_zero_approx():
		axis = Vector3.DOWN
	var limits := _load_limits(1.0 / float(Engine.physics_ticks_per_second))
	var hit := {
		"collider_id": record.world_id,
		"position": locus_world,
		"normal": -axis,
		"stress_axis": axis,
		"fracture_mode": "collapse",
		"section_index": 0,
		"contact_radius_m": 0.12,
		"v_n": 0.0,
		"tangent_m_s": 0.0,
		"estimated_normal_impulse_Ns": 0.0,
		"incident_linear_velocity": linear_velocity,
		"stiffness_grades": [get_meta("stiffness_grade", 1), 1],
		"load_score": failure_threshold,
		"threshold": failure_threshold,
		"pressure_Pa": limits.pressure,
		"puncture_limit_Pa": limits.pressure,
		"capacity_N": limits.load,
		"combined_load_N": limits.load * 1.1,
		"combined_moment_Nm": 0.0,
		"deflected": false,
	}
	_partition_pending = true
	_partition(hit, global_transform, to_global(center_of_mass), linear_velocity, angular_velocity)
	return record.engine_binding == null or not record.components.structure.broken_edges.is_empty()


## Direct external structural load port (e.g. heavy impact or pressure wave hitting
## a ground-rooted ice barrier). Fractures via ShardPartitioner ONLY at real overload.
func apply_structural_load(force_vec: Vector3, _mode: String, _radius: float, _source: String, point: Vector3) -> Dictionary:
	if not freeze or not record or not is_inside_tree() or _partition_pending or not force_vec.is_finite():
		return {"broken": false, "shard_ids": []}
	var force_mag := force_vec.length()
	var step_s := 1.0 / float(Engine.physics_ticks_per_second)
	var cap := float(_load_limits(step_s).load)
	if not _can_fracture or force_mag <= cap:
		return {"broken": false, "applied_load": force_mag, "capacity": cap, "shard_ids": []}
	_last_partition_pieces.clear()
	var axis := force_vec.normalized() if force_mag > 1.0e-4 else Vector3.DOWN
	var hit_pt := point if point.is_finite() else global_position
	var ok := detach_established(hit_pt, axis, 3)
	var shard_ids: Array[String] = []
	for piece: RigidBody3D in _last_partition_pieces:
		if not is_instance_valid(piece):
			continue
		piece.freeze = false
		piece.contact_monitor = true
		piece.max_contacts_reported = maxi(8, piece.max_contacts_reported)
		piece.continuous_cd = true
		var impulse_dir := (axis * 0.30 + Vector3.UP * 0.25).normalized()
		piece.apply_central_impulse(impulse_dir * piece.mass * 2.4)
		shard_ids.append(String(piece.get_meta("world_id", "")))
	return {"broken": ok and not shard_ids.is_empty(), "applied_load": force_mag,
		"capacity": cap, "shard_ids": shard_ids}
