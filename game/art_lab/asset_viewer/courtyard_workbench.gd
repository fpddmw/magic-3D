extends Node3D

const Mage = preload("res://runtime/courtyard_actors/CourtyardMage.tscn")
const Knight = preload("res://runtime/courtyard_actors/StoneKnight.tscn")
const SLICE := "res://art_lab/courtyard_slice/CourtyardSlice.tscn"
const GREYBOX := "res://art_lab/courtyard_slice/CourtyardGreybox.tscn"
const PRESETS := "res://art_lab/asset_viewer/presets"
const BASELINE_NAME := "gate_01_still"
const SCHEMA_VERSION := 1
const STAGING_MAGE := Vector3(-2.7, 0, 1.45)
const STAGING_KNIGHT := Vector3(3.1, 0, -1.15)
const STAGING_FOCUS := Vector3(-0.2, 0.65, -0.35)
const CONTROLS := {
	"moonlight": ["主月光", 0.0, 6.0, 0.01, 2.55],
	"ambient_teal": ["深青暗部", 0.0, 2.0, 0.01, 0.36],
	"fog_density": ["雾密度", 0.0, 0.060, 0.0005, 0.004],
	"glow": ["Glow 强度", 0.0, 2.0, 0.01, 0.68],
	"mage_light": ["主角跟随光", 0.0, 4.0, 0.01, 1.15],
	"spell_light": ["临时法术光", 0.0, 24.0, 0.1, 14.5],
	"camera_pitch": ["相机俯角 °", 35.0, 55.0, 0.1, 52.5],
	"camera_distance": ["相机距离 m", 16.0, 20.0, 0.1, 18.0],
}

var stage: Node3D
var stage_path := ""
var mage: CharacterBody3D
var knight: CharacterBody3D
var camera: Camera3D
var moonlight: DirectionalLight3D
var environment: Environment
var spell_light: OmniLight3D
var panel: CanvasLayer
var lights
var lens
var spell_stage:
	get: return stage.stage if stage_path == SLICE else null

var _focus := STAGING_FOCUS
var _yaw := deg_to_rad(11.0)
var _height_fog_ratio := 16.25
var _volumetric_ratio := 3.5
var _values := {}
var _sliders: Dictionary[String, HSlider] = {}
var _readouts: Dictionary[String, Label] = {}
var _preset_name: LineEdit
var _status: Label
var _preview_spell := false
var _preview_toggle: CheckButton
var _spell_left := 0.0
var _channel_left := 0.0
var _channel_seconds := 4.0
var _selected_slot := 0
var _cast_buttons: Array[Button] = []


func _ready() -> void:
	stage = _load_stage(SLICE)
	if not stage:
		stage = _load_stage(GREYBOX)
	if not stage:
		push_error("CourtyardWorkbench could not load the slice or the greybox.")
		set_process(false)
		return
	if stage_path == SLICE:
		stage.playable_mode = false
		stage.hud_visible = false
	add_child(stage)
	if stage_path == SLICE:
		_adopt_slice()
	else:
		_adopt_stage()
		_spawn_actors()
	_spawn_preview_light()
	_build_ui()
	_apply_values()


func _load_stage(path: String) -> Node3D:
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if not scene or not scene.can_instantiate():
		return null
	var instance := scene.instantiate()
	if not instance is Node3D:
		instance.free()
		return null
	stage_path = path
	return instance


func _adopt_slice() -> void:
	mage = stage.mage
	knight = stage.knight
	lights = stage.lights
	lens = stage.lens
	moonlight = lights.moonlight
	environment = lights.world_environment.environment
	camera = lens.camera
	camera.make_current()
	for key in CONTROLS:
		_values[key] = CONTROLS[key][4]
	_set_initial_value("moonlight", moonlight.light_energy)
	_set_initial_value("ambient_teal", environment.ambient_light_energy)
	_set_initial_value("fog_density", environment.fog_density)
	_set_initial_value("glow", environment.glow_intensity)
	_set_initial_value("mage_light", lights.actor_follow_light.light_energy)
	_set_initial_value("camera_pitch", lens.pitch_degrees)
	_set_initial_value("camera_distance", lens.distance)
	_height_fog_ratio = environment.fog_height_density / environment.fog_density
	_volumetric_ratio = environment.volumetric_fog_density / environment.fog_density


func _adopt_stage() -> void:
	if stage_path == GREYBOX:
		# This unused framing node belongs to the greybox instance but has no parent.
		var framing := stage.get("still_group") as Node3D
		if is_instance_valid(framing) and not framing.get_parent():
			stage.add_child(framing)
		_build_greybox_collisions()
	# Gate #1 dressing has its own static actors and lights for stills.
	for node_name in ["MageSilhouette", "StoneKnightSilhouette", "MageFollowLight",
			"F03ReleaseLayer", "T3OmenLayer"]:
		for placeholder in stage.find_children(node_name, "Node3D", true, false):
			(placeholder as Node3D).hide()
			placeholder.process_mode = Node.PROCESS_MODE_DISABLED

	var world := _stage_node(&"WorldEnvironment", &"WorldEnvironment") as WorldEnvironment
	if not world:
		world = WorldEnvironment.new()
		add_child(world)
	if not world.environment:
		world.environment = Environment.new()
		world.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		world.environment.glow_enabled = true
		world.environment.fog_enabled = true
		world.environment.ambient_light_energy = CONTROLS["ambient_teal"][4]
		world.environment.fog_density = CONTROLS["fog_density"][4]
		world.environment.glow_intensity = CONTROLS["glow"][4]
	world.environment = world.environment.duplicate()
	environment = world.environment
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#111e24")
	if environment.fog_density > 0.0:
		_height_fog_ratio = environment.fog_height_density / environment.fog_density
		_volumetric_ratio = environment.volumetric_fog_density / environment.fog_density

	moonlight = _stage_node(&"Moonlight", &"DirectionalLight3D") as DirectionalLight3D
	if not moonlight:
		moonlight = DirectionalLight3D.new()
		moonlight.rotation_degrees = Vector3(-44, -32, 0)
		moonlight.light_color = Color(0.84, 0.90, 0.98)
		moonlight.light_energy = CONTROLS["moonlight"][4]
		moonlight.shadow_enabled = true
		add_child(moonlight)

	camera = _stage_node(&"CourtyardCamera", &"Camera3D") as Camera3D
	if camera:
		_yaw = camera.global_rotation.y
		_focus = camera.global_position - camera.global_basis.z.normalized() * 18.0
	else:
		camera = Camera3D.new()
		add_child(camera)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 30.0
	camera.near = 0.2
	camera.far = maxf(90.0, camera.far)
	camera.make_current()

	for key in CONTROLS:
		_values[key] = CONTROLS[key][4]
	_set_initial_value("moonlight", moonlight.light_energy)
	_set_initial_value("ambient_teal", environment.ambient_light_energy)
	_set_initial_value("fog_density", environment.fog_density)
	_set_initial_value("glow", environment.glow_intensity)


func _set_initial_value(key: String, value: float) -> void:
	_values[key] = clampf(value, CONTROLS[key][1], CONTROLS[key][2])


func _stage_node(node_name: StringName, type: StringName) -> Node:
	var named := stage.find_children(String(node_name), String(type), true, false)
	if not named.is_empty():
		return named.front()
	var matching := stage.find_children("*", String(type), true, false)
	return matching.front() if not matching.is_empty() else null


func _build_greybox_collisions() -> void:
	for group_name in ["CourtyardArchitecture", "WaterChannel", "RubbleCluster"]:
		var group := stage.get_node_or_null(NodePath(group_name))
		if not group:
			continue
		for node in group.get_children():
			var piece := node as MeshInstance3D
			if not piece or piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue
			var box := piece.mesh as BoxMesh
			if box and box.size.y > 0.06:
				var shape := BoxShape3D.new()
				shape.size = box.size
				var body := StaticBody3D.new()
				var collider := CollisionShape3D.new()
				collider.shape = shape
				body.add_child(collider)
				piece.add_child(body)
			elif piece.mesh is CylinderMesh:
				piece.create_convex_collision()


func _spawn_point(node_name: StringName, fallback: Vector3) -> Vector3:
	var marker := stage.find_child(String(node_name), true, false) as Node3D
	return marker.global_position if marker else stage.to_global(fallback)


func _spawn_actors() -> void:
	var mage_position := _spawn_point(&"MageSpawn", STAGING_MAGE)
	var knight_position := _spawn_point(&"KnightSpawn", STAGING_KNIGHT)
	mage = Mage.instantiate()
	knight = Knight.instantiate()
	mage.position = to_local(mage_position)
	knight.position = to_local(knight_position)
	var heading := (knight_position - mage_position).slide(Vector3.UP)
	mage.rotation.y = atan2(-heading.x, -heading.z) - global_rotation.y
	knight.rotation.y = mage.rotation.y + PI
	knight.target = mage
	add_child(mage)
	add_child(knight)


func _spawn_preview_light() -> void:
	mage.cast_requested.connect(_flash_spell)
	spell_light = OmniLight3D.new()
	spell_light.name = &"PreviewSpellLight"
	spell_light.light_color = Color("#8ceaff")
	spell_light.omni_range = 15.5
	spell_light.omni_attenuation = 1.3
	spell_light.shadow_enabled = false
	spell_light.hide()
	add_child(spell_light)


func _physics_process(delta: float) -> void:
	if _channel_left <= 0.0 or not is_instance_valid(stage) or stage_path != SLICE:
		return
	if not stage.channel_live():
		_channel_left = 0.0
		_status.text = "维持结束"
		return
	_channel_left = maxf(0.0, _channel_left - delta)
	if _channel_left <= 0.0:
		stage.end_channel()
		_status.text = "已松手结算"


func _unhandled_input(event: InputEvent) -> void:
	if stage_path != SLICE:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code >= KEY_1 and code <= KEY_8:
			preview_ritual(stage.ARSENAL[code - KEY_1])
			get_viewport().set_input_as_handled()
		elif code == KEY_ESCAPE:
			stage.interrupt_spell()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.is_action_pressed(&"cast_primary"):
		preview_ritual(stage.ARSENAL[_selected_slot], stage._cursor_aim(event.position))
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _spell_left > 0.0:
		_spell_left = maxf(0.0, _spell_left - delta)
	if _preview_spell or _spell_left > 0.0 or spell_light.visible:
		_apply_spell_light()


func _flash_spell(aim_point: Vector3) -> void:
	if spell_stage and spell_stage.spec:
		return
	var direction := (aim_point - mage.global_position).slide(Vector3.UP).normalized()
	spell_light.global_position = mage.global_position + direction * 2.4 + Vector3.UP * 1.65
	_spell_left = 0.28
	_apply_spell_light()


func _apply_spell_light() -> void:
	var strength := 1.0 if _preview_spell else smoothstep(0.0, 0.16, _spell_left)
	if _preview_spell and _spell_left <= 0.0:
		spell_light.global_position = mage.global_position.lerp(knight.global_position, 0.48) + Vector3.UP * 1.65
	var energy: float = _values["spell_light"] * strength
	spell_light.light_energy = energy
	spell_light.visible = energy > 0.001
	if lights and lights.spell_light.visible:
		# Preserve the shared rig's takeover fraction when the artist edits the
		# moon level under an active spell. End still restores the tuned level.
		var ratio := moonlight.light_energy / maxf(lights._moon_energy, 0.0001)
		lights._moon_energy = _values["moonlight"]
		moonlight.light_energy = _values["moonlight"] * ratio
	else:
		moonlight.light_energy = _values["moonlight"] * lerpf(1.0, 0.42, minf(energy / 14.5, 1.0))


func _apply_values() -> void:
	environment.ambient_light_energy = _values["ambient_teal"]
	environment.fog_density = _values["fog_density"]
	environment.fog_height_density = environment.fog_density * _height_fog_ratio
	environment.volumetric_fog_density = environment.fog_density * _volumetric_ratio
	environment.glow_intensity = _values["glow"]
	mage.follow_light.light_energy = _values["mage_light"]
	if stage_path == SLICE:
		lights.actor_follow_light.light_energy = _values["mage_light"]
		stage.spell_light_scale = _values["spell_light"] / CONTROLS["spell_light"][4]
		stage.tune_camera(_values["camera_pitch"], _values["camera_distance"])
	else:
		var pitch := deg_to_rad(-_values["camera_pitch"])
		var basis := Basis.from_euler(Vector3(pitch, _yaw, 0.0))
		camera.global_transform = Transform3D(basis, _focus + basis.z * _values["camera_distance"])
	_apply_spell_light()
	for key in _sliders:
		_sliders[key].set_value_no_signal(_values[key])
		_readouts[key].text = ("%0.4f" if key == "fog_density" else "%0.2f") % _values[key]


func settings() -> Dictionary:
	return _values.duplicate()


func _preset_file(preset_name: String) -> String:
	var stem := preset_name.strip_edges().trim_suffix(".json")
	if stem.is_empty() or stem.length() > 64:
		return ""
	for character in stem:
		if not character.is_valid_ascii_identifier() and not character.is_valid_int() and character != "-":
			return ""
	return "%s/%s.json" % [PRESETS, stem]


func save_preset(preset_name: String) -> Error:
	var path := _preset_file(preset_name)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var result := DirAccess.make_dir_recursive_absolute(PRESETS)
	if result != OK:
		return result
	var scratch := "%s.%d.tmp" % [path, OS.get_process_id()]
	var file := FileAccess.open(scratch, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version": SCHEMA_VERSION, "settings": _values}, "\t") + "\n")
	file.flush()
	result = file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(scratch, path)
	if result != OK:
		DirAccess.remove_absolute(scratch)
	return result


func load_preset(preset_name: String) -> Error:
	var path := _preset_file(preset_name)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return FileAccess.get_open_error()
	var json := JSON.new()
	var result := json.parse(file.get_as_text())
	file.close()
	if result != OK:
		return result
	var data: Variant = json.data
	if not data is Dictionary or data.get("version") != SCHEMA_VERSION:
		return ERR_INVALID_DATA
	var entries: Variant = data.get("settings")
	if not entries is Dictionary:
		return ERR_INVALID_DATA
	var next_values := {}
	for key in CONTROLS:
		var value: Variant = entries.get(key)
		var limits: Array = CONTROLS[key]
		if not (value is float or value is int) or not is_finite(value) or value < limits[1] or value > limits[2]:
			return ERR_INVALID_DATA
		next_values[key] = float(value)
	_values = next_values
	_apply_values()
	return OK


func _build_ui() -> void:
	panel = CanvasLayer.new()
	add_child(panel)
	var box := PanelContainer.new()
	panel.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left = -359
	box.offset_right = -16
	box.offset_top = 16
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#111e24ed")
	style.set_corner_radius_all(6)
	style.content_margin_left = 15
	style.content_margin_right = 15
	style.content_margin_top = 13
	style.content_margin_bottom = 13
	box.add_theme_stylebox_override(&"panel", style)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 6)
	box.add_child(stack)
	var title := Label.new()
	title.text = "礼拜堂中庭调参台"
	title.add_theme_font_size_override(&"font_size", 24)
	stack.add_child(title)
	var source := Label.new()
	source.text = "实景 · 共享场景与施法状态" if stage_path == SLICE else "灰盒 · WASD 移动 / 空格翻滚 / 右键施法"
	stack.add_child(source)
	for key in CONTROLS:
		_add_slider(stack, key)
	_preview_toggle = CheckButton.new()
	_preview_toggle.text = "持续预览法术光"
	_preview_toggle.toggled.connect(func(active: bool):
		_preview_spell = active
		_apply_spell_light()
	)
	stack.add_child(_preview_toggle)
	if stage_path == SLICE:
		var rituals := GridContainer.new()
		rituals.columns = 4
		stack.add_child(rituals)
		for i in stage.ARSENAL.size():
			var ritual := Button.new()
			ritual.text = "%d %s" % [i+1,stage.ARSENAL_LABELS[i]]
			ritual.toggle_mode = true
			ritual.button_pressed = i == _selected_slot
			ritual.pressed.connect(preview_ritual.bind(stage.ARSENAL[i]))
			rituals.add_child(ritual)
			_cast_buttons.append(ritual)
		var duration := Label.new()
		duration.text = "持续试放 %.2f 秒" % _channel_seconds
		stack.add_child(duration)
		var hold := HScrollBar.new()
		hold.name = "ChannelDuration"
		hold.custom_minimum_size.y = 18.
		hold.min_value = .25
		hold.max_value = 8.0
		hold.step = .05
		hold.value = _channel_seconds
		hold.value_changed.connect(func(seconds: float):
			_channel_seconds = seconds
			duration.text = "持续试放 %.2f 秒" % seconds)
		stack.add_child(hold)
		var tools_row := HBoxContainer.new()
		stack.add_child(tools_row)
		var screen := Button.new()
		screen.text = "切换目标盾"
		screen.pressed.connect(func(): stage.toggle_test_screen())
		tools_row.add_child(screen)
		var reset := Button.new()
		reset.text = "重置场景"
		reset.pressed.connect(reset_preview)
		tools_row.add_child(reset)
	_preset_name = LineEdit.new()
	_preset_name.text = BASELINE_NAME
	_preset_name.placeholder_text = "预设文件名"
	_preset_name.select_all_on_focus = true
	stack.add_child(_preset_name)
	var buttons := HBoxContainer.new()
	stack.add_child(buttons)
	var save := Button.new()
	save.text = "保存 JSON 预设"
	save.pressed.connect(func(): _show_preset_result(save_preset(_preset_name.text), "已保存"))
	buttons.add_child(save)
	var load_button := Button.new()
	load_button.text = "载入预设"
	load_button.pressed.connect(func(): _show_preset_result(load_preset(_preset_name.text), "已载入"))
	buttons.add_child(load_button)
	_status = Label.new()
	stack.add_child(_status)


func preview_ritual(id: StringName, aim := Vector3.INF) -> bool:
	if stage_path != SLICE:
		return false
	var slot: int = stage.ARSENAL.find(id)
	if slot >= 0:
		_selected_slot = slot
		for i in _cast_buttons.size():
			_cast_buttons[i].set_pressed_no_signal(i == slot)
	if spell_stage.spec:
		return false
	_preview_spell = false
	_preview_toggle.set_pressed_no_signal(false)
	_spell_left = 0.0
	_apply_spell_light()
	if not aim.is_finite() and slot >= 3:
		match slot:
			3, 4: aim = Vector3(-4.4,0.,-2.7)
			5: aim = stage.law.arsenal.stock.global_position
			6: aim = knight.global_position
			7: aim = Vector3(-6.35,0.,1.40)
	var started: bool = stage.start_spell(id, aim)
	if started and stage.channel_live():
		_channel_left = _channel_seconds
	_status.text = "%s · 施放" % stage.ARSENAL_LABELS[slot] if started and slot >= 0 else "等待动作结束"
	return started


func reset_preview() -> void:
	_channel_left = 0.0
	_preview_spell = false
	_preview_toggle.set_pressed_no_signal(false)
	_spell_left = 0.0
	stage.reset_courtyard()
	_apply_values()
	_status.text = "已重置中庭"


func _add_slider(stack: VBoxContainer, key: String) -> void:
	var row := HBoxContainer.new()
	stack.add_child(row)
	var spec: Array = CONTROLS[key]
	var label := Label.new()
	label.text = spec[0]
	label.custom_minimum_size.x = 106
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = spec[1]
	slider.max_value = spec[2]
	slider.step = spec[3]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value: float):
		_values[key] = value
		_apply_values()
	)
	row.add_child(slider)
	_sliders[key] = slider
	var readout := Label.new()
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.custom_minimum_size.x = 57
	row.add_child(readout)
	_readouts[key] = readout


func _show_preset_result(result: Error, success: String) -> void:
	_status.text = "%s  %s" % [success, _preset_name.text.strip_edges()] if result == OK else (
		"预设操作失败 · %s" % error_string(result)
	)
