extends RefCounted
## A metered right to maintain an action, independent of both the observed
## component and the carrier molecules. The ledger owns the only balance.
## No renderer, prescribed path, fallback source or material lot lives here.
const Influence = preload("res://world_law/capabilities/motion_influence.gd")
const Measure = preload("res://world_law/capabilities/region_measure.gd")
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
var evidence := ""
var track := 0
var last_seen := -1
var state := "waiting"
var source_lost := false
var effect
var relation
var _terms: Dictionary
var _pin: Dictionary
var _actor: String
var _ticket: Dictionary
var _id: String
var _queue: ChannelReceipt.TickQueue
var _unit: String
var _channel: String
var _sites := {}
var _pending := -1
var _reserved := 0
var _end := ""
var _issued := 0
var _requested := 0
var _spent := 0
var _revoked := 0
var _radius := 0.
var _axis := Vector3.ZERO
var _local_axis := Vector3.ZERO
var _witness := Vector3.ZERO
var _air: WeakRef
var _final := false
var _kinetic := false
var _frame := Frame.new()


func _init(r, op: Dictionary, sample: Dictionary, node_id: String) -> void:
	_pin = sample.pin.duplicate()
	_air = weakref(sample.air)
	_ticket = sample.ticket.duplicate()
	_actor = r._actor
	_id = r.cast_id+"/share/"+node_id
	_queue = r._queue
	_terms = op.holding
	evidence = _terms.evidence
	_kinetic = op.has("motion")
	_unit = "kinetic" if _kinetic else "thermal_J"
	_channel = "mechanical" if _kinetic else "thermal"
	_radius = op.subject.spatial.geometry.radius_m


func status() -> Dictionary:
	return {"id":_id,"evidence":evidence,"track":track,"last_seen":last_seen,
		"source_lost":source_lost,"state":state,"asked_uj":_requested,"received_uj":_issued,
		"spent_uj":_spent,"released_uj":_revoked,"balance_uj":effect.remaining_micro if effect else 0,
		"centre":_frame.pose.origin,"axis":_axis,"sites":_sites.size(),"witness":_witness,
		"points":effect.geometry.points.duplicate() if effect else PackedVector3Array()}


func closed() -> bool:
	return not _end.is_empty()


func _address(air, actor: String, ticket: Dictionary) -> bool:
	return air.current() and air.pin==_pin and actor==_actor and ticket==_ticket \
			and air.ledger.control_ticket(air.world_id)==ticket


func _valid(air) -> bool:
	return effect and air.ledger.effect(_id)==effect and effect.unit==_unit \
			and air.ledger.relation(_id+"/control")==relation and relation.supplied \
			and not relation.suppressed and _actor in relation.controllers


func _receipt(air, kind: String, at: Vector3, delta: Dictionary) -> void:
	var receipt := ChannelReceipt.committed(_id+"/"+kind+"/"+str(air.step),_id,air.world_id,kind,
		_channel,{"position":at},{"pin":_pin,"observation":evidence,"track":track,
		"step":air.step,"unit":_unit},delta)
	_queue.enqueue(receipt)


## Exactly one initial choice. Any interruption, merge, split, occlusion
## or missed observation closes intake. Never bind the nearest successor.
func _choose(air, origin: Vector3) -> Dictionary:
	if source_lost or (track and last_seen+1!=air.step): return {}
	var best := INF
	var result := {}
	for candidate in air.phenomena(evidence,origin):
		if not candidate.reachable or (track and candidate.id!=track): continue
		var d := origin.distance_squared_to(candidate.site)
		if d>_radius*_radius: continue
		if is_equal_approx(d,best):
			result = {}
		elif d<best:
			best=d
			result=candidate
	if result:
		track = result.id
		last_seen = air.step
		_witness = result.site
		_axis = result.axis
	return result


func draw(air, op: Dictionary, origin: Vector3, interval: float, gain: float) -> bool:
	if _pending>=0 or not _address(air,_actor,_ticket): return false
	var due := mini(roundi(_terms.capacity_j*1.e6)-_issued,floori(_terms.draw_w*gain*interval*1.e6))
	if due<=0 or source_lost: return true
	var selected := _choose(air,origin)
	if not selected:
		source_lost = true
		state = "detached" if _issued else "miss"
		_receipt(air,"observation_closed",origin,{"received_uj":_issued})
		if not _issued: close("miss")
		return true
	if not air.queue_drawdown({"receiver":self,"observation":selected,"ticket":_ticket,
			"focus":origin,"radius":_radius,"due":due,"impulse":op.get("max_force_n",0.)*interval*gain,
			"delta":op.get("max_accel_m_s2",0.)*interval*gain}): return false
	_pending = air.step
	state = "taking"
	_requested += due
	return true


## Permission can be withdrawn after planning and before the joint solve.
## A rejected bid must not debit the site or interrupt another claimant.
func confirm_draw(air, bid: Dictionary) -> bool:
	if not closed() and _pending==air.step and _address(air,_actor,bid.ticket) and (not effect or _valid(air)):
		return true
	_pending = -1
	_receipt(air,"withdraw_refused",bid.focus,{"asked_uj":bid.due,"received_uj":0})
	close("withdrawn")
	return false


## Commit from the one shared transfer. Neither quoted power, rendered
## light, reaction rate nor the wind speed is available for a second use.
func credit(air,bid: Dictionary) -> bool:
	if _pending<0 or _pending+1!=air.step or bid.observation.id!=track or bid.observation.step!=_pending \
			or bid.ticket!=_ticket or bid.observation.pin!=_pin or air.pin!=_pin: return false
	_pending = -1
	var amount: int = bid.credit
	var capacity := roundi(_terms.capacity_j*1.e6)
	if amount<0 or amount>bid.due or _issued+amount>capacity: return false
	if amount:
		if not effect:
			effect = air.ledger.create_effect(_id,_actor,_channel,_unit,amount)
			if not effect: return false
			var ends: Dictionary[String,String] = {"effect":_id,"origin":air.world_id}
			var requirements: Array[String] = ["bounded_supply","valid_control"]
			var owners: Array[String] = [_actor]
			relation = air.ledger.create_relation(_id+"/control",ends,_channel,_unit,capacity,requirements,owners)
			if not relation: return false
			relation.supplied = true
			effect.geometry = {"pin":_pin,"track":track,"evidence":evidence,"first_step":bid.observation.step}
		else:
			if not _valid(air): return false
			effect.remaining_micro+=amount
		_issued+=amount
		for sample in bid.bins:
			# Bounded quadrature of real occupied positions. Keep the
			# velocity moment; do not reset it to the reference velocity.
			var site: Dictionary = _sites.get_or_add(sample.slot,{"p":sample.p,"v":sample.v,"j":0.})
			site.j+=sample.j
			var w: float = sample.j/site.j
			site.p = site.p.lerp(sample.p,w)
			site.v = site.v.lerp(sample.v,w)
		_centre()
	_receipt(air,"withdraw",bid.focus,{"asked_uj":bid.due,"received_uj":amount,"withdrawn_j":bid.withdrawn_j,
		"source_step":bid.observation.step,"removed_impulse_ns":bid.impulse_ns,"removed_moment_nms":bid.angular_nms})
	_finalize()
	return true


func _centre() -> void:
	var weight := 0.
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var points := PackedVector3Array()
	for site in _sites.values():
		weight+=site.j
		points.append(site.p)
		p+=site.p*site.j
		v+=site.v*site.j
	_frame.previous = _frame.pose
	_frame.pose.origin = p/weight
	_frame.linear = v/weight
	effect.geometry.points = points
	effect.geometry.velocity = _frame.linear
	effect.geometry.centre = _frame.pose.origin


## A moving finite support, not a rigid object. A bounded servo competes
## with local advection. Closed faces clip each sample independently.
func _move(air, ref: Frame, dt: float, gain: float) -> bool:
	var points: PackedVector3Array = effect.geometry.points
	var flow: PackedVector3Array = air.sample(points)
	var proposed := PackedVector3Array()
	var sites := _sites.values()
	var t: float = _terms.response_s
	for i in sites.size():
		var s: Dictionary = sites[i]
		var d: Vector3 = ref.pose.origin-s.p
		# A centre of attraction does not prescribe a shape. Inside the
		# footprint the local gas is allowed to shear the stored samples.
		var goal := (ref.linear+d/(2.*t)*smoothstep(0.,_terms.width_m,d.length())).limit_length(_terms.speed_m_s)
		var v: Vector3 = s.v
		var accel: Vector3 = ((goal-v)*(2.*gain/t)+(flow[i]-v)*2.).limit_length(_terms.speed_m_s/t)
		s.v = v+accel*dt
		proposed.append(s.p+(s.v+v)*(.5*dt))
	var hits: PackedVector4Array = air.transmission(points,proposed)
	for i in sites.size():
		var s: Dictionary = sites[i]
		var result: Array = air.retain(s.p,proposed[i],hits[i],s.v)
		s.p = result[0]
		s.v = result[1]
		# Support cannot be applied outside the admitted sphere.
		if not air.bounds.has_point(s.p) or ref.pose.origin.distance_to(s.p)>_radius: return false
	_centre()
	return true


func _measure(ref: Frame) -> Measure:
	var result := Measure.new()
	var weight := 0.
	var margin := _radius
	for s in _sites.values():
		weight+=s.j
		result.points.append(s.p)
		result.cumulative.append(weight)
		margin=minf(margin,_radius-ref.pose.origin.distance_to(s.p))
	for i in result.cumulative.size(): result.cumulative[i]/=weight
	result.radius = minf(margin,_terms.width_m)
	return result


func reserve(air,actor: String,ticket: Dictionary,unit: String,quantity: int) -> bool:
	if closed() or _reserved or quantity<=0 or unit!=_unit or not _address(air,actor,ticket) or not _valid(air) \
			or effect.remaining_micro<quantity: return false
	_reserved=quantity
	return true


func advance(r, op: Dictionary, sample: Dictionary, ref: Frame, elapsed: float, interval: float, gain: float,
		dt: float, requests: Array) -> String:
	if _end: return ""
	var air=sample.air
	if not _address(air,r._actor,sample.ticket) or (effect and not _valid(air)):
		return "lost_share_control"
	if not _kinetic:
		var gas=air.reaction
		if not gas or not gas.permitted(r._actor,r._mana_id,sample.ticket) or not gas.allows(r._actor,"extract") \
				or not gas.allows(r._actor,gas.delivery_channel(op)): return "mixture_channel_denied"
	if effect and not _move(air,ref,dt,gain):
		close("out_of_reach")
		return ""
	if elapsed+1.e-8<_terms.charge_s:
		var portion := minf(_terms.charge_s-elapsed,interval)
		if not draw(air,op,ref.pose.origin,portion,gain): return "invalid_share_draw"
		if last_seen==air.step: _local_axis=ref.pose.basis.transposed()*_axis
		return ""
	if not effect or not effect.remaining_micro:
		close("exhausted" if _issued else "miss")
		return ""
	state = "sustaining"
	var measure := _measure(ref)
	if measure.radius<.002: return ""
	var due := mini(effect.remaining_micro,floori(_terms.release_w*gain*interval*1.e6))
	if due<=0: return ""
	if _kinetic:
		var load_step := Influence.new()
		var applied := op.duplicate(true)
		applied.subject.spatial.geometry.radius_m = measure.radius
		applied.power_w = minf(op.power_w,due*1.e-6/(gain*interval))
		_frame.pose.basis = ref.pose.basis
		_frame.angular = ref.angular
		if op.get("mode")=="tangent" and _local_axis.dot(Vector3(op.direction[0],op.direction[1],op.direction[2]))<0:
			applied.direction = [-op.direction[0],-op.direction[1],-op.direction[2]]
		if not load_step.configure(applied,_frame,sample.duplicate(),1.,gain,interval,dt): return "invalid_transfer"
		measure.append_support(load_step.packet)
		load_step.sample.payment = self
		if not reserve(air,r._actor,sample.ticket,"kinetic",due): return "invalid_reservation"
		requests.append(load_step)
	elif not air.reaction.release_share(self,r._actor,r._mana_id,sample.ticket,measure,due,op.get("transfer")=="excitation"):
		return "share_delivery_refused"
	return ""


## Mechanical work is available only after the common force solve.
func settle(load_step) -> void:
	settle_energy(load_step.sample.owner.get_ref(),clampi(ceili(load_step.work_j*1.e6),0,_reserved))


func settle_energy(air,charged: int) -> void:
	assert(_reserved>0 and charged>=0 and charged<=_reserved)
	var offered := _reserved
	_reserved=0
	effect.remaining_micro-=charged
	_spent+=charged
	_receipt(air,"sustain",_frame.pose.origin,{"offered_uj":offered,"spent_uj":charged,"balance_uj":effect.remaining_micro})
	if not effect.remaining_micro and not closed(): _end="exhausted"
	_finalize()


func close(why: String) -> void:
	if not _end: _end=why
	_finalize()


func _finalize() -> void:
	if _final or not _end or _pending>=0 or _reserved: return
	_final = true
	state = _end
	if relation:
		relation.supplied = false
		_revoked+=effect.remaining_micro
		effect.remaining_micro=0
		effect.geometry.final=status()
		# Releasing the outside support exports unused energy across that
		# boundary. No second burst and no credit to the caster's account.
		var air=_air.get_ref()
		if air and air.pin==_pin:
			_receipt(air,"support_closed",_frame.pose.origin,{"cause":state,"received_uj":_issued,
					"spent_uj":_spent,"exported_uj":_revoked})
