extends SceneTree
## Run from the scoped project; optional args supply an absolute evidence folder.

const Bench = preload("spell_bench.gd")
const Scene = preload("SpellBench.tscn")
const Evidence = preload("spell_evidence.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const ExpectedBeats := ["windup_start", "omen_peak", "commit_release", "recovery_start", "recovery_end"]
const ExpectedCues := ["draw", "impact", "tail"]

var checks := {}
var scene: Bench
var audit := {}
var folder: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://../../../docs/art_assets/evidence/spell_bench")
	DirAccess.make_dir_recursive_absolute(folder)
	scene = Scene.instantiate()
	root.add_child(scene)
	scene.set_process_unhandled_key_input(false)
	scene.automatic_cross = true
	_check("Godot 4.5.1 and Jolt", Engine.get_version_info().hex == 0x040501 and
		ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	_check("production actors and CC0 animation libraries", scene.valid_assets)
	_check("five motion signatures exposed", Spec.Motion.size() == 5)
	var render_config: Dictionary = scene.lights.audit_render_quality(scene)
	_check("initial shared quality and tier", render_config.ok and render_config.shadow_size == 2048 and
		render_config.shadow_filter == "SOFT_MEDIUM")
	var samples := {}
	for index in Bench.RECIPES.size():
		await _ticks(1)
		scene.load_sample(index)
		var name := String(scene.recipe.family)
		var operation := scene.recipe.operation
		var pitch_min := 52.5
		var peak_gain := 0.0
		var saved_moon: float = scene.lights.moonlight.light_energy
		var darkness := saved_moon
		var drawn_ice:=0.
		var max_veils:=0
		var after := 330 if operation == Spec.Operation.GUIDED_MOTION else 280
		await _ticks(12)
		scene.start_spell()
		for frame in after:
			await physics_frame
			if operation==Spec.Operation.PHASE_CHANGE and is_instance_valid(scene.stage.carrier) and is_instance_valid(scene.stage.carrier.sheet):
				var sheet:MeshInstance3D=scene.stage.carrier.sheet
				if sheet.mesh and sheet.is_visible_in_tree(): drawn_ice=maxf(drawn_ice,scene.stage.carrier.sheet_fill)
			if operation==Spec.Operation.FIELD: max_veils=maxi(max_veils,scene.stage.veils.size())
			pitch_min = minf(pitch_min, scene.lens._pitch)
			peak_gain = maxf(peak_gain, scene.lights.spell_light.light_energy)
			darkness = minf(darkness, scene.lights.moonlight.light_energy)
			if operation == Spec.Operation.PHASE_CHANGE and scene.law.audit.actor_crossed and scene.law.audit.ice_after_cancel_mg == 0:
				scene.stage.interrupt()
		var observed: Dictionary = scene.law.audit.duplicate(true)
		observed["beat_order"] = scene.beats.duplicate()
		observed["audio_order"] = scene.cues.duplicate()
		observed["min_pitch_deg"] = snappedf(pitch_min, .01)
		observed["return_pitch_deg"] = snappedf(scene.lens._pitch, .01)
		observed["takeover_peak_energy"] = peak_gain
		observed["minimum_moon_energy"] = darkness
		_check(name + " all five animation beats", scene.beats == ExpectedBeats)
		_check(name + " all three audio cues", scene.cues == ExpectedCues)
		_check(name + " takeover and restoration", peak_gain > 0.0 and darkness < saved_moon and
			is_equal_approx(scene.lights.moonlight.light_energy, saved_moon))
		match operation:
			Spec.Operation.FRONT:
				var lane: Dictionary = observed.partial_front
				_check("pressure front blocks on one wing", observed.first_column_time_s >= 0.0 and
					lane.get("blocked", 0) > 0 and lane.get("left_alive", 0) >= 3)
				_check("surviving wing reaches knight later", observed.first_actor_time_s > observed.first_column_time_s and observed.actor_stagger)
				_check("50 ms local hitstop", is_equal_approx(observed.actor_hitstop_ms, 50.0) and is_equal_approx(Engine.time_scale, 1.0))
				observed["core_linear_peak"] = _core_luminance(scene.recipe)
				_check("F03 HDR core headroom", observed.core_linear_peak > 1.5)
			Spec.Operation.GUIDED_MOTION:
				_check("paid guides lift old rock bodies", observed.rock_peak_lift_m > .55 and observed.receipts.get("guided_motion", 0) > 0)
				_check("Jolt registered rock contact", observed.rock_contacts.size() > 0 and observed.rock_peak_speed_m_s > 2.0)
				_check("launched rocks re-land, still bound to original lots", observed.rocks_released and observed.rocks_grounded.size() == scene.rocks.size())
			Spec.Operation.PHASE_CHANGE:
				_check("optical ice sheet completes on the supported lot",drawn_ice>=.999)
				_check("paid phase change conserved water lot", observed.ice_frozen_mg == scene.law.ground_mg and
					observed.ice_signed_thermal_uJ == -scene.law.ground_mg * 334000)
				_check("mage supported while crossing real ice", observed.actor_support_samples > 0 and observed.actor_crossed)
				_check("cancel keeps the supported ice mass", observed.ice_after_cancel_mg == scene.law.ground_mg)
			Spec.Operation.FIELD:
				_check("three curved gather veils present",max_veils==3)
				_check("funded inward field moved original stones", observed.field_attached and observed.field_rock_receipts > 0 and observed.field_rock_ascent_m > .35)
				_check("omen tilts to 35 and naturally restores", absf(pitch_min-35.0)<.1 and absf(scene.lens._pitch-52.5)<.1)
		samples[name] = observed
		print("SPELL SAMPLE ", name, " ", JSON.stringify(observed))
	scene.load_sample(3)
	await _ticks(12)
	scene.start_spell()
	await _ticks(111)
	var interrupt_pitch: float = scene.lens._pitch
	scene.stage.interrupt()
	await _ticks(52)
	_check("T3 interruption releases field and camera", scene.law.audit.field_cancelled and
		scene.law.field and scene.law.field.effect.remaining_micro == 0 and
		absf(interrupt_pitch-35.0)<.15 and absf(scene.lens._pitch-52.5)<.1)
	_check("T3 interruption clears the temporary umbra", not is_instance_valid(scene.stage._umbra_mark))
	audit = {"asset_source": "character_glb" if scene.valid_assets else "proxy", "motion_source": scene.mage.rig.motion_source,
		"render_quality": render_config, "samples": samples,
		"t3_interrupt": {"at_pitch_deg": interrupt_pitch, "restored_deg": scene.lens._pitch, "cancelled": scene.law.audit.field_cancelled},
		"texture_bake": JSON.parse_string(FileAccess.get_file_as_string("res://art_kit/spells/textures/fluid_bake.json"))}
	_atlas_checks()
	audit["checks"] = checks
	if DisplayServer.get_name() != "headless" and not checks.values().has(false):
		await _metal()
	_write("spell_bench_audit.json", audit)
	print("SPELL BENCH RESULT ", JSON.stringify(checks))
	scene.queue_free()
	await process_frame
	quit(1 if checks.values().has(false) else 0)


func _metal() -> void:
	var writer := Evidence.new()
	audit["metal"] = await writer.generate(self)


func _atlas_checks() -> void:
	var atlases: Dictionary = audit.texture_bake.atlases
	for primitive in atlases:
		var path := "res://art_kit/spells/textures/fluid_%s_8x8.png" % primitive
		var image := Image.new()
		image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
		var grey: bool = not image.is_empty() and image.get_size() == Vector2i(1024, 1024)
		if grey:
			var bytes := image.get_data()
			for i in range(0,bytes.size(),3):
				if bytes[i] != bytes[i+1] or bytes[i] != bytes[i+2]:
					grey = false
					break
		var sidecar := ConfigFile.new()
		_check(primitive + " greyscale OpenVDB 64 tiles", grey and atlases[primitive].distinct == 64)
		_check(primitive + " imported VRAM and mips", sidecar.load(path+".import") == OK and
			sidecar.get_value("params","compress/mode",0) == 2 and sidecar.get_value("params","mipmaps/generate",false))


func _core_luminance(spec: Spec) -> float:
	var color := spec.core_color.srgb_to_linear()
	return Vector3(color.r, color.g, color.b).dot(Vector3(.2126,.7152,.0722)) * spec.core_hdr


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _write(name: String, result: Dictionary) -> void:
	var out := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify(result, "\t") + "\n")
		out.close()
	else:
		_check("write " + name, false)


func _check(name: String, ok: bool) -> void:
	checks[name] = ok
	if not ok:
		printerr("SPELL BENCH FAIL ", name)
