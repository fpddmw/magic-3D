extends "res://world_law/capabilities/fluid_motion.gd"
## Material ledger binding. A new index is admitted only after an exact debit of
## its mass. Stable serials survive compaction on collection and fission.
const Inlet = preload("res://world_law/capabilities/water_inlet.gd")
const Incident = preload("res://world_law/capabilities/incident_flux.gd")
const Exchange = preload("res://world_law/capabilities/liquid_coalescence.gd")
const ContactBed = preload("res://world_law/capabilities/film_contact.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const MAX_SAMPLES := 128
# Leave room for intervals in flight, cut surfaces and small remainders.
const BULK_SAMPLES := 80

const Custody = preload("res://world_law/capabilities/solid_custody.gd")
var custody: Custody
var solids: Custody.Sections
var _begun := -1
const Selection = preload("res://world_law/capabilities/material_selection.gd")
const PhaseField = preload("res://world_law/capabilities/parcel_phase.gd")
const Quadrature = preload("res://world_law/capabilities/parcel_quadrature.gd")
var quadrature: Quadrature
var refinement_accuracy := 2048
var observations: Array[Dictionary] = []

var phase: PhaseField
var flow: Flow
var world_id: String
var lot: String
var substance: String
var generation: int
var mass_mg: int
var parcel_mg: int # upper bound on a numerical cell, never a transfer quantum
var nominal_mg: int # numerical support, independent of merge ceiling
var carried_mg := PackedInt64Array() # original share before wet-film losses
var dispersed_count := 0
var coalesced_mg := 0
var _inlet_revision := -2
var _contact_revision := -2
var _inlet_id := ""
var _inlet_serial := 0
var transferred_count := 0
var sample_mg := PackedInt64Array()
var _closed_count := 0
var revision := 0
var step_s := 0.
var _paid := {}
var _contributions := {}
var _interval := 0.


## Opt in before the first transfer. The coarse rows remain the accounting
## and addressing units, never a second independently moving copy.
func resolve_interfaces(accuracy: int) -> bool:
	if quadrature or custody or not current(): return false
	var local := Quadrature.new()
	if not local.configure(self,accuracy): return false
	quadrature = local
	return true


## A single step boundary. Coalescence has already accounted for the
## mobile share. Residual air keeps its existing identities and trajectories.
func refine_mobile(accuracy: int) -> bool:
	if quadrature or custody or structure or not phase or not current() or not _paid.is_empty() or not phase._offers.is_empty(): return false
	var local := Quadrature.new()
	if not local.refine_mobile(self,accuracy): return false
	quadrature = local
	flow.publish(world_id,world_id,"material_refinement","material",{},
		{"lot":lot,"generation":generation},{"transferred_mg":0,"resolved_mg":mass_mg,"dispersed_mg":dispersed.mass_mg})
	return true


func enable_phase(profile: PhaseField.Constitution, source: String, sink: String, ambient: String) -> bool:
	if phase or not current(): return false
	var next := PhaseField.new()
	if not next.attach(self,profile,source,sink,ambient): return false
	phase = next
	if quadrature and not quadrature.initialize(self):
		phase = null
		return false
	return true


func offer_paid(id: String, field: Influence, dt: float, mass_limit_mg: int, claim := {}) -> void:
	_paid[id] = {"field": field, "dt": dt, "limit": mass_limit_mg, "claim":claim}


func _attach(provider: Flow, holder_id: String, batch: String, floor_y: float, unit_mg: float) -> bool:
	if flow or not provider.ledger.is_alive(holder_id) or unit_mg < 1.: return false
	substance = provider.ledger.lot_origin(batch).get("medium_profile","")
	if Flow.cell(provider.ledger.world(holder_id)).get("substance","water") != substance: return false
	var fluid: Constitution = Flow.Registry.motion(substance)
	if not fluid or not configure(fluid, unit_mg / (1.e6 * fluid.density_kg_m3), floor_y):
		return false
	flow = provider
	world_id = holder_id
	lot = batch
	generation = flow.ledger.current_world_generation(holder_id)
	return true


## Pre-existing, closed lot. Keep the original adapter for material already
## present in the world. No new transfer is involved.
func bind(provider: Flow, holder_id: String, batch: String, samples: PackedVector3Array, floor_y: float) -> bool:
	if samples.is_empty() or samples.size() > MAX_SAMPLES:
		return false
	for p in samples:
		if not p.is_finite():
			return false
	var mg := provider.mobile_mg(provider.ledger.world(holder_id), batch)
	if not _attach(provider, holder_id, batch, floor_y, float(mg) / samples.size()):
		return false
	mass_mg = mg
	_closed_count = samples.size()
	for p in samples:
		add_sample(p, Vector3.ZERO)
	_connect()
	return true


## Open a finite, initially empty domain. The destination has a single lot.
func begin(provider: Flow, holder_id: String, batch: String, floor_y: float, unit_mg := 0) -> bool:
	var holder := provider.ledger.world(holder_id)
	if not holder or Flow.cell(holder).is_empty() or not holder.content.lot.is_empty():
		return false
	var adaptive := unit_mg == 0
	if adaptive:
		unit_mg = ceili(float(Flow.cell(holder).capacity_mg) / BULK_SAMPLES)
	if not _attach(provider, holder_id, batch, floor_y, unit_mg):
		return false
	nominal_mg = unit_mg
	parcel_mg = ceili(1.45 * unit_mg) if adaptive else unit_mg
	return true


## Resolve an existing mobile lot in place. The bounds of its elliptical
## footprint are never a boundary, emitter or constraint during integration.
func bind_layer(provider: Flow, holder_id: String, batch: String, floor_y: float,
		footprint: Rect2, accuracy: int) -> bool:
	if not footprint.has_area() or not footprint.is_finite() or not is_finite(floor_y): return false
	var holder := provider.ledger.world(holder_id)
	if not holder or Flow.cell(holder).is_empty() or holder.content.lot.size()!=1: return false
	var mg := provider.mobile_mg(holder,batch)
	var capacity: int = Flow.cell(holder).capacity_mg
	if mg<=0 or mg>capacity or mg!=Flow.total_mg(holder.content.lot): return false
	var unit := ceili(float(capacity)/BULK_SAMPLES)
	if not _attach(provider,holder_id,batch,floor_y,unit): return false
	nominal_mg = unit
	parcel_mg = ceili(1.45*unit)
	var local := Quadrature.new()
	if not local.configure(self,accuracy): return false
	mass_mg = mg
	quadrature = local
	quadrature.footprint = footprint
	# Each accounting row gets its own spatial samples once the thermal
	# profile is attached. No tap, transfer receipt or inherited velocity.
	var count := ceili(float(mg)/unit)
	var center := footprint.get_center()
	for i in count:
		@warning_ignore("integer_division")
		var part := mg/(count-i)
		mg -= part
		sample_mg.append(part)
		carried_mg.append(part)
		add_sample(Vector3(center.x,floor_y,center.y),Vector3.ZERO,0,float(part)/unit)
	return current()


# Unused resolution is a back-pressure limit, never a second inventory.
func headroom_mg(contract_mg: int) -> int:
	if custody or parcel_mg <= 0 or not current(): return 0
	var cap: int = Flow.cell(flow.ledger.world(world_id)).capacity_mg
	return maxi(0, mini(mini(cap, contract_mg) - active_mg(), (MAX_SAMPLES - position.size()) * nominal_mg))


func active_mg() -> int:
	return mass_mg + dispersed.mass_mg + (phase.air.mg if phase else 0)


func sparse_room_mg(contract_mg: int) -> int:
	if custody or parcel_mg <= 0 or not current() or not dispersed.room(): return 0
	var capacity: int = Flow.cell(flow.ledger.world(world_id)).capacity_mg
	return maxi(0, mini(capacity, contract_mg) - active_mg())


func oldest_serial() -> int:
	var first := serials[0] if not serials.is_empty() else issued + 1
	return mini(first, dispersed.serials[0]) if dispersed.mass_mg > 0 else first


func available_from(source, contract_mg: int) -> int:
	return mini(headroom_mg(contract_mg), flow.liquid_mg(source, lot)) if source and flow else 0


## Position, momentum and the represented interval are boundary data.
func admit(source_id: String, at: Vector3, velocity_m_s: Vector3, mg := -1, duration_s := 0.) -> bool:
	if mg == -1: mg = nominal_mg
	return admit_slices(source_id, [{"centroid": at, "velocity": velocity_m_s, "duration": duration_s, "mg": mg}], mg)


## Check the entire transfer before issuance. One world step makes one
## ledger transfer, regardless of how finely the inlet was sampled.
func fits(slices: Array, amount: int) -> bool:
	if custody or amount <= 0 or slices.is_empty() or not current() or position.size() + slices.size() > MAX_SAMPLES:
		return false
	var dest := flow.ledger.world(world_id)
	if Flow.total_mg(dest.content.lot) + amount > Flow.cell(dest).capacity_mg: return false
	var total := 0
	for part: Dictionary in slices:
		if part.mg < 1 or part.mg > parcel_mg or not part.centroid.is_finite() or not part.velocity.is_finite() \
				or not is_finite(part.duration) or part.duration < 0. or part.duration > .1:
			return false
		total += int(part.mg)
	if total != amount: return false
	if not quadrature: return true
	# The runner may trim a proposal before charging. An ordinary world
	# transfer has already promised its exact amount. Check that proposal
	# in full before splitting the lot, without editing the caller's data.
	if phase and phase.solid_mg>0 and not slices.all(func(part): return part.has("seed_serial")):
		if quadrature.open_slices(self,slices.duplicate(true))!=amount: return false
	return quadrature.has_space(slices)


func fits_dispersed(parts: Array, amount: int) -> bool:
	if quadrature: return false
	if amount <= 0 or parts.is_empty() or parts.size() > dispersed.room() or sparse_room_mg(amount + active_mg()) < amount:
		return false
	var total := 0
	for part: Dictionary in parts:
		if part.mg <= 0 or not part.at.is_finite() or not part.velocity.is_finite() \
				or not is_finite(part.radius) or part.radius <= 0.: return false
		total += int(part.mg)
	return total == amount


## Only the change of custody crosses the ledger. Coalescence later
## changes the numerical representation of this same owned liquid.
func admit_dispersed(port: Inlet, parts: Array, amount: int) -> bool:
	if not port or port.flow != flow or not fits_dispersed(parts, amount): return false
	var source := port.holder
	var source_id := source.world_id
	if source_id == world_id or source != flow.ledger.world(source_id) or not flow.ledger.is_alive(source_id) \
			or flow.liquid_mg(source, lot) < amount: return false
	# The live endpoint owns BOTH the ledger record and the trajectories.
	# A caller cannot pair a real donor with a separate copy of its cloud.
	if port is Incident:
		if port.batch != lot or not port.current() or not port.airborne.matches(parts): return false
	else:
		var origin := flow.ledger.lot_origin(lot)
		if origin.get("source") != source_id or not origin.has("payer"): return false
	if not flow.ledger.split_lot(source_id, world_id, lot, amount): return false
	if port is Incident: port.airborne.withdraw(parts)
	for part: Dictionary in parts:
		issued += 1
		dispersed_count += 1
		# A split needs a new identity. Unsplit distributions retain
		# their trajectory across the change of control.
		if part.get("partial", false): part.seed_id = 2 * dispersed_count + 1
		dispersed.append_part(part, issued)
	flow.refresh_profile(source)
	flow.refresh_profile(flow.ledger.world(world_id))
	return true


func admit_slices(source_id: String, slices: Array, amount: int, outlet := "") -> bool:
	if source_id == world_id or not fits(slices, amount): return false
	var source := flow.ledger.world(source_id)
	var dest := flow.ledger.world(world_id)
	if not source or not flow.ledger.is_alive(source_id) or flow.mobile_mg(source, lot) < amount:
		return false
	for other: String in source.content.lot:
		if other != lot and flow.mobile_mg(source, other) > 0:
			return false
	if not flow.ledger.split_lot(source_id, world_id, lot, amount): return false
	flow.refresh_profile(source)
	flow.refresh_profile(dest)
	# Two mouths can spend the same grant without sharing a stream.
	var inlet := outlet if not outlet.is_empty() else source_id
	for part: Dictionary in slices:
		var mg: int = part.mg
		mass_mg += mg
		sample_mg.append(mg)
		carried_mg.append(mg)
		add_sample(part.centroid, part.velocity, 0, float(mg) / nominal_mg)
		if quadrature: quadrature.admit(issued,part)
		intervals[-1] = part.duration
		if _inlet_id == inlet and revision - _inlet_revision <= 1:
			through[-1] = _inlet_serial
		_inlet_revision = revision
		_inlet_id = inlet
		_inlet_serial = issued
		transferred_count += 1
	return true


# Coarsen only touching, compatible cells of this one controlled lot.
# A mass-weighted merge preserves centre of mass and linear momentum.
# Kinetic energy can only fall by the unresolved relative motion.
func _coarsen() -> bool:
	var best := INF
	var a := -1
	var b := -1
	var inv := 1. / (spacing*spacing)
	var urgent := position.size() >= MAX_SAMPLES-22
	var splice := false
	for k in range(0, links.size(), 2):
		var i := links[k]
		var j := links[k+1]
		if phase and not phase.may_merge(serials[i],serials[j]): continue
		if sample_mg[i] + sample_mg[j] > parcel_mg or contact[i] != contact[j] \
				or support_y[i] != support_y[j]:
			continue
		var r := position[i].distance_squared_to(position[j]) * inv
		if r > (1.48 if urgent else .88): continue
		# The usual density test is relative to the simulation pitch. At
		# low absolute flux the entire jet may weigh less than one cell.
		# Successive thin slices can share one *longer* sweep, keeping the
		# time interval and the predecessor. Don't roll them into beads.
		var exposed := (intervals[i] > 0. and _density[i] < .32) or (intervals[j] > 0. and _density[j] < .32)
		var combine := false
		if exposed:
			var diam := .5 * (_diameter[i] + _diameter[j])
			if i == j+1 and through[i] == serials[j] and intervals[j] > 0. \
					and intervals[i]+intervals[j] <= .10000001 and weights[i]+weights[j] < (.89 if urgent else .30):
				var turn := velocity[i].normalized().dot(velocity[j].normalized())
				combine = turn > .89
			# Unrelated intervals can only coarsen where their real volumes
			# have already compressed together, regardless of the budget.
			if not combine and (not urgent or r > .62*diam*diam): continue
		var v2 := velocity[i].distance_squared_to(velocity[j])
		if v2 > (6.25 if urgent else 2.25): continue
		var loss := r + .34*v2 - .62*(weights[i]+weights[j])
		if loss < best and not _crosses_solid(position[i], position[j]):
			best = loss
			splice = combine
			a = i
			b = j
	if a < 0: return false
	if not splice and sample_mg[a] > sample_mg[b]:
		var tmp := a
		a = b
		b = tmp
	var amount := sample_mg[a]+sample_mg[b]
	var t := float(sample_mg[a])/amount
	position[b] = position[b].lerp(position[a], t)
	velocity[b] = velocity[b].lerp(velocity[a], t)
	if splice:
		# The graph is canonical, so a is the younger interval here.
		intervals[b] = minf(.1, intervals[a]+intervals[b])
		if a+1 < position.size() and through[a+1] == serials[a]:
			through[a+1] = serials[b]
		if _inlet_serial == serials[a]: _inlet_serial = serials[b]
	else:
		intervals[b] = 0.
		through[b] = 0
	if phase: phase.merge(serials[a],serials[b],sample_mg[a],sample_mg[b])
	carried_mg[b] += carried_mg[a]
	sample_mg[b] = amount
	set_mass_ratio(b, float(amount)/nominal_mg)
	carried_mg.remove_at(a)
	sample_mg.remove_at(a)
	_remove_samples(PackedInt32Array([a]), false)
	return true


func _crosses_solid(a: Vector3, b: Vector3) -> bool:
	for box in obstacles:
		if box.intersects_segment(a,b) != null: return true
	return false


# Spend the reserve where neighbouring material actually separates.
# Each daughter carries the same velocity; separating them must never
# create an explosion, double charge the inlet or split through a wall.
func _refine() -> void:
	if position.size() >= MAX_SAMPLES-11: return
	var best := 0.
	var chosen := -1
	var offset := Vector3.ZERO
	var fraction := .5
	for k in range(0, links.size(), 2):
		var i := links[k]
		var j := links[k+1]
		var d := position[i] - position[j]
		var r := d.length() / spacing
		if r < .97 or r > 1.54: continue
		var dir := d.normalized()
		var opening := dir.dot(velocity[i]-velocity[j])
		if opening < .5 or r + opening*step_s/spacing < 1.19: continue
		for side in 2:
			var index := i if side == 0 else j
			if phase and phase.frozen.has(serials[index]): continue
			if weights[index] < .65 or intervals[index] > 0. or contact[index] or _density[index] > .61 or sample_mg[index] < 2: continue
			var score := r * opening * weights[index] * (1.-_density[index])
			if score > best:
				best = score
				chosen = index
				fraction = lerpf(.44, .18, smoothstep(.65, 2.8, opening))
				offset = dir * ((-.27 if side == 0 else .27) * spacing)
	if chosen < 0: return
	var p := position[chosen]
	if p.y - absf(offset.y)*1.7 <= support_y[chosen]+.5*spacing: return
	for box in obstacles:
		if box.grow(.94*spacing).has_point(p): return
	var part := clampi(roundi(sample_mg[chosen]*fraction), 1, sample_mg[chosen]-1)
	var share := roundi(carried_mg[chosen]*float(part)/sample_mg[chosen])
	var speed := velocity[chosen]
	var t := float(part) / sample_mg[chosen]
	position[chosen] -= offset * (2.*t)
	sample_mg[chosen] -= part
	carried_mg[chosen] -= share
	set_mass_ratio(chosen, float(sample_mg[chosen]) / nominal_mg)
	intervals[chosen] = 0.
	through[chosen] = 0
	add_sample(p + offset * (2.*(1.-t)), speed, serials[chosen], float(part) / nominal_mg)
	if phase: phase.split(serials[chosen],serials[-1],part,sample_mg[chosen]+part)
	sample_mg.append(part)
	carried_mg.append(share)
	support_y[-1] = support_y[chosen]


## Catch a parcel on entry into a receiving volume. Outgoing (rising)
## material may overlap the receiver on its way through the free surface.
## Select first, commit the exact residual mass once, then retire these IDs.
func collect(target_id: String, receiver: AABB) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	if not current() or target_id == world_id or not flow.ledger.is_alive(target_id) \
			or parcel_mg == 0 or not receiver.has_volume() or not receiver.is_finite():
		return hits
	var sink := flow.ledger.world(target_id)
	if not sink.components.has("water_cell"):
		return hits
	var headroom: int = sink.components.water_cell.capacity_mg - Flow.total_mg(sink.content.lot)
	if quadrature: return quadrature.collect(self,target_id,receiver,headroom)
	var indices := PackedInt32Array()
	var accepted := 0
	for i in position.size():
		if phase and phase.frozen.has(serials[i]): continue
		if velocity[i].y < 0. and receiver.has_point(position[i]) and headroom >= sample_mg[i]:
			indices.append(i)
			headroom -= sample_mg[i]
			accepted += sample_mg[i]
	if indices.is_empty():
		return hits
	if not flow.ledger.split_lot(world_id, target_id, lot, accepted):
		return hits
	mass_mg -= accepted
	flow.refresh_profile(flow.ledger.world(world_id))
	flow.refresh_profile(sink)
	for i in indices:
		if phase: phase.leave(serials[i], sample_mg[i], sample_mg[i])
		var pt := position[i]
		pt.y = receiver.end.y
		hits.append({"receiver_id": target_id, "position": pt, "velocity": velocity[i],
			"speed_m_s": -velocity[i].y, "mass_mg": sample_mg[i], "impulse_Ns": -velocity[i].y*sample_mg[i]/1.e6})
	for k in range(indices.size()-1,-1,-1):
		sample_mg.remove_at(indices[k])
		carried_mg.remove_at(indices[k])
	_remove_samples(indices)
	return hits


## Call once the world's first-contact receivers have claimed their shares.
func coalesce() -> int:
	if quadrature or not dispersed.mass_mg: return 0
	var amount := Exchange.exchange(self)
	if amount > 0:
		coalesced_mg += amount
		_contact_revision = revision
		flow.publish(world_id, world_id, "liquid_contact", "material", {},
			{"lot": lot}, {"coalesced_mg":amount, "transferred_mg":0})
	return amount


func settle(bed: ContactBed) -> bool:
	if not current() or not bed: return false
	if quadrature: return true # free shallow layer stays in the active inventory
	var before := mass_mg
	if not bed.settle(self): return false
	if mass_mg != before: _connect()
	return current()


func delegate_motion(parent: Node3D, actor: String, pin: Dictionary) -> bool:
	if custody or quadrature: return false
	var lease := Custody.new()
	if not lease.begin(self,parent,actor,pin): return false
	custody = lease
	return true


func resume_motion(actor: String) -> bool:
	if not custody or not custody.finish(self,actor): return false
	custody = null
	return true


func current() -> bool:
	if custody: return custody.current(self)
	if parcel_mg > 0:
		if sample_mg.size() != position.size() or carried_mg.size() != sample_mg.size(): return false
		var total := 0
		for i in sample_mg.size():
			var mg := sample_mg[i]
			if mg <= 0 or (mg > parcel_mg and not (quadrature and quadrature.front_rows.has(serials[i]))): return false
			total += mg
		if total != mass_mg: return false
	elif position.size() != _closed_count:
		return false
	if phase:
		if (phase.law.can_vaporize and not phase.air.current(self)) or not flow.ledger.is_alive(world_id): return false
		var frozen: Dictionary = Flow.solids(flow.ledger.world(world_id))
		if frozen.get(lot,0) != phase.solid_mg: return false
	return flow != null and flow.ledger.is_alive(world_id) \
		and flow.ledger.current_world_generation(world_id) == generation \
		and flow.mobile_mg(flow.ledger.world(world_id), lot) == mass_mg + dispersed.mass_mg - (phase.solid_mg if phase else 0)


## Bind once at the physics-world boundary, before an inlet is sampled.
func couple_solids(parent: Node3D, mirror_bed := true) -> bool:
	if not quadrature or not phase or not current() or is_instance_valid(solids) or not parent or not parent.is_inside_tree():
		return false
	solids = Custody.Sections.new()
	solids.attach(self,parent,mirror_bed)
	if solids.publish_shapes(self): return true
	parent.remove_child(solids)
	solids.queue_free()
	solids = null
	return false


## Independent neighbouring solids stay on their own ledgers. All
## members read back the same Jolt interval before any new shape is sent.
func share_motion(body) -> bool:
	return quadrature!=null and not custody and quadrature.join(self,body)


func unshare_motion(body) -> void:
	if quadrature: quadrature.leave(self,body)


func begin_world_step() -> bool:
	if not is_instance_valid(solids) or _begun==revision: return true
	if not solids.begin_step(self,quadrature.coordinator() if quadrature else null): return false
	_begun = revision
	return true


func advance(dt: float) -> bool:
	if quadrature: return quadrature.advance(self,dt)
	if custody:
		if not is_finite(dt) or dt<=0. or dt>.1 or not current() or not begin_world_step(): return false
		if not _paid.is_empty() or not custody.follow(self): return false
		observations.clear()
		step_s = dt
		revision += 1
		return true
	if not begin_motion(dt): return false
	integrate(dt)
	return finish_motion()


func take_fields() -> Array:
	var fields := _offered
	_offered = []
	return fields


## All independent phases use this same boundary, including the member
## coordinating the shared step. Each carries its own paid fields.
func begin_motion(dt: float) -> bool:
	if custody or not current() or dt<=0. or not is_finite(dt) or dt>.1 or not begin_world_step(): return false
	observations.clear()
	if is_instance_valid(solids): solids.commit_contacts(self,dt)
	_interval = dt
	_contributions = _paid
	_paid = {}
	var contributions := _contributions
	var sources := contributions.keys()
	sources.sort()
	for id in sources:
		var payment: Dictionary = contributions[id]
		if not Selection.within(self,payment.limit,payment.claim): continue
		var field: Influence = payment.field
		field.strength *= minf(1., payment.dt / dt)
		offer(field)
	if parcel_mg > 0 and not quadrature:
		var desired := 17 + ceili(.96 * mass_mg / nominal_mg)
		if position.size() > desired and (maxi(_inlet_revision, _contact_revision) == revision or position.size() >= MAX_SAMPLES-8):
			_coarsen()
		elif maxi(_inlet_revision, _contact_revision) < revision and maxi(_inlet_revision, _contact_revision) >= 0:
			_refine()
	if quadrature:
		if not phase or not phase.advance(self,dt): return false
		return true
	elif phase:
		if not phase.advance(self,dt): return false
		if phase.solid_mg:
			if not structure: structure = Network.new()
			if _neighbours.is_empty(): _connect(false)
			structure.prepare(self,phase.frozen,phase.law.solid_density,phase.law.tensile_pa)
		else:
			structure = null
			sections.clear()
	# Evaluate phase membership after exchange and before any force. The
	# selected shares contribute to the same force and impulse ceilings.
	for row: Dictionary in contributions.values():
		var applied: Influence = row.field
		applied.participation.clear()
		if structure:
			for i in serials.size(): applied.participation[serials[i]] = structure.fraction[i]
	return true


func finish_motion() -> bool:
	var dt := _interval
	if quadrature:
		if dispersed.mass_mg: dispersed.advance_free(gravity,dt)
		if is_instance_valid(solids) and not solids.publish_shapes(self): return false
	var contributions := _contributions
	_contributions = {}
	var sources := contributions.keys()
	sources.sort()
	for id in sources:
		var field: Influence = contributions[id].field
		if field.requested_ns <= 0.: continue
		flow.publish(id, world_id, "fluid_influence", "mechanical", {"position": field.frame.origin},
			{"lot":lot, "requested_ns":field.requested_ns, "counter_gravity":field.action==Influence.WEIGHT,
				"entrain":field.entrain, "phase":field.phase, "captured":field.selection_token!=0},
			{"impulse_ns":field.applied_ns, "liquid_ns":field.liquid_ns, "work_j":field.work_j})
	step_s = dt
	revision += 1
	return true


func publish(bus: Object) -> bool:
	if not flow or not material: return false
	var valid := current()
	if valid and not issued:
		return true
	if quadrature:
		return valid and phase != null and phase.publish(self,bus)
	# The receipt has already committed. Publishing the state never moves it.
	var packet := {"world_id": world_id, "world_generation": generation,
		"phenomenon_id": world_id, "stream_id": world_id, "medium": substance, "transferred_mg": 0,
		"active": valid and mass_mg > 0, "liquid_samples": {"lot": lot, "revision": revision, "bed_y": bed_y,
			"vacant": valid and mass_mg == 0, "density_kg_m3": material.density_kg_m3, "gravity_m_s2": gravity,
			"support_y": support_y if valid else PackedFloat32Array(), "boundaries": obstacles,
			"serials": serials if valid else PackedInt64Array(), "issued": issued,
			"parent_serials": parents if valid else PackedInt64Array(),
			"mass_mg": mass_mg if valid else 0, "unit_mg": parcel_mg, "spacing_m":spacing, "dt_s": step_s,
			"intervals_s": intervals if valid else PackedFloat32Array(),
			"predecessors": through if valid else PackedInt64Array(),
			"masses_mg": sample_mg if valid else PackedInt64Array(),
			"position": position if valid else PackedVector3Array(),
			"velocity": velocity if valid else PackedVector3Array(), "contact": contact if valid else PackedByteArray(),
			"links": links if valid else PackedInt64Array()}}
	if phase and valid:
		if not phase.publish(self,bus): return false
		packet.liquid_samples.bound_serials = PackedInt64Array()
		if phase.solid_mg > 0:
			packet.liquid_samples = packet.liquid_samples.duplicate(true)
			phase.filter_liquid(packet.liquid_samples)
			packet.active = packet.liquid_samples.mass_mg > 0
		packet.liquid_samples.temperature_k = phase.temperatures(packet.liquid_samples)
	return bus.publish(&"flow_transfer",packet)


func allows_flow(book: RefCounted, key: String, batch: String, right: String) -> bool:
	return not custody and flow != null and flow.ledger == book and world_id == key and lot == batch and right == "act" and current()


func solid_law():
	return phase.law


func solid_mass() -> int:
	return phase.solid_mg if phase else 0
