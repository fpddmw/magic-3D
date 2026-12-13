extends Node3D
## Metered laboratory boundary. Closing a tap leaves the stream in flight.
## Changing aim changes the velocity of *new* material only.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Inlet = preload("res://world_law/capabilities/water_inlet.gd")
const Incident = preload("res://world_law/capabilities/incident_flux.gd")
const Contact = preload("res://world_law/capabilities/droplet_contact.gd")
const Parcels = preload("res://world_law/capabilities/liquid_parcels.gd")
const Stage = preload("res://art_kit/stage/spell_stage.gd")
const Adapter = preload("res://art_kit/stage/dsl_spell_adapter.gd")
const Runner = preload("res://world_law/dag_process_runner.gd")
const Admission = preload("res://world_law/runner_ops/flow_admission.gd")
const LAB = preload("res://data/magic_v0_5/flow/assemblies.json")
const PROGRAMS := {
	"receive": preload("res://data/magic_v0_5/flow/admitted/receive.json"),
	"fall": preload("res://data/magic_v0_5/flow/admitted/fall.json"),
	"gather_fall": preload("res://data/magic_v0_5/flow/admitted/gather_fall.json"),
	"reform_weather": preload("res://data/magic_v0_5/flow/admitted/reform_weather.json"),
	"jet": preload("res://data/magic_v0_5/flow/admitted/jet.json"),
	"spring": preload("res://data/magic_v0_5/flow/admitted/spring.json"),
	"reform_created": preload("res://data/magic_v0_5/flow/admitted/reform_created.json"),
	"contain": preload("res://data/magic_v0_5/flow/admitted/contain.json"),
	"divert": preload("res://data/magic_v0_5/flow/admitted/divert.json"),
	"reform": preload("res://data/magic_v0_5/flow/admitted/reform.json"),
	"skim": preload("res://data/magic_v0_5/flow/admitted/skim.json"),
}
const ACTOR := "adventurer"
const REFERENCE_L := 960.
const STOCK_MG := 2_295_400_000
const RIM_Y := .70
const ID := "suspension"
const LOT := "cistern/0"
const BED := Vector3(-1.93, .154, -.42)
const BASIN := Vector2(1.56, 3.25)
const FOCUS := Vector3(0., 1.6, 0.)
var flow := Flow.new(Ledger.new())
var stage: Stage
var runner := Runner.new()
var bus: Stage.Bus
var focus := Marker3D.new()
var program := "contain"
var controls := {"intake": 1., "lift": 1., "boundary": 1., "guide": 1., "drain": 1.,
	"extend": 0., "compress": 0., "divide": 0.}
var center: Vector3:
	get: return focus.position
	set(value): focus.position = value
var power := 1.
var holding := false
var last_error := ""
var _serial := 0
var _commands := {}
var _intakes := {}
var _study: Dictionary
var study_rules: Array[String] = []
var _paid := 0
var _flow_readout := {}
var mana: Ledger.AccountRecord
var capacity_l := REFERENCE_L
var flow_l_s := 0. # zero selects the same fraction of admitted supply as of capacity
var capacity_mg: int
var span := 1.
var _supply_gain := 1.
var water := Parcels.new()
var film := Parcels.ContactBed.new()
var well: Inlet
var suspended: Inlet
var issuer: Inlet
var weather: Incident
var rain_mm_h := 144.
var cover := Contact.new()
var collector := Marker3D.new()
var intercepted_mg := 0
var _rain_stock: Inlet
var _aerial_live := false
var distributed := false
var free_study: bool:
	get: return creating or weather != null
var stock_mg := STOCK_MG
var outlets: Dictionary[String, Node3D] = {}
var outlet_id := ""
var supply_state := ""
var created_mg := 0
var creating := false
var tap_open := true
var fields_enabled := true
var bias := .76
var intake := BED + Vector3(.11, 0., .05)
var _drawn_mg := 0
var _outlet_m_s := Vector3.ZERO


func _init(prepared: Stage = null) -> void:
	stage = prepared if prepared else Stage.new()
	bus = stage.readout_bus
	center = FOCUS


func _ready() -> void:
	add_child(focus)
	add_child(collector)
	collector.position = Vector3(0., 1.65, 0.)
	if not stage.get_parent(): add_child(stage)
	add_child(runner)
	runner.set_physics_process(false)
	bus.published.connect(_lifecycle)


func _lifecycle(kind: StringName, packet: Dictionary) -> void:
	if kind != &"cast_lifecycle" or packet.get("cast_id") != runner.cast_id:
		return
	if packet.stage == "active":
		holding = true
	if packet.step_id == bus.CAST_SCOPE and packet.stage in ["completed", "interrupted", "release"]:
		holding = false


## Optional precompiled study. The arbitrary rule names in the file need
## no matching UI, solver, animation or material implementation.
func install(study: JSON) -> bool:
	if not study or not study.data is Dictionary or runner.running: return false
	var graph := preload("res://world_law/runner_ops/admitted_graph.gd").new()
	if not graph.decode(study.data.duplicate(true)) or not graph.fluid:
		last_error = "invalid_study"
		return false
	_study = study.data.duplicate(true)
	study_rules.assign(_study.ports.keys())
	study_rules.sort()
	for name in study_rules: controls["/" + name] = 1.
	program = "study"
	return true


func input_lot(key: String) -> String:
	var dag: Dictionary = _study if key == "study" else PROGRAMS[key].data
	for rule in dag.ports.values():
		for port in rule.inputs.values():
			if port.get("right") == "act": return port.lot
	return ""


func can_draw() -> bool:
	return not _intakes.is_empty()


func cast(key: String) -> bool:
	if not PROGRAMS.has(key) and not (key == "study" and not _study.is_empty()): return false
	if runner.running:
		runner.request_release()
		runner.advance(1./60.)
	if runner.running: return false
	runner.reset()
	_serial += 1
	var dag: Dictionary = _study if key == "study" else PROGRAMS[key].data
	var bindings := {"ledger": flow.ledger, "receipt_queue": flow.receipts, "cast_id": "studio_%d" % _serial}
	if not Adapter.cast_admitted(runner, stage, dag, bindings, ACTOR):
		last_error = runner.error if not runner.error.is_empty() else "study_refused"
		power = 0.
		holding = false
		return false
	if not runner.set_flow_span(span):
		runner.cancel("invalid_flow_span")
		return false
	var max_rate: float = dag.budget.physics.transport_kg_s
	# Reduce the tap, never enlarge the contract. The same small-domain
	# control should work with both a high-flow intake and a thin outlet.
	_supply_gain = capacity_l / REFERENCE_L
	if creating and max_rate > 0.:
		_supply_gain = minf(1., .001 * capacity_l * water.material.density_kg_m3 / max_rate)
	if weather: _supply_gain = 1.
	if flow_l_s > 0. and max_rate > 0.:
		_supply_gain = minf(1., .001 * flow_l_s * water.material.density_kg_m3 / max_rate)
	program = key
	_commands = dag.ports
	_intakes.clear()
	outlet_id = runner.flow_outlet()
	supply_state = ""
	for rule in _commands:
		if dag.scope[rule].mechanisms.any(func(k): return Admission.SUPPLIES.has(k)):
			_intakes[rule] = true
	# Preserve the inspector's source family during a relay. The pin can
	# hold either a point source or a distribution, including a moving one.
	if can_draw() or weather:
		distributed = weather != null or dag.nodes.any(func(row):
			return row.active.any(func(op): return op.get("distribution") is Dictionary))
	last_error = ""
	return true


func has_command(key: String) -> bool:
	return _commands.has(key)


func control(key: String, value: float) -> void:
	if controls.has(key):
		controls[key] = clampf(value, 0., 1.)


func fill() -> bool:
	if not is_finite(capacity_l) or capacity_l < 1. or capacity_l > REFERENCE_L \
			or not is_finite(flow_l_s) or flow_l_s < 0.:
		return false
	var profile: Parcels.Constitution = load(Parcels.WATER_MOTION)
	capacity_mg = roundi(capacity_l * profile.density_kg_m3 * 1000.)
	span = pow(capacity_l / REFERENCE_L, 1./3.)
	var book := flow.ledger
	var grant: Dictionary = LAB.data.creation.source
	var batch := input_lot(program)
	creating = batch == grant.lot
	var falling: bool = batch == LAB.data.weather.source.lot
	if not creating and not falling and batch != LOT: return false
	var basin_limit := floori((RIM_Y - BED.y) * BASIN.x * BASIN.y * profile.density_kg_m3 * 1.e6)
	if stock_mg < 0 or stock_mg > basin_limit: return false
	well = Inlet.new(flow, "cistern", basin_limit)
	var basin := Marker3D.new()
	basin.position = BED
	add_child(basin)
	well.holder.engine_binding = basin
	well.footprint_m = BASIN
	well.aperture_xz = Vector2(intake.x - BED.x, intake.z - BED.z)
	flow.ledger.create_world("focus", "world", focus)
	suspended = Inlet.new(flow, ID, capacity_mg)
	suspended.holder.engine_binding = self
	if stock_mg > 0 and not book.issue_lot(well.holder.world_id, LOT, "water", stock_mg):
		return false
	mana = book.open_account("mana", "mana", 1_200_000_000)
	if creating:
		# The host, not the study file, provisions endpoints and a payer.
		issuer = Inlet.new(flow, grant.id, capacity_mg)
		issuer.holder.engine_binding = self
		for key: String in outlets:
			if not book.create_world(key, "world", outlets[key]): return false
		if not issuer.authorize_creation(mana.account_id, batch,
				int(Admission.TARIFF.data.creation_micro_per_mg), outlets.keys()): return false
	elif falling:
		# A finite part of the existing weather. The dry control sets
		# the rate to zero, without switching the caster to creation.
		var supply: Dictionary = LAB.data.weather.source
		_rain_stock = Inlet.new(flow, "upstream", 500_000_000)
		_rain_stock.holder.engine_binding = self
		if not book.issue_lot("upstream", batch, "water", _rain_stock.capacity_mg): return false
		var sky := Marker3D.new()
		sky.position = Vector3(0., 5.65, 0.)
		add_child(sky)
		weather = Incident.new(flow, supply.id, _rain_stock.capacity_mg)
		weather.holder.engine_binding = sky
		if not weather.connect_supply(_rain_stock.holder, batch, 3.85): return false
		weather.rate_mm_h = rain_mm_h
		book.create_world(LAB.data.weather.collection.id, "world", collector)
	elif stock_mg == 0:
		last_error = "missing_water_source"
		return false
	if not water.begin(flow, ID, batch, 0.): return false
	book.create_world("stone", "world", self)
	if not film.configure(flow, "stone", Vector3(-4., 0., -4.), Vector2i(160,160), .05,
			.00034, water.material.density_kg_m3):
		return false
	cover.film = film
	cover.pool = well.holder.world_id
	cover.solid = "masonry"
	cover.drainage = "runoff"
	cover.supports = water.obstacles
	book.create_world(cover.solid, "world", self)
	book.create_world(cover.drainage, "world", self)
	var source: Inlet = issuer if creating else (weather if falling else well)
	var right := "create" if creating else ("intercept" if falling else "draw")
	if book.open_flow(ID, ACTOR, water, batch, "act").is_empty() \
			or book.open_flow(source.holder.world_id, ACTOR, source, batch, right).is_empty():
		return false
	if weather and rain_mm_h > 0.:
		# Populate in-flight inventory by real free fall before the first
		# spell, without seeding any active liquid or billing a caster.
		for i in 48:
			if not weather.emit(1./60., water.material.density_kg_m3): return false
			weather.advance(water.gravity, 1./60.)
			if not _land(): return false
		flow.receipts.drain()
	stage.warmup_pools(true)
	return _publish_pool(0.) and cast(program)


func remaining_mg() -> int:
	# The receiver may hold more than one provenance. This does not grant
	# authority to act on the other lots in this motion domain.
	var mg := 0
	for batch: String in well.holder.content.lot: mg += flow.liquid_mg(well.holder, batch)
	return mg


func level_m() -> float:
	return BED.y + remaining_mg() / (1.e6 * water.material.density_kg_m3 * BASIN.x * BASIN.y)


func _run(dt: float) -> void:
	_drawn_mg = 0
	_flow_readout.clear()
	var opening := mana.available_micro
	if runner.running:
		for key in _commands:
			var knob: String = "/" + key if program == "study" else key
			var strength: float = controls.get(knob, 1.)
			if _intakes.has(key):
				strength *= _supply_gain if tap_open else 0.
			elif not fields_enabled:
				strength = 0.
			runner.set_flow_input(key, strength * power, bias)
		runner.advance(dt)
		last_error = runner.failure_reason()
		if not runner.running: power = 0.
	_paid += opening - mana.available_micro


func _read_receipts() -> void:
	for receipt in flow.receipts.drain():
		if receipt.capability == "metered_gather" and receipt.facts.get("source_id") == well.holder.world_id:
			_drawn_mg += receipt.changes.transferred_mg
			_outlet_m_s = receipt.changes.velocity
		elif receipt.capability == "metered_create":
			created_mg += receipt.changes.transferred_mg
		elif receipt.capability == "intercept_flux":
			intercepted_mg += receipt.changes.transferred_mg
		elif receipt.capability == "flow_supply":
			supply_state = receipt.facts.state
		elif receipt.capability == "fluid_influence":
			_flow_readout[receipt.source] = receipt.changes.impulse_ns
	if supply_state == "exhausted" or (_drawn_mg > 0 and (water.mass_mg >= capacity_mg or remaining_mg() <= 0)):
		tap_open = false


func _land() -> bool:
	cover.pool_hits.clear()
	cover.hits.clear()
	var h := maxf(level_m()-BED.y, .01)
	var extent := Vector3(BASIN.x,h,BASIN.y)
	cover.basin = AABB(BED - Vector3(BASIN.x,0.,BASIN.y)*.5, extent)
	if weather and not cover.settle(flow, weather.holder.world_id, weather.batch, weather.airborne): return false
	if not cover.settle(flow, ID, water.lot, water.dispersed): return false
	water.coalesce()
	return water.current() and (not weather or weather.current())


func _publish_dispersed(dt: float) -> bool:
	var current := water.dispersed.mass_mg > 0 or (weather != null and weather.airborne.mass_mg > 0)
	if not current and not _aerial_live: return true
	_aerial_live = current
	var groups := []
	if weather and weather.airborne.mass_mg: groups.append(weather.airborne.snapshot())
	if water.dispersed.mass_mg: groups.append(water.dispersed.snapshot())
	return bus.publish(&"flow_transfer", {"world_id":ID, "phenomenon_id":ID, "medium":"water",
		"world_generation":water.generation, "revision":water.revision, "bed_y":water.bed_y,
		"dt_s":dt, "transferred_mg":0, "dispersed":groups, "lot":water.lot})


func _receive(dt: float) -> bool:
	var extent := Vector3(BASIN.x, level_m()-BED.y, BASIN.y)
	var bounds := AABB(BED-Vector3(extent.x,0.,extent.z)*.5, extent)
	var hits := water.collect(well.holder.world_id, bounds)
	hits.append_array(cover.pool_hits)
	water.impacts.append_array(cover.hits)
	if not hits.is_empty():
		var total := 0
		for hit in hits: total += int(hit.get("accepted_mg", hit.mass_mg))
		if not bus.publish(&"flow_transfer", {"world_id": well.holder.world_id,
				"phenomenon_id": well.holder.world_id, "surface_impacts": hits,
				"transferred_mg": total, "dt_s": dt, "medium": "water"}):
			return false
	if not water.impacts.is_empty():
		for hit in water.impacts:
			if not hit.has("receiver_id"): hit.receiver_id = film.receiver
		return bus.publish(&"flow_transfer", {"world_id": ID, "phenomenon_id": ID,
			"surface_impacts": water.impacts, "transferred_mg": 0, "dt_s": dt, "medium": "water"})
	return true


func _publish_pool(dt: float) -> bool:
	var h := level_m() - BED.y
	var rate := _drawn_mg / (1.e6 * maxf(.00001, dt))
	if _drawn_mg > 0:
		var sink := {"world_pt": Vector3(intake.x, level_m(), intake.z), "dt_s": dt, "flux_mg_s": rate*1.e6}
		if not bus.publish(&"flow_transfer", {"world_id": well.holder.world_id, "medium": "water",
				"phenomenon_id": well.holder.world_id, "surface_velocity": _outlet_m_s, "suction_sinks": [sink], "transferred_mg": _drawn_mg}):
			return false
	return bus.publish(&"phase_fraction", {"world_id": well.holder.world_id, "phenomenon_id": well.holder.world_id,
		"fraction": 0., "total_mass_mg": remaining_mg(), "ice_mass_mg": 0, "dt_s": dt,
		"footprint": Vector3(BASIN.x, h, BASIN.y), "bed": BED, "waterline_y": level_m(),
		"locus": intake, "liquid_m3": h * BASIN.x * BASIN.y, "solid_m3": 0.,
		"angle_rad": 0., "angular_speed_rad_s": 0.,
		"velocity": Vector3.UP * rate / (water.material.density_kg_m3 * BASIN.x * BASIN.y)})


func step(dt: float) -> bool:
	if not water.current():
		water.publish(bus)
		return false
	if not is_finite(dt) or dt <= 0. or dt > .1:
		return false
	if weather and not weather.emit(dt, water.material.density_kg_m3): return false
	_run(dt)
	if not water.advance(dt): return false
	if weather: weather.advance(water.gravity, dt)
	if not _land() or not _receive(dt): return false
	if not water.settle(film) or not film.publish(bus): return false
	_read_receipts()
	stage.advance(dt)
	return water.publish(bus) and _publish_pool(dt) and _publish_dispersed(dt)
