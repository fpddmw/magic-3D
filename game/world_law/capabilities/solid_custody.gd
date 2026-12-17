extends RefCounted
## A single, fully bonded island can leave the particle integrator.
## RigidProxy receives the actual ledger lot, never a second issue. The
## local sample coordinates are a read-only material chart until return.
## A fine lot can contain several moving solids plus liquid. Sections
## lease motion independently, the parent's single ledger lot stays intact.
const Sections = preload("res://world_law/capabilities/solid_sections.gd")
const Faces = preload("res://world_law/capabilities/facet_growth.gd")
const Proxy = preload("res://world_law/proxies/rigid_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
var body: Proxy
var _body_id := ""
var _actor := ""
var _ticket := {}
var _pin := {}
var _local := PackedVector3Array()
var _rest := PackedVector4Array()

static func eligible(w) -> bool:
	return w.phase != null and w.structure != null and w.structure.fragments == 1 \
		and w.mass_mg > 0 and w.phase.solid_mg == w.active_mg() and w.mass_mg == w.phase.solid_mg \
		and w.position.size() == w.phase.frozen.size() and w._paid.is_empty() and w.phase._offers.is_empty()


static func _part(w, i: int, offset: Vector3) -> Dictionary:
	var serial: int = w.serials[i]
	var part := {"frame":Transform3D(Basis.IDENTITY,offset),"weight":float(w.sample_mg[i])}
	var cell = w.structure.formation(serial)
	if not cell.span.y:
		var ball := SphereShape3D.new()
		ball.radius = maxf(.0001,w.structure.radius[i])
		part.shape = ball
	else:
		# Collision support only. The optical volume stays on the bus.
		var shape := ConvexPolygonShape3D.new()
		shape.points = Faces.vertices(cell.span,cell.slope,cell.cap,cell.ridge)
		shape.margin = minf(.001,.10*minf(cell.span.x,minf(cell.span.y,cell.span.z)))
		part.shape = shape
		var basis: Basis = w.structure.orientation(serial)*cell.basis
		part.frame = Transform3D(basis,offset+basis*cell.centre)
	return part


func begin(w, parent: Node3D, actor: String, pin: Dictionary) -> bool:
	var book = w.flow.ledger
	if body or not parent or not parent.is_inside_tree() or not w.current() or not eligible(w): return false
	var handle = book.live_handle(pin,actor)
	if not handle or handle.right != "act" or handle.endpoint.get_ref() != w or handle.lot != w.lot \
			or book.handle_ref_count(pin) or not book.world(w.world_id).content.lot == {w.lot:w.mass_mg}: return false
	var center := Vector3.ZERO
	var linear := Vector3.ZERO
	for i in w.position.size():
		var ratio: float = float(w.sample_mg[i])/w.mass_mg
		center += w.position[i]*ratio
		linear += w.velocity[i]*ratio
	var parts: Array[Dictionary] = []
	var angular := Vector3.ZERO
	for i in w.position.size():
		var offset: Vector3 = w.position[i]-center
		_local.append(offset)
		var q: Quaternion = w.structure.orientation(w.serials[i]).get_rotation_quaternion()
		_rest.append(Vector4(q.x,q.y,q.z,q.w))
		angular += offset.cross(w.velocity[i]-linear)*(w.sample_mg[i]*1.e-6)
		parts.append(_part(w,i,offset))
	var inverse: Basis = w.structure._inverse.get(w.structure.components[0],Basis.IDENTITY)
	_body_id = "%s/solid/%d/%d" % [w.world_id,w.generation,w.revision]
	_actor = actor
	_pin = pin.duplicate()
	body = Proxy.new()
	body.top_level = true
	body.transform = Transform3D(Basis.IDENTITY,center)
	var record = book.create_world(_body_id,"phase:"+w.world_id,body)
	if not record:
		body.free()
		return false
	# The domain has no simultaneous right to alter the detached body.
	# All IDs, inventory and actor authority are pinned before mounting.
	if not book.split_lot(w.world_id,_body_id,w.lot,w.mass_mg):
		body.free()
		return false
	Flow.solids(book.world(w.world_id)).erase(w.lot)
	w.flow.refresh_profile(book.world(w.world_id))
	body._bind(book,record,parts,w.mass_mg,1,Flow.Registry.pair(w.substance).solid_profile)
	body._can_fracture = false
	body.record.natural_capabilities.erase("brittle_response")
	body.linear_velocity = linear
	body.angular_velocity = inverse*angular
	parent.add_child(body)
	_ticket = book.transfer_control({_body_id:{}},actor,w.world_id).get(_body_id,{})
	if _ticket.is_empty():
		book.split_lot(_body_id,w.world_id,w.lot,w.mass_mg)
		Flow.solids(book.world(w.world_id))[w.lot] = w.mass_mg
		w.flow.refresh_profile(book.world(w.world_id))
		body.free()
		return false
	w.flow.publish(w.world_id,_body_id,"body_custody","material",{},{"lot":w.lot},
		{"transferred_mg":w.mass_mg,"motion":"jolt"})
	return true


func current(w) -> bool:
	var book = w.flow.ledger
	return is_instance_valid(body) and book.is_alive(_body_id) and book.world(_body_id) == body.record \
		and book.is_alive(w.world_id) and book.current_world_generation(w.world_id) == w.generation \
		and body.record.content.lot == {w.lot:w.mass_mg} and book.world(w.world_id).content.lot.is_empty() \
		and book.control_ticket(_body_id) == _ticket


func follow(w) -> bool:
	if not current(w): return false
	var pose := body.global_transform.orthonormalized()
	var rotation := pose.basis.get_rotation_quaternion()
	for i in _local.size():
		var offset := pose.basis*_local[i]
		var q := _rest[i]
		w.position[i] = pose.origin + offset
		w.velocity[i] = body.linear_velocity + body.angular_velocity.cross(offset)
		w.structure._frames[w.serials[i]] = (rotation*Quaternion(q.x,q.y,q.z,q.w)).normalized()
	return true


func finish(w, actor: String) -> bool:
	var book = w.flow.ledger
	if _actor != actor or not book.owns_flow_destination(_pin,actor,w,w.lot) or not follow(w): return false
	var domain = book.world(w.world_id)
	if not book.split_lot(_body_id,w.world_id,w.lot,w.mass_mg): return false
	Flow.solids(domain)[w.lot] = w.mass_mg
	w.flow.refresh_profile(domain)
	book.revoke_control(_body_id,_ticket)
	body.freeze = true
	body.record.engine_binding = null
	body.get_parent().remove_child(body)
	body.queue_free()
	w._neighbours.clear()
	w.flow.publish(_body_id,w.world_id,"body_custody","material",{},{"lot":w.lot},
		{"transferred_mg":w.mass_mg,"motion":"material"})
	return true
