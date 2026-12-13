extends Node3D
## Operator controls. The camera and scenery are interchangeable with other benches.
const Stage = preload("res://art_kit/stage/spell_stage.gd")
const Weight = preload("res://art_kit/architecture/belfry/Weight.tscn")

@onready var stage: Stage = $Stage
@onready var fixture = $Flow
@onready var setting = $BelfrySetting
@onready var camera: Camera3D = $BelfrySetting/Camera
@onready var hints: Label = $Guide/Hints
@onready var operator: AnimationPlayer = $Operator
var _context: Dictionary
var retract := false
var _east_start: float
var reflector


func _deck_bounds() -> Array[Vector4]:
	var surfaces: Array[Vector4] = []
	for shape: CollisionShape3D in setting.find_children("Deck", "CollisionShape3D", true, false):
		var deck := shape.global_position
		var extent := (shape.shape as BoxShape3D).size * 0.5
		surfaces.append(Vector4(deck.x - extent.x, deck.z - extent.z, deck.x + extent.x, deck.z + extent.z))
	return surfaces


func _ready() -> void:
	_east_start = setting.get_node("East").position.x
	stage.warmup_pools()
	stage.configure_surface_bounds(_deck_bounds())
	var handle := stage.begin_phenomenon(&"spring", null, "terrain")
	_context = {
		"phenomenon_id": handle.phenomenon_id,
		"phenomenon_generation": handle.generation,
		"step_id": "transfer"
	}
	if not fixture.connect_ports(
		setting.get_node("West/Mouth").global_position,
		setting.get_node("East/Mouth").global_position,
		stage.readout_bus,
		_context
	):
		push_error("Could not initialize the reservoir and receiver")
		set_physics_process(false)
		return


func _exit_tree() -> void:
	$Air.stop()
	Stage.Audio.drain_stopped_playback()


func _move_abutment(dt: float) -> void:
	var support: Node3D = setting.get_node("East")
	var target := _east_start + (3.0 if retract else 0.0)
	if is_equal_approx(support.position.x, target):
		return
	# Teleporting a StaticBody3D does not wake its sleeping Jolt contacts.
	# Only wake touching bodies. The solver supplies all impulses and torque.
	for node in get_tree().get_nodes_in_group("world_body"):
		if node is RigidBody3D and node.sleeping and node.contact_monitor:
			for other in node.get_colliding_bodies():
				if support.is_ancestor_of(other):
					node.sleeping = false
					break
	support.position.x = move_toward(support.position.x, target, 1.65 * dt)
	stage.terrain_overlay.set_support_rects(_deck_bounds())
	if fixture.has_method("aim"):
		fixture.aim(
			setting.get_node("West/Mouth").global_position, setting.get_node("East/Mouth").global_position
		)


func _on_plane(at: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(at)
	var ray := camera.project_ray_normal(at)
	return origin + ray * ((fixture.center.z - origin.z) / ray.z)


func drop_weight(at: Vector3) -> RigidBody3D:
	var weight := Weight.instantiate() as RigidBody3D
	add_child(weight)
	weight.global_position = at
	if reflector:
		var mirrors: Array[MeshInstance3D] = []
		mirrors.append_array(weight.find_children("*", "MeshInstance3D", true, false))
		reflector.add_emitters(mirrors)
	return weight


func _reflect_banks() -> void:
	var pool = $BelfrySetting/Courses/Pool
	reflector = preload("res://art_kit/B_media/water/water_emitter_reflection.gd").new()
	add_child(reflector)
	var mirrors: Array[MeshInstance3D] = []
	for bank in [setting.get_node("West"), setting.get_node("East")]:
		mirrors.append_array(bank.find_children("*", "MeshInstance3D", true, false))
	reflector.bind(pool.find_children("*", "MeshInstance3D", true, false), camera, mirrors)
	pool.pool = reflector.shared
	var reflection: Environment = reflector.reflected_eye.environment
	reflection.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	reflection.ambient_light_color = Color(.5, .63, .81)
	reflection.ambient_light_energy = .65
