extends Node3D
## World-facing half of SolidCustody for a spatially resolved lot.
## Only collision shapes live here. Material and visible surfaces stay
## in the lot. No per-section ability to issue, consume or transfer it.
const Contact = preload("res://world_law/capabilities/world_contact.gd")
const Pressure = preload("res://world_law/capabilities/contact_puncture_support.gd")
const HEADER := 168
const CONTACTS := 48
# Mirror MotionFlag in section_forces.hpp. These are observed mechanical
# states, not decisions supplied by a recipe.
enum Response { BEARING=1, LOADED=2, GUIDED=4, WET=8, FRESH=16, LEASED=32, PARTED=64, FIXED=128, FISSURED=256, FLOWING=1024, COUPLED=2048 }
const BUSY := Response.GUIDED | Response.WET | Response.FRESH | Response.FIXED | Response.FLOWING | Response.COUPLED
var _owner_ref: WeakRef
var _generation := 0
var _root := ""
var pieces := {}
var _landings: Array[Dictionary] = []
var _pending: Array[Dictionary] = []
var _wet := {}
# Key by the physical participant. A new event in the legacy pulse
# stream does not interrupt a wet crossing by that same participant.
var interfaces := {}
var _epoch := 0
var _sites := {}
var _caps := {}
var _visitors := {}
var _motion_samples := {}
var _contact_id := 0
var _supports := {}
var _support_bounds := {}
var _terrain: Array[AABB] = []
var _support_id := 0
var _anchors := PackedFloat64Array()
var _cached := PackedFloat64Array([0.])
var max_ratio := 0.
var max_damage := 0.
var contacts: Array[Dictionary] = []
var applied_load_n := 0.
var incident_ns := 0.
var touching_count := 0
var allow_custody := true
var handed_out := 0
var handed_back := 0
var fractures := 0
var fissures := 0
var _latest_face := 0
var delegated_count := 0
var _leases := {}
var shared_floor := false
var _bed: StaticBody3D
var _surface := PhysicsMaterial.new()
var _last_tick := -1
var _in_step := false

class Piece:
	var key: int
	var stamp: int
	var mass_mg: int
	var body: RigidBody3D
	var owner_id: int
	var hull_keys := PackedInt64Array()
	var bearing := {}
	# Character impulses reach Jolt after this tick's read-back. Retain
	# their material addresses until the corresponding motion is observed.
	var submitted: Array[Dictionary] = []
	var supported := false
	var pose: Transform3D
	var principal: Basis
	# Collision vertices use the local material chart. This transform
	# maps them into the body's principal frame at the centre of mass.
	var chart := Transform3D.IDENTITY
	var inertia: Vector3
	var linear: Vector3
	var spin: Vector3
	var resolved := false
	var stable := 0
	var delegated := false
	var response: int
	var stress: float
	var damage: float
	var peak: Vector3
	var face_id: int
	var world: WeakRef

	# One share of the native footprint. Keep the additional landing
	# impulse separate from the sustained weight.
	func foot_load(actor: CharacterBody3D, mass_kg: float, site: Dictionary, approach: Vector3, impact_speed: float) -> void:
		var bridge = world.get_ref()
		if not bridge or not is_instance_valid(actor) or not is_finite(mass_kg) or mass_kg<=0.: return
		var point: Vector3 = site.at
		var normal: Vector3 = site.normal
		bridge.character_contact(actor,mass_kg,point,normal)
		var speed := linear+spin.cross(point-pose.origin)
		var weight := maxf(0.,-actor.get_gravity().dot(normal))
		var share := 1. if bridge.bearing(self) else contact_share(site.supported_kg,point,normal)
		if delegated:
			# A descending platform can carry less than the rider's weight.
			# Compare the same material point at the last two world boundaries.
			# In shared free fall there is no compressive reaction at all.
			var arm := point-body.global_position
			var old_arm := pose.basis*(body.global_basis.transposed()*arm)
			var prior := linear+spin.cross(old_arm)
			speed = body.linear_velocity+body.angular_velocity.cross(arm)
			var acceleration := (speed-prior).dot(normal)*Engine.physics_ticks_per_second
			weight = clampf(weight+acceleration,0.,weight)
		var force := -normal*weight*mass_kg
		var impulse := -normal*(mass_kg*impact_speed*share)
		bridge._landings.append({"key":key,"stamp":stamp,"at":point,"normal":normal,
			"relative_velocity":approach-speed,"force":force*share,"impulse":impulse,
			"actor":actor.get_instance_id(),"section_shape":site.section_shape,
			"source":&"motor","curvature_m":site.curvature_m,"radius_m":0.,"radius_basis":&"point"})

	func contact_share(other_mass: float, at: Vector3, axis: Vector3) -> float:
		var frame := body.global_transform if delegated else pose
		var torque := frame.basis.transposed()*((at-frame.origin).cross(axis))
		var mobility := 1./body.mass+torque.dot(torque/body.inertia)
		return 1./(1.+other_mass*mobility)

	# To Jolt a material-controlled proxy is static. Losing a static
	# contact does not always wake a rider. Never turn off sleep for
	# the whole space or apply a second gravity impulse.
	func wake_loads(remaining := {}) -> void:
		for id: int in bearing:
			if remaining.has(id) or not is_instance_id_valid(id): continue
			var other := instance_from_id(id) as RigidBody3D
			if other and other.sleeping and not other.freeze and other.is_inside_tree():
				other.sleeping = false

	func remove() -> void:
		if not is_instance_valid(body): return
		wake_loads()
		body.remove_meta("mechanical_support")
		body.collision_layer = 0
		body.collision_mask = 0
		if body.get_parent(): body.get_parent().remove_child(body)
		body.queue_free()

func attach(w, parent: Node3D, mirror_bed: bool, bind_owner := false) -> void:
	_owner_ref = weakref(w)
	_surface.friction = w.solid_law().solid_friction
	_root = w.world_id
	_terrain = w.obstacles.duplicate()
	parent.add_child(self)
	if bind_owner:
		w.flow.ledger.world(_root).engine_binding = self
		w.generation = w.flow.ledger.current_world_generation(_root)
	_generation = w.generation
	w.flow.ledger.world(_root).components.solid_motion = _leases
	if not mirror_bed: return
	# Mirror the native infinite boundary in this physics space. Finite
	# scenery has its own real colliders, registered through register_shape.
	_bed = ground(self,w.bed_y)
	_bed.set_meta("mechanical_support",self)


static func ground(parent: Node3D, height: float) -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	floor_body.top_level = true
	# A shared floor can live under an arbitrary scene node. Only an
	# attached support sensor may receive character loads.
	parent.add_child(floor_body)
	floor_body.global_position = Vector3.UP*height
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	return floor_body


func _exit_tree() -> void:
	var w = _owner_ref.get_ref() if _owner_ref else null
	if w and w.generation==_generation and w.flow.ledger.is_alive(_root) \
			and w.flow.ledger.current_world_generation(_root)==_generation:
		var holder = w.flow.ledger.world(_root)
		if is_same(holder.components.get("solid_motion"),_leases): holder.components.erase("solid_motion")
		w.obstacles.assign(_terrain)
	_leases.clear()
	for p: Piece in pieces.values():
		if is_instance_valid(p.body): p.body.remove_meta("mechanical_support")
	pieces.clear()
	_landings.clear()


func valid(w) -> bool:
	return is_inside_tree() and _owner_ref.get_ref()==w and w.generation==_generation \
		and w.world_id==_root and w.current()


## Registered box solids participate both in liquid boundaries and the
## solid contact solve. Removing the geometry removes the support.
func register_shape(shape: CollisionShape3D, adhesion_pa := 0.) -> bool:
	if not is_instance_valid(shape) or not shape.shape is BoxShape3D or not shape.get_parent() is StaticBody3D \
			or not shape.is_inside_tree() or shape.get_world_3d()!=get_world_3d() \
			or not shape.global_basis.is_equal_approx(Basis.IDENTITY) \
			or not is_finite(adhesion_pa) or adhesion_pa<0. or _supports.size()+_terrain.size()>=128:
		return false
	var id := shape.get_instance_id()
	_support_id += 1
	_supports[id] = {"ref":weakref(shape),"strength":adhesion_pa,"index":_support_id}
	return true


func unregister_shape(shape: CollisionShape3D) -> void:
	_supports.erase(shape.get_instance_id())


func _refresh_supports(w) -> void:
	var boxes := {}
	if _bed and not is_equal_approx(_bed.global_position.y,w.bed_y):
		_bed.global_position = Vector3.UP*w.bed_y
		for p: Piece in pieces.values():
			if p.delegated: p.body.sleeping = false
	w.obstacles.assign(_terrain)
	_anchors.clear()
	_anchors.resize(2*_terrain.size())
	for id in _supports.keys():
		var item: Dictionary = _supports[id]
		var collider := item.ref.get_ref() as CollisionShape3D
		if not collider or not collider.is_inside_tree():
			_supports.erase(id)
			continue
		if collider.disabled or not collider.shape is BoxShape3D or not collider.get_parent().collision_layer: continue
		if not collider.global_basis.is_equal_approx(Basis.IDENTITY): continue
		var size: Vector3 = collider.shape.size
		boxes[id] = collider.global_transform*AABB(-size*.5,size)
		w.obstacles.append(boxes[id])
		_anchors.append(item.index)
		_anchors.append(item.strength)
	# Removing a static shape does not reliably wake bodies sleeping on it.
	# Detect the change at the world boundary, independently of its source.
	for id in _support_bounds:
		if boxes.get(id)!=_support_bounds[id]: _wake_near(_support_bounds[id])
	for id in boxes:
		if _support_bounds.get(id)!=boxes[id]: _wake_near(boxes[id])
	_support_bounds = boxes


func _wake_near(box: AABB) -> void:
	for p: Piece in pieces.values():
		if not p.delegated or not p.body.sleeping: continue
		var local := (p.body.global_transform*p.chart).affine_inverse()*box.grow(.01)
		for i in p.hull_keys.size():
			var hull := p.body.shape_owner_get_shape(p.owner_id,i) as ConvexPolygonShape3D
			var bounds := AABB(hull.points[0],Vector3.ZERO)
			for point in hull.points: bounds = bounds.expand(point)
			if not bounds.intersects(local): continue
			p.body.sleeping = false
			p.wake_loads()
			p.supported = false
			break


static func _point(raw: PackedByteArray, k: int) -> Vector3:
	return Vector3(raw.decode_float(k),raw.decode_float(k+4),raw.decode_float(k+8))


static func _basis(raw: PackedByteArray, k: int) -> Basis:
	return Basis(_point(raw,k),_point(raw,k+12),_point(raw,k+24)).orthonormalized()


func _mount(p: Piece) -> void:
	var body := RigidBody3D.new()
	body.name = "Material_%d" % p.key
	body.top_level = true
	body.freeze = true
	body.continuous_cd = true
	body.max_contacts_reported = CONTACTS
	body.physics_material_override = _surface
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3.ZERO
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.
	body.angular_damp = 0.
	body.set_meta("mechanical_support",p)
	p.body = body
	p.owner_id = body.create_shape_owner(body)
	p.world = weakref(self)


# Jolt rebuilds an installed compound for every changed child, even when
# all children just change frame together. Publish the complete edit once
# between solves, keeping the RID, geometry, inertia and load ownership.
static func _begin_compound_edit(body: RigidBody3D) -> RID:
	var rid := body.get_rid()
	var space := PhysicsServer3D.body_get_space(rid)
	if space.is_valid(): PhysicsServer3D.body_set_space(rid,RID())
	return space


static func _end_compound_edit(body: RigidBody3D, space: RID) -> void:
	if space.is_valid(): PhysicsServer3D.body_set_space(body.get_rid(),space)


# The material frame follows one stable witness. A new centre of mass
# changes this single transform, not every local hull. Remove old convex
# shapes in descending order so surviving material keeps its resources.
func _update_hulls(p: Piece, raw: PackedByteArray, cursor: int, count: int, pitch: float) -> int:
	var body := p.body
	if count == 0:
		p.wake_loads()
		p.bearing.clear()
		body.shape_owner_clear_shapes(p.owner_id)
		p.hull_keys.clear()
		return cursor
	if cursor+12 > raw.size(): return -1
	var pivot := _point(raw,cursor)
	cursor += 12
	var pending := {}
	for j in count:
		if cursor+12>raw.size(): return -1
		var n := raw.decode_u32(cursor)
		var token := raw.decode_s64(cursor+4)
		if n<4 or n>168 or pending.has(token) or cursor+12+12*n>raw.size(): return -1
		if p.resolved: pending[token] = cursor
		cursor += 12+12*n
	if not p.bearing.is_empty():
		var retained := {}
		for id: int in p.bearing:
			# A load can straddle several hulls. Their packed indices shift
			# when a neighbour retires. Check all original geometry tokens.
			var kept := true
			for token in p.bearing[id].tokens:
				if not pending.has(token):
					kept = false
					break
			if kept: retained[id] = p.bearing[id]
		p.wake_loads(retained)
	for i in range(p.hull_keys.size()-1,-1,-1):
		if pending.erase(p.hull_keys[i]): continue
		body.shape_owner_remove_shape(p.owner_id,i)
		p.hull_keys.remove_at(i)
	var axes := p.principal.transposed()
	p.chart = Transform3D(axes,axes*pivot)
	for token: int in pending:
		var pos: int = pending[token]
		var n := raw.decode_u32(pos)
		var hull := ConvexPolygonShape3D.new()
		hull.margin = minf(.00035,pitch*.018)
		hull.points = raw.slice(pos+12,pos+12+12*n).to_vector3_array()
		body.shape_owner_add_shape(p.owner_id,hull)
		p.hull_keys.append(token)
	return cursor


func _sync(w, p: Piece, raw: PackedByteArray, cursor: int) -> int:
	var stamp := raw.decode_u32(cursor+4)
	var count := raw.decode_u32(cursor+164)
	var rebuild := not p.body or stamp!=p.stamp or count>0
	if p.delegated and rebuild: _release(w,p)
	p.stable = 0 if rebuild else p.stable+1
	p.stamp = stamp
	p.mass_mg = raw.decode_s64(cursor+8)
	p.linear = _point(raw,cursor+64)
	p.spin = _point(raw,cursor+76)
	p.response = raw.decode_u32(cursor+136)
	p.stress = raw.decode_float(cursor+140)
	p.damage = raw.decode_float(cursor+144)
	p.peak = _point(raw,cursor+148)
	p.face_id = raw.decode_u32(cursor+160)
	max_ratio = maxf(max_ratio,p.stress)
	max_damage = maxf(max_damage,p.damage)
	var frame := _basis(raw,cursor+28)
	if rebuild:
		p.principal = (frame.transposed()*_basis(raw,cursor+88)).orthonormalized()
		p.inertia = _point(raw,cursor+124)
	var next := Transform3D(frame*p.principal,_point(raw,cursor+16))
	if not p.body: _mount(p)
	var body := p.body
	if rebuild:
		# Below a tenth of one represented volume the static hull would
		# give a fleck infinite effective mass against every Jolt body.
		# Keep its motion, floor and liquid contacts in the material solve.
		p.resolved = count>0 and p.mass_mg>=maxf(1000.,w.solid_law().solid_density*pow(w.quadrature.pitch,3)*1.e5)
		body.collision_layer = 1 if p.resolved else 0
		body.collision_mask = body.collision_layer
		body.mass = float(p.mass_mg)*1.e-6
		body.inertia = p.inertia.max(Vector3.ONE*1.e-10)
	cursor += HEADER
	if rebuild:
		var space := _begin_compound_edit(body)
		cursor = _update_hulls(p,raw,cursor,count,w.quadrature.pitch)
		_end_compound_edit(body,space)
		if cursor<0: return -1
	p.pose = next
	if p.delegated and not (p.response & Response.LEASED): _release(w,p)
	if not body.is_inside_tree(): add_child(body)
	if not p.delegated:
		# While matter owns the motion, the frozen proxy follows a stable
		# material point. Feeding one end moves the COM but need not reset
		# every member of the compound. Centre only on actual handoff.
		next = next*p.chart
		if not rebuild and not p.bearing.is_empty():
			# Slow settling below the probe margin is still resting.
			# Accumulated loss is caught by the next footprint query.
			var movement := body.global_position.distance_squared_to(next.origin)
			if movement>1.e-6 or body.global_basis.x.distance_squared_to(next.basis.x)>1.e-5 \
					or body.global_basis.y.distance_squared_to(next.basis.y)>1.e-5:
				p.wake_loads()
		body.global_transform = next
	return cursor


## Sensor inputs only. The character reports the same native floor hit
## that supplies the load. Rigid visitors report the manifold of their
## actual colliders, never a visual pose, guessed step clock or path.
func character_contact(actor: CharacterBody3D, mass_kg: float, at: Vector3, normal: Vector3) -> void:
	if not is_instance_valid(actor) or mass_kg<=0. or not actor.is_on_floor(): return
	_site(actor,at,normal)


func observe_body(body: RigidBody3D) -> void:
	body.max_contacts_reported = maxi(body.max_contacts_reported,16)
	_visitors[body.get_instance_id()] = weakref(body)


func _site(body: PhysicsBody3D, at: Vector3, normal: Vector3, inferred := false) -> void:
	var w = _owner_ref.get_ref()
	if not w or not at.is_finite() or not normal.is_normalized(): return
	# A peer already has a finite material interface. Do not also
	# manufacture a spherical visitor site at its Jolt proxy.
	if body.has_meta("mechanical_support") and body.get_meta("mechanical_support") is Piece: return
	# The footprint is the cap intersected by one slice of the material.
	var h: float = w.quadrature.pitch
	var radius := h
	var curvature := 0.
	for owner_id in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner_id): continue
		for i in body.shape_owner_get_shape_count(owner_id):
			var shape := body.shape_owner_get_shape(owner_id,i)
			if shape is CapsuleShape3D or shape is SphereShape3D:
				curvature = maxf(curvature,shape.radius)
				var cap := minf(curvature,h)
				radius = sqrt(cap*(2.*curvature-cap))
	var guide := (-body.global_basis.z).slide(normal)
	if guide.length_squared()<.001: guide = body.global_basis.x.slide(normal)
	var frame := Basis(guide.normalized(),normal,guide.normalized().cross(normal))
	var id := body.get_instance_id()
	var velocity: Vector3 = body.linear_velocity if body is RigidBody3D else body.velocity
	var collection := _caps if inferred else _sites
	collection[id] = {"position":at,"frame":frame,"radius":radius,"curvature":curvature,
		"body_id":id,"speed":velocity.length(),"inferred":inferred}


# A liquid does not supply a Jolt collider. A convex cap can already
# intersect it while the rigid participant is still above the bed.
func _probe_cap(body: RigidBody3D) -> void:
	var up := -body.get_gravity().normalized()
	if not up.is_normalized(): return
	var foot := Vector3.ZERO
	var found := false
	for shape_owner in body.get_shape_owners():
		if body.is_shape_owner_disabled(shape_owner): continue
		var pose := body.global_transform*body.shape_owner_get_transform(shape_owner)
		for i in body.shape_owner_get_shape_count(shape_owner):
			var shape := body.shape_owner_get_shape(shape_owner,i)
			if not (shape is CapsuleShape3D or shape is SphereShape3D): continue
			var point: Vector3 = pose.origin-up*shape.radius
			if shape is CapsuleShape3D:
				point -= pose.basis.y*signf(pose.basis.y.dot(up))*(.5*shape.height-shape.radius)
			if not found or point.dot(up)<foot.dot(up): foot = point
			found = true
	if found: _site(body,foot,up,true)


func _read_contacts() -> void:
	for id: int in _visitors.keys():
		var body: RigidBody3D = _visitors[id].get_ref()
		if not body or not body.is_inside_tree():
			_visitors.erase(id)
			_motion_samples.erase(id)
			continue
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if not state: continue
		for i in state.get_contact_count():
			var host := state.get_contact_collider_object(i) as PhysicsBody3D
			if not host: continue
			_site(body,state.get_contact_local_position(i),state.get_contact_local_normal(i).normalized())
			break
		if body.sleeping and id in _wet and not _sites.has(id):
			var hit := KinematicCollision3D.new()
			if body.test_move(body.global_transform,body.get_gravity().normalized()*.003,hit,.001,true):
				_site(body,hit.get_position(),hit.get_normal())
		# Keep discrete mechanical events distinct from the continuously
		# occupied footprint. A rolling collider's manifold may switch
		# between unrelated vertices from one tick to the next.
		_probe_cap(body)


func commit_contacts(w, dt: float) -> void:
	_read_contacts()
	var next := {}
	var previous := interfaces
	interfaces = {}
	var h: float = w.quadrature.pitch
	var witnesses := _sites.duplicate()
	witnesses.merge(_caps,true)
	_caps.clear()
	for id: int in witnesses:
		if not is_instance_id_valid(id) or not w.mass_mg: continue
		var site: Dictionary = witnesses[id]
		var pose := Transform3D(site.frame,site.position+site.frame.y*h*.25)
		var geo := {"shape":"cylinder","radius_m":site.radius,"half_length_m":h*.75}
		var sample: Dictionary = w.quadrature.measure(w,pose,geo,0,false,false)
		if sample.is_empty() or not sample.mg: continue
		var prior: Dictionary = previous.get(id,{})
		# A sweep belongs to one uninterrupted physical contact. Never
		# bridge two bodies, an air gap, a teleport or a change of side.
		var span: float = h+dt*maxf(site.speed,prior.get("speed",0.))
		if prior and site.position.distance_to(prior.position)<=span and site.frame.y.dot(prior.frame.y)>.5:
			site.start = prior.position
			site.epoch = prior.epoch
		else:
			_epoch += 1
			site.start = site.position
			site.epoch = _epoch
		site.solid_mg = sample.solid_mg
		site.liquid_mg = sample.mg-sample.solid_mg
		interfaces[id] = site
		var other = w.flow.ledger.record_for_body(instance_from_id(id))
		if other and other.world_id!=w.world_id:
			w.phase.offer_contact(w,other,site,sample.specific_j_kg,dt)
	for id: int in _sites:
		if not is_instance_id_valid(id) or not w.mass_mg: continue
		var site: Dictionary = _sites[id]
		var pose := Transform3D(site.frame,site.position+site.frame.y*h*.45)
		var geo := {"shape":"cylinder","radius_m":site.radius,"half_length_m":h*.70}
		var sample: Dictionary = w.quadrature.measure(w,pose,geo,0,false,false)
		if sample.is_empty() or sample.mg<=sample.solid_mg: continue
		var last: Dictionary = _wet.get(id,{})
		if last and last.origin.distance_to(site.position)<2.*site.radius:
			site.id = last.id
			site.origin = last.origin
		else:
			_contact_id += 1
			site.id = _contact_id
			site.origin = site.position
			w.flow.publish(str(id),w.world_id,"material_contact","mechanical",{"position":site.position},
				{"lot":w.lot,"contact":site.id},{"liquid_mg":sample.mg-sample.solid_mg})
		site.fact = "contact"
		next[id] = site
		w.observations.append(site)
	for id: int in _wet:
		if id in next: continue
		var left: Dictionary = _wet[id].duplicate()
		left.fact = "separate"
		w.observations.append(left)
		w.flow.publish(str(id),w.world_id,"material_separation","mechanical",{"position":left.position},
			{"lot":w.lot,"contact":left.id},{})
	_sites.clear()
	_wet = next


func bearing(piece: Piece) -> bool:
	if piece.delegated: return piece.supported
	return (piece.response & (Response.BEARING | Response.FIXED))!=0


func publish_shapes(w) -> bool:
	if not valid(w): return false
	var q = w.quadrature
	var cmd: PackedFloat64Array = q._params(w,12)
	cmd.append_array(_cached)
	var raw: PackedByteArray = q._evaluate(cmd)
	if raw.size()<4: return false
	var n := raw.decode_u32(0)
	var cursor := 4
	var seen := {}
	var mass := 0
	var divided := {}
	_cached = PackedFloat64Array([n])
	max_damage = 0.
	max_ratio = 0.
	for k in n:
		if cursor+HEADER>raw.size(): return false
		var id := raw.decode_u32(cursor)
		if not id or seen.has(id): return false
		var p: Piece = pieces.get(id)
		if not p:
			p = Piece.new()
			p.key = id
		cursor = _sync(w,p,raw,cursor)
		if cursor<0: return false
		_cached.append(id)
		_cached.append(p.stamp)
		mass += p.mass_mg
		seen[id] = p
		if p.face_id>_latest_face and p.response & (Response.PARTED | Response.FISSURED):
			var halves: Array = divided.get_or_add(p.face_id,[])
			halves.append(p.key)
	if mass!=w.solid_mass() or cursor!=raw.size(): return false
	for pair in divided:
		var separated: bool = (seen[divided[pair][0]].response & Response.PARTED)!=0
		if separated: fractures += 1
		else: fissures += 1
		w.observations.append({"fact":"fracture" if separated else "fissure","id":pair,"position":seen[divided[pair][0]].peak})
		_latest_face = maxi(_latest_face,pair)
		w.flow.publish(_root,_root,"brittle_response","mechanical",{"position":seen[divided[pair][0]].peak},
			{"generation":_generation,"lot":w.lot,"section_keys":divided[pair]},
			{"face_pair":pair,"separated":separated,"transferred_mg":0})
	for key in pieces:
		if not seen.has(key):
			var old: Piece = pieces[key]
			if old.delegated: _release(w,old)
			old.remove()
	pieces = seen
	delegated_count = _leases.size()
	if _in_step:
		for key in _leases: pieces[key].submitted.clear()
	# Only a continuing lease owns pending motor loads. If a phase front,
	# feed or drive took the body back, the native solve already owns them.
	for site in _pending:
		var p: Piece = pieces.get(site.key)
		if not p or not p.delegated or not (p.response & Response.LEASED) or p.stamp!=site.stamp: continue
		var impulse: Vector3 = site.force*site.dt+site.impulse
		p.body.apply_impulse(impulse,site.at-p.body.global_position)
		p.submitted.append(site)
	_pending.clear()
	return true


func begin_step(w, primary = null) -> bool:
	if not valid(w): return false
	_refresh_supports(w)
	if not is_equal_approx(_surface.friction,w.solid_law().solid_friction): _surface.friction = w.solid_law().solid_friction
	var tick := Engine.get_physics_frames()
	_in_step = tick!=_last_tick
	_last_tick = tick
	if _in_step and not _leases.is_empty() and not _read_back(w): return false
	# Offer a new lease BEFORE this interval's owner is chosen. Unfreezing
	# in publish_shapes integrated the final material step a second time
	# in Jolt. Only an accepted lease stays dynamic through the Jolt step.
	if _in_step and allow_custody:
		for p: Piece in pieces.values():
			if not p.delegated and _eligible(w,p): _delegate(w,p)
	contacts.clear()
	_pending.clear()
	applied_load_n = 0.
	incident_ns = 0.
	touching_count = 0
	for site in _landings:
		if not is_instance_id_valid(site.actor): continue
		var piece: Piece = pieces.get(site.key)
		if piece and piece.stamp==site.stamp: contacts.append(site)
	_landings.clear()
	if _in_step: _collect_rigid(w,primary if primary else w)
	if contacts.is_empty(): return true
	# Resolve each witness in the pose which was actually hit, before
	# consuming any new supply or exchanging heat in this step.
	var cmd: PackedFloat64Array = w.quadrature._params(w,14)
	cmd.append(contacts.size())
	for hit in contacts:
		cmd.append(hit.key)
		w.quadrature._put(cmd,hit.at)
	var witnesses: PackedByteArray = w.quadrature._evaluate(cmd)
	if witnesses.size()!=4*contacts.size(): return false
	for i in range(contacts.size()-1,-1,-1):
		var site := contacts[i]
		site.witness = witnesses.decode_u32(4*i)
		if not site.witness:
			contacts.remove_at(i)
			continue
		var piece: Piece = pieces[site.key]
		var pose := piece.body.global_transform if piece.delegated else piece.pose
		site.local = (pose*piece.chart).affine_inverse()*site.at
		var v := piece.body.linear_velocity if piece.delegated else piece.linear
		var omega := piece.body.angular_velocity if piece.delegated else piece.spin
		site.surface_velocity = v+omega.cross(site.at-pose.origin)
		site.stamp = piece.stamp
		site.tick = tick
		site.dt = w.quadrature._dt
		site.approach_m_s = maxf(0.,-site.relative_velocity.dot(site.normal))
		site.solved = site.get("solved",false)
		site.pending = not site.solved and piece.delegated
		if site.pending: _pending.append(site)
		# Tangential support and resting solver corrections are not
		# additional impacts. Use the closing speed along this normal.
		var drift: float = absf(w.gravity.dot(site.normal))*site.dt
		site.incident = site.impulse.length_squared()>1.e-10 and (not site.solved or site.approach_m_s>drift)
		if site.get("visitor",true) and not site.get("material_pair",false):
			touching_count += 1
			applied_load_n += site.force.length()
			if site.incident: incident_ns += site.impulse.length()
	return true


func describe(w, cmd: PackedFloat64Array) -> void:
	var law = w.solid_law()
	cmd.append_array(PackedFloat64Array([2. if law.yield_pa>0. else 1.,law.tensile_pa,law.shear_pa,law.solid_friction]))
	cmd.append_array(PackedFloat64Array([law.elastic_pa,law.compressive_pa,law.rupture_j_m2,law.structure_m,law.cleavage_bias]))
	if law.yield_pa>0.:
		cmd.append_array(PackedFloat64Array([law.yield_pa,law.softening_k.x,law.softening_k.y,
			law.hot_fraction,law.relaxation_s,law.strain_limit]))
	cmd.append_array(_anchors)
	var prior: Array[Dictionary] = []
	for key in _leases:
		if not _in_step: break
		var holder: Piece = pieces[key]
		for previous in holder.submitted:
			var seen := previous.duplicate()
			seen.at = holder.body.global_transform * holder.chart * previous.local
			seen.pending = false
			seen.solved = true
			prior.append(seen)
	cmd.append(contacts.size()+prior.size())
	for site in contacts + prior:
		cmd.append(site.witness)
		cmd.append(pieces[site.key].mass_mg)
		w.quadrature._put(cmd,site.at)
		w.quadrature._put(cmd,site.force)
		# Preserve raw observations on the world side. The structural
		# solve only needs the new impact beyond steady load.
		var boundary := not bool(site.get("visitor",true))
		var measured := boundary or bool(site.get("material_pair",false))
		w.quadrature._put(cmd,site.impulse if measured or site.incident or not site.solved else Vector3.ZERO)
		cmd.append(2 if site.pending else int(site.solved))
		cmd.append(site.get("radius_m",0.))
		cmd.append(site.get("approach_m_s",0.))
		w.quadrature._put(cmd,site.get("opposed",Vector3.ZERO))
		cmd.append(float(boundary))
		w.quadrature._put(cmd,site.normal)
	if not allow_custody or not _in_step:
		cmd.append(0.)
		return
	cmd.append(_leases.size())
	for key in _leases:
		cmd.append(key)
		cmd.append(_leases[key].stamp)
		var p: Piece = pieces[key]
		w.quadrature._put(cmd,p.linear)
		w.quadrature._put(cmd,p.spin)
		cmd.append(float(p.supported))


## A visitor caught against a stationary surface cannot give way along
## that normal. Return just this unilateral constraint to the moving
## material. Sliding, rotation and the visitor's own solve stay in Jolt.
static func _opposed_surface(visitor: RigidBody3D, outward: Vector3) -> Vector3:
	if not visitor.max_contacts_reported or visitor.sleeping: return Vector3.ZERO
	var state := PhysicsServer3D.body_get_direct_state(visitor.get_rid())
	if not state: return Vector3.ZERO
	var best := Vector3.ZERO
	var alignment := 0.5
	for i in state.get_contact_count():
		var support := state.get_contact_collider_object(i) as StaticBody3D
		if not support or support is AnimatableBody3D: continue
		if not state.get_contact_collider_velocity_at_position(i).is_zero_approx(): continue
		var direction := state.get_contact_local_normal(i).normalized()
		var score := -outward.dot(direction)
		if score > alignment:
			best = direction
			alignment = score
	return best


## A finite buffer on a compound can be occupied by contacts with its
## foundation. Read the visitor side first and then only missing pairs
## from the compound. Keep all points from the chosen side of each pair.
func _collect_rigid(w, primary) -> void:
	var visitors := {}
	var reported := {}
	var accelerations := {}
	var observed_at := {}
	var other_sites := {}
	# The visitor's manifold may be the only record of an impact on a
	# large compound. Observe it once per participant, even if another
	# member registered it. Keep thermal probes with the original owner.
	var observed: Dictionary = primary.quadrature.motion_visitors(primary)
	for id in _motion_samples.keys():
		if not observed.has(id): _motion_samples.erase(id)
	for id in observed.keys():
		var body := observed[id].get_ref() as RigidBody3D
		if not body or not body.is_inside_tree():
			_visitors.erase(id)
			_motion_samples.erase(id)
			continue
		if body.freeze or body.get_world_3d()!=get_world_3d() or body.has_meta("mechanical_support"): continue
		var previous: Dictionary = _motion_samples.get(id,{})
		observed_at[id] = previous.get("tick",_last_tick-1)
		if previous.get("tick",-2)==_last_tick-1:
			accelerations[id] = (body.linear_velocity-previous.velocity)*Engine.physics_ticks_per_second
		_motion_samples[id] = {"velocity":body.linear_velocity,"tick":_last_tick}
		if body.sleeping: continue
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if not state: continue
		for i in state.get_contact_count():
			var host := state.get_contact_collider_object(i) as RigidBody3D
			var piece := host.get_meta("mechanical_support") as Piece if host and host.has_meta("mechanical_support") else null
			if not piece or piece.world.get_ref()!=self:
				# A visitor may rest partly on ordinary scenery. Its share
				# belongs in the balance but never in the material manifold.
				other_sites.get_or_add(id,[]).append(Contact.sample(state,i,true))
				continue
			reported.get_or_add(id,{})[piece.key] = true
			_add_contact(visitors,piece,body,Contact.sample(state,i,true))

	for p: Piece in pieces.values():
		if not p.resolved: continue
		var body := p.body
		if p.delegated and body.sleeping:
			_sleeping_loads(p,visitors,reported)
			continue
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if not state: continue
		var count := state.get_contact_count()
		var up: Vector3 = -w.gravity.normalized()
		p.supported = false
		var bearings := []
		for i in count:
			var other := state.get_contact_collider_object(i) as PhysicsBody3D
			if not other or other is CharacterBody3D: continue
			var normal := state.get_contact_local_normal(i)
			if other is RigidBody3D:
				var peer := other.get_meta("mechanical_support") as Piece if other.has_meta("mechanical_support") else null
				if peer:
					# A material proxy retains a stale manifold. Prefer the
					# live side and use that same contact for its reaction.
					# Two material-controlled pieces already meet in the lot.
					var local: bool = peer.world.get_ref()==self
					if not p.delegated and (local or not peer.delegated): continue
					_material_contact(p,peer,Contact.sample(state,i))
					if local and not peer.delegated:
						_material_contact(peer,p,Contact.sample(state,i,true))
					continue
				elif other.freeze: continue
				if reported.get(other.get_instance_id(),{}).has(p.key): continue
				if other.sleeping and p.bearing.has(other.get_instance_id()): continue
				_add_contact(visitors,p,other,Contact.sample(state,i))
			elif p.delegated:
				if normal.dot(up)>.5: p.supported = true
				if state.get_contact_impulse(i).length_squared()<=1.e-10: continue
				# Preserve opposing reactions even when the body's net
				# momentum change is zero. A boundary has no pressure disc.
				var site := Contact.sample(state,i)
				site.key = p.key
				site.actor = other.get_instance_id()
				site.visitor = false
				site.radius_basis = &"point"
				site.radius_m = 0.
				site.bed = other==primary.solids._bed
				site.before = p.linear+p.spin.cross(site.at-p.pose.origin)
				_observe(p,site,body.get_gravity().length()*body.mass)
				bearings.append(site)
		if not bearings.is_empty():
			# A compound can report the same stop on several neighbouring
			# hulls. Constrain the observation only, after the solved sites
			# have been recorded. Never send this estimate to the integrator.
			var elapsed := 1./Engine.physics_ticks_per_second
			Contact.bound_estimates(bearings,(body.linear_velocity-p.linear-body.get_gravity()*elapsed)*body.mass)
		if count and not p.delegated:
			# The static contact buffer is otherwise retained across ticks.
			PhysicsServer3D.body_set_max_contacts_reported(body.get_rid(),0)
			PhysicsServer3D.body_set_max_contacts_reported(body.get_rid(),CONTACTS)
		_sleeping_loads(p,visitors,reported)

	var current := {}
	for id in visitors:
		var other := instance_from_id(id) as RigidBody3D
		if not other: continue
		var hits: Array = visitors[id]
		# Recover the load on this support from the last solved interval.
		# A paid force can unload a resting visitor without changing its
		# velocity. A one-shot impulse affects the balance, not its weight.
		var rate := Engine.physics_ticks_per_second
		var applied := Contact.input_at(other,observed_at.get(id,_last_tick-1))
		var load_force: Vector3 = other.mass*other.get_gravity()+other.constant_force+applied.get("linear",Vector3.ZERO)*rate
		var centre := other.global_transform*other.center_of_mass
		var state := PhysicsServer3D.body_get_direct_state(other.get_rid())
		if state: centre = state.transform*state.center_of_mass_local
		var torque: Vector3 = other.constant_torque+applied.get("angular",Vector3.ZERO)*rate
		if load_force.length_squared()>1.e-6:
			centre += load_force.cross(torque)/load_force.length_squared()
		var weights := _support_shares(hits,other_sites.get(id,[]),centre,-load_force.normalized())
		var acceleration: Vector3 = accelerations.get(id,Vector3.ZERO)
		if accelerations.has(id) and not other_sites.has(id) and not other.custom_integrator and not other.sleeping:
			var exchange: Vector3 = (load_force-other.mass*acceleration)/rate+applied.get("pulse",Vector3.ZERO)
			Contact.bound_estimates(hits,exchange)
		var patches: Array[Array] = []
		for i in hits.size():
			var hit: Dictionary = hits[i]
			var p: Piece = pieces[hit.key]
			var bearing_now: Dictionary = current.get_or_add(p.key,{})
			var carried: Dictionary = bearing_now.get_or_add(id,{"tokens":{},"shape":hit.shape})
			if hit.section_shape>=0 and hit.section_shape<p.hull_keys.size():
				carried.tokens[p.hull_keys[hit.section_shape]] = true
			hit.merge(Pressure.footprint(w.flow.ledger,other,hit.shape,hit.normal))
			var load := maxf(0.,-load_force.dot(hit.normal))*weights[i]
			if p.delegated:
				# An iterative manifold estimate can be tiny even under a
				# steady weight. Estimate sustained support independently of
				# the raw impulse. Never integrate either observation again.
				load = clampf(load+other.mass*acceleration.dot(hit.normal)*weights[i],0.,load)
				_observe(p,hit,load)
				continue
			hit.force = -hit.normal*load
			if not (p.response & Response.FIXED):
				hit.opposed = _opposed_surface(other,hit.normal)
			var patch: Array
			for group in patches:
				if group[0].normal.dot(hit.normal)>.9:
					patch = group
					break
			if patch.is_empty(): patches.append(patch)
			patch.append(hit)
		for patch in patches: _transmit(other,patch)
	for p: Piece in pieces.values():
		var loads: Dictionary = current.get(p.key,{})
		if not p.delegated: p.wake_loads(loads)
		p.bearing = loads


## A neighbouring piece can touch several supports or be in free fall.
## The visitor's weight estimator cannot infer that balance. Keep only
## the measured exchange here, including non-impact contact pressure.
func _material_contact(p: Piece, peer: Piece, site: Dictionary) -> void:
	if not site.normal.is_normalized() or site.measured.is_zero_approx(): return
	site.key = p.key
	site.actor = peer.body.get_instance_id()
	site.material_pair = true
	if p.delegated:
		_observe(p,site,0.)
		return
	site.relative_velocity -= p.linear+p.spin.cross(site.at-p.pose.origin)
	var fixed := (p.response & Response.FIXED)!=0
	var share := 1. if fixed else p.contact_share(peer.body.mass,site.at,site.normal)
	site.force = Vector3.ZERO
	site.impulse = site.measured*share
	contacts.append(site)


static func _support_shares(hits: Array, others: Array, centre: Vector3, up: Vector3) -> PackedFloat64Array:
	var sites := []
	var indices := PackedInt32Array()
	for i in hits.size():
		if up.dot(hits[i].normal)<=0.: continue
		sites.append(hits[i])
		indices.append(i)
	for hit: Dictionary in others:
		if up.dot(hit.normal)>0.: sites.append(hit)
	var shares := Contact.shares(sites,centre,up)
	var weights := PackedFloat64Array()
	weights.resize(hits.size())
	for i in indices.size(): weights[indices[i]] = shares[i]
	return weights


func _add_contact(by_body: Dictionary, p: Piece, visitor: RigidBody3D, site: Dictionary) -> void:
	if not site.normal.is_normalized() or not site.at.is_finite(): return
	site.key = p.key
	site.actor = visitor.get_instance_id()
	if not p.delegated:
		# Jolt sees a frozen proxy. Recover material velocity at this arm.
		site.relative_velocity -= p.linear+p.spin.cross(site.at-p.pose.origin)
	by_body.get_or_add(site.actor,[]).append(site)


func _sleeping_loads(p: Piece, visitors: Dictionary, reported: Dictionary) -> void:
	for id: int in p.bearing:
		if not is_instance_id_valid(id): continue
		var other := instance_from_id(id) as RigidBody3D
		if not other or not other.sleeping or not other.is_inside_tree() or other.freeze: continue
		if reported.get(id,{}).has(p.key): continue
		var down := other.get_gravity().normalized()
		var hit := KinematicCollision3D.new()
		if not other.test_move(other.global_transform,down*.005,hit,.001,true,16): continue
		for i in hit.get_collision_count():
			if hit.get_collider(i)!=p.body or hit.get_normal(i).dot(down)>=-.5: continue
			_add_contact(visitors,p,other,{"at":hit.get_position(i),"normal":hit.get_normal(i),
				"shape":p.bearing[id].shape,"section_shape":hit.get_collider_shape_index(i),
				"relative_velocity":Vector3.ZERO,"measured":Vector3.ZERO,"source":&"resting_probe"})


## The impulse is a solver estimate, not a second drive. Keep its tangent,
## and record the sustained portion separately from new impact.
func _observe(p: Piece, hit: Dictionary, steady: float) -> void:
	var dt := 1./Engine.physics_ticks_per_second
	var n: Vector3 = hit.normal
	var j: Vector3 = hit.get("estimate",hit.measured)
	var normal := maxf(0.,-j.dot(n))
	var steady_j := minf(normal,steady*dt)
	# A resting probe can estimate weight with no measured impulse.
	# Subtract only the part of the impulse that was actually reported.
	hit.force = -n*(steady if hit.get("visitor",true) else steady_j/dt)
	hit.impulse = j+n*steady_j
	hit.solved = true
	# Manifold points were sampled in the incoming pose. Advance their
	# material addresses to the pose imported at this boundary.
	if hit.source==&"manifold": hit.at = p.body.global_transform*(p.pose.affine_inverse()*hit.at)
	contacts.append(hit)


## For material-controlled receivers only, bound an estimated reaction by
## the incident normal momentum of the visitor. Split one impact across
## the real contact arms. Opposite normals remain separate constraints.
func _transmit(other: RigidBody3D, patch: Array) -> void:
	var total := 0.
	var closing := 0.
	var steady := 0.
	var dt := 1./Engine.physics_ticks_per_second
	for hit: Dictionary in patch:
		total += maxf(0.,-hit.get("estimate",hit.measured).dot(hit.normal))
		closing = maxf(closing,-hit.relative_velocity.dot(hit.normal))
		steady += hit.force.length()*dt
	var available := maxf(0.,other.mass*closing-steady)
	for hit: Dictionary in patch:
		var n: Vector3 = hit.normal
		var p: Piece = pieces[hit.key]
		var share := 1. if p.response & Response.FIXED else p.contact_share(other.mass,hit.at,n)
		if not bearing(p): hit.force *= share
		var j: Vector3 = hit.get("estimate",hit.measured)
		if total<=1.e-6:
			j = Vector3.ZERO if hit.has("estimate") else -n*(available/patch.size())
		else:
			j *= minf(1.,available/total)
		hit.impulse = j*share
		contacts.append(hit)


func _eligible(w, p: Piece) -> bool:
	if not _in_step or not allow_custody or (p.response & BUSY): return false
	# Unresolved flecks stay with their material. Jolt has no permission
	# to own solid mass or to integrate a different gravity/time base.
	var ambient := float(ProjectSettings.get_setting("physics/3d/default_gravity",9.8))
	if ambient<=0. or w.gravity.y>0. or absf(w.gravity.x)+absf(w.gravity.z)>1.e-5 \
			or absf(w.quadrature._dt*Engine.physics_ticks_per_second-1.)>.001: return false
	# A resting object can be overturned as readily as a moving one.
	# A real dynamic peer lets the solver react to both masses at once.
	return p.resolved and p.stable>=2 and (_bed!=null or shared_floor) and _terrain.is_empty()


func _delegate(w, p: Piece) -> void:
	var body := p.body
	p.supported = bearing(p)
	p.delegated = true
	p.wake_loads()
	p.bearing.clear()
	_leases[p.key] = {"generation":_generation,"stamp":p.stamp,"mg":p.mass_mg,"revision":w.revision,
		"lot":w.lot,"body":weakref(body)}
	body.gravity_scale = -w.gravity.y/float(ProjectSettings.get_setting("physics/3d/default_gravity",9.8))
	var space := _begin_compound_edit(body)
	body.shape_owner_set_transform(p.owner_id,p.chart)
	body.global_transform = p.pose
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = p.linear
	body.angular_velocity = p.spin
	_end_compound_edit(body,space)
	handed_out += 1
	_receipt(w,p,"jolt")


func _release(w, p: Piece) -> void:
	p.submitted.clear()
	var space := _begin_compound_edit(p.body)
	p.body.freeze = true
	p.body.shape_owner_set_transform(p.owner_id,Transform3D.IDENTITY)
	p.body.linear_velocity = Vector3.ZERO
	p.body.angular_velocity = Vector3.ZERO
	_end_compound_edit(p.body,space)
	p.delegated = false
	_leases.erase(p.key)
	handed_back += 1
	_receipt(w,p,"material")


func _receipt(w, p: Piece, integrator: String) -> void:
	w.flow.publish(_root,_root,"body_custody","mechanical",{"position":p.pose.origin},
		{"generation":_generation,"lot":w.lot,"section":p.key,"membership":p.stamp},
		{"motion":integrator,"moving_mg":p.mass_mg,"transferred_mg":0})


## Physics imports the synchronized nodes at the next step. Observers
## may read the same result earlier, after the physics server has stepped.
## Both paths require the very same owner, chart, membership and mass.
func append_leases(w, cmd: PackedFloat64Array, solved := false) -> bool:
	cmd.append(_leases.size())
	for key in _leases:
		var p: Piece = pieces.get(key)
		var lease: Dictionary = _leases[key]
		if not p or not p.delegated or p.stamp!=lease.stamp or lease.generation!=_generation \
				or lease.lot!=w.lot or not is_instance_valid(p.body) or lease.body.get_ref()!=p.body \
				or p.body.freeze or p.mass_mg!=lease.mg: return false
		var pose := p.body.global_transform
		var v := p.body.linear_velocity
		var spin := p.body.angular_velocity
		if solved:
			var state := PhysicsServer3D.body_get_direct_state(p.body.get_rid())
			if not state: return false
			pose = state.transform
			v = state.linear_velocity
			spin = state.angular_velocity
		if not pose.is_finite() or not v.is_finite() or not spin.is_finite(): return false
		var a := (pose.basis*p.pose.basis.transposed()).orthonormalized()
		cmd.append_array(PackedFloat64Array([key,p.stamp,pose.origin.x,pose.origin.y,pose.origin.z,
			a.x.x,a.x.y,a.x.z,a.y.x,a.y.y,a.y.z,a.z.x,a.z.y,a.z.z,
			v.x,v.y,v.z,spin.x,spin.y,spin.z]))
	return true


func observed_poses(w) -> PackedByteArray:
	var poses := PackedFloat64Array()
	if not append_leases(w,poses,true): return PackedByteArray()
	return poses.to_byte_array()


func _read_back(w) -> bool:
	var q = w.quadrature
	var cmd: PackedFloat64Array = q._params(w,13)
	if not append_leases(w,cmd): return false
	var next: PackedByteArray = q._evaluate(cmd)
	if not q._valid(w,next) or next.decode_s64(24)!=w.solid_mass() \
			or next.decode_s64(32)!=q.enthalpy_uj(): return false
	if not q._accept(next): return false
	return q._summarize(w)
