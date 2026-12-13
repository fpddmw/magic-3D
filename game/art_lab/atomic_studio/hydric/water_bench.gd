extends "res://art_lab/atomic_studio/sluice/water_fixture.gd"
## Inputs to the laboratory only. Each reach has a fixed landing point.
## Existing packets drain on their original reach after any valve change.
const Inlet = preload("res://world_law/capabilities/water_inlet.gd")
const Reach = preload("res://world_law/capabilities/open_water_reach.gd")
const Stock = preload("res://world_law/capabilities/cohesive_volume.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Bus = preload("res://art_kit/stage/spell_readout_bus.gd")
const AREA := Vector2(3.32, 1.92)
const TRAY := Vector3(.85, -.96, 0.)
const POOL := Vector3(-2., -1.02, 0.)
const INLETS := [Vector3(-2., -.994, 0.), Vector3(-2.12, .86, 0.), Vector3(.55, 2.05, 0.)]
enum Receiver { SURFACE, VOLUME, ROOT }

var target := Pool.new()
var stock: Stock
var grant := Grant.new()
var mouths: Array[Inlet] = []
var risers: Array[Reach] = []
var catch: Inlet
var overfall: Reach
var reaches: Array[Reach] = []
var receiver := Receiver.SURFACE
var entry := 0
var manifest := false
var open := false
var spin := false
var heat := 0
var flux_kg_s := 240.
var thermal_kg_s := 430.
var locus := Vector2(-.35, .03)
var contact_m := .25
var step_id := 0
var arrival_mg := 0
var landed_mg := 0
var drawn_mg := 0
var contact_mg := 0
var delta_mg := 0
var last_receipts := []
var bus := Bus.new()


func setup(where: Receiver, initial_mg: int) -> void:
	receiver = where
	add_child(hall)
	add_child(source)
	source.position = POOL
	source.configure(flow, "basin", 2_000_000_000, Vector2(1.58, 1.42))
	hall.ledger.issue_lot("basin", "well", "water", 1_720_000_000)
	source.on_advected_water_deducted(0)
	add_child(target)
	target.position = TRAY
	target.configure(flow, "tray", 6_000_000_000, AREA)
	# A shallow basin with a dry lip. The same mask gates the thermal solver.
	var shore := PackedByteArray()
	var cells := Vector2i(26, 15)
	for z in cells.y:
		for x in cells.x:
			var p := (2. * Vector2(x, z) + Vector2.ONE - Vector2(cells)) / (Vector2(cells) - 2.*Vector2.ONE)
			var a := p.angle()
			var rim := .965 + .052 * sin(5. * a) + .046 * cos(3. * a) + .029 * cos(9. * a)
			shore.append(1 if p.length() > rim else 0)
	target.configure_subgrid(cells.x, cells.y, PackedInt64Array(), shore)
	var root := where == Receiver.ROOT
	center = TRAY if root else Vector3(TRAY.x, .36, 0.)
	stock = Stock.new(flow, "stock", center, root)
	stock.bed_extent = Vector2(2.35, 1.65)
	var end: Ledger.WorldRecord = target.record if where == Receiver.SURFACE else stock.holder
	if initial_mg > 0:
		hall.ledger.issue_lot(end.world_id, "initial", "water", initial_mg)
		if end == target.record:
			target.on_advected_water_deducted(0)
	hall.ledger.open_account("latent", "thermal_J", 16_000_000_000 * Phase.FUSION_UJ_PER_MG)
	hall.ledger.open_account("supply", "material_kg", 1_580_000_000)
	if where == Receiver.VOLUME:
		hall.ledger.open_account("drive", "kinetic", 120_000_000_000)
		var reserve := hall.ledger.open_account("bearing", "support_capacity", 45_000_000_000)
		add_child(grant)
		stock.support_id = "suspension"
		grant.grant_capability(hall.ledger, stock.support_id, "basin", stock.holder.world_id,
			"mechanical_support", 45000., reserve, 0, flow.receipts)
	else:
		grant.free()
	var arrival := TRAY if where == Receiver.SURFACE else center
	if where == Receiver.VOLUME:
		catch = Inlet.new(flow, "catch", 120_000_000)
		end = catch.holder
		overfall = _connect_port("fall", end, target.record, center, TRAY, .39)
	for i in INLETS.size():
		var mouth := Inlet.new(flow, "mouth_%d" % i, 120_000_000)
		mouths.append(mouth)
		if i > 0:
			risers.append(_connect_port("feed_%d" % i, source.record, mouth.holder,
				INLETS[0], INLETS[i], .46 if i == 1 else .81))
		var duration: float = [.92, .67, .39][i]
		reaches.append(_connect_port("reach_%d" % i, mouth.holder, end, INLETS[i], arrival, duration))


func _connect_port(id: String, src: Ledger.WorldRecord, dst: Ledger.WorldRecord,
		at: Vector3, end: Vector3, duration: float) -> Reach:
	var g := Vector3.DOWN * Stream.G_M_S2
	var launch := (end - at) / duration - .5 * g * duration
	return Reach.new(flow, id, src, dst, at, launch, duration, g)


func routes() -> Array:
	var all := reaches + risers
	if overfall:
		all.append(overfall)
	return all


func stock_mg() -> int:
	return Flow.total_mg(target.record.content.lot) if receiver == Receiver.SURFACE else stock.mass_mg()


func solid_mg() -> int:
	return target.total_ice_mg() if receiver == Receiver.SURFACE else stock.ice_mg()


func exchange(signed_mg: int, uniform := false) -> int:
	if not signed_mg:
		return 0
	var operation := "exchange/%d" % step_id
	var energy := signed_mg * Phase.FUSION_UJ_PER_MG
	if receiver != Receiver.SURFACE:
		return stock.exchange("latent", operation, energy)
	var at := Vector3.INF if uniform else TRAY + Vector3(locus.x, 0., locus.y)
	var result := Phase.apply_thermal_flux(flow, "tray", "latent", operation,
		energy, at, INF if uniform else contact_m)
	return result.delta_ice_mg


func advance(dt: float) -> void:
	if dt <= 0.:
		return
	step_id += 1
	var left := source.total_liquid_mg()
	var received := Flow.total_mg(target.record.content.lot)
	var amount := roundi(flux_kg_s * 1e6 * dt) if open else 0
	if amount > 0:
		if manifest:
			mouths[entry].manifest("supply", "issue/%d" % step_id, amount)
		elif entry == 0:
			mouths[entry].borrow(["basin"], amount)
	for i in risers.size():
		risers[i].step(amount if not manifest and entry == i + 1 else 0, dt)
	arrival_mg = 0
	for i in reaches.size():
		var stock_at_entry := mouths[i].discharge_mg(dt, .061)
		arrival_mg += reaches[i].step(stock_at_entry, dt)
	if overfall:
		# The meeting point stays put. When the receiver leaves, subsequent
		# arrivals fall from that same point instead of following it remotely.
		if grant.is_active() and stock.center.distance_to(center) <= maxf(.01, stock.radius_m()):
			flow.ledger.commit_advected_gather([catch.holder.world_id], "stock", arrival_mg, flow)
		landed_mg += overfall.step(Flow.total_mg(catch.holder.content.lot), dt)
	delta_mg = exchange(heat * roundi(thermal_kg_s * 1e6 * dt))
	if receiver != Receiver.SURFACE:
		var torque := 0.
		if spin and not stock.rooted:
			var inertia := stock.mass_mg() / 1e6 * stock.radius_m() ** 2 * .4
			var wanted := inertia * 4.
			var work := ceili(1e6 * wanted * (maxf(0., stock.omega) + 2. * dt) * dt)
			if work > 0 and hall.ledger.account("drive").spend("torque/%d" % step_id, "kinetic", work):
				torque = wanted
		var floor_y := TRAY.y + target.waterline_y_local()
		stock.step(dt, floor_y, torque)
		if stock.grounded and not stock.rooted:
			landed_mg += stock.drain_contact(target.record, dt)
	drawn_mg = left - source.total_liquid_mg()
	contact_mg = Flow.total_mg(target.record.content.lot) - received
	last_receipts = flow.receipts.drain()


func publish(dt: float) -> void:
	if drawn_mg > 0:
		bus.publish(&"flow_transfer", {"world_id": "basin", "medium": "water", "transferred_mg": drawn_mg,
			"suction_sinks": [{"world_pt": INLETS[0], "flux_mg_s": float(drawn_mg) / dt, "dt_s": dt}]})
	if contact_mg > 0:
		var speed := 0.
		for leg: Reach in routes():
			if leg.downstream == target.record and leg.arrived_mg > 0:
				speed = maxf(speed, (leg.velocity + leg.acceleration * leg.duration).length())
		bus.publish(&"flow_transfer", {"world_id": "tray", "medium": "water", "transferred_mg": contact_mg,
			"surface_impacts": [{"position": TRAY, "speed_m_s": maxf(speed, stock.velocity.length())}]})
	var frame := source.phase_field_snapshot()
	frame.dt_s = dt
	bus.publish(&"phase_fraction", frame)
	for i in mouths.size():
		mouths[i].publish(bus, INLETS[i], dt)
	for reach: Reach in routes():
		var id := reach.holder.world_id
		reach.publish(bus, {"world_id": id, "phenomenon_id": id}, dt)
	frame = target.phase_field_snapshot()
	frame.delta_ice_mg = delta_mg if receiver == Receiver.SURFACE else 0
	frame.dt_s = dt
	bus.publish(&"phase_fraction", frame)
	if receiver != Receiver.SURFACE:
		stock.publish(bus, dt, delta_mg)
