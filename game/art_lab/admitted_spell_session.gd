extends Node
## Multi-session scene adapter for positional bindings and the animation/input clock.
## Pre-warms a fixed pool of DAGProcessRunners so concurrent casts allocate zero
## Nodes at cast time (P0-T01, P0-T09), and cast completion releases ONLY that
## cast_id's session slot without killing active phenomena or world entities.
const DAG = preload("res://world_law/dag_process_runner.gd")
const DSL = preload("res://art_kit/stage/dsl_spell_adapter.gd")
const Stage = preload("res://art_kit/stage/spell_stage.gd")
const Hall = preload("res://world_law/hall_world.gd")
const DAG_DIR := "res://data/magic_v0_5/admitted_dags/"
const ALIASES := {
	"f03": "arc_pressure_front", "b1": "guided_rock_volley", "j08": "freeze_water_surface",
	"t3": "gravity_horizon_ritual", "gravity_novice_compact": "pure_gravity_gather",
}
const RUNNER_POOL_SIZE := 6

var runner: DAG
var stage: Stage
var world: Hall
var queue: ChannelReceipt.TickQueue
var aim_node: Node3D
var profile: Dictionary
var cast_id := ""
var last_phenomenon_id := ""
var last_phenomenon_generation := 0
var elapsed := 0.0
var release_after := -1.0
var last_error := ""
var cast_sessions: Dictionary = {}

var _runner_pool: Array[DAG] = []
var _serial := 0
var _mana_id: String
var _documents := {}


func mount(hall: Hall, presentation: Stage, receipts: ChannelReceipt.TickQueue, mana_id: String) -> void:
	world = hall
	stage = presentation
	queue = receipts
	_mana_id = mana_id
	aim_node = Node3D.new()
	aim_node.name = "AdmittedAim"
	world.add_child(aim_node)
	if not world.ledger.world("courtyard_aim"):
		world.ledger.create_world("courtyard_aim", "position_binding", aim_node)
	if world.ledger.knot("aim").is_empty():
		world.ledger.bind_knot("aim", world.ledger.world_address("courtyard_aim", "position"))
	_runner_pool.clear()
	cast_sessions.clear()
	for i in RUNNER_POOL_SIZE:
		var slot_runner := DAG.new()
		slot_runner.name = "DAGProcessRunner" if i == 0 else ("DAGProcessRunner_%d" % i)
		world.add_child(slot_runner)
		_runner_pool.append(slot_runner)
	runner = _runner_pool[0]


func document(id: String) -> Dictionary:
	var canonical: String = ALIASES.get(id, id)
	if not canonical.is_valid_identifier():
		return {}
	if not _documents.has(canonical):
		var file := DAG_DIR + canonical + ".json"
		if not FileAccess.file_exists(file):
			return {}
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
		if not parsed is Dictionary or parsed.get("id") != canonical:
			return {}
		_documents[canonical] = parsed
	return _documents[canonical]


func _acquire_idle_runner() -> DAG:
	for candidate in _runner_pool:
		if is_instance_valid(candidate) and not candidate.running:
			return candidate
	return null


func active_cast_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in cast_sessions:
		var entry: Dictionary = cast_sessions[key]
		var r: DAG = entry.get("runner")
		if is_instance_valid(r) and r.running:
			ids.append(String(key))
	return ids


func session_entry(target_cast_id: String) -> Dictionary:
	return cast_sessions.get(target_cast_id, {})


func start(dag: Dictionary, origin: Vector3, target: Vector3, overrides: Dictionary = {},
		wait_for_beat := false) -> bool:
	if dag.is_empty() or not target.is_finite() or not origin.is_finite() \
			or not is_instance_valid(stage) or not stage.can_begin_presentation():
		return false
	var chosen := _acquire_idle_runner()
	if chosen == null:
		last_error = "runner_pool_exhausted"
		return false
	var heading := origin.direction_to(Vector3(target.x, origin.y, target.z))
	if heading.is_zero_approx():
		heading = Vector3.FORWARD
	aim_node.global_position = target
	var loci := {"origin": origin, "aim": target}
	if overrides.get("override_loci") is Dictionary:
		loci.merge(overrides.override_loci, true)
	var bindings := {
		"ledger": world.ledger,
		"hall_world": world,
		"receipt_queue": queue,
		"caster_origin": origin,
		"aim_ground": target,
		"locus": target,
		"heading": heading,
		"wait_for_beat": wait_for_beat,
		"override_loci": loci,
	}
	for key in overrides:
		if key != "override_loci":
			bindings[key] = overrides[key]
	_serial += 1
	var next_cast_id := String(overrides.get("cast_id", "artlab_%d_%d" % [get_instance_id(), _serial]))
	var next_phen_id := String(overrides.get("phenomenon_id", "phen_%d_%d" % [get_instance_id(), _serial]))
	bindings.cast_id = next_cast_id
	bindings.phenomenon_id = next_phen_id
	var actor := String(overrides.get("actor", "caster"))
	var mana_account := String(overrides.get("mana_account", _mana_id))
	chosen.reset()
	if not DSL.cast_admitted(chosen, stage, dag, bindings, actor, mana_account):
		last_error = chosen.error
		return false
	cast_id = next_cast_id
	last_phenomenon_id = String(stage.last_phenomenon_id)
	last_phenomenon_generation = stage.last_phenomenon_generation
	runner = chosen
	profile = dag.cast_profile
	elapsed = 0.0
	release_after = -1.0
	last_error = ""
	cast_sessions[next_cast_id] = {
		"cast_id": next_cast_id,
		"phenomenon_id": last_phenomenon_id,
		"generation": last_phenomenon_generation,
		"runner": chosen,
		"profile": dag.cast_profile,
		"elapsed": 0.0,
		"release_after": -1.0,
		"dag_id": String(dag.get("id", "")),
	}
	return true


func notify_beat(beat: StringName, target_cast_id := "") -> void:
	if not target_cast_id.is_empty():
		var entry: Dictionary = cast_sessions.get(target_cast_id, {})
		var target_runner: DAG = entry.get("runner")
		if is_instance_valid(target_runner):
			target_runner.notify_beat(beat)
		return
	if is_instance_valid(runner):
		runner.notify_beat(beat)


func release_when_ready(seconds := 0.0, target_cast_id := "", reason := "released") -> void:
	var key := target_cast_id if not target_cast_id.is_empty() else cast_id
	if cast_sessions.has(key):
		var entry: Dictionary = cast_sessions[key]
		var r: DAG = entry.runner
		if is_instance_valid(r) and r.running:
			var minimum: float = entry.profile.get("min_commit_s", 0.0)
			var due := maxf(seconds, minimum + 1.0 / Engine.physics_ticks_per_second)
			entry.release_after = due
			entry.release_reason = reason
			if key == cast_id:
				release_after = due


func release_active_channels(why := "handoff") -> void:
	for entry: Dictionary in cast_sessions.values():
		var r: DAG = entry.get("runner")
		var prof: Dictionary = entry.get("profile", {})
		if is_instance_valid(r) and r.running and prof.get("sustain_mode") == "sustained_channel":
			r.request_release(why)


func advance(dt: float) -> void:
	var finished_ids: Array[String] = []
	for key: String in cast_sessions.keys():
		var entry: Dictionary = cast_sessions[key]
		var r: DAG = entry.runner
		if not is_instance_valid(r) or not r.running:
			finished_ids.append(key)
			continue
		entry.elapsed = float(entry.elapsed) + dt
		var rel := float(entry.release_after)
		if rel >= 0.0 and float(entry.elapsed) >= rel:
			r.request_release(String(entry.get("release_reason", "released")))
			entry.release_after = -1.0
		if key == cast_id:
			elapsed = float(entry.elapsed)
			release_after = float(entry.release_after)
	for done in finished_ids:
		cast_sessions.erase(done)
	stage.advance(dt)


func cancel(target_cast_id := "") -> void:
	if not target_cast_id.is_empty():
		if cast_sessions.has(target_cast_id):
			var entry: Dictionary = cast_sessions[target_cast_id]
			var r: DAG = entry.runner
			if is_instance_valid(r):
				r.cancel()
			cast_sessions.erase(target_cast_id)
		if target_cast_id == cast_id:
			release_after = -1.0
		return
	for key: String in cast_sessions.keys():
		var entry: Dictionary = cast_sessions[key]
		var r: DAG = entry.runner
		if is_instance_valid(r):
			r.cancel()
	cast_sessions.clear()
	if is_instance_valid(runner) and runner.running:
		runner.cancel()
	release_after = -1.0
