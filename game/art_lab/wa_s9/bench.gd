extends Node3D

const Scenario = preload("scenario.gd")
const Capture = preload("res://art_lab/capture.gd")
const TAKES := Scenario.TAKES
const TAKE_NAMES := ["空场", "冷致密核", "引力熔炉", "闭合压腔", "五态演化", "微尺度视界"]
const PHASE_NAMES := ["无形引力井", "冷致密固体", "高压熔岩炉", "简并极密核", "视界闭合"]
const CORE_COLORS := [Color.BLACK, Color("#293538"), Color("#ff873e"), Color("#9cbfff"), Color.BLACK]

@export var take := "s9_4"
var scenario: Scenario
var reference: Scenario
var compression_reference: Scenario
var camera: Camera3D
var core_light: OmniLight3D
var core_visual: MeshInstance3D
var _core_mat: StandardMaterial3D
var _chamber_rig: Node3D
var _title: Label
var _telemetry: Label
var _scope: Label
var _capture_path := ""
var _capturing := false
var _frames: Array[Image]
var _profile := false
var _samples := {}
var _video_peak_bytes := 0
var _previous_frame_us := 0
var _stage_meshes: Dictionary[Vector3, BoxMesh]
var _stage_materials: Dictionary[Color, StandardMaterial3D]


func _ready() -> void:
	process_physics_priority = 30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--take="):
			take = arg.trim_prefix("--take=")
		elif arg.begins_with("--panel="):
			_capture_path = arg.trim_prefix("--panel=")
		elif arg == "--profile":
			_profile = true
	if not take in TAKES:
		push_error("Unknown WA S9 take: " + take)
		get_tree().quit(2)
		return
	_build_stage()
	_start_take(take)
	if _profile:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _start_take(id: String) -> void:
	if is_instance_valid(scenario):
		scenario.hide()
		scenario.set_physics_process(false)
		if scenario.well:
			scenario.well.set_physics_process(false)
		scenario.queue_free()
	if is_instance_valid(reference):
		reference.queue_free()
	take = id
	reference = null
	if take == "s9_3_chamber" and not is_instance_valid(compression_reference):
		reference = Scenario.new()
		reference.take = "s9_3_well"
		reference.position.x = 30
		reference.hide()
		add_child(reference)
	scenario = Scenario.new()
	scenario.take = take
	scenario.compression_reference = compression_reference if is_instance_valid(compression_reference) else reference
	add_child(scenario)
	var dry_skin := scenario.dry.engine_binding.get_child(0) as MeshInstance3D
	var dry_mat := dry_skin.material_override as StandardMaterial3D
	dry_mat.emission_enabled = true
	dry_mat.emission = Color("#ff6326")
	dry_mat.emission_energy_multiplier = 0.0
	_chamber_rig.visible = take == "s9_3_chamber"
	_title.text = "S9  /  " + TAKE_NAMES[TAKES.find(take)]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not _capture_path.is_empty():
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_6:
		_start_take(TAKES[event.keycode - KEY_1])
	elif event.keycode == KEY_R:
		_start_take(take)
	elif event.keycode == KEY_SPACE:
		scenario.finish()


func _physics_process(_dt: float) -> void:
	if is_instance_valid(scenario) and scenario.reactor:
		_sync_view()


func _process(_dt: float) -> void:
	if not is_instance_valid(scenario) or not scenario.reactor:
		return
	if _profile:
		_sample_profile()
	if not _capture_path.is_empty() and not _capturing:
		var phase_index: int = scenario.reactor.state.phase_index
		if _frames.size() == phase_index and not scenario.done:
			_capture()
		elif scenario.done and _frames.size() != Scenario.PHASES.size():
			push_error("WA S9 phase panel stopped before five frames were captured")
			get_tree().quit(1)


func _sync_view() -> void:
	var reactor := scenario.reactor
	var state := scenario.final_state if scenario.done else reactor.state
	var phase_index: int = state.phase_index
	var power := 0.0 if scenario.done else reactor.light_power_W
	core_light.light_color = CORE_COLORS[phase_index].lerp(Color.WHITE, 0.2)
	core_light.light_energy = clampf(power / 1850.0, 0.0, 7.0)
	core_visual.visible = not scenario.done and phase_index > 0
	core_visual.scale = Vector3.ONE * float(state.radius_m)
	_core_mat.albedo_color = CORE_COLORS[phase_index]
	_core_mat.emission = CORE_COLORS[phase_index]
	_core_mat.emission_energy_multiplier = clampf(power / 4000.0, 0.0, 3.0)
	var wood := scenario.dry.engine_binding.get_child(0) as MeshInstance3D
	var wood_mat := wood.material_override as StandardMaterial3D
	wood_mat.emission_energy_multiplier = 0.65 if scenario.dry.components.thermal.burning else 0.0
	var tray_mesh := scenario.tray.engine_binding.get_child(0) as MeshInstance3D
	tray_mesh.visible = scenario.tray.components.surface.wet_mass_mg > 0
	var display_mass: float = state.mass_kg
	_telemetry.text = "%s%s    ·    %.3f kg    ·    %.0f K    ·    %.0f W    ·    χ %.3f" % [
		PHASE_NAMES[phase_index], "  /  已撤法" if scenario.done else "", display_mass, state.temperature_K, power, state.horizon_ratio]
	_scope.text = "探针 %.2f K   ·   干木 %s   ·   湿木水膜 %d mg   ·   压缩功 %.1f kJ" % [
		scenario.probe.components.thermal.temperature_K, "自燃" if scenario.dry.components.thermal.burning else "未点燃",
		scenario.wet.components.surface.wet_mass_mg, reactor.compression_work_J / 1000.0]


func _capture() -> void:
	_capturing = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	_frames.append(img)
	if _frames.size() == Scenario.PHASES.size():
		var capture := Capture.new()
		capture.panel(_frames, 5, 720, _capture_path)
		get_tree().quit(1 if capture.failed else 0)
	_capturing = false


func _sample_profile() -> void:
	if scenario.done:
		var phases := {}
		for phase in _samples:
			var layer := {}
			for meter in _samples[phase]:
				var samples: Array = _samples[phase][meter]
				samples.sort()
				if meter == "render_gpu_ms" and samples.back() <= 0.0:
					layer[meter] = null
				else:
					layer[meter] = {"samples": samples.size(), "p95": samples[ceili(samples.size() * 0.95) - 1],
						"peak": samples.back()}
			phases[phase] = layer
		var size := get_viewport().get_texture().get_size()
		var data := {"adapter": RenderingServer.get_video_adapter_name(),
			"renderer": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
			"width": size.x, "height": size.y, "video_peak_MiB": _video_peak_bytes / 1048576.0, "phases": phases}
		print("WA_S9_PROFILE " + JSON.stringify(data))
		get_tree().quit()
		_profile = false
		return
	var now_us := Time.get_ticks_usec()
	var elapsed_us := now_us - _previous_frame_us
	_previous_frame_us = now_us
	if scenario.tick < 24:
		return
	var phase: String = scenario.reactor.state.phase
	var layer: Dictionary = _samples.get_or_add(phase, {"frame_ms": [], "render_cpu_ms": [], "render_gpu_ms": []})
	var viewport := get_viewport().get_viewport_rid()
	layer.frame_ms.append(elapsed_us / 1000.0)
	layer.render_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
	layer.render_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	_video_peak_bytes = maxi(_video_peak_bytes, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))


func _build_stage() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#141d25")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#8194b3")
	environment.environment.ambient_light_energy = 0.36
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-47, -39, 0)
	key.light_energy = 1.55
	key.light_color = Color("#d8d3c3")
	key.shadow_enabled = true
	add_child(key)
	camera = Camera3D.new()
	camera.position = Vector3(2.8, 8.1, 6.0)
	camera.fov = 37
	add_child(camera)
	camera.look_at(Vector3(0, 0.4, 0))
	camera.make_current()
	_box(self, Vector3(0, -0.25, 0), Vector3(11, 0.45, 11), Color("#323839"), false)
	for x in range(-3, 4):
		for z in range(-3, 4):
			var tint := Color("#424747").lightened(float(posmod(x * 7 + z * 3, 8)) * 0.012)
			_box(self, Vector3(x * 1.05, -0.07, z * 1.05), Vector3(1.03, 0.15, 1.03), tint, false)
	for x in [-3.05, 3.05]:
		for z in [-2.5, 2.5]:
			_box(self, Vector3(x, 0.24, z), Vector3(0.68, 0.48, 0.68), Color("#363d3c"))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.79
	ring.outer_radius = 0.85
	var inlay := MeshInstance3D.new()
	inlay.mesh = ring
	inlay.position.y = 0.022
	inlay.material_override = _material(Color("#62594b"))
	add_child(inlay)
	_chamber_rig = Node3D.new()
	add_child(_chamber_rig)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_box(_chamber_rig, Vector3(x, 1.0, z), Vector3(0.10, 2.0, 0.10), Color("#505e64"))
	_box(_chamber_rig, Vector3(0, 2.0, 0), Vector3(2.14, 0.13, 0.14), Color("#68767a"))
	core_light = OmniLight3D.new()
	core_light.position = Scenario.CENTER
	core_light.omni_range = Scenario.RADIUS
	core_light.light_energy = 0
	add_child(core_light)
	core_visual = MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 1.0
	core_mesh.height = 2.0
	core_mesh.radial_segments = 10
	core_mesh.rings = 5
	core_visual.mesh = core_mesh
	core_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_visual.position = Scenario.CENTER
	_core_mat = _material(Color.BLACK)
	_core_mat.metallic_specular = 0.0
	_core_mat.emission_enabled = true
	_core_mat.emission_energy_multiplier = 0.0
	core_visual.material_override = _core_mat
	add_child(core_visual)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	_title = _label(overlay, Vector2(42, 31), 42)
	_telemetry = _label(overlay, Vector2(44, 87), 28)
	_scope = _label(overlay, Vector2(44, 124), 26)
	_label(overlay, Vector2(44, 998), 25).text = "1–6 切换试验     R 重跑     空格撤法"


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	return mat


func _box(parent: Node3D, at: Vector3, dimensions: Vector3, color: Color, casts_shadow := true) -> void:
	if not _stage_meshes.has(dimensions):
		var mesh := BoxMesh.new()
		mesh.size = dimensions
		_stage_meshes[dimensions] = mesh
	if not _stage_materials.has(color):
		_stage_materials[color] = _material(color)
	var model := MeshInstance3D.new()
	model.mesh = _stage_meshes[dimensions]
	model.position = at
	model.material_override = _stage_materials[color]
	if not casts_shadow:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)


func _label(parent: Node, at: Vector2, text_size: int) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", text_size)
	label.add_theme_color_override("font_color", Color("#f4ede0"))
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color("#151a1e"))
	parent.add_child(label)
	return label
