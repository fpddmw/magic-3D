extends RefCounted

const Bench = preload("spell_bench.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Benchmark = preload("res://art_kit/lighting/perf_benchmark.gd")
const HDR = preload("hdr_probe.gd")
const TICKS := [[49, 59, 63, 68, 76, 86], [3, 42, 61, 81, 126, 278],
	[6, 56, 82, 114, 157, 258], [65, 85, 111, 123, 146, 175]]
const MOTION_COLORS := ["#ffc782", "#78dbe0", "#d4f1ff", "#8b72ec", "#53c4d9"]

var check
var scene: Bench
var root: Window
var path: String


func generate(verifier) -> Dictionary:
	check = verifier._check
	scene = verifier.scene
	root = verifier.root
	path = ProjectSettings.globalize_path("res://../stills")
	var folder_ok := DirAccess.make_dir_recursive_absolute(path) == OK
	check.call("Metal evidence folder", folder_ok)
	var perf := {}
	if "--visual-draft" not in OS.get_cmdline_user_args():
		perf = await _performance()
		verifier._write("spell_bench_perf.json", perf)
	var pitches := {}
	var hdr := {}
	var freeze_samples := {}
	var receiver_peaks := {}
	for index in TICKS.size():
		var take := await _timeline(index)
		pitches[scene.recipe.family] = take.pitch
		receiver_peaks[scene.recipe.family]=take.stone_peak
		check.call(String(scene.recipe.family)+" nonspell surfaces below 1.35",take.stone_peak>0. and take.stone_peak<1.35)
		if index==2: freeze_samples=take.freeze_samples
		if index == 0:
			hdr = take.hdr
	check.call("pre-tonemap stone stays below Glow", hdr.get("stone_peak_rgb", 2.0) < 1.35)
	check.call("pre-tonemap F03 edge exceeds HDR 3.5", hdr.get("core_only_luma", 0.0) > 3.5)
	var lit: Dictionary = hdr.get("takeover_measured_luma_delta", {})
	check.call("F03 takeover lights ground and both actors", lit.get("ground", 0.0) > .015 and
		lit.get("mage", 0.0) > .015 and lit.get("knight", 0.0) > .015 and lit.get("pier",0.)>.015)
	await _material_swatches()
	var result := {"capture_pitches": pitches, "timeline_ticks": TICKS, "linear_hdr_probe": hdr,"waterline_growth":freeze_samples,"nonspell_peak_rgb_by_family":receiver_peaks}
	if not perf.is_empty():
		result["performance"] = perf
	return result


func _timeline(index: int) -> Dictionary:
	scene.load_sample(index)
	await _physics_ticks(12)
	scene.start_spell()
	var previous := 0
	var part := 0
	var hdr := {}
	var receiver_max:=0.
	var camera_pitches: Array[float] = []
	var freeze_samples := {}
	for tick in TICKS[index]:
		if index==2:
			for insert in [63,71,94]:
				if previous<insert and insert<tick:
					await _physics_ticks(insert-previous)
					scene.process_mode=Node.PROCESS_MODE_DISABLED
					await _capture("j08_growth_%d"%insert,8)
					freeze_samples[str(insert)]=_freeze_state()
					scene.process_mode=Node.PROCESS_MODE_INHERIT
					previous=insert
		await _physics_ticks(tick-previous)
		if index==2: freeze_samples[str(tick)]=_freeze_state()
		if index == 2 and part == 5:
			scene.stage.interrupt()
			await _physics_ticks(9)
		camera_pitches.append(scene.lens._pitch)
		var tag := "%s_%02d" % [Bench.RECIPES[index],part+1]
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		await _capture(tag, 8)
		if index == 0 and part == 1:
			hdr = await _measure_hdr()
			receiver_max=hdr.get("stone_peak_rgb",0.)
		if index!=0 and part==2:
			receiver_max=await _nonspell_surface_max()
		if index == 3 and part == 2:
			# Also capture the exact Gate #1 reference transform. The live shot
			# above uses the contracted 35-degree shared camera.
			var camera: Camera3D = scene.lens.camera
			var previous_pose := camera.global_transform
			var look := Vector3(-.30,2.35,-2.8)
			var basis := Basis.from_euler(Vector3(deg_to_rad(-31.5),deg_to_rad(8.0),0.0), EULER_ORDER_YXZ)
			camera.global_transform = Transform3D(basis, look + basis.z*20.8).looking_at(look,Vector3.UP)
			await _capture("t3_gate_camera", 12)
			camera.global_transform = previous_pose
		scene.process_mode = Node.PROCESS_MODE_INHERIT
		part += 1
		previous = tick
	return {"pitch": camera_pitches, "hdr": hdr,"freeze_samples":freeze_samples,"stone_peak":receiver_max}


func _freeze_state() -> Dictionary:
	var ice:Node3D=scene.stage.carrier
	var drawn:=0.
	if is_instance_valid(ice) and is_instance_valid(ice.sheet): drawn=ice.sheet_fill
	return {"ice_mg":scene.law.audit.ice_frozen_mg, "drawn_horizontal_fraction":drawn}


func _read_linear() -> PackedFloat32Array:
	var probe := HDR.new()
	var compositor := Compositor.new()
	compositor.compositor_effects = [probe]
	var result := [PackedFloat32Array()]
	probe.finished.connect(func(data: PackedFloat32Array, _size: Vector2i): result[0] = data)
	scene.lights.world_environment.compositor = compositor
	for i in 100:
		await RenderingServer.frame_post_draw
		if not result[0].is_empty():
			break
	scene.lights.world_environment.compositor = null
	return result[0]


func _measure_hdr() -> Dictionary:
	var before := await _read_linear()
	if before.size() != 1920*1080*4:
		return {"scene_read_error": true}
	var blade: Node3D = scene.stage.carrier
	blade.hide()
	# The F03 material alone is masked. Temporary light, surfaces, fog and
	# the already active ribbon layer are constant between the two readings.
	var without := await _read_linear()
	if without.size() != before.size():
		blade.show()
		return {"masked_read_error": true}
	# The moon is kept in its dimmed state. This independent diagnostic masks
	# only the temporary light, outside the performance samples.
	scene.lights.spell_light.hide()
	var dark := await _read_linear()
	scene.lights.spell_light.show()
	scene.mage.hide()
	scene.knight.hide()
	var actor_mask_reference := await _read_linear()
	# Isolate every visible witness surface in linear HDR. Geometry, illumination,
	# camera and exposure stay fixed. Both dynamic characters are already masked.
	for layer in [scene.stage.ground,scene.stage.shapes,scene.stage.volume,scene.stage.fragments,scene.water]:
		layer.hide()
	var stone_only:=await _read_linear()
	scene.lights.spell_light.hide()
	var stone_dark:=await _read_linear()
	scene.lights.spell_light.show()
	var whole_stone_peak:=0.
	for i in range(1,stone_only.size(),4):
		whole_stone_peak=maxf(whole_stone_peak,stone_only[i])
	for layer in [scene.stage.ground,scene.stage.shapes,scene.stage.volume,scene.stage.fragments,scene.water]:
		layer.show()
	scene.column.hide()
	var pier_mask:=await _read_linear()
	scene.column.show()
	scene.mage.show()
	scene.knight.show()
	blade.show()
	if dark.size()!=before.size() or actor_mask_reference.size()!=before.size() or stone_dark.size()!=before.size() or stone_only.size()!=before.size() or pier_mask.size()!=before.size():
		return {"light_read_error": true}
	var core := 0.0
	var delta := 0.0
	var center_pixel := Vector2i(-1,-1)
	for y in range(140, 900):
		for x in range(310, 1510):
			var at := (y*1920+x)*4
			if before[at] > core and before[at] - without[at] > .40:
				core = before[at]
				center_pixel = Vector2i(x,y)
				delta = before[at]-without[at]
	var stone := 0.0
	var stone_luma := 0.0
	var tiles := []
	var ground_delta := 0.0
	for site in [Vector3(-3.7,.0,2.1), Vector3(.35,.0,1.04), Vector3(1.1,.0,.11),
			Vector3(2.67,.0,1.33), Vector3(3.42,.0,2.18), Vector3(-1.4,.0,-.53)]:
		var pixel := Vector2i(scene.lens.camera.unproject_position(site))
		var local := 0.0
		for y in range(pixel.y-7,pixel.y+8):
			for x in range(pixel.x-7,pixel.x+8):
				if x > 0 and x < 1920 and y > 0 and y < 1080:
					var at := (y*1920+x)*4
					local = maxf(local, stone_only[at+1])
					stone_luma = maxf(stone_luma, stone_only[at])
					ground_delta = maxf(ground_delta, stone_only[at]-stone_dark[at])
		stone = maxf(stone, local)
		tiles.append({"center_px":[pixel.x,pixel.y], "max_rgb":local})
	return {"pass": "Godot Forward+ post-transparent before AgX and Glow", "core_only_luma": core,
		"edge_response_luma_delta": delta, "edge_px": [center_pixel.x,center_pixel.y],
		"stone_peak_rgb":whole_stone_peak, "stone_plus_background_pixels":stone_only.size()/4, "six_regions_peak_rgb":stone, "stone_peak_luma":stone_luma, "stone_regions":tiles, "region_side_px":15,
		"takeover_measured_luma_delta": {
			"ground": ground_delta,
			"pier": _actor_light_delta(scene.column,without,dark,pier_mask),
			"mage": _actor_light_delta(scene.mage, without, dark, actor_mask_reference),
			"knight": _actor_light_delta(scene.knight, without, dark, actor_mask_reference),
		}}


func _nonspell_surface_max() -> float:
	# Mask geometry at the rendering-layer level so real lights nested in an
	# eclipse or a character remain active during the measurement.
	var masks := {}
	for branch:Node3D in [scene.stage.ground,scene.stage.shapes,scene.stage.volume,scene.stage.fragments,
			scene.mage,scene.knight,scene.water]:
		var bodies:=branch.find_children("*","GeometryInstance3D",true,false)
		if branch is GeometryInstance3D: bodies.append(branch)
		for item:GeometryInstance3D in bodies:
			masks[item]=item.layers
			item.layers=0
	var pixels:=await _read_linear()
	for item:GeometryInstance3D in masks: item.layers=masks[item]
	var peak:=0.
	for i in range(1,pixels.size(),4): peak=maxf(peak,pixels[i])
	return peak


func _actor_light_delta(actor: Node3D, light: PackedFloat32Array, dark: PackedFloat32Array,
		no_actors: PackedFloat32Array) -> float:
	var p := Vector2i(scene.lens.camera.unproject_position(actor.global_position + Vector3.UP*1.0))
	var delta := 0.0
	for y in range(p.y-115,p.y+111):
		for x in range(p.x-125,p.x+126):
			if x > 0 and x < 1920 and y > 0 and y < 1080:
				var at := (y*1920+x)*4
				if light[at+2] > no_actors[at+2] + .00002:
					delta = maxf(delta, light[at]-dark[at])
	return delta


func _material_swatches() -> void:
	scene.load_sample(0)
	scene.stage.preview_live_profile(scene.recipe, scene.mage.global_position,
		scene.heading, Vector3.ZERO, Bench.WATER_BED, Bench.POOL_DIMENSIONS)
	scene.stage.ground.hide()
	scene.stage.shapes.hide()
	scene.stage.fragments.hide()
	for original in scene.stage.volume.get_children():
		original.hide()
	var camera: Camera3D = scene.lens.camera
	var atlas_keys := ["ribbon","burst","chill","ring"]
	# Layout lies in world space in front of the neutral fixture.
	for row in atlas_keys.size():
		var texture := load("res://art_kit/spells/textures/fluid_%s_8x8.png" % atlas_keys[row]) as Texture2D
		for column in MOTION_COLORS.size():
			var center := camera.global_position - camera.global_basis.z*10.0
			center += camera.global_basis.x * ((column-2.0)*1.70)
			center += camera.global_basis.y * ((1.5-row)*1.15)
			var card := scene.stage.fluid(texture, center, camera.global_basis.x, camera.global_basis.y,
				Vector2(1.58,1.07), Color(MOTION_COLORS[column]), column, 3.4, 3.05, 1.42, .51)
			card.material_override.set_shader_parameter("frame_index", float(14 + (column*7+row*3)%22))
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	await _capture("fluid_swatches", 12)
	scene.process_mode = Node.PROCESS_MODE_INHERIT


func _performance() -> Dictionary:
	var profiles := {}
	var ground_max := 0.0
	var spell_max := 0.0
	var budget_max := 0.0
	var vram_max := 0.0
	for index in Bench.RECIPES.size():
		scene.load_sample(index)
		await _physics_ticks(14)
		var origin: Vector3 = scene.mage.global_position
		var focal := Vector3(0.26,0.94,0.78)
		if scene.recipe.operation == Spec.Operation.PHASE_CHANGE:
			focal = Bench.WATER_BED + Vector3.UP * Bench.POOL_DIMENSIONS.y
		elif scene.recipe.tier == 3:
			focal = scene.eclipse_origin
		scene.stage.preview_live_profile(scene.recipe, Vector3(origin.x,0,origin.z), scene.heading,
			focal, Bench.WATER_BED, Bench.POOL_DIMENSIONS)
		var runs := await _profile_runs(["baseline", "ground_light", "full"])
		if runs.is_empty():
			return {}
		var repeats := []
		if (runs.baseline.median_ms > 16.6 or runs.ground_light.median_ms > 16.6 or
				runs.ground_light.median_ms - runs.baseline.median_ms < -.25 or
				runs.full.median_ms - runs.ground_light.median_ms < -.25 or
				runs.ground_light.median_ms - runs.baseline.median_ms > 1.5 or
				runs.full.median_ms - runs.ground_light.median_ms > 2.5):
			repeats = [runs, await _profile_runs(["full", "ground_light", "baseline"]),
				await _profile_runs(["ground_light", "baseline", "full"])]
			for attempt in repeats:
				if attempt.is_empty():
					return {}
			runs = {}
			for label in ["baseline","ground_light","full"]:
				var ordered := [repeats[0][label],repeats[1][label],repeats[2][label]]
				ordered.sort_custom(func(a: Dictionary,b: Dictionary): return a.median_ms < b.median_ms)
				runs[label] = ordered[1]
				for entry in ordered:
					vram_max = maxf(vram_max, entry.peak_vram_mib)
		var ground_ms: float = runs.ground_light.median_ms - runs.baseline.median_ms
		var spell_ms: float = runs.full.median_ms - runs.ground_light.median_ms
		profiles[scene.recipe.family] = {"runs":runs,"ground_delta_ms":ground_ms,"body_delta_ms":spell_ms,"repeat_runs":repeats}
		ground_max = maxf(ground_max,ground_ms)
		spell_max = maxf(spell_max,spell_ms)
		budget_max = maxf(budget_max,runs.full.median_ms)
		vram_max = maxf(vram_max,runs.full.peak_vram_mib)
		print("SPELL PROFILE ", scene.recipe.family, " ", JSON.stringify(profiles[scene.recipe.family]))
	var adapter := RenderingServer.get_video_adapter_name()
	check.call("all four Metal profile pairs measured on M6", adapter.contains("Apple M6") and profiles.size() == 4)
	check.call("ground layers within 1.5 ms", ground_max <= 1.5)
	check.call("body layers within 2.5 ms", spell_max <= 2.5)
	check.call("battle median within 11.5 ms", budget_max <= 11.5)
	check.call("battle VRAM within 600 MiB", vram_max <= 600.0)
	return {"adapter":adapter, "driver":"metal", "renderer":"forward_plus", "viewport":[1920,1080],
		"shadow_profile":"2048/SOFT_MEDIUM", "vsync":false, "max_fps":Engine.max_fps,
		"procedure":"per recipe baseline, F16/marks/takeover, full sustained peak. Each run 120 warm plus 360 real intervals. Dominant drift prompts two order-permuted repeats; retain all runs and use the median run for each condition.",
		"peak_full_median_ms":budget_max, "peak_full_vram_mib":vram_max,
		"worst_ground_delta_ms":ground_max, "worst_body_delta_ms":spell_max, "profiles":profiles,
		"thresholds":{"ground_delta_ms":1.5,"body_delta_ms":2.5,"full_median_ms":11.5,"full_redline_ms":16.6,"vram_mib":600}}


func _profile_runs(order: Array) -> Dictionary:
	var runs := {}
	for phase in order:
		scene.stage.set_profile_layers(phase != "baseline", phase == "full")
		var stats := await Benchmark.measure(root, scene.lights, scene)
		if stats.is_empty():
			return {}
		runs[phase] = stats
	return runs


func _capture(tag: String, settle: int) -> void:
	for i in settle:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check.call("Metal frame " + tag, image.get_size() == Vector2i(1920,1080) and image.save_png(path.path_join(tag+".png")) == OK)


func _physics_ticks(count: int) -> void:
	for i in count:
		await scene.get_tree().physics_frame
