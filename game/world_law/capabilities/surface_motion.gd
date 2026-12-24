extends RefCounted
## One read-only observation after the whole group commits. Support
## reactions, dissipated work and slip have no access to cast settings.
## Identity includes the generation and material membership; no attachment
## can continue on a replacement piece with the same Jolt node.
const Contact = preload("res://world_law/capabilities/world_contact.gd")
const LIMIT := 48
const RECORD := 64


static func publish(bus: SpellReadoutBus, world, dt: float, bodies: Array = []) -> bool:
	if not bus or not world or not world.bed or not world.revision: return false
	var frames := {}
	var sites := []
	var book = world.flow.ledger
	if book.live_body(world.pin)!=world.bed: return false
	var last := bus.latest_for_world(world.pin.key,&"surface_motion")
	var before: Dictionary = last.poses if last and last.world_generation==world.pin.generation \
		and last.revision+1==world.revision else {}
	var witnesses := {}
	var pairs := {}
	for body: RigidBody3D in bodies:
		if not is_instance_valid(body) or body.freeze or not body.is_inside_tree() or body.has_meta("mechanical_support"): continue
		var owner = book.record_for_body(body)
		if not owner: continue
		var id: String = owner.world_id
		var identity := "%s:%d"%[id,book.current_world_generation(id)]
		if frames.size()>=LIMIT: break
		if frames.has(identity): continue
		var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
		if not state: continue
		var mat: String = owner.components.get("medium_profile","")
		if not mat: continue
		frames[identity] = _pose(state.transform,state.linear_velocity,state.angular_velocity)
		witnesses[body] = {"identity":identity,"material":mat,"state":state}
	for body: RigidBody3D in witnesses:
		if body.sleeping: continue
		var state: PhysicsDirectBodyState3D = witnesses[body].state
		var identity: String = witnesses[body].identity
		var mat: String = witnesses[body].material
		for i in state.get_contact_count():
			var support := state.get_contact_collider_object(i)
			var coupled := witnesses.has(support)
			if not coupled and not support is StaticBody3D: continue
			var s := Contact.sample(state,i,true)
			var velocity: Vector3 = s.relative_velocity
			var gravity := state.total_gravity
			if coupled:
				# Either body can report a rigid pair. Use the first live
				# manifold once, resolving both surface origins from it.
				var peer: Dictionary = witnesses[support]
				if pairs.has([support,body]): continue
				pairs[[body,support]] = true
				if before.has(identity) and before.has(peer.identity):
					velocity = _point_speed(before[identity],s.at)-_point_speed(before[peer.identity],s.at)
				gravity -= peer.state.total_gravity
				_jolt(sites,identity,mat,s.at,s.normal,velocity,-.5*s.measured,gravity,dt,false)
				_jolt(sites,peer.identity,peer.material,s.at,-s.normal,-velocity,.5*s.measured,gravity,dt,false)
			else:
				if before.has(identity):
					velocity = velocity.slide(s.normal)+s.normal*_point_speed(before[identity],s.at).dot(s.normal)
				_jolt(sites,identity,mat,s.at,s.normal,velocity,-s.measured,gravity,dt,
					support==world.bed)
	var skipped := 0
	for member in world.members:
		var missing := _material(member,frames,sites,dt)
		if missing<0: return false
		skipped += missing
	var count := sites.size()
	if count>LIMIT:
		sites.sort_custom(func(a,b): return a.impact_j+a.rub_j>b.impact_j+b.rub_j)
		sites.resize(LIMIT)
	return bus.publish(&"surface_motion",{"world_id":world.pin.key,"world_generation":world.pin.generation,
		"dt_s":dt,"revision":world.revision,"gravity":world.gravity,"bed_y":world.bed_y,
		"poses":frames,"sites":sites,"omitted":skipped+count-sites.size()})


static func _point_speed(frame: Dictionary, at: Vector3) -> Vector3:
	return frame.linear+frame.spin.cross(at-frame.pose.origin)


static func _pose(t: Transform3D, linear: Vector3, spin: Vector3) -> Dictionary:
	return {"pose":t,"linear":linear,"spin":spin}


static func _material(w, frames: Dictionary, sites: Array, dt: float) -> int:
	if not is_instance_valid(w.solids) or not w.quadrature: return 0
	var map := {}
	var mat: String = w.substance
	var prefix := "%s:%d:"%[w.world_id,w.generation]
	for piece in w.solids.pieces.values():
		if frames.size()>=LIMIT: break
		var key := prefix+"%d:%d"%[piece.key,piece.stamp]
		map[piece.key] = key
		if piece.delegated:
			var state := PhysicsServer3D.body_get_direct_state(piece.body.get_rid())
			if not state: return -1
			frames[key] = _pose(state.transform,state.linear_velocity,state.angular_velocity)
		else:
			frames[key] = _pose(piece.pose,piece.linear,piece.spin)
	var q = w.quadrature
	var view: PackedByteArray = q.tractions(w,LIMIT)
	if view.size()<4 or (view.size()-4)%RECORD!=0: return -1
	var omitted := int(view.decode_u32(0))-(view.size()-4)/RECORD
	if omitted<0: return -1
	for offset in range(4,view.size(),RECORD):
		var piece := view.decode_u32(offset+56)
		sites.append({"owner":map.get(piece,""),"material":mat,"at":q._point(view,offset),
			"normal":q._point(view,offset+12),"slip":q._point(view,offset+24),
			"normal_ns":view.decode_float(offset+36),"shear_ns":view.decode_float(offset+40),
			"impact_j":view.decode_float(offset+44),"rub_j":view.decode_float(offset+48),
			"wet":clampf(view.decode_float(offset+52),0.,1.),"bed":view.decode_u32(offset+60)==0})
	# Static reactions during a lease and impacts by external visitors
	# come from Jolt. Ignore deferred transfers, old proxies and estimated
	# support loads. A synthetic standing contact has no incident work.
	for s: Dictionary in w.solids.contacts:
		if s.get("source")!=&"manifold" or s.pending or not w.solids.pieces.has(s.key): continue
		var piece = w.solids.pieces[s.key]
		if piece.stamp!=s.stamp: continue
		var velocity: Vector3 = -s.relative_velocity
		if s.has("before"): velocity = velocity.slide(s.normal)+s.normal*s.before.dot(s.normal)
		var j: Vector3 = s.get("estimate",s.measured) if s.solved else s.impulse
		if s.get("material_pair",false): j *= .5
		_jolt(sites,map.get(s.key,""),mat,s.at,-s.normal,velocity,j,w.gravity,dt,s.get("bed",false))
	return omitted


## Jolt gives a manifold impulse estimate. Use only the closing part
## beyond gravity drift. Compression of a still support is not an impact.
static func _jolt(sites: Array, id: String, mat: String, at: Vector3, normal: Vector3,
		velocity: Vector3, impulse: Vector3, gravity: Vector3, dt: float, bed: bool) -> void:
	if not normal.is_normalized(): return
	var load := maxf(0.,normal.dot(impulse))
	var friction := impulse.slide(normal)
	if load<=0. and friction.is_zero_approx(): return
	var slip := velocity.slide(normal)
	var drift := absf(normal.dot(gravity))*dt
	var closing := maxf(0.,-velocity.dot(normal)-drift)
	sites.append({"owner":id,"material":mat,"at":at,"normal":normal,"slip":slip,
		"normal_ns":load,"shear_ns":friction.length(),"impact_j":.5*load*closing,
		"rub_j":maxf(0.,-friction.dot(slip)),"wet":0.,"bed":bed})
