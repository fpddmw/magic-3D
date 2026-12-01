extends RefCounted
## Call with the complete render workload active. Sampling never changes scene quality.

const Rig = preload("res://art_kit/lighting/style_light_rig.gd")
const WARMUP_FRAMES := 120
const SAMPLE_FRAMES := 360


static func measure(viewport: Viewport, light_rig: Rig, material_root: Node) -> Dictionary:
	var audit := light_rig.audit_render_quality(material_root)
	if not audit.ok:
		return _fail(viewport, "quality audit failed: " + JSON.stringify(audit))
	var size := viewport.get_visible_rect().size
	if size != Vector2(1920, 1080) or not is_equal_approx(viewport.scaling_3d_scale, 1.0):
		return _fail(viewport, "requires 1920x1080 at render scale 1.0")
	if (RenderingServer.get_current_rendering_method() != "forward_plus"
			or RenderingServer.get_current_rendering_driver_name() != "metal"):
		return _fail(viewport, "requires Metal Forward+")
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED or Engine.max_fps != 0:
		return _fail(viewport, "requires --disable-vsync --max-fps 0")
	if "--fixed-fps" in OS.get_cmdline_args() or "--frame-delay" in OS.get_cmdline_args():
		return _fail(viewport, "requires live, undelayed frame timing")

	for frame in WARMUP_FRAMES:
		await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	var intervals: Array[float] = []
	var peak := 0
	for frame in SAMPLE_FRAMES:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append(float(now - last) / 1000.0)
		last = now
		peak = maxi(peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	if peak <= 0:
		return _fail(viewport, "renderer returned no video memory measurements")
	audit = light_rig.audit_render_quality(material_root)
	if not audit.ok:
		return _fail(viewport, "quality changed during sampling: " + JSON.stringify(audit))
	intervals.sort()
	return {
		"warmup_frames": WARMUP_FRAMES,
		"sample_frames": SAMPLE_FRAMES,
		"median_ms": snappedf((intervals[179] + intervals[180]) * 0.5, 0.001),
		"p95_ms": snappedf(intervals[ceili(0.95 * SAMPLE_FRAMES) - 1], 0.001),
		"p99_ms": snappedf(intervals[ceili(0.99 * SAMPLE_FRAMES) - 1], 0.001),
		"peak_vram_mib": snappedf(float(peak) / (1024.0 * 1024.0), 0.01),
		"audit_render_quality": audit,
	}


static func _fail(viewport: Viewport, message: String) -> Dictionary:
	push_error("Lighting benchmark: " + message)
	viewport.get_tree().quit(1)
	return {}
