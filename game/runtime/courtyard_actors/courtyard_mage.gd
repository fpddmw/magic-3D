extends CharacterBody3D

signal cast_window(beat: StringName, aim_point: Vector3)
## Connect the slice's WorldLaw dispatcher here. The payload is an aim point in world space.
signal cast_requested(aim_point: Vector3)

const CharacterSupport = preload("res://runtime/character_support.gd")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")

@export_range(1.0, 300.0, 0.1, "or_greater", "suffix:kg") var mass := 75.0
@export var player_controlled := true

@onready var rig: Rig = $HumanoidRig
@onready var follow_light: OmniLight3D = $FollowLight

var facing := Vector3.FORWARD
var _drive := Vector3.ZERO
var _kick := Vector3.ZERO
var _aim_point: Variant = null
var _pointer: Variant = null
var _cast_aim := Vector3.ZERO
var _action: StringName = &""


func _ready() -> void:
	rig.configure_render_layers(self, 3)
	facing = -global_basis.z
	for beat in Rig.BEATS:
		rig.connect(beat, _on_cast_beat.bind(beat))
	rig.clip_finished.connect(_on_clip_finished)


func attach_prop(prop_scene: PackedScene, socket_name: StringName = &"StaffSocket",
		prop_name: StringName = &"EquippedProp") -> Node3D:
	return rig.attach_prop(prop_scene, socket_name, prop_name)


func set_aim_point(point: Vector3) -> void:
	_aim_point = point


func clear_aim_point() -> void:
	_aim_point = null
	_pointer = null


func begin_cast(point: Vector3) -> bool:
	if _action != &"" or not point.is_finite():
		return false
	_cast_aim = point
	_action = &"cast"
	rig.play_clip(&"cast")
	return true


func apply_central_impulse(impulse_Ns: Vector3) -> void:
	if not impulse_Ns.is_finite():
		return
	_kick += Vector3(impulse_Ns.x, 0.0, impulse_Ns.z) / mass
	velocity.y += impulse_Ns.y / mass


func _unhandled_input(event: InputEvent) -> void:
	if not player_controlled:
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		var camera := get_viewport().get_camera_3d()
		if camera:
			var cursor: Vector2 = event.position
			var floor_plane := Plane(Vector3.UP, global_position.y)
			_pointer = floor_plane.intersects_ray(
				camera.project_ray_origin(cursor), camera.project_ray_normal(cursor)
			)
	if event.is_action_pressed(&"cast_primary"):
		var aim: Variant = _aim_point if _aim_point != null else _pointer
		if begin_cast(aim if aim != null else global_position + facing * 3.0):
			get_viewport().set_input_as_handled()


func _movement_input() -> Vector3:
	if not player_controlled:
		return Vector3.ZERO
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return Vector3(input.x, 0, input.y)
	var right := Vector3(camera.global_basis.x.x, 0, camera.global_basis.x.z).normalized()
	return right * input.x + right.cross(Vector3.UP) * input.y


func _physics_process(delta: float) -> void:
	var direction := _movement_input()
	var aim: Variant = _aim_point if _aim_point != null else _pointer
	var target := direction
	if _action == &"cast":
		aim = _cast_aim
	if aim != null:
		var offset: Vector3 = aim - global_position
		target = Vector3(offset.x, 0.0, offset.z)
	if _action == &"" and player_controlled and is_on_floor() and Input.is_action_just_pressed(&"dodge"):
		_action = &"dodge"
		rig.play_clip(&"dodge")
		target = direction if not direction.is_zero_approx() else facing
		_turn(target, TAU)
	elif _action != &"dodge":
		_turn(target, 13.0 * delta)

	var desired := direction * 3.8
	var acceleration := 12.0
	match _action:
		&"cast":
			desired *= 0.20
		&"dodge":
			var clock := rig.animation_player
			var fraction := clock.current_animation_position / clock.get_animation(&"dodge").length
			desired = facing * (6.6 if fraction < 0.54 else 0.5)
			acceleration = 30.0
	_drive = _drive.move_toward(desired, acceleration * delta)
	var planar := _drive + _kick
	velocity = Vector3(planar.x, velocity.y, planar.z) + get_gravity() * delta
	move_and_slide()
	CharacterSupport.after_slide(self, mass)
	_kick = _kick.move_toward(Vector3.ZERO, 7.5 * delta)

	if _action == &"":
		var clip: StringName = &"move" if get_real_velocity().slide(Vector3.UP).length() > 0.18 else &"idle"
		if rig.animation_player.current_animation != clip:
			rig.play_clip(clip, 0.12)
	rig.step(delta)


func _turn(direction: Vector3, max_angle: float) -> void:
	if direction.length_squared() > 0.0001:
		var angle := atan2(-direction.x, -direction.z)
		global_rotation.y = rotate_toward(global_rotation.y, angle, max_angle)
		facing = -global_basis.z


func _on_cast_beat(beat: StringName) -> void:
	if _action != &"cast":
		return
	cast_window.emit(beat, _cast_aim)
	if beat == &"commit_release":
		cast_requested.emit(_cast_aim)


func _on_clip_finished(clip: StringName) -> void:
	if clip == _action:
		_action = &""
