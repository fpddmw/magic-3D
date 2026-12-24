extends Node3D
## C2 figure study. The clip supplies the pose, the rail supplies travel in
## metres. This viewer has no player controller and never enters the world.

const DISTANCE := 1.036
const GRIP_HEIGHT := 1.186
const ACTIONS := {&"Still": "站立", &"Stride": "迈步", &"Lift": "提杖"}
const FOCUS_BODY := 0
const FOCUS_PORTRAIT := 1
const FOCUS_HAND := 2
const FOCUS_STONE := 3
const FOCUS_FEET := 4

@export var clay: StandardMaterial3D
@onready var stand: Node3D = $Turntable
@onready var rail: MeshInstance3D = $Turntable/Track
@onready var body: Node3D = $Turntable/Traveller
@onready var staff: Node3D = $Turntable/Traveller/Staff
@onready var skeleton: Skeleton3D = $Turntable/Traveller/Model/Figure/Skeleton3D
@onready var player: AnimationPlayer = $Turntable/Traveller/Model/AnimationPlayer
@onready var camera: Camera3D = $Dolly/Camera3D
@onready var guide: CanvasLayer = $Guide

var clip: StringName = &"Still"
var paused := false
var spinning := false
var plain := false
var slow := false
var focus := FOCUS_BODY
var span := 1.95
var pitch := 2.0
var pan := Vector2.ZERO
var _state := Label.new()
var _grip: int
var _head: int
var _scale: ShaderMaterial


func _ready() -> void:
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_4X
	vp.positional_shadow_atlas_size = 4096
	vp.positional_shadow_atlas_16_bits = false
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	for quadrant in 4:
		vp.set_positional_shadow_atlas_quadrant_subdiv(quadrant, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)
	for light: SpotLight3D in [$Dolly/Key, $Dolly/Bounce, $Dolly/Sea, $Dolly/Sun]:
		light.look_at(Vector3.UP * 0.966)
	_scale = rail.get_active_material(0)
	_grip = skeleton.find_bone("StaffGrip")
	_head = skeleton.find_bone("Head")
	var socket := BoneAttachment3D.new()
	socket.name = "Wield"
	skeleton.add_child(socket)
	socket.bone_name = "StaffGrip"
	staff.reparent(socket, false)
	staff.position = Vector3.DOWN * GRIP_HEIGHT
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for action: StringName in ACTIONS:
		player.get_animation(action).loop_mode = Animation.LOOP_LINEAR
	_make_guide()
	reset_study()


func _exit_tree() -> void:
	RenderingServer.positional_soft_shadow_filter_set_quality(
		ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality")
	)


func reset_study() -> void:
	slow = false
	body.position = Vector3.ZERO
	rail.position = Vector3.ZERO
	set_clay(false)
	set_clip(&"Still", 0.0)
	set_view(13.0, 2.0, 1.94)


func set_clip(action: StringName, blend := 0.26) -> void:
	clip = action
	paused = false
	player.play(action, blend)
	player.seek(0.0, true)
	_scale.set_shader_parameter("walking", action == &"Stride")
	_refresh()


func set_view(yaw: float, elevation := 1.5, extent := 1.94, target := FOCUS_BODY) -> void:
	spinning = false
	stand.rotation_degrees.y = yaw
	pitch = elevation
	span = extent
	pan = Vector2.ZERO
	focus = target
	_frame()


func set_clay(enabled: bool) -> void:
	plain = enabled
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		part.material_override = clay if enabled else null
	_refresh()


func _process(delta: float) -> void:
	if spinning:
		stand.rotate_y(deg_to_rad(23.0 * delta))
	if not paused:
		var dt := delta * (0.25 if slow else 1.0)
		player.advance(dt)
		if clip == &"Stride":
			body.position.z += DISTANCE * dt / player.current_animation_length
	_frame()


func _frame() -> void:
	$Dolly.position = body.global_position
	# Reuse a finite inspection floor. Its markings repeat after two steps.
	rail.position.z = floorf(body.position.z / DISTANCE) * DISTANCE
	_scale.set_shader_parameter("advance", body.position.z - rail.position.z)
	var target := Vector3.UP * 0.878
	if focus == FOCUS_PORTRAIT:
		target = skeleton.get_bone_global_pose(_head) * Vector3(0, 0.014, 0.008)
	elif focus == FOCUS_FEET:
		target = Vector3(0, 0.255, 0)
	elif focus == FOCUS_HAND or focus == FOCUS_STONE:
		target = skeleton.get_bone_global_pose(_grip) * (Vector3.UP * (0.0 if focus == FOCUS_HAND else 0.26))
	target = stand.basis * target
	var dist := span * 0.5 / tan(deg_to_rad(camera.fov * 0.5))
	camera.position = target + Vector3.BACK.rotated(Vector3.LEFT, deg_to_rad(pitch)) * dist
	camera.position.y = maxf(camera.position.y, 0.026)
	camera.look_at($Dolly.global_position + target)
	camera.position += camera.basis.x * pan.x + camera.basis.y * pan.y


func _step(direction: float) -> void:
	paused = true
	var dt := direction / 60.0
	var length_s := player.current_animation_length
	player.seek(fposmod(player.current_animation_position + dt, length_s), true)
	if clip == &"Stride":
		body.position.z += dt * DISTANCE / length_s
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			spinning = false
			stand.rotate_y(deg_to_rad(event.relative.x * 0.22))
			pitch = clampf(pitch + event.relative.y * 0.165, -68.0, 78.0)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			pan += Vector2(-1.0, 1.0) * event.relative * span / get_viewport().get_visible_rect().size.y
			pan = pan.clamp(Vector2(-1, -1), Vector2(1, 1))
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			span = maxf(0.129, span * 0.904)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			span = minf(3.7, span / 0.904)
	elif event is InputEventMagnifyGesture:
		span = clampf(span / maxf(event.factor, 0.1), 0.129, 3.7)
	elif event is InputEventKey and event.pressed:
		if event.echo and event.keycode not in [KEY_LEFT, KEY_RIGHT]:
			return
		match event.keycode:
			KEY_1: set_view(0.0)
			KEY_2: set_view(43.0)
			KEY_3: set_view(-43.0)
			KEY_4: set_view(90.0)
			KEY_5: set_view(180.0, 4.0)
			KEY_6: set_view(22.0, -3.6, 0.55, FOCUS_PORTRAIT)
			KEY_7: set_view(-19.0, 11.0, 0.312, FOCUS_HAND)
			KEY_8: set_view(8.0, 0.0, 0.245, FOCUS_STONE)
			KEY_9: set_view(81.0, 4.0, 0.57, FOCUS_FEET)
			KEY_S: set_clip(&"Still")
			KEY_W: set_clip(&"Stride")
			KEY_A: set_clip(&"Lift")
			KEY_SPACE: paused = not paused
			KEY_LEFT: _step(-1.0)
			KEY_RIGHT: _step(1.0)
			KEY_C: set_clay(not plain)
			KEY_T: spinning = not spinning
			KEY_L: slow = not slow
			KEY_H: guide.visible = not guide.visible
			KEY_R: reset_study()
			KEY_ESCAPE: get_tree().quit()
			_: return
		_refresh()


func _refresh() -> void:
	var surface := "白模" if plain else "分色参考"
	var rate := "暂停" if paused else ("四分之一速" if slow else "常速")
	_state.text = "%s    /    %s    /    %s" % [ACTIONS[clip], rate, surface]


func _make_guide() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["PingFang SC", "Noto Sans CJK SC", "Microsoft YaHei"])
	var title := Label.new()
	title.text = "旧海之下     /     C2     女法师"
	title.position = Vector2(55, 52)
	_state.position = Vector2(55, 99)
	var views := Label.new()
	var actions := Label.new()
	views.position = Vector2(55, 756)
	actions.position = Vector2(1450, 756)
	views.text = "\n".join([
		"左拖旋转    右拖平移    滚轮缩放",
		"1 – 5        全身五向",
		"6 – 9        头肩、右手、杖首、靴子",
		"T              转台",
		"C              白模与分色",
		"R              复位",
	])
	actions.text = "\n".join([
		"S    /    W    /    A       站立、迈步、提杖",
		"空格                         暂停与继续",
		"←    /    →               逐帧后退与前进",
		"L                              慢放",
		"H                             隐藏提示",
		"Esc                         退出",
	])
	for label: Label in [title, _state, views, actions]:
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 27 if label == title else 21)
		label.add_theme_constant_override("line_spacing", 10)
		label.add_theme_color_override("font_shadow_color", Color(0.045, 0.055, 0.068, 0.95))
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.modulate = Color("f2dfb9") if label == title else Color("cbd5db")
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		guide.add_child(label)

