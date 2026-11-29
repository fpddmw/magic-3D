extends Node3D
## Origin is on the upper face of a finite patch. Capacity is a gameplay limit
## on the supported normal weight, measured once per contacting body, in newtons.
const Ledger = preload("res://world_law/world_ledger.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const ABILITY := "mechanical_support"
const MAX_CONTACTS := 256

var surface: StaticBody3D
var capacity_N: float:
	get: return _capacity
var load_ratio: float:
	get: return _total_N / _capacity if _capacity > 0. else 0.
var _capacity := 0.
var _total_N := 0.
var _holder: Ledger.WorldRecord
var _grant: Grant
var _shape: CollisionShape3D
var _receipts: ChannelReceipt.TickQueue
var _sites := {}  # Instance ID -> last actual contact.
var _characters := {}
var _sleep_contact := KinematicCollision3D.new()
var _subject_id := 0
var _active := false
var _collapsed := false
var _layer := 1
var _mask := 1


func attach(book: Ledger, holder_id: String, size_m: Vector3, limit_N: float,
		mobile: bool, queue: ChannelReceipt.TickQueue, grant: Grant = null) -> bool:
	if surface or not is_inside_tree() or not book or not queue or not size_m.is_finite() or not is_finite(limit_N):
		return false
	var record := book.world(holder_id)
	if not record or size_m[size_m.min_axis_index()] <= 0. or limit_N <= 0.:
		return false
	if grant:
		if not grant.is_active() or grant.holder != record or grant.capability != ABILITY:
			return false
		if limit_N > grant.relation.capacity_micro / 1000000.:
			return false
		var subject: Node3D
		if grant.relation.endpoints.has("subject"):
			subject = book.world(grant.relation.endpoints.subject).engine_binding
			if not is_instance_valid(subject) or not subject is PhysicsBody3D or not subject.is_inside_tree() or subject.get_world_3d() != get_world_3d():
				return false
		if not grant.bind_provider(self):
			return false
		if subject:
			_subject_id = subject.get_instance_id()
	elif ABILITY not in record.natural_capabilities:
		return false
	_holder = record
	_grant = grant
	_capacity = limit_N
	_receipts = queue
	surface = AnimatableBody3D.new() if mobile else StaticBody3D.new()
	surface.set_meta("world_id", holder_id)
	surface.set_meta("mechanical_support", self)
	surface.set_meta("transmission", 1.)  # Optical layers own attenuation.
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_m
	_shape.shape = box
	_shape.position.y = -size_m.y * .5
	surface.add_child(_shape)
	add_child(surface)
	# Read the manifold on our own collider. Arbitrary found bodies need no scripts.
	PhysicsServer3D.body_set_max_contacts_reported(surface.get_rid(), MAX_CONTACTS)
	if _subject_id:
		# Pair exceptions enforce the private patch even for all-mask bystanders.
		get_tree().node_added.connect(_exclude_bystander)
		get_tree().node_removed.connect(_forget_bystander)
		for body in get_tree().root.find_children("*", "PhysicsBody3D", true, false):
			_exclude_bystander(body)
	if grant:
		grant.availability_changed.connect(_set_available)
	_active = true
	process_physics_priority = 100  # Characters have finished move_and_slide.
	return true


func _exclude_bystander(node: Node) -> void:
	if node is PhysicsBody3D and node != surface and node.get_instance_id() != _subject_id:
		if node.get_world_3d() == surface.get_world_3d():
			surface.add_collision_exception_with(node)


func _forget_bystander(node: Node) -> void:
	if node is PhysicsBody3D and node != surface and node.get_instance_id() != _subject_id:
		surface.remove_collision_exception_with(node)


func _set_available(enabled: bool) -> void:
	enabled = enabled and not _collapsed
	if enabled == _active:
		return
	_active = enabled
	if not enabled:
		_layer = surface.collision_layer
		_mask = surface.collision_mask
	surface.collision_layer = _layer if enabled else 0
	surface.collision_mask = _mask if enabled else 0
	PhysicsServer3D.body_set_max_contacts_reported(surface.get_rid(), MAX_CONTACTS if enabled else 0)
	_shape.set_deferred("disabled", not enabled)
	if not enabled:
		for id in _sites:
			var body := instance_from_id(id) as RigidBody3D
			if body:
				body.sleeping = false
		_sites.clear()
		_characters.clear()
		_total_N = 0.


func _site(body: PhysicsBody3D, point: Vector3, normal: Vector3, force_N: float) -> Dictionary:
	return {"receiver": ChannelReceipt.body_id(body), "region_key": "support",
		"contact_point": point, "local_position": surface.to_local(point),
		"normal": normal, "load_N": force_N}


## Called by the character adapter after native floor resolution.
func character_contact(body: CharacterBody3D, mass_kg: float, point: Vector3, normal: Vector3) -> void:
	if not _active or (_subject_id and body.get_instance_id() != _subject_id):
		return
	if is_finite(mass_kg) and mass_kg > 0. and normal.dot(surface.global_basis.y.normalized()) > .5:
		var weight := mass_kg * maxf(0., -body.get_gravity().dot(normal))
		if weight > 0.:
			_characters[body.get_instance_id()] = _site(body, point, normal, weight)


## Visual consumers get detached, read-only world and patch-local coordinates.
func contact_sites() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for site: Dictionary in _sites.values():
		var copy := site.duplicate()
		copy["load_ratio"] = clampf(load_ratio, 0., 1.)
		copy.make_read_only()
		snapshot.append(copy)
	snapshot.make_read_only()
	return snapshot


func _weigh_rigid(contacts: Dictionary, body: RigidBody3D, point: Vector3, normal: Vector3) -> void:
	var force_N := maxf(0., -(body.mass * body.get_gravity() + body.constant_force).dot(normal))
	if force_N > 0.:
		contacts[body.get_instance_id()] = _site(body, point, normal, force_N)


func _rigid_contacts(contacts: Dictionary) -> void:
	var state := PhysicsServer3D.body_get_direct_state(surface.get_rid())
	if not state:
		return
	var up := surface.global_basis.y.normalized()
	var contact_count := state.get_contact_count()
	for i in contact_count:
		var body := state.get_contact_collider_object(i) as RigidBody3D
		if not body or body.freeze or body.is_queued_for_deletion():
			continue
		var id := body.get_instance_id()
		var normal := -state.get_contact_local_normal(i)
		if contacts.has(id) or normal.dot(up) <= .5 or (_subject_id and id != _subject_id):
			continue
		_weigh_rigid(contacts, body, state.get_contact_local_position(i), normal)
	# Jolt 4.5.1 clears active body manifolds in pre_step. Static bodies skip
	# pre_step, so their report buffer otherwise retains old pairs indefinitely.
	if contact_count:
		PhysicsServer3D.body_set_max_contacts_reported(surface.get_rid(), 0)
		PhysicsServer3D.body_set_max_contacts_reported(surface.get_rid(), MAX_CONTACTS)
	# A sleeping pair may have no fresh manifold. Probe the previously observed
	# body's actual shapes without waking or moving it.
	for id in _sites:
		if contacts.has(id):
			continue
		var body := instance_from_id(id) as RigidBody3D
		if not body or not body.sleeping or body.freeze or not body.is_inside_tree():
			continue
		if body.test_move(body.global_transform, -up * .005, _sleep_contact, .001, true, 4):
			for j in _sleep_contact.get_collision_count():
				var normal := _sleep_contact.get_normal(j)
				if _sleep_contact.get_collider(j) == surface and normal.dot(up) > .5:
					_weigh_rigid(contacts, body, _sleep_contact.get_position(j), normal)
					break


func _physics_process(_dt: float) -> void:
	if not surface or _collapsed:
		return
	if is_instance_valid(_grant):
		_set_available(_grant.is_active())
	if not _active:
		return
	var contacts := _characters
	_characters = {}
	_rigid_contacts(contacts)
	_sites = contacts
	_total_N = 0.
	for site: Dictionary in _sites.values():
		_total_N += site.load_N
	if _total_N > _capacity:
		var peak: Dictionary = _sites.values()[0]
		for site: Dictionary in _sites.values():
			if site.load_N > peak.load_N:
				peak = site
		var receipt := ChannelReceipt.committed("support/%d/collapse" % get_instance_id(),
			_holder.world_id, peak.receiver, ABILITY, "mechanical",
			{"region_key": "support", "position": peak.contact_point, "normal": peak.normal},
			{"contact": true, "load_N": _total_N, "capacity_N": _capacity,
			"load_ratio": load_ratio, "sites": contact_sites()}, {"support_collapsed": true})
		for site: Dictionary in _sites.values():
			if site.receiver not in receipt.receivers:
				receipt.receivers.append(site.receiver)
		_collapsed = true
		_set_available(false)
		_receipts.enqueue(receipt)
		if is_instance_valid(_grant):
			_grant.sever_relation("overload")


func _exit_tree() -> void:
	if surface:
		_set_available(false)
		if _subject_id and get_tree().node_added.is_connected(_exclude_bystander):
			get_tree().node_added.disconnect(_exclude_bystander)
			get_tree().node_removed.disconnect(_forget_bystander)
