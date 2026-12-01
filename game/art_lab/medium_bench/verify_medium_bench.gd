extends SceneTree
## Run on Metal, -- --out=/path/to/evidence --raw=/temporary/contact-sheets.
## With -- --scan-only, the source checks also run on a headless server.

const MEDIA := "res://art_kit/media/"
const BENCH := "res://art_lab/medium_bench/"
var bench
var options := {}
var errors: Array[String] = []
var inspected: Array[String] = []
var out := ProjectSettings.globalize_path("res://../docs/art_assets/evidence/medium_bench")
var raw := OS.get_cache_dir().path_join("medium-bench-captures")
var result := {}
var peak := 0
var witnesses := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() == 2 else true
	out = options.get("out", out)
	raw = options.get("raw", raw)
	call_deferred("run")


func require(test: bool, message: String) -> void:
	if not test:
		errors.append(message)
		push_error(message)


func source_scan(path: String) -> void:
	for dir in DirAccess.get_directories_at(path):
		source_scan(path.path_join(dir))
	for file in DirAccess.get_files_at(path):
		if file.get_extension() not in ["gdshader", "gdshaderinc"]:
			continue
		var full := path.path_join(file)
		inspected.append(full)
		var src := FileAccess.get_file_as_string(full)
		var clean := ""
		for line in src.split("\n"):
			clean += line.split("//", true, 1)[0] + "\n"
		require(not clean.contains("vertex_lighting"), full + " uses vertex lighting")
		var re := RegEx.new()
		# Screen colour/depth taps are legitimate. Radial, edge or per-axis
		# screen attenuation has no role in a reusable material.
		(
			re
			. compile(
				"(?i)(distance|length|smoothstep|pow|abs)\\s*\\([^;]{0,100}SCREEN_UV|SCREEN_UV\\s*[-.]\\s*(vec2\\s*\\(\\s*)?0[.]5|vignett"
			)
		)
		var screen_math := clean.replace("eye_depth(SCREEN_UV,", "eye_depth(depth_coordinate,")
		require(re.search(screen_math) == null, full + " screen-space falloff")
		(
			re
			. compile(
				"(?i)(?:world[_a-z]*|NODE_POSITION_WORLD|MODEL_MATRIX\\s*\\[3\\])\\s*\\.\\s*(?:x|y|z|xz|xyz)\\s*(?:[-+<>]|==)\\s*(?:-?[0-9]+(?:\\.[0-9]*)?|vec[23]\\s*\\(\\s*-?[0-9.]+)|(?:roof|courtyard|canal)_(?:mask|origin|projection)"
			)
		)
		require(re.search(clean) == null, full + " fixed world-coordinate predicate")


func tick(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
		peak = maxi(
			peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		)


func snap(label: String, capture_path: String = "") -> void:
	await tick(4)
	var dest := raw.path_join(label + ".png") if capture_path.is_empty() else capture_path
	require(root.get_texture().get_image().save_png(dest) == OK, "capture " + label)


func rect_points(points: Array) -> Array:
	var coords := []
	for v: Vector3 in points:
		var pixel: Vector2 = bench.get_node("Camera").unproject_position(v)
		coords.append([snappedf(pixel.x, .01), snappedf(pixel.y, .01)])
	return coords


func check_scene() -> void:
	var env: Environment = bench.get_node("World").environment
	var probe: ReflectionProbe = bench.channels[0].get_node("Water reflection")
	var lights := []
	for source in bench.lights:
		var light: OmniLight3D = source.get_node("ThermalLight")
		lights.append({"visible": light.is_visible_in_tree(), "energy": light.light_energy})
		require(light.is_visible_in_tree() and light.light_energy > .1, "live thermal light")
	require(
		(
			env.tonemap_mode == Environment.TONE_MAPPER_AGX
			and env.glow_enabled
			and env.volumetric_fog_enabled
		),
		"full environment"
	)
	require(probe.is_visible_in_tree() and probe.box_projection, "boxed reflection capture")
	require(
		(
			bench.get_node("Moon").shadow_enabled
			and bench.SHADOW_SIZE >= 2048
			and bench.SHADOW_FILTER >= RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
		),
		"shadow quality"
	)
	require(bench.hot_contact and bench.steam.emitting, "heat/water contact active")
	var source: Node3D = bench.lights[0]
	var start: Vector3 = source.position
	source.translate(Vector3(0, 0, -3.2))
	bench.update_contact()
	require(not bench.hot_contact and not bench.steam.emitting, "dry contact stops vapor")
	source.position = start
	source.set_intensity(0)
	bench.update_contact()
	require(
		not bench.steam.emitting and source.get_node("ThermalLight").output < .2,
		"zero intensity leaves embers"
	)
	source.set_intensity(.9)
	bench.update_contact()
	require(bench.hot_contact, "restored vapor")
	bench.water_capture.sync_camera()
	for burner in bench.lights:
		for tongue: MeshInstance3D in burner.tongues:
			var reflected: MeshInstance3D = bench.water_capture.drawings[tongue]
			var phase = reflected.get_instance_shader_parameter("frame")
			require(phase != null and is_equal_approx(float(phase),tongue.get_instance_shader_parameter("frame")), "reflected flame phase")
	var first: Node3D = bench.channels[0]
	var second: Node3D = bench.channels[1]
	require(absf(first.global_basis.x.dot(second.global_basis.x)) < .0001, "orthogonal water rigs")
	require(
		first.get_node("Water").material_override == second.get_node("Water").material_override,
		"same water resource"
	)
	for rig: Node3D in bench.channels:
		var mist: FogVolume = rig.get_node("Water surface mist")
		require(
			(
				mist.visible
				and mist.size.x <= bench.WATER_SIZE.x
				and mist.size.z <= bench.WATER_SIZE.y
			),
			"cold mist confined"
		)
	result["quality"] = {
		"shadow_map_px": bench.SHADOW_SIZE,
		"shadow_filtering": "four cascades, filtered PCF",
		"shadow_blur": bench.get_node("Moon").shadow_blur,
		"soft_shadow_filter": "SOFT_HIGH",
		"volumetric_fog": true,
		"fog_volume_size":
		ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_size"),
		"fog_volume_depth":
		ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_depth"),
		"probe": "box projected, shadows enabled",
		"AgX": true,
		"HDR_glow": true,
		"thermal_lights": lights
	}
	result["interactions"] = {
		"dry_tip_stops_steam": not errors.has("dry contact stops vapor"),
		"cold_tip_stops_steam": not errors.has("zero intensity leaves embers"),
		"wind_mps": [1.15, 0, .36]
	}


func check_light_slots() -> void:
	var extra: Array[OmniLight3D] = []
	for i in 4:
		var fixture := (
			load("res://art_kit/media/thermal/thermal_light.tscn").instantiate() as OmniLight3D
		)
		fixture.set("keep_local_fill", true)
		fixture.position = Vector3(56 + i * 6, 3, 0)
		bench.add_child(fixture)
		extra.append(fixture)
	await tick(6)
	var full := get_nodes_in_group("thermal_main_lights").size()
	var short_range := 0
	for lamp in extra:
		require(lamp.is_visible_in_tree() and lamp.light_energy > 0, "overflow light stays lit")
		if not lamp.is_in_group("thermal_main_lights") and is_equal_approx(lamp.omni_range, 1.45):
			short_range += 1
		lamp.queue_free()
	require(full == 4 and short_range == 2, "bounded room-light slots")
	result["interactions"]["six_burners"] = {"room_slots": full, "local_fills": short_range}
	await tick(4)


func benchmark() -> void:
	# Measure normal presentation cadence. Metal returned no GPU timestamps in
	# calibration, so keep the optional timestamp profiler out of the render path.
	await tick(150)
	var intervals := PackedFloat64Array()
	var exposed := Vector2(INF, 0)
	var main_light: OmniLight3D = bench.lights[0].get_node("ThermalLight")
	var last := Time.get_ticks_usec()
	for i in 420:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append((now - last) * .001)
		exposed.x = minf(exposed.x, main_light.light_energy)
		exposed.y = maxf(exposed.y, main_light.light_energy)
		last = now
		peak = maxi(
			peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		)
	intervals.sort()
	result["performance"] = {
		"warmup_frames": 150,
		"sample_frames": 420,
		"median_ms": (intervals[209] + intervals[210]) * .5,
		"p95_ms": intervals[398],
		"median_gpu_ms": null,
		"clock": "monotonic frame_post_draw intervals, optional GPU timestamps off",
		"overview_peak_vram_mib": peak / 1048576.0,
		"draw_calls":
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	}
	result["interactions"]["live_flicker_energy_min_max"] = [exposed.x, exposed.y]
	require(exposed.y - exposed.x > .03, "time-varying light energy")
	require(result.performance.median_ms <= 14.5, "median frame time budget")


func water_shots(index: int) -> void:
	var channel: Node3D = bench.channels[index]
	var suffix := str(index)
	var water: MeshInstance3D = channel.get_node("Water")
	var film: Decal = channel.get_node("Overflow film")
	var probe: ReflectionProbe = channel.get_node("Water reflection")
	var target := channel.to_global(Vector3(0, .98, 0))
	bench.set_camera(target, 31.0, 7.24, 6.0 if index == 0 else -92.0)
	await tick(18)
	var label := "water" + suffix
	await snap(label)
	var interior := []
	var bank := []
	var far := -1.0 if index == 0 else 1.0
	for uv: Vector2 in [
		Vector2(-1.9, -.63), Vector2(1.9, -.63), Vector2(1.9, .63), Vector2(-1.9, .63)
	]:
		interior.append(channel.to_global(Vector3(uv.x, bench.WATER_HEIGHT, uv.y)))
	for uv: Vector2 in [
		Vector2(-1.80, .866), Vector2(1.80, .866), Vector2(1.80, .975), Vector2(-1.80, .975)
	]:
		bank.append(channel.to_global(Vector3(uv.x, uv.y, far * .849)))
	var film_points := []
	for corner: Vector2 in [
		Vector2(-.4, -.37), Vector2(.4, -.37), Vector2(.4, .37), Vector2(-.4, .37)
	]:
		film_points.append(
			film.to_global(Vector3(corner.x * film.size.x, 0, corner.y * film.size.z))
		)
	var max_error := 0.0
	var main_camera: Camera3D = bench.get_node("Camera")
	var reflected_camera: Camera3D = bench.water_capture.reflected_eye
	var main_size := main_camera.get_viewport().get_visible_rect().size
	var reflection_size := reflected_camera.get_viewport().get_visible_rect().size
	for point: Vector3 in interior:
		var main_uv := main_camera.unproject_position(point) / main_size
		var mirror_uv := reflected_camera.unproject_position(point) / reflection_size
		var expected := Vector2(1.0 - main_uv.x, main_uv.y)
		max_error = maxf(max_error, ((mirror_uv - expected) * main_size).length())
	require(max_error < 0.1, "planar mirror coordinates " + label)
	# Bound the reflected burner's measuring region from its real geometry.
	# Project its mirrored bounds before reading any image differences.
	var emitter: Node3D = bench.lights[index]
	var reflected_bounds := Rect2()
	var first_corner := true
	for part in emitter.get_children():
		if not part is MeshInstance3D or not bench.water_capture.drawings.has(part):
			continue
		var mesh_box: AABB = part.mesh.get_aabb()
		for k in 8:
			var body_point: Vector3 = part.to_global(mesh_box.get_endpoint(k))
			var n := water.global_basis.y.normalized()
			var mirrored := body_point - 2.0 * n * (body_point - water.global_position).dot(n)
			var px := main_camera.unproject_position(mirrored)
			if first_corner:
				reflected_bounds = Rect2(px, Vector2.ZERO)
				first_corner = false
			else:
				reflected_bounds = reflected_bounds.expand(px)
	var emitter_rect := reflected_bounds.grow(12)
	var lo := emitter_rect.position
	var hi := emitter_rect.end
	witnesses[label] = {
		"emitter": [[lo.x, lo.y], [hi.x, lo.y], [hi.x, hi.y], [lo.x, hi.y]],
		"max_mirror_projection_error_px": max_error,
		"interior": rect_points(interior),
		"bank": rect_points(bank),
		"film": rect_points(film_points)
	}
	await snap(label + "_repeat")
	var original: ShaderMaterial = water.material_override
	var control: ShaderMaterial = original.duplicate()
	water.material_override = control
	control.set_shader_parameter("emitter_reflection", false)
	await snap(label + "_emitter_off")
	control.set_shader_parameter("emitter_reflection", true)
	control.set_shader_parameter("pool_refraction_scale", 0)
	await snap(label + "_straight")
	control.set_shader_parameter("pool_refraction_scale", 1)
	control.set_shader_parameter("pool_absorption", 0.0)
	await snap(label + "_no_absorption")
	control.set_shader_parameter(
		"pool_absorption", original.get_shader_parameter("pool_absorption")
	)
	film.hide()
	await snap(label + "_no_film")
	control.next_pass = null
	await snap(label + "_dry")
	water.material_override = original
	film.show()
	probe.hide()
	await tick(16)
	await snap(label + "_no_probe")
	probe.show()
	await tick(30)
	var light: OmniLight3D = bench.lights[index].get_node("ThermalLight")
	var energy := light.light_energy
	light.light_energy = 0
	await snap(label + "_no_incident_fire")
	light.light_energy = energy
	var moon: DirectionalLight3D = bench.get_node("Moon")
	var lunar_energy := moon.light_energy
	moon.light_energy = 0
	await snap(label + "_no_incident_moon")
	moon.light_energy = lunar_energy


func run() -> void:
	for kind in ["thermal", "rock", "ice", "water"]:
		source_scan(MEDIA + kind)
	source_scan(BENCH)
	if options.has("scan-only"):
		print("MATERIAL SOURCE SCAN ", inspected.size(), " files, ", errors)
		quit(0 if errors.is_empty() else 1)
		return
	DirAccess.make_dir_recursive_absolute(raw)
	DirAccess.make_dir_recursive_absolute(out)
	bench = load(BENCH + "MediumBench.tscn").instantiate()
	root.add_child(bench)
	await tick(24)
	var viewport_size := root.get_texture().get_size()
	result["machine"] = {
		"engine": Engine.get_version_info().string,
		"gpu": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"resolution": [int(viewport_size.x), int(viewport_size.y)],
		"render_scale": root.scaling_3d_scale,
		"vsync": DisplayServer.window_get_vsync_mode(),
		"fps_cap": Engine.max_fps
	}
	require(
		viewport_size == Vector2(1920, 1080) and is_equal_approx(root.scaling_3d_scale, 1.0),
		"native 1080p"
	)
	require(
		result.machine.renderer == "forward_plus" and result.machine.driver == "metal",
		"Forward+ Metal"
	)
	require(
		(
			DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
			and Engine.max_fps == 0
		),
		"uncapped vsync off"
	)
	check_scene()
	await check_light_slots()
	if not options.has("preview"):
		await benchmark()
	await snap("overview", out.path_join("medium_bench_overview.png"))
	# Lock the physical clock after the live benchmark to make A/B image pairs
	# and two camera views comparable at the same fuel phase.
	Engine.time_scale = 0
	bench.set_process(false)
	for source in bench.lights:
		source.set_process(false)
		source.get_node("ThermalLight").set_process(false)
	for pitch in [52.5, 20.0]:
		bench.set_camera(bench.lights[0].global_position + Vector3(0, .80, 0), pitch, 3.78, -155)
		await tick(12)
		for i in 4:
			bench.lights[0].set_combustion_time((24 + i) / 60.0)
			await snap("fire%d_%d" % [int(pitch), i])
	for i in 2:
		await water_shots(i)
	bench.set_camera(bench.samples[0].global_position, 47, 3.6, 13)
	await snap("ice")
	bench.set_camera(
		(bench.samples[1].global_position + bench.samples[2].global_position) * .5, 45, 5.5, 9
	)
	await snap("rocks")
	bench.set_camera(bench.steam_contact + Vector3(0, .59, 0), 38, 3.75, 42)
	await snap("steam")
	await snap("steam_repeat")
	var plume: GPUParticles3D = bench.steam
	var center: Vector2 = bench.get_node("Camera").unproject_position(
		bench.steam_contact + Vector3.UP * .65
	)
	witnesses["steam_center"] = [center.x, center.y]
	plume.hide()
	await snap("steam_without_vapor")
	plume.show()
	bench.get_node("Moon").light_energy = 0
	await snap("steam_no_moon")
	plume.hide()
	await snap("steam_no_moon_without_vapor")
	plume.show()
	bench.get_node("Moon").light_energy = 1.58
	bench.lights[0].get_node("ThermalLight").light_energy = 0
	await snap("steam_no_warm")
	plume.hide()
	await snap("steam_no_warm_without_vapor")
	plume.show()
	result["static_scan"] = {
		"files": inspected, "violations": errors.filter(func(e): return e.begins_with("res://"))
	}
	result["camera"] = {
		"pitch_deg": 52.5, "FOV_deg": 30, "distance_m": 18, "fire_source_frames": [24, 25, 26, 27]
	}
	result["witness_polygons_px"] = witnesses
	result["peak_vram_mib"] = peak / 1048576.0
	require(peak > 0 and result.peak_vram_mib <= 400, "400 MiB VRAM budget")
	result["errors"] = errors
	var report := FileAccess.open(raw.path_join("render.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify(result, "\t") + "\n")
	report.close()
	print(
		"MEDIUM BENCH ",
		result.get("performance", {}),
		" VRAM ",
		result.peak_vram_mib,
		" errors ",
		errors
	)
	quit(0 if errors.is_empty() else 1)
