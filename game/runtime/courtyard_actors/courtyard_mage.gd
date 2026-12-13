extends CharacterBody3D

signal cast_window(beat: StringName, aim_point: Vector3)
## Connect the slice's WorldLaw dispatcher here. The payload is an aim point in world space.
signal cast_requested(aim_point: Vector3)

const CharacterSupport = preload("res://runtime/character_support.gd")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const CAST_TIERS := {1: &"cast_t1_quick", 2: &"cast", 3: &"cast_t3_ritual"}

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
var _pending_wind := Vector3.ZERO
var _action: StringName = &""


func _ready() -> void:
	rig.configure_render_layers(self, 3)
	rig.apply_external_wind(_pending_wind)
	facing = -global_basis.z
	for beat in Rig.BEATS:
		rig.connect(beat, _on_cast_beat.bind(beat))
	rig.clip_finished.connect(_on_clip_finished)


func attach_prop(prop_scene: PackedScene, socket_name: StringName = &"StaffSocket",
		prop_name: StringName = &"EquippedProp") -> Node3D:
	return rig.attach_prop(prop_scene, socket_name, prop_name)


func set_aim_point(point: Vector3, follow_channel := false) -> void:
	_aim_point = point
	if follow_channel and _action == &"channel_loop" and point.is_finite():
		_cast_aim = point


func clear_aim_point() -> void:
	_aim_point = null
	_pointer = null


func apply_external_wind(force_vec: Vector3) -> void:
	if force_vec.is_finite():
		_pending_wind = force_vec
		if is_instance_valid(rig):
			rig.apply_external_wind(force_vec)


func begin_cast(point: Vector3, tier: int = 2) -> bool:
	if not CAST_TIERS.has(tier):
		return false
	return _begin_spell(point, CAST_TIERS[tier])


func begin_channel(point: Vector3, blend := .12) -> bool:
	if not rig.animation_player.has_animation(&"channel_release") or not rig.animation_player.has_animation(&"channel_interrupted"):
		return false
	return _begin_spell(point, &"channel_loop", blend)


func _begin_spell(point: Vector3, clip: StringName, blend := 0.0) -> bool:
	if _action != &"" or not point.is_finite() or not rig.animation_player.has_animation(clip):
		return false
	_cast_aim = point
	_action = clip
	rig.play_clip(clip, blend)
	return true


func end_channel() -> bool:
	if _action != &"channel_loop":
		return false
	_action = &"channel_release"
	rig.play_clip(_action, 0.08)
	return true


func interrupt_channel() -> bool:
	if _action != &"channel_loop" and _action != &"channel_release":
		return false
	if _action == &"channel_release":
		var clock := rig.animation_player
		if clock.current_animation_position >= clock.get_animation(_action).get_marker_time(&"commit_release"):
			return false
	_action = &"channel_interrupted"
	rig.play_clip(_action, 0.07)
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
	if _action != &"" and _action != &"dodge":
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
		&"cast", &"cast_t1_quick", &"cast_t3_ritual", &"channel_loop", &"channel_release", &"channel_interrupted":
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
	if not (_action in CAST_TIERS.values() or _action == &"channel_release"):
		return
	cast_window.emit(beat, _cast_aim)
	if beat == &"commit_release":
		cast_requested.emit(_cast_aim)


func _on_clip_finished(clip: StringName) -> void:
	if clip == _action:
		_action = &""
