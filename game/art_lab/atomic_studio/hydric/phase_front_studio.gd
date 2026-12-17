extends Node3D
## F10 material inspection. The desk can replay control movements. Nothing
## here supplies mass, a surface, an impulse, a temperature or an outcome.
const Bench = preload("parcel_bench.gd")
const StructureRig = preload("structure_rig.gd")
const Cloud = preload("res://art_kit/A_carriers/droplets/drop_projection.gd")
const AirAtoms = [
	preload("res://art_kit/C_dynamics/droplets/Shower.tscn"),
	preload("res://art_kit/C_dynamics/droplets/Beads.tscn"),
	preload("res://art_kit/C_dynamics/droplets/Streaks.tscn")]
const Instrument = preload("res://art_kit/A_carriers/matter/Interphase.tscn")
const Chips = preload("res://art_kit/D_events/D06_ice_flakes/IceChips.tscn")
const Powder = preload("res://art_kit/D_events/D06_ice_flakes/IcePowder.tscn")
const Resonance = preload("res://art_kit/D_events/D06_ice_flakes/IceResonance.tscn")
const Climate = preload("weather_inputs.gd")
const Snowfall = preload("res://art_kit/D_events/D06_ice_flakes/LooseSnow.tscn")
const Mantle = preload("res://art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd")
const Stand = preload("solids/plinth.glb")
const Slate = preload("phase_slate.gdshader")
const Desks = preload("phase_desks.json")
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
	"turn_flow":"收束 · 转向", "part_flow":"全体 · 减速",
	"shear_flow":"托住 · 内流", "release_flow":"只托固体",
	"deposit_patch":"附着 · 定向", "deposit_brush":"附着 · 展宽",
	"deposit_wet":"覆面 · 回融", "deposit_edge":"附着 · 等量",
	"deposit_span":"附着 · 宽带", "deposit_row":"凝生 · 窄带",
	"deposit_band":"凝生 · 宽带", "deposit_strip":"凝生 · 密集",
	"deposit_field":"凝生 · 纵深",
	"narrow_flow":"熔流 · 细口","flow_metal":"熔流 · 展开","form_metal":"凝铸 · 圆口",
	"anneal":"热端 · 固液","pour":"熔流 · 点源",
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
const PROJECTIONS := ["参考光","只看固相","只看液相","分相","相内路径","连通体","液相速度"]
const PINS := ["施力","出口","冷端","热端","副锚"]
const DT := 1./60.
const RATES := [.125,.25,.5,1.]
@export_range(1,256) var initial_desk := 31
@export var start_paused := false
@export var show_controls := true
@export var study: JSON
var body = Instrument.instantiate()
var chips = Chips.instantiate()
var powder = Powder.instantiate()
var sound = Resonance.instantiate()
var muted := false
var weather: Climate
var show_snow := true
var flakes
var mantle
var show_chips := true
var show_powder := true
var solo := 0
var camera := Camera3D.new()
var environment := Environment.new()
var stand := ShaderMaterial.new()
var desk: Dictionary
var hud = Readout.new()
var bench: Bench
var _external: JSON
var _drop_atoms: Array[Node] = []
var rig: StructureRig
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
var _pan := false
var _edit := false
var _orient := false
var _focus_shift := Vector3.ZERO


func _ready() -> void:
	_setup()
	var index := clampi(initial_desk-1,0,Desks.data.size()-1)
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		match args[i]:
			"--desk":
				if i+1 < args.size(): index = clampi(int(args[i+1])-1,0,Desks.data.size()-1)
			"--clay": clay = true
			"--pause": start_paused = true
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
	open(index)


func _setup() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#242b39")
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.glow_intensity = .22
	environment.glow_strength = .56
	environment.glow_hdr_threshold = 2.75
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
	for atom in [chips,powder,sound]:
		atom.subject = Bench.ID
		add_child(atom)
	add_child(mouth)


static func _v(x: Array) -> Vector3:
	return Vector3(x[0],x[1],x[2])


func open(index: int) -> void:
	rig = null
	weather = null
	mantle = null
	flakes = null
	if solo>2: solo=0
	_steps = 0
	if is_instance_valid(bench):
		bench.bus.published.disconnect(body.read_phase)
		for atom in [chips,powder,sound]: bench.bus.published.disconnect(atom.read_phase)
		bench.runner.reset()
		remove_child(bench)
		bench.queue_free()
	body.reset_source()
	for atom in [chips,powder,sound]: atom.reset_source()
	stand.set_shader_parameter("populated",false)
	desk_id = index
	desk = Desks.data[index]
	_drop_atoms.clear()
	study = _external
	if not study and desk.has("assembly"):
		study = load("res://data/magic_v0_5/flow/admitted/%s.json" % desk.assembly)
		if not study:
			_stop("缺少准入图")
			return
	bench = Bench.new()
	bench.receive_at_basin = false
	bench.program = desk.get("program","")
	bench.stock_handle = desk.get("stock_handle","")
	bench.capacity_l = _capacity if _capacity>0. else desk.litres
	bench.flow_l_s = _flow_rate if _flow_rate>0. else desk.rate
	if OS.get_cmdline_user_args().has("--flow-empty"): bench.stock_mg = 0
	bench.interface_resolution = int(desk.precision)
	bench.rain_mm_h = 0. if OS.get_cmdline_user_args().has("--flow-empty") else float(desk.get("precipitation",bench.rain_mm_h))
	bench.water.refinement_accuracy = int(desk.get("resolution",2048))
	if not OS.get_cmdline_user_args().has("--flow-empty"):
		bench.retained_l = minf(bench.capacity_l,desk.get("retained_l",0.))
	if desk.has("footprint"):
		var rect: Array = desk.footprint
		var area := Rect2(rect[0],rect[1],rect[2],rect[3])
		var extent := area.size*pow(bench.capacity_l/desk.litres,1./3.)
		bench.stock_footprint = Rect2(area.get_center()-extent*.5,extent)
	bench.outlets["spring"] = mouth
	add_child(bench)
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
	for atom in [chips,powder,sound]: bench.bus.published.connect(atom.read_phase)
	pin = 0
	step_id = 0
	error = ""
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
		if bench.domain("study").get("medium") not in ["water","metal"]:
			_stop("尚未绑定该物质的固液光学")
			return
		for node: Dictionary in study.data.nodes:
			for op: Dictionary in node.active:
				# A distributed supply is sparse. A force distribution is
				# just a spatial weight on an already resolved body.
				if op.has("front"):
					_stop("旧生长图请在连续流体检视台打开，精细域需要显式供给和定向条款")
					return
				if op.ability=="intercept_flux" or op.get("distribution") is Dictionary:
					bench.interface_resolution = 0
				if op.ability=="exchange_heat" and op.direction=="supply" and op.get("phase")=="liquid":
					_stop("当前检视仅支持连续液体、局部凝生与固液相变")
					return
	if not bench.interface_resolution:
		var cloud := Cloud.new(Bench.ID)
		for atom_scene in AirAtoms:
			var atom = atom_scene.instantiate()
			bench.add_child(atom)
			atom.bind(bench.bus,cloud)
			_drop_atoms.append(atom)
		bench.bus.published.connect(body.read_mobile)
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
	if desk.has("world") or OS.get_cmdline_user_args().has("--world"):
		rig = StructureRig.new()
		bench.add_child(rig)
		if not rig.bind(bench.water,desk.get("world",{})):
			_stop("无法连接当前物质域的碰撞表示")
			return
	if bench.program and not bench.cast(bench.program):
		_stop("无法准入构筑  " + bench.last_error)
		return
	if bench.medium!="water": solo=0
	if desk.has("weather"): weather = Climate.new()
	if automatic: _cue(0)
	hud.follow_active()
	_refresh()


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
	centre = _v(cam)
	span = cam[3]
	yaw = cam[4]
	pitch = cam[5]
	cut = 0.
	_camera()


func _camera() -> void:
	var back := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var view_height := span*(1.28 if hud.visible else 1.)
	var distance := view_height/(2.*tan(deg_to_rad(camera.fov)*.5))
	var right := Vector3(cos(yaw),0.,-sin(yaw))
	_focus_shift = (right*.17-back.cross(right)*.078)*view_height if hud.visible else Vector3.ZERO
	camera.position = centre+_focus_shift+back*distance
	camera.look_at(centre+_focus_shift)
	body.paint.set_shader_parameter("section_center",centre)
	body.paint.set_shader_parameter("section_offset",cut)
	stand.set_shader_parameter("scale_m",span)
	body.sync_view()


func _refresh() -> void:
	for atom in _drop_atoms:
		atom.set_clay(clay)
		atom.visible = solo==0 and monitor==0
	if rig:
		rig.white(clay)
		rig.visible = solo==0 or solo==4
	sound.listen(muted or clay or monitor!=0 or solo!=0,paused)
	environment.glow_enabled = not clay and monitor<3
	body.set_clay(clay)
	chips.visible = (solo==1 or (solo==0 and show_chips and not clay and monitor==0))
	powder.visible = (solo==2 or (solo==0 and show_powder and not clay and monitor==0))
	for atom in [chips,powder]:
		atom.paint.set_shader_parameter("pure_clay",clay)
	chips.paint.set_shader_parameter("key",Basis(Vector3.UP,angle)*Vector3(-.55,.78,.31))
	if not rig and monitor==5: monitor=0
	body.set_projection(monitor)
	body.set_section(sheet)
	stand.set_shader_parameter("pure_clay",clay or monitor>=3)
	stand.set_shader_parameter("inspect",monitor)
	var basis_light := Basis(Vector3.UP,angle)
	# Same broad overhead source for every body in this studio, in metres.
	body.paint.set_shader_parameter("source_origin",basis_light*Vector3(.46,2.09,-.48))
	body.paint.set_shader_parameter("source_radius",.48)
	body.paint.set_shader_parameter("source_flux",.71)
	body.paint.set_shader_parameter("light_direction",basis_light*Vector3(-.55,.78,.31))
	body.paint.set_shader_parameter("rim_direction",basis_light*Vector3(.55,.43,-.71))
	stand.set_shader_parameter("light_direction",basis_light*Vector3(-.55,.78,.31))
	if flakes:
		flakes.visible = solo==3 or (solo==0 and show_snow and not clay and monitor==0)
		flakes.set_clay(clay)
		flakes.surface.set_shader_parameter("key",basis_light*Vector3(-.55,.78,.31))
		mantle.visible = solo==4 or (solo==0 and show_snow and monitor==0)
		mantle.mat.set_shader_parameter("debug_view_mode",1 if clay else 0)
	stand.set_shader_parameter("key_shadow",.77 if rig else 0.)
	body.paint.set_shader_parameter("key_shadow",.63 if rig else 0.)
	if rig: rig.turn_light(basis_light)
	_camera()
	_sync_floor()


func _sync_weather() -> bool:
	if not weather: return true
	if not flakes:
		if not weather.open(bench,desk.weather): return false
		flakes = Snowfall.instantiate()
		flakes.subject = weather.drift.air
		bench.add_child(flakes)
		flakes.bind(bench.bus)
		mantle = Mantle.new()
		mantle.subject = weather.drift.bed
		bench.add_child(mantle)
		bench.bus.published.connect(mantle.read_bed)
		_refresh()
	return weather.step(bench,DT)


func _sync_floor() -> void:
	body.visible = solo==0 and body.populated
	stand.set_shader_parameter("populated",body.visible)
	if mantle:
		mantle.mat.set_shader_parameter("populated",body.visible)
		mantle.mat.set_shader_parameter("scale_m",span)
		mantle.mat.set_shader_parameter("light_direction",stand.get_shader_parameter("light_direction"))
	if not body.visible: return
	stand.set_shader_parameter("conductor",body.paint.get_shader_parameter("conductor"))
	for prop in [&"occupancy",&"lower",&"extent",&"pitch"]:
		stand.set_shader_parameter(prop,body.paint.get_shader_parameter(prop))
		if mantle: mantle.mat.set_shader_parameter(prop,body.paint.get_shader_parameter(prop))
	var windows: Array = body.receiver_windows()
	for target_mat in [stand,mantle.mat if mantle else null]:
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
		if tick==desk.get("release_tick",-1): bench.runner.request_release()
		return
	for cue: Array in desk.get("cues",[]):
		if int(cue[0])!=tick: continue
		if cue[1]!="" and not relay(cue[1],false): return
		for key: String in cue[2]:
			if key=="tap": bench.tap_open = cue[2][key] > .5
			elif weather and key in ["gust","thaw","fall"]: weather.set(key,cue[2][key])
			else: bench.control(key,cue[2][key])


func _ramp(tick: int) -> void:
	for move: Array in desk.get("ramps",[]):
		if tick<move[1] or tick>=ceilf(move[2])+1.: continue
		var u := clampf((tick-move[1])/(move[2]-move[1]),0.,1.)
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
			"gust","thaw","fall":
				if weather: weather.set(move[0],lerpf(move[3],move[4],u))
			_:
				if not study: bench.control(move[0],lerpf(move[3],move[4],u))


func relay(key: String, manual := true) -> bool:
	if not error.is_empty(): return false
	if not Bench.PROGRAMS.has(key) or bench.input_lot(key)!=bench.water.lot: return false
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
	if rig: rig.step(step_id,DT,automatic)
	if not bench.step(DT):
		_stop("未提交物质步  " + bench.last_error)
		return false
	if not _sync_weather():
		_stop("无法提交环境存量")
		return false
	step_id += 1
	if automatic and step_id>=desk.end:
		automatic = false
		if desk.get("pause_at_end",true): paused = true
	_sync_floor()
	return true


func take_control() -> void:
	automatic = false


func target() -> Node3D:
	return [bench.focus,mouth,bench.sink,bench.heater,bench.pivot][pin]


## Advance Jolt and the material kernel on the very same complete
## physics ticks. Never scale the effective load by an inspection speed.
func _physics_process(delta: float) -> void:
	if not rig: return
	if not paused: _accumulator += delta*RATES[rate]
	var due := _steps>0 or (not paused and _accumulator+1.e-9>=DT)
	rig.running(due)
	if not due: return
	if _steps>0: _steps -= 1
	else: _accumulator -= DT
	if not advance(): _steps = 0


func _process(delta: float) -> void:
	# Slow inspection changes how many complete world steps are observed,
	# never the size of an integration step or the strength of a clause.
	if not rig and not paused:
		_accumulator = minf(_accumulator+delta*RATES[rate],3.*DT)
		while _accumulator+1.e-9>=DT and not paused:
			_accumulator -= DT
			if not advance(): break
	sound.listen(muted or clay or monitor!=0 or solo!=0,paused)
	if hud.visible: hud.queue_redraw()


func _move_pin(delta: Vector3) -> void:
	take_control()
	target().position += delta


func _solid_at(at: Vector2) -> PackedVector3Array:
	if not error.is_empty() or not bench.water.quadrature: return PackedVector3Array()
	return bench.water.quadrature.solid_hit(bench.water,camera.project_ray_origin(at),camera.project_ray_normal(at)*camera.far)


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


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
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
				else: _orbit = true
			MOUSE_BUTTON_MIDDLE: _pan = true
			MOUSE_BUTTON_RIGHT:
				_edit = not event.shift_pressed
				_orient = event.shift_pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var dir := 1. if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
				if event.ctrl_pressed: _move_pin(camera.basis.z*dir*span*.036)
				elif event.shift_pressed: cut += span*.018*dir
				else: span = clampf(span*pow(.92,dir),.08,16.)
				_camera()
	elif event is InputEventMouseMotion:
		var diff: Vector2 = event.relative
		var planar := (diff.y*camera.basis.y-diff.x*camera.basis.x)*span/get_viewport().get_visible_rect().size.y
		if _orbit:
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
			KEY_SPACE: paused = not paused
			KEY_PERIOD:
				paused = true
				if rig: _steps += 10 if event.shift_pressed else 1
				else:
					for i in (10 if event.shift_pressed else 1):
						if not advance(): break
			KEY_U:
				if rig: rig.toggle_support(0 if event.shift_pressed else -1)
			KEY_O:
				if rig: bench.water.solids.allow_custody = not bench.water.solids.allow_custody
			KEY_E:
				if rig:
					var at := bench.focus.global_position+Vector3.UP*.54
					if event.shift_pressed: rig.visit(at,74.,1.8)
					else: rig.drop(at,76.,.108)
			KEY_ENTER:
				take_control()
				bench.runner.request_release()
			KEY_DELETE:
				take_control()
				bench.runner.cancel("interrupted")
			KEY_B: take_control()
			KEY_T: rate = (rate+1)%RATES.size()
			KEY_V:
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
			KEY_N: show_snow = not show_snow
			KEY_BACKSLASH:
				if weather: weather.local_enabled = not weather.local_enabled
			KEY_Z:
				if bench.medium=="water": solo = (solo+1)%(5 if weather else 3)
			KEY_I:
				if rig: monitor = 0 if monitor==5 else 5
			KEY_TAB:
				var step := -1 if event.shift_pressed else 1
				monitor = posmod(monitor+step,PROJECTIONS.size())
				if monitor==5 and not rig: monitor += step
			KEY_X: sheet = not sheet
			KEY_L: angle += PI/3.
			KEY_Y: pitch = deg_to_rad(52.5)
			KEY_HOME: _reset_camera()
			KEY_F10: get_tree().change_scene_to_file("res://art_lab/atomic_studio/IceAtomStudio.tscn")
		_refresh()
