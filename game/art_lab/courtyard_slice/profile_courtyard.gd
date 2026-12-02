extends SceneTree
## Capture Gate #1 courtyard greybox shots and measure M6 1080p Metal performance + luminance/saturation.
## godot --path game --rendering-driver metal --resolution 1920x1080 --disable-vsync --max-fps 0 \
##   --script res://art_lab/courtyard_slice/profile_courtyard.gd -- --out=/absolute/dir

var options := {}
var scene_node


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() == 2:
			options[parts[0]] = parts[1]
	call_deferred("_run")


func _measure_image_hsv_stats(img: Image) -> Dictionary:
	var vals := PackedFloat32Array()
	var sats := PackedFloat32Array()
	var w := img.get_width()
	var h := img.get_height()
	# Subsample stride=2 for fast deterministic histogram over ~518k pixels
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var c := img.get_pixel(x, y)
			# Exclude tiny warm brazier ember pixels (high warm orange saturation & brightness)
			if c.r > 0.72 and c.g > 0.35 and c.b < 0.28 and c.s > 0.55:
				continue
			vals.append(c.v)
			sats.append(c.s)
	vals.sort()
	sats.sort()
	var n := vals.size()
	var v_p95 := vals[int(floor(0.95 * (n - 1)))] if n > 0 else 0.0
	var v_med := vals[n / 2] if n > 0 else 0.0
	var s_med := sats[n / 2] if n > 0 else 0.0
	return {
		"samples": n,
		"value_median": snappedf(v_med, 0.0001),
		"value_p95": snappedf(v_p95, 0.0001),
		"saturation_median": snappedf(s_med, 0.0001),
	}


func _benchmark_shot(shot: String, warm: int, count: int) -> Dictionary:
	scene_node.apply_shot(shot)
	for _i in range(8):
		await RenderingServer.frame_post_draw
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)

	var frame_ms := PackedFloat64Array()
	var cpu_ms := PackedFloat64Array()
	var gpu_ms := PackedFloat64Array()
	var peak_bytes := 0
	var peak_primitives := 0
	var peak_draws := 0
	var last := 0

	for i in range(warm + count + 1):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		peak_bytes = maxi(peak_bytes, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		if i > warm:
			frame_ms.append((now - last) * 0.001)
			cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			peak_primitives = maxi(peak_primitives, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			peak_draws = maxi(peak_draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		last = now

	var sorted_ms := Array(frame_ms)
	sorted_ms.sort()
	var med_ms := float(sorted_ms[sorted_ms.size() / 2])
	var p95_ms := float(sorted_ms[int(floor(0.95 * (sorted_ms.size() - 1)))])
	var tex_bytes := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	return {
		"shot": shot,
		"display_driver": DisplayServer.get_name(),
		"window_focused": root.has_focus() if DisplayServer.get_name() != "embedded" else null,
		"warm_frames": warm,
		"sample_frames": count,
		"median_frame_ms": snappedf(med_ms, 0.001),
		"p95_frame_ms": snappedf(p95_ms, 0.001),
		"fps_median": snappedf(1000.0 / maxf(med_ms, 0.001), 0.01),
		"peak_vram_mib": snappedf(float(peak_bytes) / (1024.0 * 1024.0), 0.1),
		"texture_mib": snappedf(float(tex_bytes) / (1024.0 * 1024.0), 0.1),
		"peak_primitives": peak_primitives,
		"peak_draw_calls": peak_draws,
	}


func _capture_shot(out_dir: String, shot: String) -> Image:
	scene_node.apply_shot(shot)
	for _i in range(10):
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var dest := out_dir.path_join("greybox_" + shot + ".png")
	var err := img.save_png(dest)
	if err != OK:
		push_error("Failed saving %s: %s" % [dest, error_string(err)])
		quit(1)
	return img


func _run() -> void:
	var out_dir: String = options.get("out", "")
	if out_dir.is_empty():
		push_error("Missing --out=/path")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)

	if (RenderingServer.get_current_rendering_method() != "forward_plus"
			or RenderingServer.get_current_rendering_driver_name() != "metal"
			or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
			or Engine.max_fps != 0):
		push_error("Requires uncapped Metal Forward+ window")
		quit(1)
		return

	var packed: PackedScene = load("res://art_lab/courtyard_slice/CourtyardGreybox.tscn")
	scene_node = packed.instantiate()
	if scene_node == null or not scene_node.has_method("apply_shot"):
		push_error("Failed to instantiate CourtyardGreybox script")
		quit(1)
		return
	root.add_child(scene_node)
	await RenderingServer.frame_post_draw

	var vp_size := root.get_visible_rect().size
	if vp_size != Vector2(1920, 1080):
		push_error("Expected 1920x1080 viewport, got %s" % vp_size)
		quit(1)
		return

	var img_still := await _capture_shot(out_dir, "01_still")
	var mage_px: float = scene_node.measure_mage_px_height()
	var cam_still: Transform3D = scene_node.camera.global_transform
	var fov_deg: float = scene_node.camera.fov
	var still_hsv := _measure_image_hsv_stats(img_still)

	var _img_f03 := await _capture_shot(out_dir, "02_f03_release")
	var _img_t3 := await _capture_shot(out_dir, "03_t3_omen")

	if mage_px < 110.0 or mage_px > 140.0:
		push_error("mage_px_height out of [110, 140] range: %.2f" % mage_px)
		quit(1)
		return

	var perf_still := await _benchmark_shot("01_still", 90, 240)
	var perf_f03 := await _benchmark_shot("02_f03_release", 90, 240)

	var metrics := {
		"device": RenderingServer.get_video_adapter_name(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"engine": Engine.get_version_info().string,
		"viewport_px": [int(vp_size.x), int(vp_size.y)],
		"fov_deg": fov_deg,
		"pitch_still_deg": -52.5,
		"pitch_t3_deg": -35.0,
		"camera_distance_m": 18.0,
		"camera_pos_still": [snappedf(cam_still.origin.x, 0.001), snappedf(cam_still.origin.y, 0.001), snappedf(cam_still.origin.z, 0.001)],
		"mage_height_m": scene_node.MAGE_HEIGHT_M,
		"mage_px_height_1080p": snappedf(mage_px, 0.01),
		"still_env_hsv": still_hsv,
		"perf": {
			"01_still": perf_still,
			"02_f03_release": perf_f03,
		}
	}

	var f := FileAccess.open(out_dir.path_join("greybox_metrics.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(metrics, "  ") + "\n")
	f.close()
	print("COURTYARD_METRICS ", JSON.stringify(metrics))
	scene_node.queue_free()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	quit(0)
