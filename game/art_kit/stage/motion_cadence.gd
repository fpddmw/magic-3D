extends RefCounted
## Projection of committed motion for scene-owned atoms. One observer per
## invocation, one envelope per world generation. No pulls from the ledger.
const Coil = preload("res://art_kit/C_dynamics/CoilSnap.tres")
const Pool = preload("res://art_kit/A_carriers/form_carrier_pool.gd")
var members := {}
var _pending := {}
var _binding := {}
var _cast := ""
var _owner := ""
var _generation := 0
var _tick := -1


func bind(plan: Dictionary, cast_id: String, owner: String, generation: int) -> void:
	members.clear()
	_pending.clear()
	_binding = plan
	_cast = cast_id
	_owner = owner
	_generation = generation
	_tick = -1


func receive(kind: StringName, packet: Dictionary) -> void:
	if kind!=&"body_custody" or not packet.has("members") or not _binding: return
	if packet.get("cast_id")!=_cast or packet.get("phenomenon_id")!=_owner \
			or packet.get("phenomenon_generation")!=_generation or packet.physics_tick<=_tick: return
	var post: bool = packet.step_id==_binding.release
	if not post and packet.step_id not in _binding.prepare: return
	for i in packet.members.size():
		var m: Dictionary = packet.members[i]
		var impulse: Vector3 = m.applied_impulse_Ns
		if impulse.is_zero_approx(): continue
		var sample: Dictionary = _pending.get_or_add(m.world_id,{"gen":m.world_generation,
			"p":packet.bodies[i],"v":packet.velocities[i],"kg":packet.masses_kg[i],
			"dir":Vector3.ZERO,"hold":false,"launch":0.,"tick":packet.physics_tick})
		if sample.gen!=m.world_generation or sample.tick!=packet.physics_tick: continue
		if packet.has("support_ends"):
			sample.axis = packet.support_ends
			sample.radius = packet.support_radius
		if post:
			sample.launch += impulse.length()
		else:
			sample.hold = true
		sample.dir += impulse


func sample(dt: float, tick: int) -> void:
	if tick<=_tick: return
	_tick = tick
	for key in _pending:
		var p: Dictionary = _pending[key]
		if p.tick!=tick: continue
		if not members.has(key) or members[key].token.world_generation!=p.gen:
			var token := Pool.visual_identity({"lease_id":get_instance_id(),"lease_generation":_generation,
				"world_id":key,"world_generation":p.gen,"owner_phenomenon_id":_owner,"owner_generation":_generation})
			token.cast_id = _cast
			members[key] = Coil.bind(token)
	for key in members.keys():
		var s: Dictionary = members[key]
		var p: Dictionary = _pending.get(key,{})
		if p and p.tick!=tick: p = {}
		var hold: bool = p.get("hold",false) and not s.released
		if p:
			if p.has("axis"):
				s.axis = p.axis
				s.radius = p.radius
			s.p = p.p
			s.kg = p.kg
			s.v = p.v
		# A switch starts with the existing weight and direction. Only the
		# first actual successor impulse can punctuate this observation.
		if p.get("launch",0.)>0. and not s.released and s.weight>0.:
			var next := Coil.bind(s.token)
			if Coil.transition(next,Coil.capture_visual(s)):
				members[key] = next
				s = next
		var delivered := 0.
		if p.get("launch",0.)>0.:
			delivered = 1.-exp(-p.launch/maxf(.0001,p.kg*.00085))
		s.ink = Coil.sample(s,dt,hold,delivered,p.get("dir",Vector3.ZERO))
		if not hold and not s.released and s.weight<=0.: members.erase(key)
	_pending.clear()


func ink(world_id: String) -> Vector4:
	return members.get(world_id,{}).get("ink",Vector4.ZERO)


## Only append a pose read after the world step. No extrapolation across
## a discontinuity and no straight chord between distinct members.
func track(key: String, at: Vector3) -> void:
	var s: Dictionary = members[key]
	var path: PackedVector3Array = s.get("path",PackedVector3Array())
	if path.size() and path[-1].distance_squared_to(at)>.64: path.clear()
	path.append(at)
	if path.size()>21: path.remove_at(0)
	s.path = path
