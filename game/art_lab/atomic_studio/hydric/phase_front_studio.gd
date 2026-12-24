extends Node3D
## F10 material inspection. The desk can replay control movements. Nothing
## here supplies mass, a surface, an impulse, a temperature or an outcome.
const Bench = preload("parcel_bench.gd")
const StructureRig = preload("structure_rig.gd")
const SurfaceMotion = preload("res://world_law/capabilities/surface_motion.gd")
const Cloud = preload("res://art_kit/A_carriers/droplets/drop_projection.gd")
const AirAtoms = [
	preload("res://art_kit/C_dynamics/droplets/Shower.tscn"),
	preload("res://art_kit/C_dynamics/droplets/Beads.tscn"),
	preload("res://art_kit/C_dynamics/droplets/Streaks.tscn")]
const Instrument = preload("res://art_kit/A_carriers/matter/Interphase.tscn")
const Scoring = preload("res://art_kit/D_events/abrasion/GroundScoring.tscn")
const Grit = preload("res://art_kit/D_events/abrasion/AdheredGrit.tscn")
const Dust = preload("res://art_kit/D_events/abrasion/MineralDust.tscn")
const Chips = preload("res://art_kit/D_events/D06_ice_flakes/IceChips.tscn")
const Powder = preload("res://art_kit/D_events/D06_ice_flakes/IcePowder.tscn")
const Resonance = preload("res://art_kit/D_events/D06_ice_flakes/IceResonance.tscn")
const Climate = preload("weather_inputs.gd")
const Snowfall = preload("res://art_kit/D_events/D06_ice_flakes/LooseSnow.tscn")
const Mantle = preload("res://art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd")
const Stand = preload("solids/plinth.glb")
const Slate = preload("phase_slate.gdshader")
const Desks = preload("phase_desks.json")
const Tracks = preload("input_tracks.json")
const Motions = preload("res://data/magic_v0_5/motion/admitted.json")
const Readout = preload("phase_controls.gd")
const CONTROL_NAMES := {
	"circulate_stock":"收束 · 偏轴内流",
	"twist_inlet":"供给 · 切向力",
	"take_bend":"循迹 · 复弯",
	"take_loop":"循迹 · 闭合",
	"part_inlet":"来料 · 外避",
	"curl_stock":"推流 · 宽域转向",
	"stretch_stock":"收束 · 长轴",
	"spread_stock":"收束 · 薄层",
	"route_stock":"收拢 · 循环",
	"lift_stock":"推举 · 切向力",
	"boost_supply":"供给 · 轴向推动",
	"drive_current":"推流 · 侧旋",
	"raise_span":"固相 · 横带","direct_section":"固相 · 圆口",
	"support_span":"固相 · 厚带","extend_section":"凝生 · 集中",
	"adhere":"沿面 · 创生","gather_skin":"沿面 · 取水",
	"draw_section":"引水 · 圆口","control_section":"液相 · 圆口","stream_path":"引流 · 路径",
	"ambient_phase":"换热 · 原位","contact_heat":"换热 · 跟随",
	"leading_feed":"凝生 · 随面","leading_draw":"取水 · 随面",
	"steer_cooling":"取热 · 定向","drive_width":"推流 · 宽域",
	"drive_stock":"推流 · 转向", "support_stock":"托住 · 减速",
	"draw_front":"取水 · 展宽", "draw_edge":"取水 · 定向",
	"rotate_flow":"宽口 · 转向", "lift_flow":"圆口 · 转向",
	"divide_flow":"宽口 · 避让", "confine_flow":"圆口 · 收束",
	"turn_flow":"收束 · 转向", "part_flow":"固液 · 共同托举",
	"hold_solid":"固相 · 局部换热",
	"shear_flow":"托住 · 内流", "release_flow":"只托固体",
	"deposit_patch":"附着 · 定向", "deposit_brush":"附着 · 展宽",
	"deposit_wet":"覆面 · 回融", "deposit_edge":"附着 · 等量",
	"deposit_span":"附着 · 宽带", "deposit_row":"凝生 · 窄带",
	"deposit_band":"凝生 · 宽带", "deposit_strip":"凝生 · 密集",
	"deposit_field":"凝生 · 纵深",
	"narrow_flow":"熔流 · 细口","flow_metal":"熔流 · 展开","form_metal":"凝铸 · 圆口",
	"anneal":"热端 · 固液","pour":"熔流 · 点源","heat_exchange":"固体 · 冷热端",
	"drive_layer":"推流 · 转向", "chill_inlet":"宽口 · 取热",
	"feed_centre":"凝生 · 集中圆口",
	"feed_slit":"凝生 · 集中狭口",
	"feed_band":"凝生 · 横向",
	"feed_volume":"凝生 · 有界",
	"feed_contact":"沿面 · 定向",
	"wet_rim":"细流 · 沿面取热",
	"feed_film":"液相 · 窄幅",
	"chill_skin":"沿面 · 表层取热",
	"stream_film":"液相 · 缓流",
	"wet_sheet":"薄流 · 沿面取热",
}
const PROJECTIONS := ["参考光","只看固相","只看液相","分相","相内路径","连通体","液相速度","截面受力","弹性位移","相对熔点"]
const PINS := ["施力","出口","冷端","热端","副锚"]
const DT := 1./60.
const RATES := [.125,.25,.5,1.]
@export_range(1,512) var initial_desk := 31
@export var start_paused := false
## Optional initial hold for the interactive viewer. No simulation ticks
## or replay inputs are consumed during window and graphics startup.
@export_range(0.,2.) var prepare_display_s := 0.
var _ready_at := 0
var _display_delay_us := 0
var _first_display_tick := 0
@export var show_controls := true
@export var study: JSON
var body = Instrument.instantiate()
var scoring = Scoring.instantiate()
var grit = Grit.instantiate()
var dust = Dust.instantiate()
var foley = preload("res://art_kit/D_events/abrasion/SurfaceFoley.tscn").instantiate()
var surface_layers := [scoring,grit,dust]
var show_foley := true
var show_surface := [true,true,true]
var chips = Chips.instantiate()
var caps = preload("res://art_kit/C_dynamics/droplets/BoilCaps.tscn").instantiate()
var water_detail := [caps,
	preload("res://art_kit/C_dynamics/droplets/CrestGlints.tscn").instantiate(),
	preload("res://art_kit/C_dynamics/droplets/CrestThreads.tscn").instantiate()]
var powder = Powder.instantiate()
var sound = Resonance.instantiate()
var muted := false
const Pathlines = preload("res://art_kit/A_carriers/air/pathlines.gd")
var lines: Pathlines
var show_traces := false
var show_lens := true
var show_mist := true
var show_fines := true
const Luminous = preload("res://art_kit/A_carriers/thermal/Luminous.tscn")
var luminous
const VectorView = preload("portion_vectors.gd")
var motion_view := false
var release_view := false
var front_view := false
var vectors: VectorView
const Radiance = preload("res://art_kit/D_events/thermal/Radiance.tscn")
var radiance
const Cinders = preload("res://art_kit/D_events/thermal/Cinders.tscn")
var cinders
var show_flame := true
var show_radiance := true
var show_cinders := true
var show_heat := true
var pressure
var breath
const Breath = preload("res://art_kit/D_events/air/AirSound.tscn")
const Pressure = preload("res://art_kit/A_carriers/air/Pressure.tscn")
var suspension = preload("res://art_kit/A_carriers/air/Suspension.tscn").instantiate()
var weather: Climate
const Rime = preload("res://art_kit/A_carriers/ice/rime_contact.gd")
var coating: Rime
var show_snow := true
var show_rain := true
var flakes
var fines
const PowderCloud = preload("res://art_kit/A_carriers/air/Fines.tscn")
var mantle
var show_chips := true
var show_powder := true
var solo := 0
var camera := Camera3D.new()
var environment := Environment.new()
var stand := ShaderMaterial.new()
var desk: Dictionary
var _ramps: Array = []
var hud = Readout.new()
const Grip = preload("motion_grip.gd")
var grip := Grip.new()
var bench: Bench
var _external: JSON
var _drop_atoms: Array[Node] = []
var rig: StructureRig
var _pending_readout := false
var _steps := 0
var mouth := Marker3D.new()
var centre := Vector3.ZERO
var yaw := 0.
var pitch := 0.
var span := 1.
var monitor := 0
var sheet := false
var clay := false
var cut := 0.
var pin := 0
var inclination := 0.
var heading := 0.
var roll := 0.
var angle := 0.
var paused := false
var automatic := true
var step_id := 0
var desk_id := 0
var rate := 3
var error := ""
var _accumulator := 0.
var _startup_error := ""
var _capacity := 0.
var _flow_rate := 0.
var _orbit := false
const Cadence = preload("res://art_kit/stage/motion_cadence.gd")
var rhythm: Cadence
var show_rhythm := true
var _sample_tick := -1
var _pan := false


var _edit := false
var _orient := false
var _focus_shift := Vector3.ZERO
var view_height := 1.
var _prior_shadow_size := 0


func _bind_rhythm(plan, cast_id: StringName, phenomenon: StringName, generation: int) -> void:
	var binding: Dictionary = plan.cadence
	# Optical comparison on a legacy graph. Resolve only explicitly
	# selected occurrences. No new events or changes to the graph.
	var args := OS.get_cmdline_user_args()
	var index := args.find("--observe-coil")
	if not binding and index>=0 and args.size()>index+1 and study:
		var keys := args[index+1].split(",")
		var ports: Dictionary = study.data.ports
		if keys.is_empty() or not ports.has(keys[0]): return
		var post: String = ports[keys[1]].entry if keys.size()==2 and ports.has(keys[1]) else ""
		binding = {"prepare":[ports[keys[0]].entry],"trigger":ports[keys[0]].entry,"release":post}
	if not binding: return
	if not rhythm:
		rhythm = Cadence.new()
		bench.bus.published.connect(rhythm.receive)
		if not luminous and rig: rig.prepare_tracks()
	rhythm.bind(binding,cast_id,phenomenon,generation)


func display_cadence(enabled: bool, redraw := true) -> void:
	show_rhythm = enabled
	if not rhythm: return
	if luminous:
		luminous.shape_folds(rhythm.members.get(luminous.subject,{}) if enabled else {})
		if redraw: luminous.refold()
	else:
		body.paint.set_shader_parameter("cadence",rhythm.ink(body.subject) if enabled else Vector4.ZERO)
		rig.show_cadence(rhythm,enabled,clay or solo!=0 or monitor!=0)

func _exit_tree() -> void:
	if _prior_shadow_size:
		get_viewport().positional_shadow_atlas_size = _prior_shadow_size
		_prior_shadow_size = 0


func _ready() -> void:
	# A standalone inspection uses at most a few nearby point lights.
	# Never change an embedding scene's shadow budget.
	if get_parent()==get_tree().root and get_viewport().positional_shadow_atlas_size>2048:
		_prior_shadow_size = get_viewport().positional_shadow_atlas_size
		get_viewport().positional_shadow_atlas_size = 2048
	_setup()
	var index := clampi(initial_desk-1,0,Desks.data.size()-1)
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		match args[i]:
			"--desk":
				if i+1 < args.size(): index = clampi(int(args[i+1])-1,0,Desks.data.size()-1)
			"--clay": clay = true
			"--pause": start_paused = true
			"--mute": muted = true
			"--clean": show_controls = false
	if args.has("--flow-study"):
		study = Bench.read_study(args)
		if not study: _startup_error = "无法读取构筑文件"
	for flag in ["--flow-litres","--flow-lps"]:
		var at := args.find(flag)
		if at<0: continue
		if args.count(flag)!=1 or at+1>=args.size() or not args[at+1].is_valid_float():
			_startup_error = "输入数值无效  "+flag
			break
		var v := float(args[at+1])
		if not is_finite(v) or v<=0. or (flag=="--flow-litres" and (v<1. or v>Bench.REFERENCE_L)) \
				or (flag=="--flow-lps" and v>500.):
			_startup_error = "超出检视范围  "+flag
			break
		if flag=="--flow-litres": _capacity = v
		else: _flow_rate = v
	_external = study
	hud.studio = self
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(hud)
	hud.visible = show_controls
	open(index,true)
	hud.resized.connect(_camera)


func _first_display() -> void:
	# A manual step or a desk change cancels pending autoplay.
	if _ready_at<0:
		_first_display_tick = Engine.get_physics_frames()
		_ready_at = Time.get_ticks_usec()+_display_delay_us


func _setup() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#242b39")
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var plinth := Stand.instantiate()
	add_child(plinth)
	stand.shader = Slate
	plinth.scale = Vector3.ONE*1.6
	plinth.find_children("*","MeshInstance3D")[0].material_override = stand
	add_child(camera)
	camera.current = true
	camera.near = .009
	camera.fov = 24
	body.subject = Bench.ID
	add_child(body)
	for atom in [chips,powder,sound,foley,suspension]+water_detail+surface_layers:
		atom.subject = Bench.ID
		add_child(atom)
	add_child(mouth)


static func _v(x: Array) -> Vector3:
	return Vector3(x[0],x[1],x[2])


# Imported graphs can be tried on an existing material desk. A local
# inspection volume supplies context only. Keep existing ventilation settings.
func _open_air(reacting: bool) -> void:
	desk = desk.duplicate(true)
	if not desk.has("air"):
		desk.air = {"position":[-4,0,-2.4],"size":[8,3.6,4.8],"pitch":.2,"tracers":0}
	if reacting: desk.air.ventilation = 1.


func _desk_spec(index: int) -> Dictionary:
	return Desks.data[index]


func open(index: int, startup := false) -> void:
	_ready_at = 0
	_pending_readout = false
	rig = null
	weather = null
	coating = null
	mantle = null
	flakes = null
	fines = null
	if solo>2: solo=0
	_steps = 0
	if is_instance_valid(bench):
		bench.bus.published.disconnect(body.read_phase)
		for atom in [chips,powder,sound,suspension]+water_detail: bench.bus.published.disconnect(atom.read_phase)
		for atom in surface_layers+[foley]: bench.bus.published.disconnect(atom.read_surface)
		bench.release_equipment()
		bench.runner.reset()
		remove_child(bench)
		bench.queue_free()
	body.reset_source()
	for atom in [chips,powder,sound,foley,suspension]+water_detail+surface_layers: atom.reset_source()
	stand.set_shader_parameter("populated",false)
	rhythm = null
	body.paint.set_shader_parameter("cadence",Vector4.ZERO)
	desk_id = index
	desk = _desk_spec(index)
	lines = null
	luminous = null
	vectors = null
	radiance = null
	cinders = null
	pressure = null
	breath = null
	dust.air_volume = null
	_drop_atoms.clear()
	grip = Grip.new()
	study = _external
	if not study and desk.has("motion"):
		if not Motions.data.has(desk.motion):
			_stop("缺少准入图")
			return
		study = JSON.new()
		study.data = Motions.data[desk.motion]
	if not study and desk.has("assembly"):
		study = load("res://data/magic_v0_5/flow/admitted/%s.json" % desk.assembly)
		if not study:
			_stop("缺少准入图")
			return
	bench = Bench.new(null,false)
	bench.receive_at_basin = false
	bench.program = desk.get("program","")
	bench.stock_handle = desk.get("stock_handle","")
	bench.capacity_l = _capacity if _capacity>0. else desk.get("litres",0.)
	bench.flow_l_s = _flow_rate if _flow_rate>0. else desk.get("rate",0.)
	if OS.get_cmdline_user_args().has("--flow-empty"): bench.stock_mg = 0
	bench.interface_resolution = int(desk.get("precision",0))
	bench.rain_mm_h = 0. if OS.get_cmdline_user_args().has("--flow-empty") else float(desk.get("precipitation",bench.rain_mm_h))
	if desk.has("rain"):
		bench.rain_origin = _v(desk.rain.center)
		bench.rain_radius_m = desk.rain.radius_m
	bench.refinement = int(desk.get("resolution",2048))
	if not OS.get_cmdline_user_args().has("--flow-empty"):
		bench.retained_l = minf(bench.capacity_l,desk.get("retained_l",0.))
	if desk.has("footprint"):
		var rect: Array = desk.footprint
		var area := Rect2(rect[0],rect[1],rect[2],rect[3])
		var extent := area.size*pow(bench.capacity_l/desk.litres,1./3.)
		bench.stock_footprint = Rect2(area.get_center()-extent*.5,extent)
	bench.outlets["mobile" if desk.has("socket") else "spring"] = mouth
	add_child(bench)
	bench.stage.presentation_bound.connect(_bind_rhythm)
	if desk.has("equipment") and (study or bench.program or not bench.equip(desk.equipment)):
		_stop("无法准入独立操纵")
		return
	bench.center = _v(desk.aim)
	bench.pivot.position = _v(desk.get("pivot",desk.aim))
	bench.pivot.rotation = _v(desk.get("pivot_rotation",[0,0,0]))
	if desk.has("collection"): bench.collector.position = _v(desk.collection)
	bench.focus.rotation = _v(desk.get("rotation",[0,0,0]))
	bench.sink.position = _v(desk.sink)
	bench.heater.position = _v(desk.heater)
	mouth.position = _v(desk.get("outlet",[0,0,0]))
	inclination = desk.get("inclination",0.)
	heading = desk.get("heading",0.)
	roll = desk.get("roll",0.)
	_nozzle()
	bench.bus.published.connect(body.read_phase)
	for atom in [chips,powder,sound,suspension]+water_detail: bench.bus.published.connect(atom.read_phase)
	for atom in surface_layers+[foley]: bench.bus.published.connect(atom.read_surface)
	pin = 0
	step_id = 0
	error = ""
	# Motions of the input anchors only. Comparisons can share a recorded
	# gesture while changing fuel, obstructions or the admitted process.
	var recorded: Variant = desk.get("ramps",[])
	if recorded is String: recorded = Tracks.data.get(recorded)
	if not recorded is Array:
		_stop("缺少输入轨迹")
		return
	_ramps = recorded
	_accumulator = 0.
	automatic = not _external
	paused = start_paused
	_reset_camera()
	if not _startup_error.is_empty():
		_stop(_startup_error)
		return
	if study:
		if not bench.install(study):
			_stop("输入图未通过准入")
			return
		if bench.domain("study").get("medium","") not in ["","water","metal"]:
			_stop("尚未绑定该物质的固液光学")
			return
		for node: Dictionary in study.data.nodes:
			for op: Dictionary in node.active:
				if (op.get("selection")=="mixture" or op.get("motion",{}).get("channel")=="flame") and not desk.get("air",{}).has("ventilation"):
					_open_air(true)
				# A distributed supply is sparse. A force distribution is
				# just a spatial weight on an already resolved body.
				if op.has("front"):
					_stop("旧生长图请在连续流体检视台打开，精细域需要显式供给和定向条款")
					return
				if op.ability=="intercept_flux" or op.get("distribution") is Dictionary:
					bench.interface_resolution = 0
	if not desk.has("air") and OS.get_cmdline_user_args().has("--air"): _open_air(false)
	if bench.domain(bench.program) and (not bench.interface_resolution or desk.has("air")):
		var cloud := Cloud.new(Bench.ID)
		for atom_scene in AirAtoms:
			var atom = atom_scene.instantiate()
			bench.add_child(atom)
			atom.bind(bench.bus,cloud)
			_drop_atoms.append(atom)
		if not bench.interface_resolution: bench.bus.published.connect(body.read_mobile)
	# Resolve world contacts before DAG admission. A passive observation
	# still uses the same world initialisation without starting a cast.
	if not bench.fill(false):
		if bench.last_error=="missing_water_source":
			paused = true
			automatic = false
			error = "此处没有可用的存水"
			return
		_stop("世界绑定失败  " + bench.last_error)
		return
	if desk.has("air") or desk.has("world") or OS.get_cmdline_user_args().has("--world") \
			or (study and study.data.nodes.any(func(n): return n.active.any(func(op): return op.has("motion") or op.get("selection")=="mixture"))):
		rig = StructureRig.new()
		bench.add_child(rig)
		if desk.has("occupied") and not OS.get_cmdline_user_args().has("--flow-empty"):
			var item: Dictionary = desk.occupied
			var sample := rig.specimen(item)
			var shape := StructureRig.Member.shape(sample)
			if sample: sample.free()
			if not bench.occupy(shape,item.temperature_k,StructureRig.point(item.get("velocity",[0,0,0])),
					StructureRig.point(item.get("spin",[0,0,0]))):
				_stop("初始实物、来源或容量不匹配")
				return
		if not rig.bind(bench.world,desk.get("world",{})):
			_stop("无法连接当前物质域的碰撞表示")
			return
		for atom in surface_layers+[foley]: atom.subject = bench.world.pin.key
	if desk.has("air"):
		var setup: Dictionary = desk.air
		var box := AABB(_v(setup.position),_v(setup.size))
		if not bench.world.atmosphere(bench,"ambient",box,setup.pitch,_v(setup.get("wind",[0,0,0])),
				setup.get("ground",true)) or (rig and not rig.expose(bench.air)):
			_stop("空气边界或现场登记失败")
			return
		if setup.has("ventilation"):
			if not bench.world.mixture(setup.ventilation,setup.get("initial_ventilation",setup.ventilation)) or not bench.provision_air():
				_stop("通风或干预权限登记失败")
				return
			luminous = Luminous.instantiate()
			luminous.subject = bench.air.world_id
			bench.add_child(luminous)
			bench.bus.published.connect(luminous.read_gas)
			radiance = Radiance.instantiate()
			radiance.subject = bench.air.world_id
			bench.add_child(radiance)
			bench.bus.published.connect(radiance.read_gas)
			cinders = Cinders.instantiate()
			cinders.subject = bench.air.world_id
			bench.add_child(cinders)
			bench.bus.published.connect(cinders.read_gas)
		breath = Breath.instantiate()
		bench.add_child(breath)
		dust.air_volume = bench.air
		pressure = Pressure.instantiate()
		bench.add_child(pressure)
		if bench.weather: bench.weather.airborne.air_volume = bench.air
		show_traces = setup.get("tracers",2600)>0
		if show_traces: _track()
	grip.configure(study)
	if bench.live or (grip.available and desk.get("wait_for_input",false)):
		automatic = false
	elif bench.program and not bench.cast(bench.program):
		_stop("无法准入构筑  " + bench.last_error)
		return
	if bench.medium!="water": solo=0
	if desk.has("weather"): weather = Climate.new()
	if automatic: _cue(0)
	hud.follow_active()
	_refresh()
	if prepare_display_s>0. and not paused and RenderingServer.get_rendering_device():
		# Start from a displayed initial state. Asset loading on a desk change
		# must not run several physics ticks before frame one. Only opening
		# the window gets an additional delay for pipeline compilation.
		_display_delay_us = roundi(prepare_display_s*1.e6) if startup else 0
		_ready_at = -1
		if not RenderingServer.frame_post_draw.is_connected(_first_display):
			RenderingServer.frame_post_draw.connect(_first_display,CONNECT_ONE_SHOT)
		paused = true
		if rig: rig.running(false)


## Repeat the recorded inputs with independent mechanical, thermal and formation gates.
## Selecting a desk by number always restores its original inputs.
func replay() -> void:
	var mechanical := bench.fields_enabled
	var thermal := bench.thermal_enabled
	var formation := bench.formation_enabled
	var local_wind := weather.local_enabled if weather else true
	open(desk_id)
	bench.fields_enabled = mechanical
	bench.thermal_enabled = thermal
	bench.formation_enabled = formation
	if weather: weather.local_enabled = local_wind


func _stop(message: String) -> void:
	paused = true
	automatic = false
	error = message
	push_error(message)


func _nozzle() -> void:
	mouth.basis = Basis(Vector3.BACK,Vector3.LEFT,Vector3.DOWN).rotated(Vector3.UP,roll).rotated(Vector3.BACK,inclination).rotated(Vector3.UP,heading)


func _reset_camera() -> void:
	var cam: Array = desk.camera
	camera.fov = desk.get("fov",24.)
	centre = _v(cam)
	span = cam[3]
	yaw = cam[4]
	pitch = cam[5]
	cut = 0.
	_camera()


func _camera() -> void:
	if not bench or not body: return
	var back := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var framing: Vector3 = hud.framing()
	view_height = span*framing.z
	var distance := view_height/(2.*tan(deg_to_rad(camera.fov)*.5))
	var right := Vector3(cos(yaw),0.,-sin(yaw))
	_focus_shift = (right*framing.x+back.cross(right)*framing.y)*view_height
	camera.position = centre+_focus_shift+back*distance
	camera.look_at(centre+_focus_shift)
	body.paint.set_shader_parameter("section_center",centre)
	body.paint.set_shader_parameter("section_offset",cut)
	stand.set_shader_parameter("scale_m",span)
	body.sync_view()


func _track() -> void:
	if lines or not bench.air: return
	lines = Pathlines.new()
	bench.add_child(lines)
	var count := int(desk.air.get("tracers",0))
	lines.bind(bench.air.bounds,count if count>0 else 2600)


func _refresh() -> void:
	var projection: bool = (release_view or front_view) and luminous!=null and solo==0 and monitor==0
	var raw := motion_view and is_instance_valid(luminous) and solo==0 and monitor==0
	# Isolate the emitted distribution, including behind obstacles.
	# This is a measurement, not an additional light or an X-ray spell.
	camera.cull_mask = 1<<17 if projection else (1<<20)-1
	environment.background_color = Color.BLACK if projection else Color("#242b39")
	var gallery: bool = desk.get("world",{}).get("loggia",false)
	environment.glow_intensity = .32 if gallery else .22
	environment.glow_strength = .735 if gallery else .56
	environment.glow_hdr_threshold = 1.38 if gallery else 2.75
	if gallery and not projection:
		environment.background_color = Color("#1b202a")
	stand.set_shader_parameter("gallery",gallery)
	stand.set_shader_parameter("stone_tone",Color.from_string(desk.get("stone",""),Color.BLACK))
	if raw and not vectors:
		vectors = VectorView.new()
		bench.add_child(vectors)
	if vectors:
		vectors.visible = raw
		if raw: vectors.read_stock(bench.air)
	if radiance:
		radiance.visible = show_radiance and not clay and not raw and solo==0 and monitor==0
	if cinders:
		cinders.set_clay(clay)
		cinders.visible = show_cinders and not raw and solo==0 and monitor==0
	if luminous:
		for mesh: MeshInstance3D in luminous.find_children("*","MeshInstance3D",true,false):
			mesh.layers = 1<<17 if projection else 1
		luminous.paint.set_shader_parameter("show_source",projection and release_view)
		luminous.paint.set_shader_parameter("show_emission",show_flame or projection)
		luminous.paint.set_shader_parameter("show_aerosol",show_fines and not projection)
		luminous.paint.set_shader_parameter("show_vapour",show_mist and not projection)
		luminous.paint.set_shader_parameter("show_lens",show_lens and not projection)
		luminous.set_clay(clay or projection)
		luminous.visible = not raw and solo==0 and monitor==0
	if pressure:
		pressure.set_clay(clay)
		pressure.visible = show_lens and not raw and pressure.active and solo==0 and monitor==0
	if lines:
		lines.visible = show_traces and not raw and solo==0 and monitor==0
		lines.paint.set_shader_parameter("pure_clay",clay)
	for atom in _drop_atoms:
		atom.set_clay(clay)
		atom.visible = show_rain and solo==0 and monitor==0
	if rig:
		rig.white(clay)
		rig.thermal_colour(show_heat)
		rig.visible = solo==0 or solo==4
	sound.listen(muted or clay or monitor!=0 or solo!=0,paused)
	if breath: breath.listen(muted or not show_foley or clay or monitor!=0 or solo!=0,paused)
	foley.listen(muted or not show_foley or clay or monitor!=0 or solo!=0,paused)
	environment.glow_enabled = not clay and not raw and not projection and monitor<3
	suspension.set_clay(clay)
	suspension.visible = show_mist and suspension.occupied and solo==0 and monitor==0
	body.set_clay(clay)
	for atom in water_detail: atom.visible = show_fines and solo==0 and (not clay or atom==caps) and monitor==0 and not raw
	caps.paint.set_shader_parameter("pure_clay",clay)
	body.paint.set_shader_parameter("vent_marks",show_fines)
	chips.visible = (solo==1 or (solo==0 and show_chips and not clay and monitor==0))
	powder.visible = (solo==2 or (solo==0 and show_powder and not clay and monitor==0))
	for i in surface_layers.size():
		surface_layers[i].visible = solo==5+i or (solo==0 and show_surface[i] and not clay and monitor==0)
	for atom in [chips,powder]+surface_layers:
		atom.paint.set_shader_parameter("pure_clay",clay)
	grit.paint.set_shader_parameter("key",Basis(Vector3.UP,angle)*Vector3(-.55,.78,.31))
	chips.paint.set_shader_parameter("key",Basis(Vector3.UP,angle)*Vector3(-.55,.78,.31))
	if not rig and monitor in [5,7,8,9]: monitor=0
	body.set_projection(monitor)
	body.set_section(sheet)
	stand.set_shader_parameter("pure_clay",clay or monitor>=3)
	stand.set_shader_parameter("inspect",monitor)
	var basis_light := Basis(Vector3.UP,angle)
	suspension.paint.set_shader_parameter("key",basis_light*Vector3(-.55,.78,.31))
	if lines: lines.paint.set_shader_parameter("key",basis_light*Vector3(-.55,.78,.31))
	for atom in water_detail: atom.paint.set_shader_parameter("light_direction",basis_light*Vector3(-.55,.78,.31))
	body.paint.set_shader_parameter("light_direction",basis_light*Vector3(-.55,.78,.31))
	body.paint.set_shader_parameter("rim_direction",basis_light*Vector3(.55,.43,-.71))
	stand.set_shader_parameter("light_direction",basis_light*Vector3(-.55,.78,.31))
	if flakes:
		for atom in [flakes,fines]:
			atom.visible = solo==3 or (solo==0 and show_snow and monitor==0)
			atom.set_clay(clay)
			atom.surface.set_shader_parameter("key",basis_light*Vector3(-.55,.78,.31))
		fines.visible = show_fines and fines.visible
		mantle.visible = solo==4 or (solo==0 and show_snow and monitor==0)
		mantle.mat.set_shader_parameter("debug_view_mode",1 if clay else 0)
		mantle.mat.set_shader_parameter("stone_tone",stand.get_shader_parameter("stone_tone"))
	stand.set_shader_parameter("key_shadow",.77 if rig else 0.)
	body.paint.set_shader_parameter("key_shadow",.63 if rig else 0.)
	if rig: rig.turn_light(basis_light)
	_camera()
	_sync_floor()


func _sync_weather() -> bool:
	if not weather: return true
	if not flakes:
		if not weather.open(bench,desk.weather): return false
		if desk.weather.has("cold_j"):
			if not rig or rig.supports.is_empty() or not weather.expose(bench,rig.supports[0]): return false
			coating = Rime.new()
			coating.bind(rig.supports[0].get_parent(),weather.face.frame,weather.face.half)
		flakes = Snowfall.instantiate()
		fines = PowderCloud.instantiate()
		var atlas := Cloud.new(weather.drift.air)
		for atom in [flakes,fines]:
			atom.subject = weather.drift.air
			bench.add_child(atom)
			atom.bind(bench.bus,atlas)
		mantle = Mantle.new()
		mantle.subject = weather.drift.bed
		bench.add_child(mantle)
		bench.bus.published.connect(mantle.read_bed)
		_refresh()
	return weather.step(bench,DT)


func _sync_floor() -> void:
	body.visible = solo==0 and body.populated
	stand.set_shader_parameter("populated",body.visible)
	if luminous:
		luminous.paint.set_shader_parameter("matter_visible",body.visible)
	if coating: coating.read_surface(weather.face,clay)
	if mantle:
		mantle.mat.set_shader_parameter("populated",body.visible)
		mantle.mat.set_shader_parameter("scale_m",span)
		mantle.mat.set_shader_parameter("light_direction",stand.get_shader_parameter("light_direction"))
	if not body.visible: return
	stand.set_shader_parameter("conductor",body.paint.get_shader_parameter("conductor"))
	for prop in [&"occupancy",&"lower",&"extent",&"pitch"]:
		stand.set_shader_parameter(prop,body.paint.get_shader_parameter(prop))
		caps.paint.set_shader_parameter(prop,body.paint.get_shader_parameter(prop))
		if mantle: mantle.mat.set_shader_parameter(prop,body.paint.get_shader_parameter(prop))
	if luminous:
		luminous.paint.set_shader_parameter("matter_field",body.paint.get_shader_parameter("occupancy"))
		for prop in ["lower","extent","pitch"]:
			luminous.paint.set_shader_parameter("matter_"+prop,body.paint.get_shader_parameter(prop))
	var windows: Array = body.receiver_windows()
	for target_mat in [stand,mantle.mat if mantle else null,luminous.paint if luminous else null]:
		if not target_mat: continue
		target_mat.set_shader_parameter("extra_windows",windows.size())
		for i in windows.size():
			var suffix := "_b" if i==0 else "_c"
			target_mat.set_shader_parameter("field"+suffix,windows[i].paint.get_shader_parameter("occupancy"))
			target_mat.set_shader_parameter("lower"+suffix,windows[i].lower)
			target_mat.set_shader_parameter("extent"+suffix,windows[i].extent)


func _cue(tick: int) -> void:
	_ramp(tick)
	# Recorded input may release a button. Never select a successor,
	# write an envelope or switch programs for a composed process.
	if study:
		if tick==desk.get("cancel_tick",-1): bench.runner.cancel()
		elif tick==desk.get("release_tick",-1): bench.runner.request_release()
		for cue: Array in desk.get("controls",[]):
			if int(cue[0])==tick: bench.control("/"+cue[1],cue[2])
		return
	for cue: Array in desk.get("cues",[]):
		if int(cue[0])!=tick: continue
		if cue[1]!="" and not relay(cue[1],false): return
		for key: String in cue[2]:
			if key=="tap": bench.tap_open = cue[2][key] > .5
			elif weather and key in ["gust","thaw","fall"]: weather.set(key,cue[2][key])
			else: bench.control(key,cue[2][key])


func _ramp(tick: int) -> void:
	for move: Array in _ramps:
		if tick<move[1] or tick>=ceilf(move[2])+1.: continue
		# Coincident input samples are an instantaneous change of the
		# anchor. A zero-duration ramp must not send NaN into selection.
		var u := 1. if move[2]==move[1] else clampf((tick-move[1])/(move[2]-move[1]),0.,1.)
		if move.size()<6 or move[5]!="linear": u = smoothstep(0.,1.,u)
		match move[0]:
			"aim": bench.center = _v(move[3]).lerp(_v(move[4]),u)
			"pivot": bench.pivot.position = _v(move[3]).lerp(_v(move[4]),u)
			"pivot_rotation": bench.pivot.rotation = _v(move[3]).lerp(_v(move[4]),u)
			"rotation": bench.focus.rotation = _v(move[3]).lerp(_v(move[4]),u)
			"outlet": mouth.position = _v(move[3]).lerp(_v(move[4]),u)
			"inclination":
				inclination = lerpf(move[3],move[4],u)
				_nozzle()
			"yaw":
				heading = lerpf(move[3],move[4],u)
				_nozzle()
			"roll":
				roll = lerpf(move[3],move[4],u)
				_nozzle()
			"heater": bench.heater.position = _v(move[3]).lerp(_v(move[4]),u)
			"sink": bench.sink.position = _v(move[3]).lerp(_v(move[4]),u)
			"gust","thaw","fall","cooling","chill","reheat":
				if weather: weather.set(move[0],lerpf(move[3],move[4],u))
			_:
				if not study: bench.control(move[0],lerpf(move[3],move[4],u))


func relay(key: String, manual := true) -> bool:
	if not error.is_empty(): return false
	if not bench.water or not Bench.PROGRAMS.has(key) or bench.input_lot(key)!=bench.water.lot: return false
	if manual: take_control()
	if not bench.cast(key):
		_stop("接力未通过  " + bench.last_error)
		return false
	bench.power = 1.
	bench.controls.cold = 0.
	bench.controls.heat = 0.
	if manual:
		bench.tap_open = bench.can_draw()
	hud.follow_active()
	return true


func advance() -> bool:
	if not error.is_empty(): return false
	if automatic and step_id>0: _cue(step_id)
	if not error.is_empty(): return false
	grip.tick(bench)
	if rig: rig.step(step_id,DT,automatic,bench.focus.global_position)
	if not bench.step(DT,rig!=null):
		_stop("未提交物质步  " + bench.last_error)
		return false
	if not _sync_weather():
		_stop("无法提交环境存量")
		return false
	if rig:
		rig.present(DT,bench.focus.global_position,bench.holding)
		_sample_tick = Engine.get_physics_frames()
		_pending_readout = true
	else:
		_sync_floor()
	step_id += 1
	if automatic and step_id>=desk.end:
		automatic = false
		if desk.get("pause_at_end",true): paused = true
	return true


## A material step is synchronous, a Jolt step ends after _physics_process.
## Drain once after both, including the last step before a pause. Catch-up
## ticks must still emit their own contact and fracture observations.
func _publish_completed() -> bool:
	if not _pending_readout: return true
	_pending_readout = false
	if rhythm:
		rhythm.sample(DT,_sample_tick)
		if luminous: display_cadence(show_rhythm,false)
	if not bench.publish_step(DT) or not rig.show_stock():
		_stop("已完成的物质步无法显示")
		return false
	if rhythm and not luminous:
		rig.track_motion(rhythm,bench.water)
		display_cadence(show_rhythm,false)
	suspension.visible = show_mist and suspension.occupied and solo==0 and monitor==0
	if breath: breath.observe(bench.air.observed,DT)
	if pressure:
		if not pressure.observe(bench.air):
			_stop("波前观测失败")
			return false
		pressure.visible = show_lens and not (vectors and vectors.visible) and pressure.active and solo==0 and monitor==0
	if lines and not lines.observe(bench.air,DT):
		_stop("示踪观测失败")
		return false
	if vectors and vectors.visible: vectors.read_stock(bench.air)
	if not SurfaceMotion.publish(bench.bus,bench.world,DT,rig.rigid):
		_stop("接触读数不可用")
		return false
	_sync_floor()
	return true


func take_control() -> void:
	automatic = false


func target() -> Node3D:
	return [bench.focus,mouth,bench.sink,bench.heater,bench.pivot][pin]


## Advance Jolt and the material kernel on the very same complete
## physics ticks. Never scale the effective load by an inspection speed.
func _physics_process(delta: float) -> void:
	if not rig or not _publish_completed(): return
	if not paused: _accumulator += delta*RATES[rate]
	var due := _steps>0 or (not paused and _accumulator+1.e-9>=DT)
	rig.running(due)
	if not due: return
	if _steps>0: _steps -= 1
	else: _accumulator -= DT
	if not advance(): _steps = 0


func _process(delta: float) -> void:
	# Let the engine drain the physics callbacks due to scene setup
	# before starting a replay. No world time has elapsed at this point.
	if _ready_at>0 and Engine.get_physics_frames()>_first_display_tick and Time.get_ticks_usec()>=_ready_at:
		_ready_at = 0
		paused = false
		return
	if _pending_readout and not ProjectSettings.get_setting("physics/3d/run_on_separate_thread",false):
		_publish_completed()
	# Slow inspection changes how many complete world steps are observed,
	# never the size of an integration step or the strength of a clause.
	if not rig and not paused:
		# Bound catch-up work per display frame, retaining the remainder.
		_accumulator += delta*RATES[rate]
		for tick in 3:
			if paused or _accumulator+1.e-9<DT: break
			_accumulator -= DT
			if not advance(): break
	sound.listen(muted or clay or monitor!=0 or solo!=0,paused)
	if breath: breath.listen(muted or not show_foley or clay or monitor!=0 or solo!=0,paused)
	foley.listen(muted or not show_foley or clay or monitor!=0 or solo!=0,paused)
	if hud.visible: hud.queue_redraw()


func _move_pin(delta: Vector3) -> void:
	take_control()
	target().position += delta


func _solid_at(at: Vector2) -> PackedVector3Array:
	if not error.is_empty(): return PackedVector3Array()
	var origin := camera.project_ray_origin(at)
	var segment := camera.project_ray_normal(at)*camera.far
	var best := PackedVector3Array()
	for stock in bench.world.members:
		if not stock.quadrature: continue
		var hit: PackedVector3Array = stock.quadrature.solid_hit(stock,origin,segment)
		if hit.size()==2 and (best.is_empty() or origin.distance_squared_to(hit[0])<origin.distance_squared_to(best[0])):
			best = hit
	return best


## Place the same input marker used by hand and by the recorded gestures.
## No new recipe is selected and the next step still has to find a host.
func pick_surface(at: Vector2, use_selected := false) -> bool:
	var hit := _solid_at(at)
	if hit.size()!=2: return false
	take_control()
	if not use_selected: pin = 1
	var up := camera.global_basis.y
	if absf(up.dot(hit[1]))>.98: up = camera.global_basis.x
	target().global_transform = Transform3D(Basis.looking_at(hit[1],up),hit[0])
	return true


func _motion_at(at: Vector2) -> PackedVector3Array:
	# Volumetric manipulation starts on the current depth plane. A
	# blank pixel is valid, but it grants no control outside the volume.
	# The new locus still goes through ordinary selection and billing.
	if grip.air_only and bench.air:
		var depth := -camera.to_local(bench.focus.global_position).z
		if depth<=camera.near: return []
		var point := camera.project_position(at,depth)
		if not bench.air.bounds.has_point(point): return []
		return PackedVector3Array([point,-camera.project_ray_normal(at)])
	var closest := _solid_at(at)
	var origin := camera.project_ray_origin(at)
	var end := origin+camera.project_ray_normal(at)*camera.far
	var ray := PhysicsRayQueryParameters3D.create(origin,end)
	var contact := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	if contact and rig and contact.collider in rig.rigid and (closest.is_empty() \
			or origin.distance_squared_to(contact.position)<origin.distance_squared_to(closest[0])):
		return PackedVector3Array([contact.position,contact.normal])
	return closest


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT and grip.held: grip.release(bench)
		_orbit = false
		_edit = false
		_pan = false
		_orient = false
	if hud.visible and hud.interact(event): return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.alt_pressed and automatic and rig:
					var hit := _solid_at(event.position)
					if hit.size()==2: rig.aim_drop(step_id,hit[0])
				elif event.shift_pressed: pick_surface(event.position,event.ctrl_pressed or event.meta_pressed)
				elif grip.available and (event.ctrl_pressed or event.meta_pressed):
					var contact := _motion_at(event.position)
					if contact.size()==2:
						take_control()
						pin = 0
						grip.begin(bench,contact[0])
				else: _orbit = true
			MOUSE_BUTTON_MIDDLE: _pan = true
			MOUSE_BUTTON_RIGHT:
				_edit = not event.shift_pressed
				_orient = event.shift_pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var dir := 1. if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
				if grip.held: grip.move(bench,camera.basis.z*dir*span*.036)
				elif event.ctrl_pressed: _move_pin(camera.basis.z*dir*span*.036)
				elif event.shift_pressed: cut += span*.018*dir
				else: span = clampf(span*pow(.92,dir),.08,16.)
				_camera()
	elif event is InputEventMouseMotion:
		var diff: Vector2 = event.relative
		var planar := (diff.y*camera.basis.y-diff.x*camera.basis.x)*view_height/get_viewport().get_visible_rect().size.y
		if grip.held: grip.move(bench,-planar)
		elif _orbit:
			yaw -= diff.x*.006
			pitch = clampf(pitch+diff.y*.006,-1.45,1.48)
			_camera()
		elif _pan:
			centre += planar
			_camera()
		elif _edit: _move_pin(-planar)
		elif _orient:
			take_control()
			target().global_rotate(camera.basis.y,diff.x*.006)
			target().global_rotate(camera.basis.x,diff.y*.006)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key>=KEY_1 and key<=KEY_9:
			open(key-KEY_1)
			return
		match key:
			KEY_0: open(9)
			KEY_BRACKETLEFT: open(posmod(desk_id-1,Desks.data.size()))
			KEY_BRACKETRIGHT: open((desk_id+1)%Desks.data.size())
			KEY_F: hud.next_page()
			KEY_PAGEUP: hud.turn_desks(-1)
			KEY_PAGEDOWN: hud.turn_desks(1)
			KEY_H:
				hud.visible = not hud.visible
				_camera()
			KEY_R: replay()
			KEY_SPACE:
				_ready_at = 0
				paused = not paused
			KEY_PERIOD:
				_ready_at = 0
				paused = true
				if rig: _steps += 10 if event.shift_pressed else 1
				else:
					for i in (10 if event.shift_pressed else 1):
						if not advance(): break
			KEY_U:
				if rig: rig.toggle_support(0 if event.shift_pressed else -1)
			KEY_O:
				if rig and bench.world.primary:
					var enabled: bool = not bench.world.primary.solids.allow_custody
					for owner in bench.world.members: owner.solids.allow_custody = enabled
			KEY_E:
				if rig:
					var at := bench.focus.global_position+Vector3.UP*.54
					if event.shift_pressed: rig.visit(at,74.,1.8)
					else: rig.drop(at,76.,.108)
			KEY_ENTER:
				take_control()
				grip.release(bench)
			KEY_MINUS,KEY_EQUAL,KEY_PLUS:
				if grip.available: grip.weaken(bench,-.1 if key==KEY_MINUS else .1)
			KEY_DELETE:
				take_control()
				grip.release(bench)
				bench.runner.cancel("interrupted")
			KEY_F9: display_cadence(not show_rhythm)
			KEY_B: take_control()
			KEY_T: rate = (rate+1)%RATES.size()
			KEY_V:
				if event.shift_pressed and not bench.dispersions.is_empty():
					bench.volatile_open = not bench.volatile_open
					return
				if not bench.can_draw(): return
				take_control()
				bench.tap_open = not bench.tap_open
			KEY_G: bench.fields_enabled = not bench.fields_enabled
			KEY_J: bench.formation_enabled = not bench.formation_enabled
			KEY_K: bench.thermal_enabled = not bench.thermal_enabled
			KEY_P: pin = (pin+1)%PINS.size()
			KEY_C: clay = not clay
			KEY_M: muted = not muted
			KEY_Q: show_chips = not show_chips
			KEY_COMMA: show_powder = not show_powder
			KEY_N:
				if event.shift_pressed: show_rain = not show_rain
				else: show_snow = not show_snow
			KEY_BACKSLASH:
				if weather: weather.local_enabled = not weather.local_enabled
			KEY_F4:
				if event.shift_pressed and rig: show_heat = not show_heat
				else: show_foley = not show_foley
			KEY_F5:
				if event.shift_pressed and luminous:
					motion_view = not motion_view
					release_view = false
					front_view = false
				elif bench.air:
					show_traces = not show_traces
					if show_traces: _track()
			KEY_F6:
				if event.shift_pressed and luminous:
					release_view = not release_view
					front_view = false
					motion_view = false
				else: show_lens = not show_lens
			KEY_F7:
				if event.shift_pressed and luminous:
					front_view = not front_view
					motion_view = false
					release_view = false
				else: show_mist = not show_mist
			KEY_F8: show_fines = not show_fines
			KEY_F1,KEY_F2,KEY_F3:
				var channel: int = key-KEY_F1
				if event.shift_pressed and luminous:
					match channel:
						0: show_flame = not show_flame
						1: show_radiance = not show_radiance
						2: show_cinders = not show_cinders
				else: show_surface[channel] = not show_surface[channel]
			KEY_Z:
				var stages := [0]
				if bench.medium=="water": stages.append_array([1,2])
				if weather: stages.append_array([3,4])
				if rig: stages.append_array([5,6,7])
				solo = stages[posmod(stages.find(solo)+(-1 if event.shift_pressed else 1),stages.size())]
			KEY_I:
				if rig: monitor = 0 if monitor==5 else 5
			KEY_TAB:
				var step := -1 if event.shift_pressed else 1
				monitor = posmod(monitor+step,PROJECTIONS.size())
				while not rig and monitor in [5,7,8,9]:
					monitor = posmod(monitor+step,PROJECTIONS.size())
			KEY_X: sheet = not sheet
			KEY_L: angle += PI/3.
			KEY_Y: pitch = deg_to_rad(52.5)
			KEY_HOME: _reset_camera()
			KEY_F10: get_tree().change_scene_to_file("res://art_lab/atomic_studio/IceAtomStudio.tscn")
		_refresh()
