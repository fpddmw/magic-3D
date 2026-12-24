extends Node3D
## Isolated, changeable inputs for the two optical atoms. Nothing here
## interprets a route, chooses an effect by spell or runs a presentation clock.
const Sheet = preload("res://art_kit/A_carriers/optical/LightSheet.tscn")
const Branch = preload("res://art_kit/A_carriers/optical/Branch.tscn")
const Profiles := [preload("res://art_kit/B_media/optical/round.png"),
		preload("res://art_kit/B_media/optical/edge.png")]
const Hall = preload("res://world_law/hall_world.gd")
const Proxy = preload("res://world_law/proxies/optical_proxy.gd")
const Rig = preload("res://art_lab/atomic_studio/hydric/structure_rig.gd")
const Ashlar = preload("res://art_kit/architecture/shoreline/kit_masonry/WallAshlar3m.tscn")
const Lancet = preload("res://art_kit/architecture/shoreline/kit_masonry/WallBlindLancet3m.tscn")
const Pillar = preload("res://art_kit/architecture/shoreline/kit_masonry/ColumnButtressShaft4m.tscn")
const Paver = preload("res://art_kit/architecture/shoreline/kit_waterworks/PaverFlagstoneTile3m.tscn")
const CENTRE := Vector3(0.,1.65,0.)
enum Subject { SHEET, FORK, ROCK, EMPTY, BOTH }
enum Finish { PURE_CLAY, GRAY, COLOR }
enum Angle { NEAR, SIDE, HIGH }

@export_enum("Light sheet","Branch","Stratum","Empty","Both") var subject := 0
@export_enum("Round","Edge") var profile := 0
@export_enum("PURE_CLAY","Values","Colour") var finish := 0
@export_enum("Near","Side","High") var angle := 0
@export var accents := true
@export var uniform_width := false
@export var plain_background := false
@export_range(-85.,85.) var tilt := -17.
@export_range(.1,3.5) var radius := 1.22
@export_range(.0,1.) var transmission := .34
@export_range(.0,1.) var strength := 1.
@export var reverse := false
@export_range(0.,1.8) var reach := 1.
@export_range(0.,1.8) var offshoot := 1.
@export_range(0.,128.) var opening := 52.
@export_range(-180.,180.) var roll := 0.
@export var stone_bands := false
@export var turned := false
const Rhythm = preload("res://art_kit/C_dynamics/CoilSnap.tres")
var _gesture := {}
var held := false
var _strike := false
var ink := Vector4.ZERO
var sheet := Sheet.instantiate()
var fork := Branch.instantiate()
var hall := Hall.new()
var _proxy: Proxy
var _sheet_state := []
var _fork_state := []
var _rig := Rig.new()
var _rock: MeshInstance3D
var _rock_rest: Transform3D
var _stone := Rig.STONE.duplicate() as ShaderMaterial


func _ready() -> void:
	add_child(hall)
	add_child(sheet)
	add_child(fork)
	add_child(_rig)
	_rock = _rig.specimen({"asset":"stratum","at":[0,1.65,0],"size":[2.82,1.94,2.05]})
	_rock_rest = _rock.transform
	_rock.material_override = _stone
	var c := _rock.mesh.get_aabb().get_center()
	_rock.set_instance_shader_parameter("source_centre",Vector4(c.x,c.y,c.z,1.))
	for x in [-6.,-3.,0.,3.,6.]:
		_prop(Ashlar if x == 0. else Lancet, Vector3(x-.54,0.,-1.82))
		for z in [0.,3.,6.]:
			_prop(Paver, Vector3(x,0.,z))
	for x in [-3.21,3.16]:
		_prop(Pillar,Vector3(x,0.,-1.26))
	var args := OS.get_cmdline_user_args()
	var index := args.find("--form-input")
	if index >= 0 and args.size() > index+1:
		var values = JSON.parse_string(FileAccess.get_file_as_string(args[index+1]))
		if values is Dictionary:
			for key in ["tilt","radius","reach","offshoot","opening","roll","reverse"]:
				if values.has(key): set(key,values[key])
	refresh()


func _prop(scene: PackedScene, at: Vector3, scale_by := 1.) -> void:
	var item := scene.instantiate() as Node3D
	item.position = at
	item.scale *= scale_by
	$Wall.add_child(item)


func _sheet_input() -> void:
	sheet.paint.set_shader_parameter("sweep",-4.92 if reverse else 4.92)
	var active := subject == Subject.SHEET or subject == Subject.BOTH
	var state := [tilt,radius,transmission,strength] if active else []
	# A visual toggle never issues a second receipt or replaces the sample.
	if _sheet_state == state: return
	if _proxy: _proxy.release()
	_sheet_state = state
	if active:
		_proxy = Proxy.new()
		_proxy.configure_world(hall,{"width_m":2.*radius, "speed_m_s":.01,
				"transmission":transmission, "light_level":strength},4.)
		var heading := Vector3.BACK.rotated(Vector3.UP,deg_to_rad(tilt))
		_proxy.attach(Transform3D(Basis.looking_at(heading,Vector3.UP),CENTRE))
		_proxy.begin("study",ChannelReceipt.TickQueue.new())
	sheet.observe(hall.optical.get("study",{}))


# Two explicit paths with one common junction. They are a drawing input,
# not an inference from the recipient list or the order of identifiers.
func _fork_input() -> void:
	fork.paint.set_shader_parameter("light_level",strength)
	var active := subject == Subject.FORK or subject == Subject.BOTH
	var geometry := [reach,offshoot,opening,roll] if active else []
	if _fork_state == geometry: return
	_fork_state = geometry
	var lines: Array[PackedVector3Array] = []
	var widths := PackedFloat32Array()
	if active:
		var joint := Vector3(.11,.085,.08)
		var frame := Transform3D(Basis(Vector3.BACK,deg_to_rad(roll)),CENTRE)
		var main := PackedVector3Array([Vector3(-2.26,-.93,-.28),Vector3(-1.49,-.59,-.12),
			Vector3(-.94,.09,.13),Vector3(-.64,.22,.18),Vector3(-.45,.074,.21),joint])
		if reach > 0.:
			for point in [Vector3(.41,.4,-.06),Vector3(.91,.63,-.3),
					Vector3(1.03,.52,-.32),Vector3(1.65,.76,-.28),Vector3(2.22,1.12,-.12)]:
				main.append(joint+point*reach)
		lines.append(frame*main)
		widths.append(.237)
		if offshoot > 0.:
			var tip := PackedVector3Array([joint])
			var bend := Basis(Vector3.BACK,deg_to_rad(44.-opening))
			for point in [Vector3(.47,.0,.04),Vector3(.68,-.39,.29),
					Vector3(1.32,-.56,.12),Vector3(1.49,-.79,.19)]:
				tip.append(joint+bend*point*offshoot)
			lines.append(frame*tip)
			widths.append(.134)
	if not fork.observe(lines,widths): push_error("Invalid directed branch input")


func refresh() -> void:
	$Wall.visible = not plain_background
	$Luminance.visible = finish != Finish.COLOR
	var eye := Vector3(.49,.32,5.74)
	if angle == Angle.SIDE: eye = Vector3(4.38,.93,3.08)
	if angle == Angle.HIGH: eye = Vector3(0.,sin(deg_to_rad(52.5)),cos(deg_to_rad(52.5)))*18.
	$View.look_at_from_position(CENTRE+eye,CENTRE)
	_sheet_input()
	_fork_input()
	for item in [sheet,fork]:
		item.set_clay(finish == Finish.PURE_CLAY)
		item.paint.set_shader_parameter("profile",Profiles[profile])
		item.paint.set_shader_parameter("uniform_width",uniform_width)
		item.paint.set_shader_parameter("accents",accents)
	_rock.visible = subject == Subject.ROCK
	_stone.set_shader_parameter("profile",Profiles[profile])
	_stone.set_shader_parameter("profile_bands",stone_bands)
	var rot := Vector3(.3,-.23,.067) if not turned else Vector3(-.42,2.41,-.13)
	_rock.basis = Basis.from_euler(rot)*_rock_rest.basis
	_rock.position = CENTRE+Basis.from_euler(rot)*(_rock_rest.origin-CENTRE)


func gesture(press: bool, cancel := false) -> void:
	if press and not held:
		_gesture = Rhythm.bind({"lease_id":sheet.get_instance_id(),"lease_generation":1})
	held = press
	_strike = not press and not cancel


func _physics_process(dt: float) -> void:
	if not _gesture: return
	if not sheet.visible or not hall.optical.has("study"):
		gesture(false,true)
		Rhythm.settle(_gesture)
		_gesture.clear()
		ink = Vector4.ZERO
	else:
		ink = Rhythm.sample(_gesture,dt,held,float(_strike),sheet.global_basis.y)
		_strike = false
	sheet.paint.set_shader_parameter("cadence",ink)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and event.keycode==KEY_SPACE:
		if held or event.pressed: gesture(event.pressed)
		return
	if event is InputEventKey and event.pressed and event.keycode==KEY_DELETE:
		gesture(false,true)
		return
	if not event is InputEventKey or not event.pressed: return
	match event.keycode:
		KEY_1: subject = Subject.SHEET
		KEY_2: subject = Subject.FORK
		KEY_3: subject = Subject.ROCK
		KEY_0: subject = Subject.EMPTY
		KEY_TAB: profile = 1-profile
		KEY_C: finish = (finish+1)%3
		KEY_V: angle = (angle+1)%3
		KEY_A: accents = not accents
		KEY_U: uniform_width = not uniform_width
		KEY_B: plain_background = not plain_background
		KEY_R: reverse = not reverse
		KEY_M: stone_bands = not stone_bands
		KEY_T: turned = not turned
		KEY_LEFT, KEY_RIGHT:
			var d := 1. if event.keycode == KEY_RIGHT else -1.
			if subject == Subject.SHEET: tilt = clampf(tilt+4.*d,-85.,85.)
			else: opening = clampf(opening+4.*d,0.,128.)
		KEY_DOWN, KEY_UP:
			var d := 1. if event.keycode == KEY_UP else -1.
			if subject == Subject.SHEET: radius = clampf(radius+.1*d,.1,3.5)
			else: offshoot = clampf(offshoot+.1*d,0.,1.8)
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			transmission = clampf(transmission+(.05 if event.keycode == KEY_BRACKETRIGHT else -.05),0.,1.)
		KEY_MINUS, KEY_EQUAL:
			strength = clampf(strength+(.05 if event.keycode == KEY_EQUAL else -.05),0.,1.)
		KEY_COMMA, KEY_PERIOD:
			reach = clampf(reach+(.1 if event.keycode == KEY_PERIOD else -.1),0.,1.8)
		KEY_Q, KEY_E: roll = wrapf(roll+(4. if event.keycode == KEY_E else -4.),-180.,180.)
		_: return
	refresh()
