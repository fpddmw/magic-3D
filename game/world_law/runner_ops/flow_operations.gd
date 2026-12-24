extends RefCounted
## Bind a scoped operation to a real domain. Contributions last one world
## step. The solver must be advanced once after ALL runners have offered.
const Admission = preload("res://world_law/runner_ops/flow_admission.gd")
const Deposition = preload("res://world_law/capabilities/solid_accretion.gd")
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Influence = preload("res://world_law/capabilities/fluid_influence.gd")
const Inlet = preload("res://world_law/capabilities/water_inlet.gd")
const Incident = preload("res://world_law/capabilities/incident_flux.gd")
const Parcels = preload("res://world_law/capabilities/liquid_parcels.gd")


static func bind(book, actor: String, rule: Dictionary, holder: String) -> String:
	for port in rule.targets:
		var spec: Dictionary = rule.targets[port]
		if spec.type not in ["FlowHandle", "MaterialHandle"]: continue
		var handle = book.live_handle(rule.inputs_live[port].pin, actor)
		if not handle or handle.right != spec.right or handle.lot != spec.lot or handle.signature != spec.medium:
			return "flow_signature_mismatch"
		var provider: Variant = handle.endpoint.get_ref()
		if not ((spec.right == "act" and provider is Parcels) or (spec.right in ["draw", "create"] and provider is Inlet) \
				or (spec.right == "intercept" and provider is Incident)):
			return "flow_endpoint_missing"
		if spec.type == "MaterialHandle" and not provider.phase: return "missing_thermal_account"
		rule.inputs_live[port].endpoint = provider
	if rule.mechanisms.any(func(k): return Admission.SUPPLIES.has(k)) \
			and not book.claim_flow_transfer(rule.references.filter(func(pin): return pin.kind == "flow"), actor, holder):
		return "flow_transfer_busy"
	rule.selected = rule.inputs_live[rule.input].duplicate()
	rule.selected.bodies = []
	rule.occupied = true
	if "exchange_heat" in rule.mechanisms and not rule.selected.endpoint.phase: return "missing_thermal_account"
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


## Explicitly reject an unsupported resolution before charging. A coarse
## lot can still run all legacy mechanical and thermal contributions.
static func supported(endpoint, operations: Array) -> bool:
	if not endpoint is Parcels: return false
	for op: Dictionary in operations:
		# Archived seed count, bend and taper have meaning only in the
		# coarse study. A refined lot cannot silently discard those terms.
		if endpoint.quadrature:
			if op.has("front") or op.get("distribution") is Dictionary or op.ability=="intercept_flux":
				return false
			continue
		var space: Dictionary = op.subject.spatial
		if op.has("aperture") or op.ability=="bias_growth" or space.reference.has("track") or op.get("front",{}).get("attachment")=="solid" \
				or space.geometry.shape in ["cylinder","path"]: return false
	return true


## A resolved operation can follow a stopped distributed inlet. Require
## a proved ancestor. Never silently discard an incompatible distribution.
static func can_refine(node: Dictionary, nodes: Dictionary) -> bool:
	var op: Dictionary = node.operations.active[0]
	if op.has("front") or op.get("distribution") is Dictionary or Admission.SUPPLIES.has(op.ability): return false
	var parents: Array = node.parents.duplicate()
	var visited := {}
	while not parents.is_empty():
		var id: String = parents.pop_back().from
		if visited.has(id): continue
		visited[id] = true
		var source: Dictionary = nodes[id].operations.active[0]
		if source.ability=="intercept_flux" or source.get("distribution") is Dictionary: return true
		parents.append_array(nodes[id].parents)
	return false


static func _solid(op: Dictionary) -> bool:
	return op.has("front") or op.get("entry_phase")=="solid"


## A reference names a local part of the existing lot. The outlet keeps
## its independent world authority. Never move it to a tracked target.
static func prepare(node: Dictionary, rule: Dictionary, controls: Dictionary, runner, fields: Dictionary, dt: float) -> void:
	var w: Parcels = rule.selected.endpoint
	node.centres = {}
	node.preferences = {}
	var effort: float = controls[rule.key].gain if controls.has(rule.key) else 1.
	if node.has("memory"): effort *= node.memory.weight
	var scoped: bool = node.has("memory") and node.memory.window!=null
	if effort<=0. or (not scoped and w.active_mg()>roundi(node.contract.mass_kg*1.e6)): return
	for op: Dictionary in node.operations.active:
		var space: Dictionary = op.subject.spatial
		if not space.reference.has("track") and op.ability!="bias_growth": continue
		var addr: Dictionary = runner._aim(rule,op.scope.aim_input,op.scope.aim_binding)
		if addr.is_empty(): continue
		var pose := Transform3D(addr.get("frame",Basis.IDENTITY),addr.position)
		if space.reference.has("track"):
			var at: Dictionary
			if node.has("memory"):
				at = node.memory.tracked
			else:
				var cursor: Dictionary = node.get_or_add("cursors",{}).get_or_add(op.target,{})
				at = w.quadrature.follow(w,pose,space.reference,cursor)
			if at.is_empty() or at.position.distance_to(pose.origin)>Admission.TARIFF.data.max_reach_m: continue
			pose = Transform3D(at.frame,at.position)
			node.centres[op.target] = at
		if op.ability!="bias_growth": continue
		var local := Vector3(op.direction[0],op.direction[1],op.direction[2])
		var b := {"geometry":space.geometry,"pose":pose,"direction":local,
			"strength":op.strength*effort*minf(1.,(node.duration-node.elapsed)/dt)}
		if node.has("memory"):
			b.alignment = node.contract.process.get("direction","fixed")
			if node.contract.process.has("frame"):
				b.pose = node.memory.focus
				b.geometry = node.memory.geometry
		node.preferences[op.target] = b
		fields.get_or_add(w,[]).append(b)


## Prepare the complete finite flux before any active node spends. A node
## controls its own metering residue, history and cumulative issued mass.
static func gain(node: Dictionary, rule: Dictionary, controls: Dictionary, dt: float, runner, fields: Dictionary) -> float:
	var value: float = controls[rule.key].gain if controls.has(rule.key) else 1.
	var water: Parcels = rule.selected.endpoint
	var cap := roundi(node.contract.mass_kg * 1.e6)
	if node.has("memory"): value *= node.memory.weight
	var op: Dictionary = node.operations.active[0]
	node.issue_micro = 0
	node.flow_error = ""
	if op.subject.spatial.reference.has("track") and not node.centres.has(op.target):
		node.supply_state = "no_surface" if value>0. else "closed"
		node.due_mg = 0
		node.slices = []
		return 0.
	if not Admission.SUPPLIES.has(op.ability):
		if node.has("memory") and node.memory.window: return value
		return value if water.active_mg() <= cap else 0.
	var source: Inlet = rule.inputs_live[op.supply].endpoint
	var creating: bool = op.ability == "metered_create"
	var intercept: bool = op.ability == "intercept_flux"
	var sparse: bool = intercept or op.has("distribution")
	var growing := _solid(op)
	if growing and op.get("front",op).get("attachment","open")=="solid" and not water.quadrature:
		node.flow_error = "surface_query_unavailable"
		return 0.
	if water.quadrature and sparse:
		node.flow_error = "incompatible_transfer_resolution"
		return 0.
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
	if growing:
		if not water.phase:
			node.flow_error = "missing_thermal_account"
			return 0.
		var storage := Parcels.Flow.cell(water.flow.ledger.world(water.world_id))
		room = mini(supply,mini(cap,storage.capacity_mg)-water.active_mg())
		if not creating:
			var sink = water.flow.ledger.account(water.phase._sink)
			var per_mg: int = water.phase._warm+water.phase.law.fusion_j_kg
			if not sink or per_mg<=0 or per_mg!=Admission.MATERIALS.data[water.substance].solid_entry_j_kg:
				node.flow_error = "invalid_conditioning"
				return 0.
			@warning_ignore("integer_division")
			room = mini(room, sink.available_micro/per_mg)
			if room<=0:
				node.supply_state = "blocked"
				return 0.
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
	var target: Dictionary = node.centres.get(op.target,runner._aim(rule, op.scope.aim_input, op.scope.aim_binding))
	if target.is_empty():
		node.flow_error = "stale_aim"
		return 0.
	var gain_now := minf(value, room / (op.rate_kg_s * dt * 1.e6))
	var rate: float = op.rate_kg_s * gain_now * 1.e6
	var amount := credit + rate * dt
	var due := mini(room, floori(amount + 1.e-7))
	if growing:
		var ceiling: float = Admission.TARIFF.data.inherit_m_s
		if not creating:
			# The authorized transport target is the receiving locus. It
			# conveys neither an issuance right nor a new source of water.
			if not node.has("mouth"): node.mouth = Frame.new()
			var pose := Transform3D(target.get("frame",Basis.IDENTITY),target.position)
			if not node.mouth.sample(pose,dt,ceiling,14.):
				node.supply_state = "discontinuous"
				return 0.
		var actual: int
		if water.quadrature:
			actual = water.quadrature.plan_deposit(water,node,op,target,due,ceiling,fields.get(water,[]))
		else:
			if not node.has("deposition"): node.deposition = Deposition.new()
			actual = node.deposition.plan(water,node.mouth,op,target.position,due,node.slices,ceiling)
		node.supply_state = "flowing" if actual or not due else "blocked"
		if actual < due:
			due = actual
			amount = float(actual)
			gain_now = actual/(op.rate_kg_s*dt*1.e6)
	elif intercept:
		var pose := Transform3D(target.get("frame", Basis.IDENTITY), target.position)
		var cloud := (source as Incident).airborne
		var filter: Variant = node.memory.incident if node.has("memory") and node.contract.process.has("incident") else null
		node.slices = cloud.plan(pose, op.subject.spatial.geometry, due, water.dispersed.room(), water.revision,filter)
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
		if node.supply_state=="flowing" and due>0 and water.quadrature and water.phase and water.phase.solid_mg>0:
			var taken: int = water.quadrature.open_slices(water,node.slices)
			if taken<0:
				node.flow_error = "invalid_flow_slices"
				return 0.
			if taken<due:
				due = taken
				amount = float(taken)
				gain_now = taken/(op.rate_kg_s*dt*1.e6)
				if not taken: node.supply_state = "blocked"
	if node.supply_state != "flowing":
		node.slices.clear()
		return 0.
	if due > 0 and not growing and not (water.fits_dispersed(node.slices, due) if sparse else water.fits(node.slices, due)):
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
	var reach: float = op.subject.spatial.geometry.get("radius_m",Admission.TARIFF.data.max_reach_m)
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
		var width := Vector3.ZERO
		var axis: Vector3
		var socket := Basis.IDENTITY
		if mouth:
			var pose := mouth.at(delay / dt)
			var disc := Inlet.disk(density, rate / 1.e6, out_speed, spacing, index, reach)
			var offset := pose.basis * Vector3(disc.x,disc.y,0.)
			if op.has("aperture"):
				socket = pose.basis
				var size: Array = op.aperture.size_m
				var radius := .5*Vector2(size[0],size[1]).length()
				if mouth.angular.length()*radius+mouth.linear.length()>Admission.TARIFF.data.inherit_m_s:
					return "discontinuous"
				offset = Vector3.ZERO
			elif op.has("width_m"):
				width = pose.basis.x * op.width_m
				if pose.origin.distance_to(target.position)+.5*width.length()>reach: return "out_of_reach"
				var u := fposmod(float(index)*.61803398875+.5,1.)-.5
				offset = Vector3.ZERO if water.quadrature else width*u
				if mouth.angular.cross(width*.5).length()+mouth.linear.length()>Admission.TARIFF.data.inherit_m_s:
					return "discontinuous"
			elif water.quadrature:
				offset = Vector3.ZERO # full circular cross-section resolved within the slice
			at = pose.origin + offset
			carried = mouth.velocity_at(offset)
			radial = pose.basis.x
			if carried.length() > Admission.TARIFF.data.inherit_m_s: return "discontinuous"
			axis = -pose.basis.z
		else:
			if op.has("aperture"):
				# A borrowed stream starts on the real, receding water plane.
				# Its section is confined by that source, not a free socket.
				var room := source.footprint_m*.5-source.aperture_xz.abs()
				var size: Array = op.aperture.size_m
				if size[0]*.5>room.x or size[1]*.5>room.y: return "blocked"
				at = source.outlet(water.lot,density)
				socket = Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
			else:
				at = source.emission_point(water.lot, density, rate / 1.e6, out_speed, spacing, index)
			at.y -= prior / (1.e6 * density * source.footprint_m.x * source.footprint_m.y)
		var delta: Vector3 = target.position - at
		if op.has("aperture"):
			if not Parcels.Quadrature.fits_opening(op,target,at,socket): return "out_of_reach"
		elif delta.length() > reach: return "out_of_reach"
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
			"duration": duration, "centroid": at - delay * v,"width":width,"delay":delay,
			"angular":mouth.angular if mouth and (op.has("aperture") or not width.is_zero_approx()) else Vector3.ZERO})
		if op.has("aperture"):
			node.slices[-1].aperture = op.aperture
			node.slices[-1].socket = socket
		prior += mg
		elapsed += duration
	return "flowing"


static func _meter(node: Dictionary, rule: Dictionary, water: Parcels, id: String, op: Dictionary, dt: float, runner) -> String:
	var source: Inlet = rule.inputs_live[op.supply].endpoint
	var key := source.holder.world_id
	var facts := {"source_id": key, "lot": water.lot, "state": node.supply_state}
	var payer := ""
	if node.has("mouth"):
		var port: String = op.get("outlet",op.scope.aim_input)
		# A free receiving locus can have a frame without owning a world pin.
		var pin: Variant = rule.inputs_live.get(port,{}).get("pin")
		if pin is Dictionary and pin.has("key"): facts.outlet = pin.key
		facts.pose = node.mouth.pose
		if op.has("outlet"): payer = runner._mana_id
	# No publication between authorizing a batch and admitting it. A
	# synchronous observer must never see only part of this transfer.
	if node.due_mg > 0:
		var previous := water.issued
		if node.has("memory") and node.memory.window and water.quadrature:
			for part in node.slices: part.selection_mask = node.memory.sample.bit
		if _solid(op) and water.quadrature and not water.quadrature.can_deposit(water,node):
			return "solid_transfer_refused"
		if node.issue_micro > 0:
			if not runner.issue_flow(node, key, water.lot, node.due_mg):
				return "creation_refused"
			node.issued_mg = int(node.get("issued_mg", 0)) + node.due_mg
		if _solid(op):
			if water.quadrature:
				if not water.quadrature.deposit(water,key,node,op.ability=="metered_gather"): return "solid_transfer_refused"
			elif not node.deposition.commit(water,key,node.slices,node.due_mg): return "solid_transfer_refused"
			facts.initial_phase = "solid"
			facts.conditioning_j_kg = Admission.MATERIALS.data[water.substance].solid_entry_j_kg
			if op.ability=="metered_gather":
				water.flow.publish(id,water.world_id,"exchange_heat","thermal",{"position":node.slices[0].at},
					{"lot":water.lot,"account":water.phase._sink,"selection":"inlet"},
					{"signed_micro_J":-node.due_mg*int(facts.conditioning_j_kg),"ice_delta_mg":node.due_mg,
					"evaporated_mg":0},water.phase._sink)
		elif op.ability == "intercept_flux" or op.has("distribution"):
			if not water.admit_dispersed(source, node.slices, node.due_mg): return "flow_transfer_refused"
			if op.ability == "intercept_flux":
				node.intercepted_mg = int(node.get("intercepted_mg", 0)) + node.due_mg
		elif not water.admit_slices(key, node.slices, node.due_mg, facts.get("outlet", "")):
			return "flow_transfer_refused"
		if node.has("memory"):
			node.memory.received += int(node.due_mg)
			if node.memory.window: node.memory.window.accept(water,previous)
	if node.get("last_supply") != node.supply_state:
		node.last_supply = node.supply_state
		water.flow.publish(id, water.world_id, "flow_supply", "material", {}, facts, {"transferred_mg": 0})
	if node.due_mg <= 0: return ""
	var relative := Vector3.ZERO
	for part: Dictionary in node.slices:
		var inherited: Vector3 = part.velocity if op.ability == "intercept_flux" else part.get("carried", Vector3.ZERO)
		relative += (part.velocity - inherited) * (float(part.mg) / node.due_mg)
		if not part.mg: continue
		var kg: float = part.mg / 1.e6
		var v: Vector3 = part.velocity
		water.flow.publish(id, water.world_id, op.ability, "material", {"position": part.at}, facts,
			{"transferred_mg": part.mg, "velocity": v, "inherited_m_s": inherited,
			"momentum_ns": kg * v, "kinetic_j": .5 * kg * v.length_squared(),
			"launch_j": .5 * kg * (v-inherited).length_squared()}, payer)
	if node.has("mouth") and not op.has("distribution") and not _solid(op) and runner.has_readout():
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
	var id: String = runner.cast_id + "/" + node.id + "/" + op.target
	var gain_now: float = node.flow_gain
	var memory = node.get("memory")
	var limit := roundi(node.contract.mass_kg*1.e6)
	var claim := {}
	if memory:
		if memory.window and not Admission.SUPPLIES.has(op.ability):
			if gain_now<=0. or not memory.window.valid(water) or memory.sample.mg>limit: return ""
			claim = {"owner":memory.window,"mg":memory.sample.mg,"revision":water.revision}

		if node.contract.process.has("frame"):
			job.aim = memory.focus.origin
			job.frame = memory.focus.basis
	if op.subject.spatial.reference.has("track"):
		if not node.centres.has(op.target):
			if Admission.SUPPLIES.has(op.ability) and node.get("last_supply")!=node.supply_state:
				water.flow.publish(id,water.world_id,"flow_supply","material",{},{"state":node.supply_state},{"transferred_mg":0})
				node.last_supply = node.supply_state
			return ""
		job.aim = node.centres[op.target].position
		job.frame = node.centres[op.target].frame
	if op.ability=="bias_growth":
		if gain_now>0. and node.preferences.has(op.target):
			var b: Dictionary = node.preferences[op.target]
			water.quadrature.formation_fields.append(b)
			water.flow.publish(id,water.world_id,"bias_growth","material",{"position":b.pose.origin},
				{"lot":water.lot,"axis":b.pose.basis*b.direction},{"strength":b.strength})
		return ""
	if Admission.SUPPLIES.has(op.ability):
		return _meter(node, rule, water, id, op, dt, runner)
	var p: Dictionary = node.providers.get(op.target, {})
	if op.ability == "exchange_heat":
		if p.is_empty():
			var probe := Parcels.PhaseField.Region.new()
			probe.configure(op,node.contract.get("process",{}))
			p = {"kind":"flow","region":probe}
			node.providers[op.target] = p
		if memory and memory.window:
			p.region.token = memory.window.token
			p.region.attached = true
		p.region.selection_reach = Admission.TARIFF.data.max_reach_m if claim else 0.
		if memory and memory.geometry.shape=="path": p.region.geometry = memory.geometry
		if p.region.via=="contact": p.region.contact = memory.contact
		p.region.pose = Transform3D(job.frame,job.aim)
		water.phase.offer(water,id,p.region,gain_now,dt,limit,claim)
		return ""
	if p.is_empty():
		var influence := Influence.new()
		influence.configure(op.subject.spatial, op)
		# Host-controlled contraction remains available for the original
		# liquid capture guides. Absolute material scopes share their exact
		# metre dimensions with heating, the inlet and the formation field.
		var capture: bool = rule.selection_type=="FlowHandle" or (op.has("phase") and op.ability=="guide_velocity")
		if capture and influence.action in [Influence.GUIDE, Influence.LIMIT] and influence.shape<=Influence.PLANE \
				and not op.subject.spatial.reference.has("track"):
			influence.half *= runner.flow_span
		p = {"kind": "flow", "influence": influence}
		node.providers[op.target] = p
	var field: Influence = p.influence
	if memory and memory.window:
		field.selection_reach = Admission.TARIFF.data.max_reach_m
		field.selection_token = memory.window.token
		field.membership = water.phase.tags
		field.selection_mask = memory.sample.bit
	if memory and memory.geometry.shape=="path":
		field.path.clear()
		for pt in memory.geometry.points_m: field.path.append(Vector3(pt[0],pt[1],pt[2]))
	field.offer(Transform3D(job.frame, job.aim), gain_now, dt,
		water.oldest_serial())
	if gain_now > 0.:
		water.offer_paid(id,field,dt,limit,claim)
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
