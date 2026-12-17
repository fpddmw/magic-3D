extends Node3D
## A force desk inside AtomicStudio. Controls edit fields. No pose, clip,
## prescribed sequence, geometry switch or write from a material to WorldLaw.
const Bench = preload("res://art_lab/atomic_studio/hydric/parcel_bench.gd")
const PALETTE := [Color("61dfc6"), Color("ffb159"), Color("af92ff")]
const LABEL := Color("a6bfcc")
const TEXT := Color("ebf4fb")
const EDGE := Color("2d4256")
const SETS := ["contain", "divert", "skim", "reform"]
const TITLES := ["内限", "外避", "掠面", "牵分"]
const FRONTS := ["grow_axial","grow_divided","grow_broad","grow_turning"]
const COLUMNS := {
	"grow_axial": ["lift","cold","heat","intake"],
	"grow_divided": ["lift","cold","heat","intake"],
	"grow_broad": ["lift","cold","heat","intake"],
	"grow_turning": ["lift","cold","heat","intake"],
	"reclaim": ["lift","cold","heat",""],
	"reclaim_pool": ["lift","cold","heat",""],
	"reclaim_rain": ["lift","cold","heat",""],
	"pour": ["lift","cold","heat","intake"],
	"anneal": ["lift","cold","heat",""],
	"chill_outlet": ["lift","guide","cold","intake"],
	"chill": ["lift","guide","cold","intake"],
	"chill_spring": ["lift","guide","cold","intake"],
	"chill_rain": ["lift","guide","cold","intake"],
	"temper": ["lift","guide","cold","heat"],
	"temper_created": ["lift","guide","cold","heat"],
	"temper_weather": ["lift","guide","cold","heat"],
	"track": ["lift","guide","cold","heat"],
	"exchange": ["cold","heat","",""],
	"receive": ["lift", "boundary", "guide", "intake"],
	"fall": ["", "", "", "intake"],
	"gather_fall": ["lift", "boundary", "guide", "intake"],
	"jet": ["lift", "boundary", "guide", "intake"],
	"spring": ["lift", "boundary", "guide", "intake"],
	"contain": ["lift", "boundary", "guide", "bias"],
	"divert": ["lift", "boundary", "drain", "bias"],
	"skim": ["lift", "boundary", "guide", "bias"],
	"reform": ["lift", "extend", "compress", "divide"],
}
const CONTROLS := {
	"cold": ["取热功率","Q"], "heat": ["供热功率","⇧Q"],
	"intake": ["供给开度", "E"],
	"lift": ["重力补偿", "G"], "boundary": ["单侧边界", "B"], "guide": ["速度导向", "J"],
	"drain": ["向下加速", "J"], "bias": ["入流偏向", "3"], "extend": ["沿轴牵开", "1"],
	"compress": ["向平面收束", "2"], "divide": ["反向分离", "4"],
	"tilt": ["力轴倾角", "A D"], "power": ["作用强度", "F"],
}
var _stock_mg := Bench.STOCK_MG
var _point_drag := false
var _mouth_angle := 0.
@onready var _rest: Transform3D = $Mobile.transform
@onready var _desired: Vector3 = $Mobile.position
var _fields: Array = []
var _titles: Array[Label] = []
var _keys: Array[Label] = []
var _programs: Array[Button] = []
const SOLO := ["", "流体", "水源", "D02 飞沫", "D03 湿膜", "引导动作", "辉线", "折光", "光屑", "照明", "S05 雨幕", "S05 近滴", "S05 雨丝", "固体", "凝结雾"]
const RIM := 6
const DROPS := 10
var _cloud := preload("res://art_kit/A_carriers/droplets/drop_projection.gd").new(Bench.ID)
var _air_density := 1.
var _optics := true
var _flecks := true
var _outlet_atoms: Array[Node] = []
var _resume_program := "jet"
var _guide_info: Label
var _hint: Label
const CLAY_MATERIAL = preload("res://art_lab/atomic_studio/hydric/inspection_clay.tres")
var _normal_finish := {}
var _solo := 0
var _liquid_active := false
var _residue: Label
var _paid: Label
var _changing := false
const Gallery = preload("res://art_lab/atomic_studio/hydric/gallery.gd")
@export var start_program := "contain"
@export var initial_cold_site: Vector3 = Bench.FOCUS
@export var initial_hot_site: Vector3 = Bench.FOCUS
@export var initial_field_control := true
@export var initial_focus: Vector3 = Bench.FOCUS
@export var inspection_pivot := Vector3.ZERO
@export var inspection_height := 0.
@export_range(-.53,1.28,.01) var inspection_pitch := .23
@export_range(-PI,PI,.001) var inspection_yaw := .24
@export_range(12.,80.,1.) var inspection_fov := 48.
@export var start_with_optics := true
@export var start_paused := false
var _pending_steps := 0
var _phase_atoms: Array[Node] = []
var _probe_drag: Node3D
@export var start_in_gallery := false
@export var study: JSON
@export_range(0., 600., 1.) var rain_mm_h := 144.
@export var start_with_pool := true
@export var cover_installed := false
@export_range(1., 960., .01) var capacity_l := Bench.REFERENCE_L
@export_range(0., 500., .01) var flow_l_s := 0.
var _close := false
var _distance := 1.
var _framing := 1.
const VOLUMES := [8., 64., Bench.REFERENCE_L]
var _resume_size := 4.46
var gallery: Gallery
var in_gallery := false
var _guide: CanvasLayer
var _note: Label
var _ui_visible := true
@onready var skin := $Liquid
@onready var camera: Camera3D = $Camera
@onready var hud: CanvasLayer = $HUD
# The lab owns a single readout stage. An experiment owns a fresh ledger,
# providers and runner. Changing volumes must never resize live water.
var _stage := Bench.Stage.new()
var bench := Bench.new(_stage)
var paused := false
var _saved_power := 1.
var section := false
var diagnostic := false
var clay := false
const FINISH := ["水材质", "关闭气泡", "仅看气泡"]
var _air_view := 0
var tilt := 0.
var yaw := .12
var pitch := .32
var _floor: ShaderMaterial
var _knobs: Array[HSlider] = []
var _values: Array[Label] = []
var _ratios: Array[ColorRect] = []
var _shares: Array[Label] = []
var _mode: Label
var _state: Label
var _source: Label
var _readout: Label
var _lot: Label
var _font := SystemFont.new()
var _drag := false
var _orbit := false
var _aim_plane := Plane()
var _tracked_center := Bench.FOCUS


func _mount_bed(material: ShaderMaterial) -> void:
	_floor = material
	var mesh := $Bed.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	mesh.material_override = _floor
	mesh.extra_cull_margin = 24.
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _load_study() -> bool:
	# Parse an exported document only. No resource/script loading or
	# implicit fallback to a preset on a missing file or failed admission.
	var args := OS.get_cmdline_user_args()
	for key in ["--flow-litres", "--flow-lps", "--rain-mm-h"]:
		var at := args.find(key)
		if at < 0: continue
		if at + 1 >= args.size() or args.count(key) != 1 or not args[at+1].is_valid_float():
			return false
		var value := float(args[at+1])
		if not is_finite(value) or value < 0.: return false
		if key == "--rain-mm-h":
			if value > 600.: return false
			rain_mm_h = value
			continue
		if value == 0.: return false
		if key == "--flow-litres":
			if value < 1. or value > Bench.REFERENCE_L: return false
			capacity_l = value
		else:
			if value > 500.: return false
			flow_l_s = value
	bench.capacity_l = capacity_l
	bench.flow_l_s = flow_l_s
	if not start_with_pool or args.has("--flow-empty"): _stock_mg = 0
	if args.has("--flow-cover"): cover_installed = true
	if args.has("--flow-study"):
		study = Bench.read_study(args)
		if not study: return false
	if study and not bench.install(study): return false
	if bench.input_lot(bench.program) != Bench.LOT and not args.has("--flow-litres") and capacity_l == Bench.REFERENCE_L:
		capacity_l = 8. if bench.input_lot(bench.program) == Bench.LAB.data.weather.source.lot else 64.
		bench.capacity_l = capacity_l
	return true


func _open() -> bool:
	bench.stock_mg = _stock_mg
	bench.rain_mm_h = rain_mm_h
	bench.sink.position = initial_cold_site
	bench.heater.position = initial_hot_site
	bench.fields_enabled = initial_field_control
	bench.center = initial_focus
	$Mobile.transform = _rest
	_mouth_angle = 0.
	_desired = _rest.origin
	if bench.input_lot(bench.program) not in [Bench.LOT,Bench.LAB.data.weather.source.lot]:
		# Only the lab grants these world pins. They are independent
		# of the point targeted by the downstream influences.
		bench.outlets["mobile"] = $Mobile
		bench.outlets["spring"] = $Spring
		bench.outlets["canopy"] = $Canopy
	# Receivers are static within a run. Read their geometry once and
	# give both representations of the liquid the same collision set.
	for c: CollisionShape3D in $Cistern/MasonryBody.get_children():
		var size: Vector3 = c.shape.size
		bench.water.obstacles.append(c.global_transform * AABB(-size*.5, size))
	if cover_installed:
		for surface: MeshInstance3D in $Cover.find_children("*","MeshInstance3D",true,false):
			bench.water.obstacles.append(surface.global_transform * surface.get_aabb())
	var ok := bench.fill()
	if ok and bench.water.phase: _attach_phases()
	if bench.free_study and bench.can_draw(): _resume_program = bench.program
	if (_solo >= RIM and not bench.creating) or (_solo == 5 and bench.free_study):
		_solo = 0
		_inspect_finish()
	_set_actor_clock()
	_place_camera()
	return ok


func _set_actor_clock() -> void:
	if not gallery: return
	gallery.set_guide(not bench.free_study)
	if gallery.mage:
		gallery.mage.process_mode = PROCESS_MODE_DISABLED if paused else PROCESS_MODE_INHERIT
		gallery.mage.visible = _solo in [0,5]


func _move_port(dt: float) -> void:
	if bench.weather and in_gallery:
		var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		var side := camera.global_basis.x.slide(Vector3.UP).normalized()
		bench.collector.position += (side * input.x + side.cross(Vector3.UP) * input.y) * (dt * 2.5)
		bench.collector.position = bench.collector.position.clamp(Vector3(-6.,1.65,-6.),Vector3(6.,1.65,6.))
	if bench.outlet_id != "mobile": return
	if in_gallery and not _point_drag:
		var direction := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		var right := camera.global_basis.x.slide(Vector3.UP).normalized()
		_desired += (right * direction.x + right.cross(Vector3.UP) * direction.y) * dt
	_desired = _desired.clamp(Vector3(-2.35,.78,-1.36), Vector3(2.2,2.45,1.36))
	$Mobile.position = $Mobile.position.move_toward(_desired, 1.4*dt)
	var goal := Basis(Vector3.BACK, _mouth_angle) * _rest.basis
	var angle: float = $Mobile.basis.get_rotation_quaternion().angle_to(goal.get_rotation_quaternion())
	$Mobile.basis = goal if angle <= 2.6 * dt else $Mobile.basis.slerp(goal, 2.6 * dt / angle)


func _ready() -> void:
	_optics = start_with_optics
	add_child(_stage)
	add_child(bench)
	if Bench.PROGRAMS.has(start_program): bench.program = start_program
	if not _load_study():
		push_error("Invalid flow study. No water was drawn.")
		_label(94, 90, "流体约束    /    输入无效或未通过准入，未取水", 28)
		set_physics_process(false)
		set_process(false)
		set_process_unhandled_input(false)
		set_process_input(false)
		return
	$Cistern.position = Vector3(Bench.BED.x, 0., Bench.BED.z)
	$Film.bind(_floor)
	bench.bus.published.connect($Film.read)
	for spray in $Impacts.get_children():
		spray.set_physics_process(false)
		bench.bus.published.connect(spray.read_flow)
	$Pool.set_clay(clay)
	bench.bus.published.connect($Pool.read)
	for layer in $Optics.get_children():
		var atom: Node = layer.get_node("Atom")
		_outlet_atoms.append(atom)
		bench.bus.published.connect(atom.read_flow)
	for atom in $Air.get_children(): atom.bind(bench.bus, _cloud)
	bench.bus.published.connect(skin.read_flow)
	bench.bus.published.connect(_observe)
	_floor.set_shader_parameter("field", skin.volume)
	_place_camera()
	_build_desk()
	_build_guide()
	var opened := _open()
	paused = start_paused
	if start_in_gallery:
		_show_gallery(true)
	_status()
	if not opened:
		_state.text = "池中无水" if bench.last_error == "missing_water_source" else "准入中断"
		_note.text = _state.text
		if bench.last_error != "missing_water_source": push_error(bench.last_error)
		set_physics_process(false)


func _restart(amount: float, selected := "") -> void:
	if selected.is_empty(): selected = bench.program
	# Retire the complete old world before a different ledger may publish
	# the same local IDs. The bus subscriptions of independent atoms stay.
	if _solo:
		_solo = 0
		_inspect_finish()
	bench.runner.reset()
	for id in _stage.active_phenomenon_ids():
		_stage.retire_phenomenon(id)
	_stage.readout_bus.clear()
	bench.free()
	skin.reset_source()
	$Pool.reset_source()
	$Film.reset_source()
	_cloud.reset_source()
	for spray in $Impacts.get_children(): spray.reset_source()
	for atom in _outlet_atoms: atom.reset_source()
	for atom in _phase_atoms: atom.reset_source()
	_probe_drag = null
	_point_drag = false
	_liquid_active = false
	_project(_floor, false)
	if gallery: _project(gallery.receiver, false)
	bench = Bench.new(_stage)
	capacity_l = amount
	bench.capacity_l = amount
	bench.flow_l_s = flow_l_s
	add_child(bench)
	_drag = false
	_orbit = false
	_saved_power = 1.
	tilt = 0.
	paused = start_paused
	_pending_steps = 0
	_tracked_center = bench.center
	_framing = 1.
	_lot.text = "流体    /    0.00 kg"
	_readout.text = ""
	for i in 3:
		_ratios[i].size.x = 0.
		_shares[i].text = "—"
	var ok := not study or bench.install(study)
	bench.program = selected
	ok = ok and _open()
	set_physics_process(ok)
	if ok:
		_bind_controls()
		_status()
	else:
		_state.text = "池中无水" if bench.last_error == "missing_water_source" else "准入中断"
		_note.text = _state.text


func _reset_view() -> void:
	if not gallery: return
	gallery.yaw = inspection_yaw if bench.free_study else 0.
	gallery.pitch = inspection_pitch if bench.free_study else .30
	gallery.distance = 1.32 if bench.free_study else 1.39
	if bench.distributed:
		gallery.yaw = .11
		gallery.pitch = .13
		gallery.distance = .92


func _show_gallery(enabled: bool) -> void:
	if not gallery:
		gallery = load("res://art_lab/atomic_studio/hydric/CisternGallery.tscn").instantiate()
		add_child(gallery)
		_reset_view()
		gallery.bind_film($Film)
		gallery.radiance.sources.push_front($Optics/OutletLight/Atom)
		gallery.receiver.set_shader_parameter("field", skin.volume)
		_project(gallery.receiver, skin.visible)
	in_gallery = enabled
	_drag = false
	_orbit = false
	_tracked_center = bench.center
	$Bed.visible = not enabled
	$Key.visible = not enabled
	hud.visible = not enabled and _ui_visible
	_guide.visible = enabled and _ui_visible
	gallery.activate(enabled)
	_set_actor_clock()
	gallery.radiance.sample(skin.paint)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE if enabled else Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = gallery.environment if enabled else null
	camera.fov = inspection_fov
	_place_camera()


func _place_camera() -> void:
	if _close:
		var az := gallery.yaw if in_gallery else yaw
		var el := gallery.pitch if in_gallery else pitch
		var back := Vector3.BACK.rotated(Vector3.LEFT, el).rotated(Vector3.UP, az)
		var at := _tracked_center
		var width := 2.06 * bench.span * _distance * _framing
		if _solo >= RIM and _solo < DROPS and bench.outlets.has(bench.outlet_id):
			at = bench.outlets[bench.outlet_id].global_position
			width = (1.96 if _solo == 9 else 1.39) * _distance
		if not in_gallery:
			camera.size = width * 1.32
			at += Vector3.RIGHT.rotated(Vector3.UP, az) * (width*.16)
		var gap := width / (2. * tan(deg_to_rad(camera.fov*.5))) if in_gallery else 10.
		camera.look_at_from_position(at + back * gap, at)
		return
	if in_gallery:
		if inspection_height > 0.:
			var view := Vector3.BACK.rotated(Vector3.LEFT,gallery.pitch).rotated(Vector3.UP,gallery.yaw)
			var gap := inspection_height * gallery.distance / (2.64*tan(deg_to_rad(camera.fov*.5)))
			camera.look_at_from_position(inspection_pivot+view*gap,inspection_pivot)
			return
		if bench.free_study:
			var pivot := Vector3(-.08, 1.13, 0.)
			if bench.distributed: pivot.y = 1.39
			var back := Vector3.BACK.rotated(Vector3.LEFT,gallery.pitch).rotated(Vector3.UP,gallery.yaw)
			camera.look_at_from_position(pivot + back * (2.58*gallery.distance),pivot)
			return
		gallery.place(camera, _tracked_center)
		return
	var right := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var focus := Vector3.UP * .92 + .39 * right
	camera.position = focus + 10. * Vector3.BACK.rotated(Vector3.LEFT, pitch).rotated(Vector3.UP, yaw)
	camera.look_at(focus)


func _project(receiver: ShaderMaterial, active: bool) -> void:
	receiver.set_shader_parameter("occupied", active)
	if active:
		receiver.set_shader_parameter("lower", skin.allocation.lower)
		receiver.set_shader_parameter("extent", skin.allocation.extent)


func _observe(kind: StringName, packet: Dictionary) -> void:
	if kind == &"phase_fraction" and packet.world_id == "cistern":
		_source.text = "已造   %.2f kg" % (bench.created_mg / 1.e6) if bench.creating else \
			("借雨  %.2f kg" % (bench.intercepted_mg / 1.e6) if bench.weather else \
			"池中   %.1f kg" % (packet.liquid_m3 * bench.water.material.density_kg_m3))
		return
	if kind != &"flow_transfer" or not packet.has("liquid_samples") or packet.world_id != Bench.ID:
		return
	_liquid_active = packet.active
	_project(_floor, packet.active and _solo < 2)
	if gallery:
		_project(gallery.receiver, packet.active and _solo < 2)
	if not packet.active:
		_status()
		if not packet.liquid_samples.get("vacant", false):
			_state.text = "批次已失效"
			_note.text = _state.text
		if not bench.water.phase: _lot.text = "流体    /    0.00 kg"
		_readout.text = ""
		for i in 3:
			_ratios[i].size.x = 0.
			_shares[i].text = "—"
		return
	skin.paint.set_shader_parameter("section_center", bench.center)
	var p = skin.allocation
	var previous := 0
	var cumulative := 0.
	for i in 3:
		cumulative += p.shares[i]
		var boundary := roundi(cumulative * 100.)
		_ratios[i].size.x = p.shares[i] * 182.
		_shares[i].text = "%d%%" % (boundary - previous)
		previous = boundary
	var s: Dictionary = packet.liquid_samples
	_lot.text = "%s    /    %.2f kg" % [s.lot, s.mass_mg / 1e6]
	_readout.text = "%d 份    %d 域    %d 接地" % [s.position.size(), p.components, s.contact.count(1)]


func _inspect_finish() -> void:
	# Clay belongs to the inspector, never to the rig or to D02.
	for item: GeometryInstance3D in _normal_finish:
		item.material_override = _normal_finish[item]
	_normal_finish.clear()
	if not clay or section or diagnostic or _solo not in [3,5,6,7,8]: return
	var group: Node = gallery.mage if _solo == 5 else $Impacts
	if _solo >= RIM: group = $Optics.get_child(_solo - RIM)
	for item: GeometryInstance3D in group.find_children("*", "GeometryInstance3D", true, false):
		_normal_finish[item] = item.material_override
		var finish := CLAY_MATERIAL.duplicate() as StandardMaterial3D
		finish.cull_mode = BaseMaterial3D.CULL_DISABLED
		item.material_override = finish


func _attach_phases() -> void:
	if not _phase_atoms.is_empty(): return
	for src in [preload("res://art_kit/A_carriers/matter/Bonded.tscn"),
			preload("res://art_kit/A_carriers/matter/Condensate.tscn")]:
		var atom: Node = src.instantiate()
		atom.subject = Bench.ID
		add_child(atom)
		_stage.readout_bus.published.connect(atom.read_phase)
		_phase_atoms.append(atom)


func _solid_shade(receiver: ShaderMaterial) -> void:
	var show_solid: bool = not _phase_atoms.is_empty() and _phase_atoms[0].visible
	receiver.set_shader_parameter("solid_present",show_solid)
	if show_solid:
		var atom: Node = _phase_atoms[0]
		receiver.set_shader_parameter("rigid_field",atom.volume)
		receiver.set_shader_parameter("solid_lo",atom.lower)
		receiver.set_shader_parameter("solid_span",atom.extent)


func _isolate() -> void:
	for i in _phase_atoms.size():
		var atom = _phase_atoms[i]
		atom.visible = atom.occupied and (_solo == 13+i or (_solo == 0 and not diagnostic))
		atom.set_clay(clay)
		atom.paint.set_shader_parameter("section",section)
		atom.paint.set_shader_parameter("section_center",bench.center)
	if _phase_atoms.size():
		_solid_shade(_floor)
		if gallery: _solid_shade(gallery.receiver)
	for atom in $Air.get_children():
		atom.visible = _solo == DROPS + atom.get_index() or (_solo == 0 and not (section or diagnostic))
		atom.set_clay(clay)
	var show_fluid := _liquid_active and _solo < 2
	skin.visible = show_fluid
	for i in _outlet_atoms.size():
		var solo := _solo == RIM + i
		var composite := _optics and _solo == 0 and not (section or diagnostic or clay)
		if _outlet_atoms[i] == $Optics/Glints/Atom: composite = composite and _flecks
		_outlet_atoms[i].get_parent().visible = bench.creating and not bench.growing and (solo or composite)
	$Pool.visible = _solo in [0,2] and bench.well != null and bench.remaining_mg() > 0
	$Cistern.visible = _solo in [0,2]
	$Cover.visible = cover_installed and $Cistern.visible
	$Impacts.visible = _solo == 3 or (_solo == 0 and not (section or diagnostic or clay))
	$Film.set_enabled(_solo == 4 or (_solo == 0 and not (section or diagnostic or clay)))
	_floor.set_shader_parameter("inspect_film", _solo == 4 and clay)
	if gallery and gallery.mage: gallery.mage.visible = _solo in [0,5]


func _status() -> void:
	if bench.mana:
		_residue.text = "石面   %.3f kg" % (bench.film.deposited_mg / 1.e6)
		_paid.text = "法力  %.2f     已用  %.2f" % [bench.mana.available_micro/1.e6, bench._paid/1.e6]
	if not bench.last_error.is_empty():
		_state.text = "池中无水" if bench.last_error == "missing_water_source" else "契约中断"
	elif paused:
		_state.text = "已暂停"
	elif bench.supply_state == "exhausted":
		_state.text = "额度用尽" if bench.creating else "水源已尽"
	elif bench.tap_open and bench.supply_state in ["out_of_reach","no_direction","discontinuous"]:
		_state.text = {"out_of_reach":"超出范围","no_direction":"待定方向","discontinuous":"出口跳变"}[bench.supply_state]
	elif bench.supply_state == "waiting" and bench.tap_open and bench.power > 0. and bench.weather and not bench.weather.airborne.mass_mg:
		_state.text = "等候来水"
	elif bench.water.issued and not bench.water.active_mg() and not bench.tap_open:
		_state.text = "已落尽"
	elif bench.power <= 0.:
		_state.text = "已撤力"
	elif not bench.can_draw():
		_state.text = "现水" if bench.water.active_mg() > 0 else "无供给"
	elif bench.tap_open and bench.water.position.size() >= Bench.Parcels.MAX_SAMPLES:
		_state.text = "等待空位"
	elif bench.tap_open and bench.supply_state == "resting":
		_state.text = "间歇"
	elif bench.water.active_mg() >= bench.capacity_mg:
		_state.text = "已蓄满"
	else:
		_state.text = "进水中" if bench.tap_open else "已断供"
	_mode.text = "内部流速" if section else ("贡献分色" if diagnostic else ("PURE CLAY" if clay else FINISH[_air_view]))
	if not bench.fields_enabled: _mode.text += "  /  自由"
	if _solo: _mode.text += "   /   " + SOLO[_solo]
	_isolate()
	if _note:
		_note.text = "%s  ·  %s   %.2f / %s L" % [_mode.text, _state.text,
			bench.water.mass_mg * capacity_l / maxi(1, bench.capacity_mg), String.num(capacity_l, 2)]
	if _note and bench.distributed:
		var source := "%.0f mm/h" % bench.weather.rate_mm_h if bench.weather else "面源"
		var mg_l := bench.water.material.density_kg_m3 * 1000.
		var info: String = SOLO[_solo] if _solo else ("自由" if not bench.fields_enabled else _state.text)
		_note.text = "%s  ·  在途 %.2f   成团 %.2f L   %s" % [source,
			bench.water.dispersed.mass_mg / mg_l, bench.water.mass_mg / mg_l, info]
	var movable := bench.outlet_id == "mobile"
	if _guide_info:
		var origin := "WASD  移出口    Alt 滚轮  转向    " if movable else ("9  涌泉    " if bench.creating else "WASD  移动    9  涌泉    ")
		_guide_info.text = origin + "Y  定点    左拖  目标    K  受力    E  供水    F  撤力    " + ("N  光效    " if bench.creating else "") + "I  单件    H  隐藏    T  检视台"
	if _guide_info and bench.distributed:
		var extra := "WASD 移区    [ ] 雨强" if bench.weather else ("WASD 移口" if movable else "Shift O 汇聚")
		_guide_info.text = "M 借雨    O 造雨    " + extra + "    K 受力    E 供给    F 撤力    / 盖板重开    Z 近看    I 单件    H 隐藏"
	if _hint:
		_hint.text = ("Alt 左拖  移动出口     Alt 滚轮  转向     " if movable else "") + ("N  光效     Shift N  光屑     " if bench.creating else "") + "更换来源批次会重开实验"
	if _hint and bench.distributed:
		_hint.text = "M 借雨     O 造雨     Shift O 汇聚     [ ] 雨强     T 参考光下用 WASD 移动收集范围"
	if bench.water.phase:
		var field := bench.water.phase
		var held := field.solid_mg
		var info := "液 %.2f    冰 %.2f    汽 %.2f    雾 %.2f kg" % [
			(bench.water.mass_mg-held+bench.water.dispersed.mass_mg)/1.e6,held/1.e6,
			(field.air.mg-field.air.fog_mg)/1.e6,field.air.fog_mg/1.e6]
		if not field.law.can_vaporize:
			info = "熔体 %.2f    固相 %.2f kg" % [(bench.water.mass_mg-held)/1.e6,held/1.e6]
		_lot.text = info
		if _note:
			var network = bench.water.structure
			if network:
				info = "液 %.3f    固 %.3f kg    %d 块    冻结连接 %d" % [
					(bench.water.mass_mg-held+bench.water.dispersed.mass_mg)/1.e6,
					held/1.e6,network.fragments,network.frozen_contacts]
			_note.text = ("%d  ·  " % bench.water.revision if paused else "")+info
		if _guide_info:
			var status := "随物" if bench._thermal.values().any(func(op): return op.selection == "material") else "区域"
			if bench.controls.get(bench.thermal_knob(false),0.) and bench.power: status += " 取热中"
			if bench.controls.get(bench.thermal_knob(true),0.) and bench.power: status += " 加热中"
			if paused: status = "暂停"
			if bench.water.custody: status = "刚体托管"
			_guide_info.text = "%s    Q 取热    ⇧Q 加热    E 供给    K 撤力    Z 近看    X 切面    I 单件    C 白模    H 隐藏" % status
			if start_program in FRONTS and bench.growing:
				_guide_info.text = "%s    ⇧5–8 换截面重开    左拖 定向    E 供给    K 托举    ⇧Q 融解    Alt 拖热端    C 白模    H 隐藏" % status
			if paused: _guide_info.text = "暂停    → 单步    ⇧→ 十步    P 继续    E 供给    Q 取热    ⇧Q 加热    I 单件    C 白模"
			if bench.water.custody: _guide_info.text = "Jolt 接管运动    L 交还物质系统    H 隐藏"
			elif not paused and Bench.Parcels.Custody.eligible(bench.water): _guide_info.text += "    L 转刚体"
		if _hint: _hint.text = "Q 取热    ⇧Q 供热    Ctrl 拖冷端    Alt 拖热端    − 随物    = 区域    K 撤力"
	if not RenderingServer.get_rendering_device():
		_mode.text = "需要 Forward+ 渲染设备"


# Only the inspection camera tracks the remaining mass. Respect the
# inlet-to-focus framing during supply. Zoom back out as the liquid parts.
func _track_detail(dt: float) -> void:
	var q := bench.center
	var zoom := 1.
	var w = bench.water
	if w.mass_mg and not (bench.can_draw() and bench.tap_open):
		var mean := Vector3.ZERO
		var sum2 := 0.
		var total := 0.
		for i in w.position.size():
			var v: Vector3 = w.position[i] - bench.center
			var weight: float = float(w.sample_mg[i]) / w.mass_mg
			# A thin tail can be many body radii away when the tap
			# closes. It must not pull the lens back to the source.
			if w.intervals[i] > 0.:
				weight *= minf(1., bench.span * bench.span / maxf(.0001,v.length_squared()))
			total += weight
			mean += v * weight
			sum2 += v.length_squared() * weight
		mean /= total
		sum2 /= total
		var radius := sqrt(maxf(0., sum2 - mean.length_squared()))
		q += mean
		zoom = clampf(1.64 * radius / bench.span, 1., 4.)
	elif not w.mass_mg and w.issued:
		q = _tracked_center
	_tracked_center = _tracked_center.lerp(q, 1. - exp(-dt * 17.))
	_framing = lerpf(_framing, zoom, 1. - exp(-dt * 6.))


func _process(dt: float) -> void:
	# Keep the picking plane stationary until release. Otherwise following
	# the drag also moves the ray under a stationary pointer.
	if _close and not _drag and not paused:
		_track_detail(dt)
		_place_camera()
	elif in_gallery and not _drag and not paused:
		_tracked_center = _tracked_center.lerp(bench.center, 1. - exp(-dt * 8.))
		if not bench.free_study:
			gallery.track(bench.water.position, bench.center, bench.tap_open and bench.can_draw(), dt)
		_place_camera()


func _physics_process(dt: float) -> void:
	if paused:
		if _pending_steps <= 0: return
		_pending_steps -= 1
	_move_port(dt)
	if not bench.step(dt):
		for atom in _outlet_atoms: atom.reset_source()
		_state.text = "读数中断"
		set_physics_process(false)
		return
	if bench.creating:
		for atom in _outlet_atoms: atom.advance(dt)
	if gallery:
		if not bench.free_study:
			gallery.aim(bench.center, bench.holding, not bench.last_error.is_empty())
		if in_gallery:
			gallery.radiance.sample(skin.paint)
			if _phase_atoms.size(): gallery.radiance.sample(_phase_atoms[0].paint)
			if _cloud.count:
				for atom in $Air.get_children(): gallery.radiance.sample(atom.surface)
	for spray in $Impacts.get_children(): spray.advance(dt)
	if not is_equal_approx(_knobs[5].value, bench.power):
		_knobs[5].set_value_no_signal(bench.power)
		_values[5].text = "%.2f" % bench.power
	_status()


func _rect(x: float, y: float, w: float, h: float, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = Vector2(x, y)
	r.size = Vector2(w, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(r)
	return r


func _label(x: float, y: float, text: String, px := 22, color := TEXT) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(label)
	return label


func _build_guide() -> void:
	_guide = CanvasLayer.new()
	add_child(_guide)
	_guide.hide()
	var bar := _rect(64, 944, 1792, 76, Color("0c1928dd"))
	bar.reparent(_guide)
	_note = _label(92, 965, "", 23, PALETTE[0])
	_note.reparent(_guide)
	_status()
	_guide_info = _label(768, 965, "", 19)
	_guide_info.reparent(_guide)


func _build_desk() -> void:
	_font.font_names = PackedStringArray(["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC"])
	_rect(69, 66, 4, 77, PALETTE[0])
	_label(94, 58, "ATOMIC  STUDIO     /     04", 19, LABEL)
	_label(92, 89, "流体约束", 38)
	_mode = _label(285, 103, "", 21, PALETTE[0])
	_label(94, 164, "9  涌泉      Y  定点      K  切换受力" + ("      0  自选图" if study else ""), 20, LABEL)
	_hint = _label(94, 197, "", 17, LABEL)
	_rect(1470, 52, 396, 975, Color("0c1928f0"))
	_rect(1470, 52, 396, 2, EDGE)
	_label(1507, 81, "DSL    /    受力组合", 23)
	_state = _label(1760, 82, "", 19, PALETTE[0])
	for i in SETS.size():
		var button := Button.new()
		button.text = "%d  %s" % [i + 5, TITLES[i]]
		button.add_theme_font_override("font", _font)
		button.add_theme_font_size_override("font_size", 17)
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		button.position = Vector2(1497 + i*85, 129)
		button.size = Vector2(84, 42)
		button.pressed.connect(_select.bind(SETS[i]))
		hud.add_child(button)
		_programs.append(button)
	for i in 6:
		var y := 198 + i*85
		_keys.append(_label(1507, y, "", 18, PALETTE[0]))
		_titles.append(_label(1564, y-3, "", 22))
		_values.append(_label(1760, y, "", 20, LABEL))
		var knob := HSlider.new()
		knob.position = Vector2(1504, y+30)
		knob.size = Vector2(329, 36)
		knob.focus_mode = Control.FOCUS_NONE
		knob.scrollable = false
		knob.value_changed.connect(_change.bind(i))
		hud.add_child(knob)
		_knobs.append(knob)
	_paid = _label(1507, 695, "", 18, LABEL)
	_bind_controls()
	_rect(1507, 740, 320, 1, EDGE)
	_label(1507, 765, "表面贡献", 25)
	_label(1657, 771, "C  白模    V  分色", 19, LABEL)
	for i in 3:
		var y := 825 + i*54
		_label(1507, y, ["体积", "扫掠", "水深"][i], 21)
		_rect(1577, y+12, 182, 6, EDGE)
		_ratios.append(_rect(1577, y+12, 0., 6, PALETTE[i]))
		_shares.append(_label(1774, y, "", 19, PALETTE[i]))
	_rect(56, 873, 1366, 155, Color("0c1928ce"))
	_lot = _label(70, 891, "", 23)
	_source = _label(748, 891, "", 21, LABEL)
	_residue = _label(947, 891, "", 21, PALETTE[0])
	_readout = _label(379, 891, "", 22, LABEL)
	_label(1133, 891, "左拖  移场    右拖  环视    Z  近看", 17, LABEL)
	_rect(70, 938, 1310, 1, EDGE)
	_label(70, 962, "T  肩视    I  单件    E  供水    X  流速    U  气泡    1 / 2 / 4  牵分    F  撤力    R  收回    P  暂停    L  换量重开    退格  重开    F10  返回", 19, LABEL)
	_status()


func _exchange_program(phase_only := false) -> String:
	if bench.medium == "metal": return "anneal"
	if phase_only or bench.growing: return "reclaim" if bench.creating else ("reclaim_rain" if bench.weather else "reclaim_pool")
	return "temper_created" if bench.creating else ("temper_weather" if bench.weather else "temper")


func _select(key: String) -> void:
	if key == "reform" and bench.creating: key = "reform_created"
	if key == "reform" and bench.weather: key = "reform_weather"
	if bench.input_lot(key) != bench.water.lot:
		var size := capacity_l
		if size == Bench.REFERENCE_L and bench.input_lot(key) != Bench.LOT:
			size = 8. if bench.input_lot(key) == Bench.LAB.data.weather.source.lot else 64.
		_restart(size, key)
		_reset_view()
		_place_camera()
		return
	if key != bench.program or not bench.runner.running:
		var previous := bench.outlet_id
		var was_distributed := bench.distributed
		if not bench.cast(key):
			_status()
			return
		if bench.water.phase: _attach_phases()
		if bench.power <= 0.: bench.power = _saved_power
		if previous != bench.outlet_id or was_distributed != bench.distributed:
			if _solo >= RIM:
				_solo = 0
				_inspect_finish()
			_point_drag = false
			if was_distributed != bench.distributed: _reset_view()
		if bench.free_study and bench.can_draw(): _resume_program = key
	_bind_controls()
	_status()


func _bind_controls() -> void:
	_changing = true
	if bench.program == "study":
		_fields = []
		for rule in bench.study_rules: _fields.append("/" + rule)
		while _fields.size() < 4: _fields.append("")
	else:
		_fields = COLUMNS["reform" if bench.program in ["reform_created","reform_weather"] else bench.program].duplicate()
	_fields.append_array(["tilt", "power"])
	for i in _programs.size():
		var active: bool = SETS[i] == bench.program or (SETS[i] == "reform" and bench.program in ["reform_created","reform_weather"])
		_programs[i].add_theme_color_override("font_color", PALETTE[0] if active else LABEL)
		_programs[i].flat = not active
	for i in _fields.size():
		var key: String = _fields[i]
		var knob := _knobs[i]
		for item in [_titles[i], _keys[i], _values[i], knob]:
			item.visible = not key.is_empty()
		if key.is_empty(): continue
		if key.begins_with("/"):
			var raw := key.substr(1)
			_titles[i].text = raw if raw.length() <= 15 else raw.left(14) + "…"
			_titles[i].tooltip_text = raw
			_keys[i].text = _study_key(raw)
		else:
			_titles[i].text = CONTROLS[key][0]
			_titles[i].tooltip_text = ""
			_keys[i].text = CONTROLS[key][1]
		knob.min_value = -70. if i == 4 else (-1. if key == "bias" else 0.)
		knob.max_value = 70. if i == 4 else 1.
		knob.step = 1. if i == 4 else .01
		knob.value = bench.controls.get(key, {"tilt":rad_to_deg(tilt),"bias":bench.bias,"power":bench.power}.get(key,0.))
		_values[i].text = ("%d°" % roundi(knob.value)) if i == 4 else ("%.2f" % knob.value)
	_changing = false


func _change(v: float, i: int) -> void:
	if _changing: return
	_values[i].text = ("%d°" % roundi(v)) if i == 4 else ("%.2f" % v)
	var key: String = _fields[i]
	match key:
		"bias": bench.bias = v
		"tilt":
			tilt = deg_to_rad(v)
			bench.focus.basis = Basis(Vector3.BACK, tilt)
		"power":
			if v <= 0. and bench.runner.running:
				bench.runner.request_release()
			elif v > 0. and bench.power <= 0.:
				bench.cast(bench.program)
			bench.power = v
		_: bench.control(key, v)


func _study_key(rule: String) -> String:
	for mechanism in study.data.scope[rule].mechanisms:
		if Bench.Admission.SUPPLIES.has(mechanism): return "E"
		if mechanism == "exchange_heat" and bench._thermal.has(rule):
			return "Q" if bench._thermal[rule].direction == "extract" else "⇧Q"
		if mechanism == "counter_gravity": return "G"
		if mechanism == "normal_boundary": return "B"
		if mechanism == "guide_velocity": return "J"
	return ""


func _toggle(key: String) -> void:
	var i := _fields.find(key)
	if bench.program == "study" and CONTROLS.has(key):
		for j in bench.study_rules.size():
			if _study_key(bench.study_rules[j]) == CONTROLS[key][1]:
				i = j
				break
	if i >= 0:
		_knobs[i].value = 1. if is_zero_approx(_knobs[i].value) else 0.


func _aim(at: Vector2) -> void:
	var p = _aim_plane.intersects_ray(camera.project_ray_origin(at), camera.project_ray_normal(at))
	if p is Vector3:
		if is_instance_valid(_probe_drag):
			_probe_drag.global_position = p
			return
		if _point_drag:
			_desired = p
			return
		bench.center = p.clamp(Vector3(-2.4, 0., -1.35), Vector3(1.6, 2.35, 1.35))


# A release over a slider may never reach _unhandled_input.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drag = false
			_probe_drag = null
			_point_drag = false
		if event.button_index == MOUSE_BUTTON_RIGHT: _orbit = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_drag = event.pressed
				if _drag:
					_orbit = false
					var face := camera.global_basis.z
					if event.shift_pressed:
						face = Vector3.UP
					elif absf(face.y) < .88:
						face = face.slide(Vector3.UP).normalized()
					_point_drag = bench.outlet_id == "mobile" and event.alt_pressed
					if bench.water.phase and not _point_drag:
						_probe_drag = bench.sink if event.ctrl_pressed else (bench.heater if event.alt_pressed else null)
					var pivot: Vector3 = $Mobile.global_position if _point_drag else bench.center
					if is_instance_valid(_probe_drag): pivot = _probe_drag.global_position
					_aim_plane = Plane(face,pivot)
					_aim(event.position)
			MOUSE_BUTTON_RIGHT: _orbit = event.pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					if event.alt_pressed and bench.outlet_id == "mobile":
						var sign_turn := -1. if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1.
						_mouth_angle = clampf(_mouth_angle + sign_turn * .12 * event.factor, -1.36, 1.36)
						return
					var zoom := 1.1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1./1.1
					if _close:
						_distance = clampf(_distance*zoom, .62, 5.)
						_place_camera()
					elif in_gallery: gallery.distance = clampf(gallery.distance*zoom, .55, 4.2)
					else: camera.size = clampf(camera.size*zoom, 1.55, 9.)
	elif event is InputEventMouseMotion:
		if _orbit:
			if in_gallery:
				gallery.yaw = clampf(gallery.yaw-event.relative.x*.005,-1.46,1.46)
				gallery.pitch = clampf(gallery.pitch+event.relative.y*.005,-.53,1.28)
			else:
				yaw -= event.relative.x * .006
				pitch = clampf(pitch + event.relative.y * .006, .04, 1.46)
			_place_camera()
		if _drag: _aim(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_L and bench.water.phase and not paused:
			if bench.hand_over() and not bench.water.custody: _select(_exchange_program(true))
			_status()
			return
		if bench.water.custody and code not in [KEY_H,KEY_X,KEY_C,KEY_I,KEY_Z,KEY_T,KEY_F10]:
			return
		if in_gallery and code in [KEY_A,KEY_D,KEY_SPACE]:
			return
		match code:
			KEY_Z:
				_close = not _close
				if _close:
					if bench.distributed and _distance == 1.: _distance = 1.87
					_resume_size = camera.size
					_tracked_center = bench.center
					_framing = 1.
				else:
					camera.size = _resume_size
				_place_camera()
			KEY_T:
				if _solo in [5,9]: _solo = 0
				_show_gallery(not in_gallery)
			KEY_N:
				if event.shift_pressed: _flecks = not _flecks
				else: _optics = not _optics
			KEY_I:
				# Stage light needs a shaded receiver. The bare diagnostic bed is unlit.
				var menu := [0,1,2,3,4]
				if not bench.free_study and in_gallery: menu.append(5)
				if bench.creating and not bench.distributed:
					menu.append_array([6,7,8])
					if in_gallery: menu.append(9)
				if bench.distributed or _cloud.count:
					menu.append_array([10,11,12])
				if bench.water.phase: menu.append_array([13,14])
				_solo = menu[(menu.find(_solo)+1) % menu.size()]
				_project(_floor, _liquid_active and _solo < 2)
				if gallery: _project(gallery.receiver, _liquid_active and _solo < 2)
			KEY_E:
				if not bench.can_draw(): return
				bench.tap_open = not bench.tap_open and bench.water.active_mg() < bench.capacity_mg and (bench.free_study or bench.remaining_mg() > 0)
			KEY_SLASH:
				cover_installed = not cover_installed
				_restart(capacity_l)
				return
			KEY_L, KEY_BACKSPACE:
				var amount := capacity_l
				if code == KEY_L:
					amount = VOLUMES[(VOLUMES.find(capacity_l)+1) % VOLUMES.size()]
				_restart(amount)
				return
			KEY_COMMA:
				_air_density = .25 if _air_density == 1. else (0. if _air_density > 0. else 1.)
				for atom in $Air.get_children(): atom.set_density(_air_density)
			KEY_Q:
				var name_key := bench.thermal_knob(event.shift_pressed)
				if bench.program == "study":
					if name_key.is_empty(): return
					if not bench.runner.running: _select("study")
				elif name_key.is_empty() or not bench.runner.running:
					_select(_exchange_program())
					name_key = bench.thermal_knob(event.shift_pressed)
				var knob := _fields.find(name_key)
				if knob < 0: return
				_knobs[knob].value = bench.thermal_opening(name_key,event.shift_pressed) if not bench.controls[name_key] else 0.
			KEY_ENTER:
				if bench.water.phase:
					if event.shift_pressed: bench.heater.position = bench.center
					else: bench.sink.position = bench.center
			KEY_EQUAL: _select(_exchange_program(event.shift_pressed))
			KEY_MINUS:
				if not bench.free_study: _select("track")
			KEY_PERIOD: _select(start_program if bench.input_lot(start_program)==bench.water.lot else ("chill_spring" if bench.creating else ("chill_rain" if bench.weather else "chill")))
			KEY_M: _select("receive")
			KEY_O: _select("gather_fall" if event.shift_pressed else "fall")
			KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
				rain_mm_h = clampf(rain_mm_h + (-24. if code == KEY_BRACKETLEFT else 24.), 0., 600.)
				if bench.weather: bench.weather.rate_mm_h = rain_mm_h
			KEY_9: _select("jet")
			KEY_Y: _select("spring")
			KEY_K: bench.fields_enabled = not bench.fields_enabled
			KEY_0:
				if study: _select("study")
			KEY_5, KEY_6, KEY_7, KEY_8:
				if event.shift_pressed and start_program in FRONTS:
					_restart(capacity_l,FRONTS[code-KEY_5])
				else: _select(SETS[code-KEY_5])
			KEY_G: _toggle("lift")
			KEY_B: _toggle("boundary")
			KEY_J: _toggle("drain" if bench.has_command("drain") else "guide")
			KEY_3:
				if _fields.has("bias"):
					_knobs[_fields.find("bias")].value = -bench.bias if not is_zero_approx(bench.bias) else .76
				elif bench.can_draw(): bench.bias = -bench.bias
			KEY_1, KEY_2, KEY_4:
				_select("reform")
				_toggle({KEY_1:"extend",KEY_2:"compress",KEY_4:"divide"}[code])
			KEY_A: _knobs[4].value -= 10.
			KEY_D: _knobs[4].value += 10.
			KEY_SPACE, KEY_F:
				if bench.power > 0.:
					_saved_power = bench.power
					_knobs[5].value = 0.
				else:
					_knobs[5].value = _saved_power
			KEY_U:
				_air_view = (_air_view + 1) % FINISH.size()
				section = false
				diagnostic = false
				clay = false
				skin.set_clay(false)
				$Pool.set_clay(false)
				skin.paint.set_shader_parameter("section", false)
				skin.paint.set_shader_parameter("contributions", false)
				skin.paint.set_shader_parameter("air_view", _air_view)
			KEY_X:
				section = not section
				skin.paint.set_shader_parameter("section", section)
			KEY_V:
				section = false
				skin.paint.set_shader_parameter("section", false)
				diagnostic = not diagnostic
				skin.paint.set_shader_parameter("contributions", diagnostic)
			KEY_C:
				section = false
				skin.paint.set_shader_parameter("section", false)
				clay = diagnostic or not clay
				diagnostic = false
				skin.paint.set_shader_parameter("contributions", false)
				skin.set_clay(clay)
				$Pool.set_clay(clay)
			KEY_RIGHT:
				if paused: _pending_steps += 10 if event.shift_pressed else 1
			KEY_P:
				_pending_steps = 0
				paused = not paused
				if gallery: _set_actor_clock()
			KEY_H:
				_ui_visible = not _ui_visible
				_guide.visible = in_gallery and _ui_visible
				hud.visible = not in_gallery and _ui_visible
			KEY_R:
				for key in bench.controls:
					bench.control(key, 0. if key in ["extend","compress","divide","cold","heat"] else 1.)
				bench.fields_enabled = true
				if bench.free_study:
					_select(_resume_program if bench.program in ["reform_created","reform_weather"] else bench.program)
					bench.collector.position = Vector3(0.,1.65,0.)
				else:
					_select("contain")
				_knobs[4].value = 0.
				_knobs[5].value = 1.
				bench.sink.position = initial_cold_site
				bench.heater.position = initial_hot_site
				bench.center = initial_focus
				_mouth_angle = 0.
				_desired = _rest.origin
				_reset_view()
			KEY_F10: get_tree().change_scene_to_file("res://art_lab/atomic_studio/IceAtomStudio.tscn")
		if code in [KEY_T,KEY_I,KEY_C,KEY_V,KEY_X,KEY_U]:
			_inspect_finish()
			_place_camera()
		_status()
