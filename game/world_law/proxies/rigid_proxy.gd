extends RigidBody3D
## The owner of a real material lot. Each pre-cut convex component is already
## in the parent collision body, so a fracture needs no runtime mesh cutting.
const Ledger = preload("res://world_law/world_ledger.gd")
const Brittle = preload("res://world_law/capabilities/brittle_response.gd")
signal contact_committed(observation: Dictionary, partition: bool)
signal fragment_spawned(piece: RigidBody3D, section: int)

var ledger: Ledger
var record: Ledger.WorldRecord
var receipts := ChannelReceipt.TickQueue.new()
var failure_threshold := 7.
var _parts: Array[Dictionary]
var _seams: Array[Vector2i]
var control_grant: Ledger.RelationRecord
var _partition_pending := false
var _touching := {}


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
	_bind(book, holder, cuts, mass_mg, grade)
	return true


func _bind(book: Ledger, holder: Ledger.WorldRecord, cuts: Array[Dictionary], mass_mg: int, grade: int) -> void:
	ledger = book
	record = holder
	_parts = cuts.duplicate(true)
	set_meta("world_id", record.world_id)
	set_meta("stiffness_grade", clampi(grade, 0, 2))
	record.geometry = {"carrier": "Body", "sections": cuts.size(), "seams": _seams.duplicate()}
	record.components = {"motion": "jolt", "structure": {"broken_edges": []}}
	record.natural_capabilities = ["rigid_contact"]
	if cuts.size() > 1:
		record.natural_capabilities.append("brittle_response")
	mass = mass_mg / 1000000.
	contact_monitor = true
	max_contacts_reported = 16
	continuous_cd = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = .45
	var weight := 0.
	var centroid := Vector3.ZERO
	for part in cuts:
		weight += part.weight
		centroid += part.frame.origin * part.weight
		var collision := CollisionShape3D.new()
		collision.shape = part.shape
		collision.transform = part.frame
		add_child(collision)
		if part.get("mesh") is Mesh:
			var visual := MeshInstance3D.new()
			visual.mesh = part.mesh
			visual.transform = part.frame * Transform3D(part.get("mesh_basis", Basis.IDENTITY.scaled(Vector3.ONE * part.get("mesh_scale", 1.))), Vector3.ZERO)
			add_child(visual)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = centroid / weight
	add_to_group("world_body")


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
	if not record or _partition_pending:
		return
	var contacts := {}
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i) as PhysicsBody3D
		if not body:
			continue
		var receiver := ChannelReceipt.body_id(body)
		var sample := Brittle.observe(state, i, get_meta("stiffness_grade"),
			clampi(body.get_meta("stiffness_grade", 1), 0, 2), failure_threshold)
		if not contacts.has(receiver) or sample.load_score > contacts[receiver].load_score:
			sample.collider_id = receiver
			sample.collider_instance = body.get_instance_id()
			contacts[receiver] = sample
	var failure := {}
	for receiver in contacts:
		var hit: Dictionary = contacts[receiver]
		hit.make_read_only()
		if not _touching.has(receiver) and hit.velocity_changed:
			var changes := {"velocity_changed": true}
			if hit.deflected:
				changes["deflected"] = true
			_contact_receipt(receiver, hit, "mechanical", changes)
			if not hit.failed:
				contact_committed.emit.call_deferred(hit, false)
		if hit.failed and _parts.size() > 1 and (failure.is_empty() or hit.load_score > failure.load_score):
			failure = hit
	if not failure.is_empty():
		_partition_pending = true
		_partition.call_deferred(failure, state.transform, state.transform.origin + state.center_of_mass,
			state.linear_velocity, state.angular_velocity)
	_touching = contacts


func _contact_receipt(receiver: String, hit: Dictionary, channel: String, changes: Dictionary) -> void:
	var id := "%s/%s/%s/%d" % [record.world_id, channel, receiver, Engine.get_physics_frames()]
	var receipt := ChannelReceipt.committed(id, record.world_id, receiver,
		"brittle_response" if channel == "structure" else "rigid_contact", channel,
		{"region_key": "body", "position": hit.position, "normal": hit.normal},
		{"contact": true, "collider_id": hit.collider_id, "v_n": hit.v_n, "tangent_m_s": hit.tangent_m_s, "estimated_normal_impulse_Ns": hit.estimated_normal_impulse_Ns,
		"stiffness_grades": hit.stiffness_grades, "load_score": hit.load_score, "threshold": hit.threshold}, changes)
	receipts.enqueue(receipt)


## Use cumulative rounding. Every original lot's last boundary is its exact integer total.
func _partition(hit: Dictionary, parent_frame: Transform3D, center: Vector3, velocity: Vector3, spin: Vector3) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var lots: Dictionary = record.content.lot
	var weight := 0.
	for part in _parts:
		weight += part.weight
	var cumulative := 0.
	var previous := {}
	var shares: Array[Dictionary] = []
	var masses: Array[int] = []
	var ids: Array[String] = []
	for i in _parts.size():
		cumulative += _parts[i].weight
		var share := {}
		var total := 0
		for lot in lots:
			var lot_mg: int = lots[lot]
			var boundary := lot_mg if i == _parts.size() - 1 else roundi(lot_mg * (cumulative / weight))
			# A physically present cut needs at least one mg of an intact parent lot.
			if lot_mg >= _parts.size():
				boundary = clampi(boundary, previous.get(lot, 0) + 1, lot_mg - (_parts.size() - i - 1))
			share[lot] = boundary - previous.get(lot, 0)
			previous[lot] = boundary
			total += share[lot]
		var base := "%s/part/%d" % [record.world_id, i]
		var id := base
		var suffix := 0
		while ledger.world(id) or ledger.effect(id):
			suffix += 1
			id = "%s/%d" % [base, suffix]
		if total <= 0:
			_partition_pending = false
			return
		shares.append(share)
		masses.append(total)
		ids.append(id)

	var broken_edges := []
	for seam in _seams:
		broken_edges.append([ids[seam.x], ids[seam.y]])
	var pieces: Array[RigidBody3D] = []
	for i in _parts.size():
		var part := _parts[i].duplicate()
		var frame: Transform3D = parent_frame * part.frame
		part.frame = Transform3D.IDENTITY
		var piece = get_script().new()
		var child := ledger.create_world(ids[i], "partition:" + record.world_id, piece)
		for lot in lots:
			if shares[i][lot] > 0:
				ledger.split_lot(record.world_id, ids[i], lot, shares[i][lot])
		var single: Array[Dictionary] = [part]
		piece._bind(ledger, child, single, masses[i], get_meta("stiffness_grade"))
		child.geometry.parent_section = i
		for edge in broken_edges:
			if ids[i] in edge:
				child.components.structure.broken_edges.append(edge.duplicate())
		piece.set_meta("phase", get_meta("phase", "solid"))
		piece.receipts = receipts
		piece.physics_material_override = physics_material_override
		piece.collision_layer = collision_layer
		piece.collision_mask = collision_mask
		piece.gravity_scale = gravity_scale
		piece.linear_damp_mode = linear_damp_mode
		piece.linear_damp = linear_damp
		piece.angular_damp_mode = angular_damp_mode
		piece.angular_damp = angular_damp
		piece.transform = get_parent().global_transform.affine_inverse() * frame
		piece.linear_velocity = velocity + spin.cross(frame.origin - center)
		piece.angular_velocity = spin
		pieces.append(piece)
	contact_committed.emit(hit, true)
	release_control()
	record.engine_binding = null
	record.components.structure.broken_edges = broken_edges
	remove_from_group("world_body")
	collision_layer = 0
	collision_mask = 0
	for piece in pieces:
		get_parent().add_child(piece)
	_contact_receipt(record.world_id, hit, "structure", {"partitioned": ids, "broken_edges": broken_edges})
	for i in pieces.size():
		fragment_spawned.emit(pieces[i], i)
	queue_free()
