extends Node3D
## Standalone clay study. The turntable moves under fixed lights.

@export var clay: StandardMaterial3D
@onready var model: Node3D = $Model
@onready var camera: Camera3D = $Camera3D
@onready var guide: CanvasLayer = $Guide

var elevation := -6.5
var roll := 0.0
var height := -0.043
var span := 0.399
var horizontal := 0.0
var spinning := false
var hair := true
var expression := true
var reference_light := true
var _state := Label.new()


func _ready() -> void:
	# Keep fine contact shadows through the full turn, in this viewer only.
	var viewport := get_viewport()
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.positional_shadow_atlas_size = 4096
	viewport.positional_shadow_atlas_16_bits = false
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
	for quadrant in 3:
		viewport.set_positional_shadow_atlas_quadrant_subdiv(quadrant, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)
	viewport.set_positional_shadow_atlas_quadrant_subdiv(3, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4)
	for lamp: SpotLight3D in [$Fill, $Edge, $West, $Sky]:
		lamp.look_at(Vector3(0, -0.037, 0))
	_make_guide()
	reset_view()


func _exit_tree() -> void:
	RenderingServer.positional_soft_shadow_filter_set_quality(
		ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality")
	)


func _process(delta: float) -> void:
	if spinning:
		model.rotate_y(deg_to_rad(24.0) * delta)


func reset_view() -> void:
	hair = true
	expression = true
	reference_light = true
	horizontal = 0.0
	set_view(21.0, -6.5, -0.043, 0.399)
	refresh_study()


func set_view(turn: float, pitch := 0.0, center := -0.048, extent := 0.422, tilt := 0.0) -> void:
	spinning = false
	model.rotation_degrees.y = turn
	elevation = clampf(pitch, -75.0, 75.0)
	height = clampf(center, -0.2, 0.11)
	span = clampf(extent, 0.095, 0.52)
	roll = tilt
	var focus := Vector3.UP * height
	var distance := span * 0.5 / tan(deg_to_rad(camera.fov * 0.5))
	camera.position = focus + Vector3.BACK.rotated(Vector3.LEFT, deg_to_rad(elevation)) * distance
	camera.look_at(focus)
	camera.rotate_object_local(Vector3.BACK, deg_to_rad(roll))
	camera.position += camera.basis.x * horizontal


func refresh_study() -> void:
	for part in model.get_children():
		if part is MeshInstance3D:
			var tag := String(part.name).get_slice("_", 0)
			if tag == "Hair":
				part.visible = hair
			elif tag in ["Brows", "Gaze", "Lids"]:
				part.visible = expression
			else:
				part.material_override = null if expression else clay
	$Key.light_energy = 0.72 if reference_light else 0.65
	$Key.position = Vector3(-0.225, 0.423, 0.56) if reference_light else Vector3(-0.17, 0.32, 0.63)
	$Key.look_at(Vector3(0, -0.037, 0))
	$Fill.light_energy = 0.153 if reference_light else 0.132
	$Edge.visible = reference_light
	$West.visible = reference_light
	$Sky.visible = reference_light
	$Studio.environment.ambient_light_energy = 0.16 if reference_light else 0.39
	_state.text = "%s    /    %s    /    %s" % [
		"发束" if hair else "去发",
		"眉睫与虹膜" if expression else "素眼",
		"参考光" if reference_light else "柔光",
	]


func _unhandled_input(event: InputEvent) -> void:
	var turn := model.rotation_degrees.y
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			set_view(turn + event.relative.x * 0.23, elevation + event.relative.y * 0.17, height, span, roll)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			var scale_per_pixel := span / camera.get_viewport().get_visible_rect().size.y
			horizontal = clampf(horizontal - event.relative.x * scale_per_pixel, -0.17, 0.17)
			set_view(turn, elevation, height + event.relative.y * scale_per_pixel, span, roll)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_view(turn, elevation, height, span * 0.91, roll)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_view(turn, elevation, height, span / 0.91, roll)
	elif event is InputEventMagnifyGesture:
		set_view(turn, elevation, height, span / maxf(event.factor, 0.1), roll)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			horizontal = 0.0
		match event.keycode:
			KEY_1: set_view(0.0)
			KEY_2: set_view(40.0)
			KEY_3: set_view(-40.0)
			KEY_4: set_view(90.0)
			KEY_5: set_view(180.0)
			KEY_6: set_view(7.63, -18.07, -0.021, 0.278, 5.54)
			KEY_SPACE: spinning = not spinning
			KEY_B: hair = not hair
			KEY_E: expression = not expression
			KEY_C:
				hair = not (hair or expression)
				expression = hair
			KEY_L: reference_light = not reference_light
			KEY_H: guide.visible = not guide.visible
			KEY_R: reset_view()
			KEY_ESCAPE: get_tree().quit()
			_: return
		refresh_study()


func _make_guide() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["PingFang SC", "Noto Sans CJK SC", "Microsoft YaHei"])
	var title := Label.new()
	title.text = "旧海之下     /     C1     女性头部"
	title.position = Vector2(56, 50)
	_state.position = Vector2(56, 96)
	var keys := Label.new()
	var actions := Label.new()
	keys.position = Vector2(56, 765)
	actions.position = Vector2(255, 765)
	keys.text = "\n".join([
		"左拖旋转   ·   右拖平移   ·   滚轮或双指缩放",
		"1 – 5    正面、左右斜侧、侧面、背面",
		"6        仰视近景",
		"C        素模",
		"B        发束",
		"R        复位",
	])
	actions.text = "\n".join([
		"", "", "空格    转台", "L         换光", "E         眉睫与虹膜", "H         隐藏提示",
	])
	for label: Label in [title, _state, keys, actions]:
		label.add_theme_constant_override("line_spacing", 12)
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 26 if label == title else 20)
		label.modulate = Color("efe4ce") if label == title else Color("c9d0d6")
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		guide.add_child(label)
