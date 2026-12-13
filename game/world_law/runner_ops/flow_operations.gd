extends RefCounted
## Bind a scoped operation to a real domain. Contributions last one world
## step. The solver must be advanced once after ALL runners have offered.
const Admission = preload("res://world_law/runner_ops/flow_admission.gd")
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Influence = preload("res://world_law/capabilities/fluid_influence.gd")
const Inlet = preload("res://world_law/capabilities/water_inlet.gd")
const Incident = preload("res://world_law/capabilities/incident_flux.gd")
const Parcels = preload("res://world_law/capabilities/liquid_parcels.gd")


static func bind(book, actor: String, rule: Dictionary, holder: String) -> String:
	for port in rule.targets:
		var spec: Dictionary = rule.targets[port]
		if spec.type != "FlowHandle": continue
		var handle = book.live_handle(rule.inputs_live[port].pin, actor)
		if not handle or handle.right != spec.right or handle.lot != spec.lot or handle.signature != spec.medium:
			return "flow_signature_mismatch"
		var provider: Variant = handle.endpoint.get_ref()
		if not ((spec.right == "act" and provider is Parcels) or (spec.right in ["draw", "create"] and provider is Inlet) \
				or (spec.right == "intercept" and provider is Incident)):
			return "flow_endpoint_missing"
		rule.inputs_live[port].endpoint = provider
	if rule.mechanisms.any(func(k): return Admission.SUPPLIES.has(k)) \
			and not book.claim_flow_transfer(rule.references.filter(func(pin): return pin.kind == "flow"), actor, holder):
		return "flow_transfer_busy"
	rule.selected = rule.inputs_live[rule.input].duplicate()
	rule.selected.bodies = []
	rule.occupied = true
	return ""


## Resolve the authorizing source and the physical socket separately.
## A syntactically valid world handle is not sufficient to create there.
static func permitted(source: Inlet, payer: String, pin: Dictionary) -> bool:
	return source and source.authorized(payer, pin, int(Admission.TARIFF.data.creation_micro_per_mg))


## Integral of a periodic sin² valve. The closed part delivers exactly
## zero. A changed step size must not alter how much crossed the socket.
static func _open_seconds(valve: Dictionary, elapsed: float) -> float:
	var cycles := floorf(elapsed / valve.period_s)
	var phase := minf(1., (elapsed - cycles * valve.period_s) / valve.open_s)
	return .5 * valve.open_s * (cycles + phase - sin(TAU*phase) / TAU)


## Prepare the complete finite flux before any active node spends. A node
## controls its own metering residue, history and cumulative issued mass.
static func gain(node: Dictionary, rule: Dictionary, controls: Dictionary, dt: float, runner) -> float:
	var value: float = controls[rule.key].gain if controls.has(rule.key) else 1.
	var water: Parcels = rule.selected.endpoint
	var cap := roundi(node.contract.mass_kg * 1.e6)
	var op: Dictionary = node.operations.active[0]
	node.issue_micro = 0
	node.flow_error = ""
	if not Admission.SUPPLIES.has(op.ability):
		return value if water.active_mg() <= cap else 0.
	var source: Inlet = rule.inputs_live[op.supply].endpoint
	var creating: bool = op.ability == "metered_create"
	var intercept: bool = op.ability == "intercept_flux"
	var sparse: bool = intercept or op.has("distribution")
	node.slices = []
	node.due_mg = 0
	var credit: float = node.get("credit_mg", 0.)
	node.credit_mg = 0.
	var supply: int
	if creating:
		var pin: Dictionary = rule.inputs_live[op.outlet].pin
		if not permitted(source, runner._mana_id, pin):
			node.flow_error = "stale_outlet"
			return 0.
		var body := source.flow.ledger.live_body(pin)
		var pose := body.global_transform
		if not node.has("mouth"): node.mouth = Frame.new()
		if not node.mouth.sample(pose.orthonormalized(), dt, Admission.TARIFF.data.inherit_m_s, 14.):
			node.supply_state = "discontinuous"
			return 0.
		supply = mini(source.capacity_mg, floori(op.total_kg * 1.e6 + 1.e-7) - int(node.get("issued_mg", 0)))
	else:
		supply = water.flow.liquid_mg(source.holder, water.lot)
		if intercept:
			var allowed := floori(op.total_kg * 1.e6 + 1.e-7) - int(node.get("intercepted_mg", 0))
			if not supply and allowed > 0:
				node.supply_state = "waiting"
				return 0.
			supply = mini(allowed, supply)
	if supply <= 0:
		node.supply_state = "exhausted"
		return 0.
	if value <= 0. or dt <= 0.:
		node.supply_state = "closed"
		node.open_time = 0.
		return 0.
	var room := mini(supply, water.sparse_room_mg(cap) if sparse else water.headroom_mg(cap))
	if room <= 0:
		node.supply_state = "full"
		return 0.
	node.aperture = 1.
	if op.has("pulse"):
		var t: float = node.get("open_time", 0.)
		node.open_time = t + dt
		node.aperture = clampf((_open_seconds(op.pulse,t+dt) - _open_seconds(op.pulse,t))/dt, 0., 1.)
		value *= node.aperture
		if value < 1.e-9:
			node.credit_mg = credit
			node.supply_state = "resting"
			return 0.
	var target: Dictionary = runner._aim(rule, op.scope.aim_input, op.scope.aim_binding)
	if target.is_empty():
		node.flow_error = "stale_aim"
		return 0.
	var gain_now := minf(value, room / (op.rate_kg_s * dt * 1.e6))
	var rate: float = op.rate_kg_s * gain_now * 1.e6
	var amount := credit + rate * dt
	var due := mini(room, floori(amount + 1.e-7))
	if intercept:
		var pose := Transform3D(target.get("frame", Basis.IDENTITY), target.position)
		var cloud := (source as Incident).airborne
		node.slices = cloud.plan(pose, op.subject.spatial.geometry, due, water.dispersed.room(), water.revision)
		var taken := 0
		for part: Dictionary in node.slices: taken += int(part.mg)
		if taken < due:
			due = taken
			amount = float(taken)
			gain_now = taken / (op.rate_kg_s * dt * 1.e6)
		node.supply_state = "flowing" if taken > 0 or amount > 0. else "waiting"
	elif sparse:
		node.supply_state = _distribute(node, water, op, target, due, dt)
	else:
		var bias: float = runner.flow_input(rule.key).y * runner.flow_span
		node.supply_state = _plan(node, water, source, op, target, bias, rate, due, dt)
	if node.supply_state != "flowing":
		node.slices.clear()
		return 0.
	if due > 0 and not (water.fits_dispersed(node.slices, due) if sparse else water.fits(node.slices, due)):
		node.flow_error = "invalid_flow_slices"
		return 0.
	node.credit_mg = maxf(0., amount - due) if due < room else 0.
	node.due_mg = due
	if creating: node.issue_micro = due * int(Admission.TARIFF.data.creation_micro_per_mg)
	return gain_now


## A disc samples one admitted flux, including the rigid velocity of
## each local release point. Covering a larger area never raises the rate.
static func _distribute(node: Dictionary, water: Parcels, op: Dictionary, target: Dictionary,
		due: int, dt: float) -> String:
	var radius: float = op.distribution.radius_m
	var speed: float = op.speed_m_s * (.40 + .60 * sqrt(node.aperture))
	var mouth: Frame = node.mouth
	var reach: float = op.subject.spatial.geometry.radius_m
	if mouth.pose.origin.distance_to(target.position) + radius > reach: return "out_of_reach"
	var phase: float = node.get("sample_phase",0.) + dt * Parcels.Dispersed.MAX_BIRTHS_PER_S
	var due_groups := floori(phase + 1.e-7)
	node.sample_phase = maxf(0.,phase-due_groups)
	var count := mini(mini(due, water.dispersed.room()), maxi(1, due_groups))
	var left := due
	for i in count:
		var index := water.dispersed_count + i
		var t := (i + .5) / count
		var pose := mouth.at(t)
		var disk := Parcels.Dispersed.disk(index) * radius
		var offset := pose.basis * Vector3(disk.x, disk.y, 0.)
		var carried := mouth.velocity_at(offset)
		var at := pose.origin + offset
		if carried.length() > Admission.TARIFF.data.inherit_m_s: return "discontinuous"
		if at.distance_to(target.position) > reach: return "out_of_reach"
		var v := -pose.basis.z * speed
		if op.get("spread_rad", 0.) > 0.:
			v = spread(v, pose.basis.x, Inlet.disk_point(index), op.spread_rad)
		v += carried
		var mg := ceili(float(left) / (count-i))
		node.slices.append({"mg": mg, "at": at, "velocity": v, "carried": carried, "seed_id": index+1,
			"radius": Parcels.Dispersed.FOOTPRINT_SCALE * radius, "delay": dt*t})
		left -= mg
	return "flowing"


## Substep centroids, aperture and initial velocities are physical boundary
## data. Do not connect the issued portions to the emitter after admission.
static func _plan(node: Dictionary, water: Parcels, source: Inlet, op: Dictionary, target: Dictionary,
		bias: float, rate: float, due: int, dt: float) -> String:
	var elapsed := 0.
	var prior := 0
	var speed: float = op.speed_m_s
	# A pressure rise changes exit momentum. The aim is evaluated at
	# peak speed, so the weaker leading edge is free to fall short.
	var pressure: float = .40 + .60 * sqrt(node.aperture)
	var out_speed := speed * pressure
	var reach: float = op.subject.spatial.geometry.radius_m
	var density := water.material.density_kg_m3
	var frame: Basis = target.get("frame", Basis.IDENTITY)
	var mouth: Frame = node.get("mouth")
	# A temporal slice is valid up to the physical sample ceiling. Splitting
	# at the nominal mass would halve its duration near every crest.
	var count := ceili(float(due) / water.parcel_mg)
	for left in range(count, 0, -1):
		var mg := ceili(float(due-prior) / left)
		var spacing := pow(mg / (1.e6 * density), 1./3.)
		var duration := minf(dt - elapsed, mg / rate)
		var delay := elapsed + .5 * duration
		var index: int = water.transferred_count + node.slices.size()
		var at: Vector3
		var carried := Vector3.ZERO
		var radial := Vector3.RIGHT
		var axis: Vector3
		if mouth:
			var pose := mouth.at(delay / dt)
			var disc := Inlet.disk(density, rate / 1.e6, out_speed, spacing, index, reach)
			var offset := pose.basis * Vector3(disc.x,disc.y,0.)
			at = pose.origin + offset
			carried = mouth.velocity_at(offset)
			radial = pose.basis.x
			if carried.length() > Admission.TARIFF.data.inherit_m_s: return "discontinuous"
			axis = -pose.basis.z
		else:
			at = source.emission_point(water.lot, density, rate / 1.e6, out_speed, spacing, index)
			at.y -= prior / (1.e6 * density * source.footprint_m.x * source.footprint_m.y)
		var delta: Vector3 = target.position - at
		if delta.length() > reach: return "out_of_reach"
		if op.launch != "local":
			if delta.is_zero_approx(): return "no_direction"
			var cross := frame.y.cross(delta).normalized()
			if cross.is_zero_approx(): cross = frame.z.cross(delta).normalized()
			axis = delta + cross * (bias * op.offset_m)
		var outflow := launch(axis, speed, water.gravity if op.launch == "low_arc" else Vector3.ZERO)
		if op.get("spread_rad", 0.) > 0.:
			outflow = spread(outflow, radial, Inlet.disk_point(index), op.spread_rad)
		var v := carried + pressure * outflow
		if not v.is_finite() or not at.is_finite() or duration <= 0.: return "invalid_interval"
		node.slices.append({"mg": mg, "at": at, "velocity": v, "carried": carried,
			"duration": duration, "centroid": at - delay * v})
		prior += mg
		elapsed += duration
	return "flowing"


static func _meter(node: Dictionary, rule: Dictionary, water: Parcels, id: String, op: Dictionary, dt: float, runner) -> String:
	var source: Inlet = rule.inputs_live[op.supply].endpoint
	var key := source.holder.world_id
	var facts := {"source_id": key, "lot": water.lot, "state": node.supply_state}
	var payer := ""
	if node.has("mouth"):
		facts.outlet = rule.inputs_live[op.outlet].pin.key
		facts.pose = node.mouth.pose
		payer = runner._mana_id
	# No publication between authorizing a batch and admitting it. A
	# synchronous observer must never see only part of this transfer.
	if node.due_mg > 0:
		if node.issue_micro > 0:
			if not runner.issue_flow(node, key, water.lot, node.due_mg):
				return "creation_refused"
			node.issued_mg = int(node.get("issued_mg", 0)) + node.due_mg
		if op.ability == "intercept_flux" or op.has("distribution"):
			if not water.admit_dispersed(source, node.slices, node.due_mg): return "flow_transfer_refused"
			if op.ability == "intercept_flux":
				node.intercepted_mg = int(node.get("intercepted_mg", 0)) + node.due_mg
		elif not water.admit_slices(key, node.slices, node.due_mg, facts.get("outlet", "")):
			return "flow_transfer_refused"
	if node.get("last_supply") != node.supply_state:
		node.last_supply = node.supply_state
		water.flow.publish(id, water.world_id, "flow_supply", "material", {}, facts, {"transferred_mg": 0})
	if node.due_mg <= 0: return ""
	var relative := Vector3.ZERO
	for part: Dictionary in node.slices:
		var inherited: Vector3 = part.velocity if op.ability == "intercept_flux" else part.get("carried", Vector3.ZERO)
		relative += (part.velocity - inherited) * (float(part.mg) / node.due_mg)
		var kg: float = part.mg / 1.e6
		var v: Vector3 = part.velocity
		water.flow.publish(id, water.world_id, op.ability, "material", {"position": part.at}, facts,
			{"transferred_mg": part.mg, "velocity": v, "inherited_m_s": inherited,
			"momentum_ns": kg * v, "kinetic_j": .5 * kg * v.length_squared(),
			"launch_j": .5 * kg * (v-inherited).length_squared()}, payer)
	if node.has("mouth") and not op.has("distribution") and runner.has_readout():
		# Actual cross-section normal to the outflow. This is one snapshot
		# of the same admitted mass, never another material transfer.
		var rate: float = node.due_mg / dt
		var radius := sqrt(rate / (1.e6 * PI * water.material.density_kg_m3 * maxf(relative.length(), .001)))
		runner.publish_readout("flow_transfer", {"world_id": key, "outlet_id": facts.outlet,
			"pose": facts.pose, "radius_m": radius, "launch_m_s": relative, "dt_s": dt,
			"transferred_mg": node.due_mg, "rate_mg_s": rate,
			"medium": rule.targets[op.supply].medium, "provenance_mode": "arcane_creation"})
	return ""


static func apply(node: Dictionary, rule: Dictionary, job: Dictionary, dt: float, runner) -> String:
	var op: Dictionary = job.op
	var water: Parcels = rule.selected.endpoint
	if not job.aim is Vector3 or not job.aim.is_finite() or not job.frame.is_finite() or dt <= 0.:
		return "invalid_flow_frame"
	var gain_now: float = node.flow_gain
	var id: String = runner.cast_id + "/" + node.id + "/" + op.target
	if Admission.SUPPLIES.has(op.ability):
		return _meter(node, rule, water, id, op, dt, runner)
	var p: Dictionary = node.providers.get(op.target, {})
	if p.is_empty():
		var influence := Influence.new()
		influence.configure(op.subject.spatial, op)
		# A body force acts over its admitted catchment. Narrowing it with
		# the contained volume would drop small inflows below the inlet path.
		if influence.action in [Influence.GUIDE, Influence.LIMIT]:
			influence.half *= runner.flow_span
		p = {"kind": "flow", "influence": influence}
		node.providers[op.target] = p
	var field: Influence = p.influence
	field.offer(Transform3D(job.frame, job.aim), gain_now, dt,
		water.oldest_serial())
	if gain_now > 0.:
		water.offer_paid(id, field, dt, roundi(node.contract.mass_kg * 1.e6))
	return ""


## Sample a finite angular aperture. Rotate the same momentum budget
## across the outlet. Never add lateral speed on top of the admitted speed.
static func spread(v: Vector3, tangent: Vector3, disk: Vector2, angle: float) -> Vector3:
	var axis := v.normalized()
	var u := tangent.slide(axis)
	if u.length_squared() < .00001:
		u = (Vector3.UP if absf(axis.y) < .9 else Vector3.BACK).slide(axis)
	u = u.normalized()
	var side := u * disk.x + u.cross(axis) * disk.y
	var theta := angle * disk.length()
	return v * cos(theta) + side.normalized() * (v.length() * sin(theta))


## Low-energy arc to the point if it is reachable at the admitted speed.
## Only the initial direction is chosen. After entry, other contributors
## may bend or interrupt the flight. Unreachable points gain no free speed.
static func launch(displacement: Vector3, speed: float, gravity: Vector3) -> Vector3:
	var a := speed * speed + displacement.dot(gravity)
	var disc := a * a - gravity.length_squared() * displacement.length_squared()
	if gravity.is_zero_approx(): return displacement.normalized() * speed
	if a <= 0. or disc < 0.:
		# The furthest reachable point along this direction is tangent
		# to the ballistic envelope. The launch direction stays continuous
		# as the aim moves across that limit. No additional energy.
		var tangent := displacement.normalized() - gravity.normalized()
		return tangent.normalized() * speed
	var time2 := 2. * displacement.length_squared() / (a + sqrt(disc))
	return (displacement - .5 * gravity * time2).normalized() * speed
