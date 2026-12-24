extends RefCounted
## A paid, one-step load. The same native request kernel is evaluated on
## Jolt's inertia or on the material's actual quadrature points.
const Quadrature = preload("res://world_law/capabilities/parcel_quadrature.gd")
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Contact = preload("res://world_law/capabilities/world_contact.gd")
const KINDS := ["counter_gravity","accelerate","impulse","brake","axial","radial","tangent",
	"inside","outside","attitude","plane"]
const SUPPORTS := ["bulk","distributed","patch"]
const action := 4
var packet := PackedFloat64Array()
var requested_ns := 0.
var applied_ns := 0.
var liquid_ns := 0.
var retained_mg := 0
var eligible_mg := 0
var witness := 0
var work_j := 0.
var impulse := Vector3.ZERO
var moment := Vector3.ZERO
var at := Vector3.ZERO
var sample: Dictionary
var source: String
var token: String
var account: String
var tick := -1
var dt := 0.
var delivered := false
var closing := false
var queue: ChannelReceipt.TickQueue
var limit_ns := 0.
var limit_j := 0.
var mechanism: String
var focus: Vector3
var _observer: Callable


static func rigid_state(body: RigidBody3D) -> Dictionary:
	if body.freeze or body.custom_integrator or body.has_meta("mechanical_support") or not body.is_inside_tree(): return {}
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if not state or state.inverse_mass<=0.: return {}
	var axes := state.transform.basis.orthonormalized()
	return {"p":state.transform*state.center_of_mass_local, "basis":axes,
		"v":state.linear_velocity, "omega":state.angular_velocity,
		"kg":body.mass, "gravity":state.total_gravity, "rigid":body,
		"inverse":state.inverse_inertia_tensor, "oriented":true}


static func matter_state(w) -> Dictionary:
	if not is_instance_valid(w) or not w.has_method("current") or not ("quadrature" in w) \
			or not w.current() or not w.quadrature or w.mass_mg<=0: return {}
	if not is_instance_valid(w.solids): return w.quadrature.bulk_motion(w)
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var omega := Vector3.ZERO
	var basis := Basis.IDENTITY
	var mg := 0
	var bits := {}
	# A current lease has the newer pose. Do not read the frozen collision
	# proxy, whose origin is a stable point on the material chart.
	for piece in w.solids.pieces.values():
		var pose: Transform3D = piece.body.global_transform if piece.delegated else piece.pose
		var linear: Vector3 = piece.body.linear_velocity if piece.delegated else piece.linear
		mg += piece.mass_mg
		p += (pose.origin-p)*(float(piece.mass_mg)/mg)
		v += (linear-v)*(float(piece.mass_mg)/mg)
		omega = piece.body.angular_velocity if piece.delegated else piece.spin
		basis = pose.basis*piece.principal.transposed()
		bits[piece.key] = piece.stamp
	var oriented: bool = bits.size()==1 and mg==w.mass_mg
	if w.phase:
		for i in w.serials.size():
			var n: int = w.sample_mg[i]-int(w.phase.frozen.get(w.serials[i],0))
			if n<=0: continue
			mg += n
			p += (w.position[i]-p)*(float(n)/mg)
			v += (w.velocity[i]-v)*(float(n)/mg)
	if mg!=w.mass_mg: return {}
	# The last fragment visited cannot supply an orientation for a group.
	if not oriented:
		basis = Basis.IDENTITY
		omega = Vector3.ZERO
	return {"p":p,"basis":basis,"v":v,"omega":omega,"kg":mg*1.e-6,
		"gravity":w.gravity,"material":w,"oriented":oriented,"parts":bits}


func configure(op: Dictionary, frame: Frame, member: Dictionary, share: float, gain: float,
		interval: float, step: float) -> bool:
	sample = member
	tick = Engine.get_physics_frames()
	dt = step
	mechanism = op.get("mode",op.ability)
	var law: Dictionary = op.motion
	# Both use the same tangential response. The region supplies
	# its local basis for an oriented path instead of a global axis.
	var kind := KINDS.find("tangent" if mechanism=="along" else mechanism)
	var support := SUPPORTS.find(law.support)
	if kind<0 or support<0 or share<=0. or gain<=0. or step<=0.: return false
	var f: Basis = frame.pose.basis
	var dir: Array = op.get("direction",[0,1,0])
	var axis := f*Vector3(dir[0],dir[1],dir[2]).normalized()
	var alpha := Vector3.ZERO
	var response: float = op.get("response_s",1.)
	focus = frame.pose.origin
	at = member.p
	retained_mg = roundi(member.kg*1.e6)
	eligible_mg = member.get("eligible",retained_mg)
	if support==2 and member.has("point"):
		at = member.point
	elif support==2:
		var offset: Array = law.offset_m
		var arm := Vector3(offset[0],offset[1],offset[2])
		if law.frame=="body":
			if not member.oriented: return false
			at += member.basis*arm
		else:
			at = focus+f*arm
		if member.has("rigid"):
			# Require occupied geometry at the point, never a virtual lever
			# arm outside the physical body.
			var body: RigidBody3D = member.rigid
			var query := PhysicsPointQueryParameters3D.new()
			query.position = at
			query.collision_mask = body.collision_layer
			var hits := body.get_world_3d().direct_space_state.intersect_point(query,32)
			if not hits.any(func(hit): return hit.collider==body): return false
	if mechanism=="attitude":
		if not member.oriented: return false
		var error: Quaternion = (f*member.basis.transposed()).orthonormalized().get_rotation_quaternion()
		if error.w<0.: error = -error
		var advance := Vector3.ZERO
		if error.get_angle()>.00001: advance = error.get_axis()*error.get_angle()
		alpha = advance/(response*response)+(frame.angular-member.omega)*(2./response)
	var amount := gain*interval/step
	var accel: float = op.get("max_accel_m_s2",0.)
	var force: float = op.get("max_force_n",0.)*amount*share
	var power: float = op.get("power_w",0.)*amount*share
	if mechanism=="impulse":
		accel = op.speed_m_s/step
		force = op.max_impulse_ns*share*gain/step
		power = op.energy_j*share*gain/step
		amount = gain
	limit_ns = force*step
	limit_j = power*step
	packet = PackedFloat64Array([kind,support])
	for x: Vector3 in [focus,frame.linear,frame.angular,axis,member.p,member.v,at,alpha]:
		Quadrature._put(packet,x)
	packet.append_array(PackedFloat64Array([op.get("radius_m",0.),op.subject.spatial.geometry.radius_m,
		law.get("patch_m",0.),op.get("speed_m_s",0.),response,accel,force,power,amount]))
	return true


## Convert the actual world tensor to three body-local second moments.
## Q = (tr(I)/2)1 - I. Six symmetric points ±sqrt(3/m)·chol(Q) have
## exactly that covariance. No assumed ordering of Jolt's principal axes.
static func _arms(s: Dictionary) -> PackedVector3Array:
	var inv: Basis = s.inverse
	if not inv.is_finite() or inv.determinant()<=0.: return []
	var f: Basis = s.basis
	var tensor := f.transposed()*inv.inverse()*f
	var trace := .5*(tensor.x.x+tensor.y.y+tensor.z.z)
	var x := sqrt(maxf(0.,trace-tensor.x.x))
	var yx := -tensor.x.y/x if x>0 else 0.
	var zx := -tensor.x.z/x if x>0 else 0.
	var y := sqrt(maxf(0.,trace-tensor.y.y-yx*yx))
	var zy := (-tensor.y.z-yx*zx)/y if y>0 else 0.
	var z := sqrt(maxf(0.,trace-tensor.z.z-zx*zx-zy*zy))
	var scale := sqrt(3./float(s.kg))
	return [f*Vector3(x,yx,zx)*scale,f*Vector3(0.,y,zy)*scale,f*Vector3(0.,0.,z)*scale]


func predict_rigid() -> bool:
	var cmd := PackedFloat64Array([30.])
	cmd.append_array(packet)
	cmd.append(dt)
	cmd.append(sample.kg)
	Quadrature._put(cmd,sample.gravity)
	Quadrature._put(cmd,sample.omega)
	Quadrature._basis(cmd,sample.inverse)
	if packet[1]==1.:
		var arms := _arms(sample)
		if arms.is_empty(): return false
		cmd.append(6)
		for arm in arms:
			Quadrature._put(cmd,sample.p+arm)
			Quadrature._put(cmd,sample.p-arm)
	else:
		cmd.append(1)
		Quadrature._put(cmd,at)
	var raw: PackedByteArray = ClassDB.class_call_static(&"MaterialQuadrature",&"evaluate",PackedByteArray(),cmd.to_byte_array())
	if raw.size()!=72: return false
	var out := raw.to_float64_array()
	impulse = Vector3(out[0],out[1],out[2])
	moment = Vector3(out[3],out[4],out[5])
	requested_ns = out[6]
	applied_ns = out[7]
	work_j = out[8]
	return impulse.is_finite() and moment.is_finite() and is_finite(work_j) and applied_ns<=limit_ns*1.0001+1.e-6


## Same midpoint convention as material transport. Apply a common scale
## only if overlapping drives would exceed one of their energy grants.
static func reconcile(loads: Array) -> void:
	if loads.size()<2: return
	var s: Dictionary = loads[0].sample
	var dv := Vector3.ZERO
	var spin := Vector3.ZERO
	for load_step in loads:
		dv += load_step.impulse/s.kg
		spin += s.inverse*load_step.moment
	var k := 1.
	for load_step in loads:
		var linear: Vector3 = load_step.impulse
		var angular: Vector3 = load_step.moment
		var bound := absf(linear.dot(s.v)+angular.dot(s.omega))+.5*absf(linear.dot(dv)+angular.dot(spin))
		if bound>load_step.limit_j: k = minf(k,load_step.limit_j/bound)
	for load_step in loads:
		load_step.impulse *= k
		load_step.moment *= k
		load_step.applied_ns *= k
		load_step.work_j = load_step.impulse.dot(s.v+dv*(.5*k))+load_step.moment.dot(s.omega+spin*(.5*k))


func post(id: String, unique: String, payer: String, receipts: ChannelReceipt.TickQueue, observe: Callable) -> void:
	source = id
	token = unique
	account = payer
	queue = receipts
	_observer = observe
	if sample.has("air"):
		var volume = sample.air
		sample.erase("air")
		sample.owner = weakref(volume)
		sample.atmospheric = true
		if sample.medium=="flame": volume.reaction.queue_load(self)
		else: volume.queue_load(self)
	elif sample.has("material"):
		var owner = sample.material
		sample.erase("material")
		sample.owner = weakref(owner)
		owner.quadrature.queue_load(self)
	else:
		Contact.drive(sample.rigid,impulse,moment,mechanism=="impulse")
		settle()


func valid_for(w, step: float) -> bool:
	if delivered or tick!=Engine.get_physics_frames() or not is_equal_approx(step,dt) \
			or sample.owner.get_ref()!=w or w.lot!=sample.lot or not w.current(): return false
	var book = w.flow.ledger
	if not book.live_body(sample.pin): return false
	var span: Dictionary = sample.get("span",{})
	if span.get("bit",0):
		if not span.owner.valid(w) or retained_mg>sample.limit_mg or span.get("lost",false): return false
	elif w.mass_mg>sample.limit_mg: return false
	if sample.has("flow_pin"):
		var handle = book.live_handle(sample.flow_pin,sample.actor)
		return handle and handle.right=="act" and handle.endpoint.get_ref()==w
	var ticket: Dictionary = book.control_ticket(sample.pin.key)
	return ticket==sample.ticket or (closing and ticket.is_empty())


func settle() -> void:
	if delivered: return
	delivered = true
	if sample.has("payment"): sample.payment.settle(self)
	var facts := {"world_generation":sample.pin.generation,"physics_tick":tick,
		"requested_ns":requested_ns,"ceiling_ns":limit_ns,"dt_s":dt,"mass_kg":sample.kg,
		"mode":mechanism,"material":sample.has("owner") and not sample.has("atmospheric"),"focus":focus,"centre":sample.p,"ceiling_j":limit_j}
	if sample.has("atmospheric"): facts.medium = sample.medium
	var applied := {"applied_impulse_Ns":impulse,"angular_impulse":moment,"through_ns":applied_ns,
		"work_j":work_j,"liquid_ns":liquid_ns}
	if sample.has("span"):
		var span: Dictionary = sample.span
		facts.basis = span.basis
		facts.phase_filter = span.phase
		applied.retained_mg = retained_mg
		applied.eligible_mg = eligible_mg
		applied.chart = witness
		if span.chart and not witness: span.lost = true
	var receipt := ChannelReceipt.committed(token,source,sample.pin.key,"motion","mechanical",
		{"position":at},facts,applied)
	receipt.account_refs.append(account)
	queue.enqueue(receipt)
	if _observer.is_valid(): _observer.call(self)
	sample = {}
	_observer = Callable()
