extends Node3D

const Scenario = preload("scenario.gd")
const Capture = preload("res://art_lab/capture.gd")
const TAKE_NAMES := ["洛希裂解与螺旋磨蚀", "断法后的碎片留存", "柱形剪切流", "简并核实体碎撞"]
const DUST_LIMIT := 448
const TONE := Color("#dfd7c8")

@export var take := "well"
var scenario: Scenario
var camera: Camera3D
var visible_packet_peak := 0
var visible_crack_steps := 0
var _overview: Label
var _headline: Label
var _status: Label
var _grit: MultiMeshInstance3D
var _cracks: Dictionary
var _ring: MeshInstance3D
var _panel_path := ""
var _capturing := false
var _frames: Array[Image]
var _profile := false
var _profile_frame_us: Array[int]
var _profile_cpu_ms: Array[float]
var _profile_gpu_ms: Array[float]
var _previous_us := 0
var _vram := 0


func _ready() -> void:
	process_physics_priority = 30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--take="):
			take = arg.trim_prefix("--take=")
		elif arg.begins_with("--panel="):
			_panel_path = arg.trim_prefix("--panel=")
		elif arg == "--profile":
			_profile = true
	if take not in Scenario.TAKES:
		push_error("Invalid S10 take: " + take)
		get_tree().quit(2)
		return
	_build_room()
	_start("well" if not _panel_path.is_empty() else take)
	if _profile:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _start(next: String) -> void:
	if is_instance_valid(scenario):
		scenario.hide()
		scenario.set_physics_process(false)
		if scenario.well:
			scenario.well.set_physics_process(false)
		scenario.queue_free()
	take = next
	_cracks.clear()
	visible_crack_steps = 0
	visible_packet_peak = 0
	scenario = Scenario.new()
	scenario.take = take
	add_child(scenario)
	_ring.visible = take != "impact_spall"
	for id in scenario.get("_mother_ids"):
		var record = scenario.ledger.world(id)
		var body := record.engine_binding as RigidBody3D
		var shape: BoxShape3D = body.get_child(0).shape
		_cracks[id] = _crack_mesh(body, shape.size)
	_headline.text = "S10  /  " + TAKE_NAMES[Scenario.TAKES.find(take)]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not _panel_path.is_empty():
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_4:
		_start(Scenario.TAKES[event.keycode - KEY_1])
	elif event.keycode == KEY_R:
		_start(take)


func _physics_process(_dt: float) -> void:
	if not is_instance_valid(scenario) or not scenario.cascade:
		return
	var view := scenario.cascade.readout()
	_draw_packets(view.ablation_packets)
	_draw_stress()
	var mass := scenario.latest_mass
	_overview.text = "实体 %.3f kg     在途 %.3f kg     核心 %.3f kg" % [
		mass.get("dynamic_mg", 0) / 1e6, mass.get("in_flight_mg", 0) / 1e6, mass.get("core_mg", 0) / 1e6]
	_status.text = "在场碎片 %d     应力 %.0f%%     %s" % [
		view.active_shards, view.mean_stress_ratio * 100.0, _state_text()]


func _state_text() -> String:
	if take == "interrupted" and scenario.interrupt_tick > 0:
		return "断蓝 · %.1f%% 已削蚀" % (100.0 * scenario.interruption_fraction)
	if take == "impact_spall" and scenario.impact_contact_tick > 0:
		return "实物接触 · %.1f m/s" % scenario.impact_speed_m_s
	return "母石受拉" if scenario.spalls.is_empty() else "刚体裂解与碎砾输运"


func _draw_packets(packets: Array) -> void:
	var multimesh := _grit.multimesh
	var count := mini(DUST_LIMIT, packets.size())
	visible_packet_peak = maxi(visible_packet_peak, count)
	for i in count:
		var packet: Dictionary = packets[i]
		var radius := clampf(pow(packet.mass_mg / 1_000_000.0 / 1350.0, 1.0 / 3.0), 0.017, 0.066)
		var basis := Basis.from_scale(Vector3(radius * 0.72, radius * 0.72, radius * 1.8))
		var direction: Vector3 = packet.velocity.normalized()
		if direction.length_squared() > 0.001:
			basis = Basis.looking_at(direction, Vector3.FORWARD if absf(direction.y) > 0.96 else Vector3.UP) * basis
		multimesh.set_instance_transform(i, Transform3D(basis, to_local(packet.position)))
		var tint := Color("#e7b781") if packet.medium_profile == "wood" else Color("#e3d4b6")
		multimesh.set_instance_color(i, tint)
	multimesh.visible_instance_count = count


func _draw_stress() -> void:
	var any_visible := false
	for id in _cracks.keys():
		var candidate: Variant = _cracks[id]
		if not is_instance_valid(candidate):
			_cracks.erase(id)
			continue
		var mesh := candidate as MeshInstance3D
		var stress := float(scenario.ledger.world(id).components.get("comminution_stress", 0.0))
		mesh.visible = stress > 0.16
		if mesh.visible:
			var mat := mesh.material_override as StandardMaterial3D
			mat.albedo_color = Color("#1f1c1b").lerp(Color("#cfad88"), smoothstep(0.2, 1.0, stress))
			any_visible = true
	if any_visible:
		visible_crack_steps += 1


func _process(_dt: float) -> void:
	if _profile:
		_sample_profile()
	if _panel_path.is_empty() or _capturing or not is_instance_valid(scenario):
		return
	var view := scenario.cascade.readout()
	var capture := false
	match _frames.size():
		0: capture = scenario.tick >= 11 and scenario.spalls.is_empty()
		1: capture = scenario.spalls.size() == 2 and scenario.tick >= scenario.spalls.back().tick + 5
		2: capture = scenario.first_ingest_tick > 0 and view.total_in_flight_mg >= 12_000_000
		3: capture = scenario.interrupt_tick > 0 and scenario.tick >= scenario.interrupt_tick + 14
		4: capture = scenario.spalls.size() == 2 and view.total_in_flight_mg >= 5_000_000
		5: capture = scenario.impact_contact_tick > 0 and scenario.tick >= scenario.impact_contact_tick + 8
	if capture:
		_capture()
	elif scenario.complete:
		push_error("S10 panel failed to observe frame %d" % _frames.size())
		get_tree().quit(1)


func _capture() -> void:
	_capturing = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	_frames.append(img)
	match _frames.size():
		3: _start("interrupted")
		4: _start("tornado_shred")
		5: _start("impact_spall")
		6:
			var capture := Capture.new()
			capture.panel(_frames, 3, 830, _panel_path)
			get_tree().quit(1 if capture.failed else 0)
	_capturing = false


func _sample_profile() -> void:
	var now := Time.get_ticks_usec()
	var elapsed := now - _previous_us
	_previous_us = now
	if scenario.complete:
		_profile_frame_us.sort()
		_profile_cpu_ms.sort()
		_profile_gpu_ms.sort()
		var count := _profile_frame_us.size()
		var p95 := ceili(count * 0.95) - 1
		var size := get_viewport().get_texture().get_size()
		print("WA_S10_PROFILE " + JSON.stringify({"width": size.x, "height": size.y,
			"driver": RenderingServer.get_current_rendering_driver_name(), "adapter": RenderingServer.get_video_adapter_name(),
			"samples": count, "frame_p95_ms": _profile_frame_us[p95] / 1000.0,
			"frame_peak_ms": _profile_frame_us.back() / 1000.0, "render_cpu_p95_ms": _profile_cpu_ms[p95],
			"render_gpu_p95_ms": _profile_gpu_ms[p95] if _profile_gpu_ms.back() > 0 else null,
			"video_peak_MiB": _vram / 1048576.0}))
		_profile = false
		get_tree().quit()
	elif scenario.tick > 4 and elapsed > 0:
		var rid := get_viewport().get_viewport_rid()
		_profile_frame_us.append(elapsed)
		_profile_cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		_profile_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		_vram = maxi(_vram, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))


func _build_room() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#151b20")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#bacde5")
	env.environment.ambient_light_energy = 0.48
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52, -26, 0)
	light.light_color = Color("#ffe2bb")
	light.light_energy = 1.56
	light.shadow_enabled = true
	add_child(light)
	camera = Camera3D.new()
	camera.position = Vector3(3.1, 8.0, 6.0)
	camera.fov = 42
	add_child(camera)
	camera.look_at(Vector3(0.0, 0.7, 0.0))
	camera.make_current()
	var tile := BoxMesh.new()
	tile.size = Vector3(1.185, 0.16, 1.185)
	var palette: Array[StandardMaterial3D] = []
	for shade in 5:
		palette.append(_material(Color("#41494a").lightened(shade * 0.026)))
	for x in range(-7, 8):
		for z in range(-4, 5):
			var model := MeshInstance3D.new()
			model.mesh = tile
			model.position = Vector3(x * 1.2, -0.08, z * 1.2)
			model.material_override = palette[posmod(x * 11 + z * 13, 5)]
			model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(model)
	_ring = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.02
	ring.outer_radius = 1.04
	_ring.mesh = ring
	_ring.position.y = 0.015
	_ring.material_override = _material(Color("#867052"))
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_grit = MultiMeshInstance3D.new()
	_grit.multimesh = MultiMesh.new()
	_grit.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_grit.multimesh.use_colors = true
	var grit_mesh := SphereMesh.new()
	grit_mesh.radius = 0.8
	grit_mesh.height = 1.6
	grit_mesh.radial_segments = 5
	grit_mesh.rings = 3
	_grit.multimesh.mesh = grit_mesh
	_grit.multimesh.instance_count = DUST_LIMIT
	_grit.multimesh.visible_instance_count = 0
	_grit.multimesh.custom_aabb = AABB(Vector3(-18, -10, -9), Vector3(36, 20, 18))
	var grit_material := _material(Color.WHITE)
	grit_material.vertex_color_use_as_albedo = true
	grit_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_grit.material_override = grit_material
	_grit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grit)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	_headline = _label(overlay, Vector2(44, 37), 46)
	_overview = _label(overlay, Vector2(46, 98), 29)
	_status = _label(overlay, Vector2(46, 139), 26)
	_label(overlay, Vector2(46, 1010), 24).text = "1–4 切换试验     R 重跑"


func _crack_mesh(body: RigidBody3D, size: Vector3) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := [Vector2(-0.46, -0.32), Vector2(-0.29, -0.10), Vector2(-0.06, -0.20),
		Vector2(0.07, 0.10), Vector2(0.28, 0.17), Vector2(0.43, 0.42)]
	for i in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var width := (b - a).orthogonal().normalized() * 0.012
		for p: Vector2 in [a + width, b + width, b - width, a + width, b - width, a - width]:
			mesh.surface_add_vertex(Vector3(size.x * p.x, size.y * 0.5 + 0.002, size.z * p.y))
	mesh.surface_end()
	var line := MeshInstance3D.new()
	line.mesh = mesh
	var mat := _material(Color("#1f1c1b"))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	line.material_override = mat
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visible = false
	body.add_child(line)
	return line


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	return mat


func _label(parent: Node, at: Vector2, size: int) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", TONE)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color("#17191b"))
	parent.add_child(label)
	return label
