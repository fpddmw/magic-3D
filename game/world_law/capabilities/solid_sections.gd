extends Node3D
## World-facing half of SolidCustody for a spatially resolved lot.
## Only collision shapes live here. Material and visible surfaces stay
## in the lot. No per-section ability to issue, consume or transfer it.
const Brittle = preload("res://world_law/capabilities/brittle_response.gd")
const HEADER := 168
const CONTACTS := 48
# Mirror MotionFlag in section_forces.hpp. These are observed mechanical
# states, not decisions supplied by a recipe.
enum Response { BEARING=1, LOADED=2, GUIDED=4, WET=8, FRESH=16, LEASED=32, PARTED=64, FIXED=128, FISSURED=256 }
const BUSY := Response.GUIDED | Response.WET | Response.FRESH | Response.FIXED
var _owner_ref: WeakRef
var _generation := 0
var _root := ""
var pieces := {}
var _landings := {}
var _wet := {}
# Key by the physical participant. A new event in the legacy pulse
# stream does not interrupt a wet crossing by that same participant.
var interfaces := {}
var _epoch := 0
var _sites := {}
var _caps := {}
var _visitors := {}
var _contact_id := 0
var _supports := {}
var _terrain: Array[AABB] = []
var _support_id := 0
var _anchors := PackedFloat64Array()
var _cached := PackedFloat64Array([0.])
var max_ratio := 0.
var max_damage := 0.
var contacts: Array[Dictionary] = []
var applied_load_n := 0.
var allow_custody := true
var handed_out := 0
var handed_back := 0
var fractures := 0
var fissures := 0
var _latest_face := 0
var delegated_count := 0
var _leases := {}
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
	var airborne := 0
	var delegated := false
	var response: int
	var stress: float
	var damage: float
	var peak: Vector3
	var face_id: int
	var world: WeakRef

	# One share of the native footprint. Keep the additional landing
	# impulse separate from the sustained weight.
	func foot_load(actor: CharacterBody3D, mass_kg: float, point: Vector3, normal: Vector3, impact_speed: float) -> void:
		var bridge = world.get_ref()
		if not bridge or not is_instance_valid(actor) or not is_finite(mass_kg) or mass_kg<=0.: return
		bridge.character_contact(actor,mass_kg,point,normal)
		# An unbraced piece can accelerate with the rider. The kinematic
		# motor does not supply an infinite reaction on a free splinter.
		var force := normal*minf(0.,actor.get_gravity().dot(normal))*mass_kg
		var share := 1. if (response & (Response.BEARING | Response.FIXED)) else contact_share(mass_kg,point,normal)
		# A dynamic contact already resolved by Jolt will arrive through
		# _solved_contacts. Take back motion for the sustained load.
		var impulse := Vector3.ZERO if delegated else -normal * (mass_kg * impact_speed * share)
		if not force.is_zero_approx() or not impulse.is_zero_approx():
			var feet: Dictionary = bridge._landings.get_or_add(actor.get_instance_id(),{})
			feet[key] = {"key":key,"at":point,"force":force * share,"impulse":impulse,"stamp":stamp}

	func contact_share(other_mass: float, at: Vector3, axis: Vector3) -> float:
		var torque := pose.basis.transposed()*((at-pose.origin).cross(axis))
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

func attach(w, parent: Node3D, mirror_bed: bool) -> void:
	_owner_ref = weakref(w)
	_surface.friction = w.phase.law.solid_friction
	_generation = w.generation
	_root = w.world_id
	_terrain = w.obstacles.duplicate()
	parent.add_child(self)
	w.flow.ledger.world(_root).components.solid_motion = _leases
	if not mirror_bed: return
	# Mirror the native infinite boundary in this physics space. Finite
	# scenery has its own real colliders, registered through register_shape.
	_bed = StaticBody3D.new()
	_bed.top_level = true
	_bed.set_meta("mechanical_support",self)
	add_child(_bed)
	_bed.global_position = Vector3.UP*w.bed_y
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	_bed.add_child(shape)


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
	if _bed and not is_equal_approx(_bed.global_position.y,w.bed_y):
		_bed.global_position = Vector3.UP*w.bed_y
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
		w.obstacles.append(collider.global_transform*AABB(-size*.5,size))
		_anchors.append(item.index)
		_anchors.append(item.strength)


static func _point(raw: PackedByteArray, k: int) -> Vector3:
	return Vector3(raw.decode_float(k),raw.decode_float(k+4),raw.decode_float(k+8))


static func _basis(raw: PackedByteArray, k: int) -> Basis:
	return Basis(_point(raw,k),_point(raw,k+12),_point(raw,k+24)).orthonormalized()


func _mount(p: Piece) -> void:
	var body := RigidBody3D.new()
	body.name = "Material_%d" % p.key
	body.top_level = true
	body.freeze = true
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
			var slot: int = p.bearing[id].get("section_shape",-1)
			if slot>=0 and slot<p.hull_keys.size() and pending.has(p.hull_keys[slot]):
				retained[id] = p.bearing[id]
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
		p.resolved = count>0 and p.mass_mg>=maxf(1000.,w.phase.law.solid_density*pow(w.quadrature.pitch,3)*1.e5)
		body.collision_layer = 1 if p.resolved else 0
		body.collision_mask = body.collision_layer
		body.mass = float(p.mass_mg)*1.e-6
		body.inertia = p.inertia.max(Vector3.ONE*1.e-10)
	cursor += HEADER
	if rebuild:
		cursor = _update_hulls(p,raw,cursor,count,w.quadrature.pitch)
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
		if _eligible(w,p): _delegate(w,p)
	return cursor


## Sensor inputs only. The character reports the same native floor hit
## that supplies the load. Rigid visitors report the manifold of their
## actual colliders, never a visual pose, guessed step clock or path.
func character_contact(actor: CharacterBody3D, mass_kg: float, at: Vector3, normal: Vector3) -> void:
	if not is_instance_valid(actor) or mass_kg<=0. or not actor.is_on_floor(): return
	_site(actor,at,normal)


func observe_body(body: RigidBody3D) -> void:
	body.max_contacts_reported = maxi(body.max_contacts_reported,4)
	_visitors[body.get_instance_id()] = weakref(body)


func _site(body: PhysicsBody3D, at: Vector3, normal: Vector3, inferred := false) -> void:
	var w = _owner_ref.get_ref()
	if not w or not at.is_finite() or not normal.is_normalized(): return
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
	if mass!=w.phase.solid_mg or cursor!=raw.size(): return false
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
	return true


func begin_step(w) -> bool:
	if not valid(w): return false
	_refresh_supports(w)
	if not is_equal_approx(_surface.friction,w.phase.law.solid_friction): _surface.friction = w.phase.law.solid_friction
	var tick := Engine.get_physics_frames()
	_in_step = tick!=_last_tick
	_last_tick = tick
	if _in_step and not _leases.is_empty() and not _read_back(w): return false
	contacts.clear()
	applied_load_n = 0.
	for id in _landings:
		if not is_instance_id_valid(id): continue
		for site: Dictionary in _landings[id].values():
			var piece: Piece = pieces.get(site.key)
			if not piece or piece.stamp!=site.stamp: continue
			contacts.append(site)
			applied_load_n += site.force.length()
	_landings.clear()
	_collect_rigid(w)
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
	for i in contacts.size():
		contacts[i].witness = witnesses.decode_u32(4*i)
	return true


func describe(w, cmd: PackedFloat64Array) -> void:
	var law = w.phase.law
	cmd.append_array(PackedFloat64Array([1.,law.tensile_pa,law.shear_pa,law.fracture_rate,law.solid_friction]))
	cmd.append_array(_anchors)
	cmd.append(contacts.size())
	for site in contacts:
		cmd.append(site.witness)
		cmd.append(pieces[site.key].mass_mg)
		w.quadrature._put(cmd,site.at)
		w.quadrature._put(cmd,site.force)
		w.quadrature._put(cmd,site.impulse)
		cmd.append(int(site.get("solved",false)))
		cmd.append(site.get("radius_m",0.))
		cmd.append(site.get("approach_m_s",0.))
		w.quadrature._put(cmd,site.get("opposed",Vector3.ZERO))
	if not allow_custody or not _in_step:
		cmd.append(0.)
		return
	cmd.append(_leases.size())
	for key in _leases:
		cmd.append(key)
		cmd.append(_leases[key].stamp)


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


## Reuse the existing contact reader, including sleeping supports. One
## mass on a seam may rest on multiple pieces. Distribute its weight
## across those contacts and never add sustained weight to its full impact.
func _collect_rigid(w) -> void:
	var by_actor := {}
	for p: Piece in pieces.values():
		if p.delegated:
			_solved_contacts(p)
			continue
		if not p.resolved: continue
		var current := Brittle.bearing_contacts(p.body,w.flow.ledger,p.bearing,CONTACTS,false)
		p.wake_loads(current)
		p.bearing = current
		for id in p.bearing:
			var hit: Dictionary = p.bearing[id]
			var item_body := instance_from_id(id) as RigidBody3D
			# A fellow material piece may be one of many contacts on
			# the same bed. Its reaction is paired in _solved_contacts.
			if item_body and item_body.has_meta("mechanical_support") and item_body.get_meta("mechanical_support") is Piece: continue
			if not (p.response & Response.FIXED):
				if not item_body: continue
				# The frozen proxy was infinitely heavy to Jolt. Limit
				# return by the actual contact mobility (including the
				# lever arm). A resting load still owes its full weight.
				var share := p.contact_share(item_body.mass,hit.position,hit.stress_axis)
				hit = hit.duplicate()
				hit.opposed = _opposed_surface(item_body,hit.normal)
				var extra: float = hit.impact_force_N-hit.load_N
				if not (p.response & Response.BEARING): hit.load_N *= share
				hit.impact_force_N = hit.load_N+extra*share
			var item: Dictionary = by_actor.get_or_add(id,{"hits":[],"weight":0.,"sum":0.,"impact":0.})
			item.weight = maxf(item.weight,hit.load_N)
			item.sum += hit.load_N
			var impulse := maxf(0.,float(hit.impact_force_N-hit.load_N)/Engine.physics_ticks_per_second)
			if impulse>item.impact:
				item.impact = impulse
				item.receiver = p.key
			item.hits.append([p.key,hit])
	for entry: Dictionary in by_actor.values():
		for pair: Array in entry.hits:
			var hit: Dictionary = pair[1]
			var load_n: float = entry.weight*hit.load_N/entry.sum if entry.sum>0. else 0.
			var impulse: float = entry.impact if entry.get("receiver",0)==pair[0] else 0.
			var opposed: Vector3 = hit.get("opposed",Vector3.ZERO)
			if load_n<=0. and impulse<=0. and opposed.is_zero_approx(): continue
			applied_load_n += load_n
			contacts.append({"key":pair[0],"at":hit.position,"force":-hit.normal*load_n,
				"opposed":opposed,"impulse":hit.stress_axis*impulse,
				"radius_m":hit.contact_radius_m,"approach_m_s":hit.get("v_n",0.)})


func _eligible(w, p: Piece) -> bool:
	if not _in_step or not allow_custody or (p.response & BUSY):
		p.airborne = 0
		return false
	if p.response & (Response.BEARING | Response.LOADED): p.airborne = 0
	else: p.airborne += 1
	# Unresolved flecks stay with their material. Jolt has no permission
	# to own solid mass or to integrate a different gravity/time base.
	var ambient := float(ProjectSettings.get_setting("physics/3d/default_gravity",9.8))
	if ambient<=0. or w.gravity.y>0. or absf(w.gravity.x)+absf(w.gravity.z)>1.e-5 \
			or absf(w.quadrature._dt*Engine.physics_ticks_per_second-1.)>.001: return false
	if not p.resolved: return false
	return (p.response & Response.PARTED)!=0 or (p.stable>=2 and p.airborne>=3)


func _delegate(w, p: Piece) -> void:
	var body := p.body
	p.delegated = true
	p.wake_loads()
	p.bearing.clear()
	_leases[p.key] = {"generation":_generation,"stamp":p.stamp,"mg":p.mass_mg,"revision":w.revision,
		"lot":w.lot,"body":weakref(body)}
	body.gravity_scale = -w.gravity.y/float(ProjectSettings.get_setting("physics/3d/default_gravity",9.8))
	body.shape_owner_set_transform(p.owner_id,p.chart)
	body.global_transform = p.pose
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = p.linear
	body.angular_velocity = p.spin
	handed_out += 1
	_receipt(w,p,"jolt")


func _release(w, p: Piece) -> void:
	p.body.freeze = true
	p.body.shape_owner_set_transform(p.owner_id,Transform3D.IDENTITY)
	p.body.linear_velocity = Vector3.ZERO
	p.body.angular_velocity = Vector3.ZERO
	p.delegated = false
	p.airborne = 0
	_leases.erase(p.key)
	handed_back += 1
	_receipt(w,p,"material")


func _receipt(w, p: Piece, integrator: String) -> void:
	w.flow.publish(_root,_root,"body_custody","mechanical",{"position":p.pose.origin},
		{"generation":_generation,"lot":w.lot,"section":p.key,"membership":p.stamp},
		{"motion":integrator,"moving_mg":p.mass_mg,"transferred_mg":0})


## Sample Jolt once, before any local query for a new inlet, heat or
## force. The material frame moves with the body, including its feed sites.
func _read_back(w) -> bool:
	var q = w.quadrature
	var cmd: PackedFloat64Array = q._params(w,13)
	cmd.append(_leases.size())
	for key in _leases:
		var p: Piece = pieces.get(key)
		var lease: Dictionary = _leases[key]
		if not p or not p.delegated or p.stamp!=lease.stamp or lease.generation!=_generation \
				or lease.lot!=w.lot or not is_instance_valid(p.body) or lease.body.get_ref()!=p.body \
				or p.body.freeze or p.mass_mg!=lease.mg: return false
		var pose := p.body.global_transform
		if not pose.is_finite() or not p.body.linear_velocity.is_finite() or not p.body.angular_velocity.is_finite(): return false
		cmd.append(key)
		cmd.append(p.stamp)
		q._put(cmd,pose.origin)
		q._basis(cmd,(pose.basis*p.pose.basis.transposed()).orthonormalized())
		q._put(cmd,p.body.linear_velocity)
		q._put(cmd,p.body.angular_velocity)
	var next: PackedByteArray = q._evaluate(cmd)
	if not q._valid(w,next) or next.decode_s64(24)!=w.phase.solid_mg \
			or next.decode_s64(32)!=q.state.decode_s64(32): return false
	q.state = next
	return q._summarize(w)


## The contact impulse has already changed Jolt velocity. Only its
## distribution is needed for the finite section solve. Use net momentum
## change as a bound on a single manifold's impact estimate.
func _solved_contacts(p: Piece) -> void:
	var state := PhysicsServer3D.body_get_direct_state(p.body.get_rid())
	if not state or not state.get_contact_count() or p.body.sleeping: return
	var groups := {}
	var total := 0.
	var dt := 1./Engine.physics_ticks_per_second
	var dv := p.body.linear_velocity-p.linear-p.body.get_gravity()*dt
	for i in state.get_contact_count():
		var j := state.get_contact_impulse(i)
		var n := state.get_contact_local_normal(i).normalized()
		var at := state.get_contact_local_position(i)
		if j.dot(n)<0.: j = -j
		var v := state.get_contact_local_velocity_at_position(i) - state.get_contact_collider_velocity_at_position(i)
		var other := state.get_contact_collider_id(i)
		var obstacle := state.get_contact_collider_object(i) as PhysicsBody3D
		var peer: Piece = null
		if obstacle and obstacle.has_meta("mechanical_support") and obstacle.get_meta("mechanical_support") is Piece:
			peer = obstacle.get_meta("mechanical_support")
			var arm: Vector3 = at-peer.pose.origin
			var incoming := maxf(0.,-v.dot(n))
			var dual := p.pose.basis.transposed()*((at-p.pose.origin).cross(n))
			var reaction := peer.pose.basis.transposed()*arm.cross(n)
			var mobility := 1./p.body.mass+dual.dot(dual/p.body.inertia)
			if not (peer.response & Response.FIXED):
				mobility += 1./peer.body.mass+reaction.dot(reaction/peer.body.inertia)
			j = n*minf(j.length(),(incoming+p.body.get_gravity().length()*dt)/mobility)
		if j.is_zero_approx() and not peer: j = n*maxf(0.,minf(dv.dot(n),-v.dot(n)))*p.body.mass
		if not j.is_finite() or j.is_zero_approx(): continue
		if not groups.has(other) or j.length_squared()>groups[other].impulse.length_squared():
			groups[other] = {"key":p.key,"at":at,"force":Vector3.ZERO,"impulse":j,
				"relative_velocity":v,"solved":true,"peer":peer}
	for site: Dictionary in groups.values(): total += site.impulse.length()
	var budget := (dv.length()+p.body.get_gravity().length()*dt)*p.body.mass
	for site: Dictionary in groups.values():
		site.impulse *= minf(1.,budget/maxf(1.e-8,total))
		var peer: Piece = site.peer
		site.erase("peer")
		contacts.append(site)
		if peer and not peer.delegated and peer.world.get_ref()==self:
			contacts.append({"key":peer.key,"at":site.at,"force":Vector3.ZERO,
				"impulse":-site.impulse,"relative_velocity":-site.relative_velocity})

