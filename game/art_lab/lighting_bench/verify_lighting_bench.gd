extends SceneTree

const BenchScene = preload("res://art_lab/lighting_bench/LightingBench.tscn")
const Bench = preload("res://art_lab/lighting_bench/lighting_bench.gd")
const Benchmark = preload("res://art_kit/lighting/perf_benchmark.gd")
const LightRig = preload("res://art_kit/lighting/style_light_rig.gd")
const SHADOW_CROP := Rect2i(235, 95, 1145, 525)
const DARK_SAMPLE := Rect2i(994, 465, 44, 40)
const SHAFT_SAMPLE := Rect2i(761, 425, 34, 26)
const WARM_RECEIVER := Rect2i(1502, 590, 16, 16)
const SPELL_RECEIVER := Rect2i(1272, 612, 16, 16)
const CAPTURE_SETTLE_FRAMES := 64

var _checks := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bench: Bench = BenchScene.instantiate()
	root.add_child(bench)
	await process_frame
	var actor_height := bench.camera_rig.measure_actor_screen_height_px(bench.mannequin.global_position)
	await _check_contract(bench, actor_height)
	if DisplayServer.get_name() == "headless":
		_finish(bench)
		return
	if _checks.values().has(false):
		_finish(bench)
		return
	if (RenderingServer.get_current_rendering_method() != "forward_plus"
			or RenderingServer.get_current_rendering_driver_name() != "metal"):
		_check("Metal Forward+", false)
		_finish(bench)
		return

	var out_dir := ProjectSettings.globalize_path("res://../docs/art_assets/evidence/lighting_bench").simplify_path()
	_check("evidence directory writable", DirAccess.make_dir_recursive_absolute(out_dir) == OK)
	var shots: Array[Image] = []
	for mode in [Bench.Mode.MOON, Bench.Mode.WARM, Bench.Mode.SPELL]:
		bench.set_lighting_mode(mode)
		shots.append(await _capture())
	_check("native 1920x1080 capture", shots[0].get_size() == Vector2i(1920, 1080))
	if _checks.values().has(false):
		_finish(bench)
		return
	_save_evidence_images(out_dir, shots)
	var lighting_samples := await _verify_rendered_lighting(bench, shots)

	var profiles := {}
	# Brightest full workload, including the warm light, live flicker, spell and actor light.
	for choice in [[4096, LightRig.HIGH, "4096_SOFT_HIGH"], [2048, LightRig.MEDIUM, "2048_SOFT_MEDIUM"]]:
		if bench.light_rig.configure_render_quality(choice[0], choice[1]) != OK:
			_check("legal shadow profile " + choice[2], false)
			_finish(bench)
			return
		bench.set_lighting_mode(Bench.Mode.SPELL)
		_check("all dynamic lights active " + choice[2], _lights_active(bench))
		var stats := await Benchmark.measure(root, bench.light_rig, bench)
		if stats.is_empty():
			return
		bench.set_lighting_mode(Bench.Mode.MOON)
		var shadow_reference := shots[0] if choice[0] == 4096 else await _capture()
		var dark := _rgb_stats(shadow_reference, DARK_SAMPLE)
		_check("recess pixels retain colour " + choice[2], dark.pure_black_pixels == 0
			and dark.median_rgb != [0, 0, 0] and dark.median_rgb[2] > dark.median_rgb[0])
		stats["dark_recess"] = dark
		stats["actor_height_px_1080p"] = snappedf(actor_height, 0.01)
		stats["within_budget"] = stats.median_ms <= 14.5 and stats.peak_vram_mib <= 350.0
		profiles[choice[2]] = stats
		print("LIGHTING PROFILE ", choice[2], " ", JSON.stringify(stats))
	_check("Apple M6 Metal measurement", RenderingServer.get_video_adapter_name().contains("Apple M6"))
	_check("at least one tier meets the 14.5 ms and 350 MiB targets",
		profiles.values().any(func(tier: Dictionary): return tier.within_budget))

	var result := {
		"engine": Engine.get_version_info().string,
		"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"viewport_px": [1920, 1080],
		"render_scale": root.scaling_3d_scale,
		"vsync": DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED,
		"max_fps": Engine.max_fps,
		"sample_mode": "spell takeover, warm practical light and actor follow all active",
		"dark_sample_mode": "moon",
		"screenshot_shadow_rect_px": _rect_array(SHADOW_CROP),
		"lighting_samples": lighting_samples,
		"profiles": profiles,
		"verification": _checks,
	}
	var output := FileAccess.open(out_dir.path_join("lighting_perf.json"), FileAccess.WRITE)
	_check("metrics JSON writable", output != null)
	if output:
		output.store_string(JSON.stringify(result, "\t", true, true) + "\n")
		output.close()
	_finish(bench)


func _check_contract(bench: Bench, actor_height: float) -> void:
	var rig := bench.light_rig
	var audit := rig.audit_render_quality(bench)
	_check("full quality audit", audit.ok and audit.shader_sources_scanned >= 1)
	if not audit.ok:
		printerr(JSON.stringify(audit))
	_check("illegal shadow profiles rejected", rig.configure_render_quality(1024, LightRig.HIGH) == ERR_INVALID_PARAMETER
		and rig.configure_render_quality(4096, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW) == ERR_INVALID_PARAMETER)
	_check("camera and 1080p actor height", actor_height >= 110.0 and actor_height <= 140.0
		and is_equal_approx(bench.camera_rig.camera.fov, 30.0)
		and bench.camera_rig.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	var camera := bench.camera_rig
	await camera.set_omen_active(true, 0.1).finished
	_check("omen tilts to 35 degrees", is_equal_approx(camera.camera.rotation_degrees.x, -35.0))
	await camera.set_omen_active(false, 0.1).finished
	_check("omen returns to baseline", is_equal_approx(camera.camera.rotation_degrees.x, -52.5))

	var marker := bench.mannequin
	var start := marker.position
	marker.position.x += 0.30
	await process_frame
	await process_frame
	_check("follow light uses registered actor", rig.actor_follow_light.visible
		and rig.actor_follow_light.light_cull_mask == 2
		and rig.actor_follow_light.global_position.is_equal_approx(marker.to_global(rig.actor_light_offset)))
	marker.position = start
	var moon_energy := rig.moonlight.light_energy
	rig.begin_takeover(Vector3(2, 1, 0), Bench.SPELL_COLOR, 6.0, 5.0, 0.28, 0.12)
	_check("takeover dims moon and lights world immediately", rig.spell_light.visible
		and rig.spell_light.light_energy > 0.0 and is_equal_approx(rig.moonlight.light_energy, moon_energy * 0.28))
	await create_timer(0.17).timeout
	_check("timed takeover restores original moonlight", not rig.spell_light.visible
		and is_equal_approx(rig.moonlight.light_energy, moon_energy))

	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	bench.add_child(mesh)
	var vertex_shader := Shader.new()
	vertex_shader.code = "shader_type spatial;\nrender_mode depth_draw_opaque, vertex_lighting;"
	var shader_material := ShaderMaterial.new()
	shader_material.shader = vertex_shader
	mesh.material_override = shader_material
	var invalid_audit := rig.audit_render_quality(bench)
	_check("shader source audit rejects vertex lighting", not invalid_audit.ok
		and invalid_audit.vertex_lighting_violations.size() == 1)
	vertex_shader.code = "shader_type spatial;\n// render_mode vertex_lighting;\n"
	_check("commented modes do not fail source audit", rig.audit_render_quality(bench).ok)
	var vertex_material := StandardMaterial3D.new()
	vertex_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mesh.material_override = vertex_material
	_check("built-in per-vertex material rejected", not rig.audit_render_quality(bench).ok)
	mesh.free()
	var environment := rig.world_environment.environment
	environment.glow_enabled = false
	_check("Glow-off profile rejected", not rig.audit_render_quality(bench).ok)
	environment.glow_enabled = true
	_check("restored configuration passes", rig.audit_render_quality(bench).ok)


func _lights_active(bench: Bench) -> bool:
	var rig := bench.light_rig
	var lights: Array[Light3D] = [bench.warm_light, rig.spell_light, rig.actor_follow_light, rig.moonlight]
	return lights.all(func(light: Light3D): return light.is_visible_in_tree() and light.light_energy > 0.0)


func _verify_rendered_lighting(bench: Bench, shots: Array[Image]) -> Dictionary:
	var warm_off := _rgb_stats(shots[0], WARM_RECEIVER)
	var warm_on := _rgb_stats(shots[1], WARM_RECEIVER)
	var spell_off := _rgb_stats(shots[1], SPELL_RECEIVER)
	var spell_on := _rgb_stats(shots[2], SPELL_RECEIVER)
	_check("warm light reaches the bevel receiver", warm_on.median_rgb[0] >= warm_off.median_rgb[0] + 18)
	_check("spell light reaches the bevel receiver", spell_on.median_rgb[1] >= spell_off.median_rgb[1] + 18
		and spell_on.median_rgb[2] >= spell_off.median_rgb[2] + 18)

	# Isolate the directional contribution to the rendered scattering before any timing.
	bench.set_lighting_mode(Bench.Mode.MOON)
	var moon := bench.light_rig.moonlight
	var scatter_energy := moon.light_volumetric_fog_energy
	moon.light_volumetric_fog_energy = 0.0
	var isolated_reference := await _capture()
	moon.light_volumetric_fog_energy = scatter_energy
	var scatter_off := _rgb_stats(isolated_reference, SHAFT_SAMPLE)
	var scatter_on := _rgb_stats(shots[0], SHAFT_SAMPLE)
	_check("viewport shaft contains actual volumetric scattering",
		scatter_on.median_rgb[2] >= scatter_off.median_rgb[2] + 8)
	return {
		"warm_receiver": {"rect_px": _rect_array(WARM_RECEIVER), "moon_rgb": warm_off.median_rgb,
			"warm_rgb": warm_on.median_rgb},
		"spell_receiver": {"rect_px": _rect_array(SPELL_RECEIVER), "warm_rgb": spell_off.median_rgb,
			"spell_rgb": spell_on.median_rgb},
		"shaft": {"rect_px": _rect_array(SHAFT_SAMPLE), "without_directional_scattering_rgb": scatter_off.median_rgb,
			"with_directional_scattering_rgb": scatter_on.median_rgb},
	}


func _capture() -> Image:
	for frame in CAPTURE_SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	return shot


func _save_evidence_images(out_dir: String, shots: Array[Image]) -> void:
	_check("overview saved", shots[0].save_png(out_dir.path_join("bench_overview.png")) == OK)
	_check("unscaled shadow crop saved", shots[0].get_region(SHADOW_CROP).save_png(
		out_dir.path_join("shadow_closeup_doorway.png")) == OK)
	var panel := Vector2i(960, 540)
	var triptych := Image.create_empty(panel.x * 3 + 24, panel.y + 24, false, Image.FORMAT_RGB8)
	triptych.fill(Color("#111e24"))
	for index in shots.size():
		var image := shots[index].duplicate()
		image.resize(panel.x, panel.y, Image.INTERPOLATE_LANCZOS)
		triptych.blit_rect(image, Rect2i(Vector2i.ZERO, panel), Vector2i(index * (panel.x + 6) + 6, 12))
	_check("same-camera comparison saved", triptych.save_jpg(out_dir.path_join("mode_comparison_3panel.jpg"), 0.94) == OK)


func _rgb_stats(image: Image, region: Rect2i) -> Dictionary:
	var reds: Array[int] = []
	var greens: Array[int] = []
	var blues: Array[int] = []
	var black := 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var color := image.get_pixel(x, y)
			reds.append(color.r8)
			greens.append(color.g8)
			blues.append(color.b8)
			if color.r8 == 0 and color.g8 == 0 and color.b8 == 0:
				black += 1
	reds.sort()
	greens.sort()
	blues.sort()
	@warning_ignore("integer_division")
	var center := reds.size() / 2
	return {
		"rect_px": _rect_array(region),
		"pixels": reds.size(),
		"min_rgb": [reds[0], greens[0], blues[0]],
		"median_rgb": [reds[center], greens[center], blues[center]],
		"pure_black_pixels": black,
	}


func _rect_array(region: Rect2i) -> Array[int]:
	return [region.position.x, region.position.y, region.size.x, region.size.y]


func _check(label: String, pass_check: bool) -> void:
	_checks[label] = pass_check
	if not pass_check:
		printerr("LIGHTING FAIL ", label)


func _finish(bench: Bench) -> void:
	print("LIGHTING BENCH RESULT ", JSON.stringify(_checks))
	bench.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	quit(1 if _checks.values().has(false) else 0)
