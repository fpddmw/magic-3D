extends Node3D
## Bounded air in world coordinates. One global wind per volume. Ordinary
## sources, simultaneous motion clauses and off-axis receivers share it.
const Q = preload("res://world_law/capabilities/parcel_quadrature.gd")
const Surface = preload("res://world_law/capabilities/air_boundary.gd")
const Contact = preload("res://world_law/capabilities/world_contact.gd")
var solver: RefCounted
var ledger
var world_id := ""
var pin := {}
var bounds: AABB
var h := .2
var density := 1.21
var wave_speed := 14.
var relaxation := .34
var iterations := 12
var ground := true
var wind := Vector3.ZERO
var gravity := Vector3.DOWN*9.81
var step := 0
var interval := 0.
var observed := {}
var reaction: RefCounted
var _loads: Array = []
var _draws: Array[Dictionary] = []
const SIGNALS := ["reaction","rotation","excess"]
var _material: WeakRef
var _surfaces: Array[Surface] = []


func bind(book, key: String, box: AABB, spacing: float) -> bool:
	if solver or not is_inside_tree() or not box.is_finite() or spacing<.04 or book.world(key): return false
	solver = ClassDB.instantiate(&"MaterialQuadrature") as RefCounted
	if not solver: return false
	h = spacing
	# A nominally integral extent can divide one float step above
	# the integer (e.g. 4.8 / .24). Do not grow an extra column and
	# move the outer boundary when swapping pitch on the same domain.
	var cells := box.size/h
	var n := (cells-cells*1.1920929e-7).ceil()
	bounds = AABB(box.position,n*h)
	global_position = bounds.get_center()
	var cmd := PackedFloat64Array([33.])
	Q._put(cmd,bounds.position)
	Q._put(cmd,n)
	cmd.append_array(PackedFloat64Array([h,density,wave_speed,relaxation,iterations,int(ground)]))
	Q._put(cmd,wind)
	if _send(cmd).size()!=1: return false
	var record = book.create_world(key,"world",self)
	if not record: return false
	ledger = book
	world_id = key
	pin = ledger.world_address(key)
	record.components.medium_profile = "air"
	record.components.air_volume = weakref(self)
	return true


func current() -> bool:
	return is_instance_valid(solver) and ledger and ledger.live_body(pin)==self and global_position.is_equal_approx(bounds.get_center())


func _send(cmd: PackedFloat64Array, raw := PackedByteArray()) -> PackedByteArray:
	return solver.call(&"transact",raw,cmd.to_byte_array())


func register_shape(shape: CollisionShape3D, triangles := PackedVector3Array()) -> bool:
	if _surfaces.any(func(s): return s.collider==shape): return false
	var member := Surface.new()
	if not member.bind(shape,h,triangles): return false
	_surfaces.append(member)
	return true


func couple(medium) -> bool:
	if not current() or not medium.current() or medium.flow.ledger!=ledger: return false
	if _material and _material.get_ref()!=medium: return false
	if medium.quadrature:
		if not is_instance_valid(medium.solids) or is_instance_valid(medium.quadrature.air_volume): return false
		medium.quadrature.air_volume = self
		_material = weakref(medium)
	if medium.phase: medium.dispersed.air_volume = self
	return true


func uncouple(medium) -> void:
	if _material and _material.get_ref()==medium:
		if medium.quadrature.air_volume==self: medium.quadrature.air_volume = null
		_material = null
	if medium.phase and medium.dispersed.air_volume==self: medium.dispersed.air_volume = null


func unregister_shape(shape: CollisionShape3D) -> void:
	_surfaces = _surfaces.filter(func(s): return is_instance_valid(s.collider) and s.collider!=shape)


func selection(at: Vector3, reach: float, tube := {}) -> Dictionary:
	if not current(): return {}
	# The contract reserves continuous space. A coarser simulation
	# cannot turn a valid selection into a different spell or no load.
	var site := at.clamp(bounds.position,bounds.end)
	if at.distance_squared_to(site)>=reach*reach: return {}
	# The query sphere limits acquisition. A swept path fills at most
	# one ball plus a cylinder per segment, even when it doubles back.
	var volume := (4.*PI/3.)*pow(reach,3.)
	if tube:
		var radius: float = tube.radius_m
		var length := 0.
		var last := Vector3.ZERO
		for i in tube.points_m.size():
			var p: Array = tube.points_m[i]
			var v := Vector3(p[0],p[1],p[2])
			if i: length += v.distance_to(last)
			last = v
		volume = minf(volume,PI*radius*radius*(length+4.*radius/3.))
	return {"air":self,"p":site,"v":velocity(site),"kg":density*minf(bounds.get_volume(),volume),
			"oriented":false,"gravity":gravity}


## Physical observations only. An ID is local to the pinned air and
## signal. Nearest occupied site and centre have different meanings.
func phenomena(signal_name: String, focus: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var kind := SIGNALS.find(signal_name)
	if kind<0 or not current() or not focus.is_finite() or (kind!=1 and not reaction): return found
	var cmd := PackedFloat64Array([34.,0.,kind])
	Q._put(cmd,focus)
	var data: PackedByteArray = solver.call(&"together",[],cmd.to_byte_array())
	var f := data.to_float64_array()
	if f.size()<2 or f[0]!=step: return found
	var k := 2
	for index in int(f[1]):
		if k+17>f.size(): return []
		var count := int(f[k+16])
		if count<0 or k+17+count>f.size(): return []
		var parents := PackedInt32Array()
		for j in count: parents.append(int(f[k+17+j]))
		found.append({"pin":pin.duplicate(),"step":step,"signal":signal_name,"id":int(f[k]),
			"centre":Vector3(f[k+1],f[k+2],f[k+3]),"velocity":Vector3(f[k+4],f[k+5],f[k+6]),
			"axis":Vector3(f[k+7],f[k+8],f[k+9]),"site":Vector3(f[k+10],f[k+11],f[k+12]),
			"reachable":f[k+13]>0.,"strength":f[k+14],"cells":int(f[k+15]),"parents":parents})
		k+=17+count
	return found


func queue_drawdown(bid: Dictionary) -> bool:
	if _draws.size()>=32 or bid.observation.pin!=pin or bid.observation.step!=step \
			or not current() or ledger.control_ticket(world_id)!=bid.ticket or bid.ticket.is_empty(): return false
	_draws.append(bid)
	return true


func _pack_draws(cmd: PackedFloat64Array) -> bool:
	if not _draws: return true
	for i in range(_draws.size()-1,-1,-1):
		var bid: Dictionary = _draws[i]
		if not bid.receiver.confirm_draw(self,bid): _draws.remove_at(i)
	cmd.append(_draws.size())
	for bid in _draws:
		var obs: Dictionary = bid.observation
		if obs.step!=step or obs.pin!=pin or bid.ticket!=ledger.control_ticket(world_id): return false
		cmd.append(SIGNALS.find(obs.signal))
		cmd.append(obs.id)
		Q._put(cmd,bid.focus)
		cmd.append_array(PackedFloat64Array([bid.radius,bid.due*1.e-6,bid.impulse,bid.delta]))
	return true


## Called once after the *accepted* gas proposal or the air-only step.
## A repeated read of the solver never authorizes another credit.
func settle_draws() -> bool:
	if not _draws: return true
	var cmd := PackedFloat64Array([35.,0.])
	var data: PackedByteArray = solver.call(&"together",[],cmd.to_byte_array())
	var f := data.to_float64_array()
	if f.size()<2 or f[0]!=step or f[1]!=_draws.size(): return false
	var k := 2
	for bid in _draws:
		if k+7>f.size() or f[k]!=bid.observation.id: return false
		bid.impulse_ns = Vector3(f[k+1],f[k+2],f[k+3])
		bid.angular_nms = Vector3(f[k+4],f[k+5],f[k+6])
		if not bid.impulse_ns.is_finite() or not bid.angular_nms.is_finite() \
				or bid.impulse_ns.length()>bid.impulse*1.00001+.000001: return false
		k+=7
		var bins := []
		var total := 0.
		for j in 8:
			if k>=f.size(): return false
			var joules := f[k]
			k+=1
			if not is_finite(joules) or joules<0.: return false
			if not joules: continue
			if k+6>f.size(): return false
			total+=joules
			bins.append({"slot":j,"p":Vector3(f[k],f[k+1],f[k+2]),"v":Vector3(f[k+3],f[k+4],f[k+5]),"j":joules})
			k+=6
		if total>bid.due*1.e-6+.000001: return false
		bid.bins = bins
		bid.credit = mini(bid.due,floori(total*1.e6))
		bid.withdrawn_j = total
	if k!=f.size(): return false
	for bid in _draws:
		if not bid.receiver.credit(self,bid): return false
	_draws.clear()
	return true


func queue_load(influence) -> void:
	_loads.append(influence)


func valid_load(load_step, dt: float) -> bool:
	var s: Dictionary = load_step.sample
	if load_step.delivered or load_step.tick!=Engine.get_physics_frames() or not is_equal_approx(load_step.dt,dt) \
			or s.owner.get_ref()!=self or s.pin!=pin or load_step.retained_mg>s.limit_mg: return false
	var ticket: Dictionary = ledger.control_ticket(world_id)
	return ticket==s.ticket or (load_step.closing and ticket.is_empty())


static func _vec(f: PackedFloat32Array, start: int) -> Vector3:
	return Vector3(f[start],f[start+1],f[start+2])


static func read_load(request,f: PackedFloat32Array,j: int) -> bool:
	request.impulse = _vec(f,j)
	request.moment = _vec(f,j+3)
	request.requested_ns = f[j+6]
	request.applied_ns = f[j+7]
	request.work_j = f[j+8]
	return request.impulse.is_finite() and request.moment.is_finite() and is_finite(request.work_j) \
			and is_finite(request.requested_ns) and request.requested_ns>=0. and request.applied_ns>=0. \
			and request.applied_ns<=request.limit_ns*1.0001+.00001 and absf(request.work_j)<=request.limit_j*1.0001+.00001


func advance(dt: float) -> bool:
	if not current() or dt<=0. or _loads.size()>32: return false
	var cmd := PackedFloat64Array([34.,dt])
	Q._put(cmd,wind)
	Q._put(cmd,gravity)
	cmd.append(_loads.size())
	for request in _loads:
		if not valid_load(request,dt): return false
		cmd.append_array(request.packet)
	var wall := cmd.size()
	cmd.append(0)
	var actors := []
	var receivers := PackedFloat64Array()
	for member in _surfaces:
		var n := member.collect(dt,cmd,receivers,actors,step)
		if n<0: return false
		cmd[wall] += n
	cmd.append(actors.size())
	cmd.append_array(receivers)
	if not _pack_draws(cmd): return false
	var result: PackedByteArray
	if _material:
		var medium = _material.get_ref()
		if not medium or not medium.current() or medium.quadrature.air_volume!=self: return false
		var owners: Array = medium.quadrature.air_owners(medium)
		cmd[0] = 28.
		cmd.insert(1,owners.size())
		result = solver.call(&"together",owners,cmd.to_byte_array())
	else: result = _send(cmd)
	var f := result.to_float32_array()
	if f.size()!=10+9*(_loads.size()+actors.size()): return false
	observed = {"peak_m_s":f[0],"pulse_m_s":f[1],"divergence_rms":f[2],
			"substeps":f[3],"requested_ns":0.,"through_ns":0.,"work_j":0.,"bodies_ns":0.,"impulse":Vector3.ZERO}
	observed.centre = _vec(f,4)
	observed.kinetic_j = f[7]
	observed.gradient_j_m2 = f[8]
	observed.compression_j = f[9]
	var j := 10
	for request in _loads:
		if not read_load(request,f,j): return false
		observed.requested_ns += request.requested_ns
		observed.through_ns += request.applied_ns
		observed.work_j += request.work_j
		observed.impulse += request.impulse
		j += 9
	# Validate the full set first. Work belongs to the step just solved,
	# the same revision as heat delivery and the withdrawal receipts.
	step += 1
	interval = dt
	for request in _loads: request.settle()
	_loads.clear()
	for body in actors:
		Contact.drive(body,_vec(f,j),_vec(f,j+3),false)
		observed.bodies_ns += f[j+7]
		j += 9
	if not reaction: return settle_draws()
	return reaction.advance_air() if not _material else true


func sample(points: PackedVector3Array) -> PackedVector3Array:
	if points.is_empty(): return []
	return _send(PackedFloat64Array([35]),points.to_byte_array()).to_vector3_array()


func velocity(at: Vector3) -> Vector3:
	if not bounds.has_point(at): return wind
	return sample(PackedVector3Array([at]))[0]


## Entry fraction and the full world-space normal of the first surface.
func transmission(a: PackedVector3Array, b: PackedVector3Array) -> PackedVector4Array:
	if a.size()!=b.size() or a.is_empty(): return []
	var raw := a.to_byte_array()
	raw.append_array(b.to_byte_array())
	return _send(PackedFloat64Array([36]),raw).to_vector4_array()


func transport(points: PackedVector3Array, dt: float) -> PackedVector3Array:
	if points.is_empty(): return []
	return _send(PackedFloat64Array([37,dt]),points.to_byte_array()).to_vector3_array()


func pressures(points: PackedVector3Array) -> PackedVector3Array:
	if points.is_empty(): return []
	return _send(PackedFloat64Array([38]),points.to_byte_array()).to_vector3_array()

## Air drag per share. A single call includes the reaction from all
## shares occupying the same cell and returns the carrier velocities.
func exchange(cloud, g: Vector3, dt: float) -> PackedVector3Array:
	var cmd := PackedFloat64Array([39,dt,cloud.drag_s])
	Q._put(cmd,g)
	cmd.append(cloud.position.size())
	for i in cloud.position.size():
		Q._put(cmd,cloud.position[i])
		Q._put(cmd,cloud.velocity[i])
		cmd.append(cloud.masses[i])
		cmd.append(cloud.delays[i])
	return _send(cmd).to_vector3_array()


## Mixed gas and condensate use the same reciprocal drag integral as
## precipitation, with an individual buoyancy for each hot parcel.
func buoyant(items: Array, accelerations: PackedVector3Array, rate: float, dt: float) -> PackedVector3Array:
	var cmd := PackedFloat64Array([39,dt,rate,0,0,0,items.size()])
	for i in items.size():
		Q._put(cmd,items[i].position)
		Q._put(cmd,items[i].velocity)
		cmd.append(items[i].mg)
		cmd.append(0.)
		Q._put(cmd,accelerations[i])
	return _send(cmd).to_vector3_array()


func retain(p: Vector3, proposed: Vector3, hit: Vector4, speed: Vector3) -> Array:
	if hit.x>=1.: return [proposed,speed]
	var at := p.lerp(proposed,hit.x)
	var normal := Vector3(hit.y,hit.z,hit.w)
	if normal.is_zero_approx(): return [at,velocity(at)]
	normal = normal.normalized()
	var v := velocity(at)
	speed -= normal*(speed-v).dot(normal)
	var slip := (proposed-at).slide(normal)
	if slip.length_squared()>.00000001:
		var check := transmission(PackedVector3Array([at]),PackedVector3Array([at+slip]))
		if check: at += slip*check[0].x
	return [at,speed]


func air_density_at(points: PackedVector3Array) -> PackedVector3Array:
	if points.is_empty(): return []
	return _send(PackedFloat64Array([44]),points.to_byte_array()).to_vector3_array()


func distribute(at: PackedVector3Array, content_kg: PackedVector3Array, radius: PackedFloat32Array) -> bool:
	if at.size()!=radius.size() or at.size()!=content_kg.size(): return false
	if at.is_empty(): return true
	var cmd := PackedFloat64Array([43,at.size()])
	for i in at.size():
		Q._put(cmd,at[i])
		Q._put(cmd,content_kg[i])
		cmd.append(radius[i])
	return _send(cmd).size()==1


func pulse_samples() -> PackedByteArray:
	return _send(PackedFloat64Array([42]))
