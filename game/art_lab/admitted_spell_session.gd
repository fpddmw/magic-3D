extends Node
## Scene adapter for positional bindings and the animation/input clock.
const DAG = preload("res://world_law/dag_process_runner.gd")
const DSL = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Stage = preload("res://art_kit/spells/spell_stage.gd")
const Hall = preload("res://world_law/hall_world.gd")
const DAG_DIR := "res://data/magic_v0_5/admitted_dags/"
const ALIASES := {"f03":"arc_pressure_front", "b1":"guided_rock_volley", "j08":"freeze_water_surface",
	"t3":"gravity_horizon_ritual", "gravity_novice_compact":"pure_gravity_gather"}

var runner: DAG
var stage: Stage
var world: Hall
var queue: ChannelReceipt.TickQueue
var aim_node: Node3D
var profile: Dictionary
var cast_id := ""
var elapsed := 0.0
var release_after := -1.0
var last_error := ""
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
	world.ledger.create_world("courtyard_aim", "position_binding", aim_node)
	world.ledger.bind_knot("aim", world.ledger.world_address("courtyard_aim", "position"))
	runner = DAG.new()
	runner.name = "DAGProcessRunner"
	world.add_child(runner)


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


func start(dag: Dictionary, origin: Vector3, target: Vector3, overrides: Dictionary = {},
		wait_for_beat := false) -> bool:
	if dag.is_empty() or not target.is_finite() or not origin.is_finite() or runner.running \
			or not stage.can_begin_presentation():
		return false
	var heading := origin.direction_to(Vector3(target.x, origin.y, target.z))
	if heading.is_zero_approx():
		heading = Vector3.FORWARD
	aim_node.global_position = target
	var bindings := {"ledger":world.ledger, "hall_world":world, "receipt_queue":queue,
		"caster_origin":origin, "aim_ground":target, "locus":target, "heading":heading,
		"wait_for_beat":wait_for_beat, "override_loci":{"origin":origin}}
	bindings.merge(overrides, true)
	_serial += 1
	cast_id = "artlab_%d_%d" % [get_instance_id(), _serial]
	bindings.cast_id = cast_id
	runner.reset()
	if not DSL.cast_admitted(runner, stage, dag, bindings, "caster", _mana_id):
		last_error = runner.error
		return false
	profile = dag.cast_profile
	elapsed = 0.0
	release_after = -1.0
	last_error = ""
	return true


func notify_beat(beat: StringName) -> void:
	runner.notify_beat(beat)


func release_when_ready(seconds := 0.0) -> void:
	if runner.running:
		var minimum: float = profile.get("min_commit_s", 0.0)
		release_after = maxf(seconds, minimum + 1.0 / Engine.physics_ticks_per_second)


func advance(dt: float) -> void:
	if runner.running:
		elapsed += dt
		if release_after >= 0.0 and elapsed >= release_after:
			runner.request_release()
			release_after = -1.0
	stage.advance(dt)


func cancel() -> void:
	runner.cancel()
	release_after = -1.0
