class_name ContactPunctureSupport
extends Node3D
## The upper face is at this node's origin. Only contacts that can transmit
## their weight across the local pressure limit enter the capacity calculation.
const Ledger = preload("res://world_law/world_ledger.gd")
const Scales = preload("res://world_law/physics_scales_v0_4.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const MAX_CONTACTS := 256

var surface: StaticBody3D:
	get: return _surface
var load_ratio: float:
	get: return _load_N / _capacity_N if _surface else 0.
var max_pressure_ratio: float:
	get: return _max_pressure_ratio
var punctured_ids: Array[String]:
	get:
		var snapshot := _punctured_ids.duplicate()
		snapshot.make_read_only()
		return snapshot
var collapsed: bool:
	get: return _collapsed

var _surface: StaticBody3D
var _book: Ledger
var _holder_id: String
var _queue: ChannelReceipt.TickQueue
var _capacity_N: float
var _puncture_limit_Pa: float
var _load_N: float
var _max_pressure_ratio: float
var _collapsed := false
var _grant: Grant
var _enabled := true
var _supported: Dictionary[int, int]
var _pierced: Dictionary[int, bool]
var _punctured_ids: Array[String]
var _sleep_contact := KinematicCollision3D.new()


func configure(book: Ledger, holder_id: String, size_m: Vector3, capacity_N: float,
		puncture_limit_Pa: float, queue: ChannelReceipt.TickQueue, grant: Grant = null) -> bool:
	if _surface or not is_inside_tree() or not book or not book.world(holder_id) or not queue:
		return false
	if not size_m.is_finite() or size_m[size_m.min_axis_index()] <= 0.:
		return false
	if not is_finite(capacity_N) or capacity_N <= 0. or not is_finite(puncture_limit_Pa) or puncture_limit_Pa <= 0.:
		return false
	if grant:
		if not grant.is_active() or grant.capability != "mechanical_support" or grant.holder != book.world(holder_id) \
				or grant.relation.endpoints.has("subject") or capacity_N > grant.relation.capacity_micro / 1_000_000. \
				or not grant.bind_provider(self):
			return false
		_grant = grant
		grant.availability_changed.connect(_set_enabled)
	_book = book
	_holder_id = holder_id
	_queue = queue
	_capacity_N = capacity_N
	_puncture_limit_Pa = puncture_limit_Pa
	_surface = StaticBody3D.new()
	_surface.set_meta("world_id", holder_id)
	_surface.set_meta("transmission", 1.)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_m
	collision.shape = box
	collision.position.y = -size_m.y * .5
	_surface.add_child(collision)
	add_child(_surface)
	PhysicsServer3D.body_set_max_contacts_reported(_surface.get_rid(), MAX_CONTACTS)
	process_physics_priority = 100
	return true


func _set_enabled(enabled: bool) -> void:
	enabled = enabled and not _collapsed
	if not _surface or _enabled == enabled:
		return
	_enabled = enabled
	_surface.collision_layer = 1 if enabled else 0
	_surface.collision_mask = 1 if enabled else 0
	PhysicsServer3D.body_set_max_contacts_reported(_surface.get_rid(), MAX_CONTACTS if enabled else 0)
	if not enabled:
		for id in _supported:
			var body := instance_from_id(id) as RigidBody3D
			if body:
				body.sleeping = false
		_supported.clear()
		_load_N = 0.0


static func contact_radius(book: Ledger, body: CollisionObject3D, shape_index: int, up: Vector3) -> float:
	return footprint(book, body, shape_index, up).radius_m


## Geometry for distributing a contact, never a radius of damage. A support
## silhouette is an upper bound on the patch, not a measured pressure area.
## The contact point itself is the only fallback for an unknown shape.
static func footprint(book: Ledger, body: CollisionObject3D, shape_index: int, up: Vector3) -> Dictionary:
	var record := book.world(ChannelReceipt.body_id(body))
	if record and (not is_instance_valid(record.engine_binding) or record.engine_binding == body):
		var radius: Variant = record.components.get("contact_radius_m")
		if (radius is float or radius is int) and is_finite(radius) and radius > 0.:
			return {"radius_m":float(radius), "radius_basis":&"declared"}
	var point := {"radius_m":0., "radius_basis":&"point"}
	if shape_index < 0 or body.get_shape_owners().is_empty():
		return point
	# A direct-state contact can still refer to a subshape removed in
	# the last compound edit. Never project a different shape for it.
	if body is PhysicsBody3D and shape_index >= PhysicsServer3D.body_get_shape_count(body.get_rid()):
		return point
	var owner := body.shape_find_owner(shape_index)
	for i in body.shape_owner_get_shape_count(owner):
		if body.shape_owner_get_shape_index(owner, i) != shape_index:
			continue
		var shape := body.shape_owner_get_shape(owner, i)
		var basis := body.global_basis * body.shape_owner_get_transform(owner).basis
		if shape is SphereShape3D or shape is CapsuleShape3D:
			# Round sections have no preferred azimuth. For a capsule the
			# projected segment sweeps a disk into a stadium.
			var scale := basis.get_scale().abs()
			var r: float = shape.radius * scale[scale.max_axis_index()]
			if scale.is_equal_approx(Vector3.ONE): r = shape.radius
			var area := PI*r*r
			if shape is CapsuleShape3D:
				area += 2.*r*(shape.height-2.*shape.radius)*basis.y.slide(up).length()
			return {"radius_m":sqrt(area/PI), "radius_basis":&"round_projection", "curvature_m":r}
		if shape is BoxShape3D:
			var x: Vector3 = basis.x * shape.size.x
			var y: Vector3 = basis.y * shape.size.y
			var z: Vector3 = basis.z * shape.size.z
			var area := absf(up.dot(x.cross(y))) + absf(up.dot(y.cross(z))) + absf(up.dot(z.cross(x)))
			return {"radius_m":sqrt(area/PI), "radius_basis":&"box_projection"}
		if shape is ConvexPolygonShape3D:
			var u := up.cross(Vector3.UP if absf(up.y)<.9 else Vector3.RIGHT).normalized()
			var v := up.cross(u)
			var projected := PackedVector2Array()
			for vertex: Vector3 in shape.points:
				var q := basis*vertex
				projected.append(Vector2(q.dot(u),q.dot(v)))
			var hull := Geometry2D.convex_hull(projected)
			var twice := 0.
			for j in range(1,hull.size()): twice += hull[j-1].cross(hull[j])
			return {"radius_m":sqrt(absf(twice)/TAU), "radius_basis":&"convex_projection"}
	return point


func _sample(contacts: Dictionary, body: RigidBody3D, shape_index: int, point: Vector3, normal: Vector3) -> void:
	var id := body.get_instance_id()
	var weight := body.mass * Scales.G0_M_S2
	var radius := contact_radius(_book, body, shape_index, _surface.global_basis.y.normalized())
	var pressure := Scales.contact_pressure_Pa(weight, radius)
	if not contacts.has(id) or pressure > contacts[id].pressure_Pa:
		contacts[id] = {"receiver": ChannelReceipt.body_id(body), "point": point, "normal": normal, "shape": shape_index,
			"load_N": weight, "contact_radius_m": radius, "pressure_Pa": pressure}


func _contacts() -> Dictionary:
	var contacts := {}
	var state := PhysicsServer3D.body_get_direct_state(_surface.get_rid())
	if not state:
		return contacts
	var up := _surface.global_basis.y.normalized()
	var count := state.get_contact_count()
	for i in count:
		var body := state.get_contact_collider_object(i) as RigidBody3D
		if not body or body.freeze or body.is_queued_for_deletion() or _pierced.has(body.get_instance_id()):
			continue
		var normal := -state.get_contact_local_normal(i)
		if normal.dot(up) > .5:
			_sample(contacts, body, state.get_contact_collider_shape(i), state.get_contact_local_position(i), normal)
	# A static Jolt body retains old manifold entries until the buffer is reset.
	if count:
		PhysicsServer3D.body_set_max_contacts_reported(_surface.get_rid(), 0)
		PhysicsServer3D.body_set_max_contacts_reported(_surface.get_rid(), MAX_CONTACTS)
	for id in _supported:
		if contacts.has(id):
			continue
		var body := instance_from_id(id) as RigidBody3D
		if not body or not body.sleeping or body.freeze or not body.is_inside_tree() or body.is_queued_for_deletion():
			continue
		if body.test_move(body.global_transform, -up * .005, _sleep_contact, .001, true, 4):
			for i in _sleep_contact.get_collision_count():
				var normal := _sleep_contact.get_normal(i)
				if _sleep_contact.get_collider(i) == _surface and normal.dot(up) > .5:
					_sample(contacts, body, _supported[id], _sleep_contact.get_position(i), normal)
	return contacts


func _receipt(id: int, site: Dictionary, capability: String, changes: Dictionary) -> ChannelReceipt:
	return ChannelReceipt.committed("support/%d/%s/%d" % [get_instance_id(), capability, id],
		_holder_id, site.receiver, capability, "mechanical",
		{"region_key": "support", "position": site.point, "normal": site.normal},
		{"contact": true, "load_N": _load_N, "capacity_N": _capacity_N, "load_ratio": load_ratio,
		"body_load_N": site.load_N, "pressure_Pa": site.pressure_Pa, "contact_radius_m": site.contact_radius_m,
		"puncture_limit_Pa": _puncture_limit_Pa, "max_pressure_ratio": _max_pressure_ratio}, changes)


func _physics_process(_dt: float) -> void:
	if is_instance_valid(_grant):
		_set_enabled(_grant.is_active())
	if not _surface or not _enabled or _collapsed:
		return
	var contacts := _contacts()
	var punctures := {}
	var bearing: Dictionary[int, int]
	_load_N = 0.
	_max_pressure_ratio = 0.
	for id in contacts:
		var site: Dictionary = contacts[id]
		var ratio: float = site.pressure_Pa / _puncture_limit_Pa
		_max_pressure_ratio = maxf(_max_pressure_ratio, ratio)
		if ratio > 1.:
			punctures[id] = site
		else:
			bearing[id] = site.shape
			_load_N += site.load_N
	for id in punctures:
		var body := instance_from_id(id) as RigidBody3D
		var site: Dictionary = punctures[id]
		_surface.add_collision_exception_with(body)
		body.sleeping = false
		_pierced[id] = true
		if site.receiver not in _punctured_ids:
			_punctured_ids.append(site.receiver)
		_queue.enqueue(_receipt(id, site, "structural_puncture", {"punctured": true}))
	if _load_N > _capacity_N:
		var receipt := _receipt(0, contacts[bearing.keys()[0]], "mechanical_support", {"support_collapsed": true})
		for id in bearing:
			var body := instance_from_id(id) as RigidBody3D
			body.sleeping = false
			var receiver: String = contacts[id].receiver
			if receiver not in receipt.receivers:
				receipt.receivers.append(receiver)
		_collapsed = true
		_surface.collision_layer = 0
		_surface.collision_mask = 0
		PhysicsServer3D.body_set_max_contacts_reported(_surface.get_rid(), 0)
		_supported.clear()
		_queue.enqueue(receipt)
		if is_instance_valid(_grant):
			_grant.sever_relation("overload")
		return
	for id in bearing:
		if not _supported.has(id):
			_queue.enqueue(_receipt(id, contacts[id], "mechanical_support", {"supported": true}))
	_supported = bearing
