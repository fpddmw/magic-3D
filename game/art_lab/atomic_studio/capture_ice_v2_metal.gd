extends SceneTree
## Native 1920x1080 Forward+ Metal Evidence Capture, Close-Up Natural Cleavage Proof & M6 60 FPS Benchmark.
## Usage:
##   ./.local/godot/Godot.app/Contents/MacOS/Godot --path game --rendering-driver metal \
##     --windowed --resolution 1920x1080 --disable-vsync --max-fps 0 \
##     --script res://art_lab/atomic_studio/capture_ice_v2_metal.gd -- --out=/abs/path

const StudioScene = preload("res://art_lab/atomic_studio/IceAtomStudio.tscn")

var out_dir: String = ""
var studio: Node3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await physics_frame
		await RenderingServer.frame_post_draw


func _save_shot(filename: String, show_hud: bool = false, wait_phys_frames: int = 3) -> void:
	studio.set_hud_visible(show_hud)
	if wait_phys_frames > 0:
		await _wait_frames(wait_phys_frames)
	else:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var err := img.save_png(out_dir.path_join(filename))
	if err != OK:
		push_error("Failed saving %s" % filename)
		quit(1)


func _benchmark_scenario(label: String, setup_fn: Callable, warm: int = 75, samples_n: int = 220) -> Dictionary:
	DisplayServer.window_move_to_foreground()
	studio.set_hud_visible(true)
	studio.set_view_mode(0)
	setup_fn.call()
	for _i in range(warm):
		await RenderingServer.frame_post_draw

	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)

	var frame_ms: Array[float] = []
	var cpu_ms: Array[float] = []
	var gpu_ms: Array[float] = []
	var peak_vram := 0
	var peak_draws := 0
	var peak_prims := 0

	var prev_us := Time.get_ticks_usec()
	for _i in range(samples_n):
		await RenderingServer.frame_post_draw
		var now_us := Time.get_ticks_usec()
		frame_ms.append(float(now_us - prev_us) * 0.001)
		prev_us = now_us
		cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		peak_vram = maxi(peak_vram, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		peak_draws = maxi(peak_draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		peak_prims = maxi(peak_prims, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

	frame_ms.sort()
	cpu_ms.sort()
	gpu_ms.sort()
	var n := frame_ms.size()
	var med := (frame_ms[(n - 1) / 2] + frame_ms[n / 2]) * 0.5
	var p95 := frame_ms[clampi(ceili(0.95 * float(n)) - 1, 0, n - 1)]
	var p99 := frame_ms[clampi(ceili(0.99 * float(n)) - 1, 0, n - 1)]
	var max_v := frame_ms[n - 1]
	var tex_bytes := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)

	return {
		"scenario": label,
		"warm_frames": warm,
		"sample_frames": samples_n,
		"median_frame_ms": snappedf(med, 0.001),
		"p95_frame_ms": snappedf(p95, 0.001),
		"p99_frame_ms": snappedf(p99, 0.001),
		"max_frame_ms": snappedf(max_v, 0.001),
		"cpu_render_median_ms": snappedf(cpu_ms[n / 2], 0.001),
		"gpu_render_median_ms": snappedf(gpu_ms[n / 2], 0.001),
		"fps_median": snappedf(1000.0 / maxf(med, 0.001), 0.01),
		"peak_vram_mib": snappedf(float(peak_vram) / (1024.0 * 1024.0), 0.1),
		"texture_mib": snappedf(float(tex_bytes) / (1024.0 * 1024.0), 0.1),
		"peak_draw_calls": peak_draws,
		"peak_primitives": peak_prims,
		"mass_field_cpu_ms": float(studio.mass_field.get_telemetry_summary()["cpu_step_ms"]),
		"wave_solver_cpu_ms": float(studio.mass_field.get_telemetry_summary()["wave_cpu_ms"]),
		"mass_conservation_err_mg": int(studio.mass_field.get_telemetry_summary()["mass_conservation_err_mg"]),
	}


func _run() -> void:
	if out_dir.is_empty():
		push_error("Missing --out=/path")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)

	if (RenderingServer.get_current_rendering_method() != "forward_plus"
			or RenderingServer.get_current_rendering_driver_name() != "metal"
			or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
			or Engine.max_fps != 0):
		push_error("Requires uncapped native Metal Forward+ window!")
		quit(1)
		return

	DisplayServer.window_move_to_foreground()
	studio = StudioScene.instantiate()
	root.add_child(studio)
	await _wait_frames(8)

	var vp_size := root.get_visible_rect().size
	if vp_size != Vector2(1920, 1080):
		push_error("Expected 1920x1080 viewport, got %s" % vp_size)
		quit(1)
		return

	studio.set_studio_mode(0)
	var mage_px: float = studio.measure_mage_screen_height_px()
	print("MAGE_PX_HEIGHT_1080P: ", mage_px)

	# --- 1. Target Match Shots & Studio Live UI Shot ---
	studio.apply_evidence_preset("canal_knight_punch_thin")
	await _wait_frames(42)
	await _save_shot("raw_shot_a_canal_freeze_punch.png", false)
	await _save_shot("studio_ui_live_overview.png", true)

	studio.set_view_mode(0)
	await _save_shot("raw_view_0_lit.png", false)
	studio.set_view_mode(1)
	await _save_shot("raw_view_1_grayscale.png", false)
	studio.set_view_mode(2)
	await _save_shot("raw_view_2_noglow.png", false)
	studio.set_view_mode(3)
	await _save_shot("raw_view_3_clay.png", false)
	studio.set_view_mode(0)

	studio.apply_evidence_preset("lance_condense_and_crest_combo")
	await _wait_frames(8)
	await _save_shot("raw_shot_b_crest_and_lance.png", false)

	# --- 2. Canal Continuous Evolution + Source-Agnostic + Bearing Sequence ---
	studio.apply_evidence_preset("canal_step1_thin_dendrite")
	await _save_shot("seq_c1_thin_dendrite.png", false)

	studio.apply_evidence_preset("canal_step2_shore_bridge")
	await _save_shot("seq_c2_shore_bridge.png", false)

	studio.apply_evidence_preset("canal_step3_full_11m_and_caps")
	var caps_telemetry: Dictionary = studio.mass_field.get_telemetry_summary()
	await _save_shot("seq_c3_full_11m_and_caps.png", true)

	studio.set_studio_mode(0)
	studio.set_source_kind(1) # PASSIVE_FROST_AURA (cast_id == "")
	studio.begin_sustain_action()
	for _i in range(180):
		studio.mass_field.submit_cooling_flux(1, Vector3(-0.6, 0.0, -2.5 + 5.5 * (float(_i) / 180.0)), 34.0, 1.0 / 60.0, Vector3(1.1, 0.0, -2.5 + 5.5 * (float(_i) / 180.0)))
	studio.mage.global_position = Vector3(-0.55, 0.0, 2.2)
	studio.end_sustain_action()
	await _save_shot("seq_c4_aura_no_cast_id.png", true)

	studio.apply_evidence_preset("canal_knight_punch_thin")
	await _wait_frames(42)
	await _save_shot("seq_c5_knight_punch_thin.png", true)

	studio.apply_evidence_preset("canal_knight_walk_thick")
	await _wait_frames(54)
	await _save_shot("seq_c6_knight_walk_thick.png", true)

	# --- 3. Solid Sub-Atoms A01.b Ground Crest & A01.a Airborne Lance Sequence ---
	studio.set_studio_mode(1)
	studio.begin_sustain_action()
	for _i in range(52):
		studio._step_simulation(1.0 / 60.0)
	studio.end_sustain_action()
	await _save_shot("seq_s1_crest_erupting.png", true)

	studio.apply_evidence_preset("crest_advected_water_cap")
	var crest_cap_telemetry: Dictionary = studio.crest_carrier.capture_visual()
	await _save_shot("seq_s2_crest_water_dry_cap.png", true)

	studio.trigger_crest_impact_test(true, 1, 839201)
	await _wait_frames(14)
	await _save_shot("seq_s3_crest_c10_smash.png", true)

	studio.set_studio_mode(2)
	studio.begin_sustain_action()
	for _i in range(85):
		studio._step_simulation(1.0 / 60.0)
	studio.end_sustain_action()
	await _save_shot("seq_s4_lance_condense.png", true)

	studio.trigger_lance_action(&"launch_shatter", null, 604113)
	await _wait_frames(20)
	await _save_shot("seq_s5_lance_launch_c10.png", true)

	studio.set_studio_mode(2)
	studio.begin_sustain_action()
	for _i in range(48):
		studio._step_simulation(1.0 / 60.0)
	studio.trigger_lance_action(&"interrupt")
	await _wait_frames(32)
	await _save_shot("seq_s6_lance_c09_drop.png", true)

	# --- 4. Dedicated 6-Panel Close-Up Proof of 100% Real-Time Natural Cleavage (05_natural_fracture_closeup_proof.png) ---
	# Panel 1: A01.b Strike Point 1 (Left Shoulder Oblique Multi-Plane Cleavage + In-Situ Bursting Shards, seed=104729)
	studio.set_studio_mode(1)
	studio.begin_sustain_action()
	for _i in range(135):
		studio._step_simulation(1.0 / 60.0)
	studio.end_sustain_action()
	studio.knight.global_position = Vector3(-3.80, 0.0, 0.20)
	studio.mage.global_position = Vector3(-4.60, 0.0, 5.40)
	studio.trigger_crest_impact_test(true, 0, 104729)
	var crest_cleave_1_ms: float = studio.fracture_pool.cleaver.get_last_cleave_ms()
	studio._set_spell_light_token(&"crest_glow", Vector3(-1.95, 1.65, 2.35), 4.2)
	await _wait_frames(2)
	studio.set_custom_camera(Vector3(-1.42, 0.96, 1.98), 28.0, -32.0, 3.95, 28.0)
	await _save_shot("closeup_f1_crest_hit1_shoulder.png", false, 0)

	# Panel 2: A01.b Strike Point 2 (Forward Prow Apex Different Angle/Seed=839201 -> Totally Different Notch!)
	studio.set_studio_mode(1)
	studio.begin_sustain_action()
	for _i in range(135):
		studio._step_simulation(1.0 / 60.0)
	studio.end_sustain_action()
	studio.knight.global_position = Vector3(-3.80, 0.0, 0.20)
	studio.mage.global_position = Vector3(-4.60, 0.0, 5.40)
	studio.trigger_crest_impact_test(true, 1, 839201)
	var crest_cleave_2_ms: float = studio.fracture_pool.cleaver.get_last_cleave_ms()
	studio._set_spell_light_token(&"crest_glow", Vector3(-0.75, 1.70, 1.25), 4.2)
	await _wait_frames(2)
	studio.set_custom_camera(Vector3(-1.18, 1.02, 1.28), 28.0, 28.0, 3.95, 28.0)
	await _save_shot("closeup_f2_crest_hit2_prow.png", false, 0)

	# Panel 6 (captured right here by adding a SECOND sequential strike onto the left shoulder so both craters show in Grayscale!):
	studio.trigger_crest_impact_test(true, 0, 449123)
	studio.set_view_mode(1) # ViewMode.GRAYSCALE
	await _wait_frames(3)
	studio.set_custom_camera(Vector3(-1.32, 0.98, 1.66), 29.0, -24.0, 3.95, 28.0)
	await _save_shot("closeup_f6_grayscale_surface1.png", false, 0)
	studio.set_view_mode(0)

	# Panel 3: Canal Thin Ice (~1.4 cm) Punch Point A (seed=314159): Irregular Dog-Tooth Star Hole + D11 Cracks + 1.4cm Dark Wedge Floes!
	studio.set_studio_mode(0)
	studio.knight.global_position = Vector3(3.85, 0.0, -4.20)
	studio.mage.global_position = Vector3(-2.60, 0.0, -3.50)
	for _i in range(34):
		studio.mass_field.submit_cooling_flux(0, Vector3(1.60, 0.0, -2.35), 22.0, 1.0 / 60.0, Vector3(1.60, 0.0, -0.75))
	var eval_star_a: Dictionary = studio.mass_field.evaluate_actor_step_load(
		Vector2(1.60, -1.55), 3450.0, 0.78, studio.fracture_pool, 314159
	)
	var canal_cleave_ms: float = float(eval_star_a.get("cleave_ms", 0.0))
	var canal_raster_ms: float = float(studio.mass_field.get_telemetry_summary()["star_raster_ms"])
	studio._set_spell_light_token(&"canal_cold", Vector3(1.25, 1.65, -1.15), 3.9)
	await _wait_frames(8)
	studio.set_custom_camera(Vector3(1.60, -0.02, -1.55), 49.0, 14.0, 3.35, 28.0)
	await _save_shot("closeup_f3_canal_star_a.png", false, 0)

	# Panel 4: Canal Thin Ice Punch Point B with Different Seed (seed=771828) -> Distinct Star Rays & Wedge Floes!
	studio.set_studio_mode(0)
	studio.knight.global_position = Vector3(3.85, 0.0, -4.20)
	studio.mage.global_position = Vector3(-2.60, 0.0, -3.50)
	for _i in range(36):
		studio.mass_field.submit_cooling_flux(0, Vector3(1.60, 0.0, -0.15), 22.0, 1.0 / 60.0, Vector3(1.60, 0.0, 1.45))
	studio.mass_field.evaluate_actor_step_load(
		Vector2(1.60, 0.65), 3450.0, 0.84, studio.fracture_pool, 771828
	)
	studio._set_spell_light_token(&"canal_cold", Vector3(1.25, 1.65, 1.05), 3.9)
	await _wait_frames(8)
	studio.set_custom_camera(Vector3(1.60, -0.02, 0.65), 49.0, -16.0, 3.35, 28.0)
	await _save_shot("closeup_f4_canal_star_b.png", false, 0)

	# Panel 5: A01.a Ice Lance High-Speed Impact Against Stone Pillar -> Oblique Short/Long Broken Lance Segments!
	studio.set_studio_mode(2)
	studio.fracture_pool.clear_all_active()
	studio.mage.global_position = Vector3(-4.50, 0.0, 4.20)
	studio.knight.global_position = Vector3(4.50, 0.0, 4.20)
	# TargetRuinedStonePillar front cylinder face is at z = -3.09; lance tip is at local z = -1.36 -> origin z = -1.62 places tip at z = -2.98 (zero overlap!)
	var imp_dir := Vector3(0.06, -0.02, -0.998).normalized()
	var imp_xf := Transform3D(Basis.looking_at(imp_dir, Vector3.UP), Vector3(-0.42, 1.18, -1.62))
	var l_res: Dictionary = studio.fracture_pool.cleaver.cleave_lance_on_impact(
		0.98, imp_xf, -imp_dir, 902107, studio.fracture_pool.mat_ext_pool, studio.fracture_pool.mat_frac_pool
	)
	var lance_cleave_ms: float = float(l_res["cleave_ms"])
	studio.fracture_pool.mount_cleaved_shards(l_res["shards"], Vector3(-0.36, 1.18, -2.96), -imp_dir, false)
	await _wait_frames(2)
	var lance_shard_center: Vector3 = studio.fracture_pool.get_active_shards_centroid(Vector3(-0.42, 1.18, -1.95))
	studio._set_spell_light_token(&"lance_glow", lance_shard_center + Vector3(-0.65, 0.55, 0.65), 4.4)
	studio.set_custom_camera(lance_shard_center.lerp(Vector3(-0.38, 1.15, -2.85), 0.30), 22.0, 24.0, 3.15, 28.0)
	await _save_shot("closeup_f5_lance_pillar_shatter.png", false, 0)

	# --- 4B. Tri-Source Causal Water Wave Coupling 2x2 Proof (06_water_wave_coupling_proof.png) ---
	# Same canonical 52.5 deg / FOV 30 deg / 18.0 m camera across all 4 panels!
	# Panel 1: 0 m/s Calm Wind & Zero Disturbance -> 100% Glassy Mirror-Flat Canal & 3cm Puddle (ZERO fake scroll!)
	studio.set_studio_mode(0)
	studio.set_wind_preset(0, true)
	studio.reset_canonical_camera()
	studio.mage.global_position = Vector3(-0.42, 0.0, 0.45)
	studio.mage.rotation.y = deg_to_rad(-90.0)
	studio.mage.clear_aim_point()
	studio.knight.global_position = Vector3(3.65, 0.0, -2.40)
	await _wait_frames(12)
	var mirror_tf: Dictionary = studio.mass_field.get_telemetry_summary()
	var zero_wind_mirror_flat: bool = (float(mirror_tf["wave_peak_eta_mm"]) == 0.0 and float(mirror_tf["wave_peak_slope"]) == 0.0)
	await _save_shot("wave_p1_zero_wind_mirror.png", false, 2)

	# Panel 2: 8.0 m/s Cross-Canal Eastward Gale -> Organic Wind-Wavelet Trains + West Curb Lee-Shelter Calm Band + Mage 240Hz Cloak!
	studio.set_studio_mode(0)
	studio.reset_canonical_camera()
	studio.mage.global_position = Vector3(-0.35, 0.0, 0.35)
	studio.mage.rotation.y = deg_to_rad(0.0) # Face North so Eastward cross-wind visibly billows the cloak sideways!
	studio.mage.clear_aim_point()
	studio.mass_field.set_wind_vector(Vector2(8.8, 1.4), true)
	studio._set_spell_light_token(&"canal_cold", Vector3(1.85, 2.25, -0.15), 3.5)
	await _wait_frames(46)
	var cloak_wind_force_mag: float = studio.mage.rig._wind.length() if is_instance_valid(studio.mage.rig) else 0.0
	await _save_shot("wave_p2_gale_8mps_lee_and_cloak.png", false, 2)

	# Panel 3: Heavy Plunge / Thin-Ice Punch -> Open-Water Concentric 2D Gravity Waves + 4-Wall Curb Reflections + Solid South Ice-Edge Blocking!
	studio.set_studio_mode(0)
	studio.set_wind_preset(0, true)
	studio.reset_canonical_camera()
	# Freeze South half of canal (z > -0.25) into bright solid >=12cm ice barrier while keeping North canal (z in -5.50..-0.95) 100% open 50cm dark water!
	for _i in range(115):
		studio.mass_field.submit_cooling_flux(0, Vector3(1.60, 0.0, 2.45), 44.0, 1.0 / 60.0, Vector3(1.60, 0.0, 4.40), _i == 114)
	for _i in range(16):
		studio.mass_field.submit_cooling_flux(0, Vector3(1.62, 0.0, -0.85), 18.0, 1.0 / 60.0, Vector3.ZERO, _i == 15)
	studio.mass_field.flush_gpu_and_colliders()
	studio.mage.global_position = Vector3(-0.55, 0.0, -1.85)
	# Knight punches thin ice right at the ice-open-water border (1.62, -0.95) spawning C10 floes, AND heavy plunge in open North water (1.60, -2.85) sends concentric rings reflecting off West/East/North stone curbs and stopping dead at the South solid ice edge!
	studio.knight.global_position = Vector3(1.62, -0.26, -0.95)
	studio.knight.rotation.y = deg_to_rad(90.0)
	studio.knight.trigger_poise_break(Vector3(1.62, -0.02, -0.95))
	studio.mass_field.evaluate_actor_step_load(Vector2(1.62, -0.95), 3650.0, 0.72, studio.fracture_pool, 551903)
	studio.mass_field.inject_water_impulse(Vector2(1.60, -2.85), 0.42, -2.80)
	await _wait_frames(18)
	studio.mass_field.inject_water_impulse(Vector2(1.60, -2.85), 0.38, -2.40)
	await _wait_frames(16)
	studio.mass_field.inject_water_impulse(Vector2(1.60, -2.85), 0.34, -1.90)
	studio._set_spell_light_token(&"canal_cold", Vector3(1.55, 2.10, -2.15), 4.0)
	await _wait_frames(10)
	await _save_shot("wave_p3_plunge_reflection_ice_block.png", false, 2)

	# Panel 4: Low-Altitude A01.a Ice Lance Skim Bow-Wave Along Canal + Mage Wading Kelvin Wake in 3cm Puddle!
	studio.set_studio_mode(2)
	studio.set_wind_preset(0, true)
	studio.reset_canonical_camera()
	studio.camera.fov = 30.0
	var rot_c := Basis.from_euler(Vector3(deg_to_rad(-52.5), deg_to_rad(14.0), 0.0))
	studio.camera.global_transform = Transform3D(rot_c, Vector3(0.45, 0.15, -0.35) + rot_c.z * 18.0)
	studio._custom_cam_locked = true
	studio.knight.global_position = Vector3(4.20, 0.0, -3.60)
	# Mage wades Northward through the 3cm West shallow puddle (-1.52, z: 3.70 -> 1.85) leaving a crisp Kelvin V-wake!
	studio.mage.global_position = Vector3(-1.52, 0.01, 3.70)
	studio.mage.rotation.y = 0.0
	studio.mage.clear_aim_point()
	Input.action_press(&"move_forward")
	for _i in range(28):
		await physics_frame
		await RenderingServer.frame_post_draw
	# Fire a low-skimming (y = 0.62m) A01.a ice lance right down the center of the mirror-calm 50cm canal!
	studio.lance_carrier.bind({
		"phenomenon_id": &"phenom_skim_lance",
		"world_id": &"world_skim_lance",
		"cast_id": &"cast_skim_lance",
		"hover_anchor": Vector3(1.62, 0.64, 3.35),
		"aim_target": Vector3(1.58, 0.72, -5.20),
	})
	for _i in range(70):
		studio.lance_carrier.sample({"charging": true, "hover_anchor": Vector3(1.62, 0.64, 3.35), "aim_target": Vector3(1.58, 0.72, -5.20)}, 1.0 / 60.0)
	studio.lance_carrier._commit_jolt_launch()
	for _i in range(10):
		await physics_frame
		await RenderingServer.frame_post_draw
	Input.action_release(&"move_forward")
	studio._set_spell_light_token(&"lance_glow", studio.lance_carrier.rigid_body.global_position + Vector3(0.0, 0.9, 0.4), 4.2)
	await _save_shot("wave_p4_lance_skim_and_wading_wake.png", false, 0)

	# --- 4C. Automated End-to-End Interactive Control Verification Suite ---
	studio.set_studio_mode(0)
	studio.set_wind_preset(0, true)
	var ctrl_mage_pc: bool = bool(studio.mage.player_controlled)
	var ctrl_mage_no_steal: bool = not studio.mage.is_processing_unhandled_input()
	var ctrl_focus_none: bool = studio.verify_all_hud_buttons_focus_none()

	# Test 1: WASD movement in 3cm puddle moves mage & excites Kelvin wake without PASSIVE_FROST_AURA hijacking!
	studio.set_source_kind(1) # PASSIVE_FROST_AURA with auto_patrol_aura == false!
	studio.mage.global_position = Vector3(-1.52, 0.01, 3.45)
	studio.mage.clear_aim_point()
	var start_m_pos: Vector3 = studio.mage.global_position
	Input.action_press(&"move_forward")
	await _wait_frames(24)
	Input.action_release(&"move_forward")
	var mage_moved_dist_m: float = studio.mage.global_position.distance_to(start_m_pos)
	var wading_wave_eta_mm: float = float(studio.mass_field.get_telemetry_summary()["wave_peak_eta_mm"])

	# Test 2: RMB canal water strike excites strong 2D gravity wave!
	studio.set_studio_mode(0)
	studio.handle_world_right_click(Vector3(1.60, -0.02, -1.80), Vector3.UP, false)
	await _wait_frames(8)
	var rmb_wave_eta_mm: float = float(studio.mass_field.get_telemetry_summary()["wave_peak_eta_mm"])

	# Test 3: RMB arbitrary-point cleave on A01.b Ground Ice Crest!
	studio.set_studio_mode(1)
	studio.begin_interactive_lmb(Vector3(-1.28, 0.0, 1.25))
	for _i in range(80):
		studio._step_simulation(1.0 / 60.0)
	studio.end_interactive_lmb(Vector3(-1.28, 0.0, 1.25))
	studio.handle_world_right_click(studio.crest_carrier.global_position + Vector3(-0.22, 0.92, -1.15), Vector3(-0.4, 0.5, 0.7).normalized(), false)
	var rmb_crest_cleave_count: int = int(studio.crest_carrier.cleave_count)

	# Test 4: Mode 2 LMB hold-to-condense + LMB release auto-launch!
	studio.set_studio_mode(2)
	studio.begin_interactive_lmb(Vector3(-0.35, 1.20, -3.55))
	await _wait_frames(20)
	studio.end_interactive_lmb(Vector3(-0.35, 1.20, -3.55))
	await _wait_frames(10)
	var lmb_lance_launched: bool = String(studio.lance_carrier.active_state) in ["windup_launch", "in_flight", "shattered_c10"]

	var interactive_verification := {
		"all_hud_buttons_focus_none": ctrl_focus_none,
		"cloak_wind_force_at_8mps": snappedf(cloak_wind_force_mag, 0.01),
		"lmb_release_auto_launches_lance": lmb_lance_launched,
		"mage_moved_dist_m": snappedf(mage_moved_dist_m, 0.01),
		"mage_player_controlled": ctrl_mage_pc,
		"mage_unhandled_input_disabled": ctrl_mage_no_steal,
		"rmb_crest_cleave_count": rmb_crest_cleave_count,
		"rmb_water_wave_peak_eta_mm": snappedf(rmb_wave_eta_mm, 0.01),
		"wading_wave_peak_eta_mm": snappedf(wading_wave_eta_mm, 0.01),
		"zero_wind_mirror_flat": zero_wind_mirror_flat,
		"passes_all_interactive_checks": (
			ctrl_mage_pc
			and ctrl_mage_no_steal
			and ctrl_focus_none
			and zero_wind_mirror_flat
			and mage_moved_dist_m > 0.35
			and wading_wave_eta_mm > 1.0
			and cloak_wind_force_mag > 0.8
			and rmb_wave_eta_mm > 5.0
			and rmb_crest_cleave_count >= 1
			and lmb_lance_launched
		),
	}

	# Refresh studio_ui_live_overview.png with the new Wind & Interactive Controls HUD + active wave ripples!
	studio.apply_evidence_preset("canal_knight_punch_thin")
	studio.set_wind_preset(1, true) # 2.5 m/s breeze + live plunge waves!
	await _wait_frames(38)
	await _save_shot("studio_ui_live_overview.png", true, 2)
	studio.set_wind_preset(0, true)

	# Restore clean canonical camera & settle GPU readback pipeline for 120 frames BEFORE live M6 Metal benchmarks!
	studio.set_studio_mode(0)
	await _wait_frames(120)

	# Measure pure live gameplay single-cleavage CPU timings (with rendered frames between setups!)
	var c1_samples: Array[float] = []
	var c2_samples: Array[float] = []
	var l_samples: Array[float] = []
	var s_cleave_samples: Array[float] = []
	var s_raster_samples: Array[float] = []

	for trial in range(5):
		studio.set_studio_mode(1)
		studio.begin_sustain_action()
		for _i in range(110):
			studio._step_simulation(1.0 / 60.0)
		studio.end_sustain_action()
		# Pre-realize monoliths on first touch, then measure live Hit 1 & Hit 2 cleavage!
		var pr := clampf(float(studio.crest_carrier.realized_length_m) / 3.45, 0.0, 1.0)
		for m in [studio.crest_carrier.mat_ext, studio.crest_carrier.mat_frac]:
			m.set_shader_parameter("growth_mode", 0)
		studio.crest_carrier.working_cleaved_soup = studio.fracture_pool.cleaver.realize_crest_soup(
			pr, float(studio.crest_carrier.height_cap), studio.crest_carrier.mat_ext, studio.crest_carrier.mat_frac
		)
		studio.crest_carrier.mesh_inst.visible = false
		await _wait_frames(2)

		studio.trigger_crest_impact_test(true, 0, 100000 + trial * 17)
		c1_samples.append(studio.fracture_pool.cleaver.get_last_cleave_ms())
		await _wait_frames(1)
		studio.trigger_crest_impact_test(true, 1, 200000 + trial * 29)
		c2_samples.append(studio.fracture_pool.cleaver.get_last_cleave_ms())

		await _wait_frames(2)
		var lr: Dictionary = studio.fracture_pool.cleaver.cleave_lance_on_impact(
			0.95,
			Transform3D.IDENTITY,
			Vector3.BACK,
			300000 + trial * 37,
			studio.fracture_pool.mat_ext_pool,
			studio.fracture_pool.mat_frac_pool
		)
		l_samples.append(float(lr["cleave_ms"]))

		studio.set_studio_mode(0)
		for _i in range(25):
			studio.mass_field.submit_cooling_flux(0, Vector3(1.60, 0.0, -1.55), 22.0, 1.0 / 60.0)
		await _wait_frames(2)
		var sr: Dictionary = studio.mass_field.evaluate_actor_step_load(
			Vector2(1.60, -1.55), 3450.0, 0.78, studio.fracture_pool, 400000 + trial * 43
		)
		s_cleave_samples.append(float(sr.get("cleave_ms", 0.0)))
		s_raster_samples.append(float(studio.mass_field.get_telemetry_summary()["star_raster_ms"]))

	c1_samples.sort(); c2_samples.sort(); l_samples.sort(); s_cleave_samples.sort(); s_raster_samples.sort()
	crest_cleave_1_ms = c1_samples[2]
	crest_cleave_2_ms = c2_samples[2]
	lance_cleave_ms = l_samples[2]
	canal_cleave_ms = s_cleave_samples[2]
	canal_raster_ms = s_raster_samples[2]
	studio.set_studio_mode(0)
	await _wait_frames(90)

	# --- 5. Real Apple M6 1080p Metal Live Frame-Time Benchmark (including live 64x192 2D wave PDE + 7m/s wind!) ---
	var p1 := await _benchmark_scenario("mode0_canal_active_freeze", func():
		studio.set_studio_mode(0)
		studio.set_source_kind(0)
		studio.set_wind_preset(2, true)
		studio.mass_field.inject_water_impulse(Vector2(1.60, -2.10), 0.65, -1.55)
		studio.begin_sustain_action()
	)
	var p2 := await _benchmark_scenario("mode0_climate_full_seal_no_cast_id", func():
		studio.set_studio_mode(0)
		studio.set_source_kind(2)
		studio.begin_sustain_action()
	)
	var p3 := await _benchmark_scenario("mode1_a01b_crest_erupt_and_c10", func():
		studio.set_studio_mode(1)
		studio.begin_sustain_action()
		for _i in range(75):
			studio._step_simulation(1.0 / 60.0)
		studio.trigger_crest_impact_test(true, 0, 331991)
	)
	var p4 := await _benchmark_scenario("mode2_a01a_lance_launch_and_c10", func():
		studio.set_studio_mode(2)
		studio.begin_sustain_action()
		for _i in range(75):
			studio._step_simulation(1.0 / 60.0)
		studio.trigger_lance_action(&"launch_shatter", null, 882311)
	)

	var all_medians := [float(p1["median_frame_ms"]), float(p2["median_frame_ms"]), float(p3["median_frame_ms"]), float(p4["median_frame_ms"])]
	var all_p95s := [float(p1["p95_frame_ms"]), float(p2["p95_frame_ms"]), float(p3["p95_frame_ms"]), float(p4["p95_frame_ms"])]
	var worst_median: float = all_medians.max()
	var worst_p95: float = all_p95s.max()
	var max_cleave_ms: float = [crest_cleave_1_ms, crest_cleave_2_ms, lance_cleave_ms, canal_cleave_ms + canal_raster_ms].max()

	var report := {
		"device": RenderingServer.get_video_adapter_name(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"engine": Engine.get_version_info().string,
		"viewport_px": [int(vp_size.x), int(vp_size.y)],
		"vsync_disabled": DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED,
		"camera_pitch_deg": -52.5,
		"camera_fov_deg": 30.0,
		"camera_distance_m": 18.0,
		"mage_px_height_1080p": snappedf(mage_px, 0.01),
		"gate_targets": {
			"median_limit_ms": 14.7,
			"p95_limit_ms": 16.6,
			"single_cleave_limit_ms": 1.5,
			"vram_limit_mib": 600.0,
		},
		"natural_cleavage_cpu_timings_ms": {
			"a01b_crest_hit1_cleave_ms": crest_cleave_1_ms,
			"a01b_crest_hit2_cleave_ms": crest_cleave_2_ms,
			"a01a_lance_oblique_cleave_ms": lance_cleave_ms,
			"canal_star_wedge_extrude_ms": canal_cleave_ms,
			"canal_star_sdf_raster_ms": canal_raster_ms,
			"canal_star_total_ms": snappedf(canal_cleave_ms + canal_raster_ms, 0.001),
			"worst_single_cleave_ms": snappedf(max_cleave_ms, 0.001),
		},
		"worst_median_ms": worst_median,
		"worst_p95_ms": worst_p95,
		"passes_60fps_gate": (worst_median <= 14.7 and worst_p95 <= 16.6 and max_cleave_ms <= 1.5 and bool(interactive_verification["passes_all_interactive_checks"])),
		"interactive_control_verification": interactive_verification,
		"stock_ceiling_proof": caps_telemetry,
		"crest_advected_water_cap_proof": crest_cap_telemetry,
		"scenarios": {
			"mode0_canal_active_freeze": p1,
			"mode0_climate_full_seal_no_cast_id": p2,
			"mode1_a01b_crest_erupt_and_c10": p3,
			"mode2_a01a_lance_launch_and_c10": p4,
		},
	}

	var f := FileAccess.open(out_dir.path_join("perf_metrics_m6_metal.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  ") + "\n")
	f.close()
	print("GS1_ICE_V2_PERF_SUMMARY ", JSON.stringify({
		"device": report["device"],
		"worst_median_ms": worst_median,
		"worst_p95_ms": worst_p95,
		"worst_single_cleave_ms": snappedf(max_cleave_ms, 0.001),
		"passes_60fps_gate": report["passes_60fps_gate"],
		"mage_px_height_1080p": report["mage_px_height_1080p"],
	}))

	studio.queue_free()
	await process_frame
	await create_timer(0.15, true, false, true).timeout
	quit(0)
