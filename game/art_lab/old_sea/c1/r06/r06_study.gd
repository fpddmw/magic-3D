extends "res://art_lab/old_sea/c1/female_head_study.gd"
## Free orbit holds the head still. The turntable instead holds the camera and lights still.
## All shapes come from the authored glTFs. The second one is only the r05 blank pair.

const IRIS := 1
const ARCH := 2
const LASH := 4
const LOCKS := 8
const COMPLETE := IRIS | ARCH | LASH | LOCKS
const POSES := [
	# Label, yaw, pitch, focus height, vertical span, roll, depth, lens and optional horizontal offset (mm).
	["近景", 21.0, -4.5, -13, 332, 0.0, -3, 90.0],
	["正面", 0.0, 0.0, -12, 333, 0.0, -1, 90.0],
	["右斜侧", 26.0, -3.0, -16, 342, 0.0, -9, 94.0],
	["左斜侧", -31.0, 3.0, -16, 342, 0.0, -9, 94.0],
	["右侧", 90.0, 0.0, -16, 351, 0.0, -10, 92.0],
	["左侧", -90.0, 0.0, -16, 351, 0.0, -10, 92.0],
	["背面", 180.0, 0.0, -74, 455, 0.0, -6, 92.0],
	["近似原画", 7.63, -18.07, -24, 358, 5.54, 0, 91.66],
	["俯看分缝", -5.0, 66.0, 0, 340, 0.0, -4, 102.0],
	["眉眼", 0.0, 0.0, 2, 142, 0.0, 70, 110.0],
	["全貌", 0.0, 0.0, -75, 474, 0.0, 0, 92.0],
	["眼部特写", 0.0, 0.0, 3, 64, 0.0, 72, 110.0, -32],
	["后编特写", 177.0, 6.0, 10, 263, 0.0, -100, 106.0, 1],
]
const LIGHT_LABELS := ["参考光", "柔光", "顶光", "侧掠光"]
const PARTS := {"Globe": IRIS, "Arch": ARCH, "Upper": LASH, "Lower": LASH, "Hair": LOCKS}
# The same independent meshes used in the studio. No intermediate head duplicates.
const HAIR_LEVELS := ["发际", "额顶与双鬓", "编发与松结", "后颈长卷", "肩前长卷", "转折与发缘", "表面细股", "松卷", "全部发束"]
const FINE_LOCKS := 6
const HAIR_ORDER := {
	"Under": 0, "Crest": 1, "Forelock": 1, "Temples": 1,
	"Braid": 2, "Knot": 2, "Sweeps": 2,
	"Nape": 3, "Rapids": 3, "Cascade": 4,
	"Silk": 5, "Turn": 5, "Rim": 5, "Part": 5, "Current": 5, "Whorl": 5,
	"Relief": FINE_LOCKS, "Spill": FINE_LOCKS,
	"Strays": 7, "Arcs": 7, "Drift": 7, "Zephyr": 8,
}
const SPEED := 18.0
var hair_step := HAIR_LEVELS.size() - 1
var layers := COMPLETE
var previous := COMPLETE
var monochrome := false
var light_index := 0
var orthographic := false
var orbit := 0.0
var turn := 0.0
var focus := Vector3.ZERO
var pose_id := 0
var _pieces: Array[MeshInstance3D] = []
var _menu: Dictionary = {}
var _typeface := SystemFont.new()
var _angle := Label.new()


func _ready() -> void:
	for part in model.find_children("*", "MeshInstance3D", true, false):
		_pieces.append(part as MeshInstance3D)
	super()
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)


func reset_view() -> void:
	layers = COMPLETE
	previous = COMPLETE
	hair_step = HAIR_LEVELS.size() - 1
	monochrome = false
	orthographic = false
	light_index = 0
	preset(0)
	refresh_study()


func preset(index: int) -> void:
	var p: Array = POSES[index]
	pose_id = index
	spinning = false
	orbit = p[1]
	elevation = p[2]
	var dx := float(p[8]) if p.size() > 8 else 0.0
	focus = Vector3(dx, float(p[3]), float(p[6])) * 0.001
	span = float(p[4]) * 0.001
	roll = p[5]
	turn = 0.0
	model.rotation = Vector3.ZERO
	camera.fov = rad_to_deg(2.0 * atan(12.0 / float(p[7])))
	_place()
	_labels()


func _place() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE
	camera.size = span
	var distance := span * 0.5 / tan(deg_to_rad(camera.fov * 0.5))
	if orthographic:
		distance = maxf(0.75, distance)
	var offset := Vector3.BACK.rotated(Vector3.LEFT, deg_to_rad(elevation))
	# Start from a unit basis each time. look_at() preserves any accumulated scale.
	var eye := focus + offset.rotated(Vector3.UP, deg_to_rad(-orbit)) * distance
	camera.transform = Transform3D(Basis.IDENTITY, eye)
	camera.look_at(focus)
	camera.rotate_object_local(Vector3.BACK, deg_to_rad(roll))
	_read_angles()


func _process(delta: float) -> void:
	if spinning:
		turn = wrapf(turn + SPEED * delta, -180.0, 180.0)
		model.rotation.y = deg_to_rad(turn)
		_read_angles()


func _orbit_by(dx: float, dy: float) -> void:
	spinning = false
	pose_id = -1
	orbit = wrapf(orbit + dx, -180.0, 180.0)
	elevation = clampf(elevation + dy, -89.5, 89.5)
	_place()
	_labels()


func _pan_by(motion: Vector2) -> void:
	var scale_per_pixel := span / get_viewport().get_visible_rect().size.y
	var movement := camera.basis.y * motion.y - camera.basis.x * motion.x
	focus = (focus + movement * scale_per_pixel).limit_length(0.41)
	pose_id = -1
	_place()
	_labels()


func _zoom(factor: float) -> void:
	span = clampf(span * factor, 0.06, 0.78)
	pose_id = -1
	_place()
	_labels()


func refresh_study() -> void:
	$Model/OriginalEyes.visible = not (layers & IRIS)
	for part in _pieces:
		var tag := String(part.name).get_slice("_", 1)
		if part.get_parent() == $Model/OriginalEyes:
			part.visible = not (layers & IRIS)
		elif tag == "Hair":
			var shape := String(part.name).get_slice("_", 2)
			var stage: int = HAIR_ORDER.get(shape, HAIR_LEVELS.size() - 1)
			part.visible = bool(layers & LOCKS) and stage <= hair_step
		else:
			part.visible = not PARTS.has(tag) or bool(layers & int(PARTS[tag]))
		part.material_override = clay if monochrome else null
	_light()
	_labels()


func _light() -> void:
	# The four rigs stay in world space. Neither material nor light follows the viewer.
	var key: SpotLight3D = $Key
	var fill: SpotLight3D = $Fill
	var sky: SpotLight3D = $Sky
	var edge: SpotLight3D = $Edge
	var west: SpotLight3D = $West
	var env: Environment = $Studio.environment
	var soft := light_index == 1
	var hard := light_index >= 2
	# The glint is an actual reflection. A broad fill loosens the second
	# shadow under the jaw without placing a second dot over the pupil.
	key.position = Vector3(-0.393, 0.482, 0.574)
	if light_index == 2:
		key.position = Vector3(0.015, 0.63, 0.098)
	elif light_index == 3:
		key.position = Vector3(-0.62, 0.09, 0.12)
	for source: SpotLight3D in [key, fill, sky, edge, west]:
		source.basis = Basis.IDENTITY
		source.look_at(Vector3(0, -0.042, 0))
	key.light_energy = [1.485, 0.96, 0.98, 0.98][light_index]
	key.light_size = [0.018, 0.045, 0.031, 0.024][light_index]
	key.shadow_blur = [0.491, 0.72, 0.63, 0.63][light_index]
	key.light_specular = 0.24 if hard else (0.02 if soft else 0.045)
	fill.light_energy = [0.493, 0.72, 0.068, 0.068][light_index]
	sky.light_energy = [0.204, 0.26, 0.0, 0.0][light_index]
	edge.light_energy = [1.83, 1.35, 0.092, 0.092][light_index]
	west.visible = not hard
	env.ambient_light_energy = 0.105 if hard else (0.32 if soft else 0.195)


func _activate(key: int) -> void:
	if key >= KEY_0 and key <= KEY_9:
		preset(key - KEY_0)
		return
	match key:
		KEY_SPACE:
			spinning = not spinning
			pose_id = -1
		KEY_F: preset(10)
		KEY_Z: preset(11)
		KEY_X: preset(12)
		KEY_E: layers ^= IRIS
		KEY_A: layers ^= ARCH
		KEY_T: layers ^= LASH
		KEY_B: layers ^= LOCKS
		KEY_D:
			var showing := bool(layers & LOCKS) and hair_step >= FINE_LOCKS
			hair_step = FINE_LOCKS - 1 if showing else HAIR_LEVELS.size() - 1
			layers |= LOCKS
		KEY_V:
			var last := HAIR_LEVELS.size() - 1
			hair_step = last - 1 if layers & LOCKS and hair_step == last else last
			layers |= LOCKS
		KEY_K:
			hair_step = wrapi(hair_step + 1, 0, HAIR_LEVELS.size()) if layers & LOCKS else 0
			layers |= LOCKS
		KEY_M: monochrome = not monochrome
		KEY_L: light_index = (light_index + 1) % LIGHT_LABELS.size()
		KEY_P:
			orthographic = not orthographic
			_place()
		KEY_C:
			if layers:
				previous = layers
				layers = 0
			else:
				layers = previous
		KEY_H: guide.visible = not guide.visible
		KEY_R: reset_view()
		KEY_LEFT: _orbit_by(-5, 0)
		KEY_RIGHT: _orbit_by(5, 0)
		KEY_UP: _orbit_by(0, 5)
		KEY_DOWN: _orbit_by(0, -5)
		KEY_ESCAPE: get_tree().quit()
		_: return
	refresh_study()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var rate := 0.07 if event.shift_pressed else 0.21
			_orbit_by(event.relative.x * rate, event.relative.y * rate)
		elif event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			_pan_by(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		var clicks: float = event.factor if event.factor > 0.0 else 1.0
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom(pow(0.91, clicks))
			MOUSE_BUTTON_WHEEL_DOWN: _zoom(pow(0.91, -clicks))
			MOUSE_BUTTON_LEFT:
				if event.double_click:
					preset(0)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / maxf(event.factor, 0.1))
	elif event is InputEventPanGesture:
		_pan_by(event.delta * -8.0)
	elif event is InputEventKey and event.pressed:
		if not event.echo or event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			_activate(event.keycode)


const PALE := Color("eee9da")
const SILVER := Color("b0c2c7")
const GOLD := Color("eac898")


func _text(node: Label, words: String, at: Vector2, size: int, ink: Color, right := false) -> Label:
	node.text = words
	node.position = at
	node.add_theme_font_override("font", _typeface)
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", ink)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if right:
		node.custom_minimum_size.x = 306
		node.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	guide.add_child(node)
	return node


func _rule(at: Vector2, width: int) -> void:
	var line := ColorRect.new()
	line.position = at
	line.size = Vector2(width, 1)
	line.color = Color(SILVER, 0.24)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.add_child(line)


func _action(key: int, key_text: String, title: String, x: int, y: int) -> void:
	var button := Button.new()
	button.position = Vector2(x, y)
	button.size = Vector2(231, 44)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(_activate.bind(key))
	var flat := StyleBoxEmpty.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(PALE, 0.085)
	paper.set_corner_radius_all(5)
	button.add_theme_stylebox_override("normal", flat)
	button.add_theme_stylebox_override("hover", paper)
	button.add_theme_stylebox_override("pressed", paper)
	guide.add_child(button)
	var shortcut := _text(Label.new(), key_text, Vector2(13, 8), 19, GOLD)
	var nameplate := _text(Label.new(), title, Vector2(69, 6), 22, SILVER)
	shortcut.reparent(button, false)
	nameplate.reparent(button, false)
	_menu[key] = [button, nameplate, shortcut, flat, paper]


func _margin_ink() -> void:
	# At eye distance the temples can sit directly behind the controls.
	# Keep both margins legible and leave the centre of the viewport untouched.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.698, 0.87, 1.0])
	ramp.colors = PackedColorArray([
		Color("2b353bf2"), Color("2b353bdb"), Color("2b353b8f"), Color("2b353b00")
	])
	var tint := GradientTexture1D.new()
	tint.width = 380
	tint.gradient = ramp
	for right in [false, true]:
		var margin := TextureRect.new()
		margin.texture = tint
		margin.size = Vector2(380, 1080)
		margin.position.x = 1540 if right else 0
		margin.flip_h = right
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		guide.add_child(margin)


func _make_guide() -> void:
	_margin_ink()
	_typeface.font_names = PackedStringArray(["PingFang SC", "Source Han Sans SC", "Microsoft YaHei", "Noto Sans CJK SC"])
	_text(Label.new(), "旧 海 之 下", Vector2(65, 55), 34, PALE)
	_text(Label.new(), "女法师  /  头部白模  06", Vector2(66, 115), 21, SILVER)
	_text(Label.new(), "观 察 位 置", Vector2(66, 230), 18, GOLD)
	_rule(Vector2(66, 267), 205)
	for i in 10:
		_action(KEY_0 + i, str(i), POSES[i][0], 53, 276 + i * 48)
	_action(KEY_Z, "Z", POSES[11][0], 53, 756)
	_action(KEY_X, "X", POSES[12][0], 53, 804)
	_action(KEY_F, "F", POSES[10][0], 53, 852)
	_text(Label.new(), "造 型 分 层", Vector2(1630, 230), 18, GOLD)
	_rule(Vector2(1630, 267), 215)
	_action(KEY_E, "E", "眼球与虹膜", 1617, 276)
	_action(KEY_A, "A", "眉毛", 1617, 324)
	_action(KEY_T, "T", "睫毛", 1617, 372)
	_action(KEY_B, "B", "发型", 1617, 420)
	_action(KEY_D, "D", "细股与散发", 1617, 468)
	_action(KEY_V, "V", "外缘散丝", 1617, 516)
	_action(KEY_K, "K", "", 1617, 564)
	_action(KEY_C, "C", "撤到素模", 1617, 612)
	_action(KEY_M, "M", "统一白泥", 1617, 660)
	_text(Label.new(), "光 线 与 镜 头", Vector2(1630, 721), 18, GOLD)
	_rule(Vector2(1630, 756), 215)
	_action(KEY_L, "L", "", 1617, 766)
	_action(KEY_P, "P", "", 1617, 818)
	_action(KEY_SPACE, "空格", "", 1617, 870)
	_text(_angle, "", Vector2(1540, 60), 21, PALE, true)
	_text(_state, "", Vector2(1540, 101), 18, SILVER, true)
	_text(Label.new(), "左拖旋转　 右拖平移", Vector2(65, 922), 21, PALE)
	_text(Label.new(), "滚轮或双指捏合缩放", Vector2(65, 963), 19, SILVER)
	_text(Label.new(), "Shift 慢转　方向键微调 5°", Vector2(65, 1002), 18, SILVER)
	_text(Label.new(), "H   隐藏导览      R   复位", Vector2(1540, 962), 21, PALE, true)
	_text(Label.new(), "Esc   退出", Vector2(1540, 1002), 18, SILVER, true)


func _labels() -> void:
	if _menu.is_empty():
		return
	var value := {
		KEY_E: bool(layers & IRIS), KEY_A: bool(layers & ARCH),
		KEY_D: bool(layers & LOCKS) and hair_step >= FINE_LOCKS,
		KEY_V: bool(layers & LOCKS) and hair_step == HAIR_LEVELS.size() - 1,
		KEY_T: bool(layers & LASH), KEY_B: bool(layers & LOCKS),
		KEY_C: not layers, KEY_M: monochrome, KEY_SPACE: spinning,
		KEY_F: pose_id == 10, KEY_Z: pose_id == 11, KEY_X: pose_id == 12
	}
	_menu[KEY_K][1].text = "%s  ›" % HAIR_LEVELS[hair_step] if layers & LOCKS else "显示发束  ›"
	_menu[KEY_P][1].text = "正交" if orthographic else "透视"
	_menu[KEY_L][1].text = LIGHT_LABELS[light_index]
	_menu[KEY_C][1].text = "撤到素模" if layers else "恢复分层"
	_menu[KEY_M][1].text = "恢复灰阶" if monochrome else "统一白泥"
	_menu[KEY_SPACE][1].text = "暂停转台" if spinning else "连续转台"
	for code: int in _menu:
		var entry: Array = _menu[code]
		var lit: bool = value.get(code, pose_id >= 0 and code == KEY_0 + pose_id)
		entry[1].add_theme_color_override("font_color", PALE if lit else SILVER)
		entry[2].add_theme_color_override("font_color", GOLD if lit else SILVER)
		entry[0].add_theme_stylebox_override("normal", entry[4] if lit else entry[3])
	_read_angles()


func _read_angles() -> void:
	var azimuth := wrapf(orbit + turn, -180.0, 180.0)
	_angle.text = "水平 %3.1f°    俯仰 %3.1f°" % [azimuth, elevation]
	_state.text = "%s     /     %s" % [LIGHT_LABELS[light_index], "正交" if orthographic else "透视"]

