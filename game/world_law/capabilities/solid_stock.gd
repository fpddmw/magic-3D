extends RefCounted
## An ordinary solid owns one existing inventory and one material chart.
## Its motion, stress, separation and custody all use the regular spatial
## quadrature. It cannot present itself to the liquid inlet as a source.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Law = preload("res://world_law/capabilities/solid_constitution.gd")
const Quadrature = preload("res://world_law/capabilities/parcel_quadrature.gd")
const Sections = preload("res://world_law/capabilities/solid_sections.gd")

var flow: Flow
var quadrature := Quadrature.new()
var solids: Sections
var world_id: String
var lot: String
var generation := 0
var mass_mg := 0
var energy_uj := 0
var bound_moisture := 0. # Opening mass fraction, included in the existing lot.
var substance: String
var revision := 0
var gravity := Vector3.DOWN*9.81
var bed_y := 0.
var restitution := 0.
var obstacles: Array[AABB] = []
var observations: Array[Dictionary] = []
var serials := PackedInt64Array([1])
var phase = null # no phase-transition capability
var _owners := {} # borrowed material selections, same lifetime as in a phase domain
var _law: Law
var _begun := -1


func solid_law() -> Law:
	return _law


func solid_mass() -> int:
	return mass_mg


func current() -> bool:
	if not flow or mass_mg<=0 or not flow.ledger.is_alive(world_id) \
			or flow.ledger.current_world_generation(world_id)!=generation: return false
	var holder := flow.ledger.world(world_id)
	var owner: WeakRef = holder.components.get("material_owner")
	return owner!=null and owner.get_ref()==self and holder.engine_binding==solids \
		and is_instance_valid(solids) and solids.is_inside_tree() and not solids.is_queued_for_deletion() \
		and holder.components.has("solid_motion") and holder.components.has("thermal") \
		and holder.content.lot.get(lot,0)==mass_mg


func update_stock(summary: PackedByteArray) -> bool:
	if summary.decode_s64(Quadrature.HEADER)!=serials[0] or summary.decode_s64(Quadrature.HEADER+8)!=mass_mg:
		return false
	energy_uj = summary.decode_s64(32)
	return true


## Run geometric admission before touching either an existing object or
## its ledger. If a lot is supplied it must already be held in full here.
func bind(source: Flow, id: String, medium: String, parent: Node3D, frame: Transform3D,
		triangles: PackedVector3Array, temperature_k: float, velocity := Vector3.ZERO,
		spin := Vector3.ZERO, inventory := "", prior: CollisionObject3D = null) -> bool:
	if flow or not source or id.is_empty() or not parent or not parent.is_inside_tree(): return false
	if not frame.is_finite() or not velocity.is_finite() or not spin.is_finite(): return false
	_law = Flow.Registry.solid_law(medium)
	if not _law or Flow.Registry.pair(medium) or not is_finite(temperature_k) or temperature_k<=0.: return false
	var record := source.ledger.world(id)
	var mg := 0
	if inventory:
		if not record or not prior or record.engine_binding!=prior or not source.ledger.is_alive(id) \
				or not source.ledger.control_ticket(id).is_empty() \
				or record.content.lot.size()!=1 or not record.grants.is_empty() \
				or record.components.has("solid_motion") or record.components.has("material_owner") \
				or record.components.has("thermal"): return false
		if prior is RigidBody3D and not prior.freeze: return false
		var origin := source.ledger.lot_origin(inventory)
		mg = record.content.lot.get(inventory,0)
		if mg<1 or origin.get("medium_profile","")!=medium: return false
	elif record or source.ledger.lot_origin(id+"/stock"): return false
	restitution = Flow.Registry.profile(medium).bounce
	var proposal := quadrature.prepare_stock(self,frame,triangles,temperature_k,mg,velocity,spin)
	if proposal.is_empty(): return false
	mass_mg = proposal.decode_s64(16)
	if not quadrature._accept(proposal) or not quadrature._summarize(self): return false
	flow = source
	world_id = id
	substance = medium
	lot = inventory if inventory else id+"/stock"
	if not record:
		record = flow.ledger.create_world(id,"world")
		if not record or not flow.ledger.issue_lot(id,lot,medium,mass_mg): return false
	record.components.material_owner = weakref(self)
	record.components.motion = "material"
	record.natural_capabilities.erase("brittle_response")
	if not record.natural_capabilities.has("rigid_contact"): record.natural_capabilities.append("rigid_contact")
	record.components.medium_profile = medium
	var capacity := _law.solid_specific_j_kg_k*mass_mg
	if not Thermal.configure(record,energy_uj/capacity,capacity*1.e-6): return false
	record.components.thermal.sensible_micro_J = energy_uj
	if not Thermal.contact_conductance(record,_law.conductance_w_m2_k): return false
	solids = Sections.new()
	# The surrounding world already owns the floor and the actual Jolt
	# collision shapes. Mirror the ground once, never once per object.
	solids.shared_floor = true
	solids.attach(self,parent,false,true)
	if not solids.publish_shapes(self): return false
	solids.global_position = frame.origin
	return true


func share_motion(body) -> bool:
	return quadrature.join(self,body)


func unshare_motion(body) -> void:
	quadrature.leave(self,body)


func conductance() -> float:
	return flow.ledger.world(world_id).components.thermal.contact_w_m2_k


func exchange_sensible(delta: int) -> void:
	if delta: Thermal.add_sensible(flow.ledger.world(world_id).components.thermal,delta)


func register_selection(holder: RefCounted) -> int:
	var token := holder.get_instance_id()
	_owners[token] = weakref(holder)
	return token


func begin_world_step() -> bool:
	if _begun==revision: return true
	if not solids.begin_step(self,quadrature.coordinator()): return false
	_begun = revision
	return true


func begin_motion(dt: float) -> bool:
	if dt<=0. or dt>.1 or not is_finite(dt) or not current(): return false
	var recorded: int = flow.ledger.world(world_id).components.thermal.sensible_micro_J
	if recorded!=energy_uj and not quadrature.sync_sensible(self,recorded): return false
	observations.clear()
	quadrature._dt = dt
	for token in _owners.keys():
		if not _owners[token].get_ref(): _owners.erase(token)
	if not quadrature._retire_selections(self): return false
	return begin_world_step()


func advance(dt: float, fields := []) -> bool:
	return quadrature.advance(self,dt,fields)


func finish_motion() -> bool:
	if not solids.publish_shapes(self): return false
	solids.global_position = (quadrature.lower+quadrature.upper)*.5
	revision += 1
	return true


## Positions always update. A new surface arrives only for a changed
## membership or geometry, including split pieces from a second impact.
func read_surface(known: PackedFloat64Array) -> PackedByteArray:
	var cmd := quadrature._params(self,25)
	cmd.append_array(known)
	var poses := PackedByteArray()
	if solids.delegated_count:
		poses = solids.observed_poses(self)
		if poses.is_empty(): return PackedByteArray()
	return quadrature._request(cmd.to_byte_array(),poses)


## Per-point current state in the original material chart. Read only.
func sample_surface_state() -> PackedByteArray:
	return quadrature._request(PackedFloat64Array([45.]).to_byte_array())
