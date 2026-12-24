extends RefCounted
## Shared regional authority for mechanical and gas contributions. No integration,
## object creation, trajectory, or inferred connections live here.
const Measure = preload("res://world_law/capabilities/region_measure.gd")
const Mixture = preload("res://world_law/runner_ops/mixture_operations.gd")
const Influence = preload("res://world_law/capabilities/motion_influence.gd")
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Share = preload("res://world_law/capabilities/phenomenon_share.gd")
const Selection = preload("res://world_law/capabilities/material_selection.gd")
var _runner: WeakRef
var _claims := {} # One claim across simultaneous clauses on the same world.
var _serial := 0
var _paid_tick := -1
var latest: Array[Dictionary] = []
var _closing := {}
var _observations := {}

## Optional, private to one set of concurrently equipped graphs. An air
## volume is a host for many bounded contributions. Sharing its ticket
## confers no rights to a load, contents or to any other object in it.
## The first graph still acquires the ticket normally. Recheck the exact
## live ticket each time, even if the same actor re-acquired the volume.
class RegionScope:
	extends RefCounted
	var _leases := {}

	func matches(r, pin: Dictionary, ticket: Dictionary) -> bool:
		var lease: Dictionary = _leases.get(pin.key,{})
		return not lease.is_empty() and lease.book.get_ref()==r.ledger and lease.pin==pin \
			and ticket==lease.ticket and ticket.get("actor")==r._actor and lease.payer==r._mana_id

	func retain(r, pin: Dictionary, ticket: Dictionary, acquired: bool) -> bool:
		if acquired:
			_leases[pin.key] = {"book":weakref(r.ledger),"payer":r._mana_id,
				"pin":pin,"ticket":ticket,"count":1}
		elif matches(r,pin,ticket):
			_leases[pin.key].count += 1
		else: return false
		return true

	func last(r, pin: Dictionary, ticket: Dictionary) -> bool:
		if not matches(r,pin,ticket): return false
		_leases[pin.key].count -= 1
		if _leases[pin.key].count: return false
		_leases.erase(pin.key)
		return true

var _scope: RegionScope


func _init(runner) -> void:
	_runner = weakref(runner)
	_scope = runner._bindings.get("regional_scope") as RegionScope


func _candidate(rule: Dictionary, pin: Dictionary, prior: Dictionary, origin: Vector3) -> Dictionary:
	var r = _runner.get_ref()
	var book = r.ledger
	var key: String = pin.key
	var binding: Node3D = book.live_body(pin)
	if not binding or not r._eligible(rule,pin,binding): return {}
	var permit: Dictionary = book.motion_access(key,r._actor)
	if permit.is_empty(): return {}
	var ticket: Dictionary = book.control_ticket(key)
	if prior:
		if prior.pin!=pin or prior.ticket!=ticket or prior.get("flow_pin")!=permit.get("flow_pin"): return {}
	elif _claims.has(key):
		if ticket!=_claims[key].ticket or pin!=_claims[key].pin: return {}
	elif rule.radius==null:
		if ticket.get("actor")!=r._actor: return {}
	elif ticket and not (permit.has("air") and _scope and _scope.matches(r,pin,ticket)): return {}
	# Read inertia once for all terms sharing this step. A cached pose
	# never grants rights. The pin, filter and ticket above stay per term.
	if permit.has("air"):
		# A free BodySet lookup must never turn a volume of scenery into
		# another rigid member. The locus selects a bounded air volume.
		if not rule.get("air",false): return {}
		if rule.has("mixture") and not permit.air.reaction: return {}
		if rule.has("flame") and (not permit.air.reaction or not permit.air.reaction.motion_permitted(r._actor,r._mana_id)): return {}
		var air_sample: Dictionary = permit.air.selection(origin,rule.radius,rule.get("tube",{}))
		if air_sample:
			air_sample.merge({"pin":pin,"ticket":ticket,"actor":r._actor,"medium":"air"})
		return air_sample
	if rule.get("air",false): return {}
	var owner = permit.get("rigid",permit.get("material"))
	var s: Dictionary = _observations.get(owner,{})
	if s:
		s = s.duplicate()
		s.erase("lease_poses")
	else:
		s = Influence.rigid_state(owner) if permit.has("rigid") else Influence.matter_state(owner)
		if _paid_tick==Engine.get_physics_frames() and s: _observations[owner] = s.duplicate()
	if s.is_empty() or not s.p.is_finite() or not s.v.is_finite() or not s.kg>0.: return {}
	s.pin = pin
	s.ticket = ticket
	s.actor = r._actor
	if permit.has("flow_pin"): s.flow_pin = permit.flow_pin
	if permit.has("material"): s.lot = permit.material.lot
	s.medium = book.world(key).components.get("medium_profile","")
	if not s.medium and s.has("material"): s.medium = s.material.substance
	return s


func _drop(key: String, rule: Dictionary, completing: bool) -> void:
	if not _claims.has(key): return
	var claim: Dictionary = _claims[key]
	claim.rules.erase(rule.key)
	if not claim.rules.is_empty(): return
	_claims.erase(key)
	if not claim.own and not claim.get("shared",false): return
	var r = _runner.get_ref()
	if completing and _closing.has(key):
		# The last paid step can be integrated later in this same tick.
		for weak in _closing[key]:
			var load_step = weak.get_ref()
			if load_step and not load_step.delivered and load_step.sample.ticket==claim.ticket:
				load_step.closing = true
	if not claim.get("shared",false) or _scope.last(r,claim.pin,claim.ticket):
		r.ledger.revoke_control(key,claim.ticket)


func release(rule: Dictionary, completing: bool) -> void:
	if rule.has("share"): rule.share.close("released" if completing else "withdrawn")
	rule.erase("leases")
	for key in rule.get("addresses",{}): _drop(key,rule,completing)
	rule.addresses = {}
	rule.samples = []


## Observe before claiming. Never allocate a bit on every object in a
## spatial search, nor turn a dead point into a nearest-neighbour query.
func _material(s: Dictionary, prior: Dictionary, follow: Dictionary, aim: Dictionary) -> String:
	if not s.has("material"): return "skip"
	var w = s.material
	var span: Dictionary = prior.get("span",{})
	var probe := Vector3.ZERO
	var seek := 0.
	if span:
		if span.get("lost",false): return "skip"
		if span.bit and not span.owner.valid(w): return "motion_authority_lost"
	else:
		if prior: return "motion_authority_lost"
		span = {"basis":follow.basis,"phase":w.quadrature._phase(follow.phase),
			"bit":0,"chart":0,"local":Vector3.ZERO}
		if follow.basis=="component":
			var delta := Vector3(follow.offset_m[0],follow.offset_m[1],follow.offset_m[2])
			if follow.frame=="body":
				if not s.oriented: return "skip"
				probe = s.p+s.basis*delta
			else: probe = aim.position+aim.get("frame",Basis.IDENTITY)*delta
			seek = follow.seek_m
	# This observation belongs only to the preparation of one paid step.
	# Terms may share the body's pose but never the witness or authority.
	var view: Dictionary = w.quadrature.material_span(w,span,probe,seek,_observations.get(w,{}))
	if view.is_empty(): return "motion_observation_unavailable"
	if not view.retained or (follow.basis=="component" and not view.chart): return "skip"
	if seek:
		span.chart = view.chart
		span.local = view.local
		s.component = view.body
		if follow.frame=="aim": s.proximity = probe.distance_squared_to(view.point)
	if view.chart: s.point = view.point
	if view.eligible:
		s.p = view.p
		s.v = view.v
	s.span = span
	s.eligible = view.eligible
	s.kg = view.retained*1.e-6
	return ""


func _selection(rule: Dictionary, node: Dictionary, first: bool) -> String:
	var r = _runner.get_ref()
	var book = r.ledger
	var op: Dictionary = node.operations.active[0]
	var m: Dictionary = op.get("motion",{"selection":"once","members":1})
	var follow: Dictionary = m.get("follow",{})
	var aim: Dictionary = {}
	if first and follow.get("frame")=="aim":
		aim = r._aim(rule,op.scope.aim_input,op.scope.aim_binding)
		if aim.is_empty(): return "stale_aim"
	var bound: Dictionary = rule.inputs_live[rule.input]
	var previous: Dictionary = rule.get("addresses",{})
	# Both flame policies pin the same domain. Membership of *its
	# contents* is sampled on the first paid step or on every step.
	var changing: bool = m.selection=="entering" and rule.radius!=null and not rule.has("flame")
	var origin := Vector3.ZERO
	var candidates := []
	if rule.radius!=null:
		var ref: Dictionary = r._aim(rule,rule.input,op.scope.aim_binding) if op.scope.aim_input==rule.input \
			else r._resolve_port(rule,rule.input)
		if ref.is_empty(): return "stale_selection_locus"
		origin = ref.position
	if not first and not changing:
		for prior in previous.values(): candidates.append(prior.pin)
	elif rule.radius!=null:
		for record in book.bound_worlds():
			var pin: Dictionary = book.world_address(record.world_id)
			if not pin.is_empty(): candidates.append(pin)
	else: candidates = bound.bodies
	var pool: Array[Dictionary] = []
	var seen := {}
	for pin in candidates:
		# A successor can narrow the held cohort, never acquire a bystander.
		if node.has("retained") and node.retained.get(pin.key)!=pin: continue
		if seen.has(pin.key): return "duplicate_target"
		seen[pin.key] = true
		var prior: Dictionary = previous.get(pin.key,{})
		var s := _candidate(rule,pin,prior,origin)
		if s.is_empty():
			if prior and not changing: return "motion_authority_lost"
			continue
		if follow:
			var failure := _material(s,prior,follow,aim)
			if failure=="skip": continue
			if failure: return failure
		s.range_sq = origin.distance_squared_to(s.get("point",s.p)) if rule.radius!=null else 0.
		s.rank = s.get("proximity",s.range_sq)
		if rule.radius!=null and s.range_sq>rule.radius*rule.radius:
			if not changing and prior: pool.append(s)
			continue
		pool.append(s)
	pool.sort_custom(func(a,b): return a.pin.key<b.pin.key if a.rank==b.rank else a.rank<b.rank)
	if rule.radius==null and pool.size()>int(m.members): return "motion_members_exceeded"
	var selected := {}
	var samples: Array[Dictionary] = []
	var mass := 0.
	var claimable := {}
	var total := _claims.size()
	# A full region may exchange members in one step. Count any tickets
	# that serve another rule, then reserve this rule's selection afresh.
	if changing:
		for key in previous:
			if _claims.has(key) and _claims[key].rules.size()==1: total -= 1
	for s in pool:
		if selected.size()>=int(m.members): break
		var key: String = s.pin.key
		if changing and mass+s.kg>float(node.contract.mass_kg)+1.e-6: continue
		if not _claims.has(key) or (changing and previous.has(key) and _claims[key].rules.size()==1):
			if total>=int(r._limits.targets): continue
			total += 1
		if s.ticket.is_empty() and not s.has("flow_pin"): claimable[key] = {}
		if not changing and rule.radius!=null and s.range_sq>rule.radius*rule.radius:
			selected[key] = previous[key]
			continue
		mass += s.kg
		selected[key] = {"pin":s.pin,"ticket":s.ticket}
		if s.has("flow_pin"): selected[key].flow_pin = s.flow_pin
		if follow: selected[key].span = s.span
		samples.append(s)
	if first and not changing and selected.is_empty(): return "empty_motion_selection"
	if follow and not first and not changing and selected.is_empty(): return "motion_material_lost"
	# A fixed batch is indivisible at acquisition. Do not seize an
	# overweight batch, charge for it or silently choose other objects.
	if mass>float(node.contract.mass_kg)+1.e-6: return "motion_mass_exceeded"
	if first and follow and follow.basis!="current":
		for s in samples:
			var holder := Selection.new()
			if not holder.bind(s.material): return "motion_authority_lost"
			var captured := holder.retain(s.material,s.get("component",0))
			if captured.is_empty() or captured.mg!=roundi(s.kg*1.e6): return "motion_capture_unavailable"
			s.span.bit = captured.bit
			s.span.owner = holder
	var acquired := {}
	if claimable:
		acquired = book.transfer_control(claimable,r._actor,r.cast_id+"/motion")
		if acquired.is_empty(): return "control_required"
	for key in previous:
		if not selected.has(key): _drop(key,rule,false)
	for s in samples:
		var key: String = s.pin.key
		if acquired.has(key):
			s.ticket = acquired[key]
			selected[key].ticket = s.ticket
		var claim: Dictionary = _claims.get_or_add(key,{"pin":s.pin,"ticket":s.ticket,"rules":{},"own":acquired.has(key)})
		if _scope and s.has("air") and rule.radius!=null and claim.rules.is_empty():
			claim.shared = _scope.retain(r,s.pin,s.ticket,claim.own)
		claim.rules[rule.key] = true
		# Unspent headroom is common: a future inlet cannot enlarge this
		# contribution between authorization and application.
		s.limit_mg = roundi((float(node.contract.mass_kg)-mass+s.kg)*1.e6)
	rule.addresses = selected
	rule.samples = samples
	rule.selected.position = origin
	return ""


func bind(rule: Dictionary, node: Dictionary) -> String:
	rule.selected = {"type":"BodySet","bodies":[]}
	rule.occupied = true
	rule.frames = {}
	return _selection(rule,node,true)


func prepare(node: Dictionary,rule: Dictionary,controls: Dictionary,dt: float) -> float:
	var r = _runner.get_ref()
	var tick := Engine.get_physics_frames()
	if _paid_tick!=tick:
		latest.clear()
		_closing.clear()
		_observations.clear()
		_paid_tick = tick
	if node.get("motion_tick",-1)==tick:
		node.flow_error = "duplicate_motion_step"
		return 0.
	node.motion_tick = tick
	node.issue_micro = 0
	node.flow_error = _selection(rule,node,false)
	node.loads = {}
	node.support_step = {}
	if rule.has("mixture"): node.feed = {}
	if node.flow_error: return 0.
	var value: float = controls.get(rule.key,{}).get("gain",1.)
	var remaining := minf(dt,node.duration-node.elapsed)
	var open_fraction := 0.
	for op: Dictionary in node.operations.active:
		var scope: Dictionary = op.scope
		var aim: Dictionary = r._aim(rule,scope.aim_input,scope.aim_binding)
		if aim.is_empty():
			node.flow_error = "stale_aim"
			return 0.
		var frame: Frame = rule.frames.get_or_add(op.target,Frame.new())
		var now := Transform3D(aim.get("frame",Basis.IDENTITY),aim.position)
		if not frame.sample(now,dt,24.,14.): continue
		# A closed valve does not fire. Opening it a second time cannot
		# recreate an impulse already issued by this operation.
		if value<=0. or node.get("fired",{}).has(op.target): continue
		var first := 0.
		var last := remaining
		if op.has("window_s"):
			first = maxf(first,op.window_s[0]-node.elapsed)
			last = minf(last,op.window_s[1]-node.elapsed)
		var interval := last-first
		if interval<=1.e-9: continue
		var span := Vector2(first/dt,last/dt)
		var gain := value
		if op.has("motion") and op.motion.rise_s>0.:
			# A delayed opening starts its own rise, even in a long sustain.
			var opened: float = op.window_s[0] if op.has("window_s") else 0.
			gain *= smoothstep(0.,op.motion.rise_s,node.elapsed+last-opened)
		if op.has("holding"):
			if not rule.samples or (rule.has("share") and rule.share.closed()): return 0.
			var since: float = node.elapsed+first-op.get("window_s",[0.])[0]
			node.support_step = {"sample":rule.samples[0],"frame":frame,"gain":gain,
				"elapsed":since,"interval":interval,"dt":dt}
			return value*interval/remaining
		if rule.has("mixture"):
			return Mixture.prepare(r,node,rule,op,frame,value,interval,span,node.elapsed+first)*interval/remaining
		# Paid drive envelope. Only reduce admitted target speeds, radii
		# and effort. Never shrink the acquisition or support geometry.
		var drive := op
		if node.has("coil"):
			var age: float = node.elapsed+last-op.get("window_s",[0.])[0]
			var load := smoothstep(.24,2.18,age)
			drive = op.duplicate()
			match op.get("mode",""):
				"tangent":
					drive.speed_m_s *= .42+.58*smoothstep(.32,1.92,age)-.24*smoothstep(1.94,2.32,age)
				"radial":
					drive.radius_m *= 1.-.55*load
					gain *= .46+.54*load
		var weights := {}
		var total := 0.
		var extent: float = rule.radius if rule.get("air",false) else op.subject.spatial.geometry.radius_m
		for s in rule.samples:
			var distance: float = frame.pose.origin.distance_to(s.get("point",s.p))
			if distance>extent: continue
			var weight: float = s.kg if op.motion.allocation=="mass" else 1.
			if op.motion.allocation=="radial": weight = maxf(0.,1.-distance/extent)
			weights[s.pin.key] = weight
			total += weight
		if total<=0.: continue
		var requests := []
		for s in rule.samples:
			var part: float = weights.get(s.pin.key,0.)/total
			if part<=0.: continue
			var load_step := Influence.new()
			var recipient: Dictionary = s.duplicate()
			if op.motion.get("channel")=="flame":
				recipient.medium="flame"
				if op.motion.selection=="once":
					var leases: Dictionary = rule.get_or_add("leases",{})
					if not leases.has(op.target): leases[op.target]=RefCounted.new()
					recipient.lease=leases[op.target]
			if not load_step.configure(drive,frame,recipient,part,gain,interval,dt): continue
			if s.has("air"):
				var geo: Dictionary = op.subject.spatial.geometry
				# The host grid limits sampling only when it is the
				# receiver. For mobile content use the region's own width.
				var pitch: float = 0. if recipient.medium=="flame" else s.air.h
				# Project only supported geometry. This is a footprint, never proof
				# that every emission inside received a force.
				if recipient.medium=="flame" and geo.get("points_m",[]).size() in [0,2]:
					var ends := PackedVector3Array()
					for pt in geo.get("points_m",[[0,0,0],[0,0,0]]):
						ends.append(frame.pose*Vector3(pt[0],pt[1],pt[2]))
					recipient.support_ends = ends
					recipient.support_radius = geo.radius_m
				if op.get("mode")=="along" or op.motion.has("guide_frame"):
					Measure.append_path(load_step.packet,geo,frame,pitch,span)
				else:
					var measure := Measure.new()
					measure.sample(geo,frame,pitch,op.get("line_weights",[]),span)
					measure.append_support(load_step.packet)
			if s.has("rigid") and not load_step.predict_rigid():
				node.flow_error = "rigid_sample_unavailable"
				return 0.
			requests.append(load_step)
		if not requests.is_empty():
			node.loads[op.target] = requests
			open_fraction = maxf(open_fraction,interval/remaining)
	# The impulse ceiling is paid up front. Holding its input high after
	# it fired cannot keep charging the channel or deliver another kick.
	return value*open_fraction


func reconcile(nodes: Dictionary) -> void:
	_observations.clear()
	var bodies := {}
	for node in nodes.values():
		if node.get("motion_tick",-1)!=_paid_tick or node.get("flow_error","") or not node.has("loads"): continue
		for requests in node.loads.values():
			for request in requests:
				if request.sample.has("rigid"):
					bodies.get_or_add(request.sample.rigid,[]).append(request)
	for requests in bodies.values(): Influence.reconcile(requests)


func apply(node: Dictionary, job: Dictionary) -> String:
	var r = _runner.get_ref()
	if job.op.has("holding"):
		var step: Dictionary = node.support_step
		var rule: Dictionary = r._rules[node.rule]
		if not step:
			if rule.has("share"): rule.share.close("withdrawn")
			return ""
		if not rule.has("share"): rule.share = Share.new(r,job.op,step.sample,node.id)
		var batch := []
		var error: String = rule.share.advance(r,job.op,step.sample,step.frame,step.elapsed,
				step.interval,step.gain,step.dt,batch)
		if error: return error
		node.loads[job.op.target]=batch
	elif job.op.get("selection")=="mixture": return Mixture.apply(r,node)
	var requests: Array = node.loads.get(job.op.target,[])
	if not requests.is_empty() and job.op.ability=="impulse":
		node.get_or_add("fired",{})[job.op.target] = true
	for load_step in requests:
		_serial += 1
		var key: String = load_step.sample.pin.key
		_closing.get_or_add(key,[]).append(weakref(load_step))
		load_step.post(r.cast_id,r.cast_id+"/motion/"+str(_serial),r._mana_id,r._queue,
			_observe.bind(node.id,r.cast_id))
	node.loads.erase(job.op.target)
	return ""


func _observe(load_step, process: String, cast: String) -> void:
	var r = _runner.get_ref()
	if not r or r.cast_id!=cast: return
	var s: Dictionary = load_step.sample
	latest.append({"id":s.pin.key,"operation":load_step.mechanism,"site":load_step.at,
		"position":s.p,"velocity":s.v,"mass_kg":s.kg,"requested_ns":load_step.requested_ns,
		"applied_ns":load_step.applied_ns,"limit_ns":load_step.limit_ns,"impulse":load_step.impulse,
		"moment":load_step.moment,"work_j":load_step.work_j,"limit_j":load_step.limit_j,
		"retained_mg":load_step.retained_mg,"eligible_mg":load_step.eligible_mg,"chart":load_step.witness,
		"liquid_ns":load_step.liquid_ns,"tick":load_step.tick,"process":process})
	var node: Dictionary = r._nodes[process]
	if node.has("coil") and load_step.applied_ns>0.: node.last_drive = node.elapsed
	if not r.has_readout(): return
	r.publish_readout("body_custody",{"step_id":process,"process":process,"phase":"active",
		"support_ends":s.get("support_ends"),"support_radius":s.get("support_radius"),
		"medium":s.medium,"locus":load_step.at,"aim":load_step.focus,"bodies":[s.p],"velocities":[s.v],
		"masses_kg":[s.kg],"physics_tick":load_step.tick,"members":[{"world_id":s.pin.key,
		"world_generation":s.pin.generation,"medium":s.medium,"applied_impulse_Ns":load_step.impulse}]})
