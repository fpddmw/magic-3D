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
	"circulate_stock": preload("res://data/magic_v0_5/flow/admitted/circulate_stock.json"),
	"twist_inlet": preload("res://data/magic_v0_5/flow/admitted/twist_inlet.json"),
	"take_bend": preload("res://data/magic_v0_5/flow/admitted/take_bend.json"),
	"take_loop": preload("res://data/magic_v0_5/flow/admitted/take_loop.json"),
	"part_inlet": preload("res://data/magic_v0_5/flow/admitted/part_inlet.json"),
	"curl_stock": preload("res://data/magic_v0_5/flow/admitted/curl_stock.json"),
	"stretch_stock": preload("res://data/magic_v0_5/flow/admitted/stretch_stock.json"),
	"spread_stock": preload("res://data/magic_v0_5/flow/admitted/spread_stock.json"),
	"route_stock": preload("res://data/magic_v0_5/flow/admitted/route_stock.json"),
	"lift_stock": preload("res://data/magic_v0_5/flow/admitted/lift_stock.json"),
	"boost_supply": preload("res://data/magic_v0_5/flow/admitted/boost_supply.json"),
	"drive_current": preload("res://data/magic_v0_5/flow/admitted/drive_current.json"),
	"draw_section": preload("res://data/magic_v0_5/flow/admitted/draw_section.json"),
	"drive_width": preload("res://data/magic_v0_5/flow/admitted/drive_width.json"),
	"steer_cooling": preload("res://data/magic_v0_5/flow/admitted/steer_cooling.json"),
	"leading_draw": preload("res://data/magic_v0_5/flow/admitted/leading_draw.json"),
	"direct_section": preload("res://data/magic_v0_5/flow/admitted/direct_section.json"),
	"extend_section": preload("res://data/magic_v0_5/flow/admitted/extend_section.json"),
	"adhere": preload("res://data/magic_v0_5/flow/admitted/adhere.json"),
	"gather_skin": preload("res://data/magic_v0_5/flow/admitted/gather_skin.json"),
	"raise_span": preload("res://data/magic_v0_5/flow/admitted/raise_span.json"),
	"control_section": preload("res://data/magic_v0_5/flow/admitted/control_section.json"),
	"stream_path": preload("res://data/magic_v0_5/flow/admitted/stream_path.json"),
	"contact_heat": preload("res://data/magic_v0_5/flow/admitted/contact_heat.json"),
	"leading_feed": preload("res://data/magic_v0_5/flow/admitted/leading_feed.json"),
	"support_span": preload("res://data/magic_v0_5/flow/admitted/support_span.json"),
	"ambient_phase": preload("res://data/magic_v0_5/flow/admitted/ambient_phase.json"),
	"form_metal": preload("res://data/magic_v0_5/flow/admitted/form_metal.json"),
	"narrow_flow": preload("res://data/magic_v0_5/flow/admitted/narrow_flow.json"),
	"flow_metal": preload("res://data/magic_v0_5/flow/admitted/flow_metal.json"),
	"drive_stock": preload("res://data/magic_v0_5/flow/admitted/drive_stock.json"),
	"drive_layer": preload("res://data/magic_v0_5/flow/admitted/drive_layer.json"),
	"support_stock": preload("res://data/magic_v0_5/flow/admitted/support_stock.json"),
	"turn_flow": preload("res://data/magic_v0_5/flow/admitted/turn_flow.json"),
	"shear_flow": preload("res://data/magic_v0_5/flow/admitted/shear_flow.json"),
	"divide_flow": preload("res://data/magic_v0_5/flow/admitted/divide_flow.json"),
	"release_flow": preload("res://data/magic_v0_5/flow/admitted/release_flow.json"),
	"rotate_flow": preload("res://data/magic_v0_5/flow/admitted/rotate_flow.json"),
	"lift_flow": preload("res://data/magic_v0_5/flow/admitted/lift_flow.json"),
	"confine_flow": preload("res://data/magic_v0_5/flow/admitted/confine_flow.json"),
	"hold_solid": preload("res://data/magic_v0_5/flow/admitted/hold_solid.json"),
	"part_flow": preload("res://data/magic_v0_5/flow/admitted/part_flow.json"),
	"reclaim_pool": preload("res://data/magic_v0_5/flow/admitted/reclaim_pool.json"),
	"reclaim_rain": preload("res://data/magic_v0_5/flow/admitted/reclaim_rain.json"),
	"grow_axial": preload("res://data/magic_v0_5/flow/admitted/grow_axial.json"),
	"grow_bed": preload("res://data/magic_v0_5/flow/admitted/grow_bed.json"),
	"deposit_field": preload("res://data/magic_v0_5/flow/admitted/deposit_field.json"),
	"deposit_strip": preload("res://data/magic_v0_5/flow/admitted/deposit_strip.json"),
	"deposit_band": preload("res://data/magic_v0_5/flow/admitted/deposit_band.json"),
	"deposit_patch": preload("res://data/magic_v0_5/flow/admitted/deposit_patch.json"),
	"deposit_row": preload("res://data/magic_v0_5/flow/admitted/deposit_row.json"),
	"deposit_edge": preload("res://data/magic_v0_5/flow/admitted/deposit_edge.json"),
	"deposit_brush": preload("res://data/magic_v0_5/flow/admitted/deposit_brush.json"),
	"draw_front": preload("res://data/magic_v0_5/flow/admitted/draw_front.json"),
	"draw_edge": preload("res://data/magic_v0_5/flow/admitted/draw_edge.json"),
	"chill_inlet": preload("res://data/magic_v0_5/flow/admitted/chill_inlet.json"),
	"deposit_span": preload("res://data/magic_v0_5/flow/admitted/deposit_span.json"),
	"deposit_wet": preload("res://data/magic_v0_5/flow/admitted/deposit_wet.json"),
	"grow_nucleus": preload("res://data/magic_v0_5/flow/admitted/grow_nucleus.json"),
	"grow_pair": preload("res://data/magic_v0_5/flow/admitted/grow_pair.json"),
	"grow_divided": preload("res://data/magic_v0_5/flow/admitted/grow_divided.json"),
	"grow_broad": preload("res://data/magic_v0_5/flow/admitted/grow_broad.json"),
	"grow_turning": preload("res://data/magic_v0_5/flow/admitted/grow_turning.json"),
	"reclaim": preload("res://data/magic_v0_5/flow/admitted/reclaim.json"),
	"pour": preload("res://data/magic_v0_5/flow/admitted/pour.json"),
	"heat_exchange": preload("res://data/magic_v0_5/flow/admitted/heat_exchange.json"),
	"anneal": preload("res://data/magic_v0_5/flow/admitted/anneal.json"),
	"chill_outlet": preload("res://data/magic_v0_5/flow/admitted/chill_outlet.json"),
	"chill": preload("res://data/magic_v0_5/flow/admitted/chill.json"),
	"chill_spring": preload("res://data/magic_v0_5/flow/admitted/chill_spring.json"),
	"chill_rain": preload("res://data/magic_v0_5/flow/admitted/chill_rain.json"),
	"temper": preload("res://data/magic_v0_5/flow/admitted/temper.json"),
	"temper_created": preload("res://data/magic_v0_5/flow/admitted/temper_created.json"),
	"temper_weather": preload("res://data/magic_v0_5/flow/admitted/temper_weather.json"),
	"track": preload("res://data/magic_v0_5/flow/admitted/track.json"),
	"exchange": preload("res://data/magic_v0_5/flow/admitted/exchange.json"),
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
	"feed_centre": preload("res://data/magic_v0_5/flow/admitted/feed_centre.json"),
	"feed_slit": preload("res://data/magic_v0_5/flow/admitted/feed_slit.json"),
	"feed_band": preload("res://data/magic_v0_5/flow/admitted/feed_band.json"),
	"feed_volume": preload("res://data/magic_v0_5/flow/admitted/feed_volume.json"),
	"feed_contact": preload("res://data/magic_v0_5/flow/admitted/feed_contact.json"),
	"wet_rim": preload("res://data/magic_v0_5/flow/admitted/wet_rim.json"),
	"feed_film": preload("res://data/magic_v0_5/flow/admitted/feed_film.json"),
	"chill_skin": preload("res://data/magic_v0_5/flow/admitted/chill_skin.json"),
	"stream_film": preload("res://data/magic_v0_5/flow/admitted/stream_film.json"),
	"wet_sheet": preload("res://data/magic_v0_5/flow/admitted/wet_sheet.json"),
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
const World = preload("res://world_law/capabilities/material_world.gd")
var flow := Flow.new(Ledger.new())
var world := World.new(flow)
var stage: Stage
var runner := Runner.new()
const LiveCast = preload("res://runtime/live_cast.gd")
var live: Array[LiveCast] = []
var bus: Stage.Bus
var focus := Marker3D.new()
var pivot := Marker3D.new()
var sink := Marker3D.new()
var heater := Marker3D.new()
var _thermal := {}
var _formation := {}
var mechanical_inputs := {}
var dispersions := {}
var recipients := {}
var volatile_open := true
var program := "contain"
# An existing laboratory inventory can advance without any equipped DAG.
var stock_handle := ""
var controls := {"cold":0., "heat":0., "intake": 1., "lift": 1., "boundary": 1., "guide": 1., "drain": 1.,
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
var pivot_rules := {}
var _study: Dictionary
var study_rules: Array[String] = []
var _paid := 0
var _flow_readout := {}
# Actual receipts this tick. x is liquid, y is solid. A handle can contain both.
var lift_ns := Vector2.ZERO
var entrain_ns := Vector2.ZERO
var mana: Ledger.AccountRecord
var capacity_l := REFERENCE_L
var interface_resolution := 0
var flow_l_s := 0. # zero selects the same fraction of admitted supply as of capacity
var capacity_mg: int
var span := 1.
var _supply_gain := 1.
var inlet_limit_l_s := 0.
const AirVolume = preload("res://world_law/capabilities/air_volume.gd")
var air: AirVolume:
	get: return world.air
var water: Parcels
var refinement := 2048
var material_pin := {}
var film := Parcels.ContactBed.new()
var well: Inlet
# Inventory can exist off-stage. Only a physically present receiving
# surface can intercept a stream or droplets passing through the domain.
var receive_at_basin := true
var suspended: Inlet
var issuer: Inlet
var weather: Incident
var rain_mm_h := 144.
var rain_origin := Vector3(0.,5.65,0.)
var rain_radius_m := 3.85
var cover := Contact.new()
var collector := Marker3D.new()
var intercepted_mg := 0
var _rain_stock: Inlet
var _aerial_live := false
var distributed := false
var growing := false
var medium := "water"
var free_study: bool:
	get: return creating or weather != null
var stock_mg := STOCK_MG
var stock_footprint := Rect2()
var retained_l := 0.
var retained_mg := 0
var outlets: Dictionary[String, Node3D] = {}
var outlet_id := ""
var supply_state := ""
var created_mg := 0
var gathered_mg := 0
var creating := false
var tap_open := true
var fields_enabled := true
var formation_enabled := true
var thermal_enabled := true
var bias := .76
var intake := BED + Vector3(.11, 0., .05)
var _drawn_mg := 0
var _outlet_m_s := Vector3.ZERO


func _init(prepared: Stage = null, prepare_liquid := true) -> void:
	if prepare_liquid: water = Parcels.new()
	stage = prepared if prepared else Stage.new()
	bus = stage.readout_bus
	center = FOCUS


func _ready() -> void:
	add_child(focus)
	add_child(pivot)
	add_child(sink)
	add_child(heater)
	sink.position = center
	heater.position = center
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


## A study is data. Parse the bounded file before ordinary graph admission.
static func read_study(args: PackedStringArray) -> JSON:
	var index := args.find("--flow-study")
	if index<0 or index+1>=args.size() or args.count("--flow-study")!=1: return null
	var path := args[index+1]
	if path.get_extension().to_lower()!="json" or not FileAccess.file_exists(path): return null
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>256*1024: return null
	var data := JSON.new()
	return data if data.parse(file.get_as_text())==OK else null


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
	for rule_name in study_rules: controls["/" + rule_name] = 1.
	program = "study"
	_describe(_study)
	return true


func domain(key: String) -> Dictionary:
	if key.is_empty():
		# A live station may carry several graphs. They share the single
		# authorized lot, including graphs which only steer future supply.
		var bound: Dictionary = LAB.data.handles.get(stock_handle,{})
		for item in live:
			for rule in item.graph.ports.values():
				for pin in rule.inputs.values():
					if pin.get("right")!="act": continue
					if bound and (bound.lot!=pin.lot or bound.medium!=pin.medium): return {"conflict":true}
					bound = pin
		return bound
	var dag: Dictionary = _study if key == "study" else PROGRAMS[key].data
	for rule in dag.ports.values():
		for port in rule.inputs.values():
			if port.get("right") == "act": return port
	# A mechanical selection has no authority to choose a fluid supply.
	# The booth may already own a passive material domain alongside it.
	if dag.nodes.any(func(n): return n.active.any(func(op): return op.has("motion") or op.get("selection")=="mixture")):
		if stock_handle=="weather": return LAB.data.weather.source
		return LAB.data.handles.get(stock_handle,{})
	return {}


func input_lot(key: String) -> String:
	return domain(key).get("lot","")


func can_draw() -> bool:
	return not _intakes.is_empty()


## The lab provisions a bounded wallet only for channels the admitted
## graph can request. Heat, excitation, creation and control grant no rights to one another.
func _rights(graph: Dictionary, rights: Dictionary) -> void:
	for node in graph.get("nodes",[]):
		for op in node.active:
			if op.get("motion",{}).get("channel")=="flame": rights.control=true
			if op.get("selection")!="mixture": continue
			var kind: String = air.reaction.delivery_channel(op)
			match kind:
				"volatile": rights.volatile=true
				"flame": rights.flame="thermal/create"
				"extract": rights.extract="thermal/sink"
				_: rights[kind]="thermal/supply"
			if op.has("holding"): rights.extract="thermal/sink"


func provision_air() -> bool:
	if not air or not air.reaction: return false
	var rights := {}
	_rights(_study,rights)
	for item in live: _rights(item.graph,rights)
	if rights.is_empty(): return true
	var book := flow.ledger
	for wallet in rights.values():
		if wallet is String and not book.account(wallet) and not book.open_account(wallet,"thermal_J",2_000_000_000_000_000):
			return false
	return mana and air.reaction.authorize(ACTOR,mana.account_id,rights)


func equip(graphs: Array) -> bool:
	if not live.is_empty() or not _study.is_empty() or runner.running: return false
	var group := Runner.MotionOperations.RegionScope.new()
	for graph in graphs:
		var item := LiveCast.new()
		if not item.equip(self,"live/%s/%d"%[ACTOR,live.size()],graph,group):
			item.runner.free()
			return false
		live.append(item)
	return true


func release_equipment() -> void:
	for item in live:
		item.stop()
		item.runner.reset()


func _ensure_phase(dag: Dictionary) -> bool:
	if not water: return true
	if not water.phase and (water.quadrature or dag.is_empty() or dag.recipe_version==Admission.ProcessAdmission.SPEC.data.edition or dag.budget.physics.has("heat_w") or "MaterialHandle" in dag.port_types):
		var book := flow.ledger
		for account_key in ["supply","sink","ambient"]:
			if not book.open_account("thermal/"+account_key,"thermal_J",2_000_000_000_000_000): return false
		if not water.enable_phase(Flow.Registry.phase_law(medium),
				"thermal/supply","thermal/sink","thermal/ambient"): return false
	return true


func _describe(dag: Dictionary) -> void:
	_commands = dag.ports
	mechanical_inputs.clear()
	dispersions.clear()
	recipients.clear()
	for node in dag.nodes:
		for op in node.active:
			for rule in _commands:
				if _commands[rule].entry!=node.id: continue
				if op.has("motion"):
					mechanical_inputs[rule] = op.get("mode",op.ability)
					if op.motion.has("channel"): recipients[rule]=op.motion.selection
				if op.ability=="metered_dispersion": dispersions[rule] = op
	# Display actual port bindings, including imported studies whose
	# occurrence names have no meaning to the inspector.
	pivot_rules.clear()
	for edge: Dictionary in dag.edges:
		if edge.kind=="port_binding" and edge.type=="Locus" and edge.from.get("id")==LAB.data.loci.pivot.id:
			pivot_rules[edge.to.rule] = true


func cast(key: String) -> bool:
	if not PROGRAMS.has(key) and not (key == "study" and not _study.is_empty()): return false
	if input_lot(key)!=(water.lot if water else ""):
		last_error = "incompatible_lot"
		return false
	if runner.running:
		runner.request_release()
		runner.advance(1./60.)
	if runner.running: return false
	runner.reset()
	_serial += 1
	var dag: Dictionary = _study if key == "study" else PROGRAMS[key].data
	if not _ensure_phase(dag): return false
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
	inlet_limit_l_s = max_rate*_supply_gain*1000./water.material.density_kg_m3 if water else 0.
	program = key
	_describe(dag)
	for port_name in _commands:
		if key!="study" and not controls.has(port_name): controls[port_name] = 1.
	_thermal.clear()
	_formation.clear()
	_intakes.clear()
	outlet_id = runner.flow_outlet()
	supply_state = ""
	for rule in _commands:
		if "bias_growth" in dag.scope[rule].mechanisms:
			_formation[rule] = true
		if "exchange_heat" in dag.scope[rule].mechanisms:
			for node in dag.nodes:
				if node.id != dag.ports[rule].entry: continue
				for op in node.active:
					if op.ability != "exchange_heat": continue
					# Keep inspection metadata out of the admitted operation.
					for subject: Dictionary in dag.subjects:
						if subject.id!=op.target: continue
						_thermal[rule] = op.duplicate()
						_thermal[rule].subject = subject
						break
		if dag.scope[rule].mechanisms.any(func(k): return Admission.SUPPLIES.has(k)):
			_intakes[rule] = true
	# Preserve the inspector's source family during a relay. The pin can
	# hold either a point source or a distribution, including a moving one.
	if can_draw() or weather:
		growing = dag.budget.physics.has("solid_entry_w")
		distributed = weather != null or dag.nodes.any(func(row):
			return row.active.any(func(op): return op.get("distribution") is Dictionary))
	last_error = ""
	return true


func thermal_knob(supply: bool) -> String:
	for rule: String in _thermal:
		if (_thermal[rule].direction == "supply") == supply:
			return ("/" if program == "study" else "")+rule
	return ""


## Default probe aperture is a bench convenience. Scale a phase-limited
## operation by the material heat of transition and its admitted power.
func thermal_opening(rule: String, supply: bool) -> float:
	var op: Dictionary = _thermal.get(rule.trim_prefix("/"),{})
	if op.has("phase") and water and water.phase:
		var law := water.phase.law
		var specific := law.fusion_j_kg + (0 if supply else law.sensible(law.inlet_k))
		var duration := 3.26 if supply else 1.65
		return clampf(capacity_mg * 1.e-6 * specific / (duration * op.power_w),.01,1.)
	return minf(1.,(.43 if supply else .17)*capacity_l/8.)


func has_command(key: String) -> bool:
	return _commands.has(key)


func control(key: String, value: float) -> void:
	if controls.has(key):
		controls[key] = clampf(value, 0., 1.)


func fill(start_cast := true) -> bool:
	var ledger := flow.ledger
	var active := domain(program)
	if active.has("conflict"):
		last_error = "当前物质域只能接一份来源，同场控制须引用相同介质和批次"
		return false
	medium = active.get("medium","")
	if medium or program or live:
		ledger.create_world("focus", "world", focus)
		ledger.create_world(LAB.data.loci.pivot.id,"world",pivot)
		# A second orientation at the same position. Local +Y of a
		# cylindrical field follows the pointing frame's longitudinal +X.
		if live:
			var axial := Marker3D.new()
			pivot.add_child(axial)
			axial.basis = Basis(Vector3.BACK,Vector3.RIGHT,Vector3.UP)
			ledger.create_world(LAB.data.loci.axial.id,"world",axial)
		ledger.create_world(LAB.data.thermal_sites.sink.id,"world",sink)
		ledger.create_world(LAB.data.thermal_sites.heater.id,"world",heater)
		mana = ledger.open_account("mana", "mana", 1_200_000_000)
	if not medium:
		if stock_handle or (program and program!="study"): return false
		water = null
		if program or live: stage.warmup_pools(true)
		stock_mg = 0
		return not (start_cast and program) or cast(program)
	if not water: water = Parcels.new()
	water.refinement_accuracy = refinement
	if not is_finite(capacity_l) or capacity_l < 1. or capacity_l > REFERENCE_L \
			or not is_finite(flow_l_s) or flow_l_s < 0.:
		return false
	var profile: Parcels.Constitution = Flow.Registry.motion(medium)
	if not profile: return false
	capacity_mg = roundi(capacity_l * profile.density_kg_m3 * 1000.)
	span = pow(capacity_l / REFERENCE_L, 1./3.)
	var book := flow.ledger
	var grant: Dictionary = LAB.data.creation.source
	var batch: String = active.get("lot","")
	creating = batch == (grant.lot if medium == "water" else medium + "/0")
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
	suspended = Inlet.new(flow, ID, capacity_mg, medium)
	suspended.holder.engine_binding = self
	# A graph with an explicit intake retains its upstream source. Only
	# resolve inventory in place when the graph acts on the existing lot.
	var graph: Dictionary = {}
	if program: graph = _study if program=="study" else PROGRAMS[program].data
	var local: bool = stock_footprint.has_area() and (batch==LOT or (creating and retained_l>0.)) \
		and (graph.is_empty() or graph.budget.physics.transport_kg_s==0.)
	if local and creating: stock_mg = 0
	if not local: stock_footprint = Rect2()
	if stock_mg > 0 and not book.issue_lot(well.holder.world_id, LOT, "water", stock_mg):
		return false
	if batch==LOT:
		if outlets.has("spring"): book.create_world(LAB.data.receiver.id,"world",outlets["spring"])
		if local and stock_mg>0:
			if not is_finite(retained_l) or retained_l>capacity_l: return false
			var take := roundi(retained_l*profile.density_kg_m3*1000.) if retained_l>0. else capacity_mg
			retained_mg = mini(stock_mg,take)
			if not book.split_lot(well.holder.world_id,ID,batch,retained_mg): return false
			flow.refresh_profile(well.holder)
	if creating:
		# The host, not the study file, provisions endpoints and a payer.
		issuer = Inlet.new(flow, grant.id, capacity_mg, medium)
		issuer.holder.engine_binding = self
		for key: String in outlets:
			if not book.create_world(key, "world", outlets[key]): return false
		if not issuer.authorize_creation(mana.account_id, batch,
				int(Admission.TARIFF.data.creation_micro_per_mg), outlets.keys()): return false
		# A previously created inventory must have the same provenance as
		# the active grant. Charge it before opening any flow handles. Do
		# not rename reservoir water or give its owner a creation right.
		if local:
			if not is_finite(retained_l) or retained_l>capacity_l: return false
			retained_mg = roundi(retained_l*profile.density_kg_m3*1000.)
			var funded := book.commit_arcane_creation(mana.account_id,"retained/"+batch,
				grant.id,batch,medium,retained_mg,int(Admission.TARIFF.data.creation_micro_per_mg))
			if funded.created_mg!=retained_mg or not book.split_lot(grant.id,ID,batch,retained_mg): return false
			created_mg = retained_mg
	elif falling:
		# A finite part of the existing weather. The dry control sets
		# the rate to zero, without switching the caster to creation.
		var supply: Dictionary = LAB.data.weather.source
		_rain_stock = Inlet.new(flow, "upstream", 500_000_000)
		_rain_stock.holder.engine_binding = self
		if not book.issue_lot("upstream", batch, "water", _rain_stock.capacity_mg): return false
		var sky := Marker3D.new()
		sky.position = rain_origin
		add_child(sky)
		weather = Incident.new(flow, supply.id, _rain_stock.capacity_mg)
		weather.holder.engine_binding = sky
		if not weather.connect_supply(_rain_stock.holder, batch, rain_radius_m): return false
		weather.rate_mm_h = rain_mm_h
		book.create_world(LAB.data.weather.collection.id, "world", collector)
	elif stock_mg == 0:
		last_error = "missing_water_source"
		return false
	if local:
		flow.refresh_profile(suspended.holder)
		if not water.bind_layer(flow,ID,batch,0.,stock_footprint,interface_resolution):
			last_error = "invalid_water_layer"
			return false
	else:
		if not water.begin(flow, ID, batch, 0.): return false
		if interface_resolution and not water.resolve_interfaces(interface_resolution): return false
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
	material_pin = book.open_flow(ID, ACTOR, water, batch, "act")
	if material_pin.is_empty() \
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
	if not _ensure_phase(graph) or not world.register(water): return false
	if not _publish_pool(0.) or (start_cast and program and not cast(program)): return false
	return not local or water.publish(bus)


## An opening inventory on the same provenance as the selected graph.
## The measured volume must fit the existing grant or upstream holder.
func occupy(geometry: Dictionary, temperature_k: float, motion: Vector3, spin: Vector3) -> bool:
	if not water.quadrature or not water.phase or water.issued or not geometry or retained_mg: return false
	var q = water.quadrature
	var proposal: PackedByteArray = q.prepare_stock(water,geometry.frame,geometry.triangles,
		temperature_k,0,motion,spin)
	if proposal.is_empty(): return false
	var mg := proposal.decode_s64(16)
	if mg<1 or mg>capacity_mg: return false
	var book := flow.ledger
	var batch := water.lot
	var source := well.holder.world_id
	if creating:
		source = issuer.holder.world_id
		var funded := book.commit_arcane_creation(mana.account_id,"retained/"+batch,source,batch,
			medium,mg,int(Admission.TARIFF.data.creation_micro_per_mg))
		if funded.created_mg!=mg: return false
		created_mg = mg
	elif batch!=LOT or flow.mobile_mg(well.holder,batch)<mg: return false
	if not book.split_lot(source,ID,batch,mg): return false
	flow.refresh_profile(book.world(source))
	retained_mg = mg
	return q.open_solid(water,proposal) and water.publish(bus)


func hand_over() -> bool:
	if water.custody: return water.resume_motion(ACTOR)
	if not Parcels.Custody.eligible(water): return false
	runner.reset()
	tap_open = false
	holding = false
	return water.delegate_motion(self,ACTOR,material_pin)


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
	lift_ns = Vector2.ZERO
	entrain_ns = Vector2.ZERO
	var opening := mana.available_micro if mana else 0
	for item in live: item.step(flow,stage,ACTOR,mana.account_id,dt)
	if runner.running:
		for key in _commands:
			var knob: String = "/" + key if program == "study" else key
			var strength: float = controls.get(knob, 1.)
			if _intakes.has(key):
				var can_feed: bool = not growing or creating or thermal_enabled
				strength *= _supply_gain if tap_open and can_feed else 0.
			elif dispersions.has(key):
				if not volatile_open: strength = 0.
			elif _formation.has(key):
				if not formation_enabled: strength = 0.
			elif not (thermal_enabled if _thermal.has(key) else fields_enabled):
				strength = 0.
			runner.set_flow_input(key, strength * power, bias)
		runner.advance(dt)
		last_error = runner.failure_reason()
		if not runner.running: power = 0.
	if mana: _paid += opening - mana.available_micro


func _read_receipts() -> void:
	for receipt in flow.receipts.drain():
		if receipt.capability == "metered_gather" and receipt.facts.get("source_id") == well.holder.world_id:
			_drawn_mg += receipt.changes.transferred_mg
			gathered_mg += receipt.changes.transferred_mg
			_outlet_m_s = receipt.changes.velocity
		elif receipt.capability == "metered_create":
			created_mg += receipt.changes.transferred_mg
		elif receipt.capability == "intercept_flux":
			intercepted_mg += receipt.changes.transferred_mg
		elif receipt.capability == "flow_supply":
			supply_state = receipt.facts.state
		elif receipt.capability == "fluid_influence":
			var impulse: float = receipt.changes.impulse_ns
			var liquid: float = receipt.changes.liquid_ns
			_flow_readout[receipt.source] = _flow_readout.get(receipt.source,0.)+impulse
			var split := Vector2(liquid,impulse-liquid)
			if receipt.facts.counter_gravity: lift_ns += split
			if receipt.facts.entrain: entrain_ns += split
	if supply_state == "exhausted" or (_drawn_mg > 0 and (water.mass_mg >= capacity_mg or remaining_mg() <= 0)):
		tap_open = false


func _land() -> bool:
	cover.pool_hits.clear()
	cover.hits.clear()
	var h := maxf(level_m()-BED.y, .01)
	var extent := Vector3(BASIN.x,h,BASIN.y)
	cover.basin = AABB(BED - Vector3(BASIN.x,0.,BASIN.y)*.5, extent) if receive_at_basin else AABB()
	if weather and not cover.settle(flow, weather.holder.world_id, weather.batch, weather.airborne): return false
	if not cover.settle(flow, ID, water.lot, water.dispersed): return false
	water.coalesce()
	return water.current() and (not weather or weather.current())


func _publish_dispersed(dt: float) -> bool:
	var detached := water.quadrature.dispersed_view() if water.quadrature else {}
	var current := not detached.is_empty() or water.dispersed.mass_mg > 0 or (weather != null and weather.airborne.mass_mg > 0)
	if not current and not _aerial_live: return true
	_aerial_live = current
	var groups := []
	if weather and weather.airborne.mass_mg: groups.append(weather.airborne.snapshot())
	if water.dispersed.mass_mg: groups.append(water.dispersed.snapshot())
	if detached: groups.append(detached)
	return bus.publish(&"flow_transfer", {"world_id":ID, "phenomenon_id":ID, "medium":"water",
		"world_generation":water.generation, "revision":water.revision, "bed_y":water.bed_y,
		"dt_s":dt, "transferred_mg":0, "dispersed":groups, "lot":water.lot})


func _receive(dt: float) -> bool:
	var extent := Vector3(BASIN.x, level_m()-BED.y, BASIN.y)
	var bounds := AABB(BED-Vector3(extent.x,0.,extent.z)*.5, extent)
	var hits: Array[Dictionary] = []
	if receive_at_basin: hits = water.collect(well.holder.world_id, bounds)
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
		var suction := {"world_pt": Vector3(intake.x, level_m(), intake.z), "dt_s": dt, "flux_mg_s": rate*1.e6}
		if not bus.publish(&"flow_transfer", {"world_id": well.holder.world_id, "medium": "water",
				"phenomenon_id": well.holder.world_id, "surface_velocity": _outlet_m_s, "suction_sinks": [suction], "transferred_mg": _drawn_mg}):
			return false
	return bus.publish(&"phase_fraction", {"world_id": well.holder.world_id, "phenomenon_id": well.holder.world_id,
		"fraction": 0., "total_mass_mg": remaining_mg(), "ice_mass_mg": 0, "dt_s": dt,
		"footprint": Vector3(BASIN.x, h, BASIN.y), "bed": BED, "waterline_y": level_m(),
		"locus": intake, "liquid_m3": h * BASIN.x * BASIN.y, "solid_m3": 0.,
		"angle_rad": 0., "angular_speed_rad_s": 0.,
		"velocity": Vector3.UP * rate / (water.material.density_kg_m3 * BASIN.x * BASIN.y)})


func step(dt: float, defer_readout := false) -> bool:
	if water and not water.current():
		water.publish(bus)
		return false
	if not is_finite(dt) or dt <= 0. or dt > .1:
		return false
	if weather and not weather.emit(dt, water.material.density_kg_m3): return false
	if not world.advance(dt,_run):
		if not last_error: last_error = "world_step"
		return false
	if weather: weather.advance(water.gravity, dt)
	if water and not water.custody and Flow.Registry.pair(medium).wet_surface:
		if not _land() or not _receive(dt): return false
		if not water.settle(film) or not film.publish(bus): return false
	if air:
		if weather and not weather.airborne.contribute_kg(Vector3.UP): return false
		if water and not water.dispersed.contribute_kg(Vector3.UP): return false
	_read_receipts()
	stage.advance(dt)
	return defer_readout or publish_step(dt)


func publish_step(dt: float) -> bool:
	if not world.publish_air(bus,dt): return false
	return not water or (water.publish(bus) and _publish_pool(dt) and _publish_dispersed(dt))
