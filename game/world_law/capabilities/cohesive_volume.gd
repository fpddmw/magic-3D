extends RefCounted
## A single confined volume at the melt point. Conserves lot identity, including
## through accretion and thaw. Free translation and one spin axis. A rooted
## stock has a fixed bed, no suspended reaction and no airborne motion.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Stream = preload("res://world_law/capabilities/advected_gather_stream.gd")

var flow: Flow
var holder: Ledger.WorldRecord
var anchor: Vector3
var center: Vector3
var velocity := Vector3.ZERO
var angle := 0.0
var omega := 0.0
var reaction := Vector3.ZERO
var load_ratio := 0.
var support_id := ""
var rooted := false
var bed_extent := Vector2.ONE
var grounded := false
var _momentum := 0.


func _init(provider: Flow, id: String, at: Vector3, attached := false) -> void:
	flow = provider
	holder = flow.ledger.create_world(id, "cohesive_volume")
	holder.components.water_cell = {"ice_lots": {}, "outlets": []}
	holder.geometry.carrier = "Body"
	holder.natural_capabilities.append("material_flow")
	anchor = at
	center = at
	rooted = attached


func ice_mg() -> int:
	return Flow.total_mg(holder.components.water_cell.ice_lots)


func mass_mg() -> int:
	return Flow.total_mg(holder.content.lot)


func radius_m() -> float:
	var solid := ice_mg()
	var volume := solid / Phase.ICE_DENSITY_MG_M3 + (mass_mg() - solid) / Stream.WATER_MG_M3
	return pow(3. * volume / (4. * PI), 1. / 3.)


func exchange(account_id: String, operation: String, signed_uJ: int, at := Vector3.INF, reach_m := INF) -> int:
	var account := flow.ledger.account(account_id)
	if not account or operation.is_empty() or not signed_uJ or reach_m < 0.:
		return 0
	if at.is_finite() and center.distance_to(at) > reach_m + radius_m():
		return 0
	var cold := signed_uJ < 0
	var budget := mini(absi(signed_uJ), account.available_micro)
	@warning_ignore("integer_division")
	var available := budget / Phase.FUSION_UJ_PER_MG
	var ids: Array = holder.content.lot.keys()
	ids.sort()
	# One request may span multiple provenances. Replaying a partially settled
	# request must not roll its original allowance forward onto the next lot.
	for lot: String in ids:
		if not account.transaction(operation + "/" + lot).is_empty():
			return 0
	var converted := 0
	for lot: String in ids:
		if available <= 0:
			break
		var op := operation + "/" + lot
		var stock := flow.liquid_mg(holder, lot) if cold else int(holder.components.water_cell.ice_lots.get(lot, 0))
		var take := mini(stock, available)
		if take > 0 and Phase.convert_share(flow, holder, lot, take, account_id, op, cold) == "committed":
			converted += take
			available -= take
	return converted if cold else -converted


func _capacity_n() -> float:
	var link := flow.ledger.relation(support_id)
	if not link or link.suppressed or not link.supplied or link.capacity_unit != "support_capacity" \
			or "mechanical_support" not in link.conditions or link.endpoints.get("holder") != holder.world_id:
		return 0.
	return link.capacity_micro / 1e6


func step(dt: float, floor_y: float, torque_nm := 0.) -> void:
	if dt <= 0.:
		return
	reaction = Vector3.ZERO
	load_ratio = 0.
	var mass := mass_mg() / 1e6
	var r := radius_m()
	grounded = rooted
	if mass <= 0.:
		center = anchor
		velocity = Vector3.ZERO
	if mass <= 0. or rooted:
		omega = 0.
		_momentum = 0.
		return
	var cap := _capacity_n()
	var gravity := Vector3.DOWN * Stream.G_M_S2
	if cap > 0.:
		var demand := mass * (-gravity + (anchor - center) * 36. - velocity * 12.)
		reaction = demand.limit_length(cap)
		load_ratio = demand.length() / cap
	var a := gravity + reaction / mass
	center += dt * (velocity + .5 * dt * a)
	velocity += a * dt
	if center.y - r <= floor_y:
		grounded = true
		center.y = floor_y + r
		velocity.y = maxf(0., velocity.y)
	var inertia := mass * r * r * .4
	var resistance := 3.6 if grounded else .65
	_momentum = (_momentum + torque_nm * dt) * exp(-resistance * dt)
	# Saturating drag keeps equatorial speed bounded as the body shrinks.
	_momentum = clampf(_momentum, -6. * inertia / r, 6. * inertia / r)
	omega = _momentum / inertia
	angle = wrapf(angle + dt * omega, -PI, PI)
	holder.geometry.merge({"center": center, "radius_m": r, "velocity": velocity}, true)


## Drain only unbound liquid at a contact. This cannot transfer frozen lots.
## Characteristic drainage time is the free-fall time over the current radius.
func drain_contact(receiver: Ledger.WorldRecord, dt: float) -> int:
	if not grounded or rooted or not receiver or dt <= 0. or not receiver.components.has("water_cell"):
		return 0
	var liquid := mass_mg() - ice_mg()
	var time_s := sqrt(2. * radius_m() / Stream.G_M_S2)
	var free := int(receiver.components.water_cell.get("capacity_mg", 0)) - Flow.total_mg(receiver.content.lot)
	var take := mini(free, ceili(liquid * minf(1., dt / maxf(dt, time_s))))
	if take <= 0:
		return 0
	var move := flow.ledger.commit_advected_gather([holder.world_id], receiver.world_id, take, flow)
	var arrived: int = move.transferred_mg
	if arrived and is_instance_valid(receiver.engine_binding) and receiver.engine_binding.has_method("on_advected_water_deducted"):
		receiver.engine_binding.on_advected_water_deducted(-arrived)
	return arrived


func publish(bus: Object, dt: float, delta_ice_mg := 0) -> void:
	var solid := ice_mg()
	var total := mass_mg()
	var radius := radius_m()
	var n := reaction.normalized() if reaction.length() > .0001 else Vector3.UP
	var id := holder.world_id
	var extent := Vector3(bed_extent.x, 2. * radius, bed_extent.y) if rooted else Vector3.ONE * radius * 2.
	bus.publish(&"phase_fraction", {"world_id": id, "phenomenon_id": id, "bed": center,
		"footprint": extent, "ice_mass_mg": solid, "total_mass_mg": total,
		"fraction": float(solid) / maxi(1, total), "liquid_m3": (total - solid) / Stream.WATER_MG_M3,
		"solid_m3": solid / Phase.ICE_DENSITY_MG_M3, "delta_ice_mg": delta_ice_mg,
		"angle_rad": angle, "angular_speed_rad_s": omega, "velocity": velocity, "dt_s": dt})
	bus.publish(&"support_pressure", {"world_id": id, "phenomenon_id": support_id if support_id else id,
		"normal": n, "contact_point": center - n * radius, "contact_radius_m": radius,
		"load_ratio": load_ratio, "pressure_ratio": minf(1., load_ratio), "punctured": false,
		"active": reaction.length() > .0001, "reaction_N": reaction.length()})
