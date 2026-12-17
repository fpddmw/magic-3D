extends RefCounted
## Per-node memory on the normal DAG. Observations are made once at the
## pre-transfer boundary. Only the parent runner can schedule, pay or apply.
const Selection = preload("res://world_law/capabilities/material_selection.gd")
const Region = preload("res://world_law/capabilities/thermal_region.gd")
const Policy = preload("res://world_law/runner_ops/process_admission.gd")
const Admission = preload("res://world_law/runner_ops/flow_admission.gd")
const SPEC = Policy.SPEC

var start: Transform3D
var last: Transform3D
var velocity := Vector3.ZERO
var history := PackedVector3Array()
var focus: Transform3D
var geometry: Dictionary
var weight := 1.
var fired := 0
var active_until := -1.
var next_allowed := 0.
var witness := Transform3D.IDENTITY
var contact := {}
var window: Selection
var sample := {}
var incident := {}
var received := 0
var present := false
var eligible := false
var cursor := {}
var stopped := false
var distance := 0.
var _origin_inside := Vector3.ZERO
var _event_ids := {}
var _live_events := {}
var tracked := {}
var _monitor := Region.new()


static func _frame(runner, node: Dictionary) -> Dictionary:
	var rule: Dictionary = runner._rules[node.rule]
	var op: Dictionary = node.operations.active[0]
	return runner._aim(rule,op.scope.aim_input,op.scope.aim_binding)


static func _pose(addr: Dictionary) -> Transform3D:
	return Transform3D(addr.get("frame",Basis.IDENTITY),addr.position)


func enter(runner, node: Dictionary, w) -> bool:
	var spec: Dictionary = node.contract.process
	var aim := _frame(runner,node)
	if aim.is_empty(): return false
	start = _pose(aim)
	last = start
	focus = start
	var op: Dictionary = node.operations.active[0]
	geometry = op.subject.spatial.geometry
	_monitor.configure({"subject":op.subject,"power_w":0.,"selection":"region","direction":"extract"})
	_monitor.pose = start
	if spec.has("select"):
		window = Selection.new()
		if not window.bind(w): return false
	if spec.has("selected_by"):
		var state = runner._nodes[spec.selected_by].get("memory")
		if not state or not state.window or not state.window.valid(w): return false
		window = state.window
	if spec.has("incident"):
		var rule: Dictionary = runner._rules[node.rule]
		var cloud = rule.inputs_live[op.supply].endpoint.airborne
		var hits := _monitor.coverage(cloud.position)
		if hits.size()!=cloud.position.size(): return false
		for i in cloud.position.size():
			if hits[i]: incident[cloud.serials[i]]=true
	_record(start.origin)
	return true


func _record(point: Vector3) -> void:
	if history.size() and point.distance_to(history[-1])<.012: return
	history.append(point)
	if history.size()<=SPEC.data.max_memory: return
	# Simplify the least significant bend while preserving both ends.
	var erase := 1
	var best := INF
	for i in range(1,history.size()-1):
		var deviation := history[i].distance_squared_to(Geometry3D.get_closest_point_to_segment(
			history[i],history[i-1],history[i+1]))
		if deviation<best:
			best = deviation
			erase = i
	history.remove_at(erase)


## Dynamic paths never exceed the length or reach that was actually
## priced. A discontinuity closes the gate rather than joining distant sites.
func _sweep(points: PackedVector3Array, source: Dictionary) -> bool:
	if points.size()<2: return false
	var budget := 0.
	var previous := Vector3.ZERO
	for i in source.points_m.size():
		var a: Array = source.points_m[i]
		var v := Vector3(a[0],a[1],a[2])
		if i: budget += previous.distance_to(v)
		previous = v
	var path := []
	for i in points.size():
		var p := focus.affine_inverse()*points[i]
		if p.length()+source.radius_m>Admission.TARIFF.data.max_reach_m: return false
		if i:
			var segment := points[i-1].distance_to(points[i])
			if segment<.01: return false
			budget -= segment
		path.append([p.x,p.y,p.z])
	if budget<-.00001: return false
	geometry = {"shape":"path","points_m":path,"radius_m":source.radius_m}
	if source.has("round_m"): geometry.round_m = source.round_m
	return true


func _place(runner, node: Dictionary, w, dt: float) -> bool:
	var spec: Dictionary = node.contract.process
	var mode: String = spec.get("frame","")
	var prior: Dictionary = runner._nodes.get(spec.get("frame_from",""),{})
	var parent = prior.get("memory")
	var origin := focus.origin
	var op: Dictionary = node.operations.active[0]
	var source: Dictionary = op.subject.spatial.geometry
	geometry = source
	match mode:
		"impact": focus = witness
		"origin": focus = parent.start
		"last": focus = parent.last
		"velocity":
			focus = parent.last
			if parent.velocity.length_squared()<1.e-6: return false
			focus.basis = Basis(Quaternion(Vector3.UP,parent.velocity.normalized()))
		"span":
			if prior.state!="active": return false
			var other := _frame(runner,prior)
			if other.is_empty(): return false
			return _sweep(PackedVector3Array([focus.origin,other.position]),source)
		"trail": return _sweep(history,source)
		"trace": return _sweep(parent.history,source)
		"front":
			if stopped or not w.quadrature: return false
			# A succession of genuinely occupied surface patches. Constrain
			# the probe to less than one support diameter at each substep.
			var stride: float = minf(source.radius_m*.45,w.quadrature.pitch*.74)
			var target: float = distance+spec.speed_m_s*dt
			var steps := maxi(1,ceili((target-distance)/stride))
			if steps>32 or target>Admission.TARIFF.data.max_reach_m: return false
			# A fresh query per patch permits changes of phase and host.
			# The ray follows the selected bearing. The transverse offset
			# follows the last occupied support, never a future endpoint.
			var reach := minf(source.radius_m,.69*w.quadrature.pitch)
			for k in range(0 if not cursor else 1,steps+1):
				var at := start
				var progress := lerpf(distance,target,float(k)/steps)
				at.origin += start.basis.x*progress
				if cursor:
					at.origin += (cursor.point-at.origin).slide(start.basis.x)
				var hit: Dictionary = w.quadrature.follow(w,at,{"track":"occupied","seek_m":reach},{})
				if hit.is_empty() or (cursor and hit.position.distance_to(cursor.point)>stride+reach):
					stopped = true
					return false
				cursor.point = hit.position
				focus = at
				focus.origin += (hit.position-at.origin).slide(start.basis.x)
			distance = target
	return focus.origin.distance_to(origin)<=Admission.TARIFF.data.max_reach_m


func _observe(fact: Dictionary, node: Dictionary, w) -> Dictionary:
	var name: String = fact.fact
	var result := {}
	var ok := false
	match name:
		"received_kg": ok = received>=ceili(fact.at*1.e6)
		"inside_kg": ok = sample.inside_mg>=ceili(fact.at*1.e6)
		"solid_fraction": ok = sample.mg>0 and sample.solid_mg>=sample.mg*fact.at
		"liquid_fraction": ok = sample.mg>0 and sample.mg-sample.solid_mg>=sample.mg*fact.at
		"exhausted": ok = node.get("supply_state")=="exhausted"
		"enter","exit":
			ok = (sample.inside_mg>0)!=present and (name=="enter")==bool(sample.inside_mg>0)
			if ok: result.position = sample.inside if name=="enter" else _origin_inside
		"supported","unsupported":
			if is_instance_valid(w.solids):
				for piece in w.solids.pieces.values():
					if not _monitor.covers(piece.pose.origin): continue
					var held: bool = w.solids.bearing(piece)
					if held==(name=="supported"): return {"position":piece.pose.origin}
		"contact","separate","fracture":
			# A sustained exchange can also touch frozen matter. The old
			# wet-event stream still describes entry, separation and pulses.
			if name=="contact" and node.contract.process.get("via")=="contact":
				if not is_instance_valid(w.solids): return {}
				for patch: Dictionary in w.solids.interfaces.values():
					if patch.position.distance_to(_monitor.pose.origin)>Admission.TARIFF.data.max_reach_m: continue
					if patch.body_id==contact.get("body_id"):
						result = patch
						break
					if result.is_empty(): result = patch
				if result.is_empty(): return {}
				# A retained witness is an address. Revalidate the other
				# end of this interval against the same reach at commit.
				return {"body_id":result.body_id,"epoch":result.epoch,"frame":result.frame,
					"position":result.position,"anchor":_monitor.pose.origin,"reach":Admission.TARIFF.data.max_reach_m}
			for event: Dictionary in w.observations:
				if event.fact!=name: continue
				if event.position.distance_to(_monitor.pose.origin)>Admission.TARIFF.data.max_reach_m: continue
				if node.contract.process.get("frame")!="impact" and not _monitor.covers(event.position): continue
				_live_events[event.id] = true
				# One locus per paid operation. A persistent contact must
				# not starve a fresh visitor on the same step.
				if result.is_empty() or (_event_ids.has(result.id) and not _event_ids.has(event.id)):
					result = event
	if ok: result.ok = true
	return result


func _listen(p: Dictionary, node: Dictionary, w, dt: float) -> float:
	_live_events.clear()
	var event := _observe(p,node,w)
	var now: float = node.elapsed
	if node.contract.process.get("via")=="contact": contact = event
	var high := not event.is_empty()
	var fresh := high and (not eligible or (event.has("id") and not _event_ids.has(event.id)))
	eligible = high
	_event_ids = _live_events.duplicate()
	var accept: bool = high if p.mode=="while" else (fresh and fired<p.get("times",1) and now+1.e-9>=next_allowed)
	if accept:
		witness = Transform3D(event.get("frame",Basis.IDENTITY),event.get("position",last.origin))
		if p.mode!="while":
			fired += 1
			active_until = now+p.hold_s
			next_allowed = now+p.get("gap_s",0.)
	if p.mode=="while": return dt if high else 0.
	return clampf(active_until-now,0.,dt)


static func envelope(p: Dictionary, t: float, dt: float, duration: float) -> float:
	var stop := minf(duration,t+dt)
	var delay: float = p.get("delay_s",0.)
	var a := maxf(t,delay)
	if stop<=a: return 0.
	var gain: float = p.get("gain",1.) / (stop-t)
	var midpoint := (a+stop)*.5
	if p.has("rise_s"): gain *= smoothstep(0.,p.rise_s,midpoint-delay)
	if p.has("fade_s"): gain *= smoothstep(0.,p.fade_s,duration-midpoint)
	if p.has("period_s"):
		var open := func(x: float) -> float:
			return floorf(x/p.period_s)*p.on_s+minf(fposmod(x,p.period_s),p.on_s)
		return clampf(gain*(open.call(stop-delay)-open.call(a-delay)),0.,1.)
	return clampf(gain*(stop-a),0.,1.)


func sample_step(runner, node: Dictionary, w, dt: float) -> bool:
	var spec: Dictionary = node.contract.process
	var op: Dictionary = node.operations.active[0]
	var space: Dictionary = op.subject.spatial
	var addr := _frame(runner,node)
	if addr.is_empty(): return false
	focus = _pose(addr)
	weight = 0.
	if space.reference.has("track"):
		tracked = w.quadrature.follow(w,focus,space.reference,cursor)
		if tracked.is_empty() or tracked.position.distance_to(focus.origin)>Admission.TARIFF.data.max_reach_m:
			tracked = {}
			return true
		focus = _pose(tracked)
	var step := minf(dt,node.duration-node.elapsed)
	var frame: String = spec.get("frame","")
	# The trail itself is an input gesture. Other references record the
	# effective location, including motion inherited from the medium.
	if frame=="trail": _remember(focus,dt)
	if frame!="impact":
		var motion_dt := step-maxf(0.,spec.get("delay_s",0.)-node.elapsed)
		if frame=="front" and motion_dt<=0.: return true
		if not _place(runner,node,w,motion_dt): return true
		if frame!="trail": _remember(focus,dt)
	_monitor.pose = focus
	_monitor.geometry = geometry
	if window:
		sample = window.survey(w,focus,geometry,spec.get("select",""))
		if sample.is_empty(): return false
	elif _requires_sample(spec):
		sample = Selection.measure(w,focus,geometry)
		if sample.is_empty(): return false
	if spec.has("until") and not _observe(spec.until,node,w).is_empty():
		node.event = "ready"
		return true
	var active := _listen(spec.when,node,w,step) if spec.has("when") else step
	if sample.get("inside_mg",0)>0: _origin_inside = sample.inside
	present = sample.get("inside_mg",0)>0
	if active<=0.: return true
	if frame=="impact":
		if not _place(runner,node,w,active): return true
		_remember(focus,dt)
	if window and not op.ability in Policy.SUPPLY:
		if sample.mg>roundi(node.contract.mass_kg*1.e6) or sample.mg<=0: return true
	weight = envelope(spec,node.elapsed,active,node.duration)*active/step
	return true


static func _requires_sample(spec: Dictionary) -> bool:
	for slot in ["when","until"]:
		if spec.has(slot) and spec[slot].fact in ["inside_kg","solid_fraction","liquid_fraction","enter","exit"]: return true
	return false


func _remember(pose: Transform3D, dt: float) -> void:
	velocity = (pose.origin-last.origin)/dt
	if velocity.length()>SPEC.data.max_speed_m_s:
		history.clear()
		velocity = Vector3.ZERO
	last = pose
	_record(last.origin)
