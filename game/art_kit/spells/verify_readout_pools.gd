extends SceneTree
## Headless coverage for the new ABI, including a real admitted runtime cast.
const Bus = preload("spell_readout_bus.gd")
const DSL = preload("dsl_spell_adapter.gd")
const Media = preload("medium_material_library.gd")
const Spec = preload("spell_presentation_spec.gd")
const Stage = preload("spell_stage.gd")
const Ice = preload("res://art_kit/families/F11_ice_pillar/ice_floe.gd")
const Hall = preload("res://world_law/hall_world.gd")
const Runner = preload("res://world_law/dag_process_runner.gd")
const DAG_DIR := "res://data/magic_v0_5/admitted_dags/"
const BED := Vector3(4.0, -.35, 2.0)

var _total := 0
var _passed := 0
var _voices_started := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(label: String, ok: bool) -> void:
	_total += 1
	if ok:
		_passed += 1
	else:
		push_error(label)


func _document(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DAG_DIR + file))


func _run() -> void:
	for file in DirAccess.get_files_at(DAG_DIR):
		if file.ends_with(".json"):
			var plan := DSL.compile_presentation(_document(file))
			_expect("valid visual plan for " + file, plan != null and plan.valid() \
				and plan.medium_appearance.is_read_only() and plan.carrier_forms.is_read_only())
	_expect("rejects a non-DAG document", DSL.compile_presentation({"operations":[]}) == null)

	var world := Hall.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	var stage := Stage.new()
	world.add_child(stage)
	_expect("warmup is mandatory", not stage.can_begin_presentation())
	stage.warmup_pools()
	stage.warmup_pools()
	var voices := stage.get_node("SpellAudio")
	_expect("fixed warm pools", stage.form_pool.allocated_slots == 40 \
		and stage.effect_pool.allocated_slots >= 144 and voices.get_child_count() == 16)
	var steam := stage.get_node_or_null("steam_0") as GPUParticles3D
	if steam:
		steam.finished.emit()
		_expect("imported one-shot stays alive in the pool", not steam.is_queued_for_deletion())
	voices.voice_started.connect(_on_voice)
	_exercise_packets(stage)
	await _exercise_runtime(world, stage)
	_expect("native object allocation delta remains zero", stage.runtime_allocations_during_cast == 0 \
		and stage.form_pool.pool_misses == 0 and stage.effect_pool.pool_misses == 0)
	_expect("cues reached real pooled WAV players", _voices_started > 2 and voices.get_child_count() == 16)
	print("SPELL_READOUT_POOLS %d/%d passed, shapes=%d effects=%d voices=%d played=%d new_during_cast=%d ice_bakes=%d" % [
		_passed, _total, stage.form_pool.allocated_slots, stage.effect_pool.allocated_slots,
		voices.get_child_count(), _voices_started, stage.runtime_allocations_during_cast, Ice.bake_count])
	world.free()
	quit(0 if _total == _passed else 1)


func _on_voice(_cue: StringName, _event: StringName, voice: AudioStreamPlayer3D) -> void:
	if voice.stream is AudioStreamWAV:
		_voices_started += 1


func _plan() -> Spec:
	const BINDINGS := {
		"arc_front":&"realized_extent", "radial_wave":&"realized_extent",
		"body_cluster":&"body_custody", "surface_sheet":&"phase_fraction",
		"core_orb":&"compression_phase", "open_veil":&"support_pressure",
		"branch_filament":&"conduction_pulse", "optical_lens":&"realized_extent",
	}
	var forms := []
	var media := {Bus.CAST_SCOPE:Media.appearance("air"), &"surface_sheet":Media.appearance("ice")}
	for kind in BINDINGS:
		forms.append({"id":StringName(kind), "step_id":StringName(kind), "kind":StringName(kind),
			"readouts":[BINDINGS[kind]], "width_m":1.5, "arc_mix":0.6, "axis":"down", "layout":"arc"})
	return Spec.create(&"integration_fixture", media, forms, {Bus.CAST_SCOPE:{}}, {}, true)


func _state(stage: Stage, phase: String, step := Bus.CAST_SCOPE, progress := 1.0) -> bool:
	return stage.push_readout(&"cast_lifecycle", {"step_id":step, "stage":phase,
		"progress":progress, "reserve_ratio":progress, "charge_ready":progress > 0.5})


func _exercise_packets(stage: Stage) -> void:
	_expect("start after warmup", stage.begin_presentation(_plan()))
	_expect("validate lifecycle ranges", not _state(stage, "active", Bus.CAST_SCOPE, 1.01))
	_expect("windup", _state(stage, "windup", Bus.CAST_SCOPE, .5) and stage.cast_active)
	_expect("paid reserve readiness drives release without inventing a stored energy bill", stage.push_readout(
		&"stored_release", {"cast_id":"fixture", "process":"arc_front", "reason":"reserve_ready", "ratio":.7}) \
		and stage.readout_bus.latest(&"cast_lifecycle").stage == "release" \
		and is_equal_approx(stage.readout_bus.latest(&"cast_lifecycle").reserve_ratio, .7) \
		and stage.readout_bus.latest(&"stored_release").is_empty())
	var bodies := [Vector3(1, .2, 1), Vector3(2, .35, 1), Vector3(3, .55, 1)]
	var custody := {"step_id":"body_cluster", "medium":"rock", "bodies":bodies,
		"locus":Vector3(2, 0, 1), "aim":Vector3(2, 0, -5), "phase":"active"}
	_expect("publish three custody poses", stage.push_readout(&"body_custody", custody) \
		and stage.readout_presentation().visible_bodies == 3)
	bodies.clear()
	var snapshot := stage.readout_bus.latest(&"body_custody")
	_expect("recursive readout stays detached", snapshot.is_read_only() and snapshot.bodies.is_read_only() \
		and snapshot.bodies.size() == 3)
	custody.bodies = [stage]
	_expect("reject engine objects on value bus", not stage.push_readout(&"body_custody", custody))
	_expect("sample front", stage.push_readout(&"realized_extent", {"step_id":"arc_front", "radius_m":2.3,
		"segment_states":[{"alive":true}, {"alive":false}]}) and stage.readout_presentation().visible_segments == 1)
	_expect("sample radial wave", stage.push_readout(&"realized_extent", {"step_id":"radial_wave", "radius_m":3.5}) \
		and stage.form_pool.find(&"radial_wave") != null)
	_expect("sample conduction route", stage.push_readout(&"conduction_pulse", {"step_id":"branch_filament",
		"nodes":{"a":Vector3.ZERO, "b":Vector3.RIGHT}, "route":["a", "b"], "payload":{}}))
	_expect("sample structural support", stage.push_readout(&"support_pressure", {"step_id":"open_veil",
		"contact_point":Vector3.RIGHT, "normal":Vector3.UP, "active":true, "load_ratio":.6, "pressure_ratio":.8, "punctured":false}) \
		and stage.form_pool.find(&"open_veil") != null)
	_expect("sample contact", stage.push_readout(&"contact_settlement", {"step_id":"arc_front", "medium":"rock",
		"normal":Vector3.UP, "position":Vector3.LEFT, "event":"blocked", "actor_hit":false, "impulse_Ns":22.0}))
	_expect("wind follows signed gravity and finite reach", stage.push_readout(&"realized_extent",
		{"step_id":"optical_lens", "radius_m":4.0, "center":Vector3.ZERO, "delta_g_m_s2":-9.8}) \
		and stage.active_field_wind(Vector3.RIGHT).y < 0 and stage.active_field_wind(Vector3.RIGHT * 6).is_zero_approx())
	_expect("sample compression from physical scales", stage.push_readout(&"compression_phase",
		Bus.compression_sample(500_000_000, 2.8, 400_000_000.0, 5, 12.0)))
	var floe := {"step_id":"surface_sheet", "fraction":1.0, "bed":BED, "footprint":Vector3(2, .4, 4)}
	_expect("sample waterline", stage.push_readout(&"phase_fraction", floe))
	var sheet := stage.form_pool.find(&"surface_sheet")
	_expect("eight prebuilt morphs", sheet != null and sheet.body.sheet.mesh == Ice.warmup() \
		and sheet.body.sheet.mesh.get_blend_shape_count() == 8 and Ice.bake_count == 1)
	floe.bed = BED + Vector3.RIGHT * 4
	_expect("another bed shares the mesh without moving the first sheet", stage.push_readout(&"phase_fraction", floe) \
		and stage.form_pool.has_sheet_at(BED) and stage.form_pool.has_sheet_at(floe.bed) \
		and stage.form_pool.find(&"surface_sheet", floe.bed).body.sheet.mesh == sheet.body.sheet.mesh)
	for i in 600:
		stage.advance(1.0 / 60.0)
	_expect("node completion alone is non-terminal", _state(stage, "completed", &"surface_sheet") and stage.cast_active)
	_expect("cast scope terminates and keeps frozen sheet", _state(stage, "completed") and not stage.cast_active \
		and stage.form_pool.has_sheet_at(BED) and stage.runtime_allocations_during_cast == 0)
	_expect("restart while tails run", stage.begin_presentation(_plan()))
	_state(stage, "windup", Bus.CAST_SCOPE, .2)
	var simultaneous_guides := 0
	for slot in stage.effect_pool.slots:
		if slot.active and slot.kind == &"umbra":
			simultaneous_guides += 1
	_expect("new windup keeps the prior cast's fading guide", simultaneous_guides == 2)
	floe.bed = BED
	floe.fraction = 0.0
	_expect("melt reuses the same slot", stage.push_readout(&"phase_fraction", floe) \
		and stage.form_pool.find(&"surface_sheet") == sheet)
	_state(stage, "interrupted")
	for i in 60:
		stage.advance(1.0 / 60.0)
	_expect("melt recycles slot; no rebake", not stage.form_pool.has_sheet_at(BED) and Ice.bake_count == 1)
	_expect("melting one bed preserves the other", stage.form_pool.has_sheet_at(BED + Vector3.RIGHT * 4))


func _exercise_runtime(world: Hall, stage: Stage) -> void:
	var queue := ChannelReceipt.TickQueue.new()
	var runner := Runner.new()
	world.add_child(runner)
	var mana = world.ledger.open_account("mana", "mana", 200_000_000)
	var rock := RigidBody3D.new()
	rock.position = Vector3(2.0, .2, 0.0)
	rock.gravity_scale = 0.0
	rock.mass = 3.0
	var collider := CollisionShape3D.new()
	collider.shape = SphereShape3D.new()
	rock.add_child(collider)
	world.add_child(rock)
	var record := world.ledger.create_world("test_rock", "fixture", rock)
	record.components.medium_profile = "rock"
	world.ledger.issue_lot("test_rock", "test_rock/lot", "rock", 3_000_000)
	var dag := _document("pure_gravity_gather.json")
	var bindings := {"ledger":world.ledger, "receipt_queue":queue, "hall_world":world,
		"cast_id":"track2-proof", "caster_origin":Vector3(0, 0, 3), "aim_ground":Vector3.ZERO}
	var accepted := DSL.cast_admitted(runner, stage, dag, bindings)
	_expect("real admitted runtime accepts original DAG", accepted and runner.running and stage.cast_active)
	for i in 240:
		if not runner.running:
			break
		await physics_frame
		stage.advance(1.0 / 60.0)
	_expect("real world extent reaches visual field", not stage.readout_bus.latest(&"realized_extent").is_empty())
	var lifecycle := stage.readout_bus.latest(&"cast_lifecycle")
	_expect("runtime completion closes cast + actual tariff", not runner.running and not stage.cast_active \
		and lifecycle.get("stage") == "completed" and mana.available_micro < 200_000_000 \
		and rock.global_position.distance_to(Vector3(2.0, .2, 0.0)) > .1)
