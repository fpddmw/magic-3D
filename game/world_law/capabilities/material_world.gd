extends RefCounted
## Assembly boundary for an existing MaterialFlow. No spell, presentation,
## population, water source or energy grant is implied by a world step.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Sections = preload("res://world_law/capabilities/solid_sections.gd")
const Atmosphere = preload("res://world_law/capabilities/air_volume.gd")
const Gas = preload("res://world_law/capabilities/reactive_mixture.gd")
var flow: Flow
var air: Atmosphere
var primary: RefCounted
var members: Array = []
var gravity := Vector3.DOWN*9.81
var bed_y := 0.
var bed: StaticBody3D
var pin := {}
var revision := 0
var _stepping := false


func _init(source: Flow) -> void:
	flow = source


## Optional infinite floor matching the material boundary. Rigid-only
## populations may need it too. Never build one floor per participant.
func floor_at(parent: Node3D, key: String, height: float) -> bool:
	if _stepping or bed or not parent or not parent.is_inside_tree() or not is_finite(height) \
			or key.is_empty() or flow.ledger.world(key): return false
	bed_y = height
	bed = Sections.ground(parent,height)
	if not flow.ledger.create_world(key,"world",bed): return false
	pin = flow.ledger.world_address(key)
	for owner in members:
		if is_instance_valid(owner.solids): owner.solids._bed = bed
	return true


func register(owner) -> bool:
	if _stepping or not owner or owner in members or owner.flow!=flow or not owner.current(): return false
	if not is_equal_approx(owner.bed_y,bed_y) or not owner.gravity.is_equal_approx(gravity): return false
	var existing: WeakRef = flow.ledger.world(owner.world_id).components.get("material_world")
	if existing and existing.get_ref(): return false
	if owner.quadrature and (is_instance_valid(owner.quadrature.air_volume) \
			or owner.quadrature.coordinator() or owner.quadrature._peers): return false
	if primary:
		if not primary.share_motion(owner): return false
	else:
		if air and not air.couple(owner): return false
		primary = owner
	if bed and is_instance_valid(owner.solids): owner.solids._bed = bed
	flow.ledger.world(owner.world_id).components.material_world = weakref(self)
	if air and owner.phase: owner.dispersed.air_volume = air
	members.append(owner)
	return true


## Re-root the solver call without changing any inventory or physical owner.
func unregister(owner) -> bool:
	if _stepping or owner not in members: return false
	if owner==primary and members.size()>1:
		for peer in members:
			if peer!=owner and (not peer.current() or not is_instance_valid(peer.solids)): return false
		if air and not air.current(): return false
	var holder = flow.ledger.world(owner.world_id)
	if holder and flow.ledger.current_world_generation(owner.world_id)==owner.generation: holder.components.erase("material_world")
	if bed and is_instance_valid(owner.solids) and owner.solids._bed==bed: owner.solids._bed = null
	if air and owner.phase: owner.dispersed.air_volume = null
	members.erase(owner)
	if owner!=primary:
		primary.unshare_motion(owner)
	else:
		if air: air.uncouple(owner)
		for peer in members: owner.unshare_motion(peer)
		primary = null if members.is_empty() else members[0]
		if primary and air and not air.couple(primary): return false
		for peer in members:
			if peer!=primary and not primary.share_motion(peer): return false
	if owner.quadrature:
		owner.quadrature.interfaces.clear()
		owner.quadrature.air_contact.clear()
	return true


func atmosphere(parent: Node3D, key: String, box: AABB, pitch: float, wind := Vector3.ZERO,
		has_ground := true) -> bool:
	if _stepping or air or not parent or not parent.is_inside_tree() or not wind.is_finite(): return false
	var a := Atmosphere.new()
	a.gravity = gravity
	a.wind = wind
	a.ground = has_ground
	parent.add_child(a)
	if not a.bind(flow.ledger,key,box,pitch) or (primary and not a.couple(primary)):
		a.free()
		return false
	air = a
	for owner in members:
		if owner.phase: owner.dispersed.air_volume = air
	return true


func mixture(outside: float, initial: float) -> bool:
	if _stepping or not air or not (outside>=0. and outside<=1. and initial>=0. and initial<=1.): return false
	var gas := Gas.new()
	gas.initial = initial
	gas.outside = outside
	return gas.bind(air,flow)


## Take the completed Jolt interval before anyone selects or delivers.
## Air and material then commit a single joint step. Observers drain later.
func advance(dt: float, intervene := Callable()) -> bool:
	if _stepping or not is_finite(dt) or dt<=0. or dt>.1: return false
	_stepping = true
	var ok := _step(dt,intervene)
	_stepping = false
	if ok: revision += 1
	return ok


func _step(dt: float, intervene: Callable) -> bool:
	for owner in members:
		if not owner.current() or not owner.begin_world_step(): return false
	if intervene.is_valid(): intervene.call(dt)
	if air and not air.advance(dt): return false
	return not primary or primary.advance(dt)


func publish_air(bus, dt: float) -> bool:
	return not air or not air.reaction or air.reaction.publish(bus,dt)
