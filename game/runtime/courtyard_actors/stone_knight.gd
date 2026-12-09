extends CharacterBody3D

signal state_changed(next_state: StringName)
## The receiver resolves the swing against the current world on this beat.
signal cleave_requested(origin: Vector3, direction: Vector3)
signal staggered(hit_point: Vector3)

const CharacterSupport = preload("res://runtime/character_support.gd")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const HITSTOP_SECONDS := 0.050
const CLEAVE_RANGE := 2.30

@export_range(1.0, 500.0, 0.1, "or_greater", "suffix:kg") var mass := 220.0
@export var max_poise := 120.0
@export var target: Node3D

@onready var rig: Rig = $HumanoidRig
@onready var poise := max_poise

var state: StringName = &"idle"
var snow_stride_scale := 1.0
var _snow_hall: WeakRef
var _drive := Vector3.ZERO
var _kick := Vector3.ZERO
var _poise_recovery_delay := 0.0


func _ready() -> void:
	rig.configure_render_layers(self, 1)
	rig.commit_release.connect(_release_cleave)
	rig.recovery_start.connect(func(): _set_state(&"recovery"))
	rig.clip_finished.connect(_on_clip_finished)


func attach_prop(prop_scene: PackedScene, socket_name: StringName = &"StaffSocket",
		prop_name: StringName = &"EquippedProp") -> Node3D:
	return rig.attach_prop(prop_scene, socket_name, prop_name)


func apply_central_impulse(impulse_Ns: Vector3) -> void:
	apply_world_impulse(impulse_Ns, global_position + Vector3.UP, 0.0)


## Linear impulse is in N·s and the hit point is in world space.
func apply_world_impulse(impulse_Ns: Vector3, hit_point: Vector3, poise_damage: float) -> void:
	if not impulse_Ns.is_finite() or not hit_point.is_finite() or not is_finite(poise_damage):
		return
	_kick += Vector3(impulse_Ns.x, 0.0, impulse_Ns.z) / mass
	velocity.y += impulse_Ns.y / mass
	if poise_damage > 0.0:
		poise = maxf(0.0, poise - poise_damage)
		_poise_recovery_delay = 1.2
		rig.hold_animation(HITSTOP_SECONDS)
		if poise <= 0.0:
			if poise_damage >= max_poise:
				trigger_poise_break(hit_point)
			elif state != &"staggered":
				_enter_stagger(hit_point, &"stagger")


## A world-confirmed severe contact can request the long kneel independently of damage units.
func trigger_poise_break(hit_point: Vector3) -> bool:
	if not hit_point.is_finite() or rig.animation_player.current_animation == &"poise_break":
		return false
	rig.hold_animation(HITSTOP_SECONDS)
	_enter_stagger(hit_point, &"poise_break")
	return true


func _enter_stagger(hit_point: Vector3, clip: StringName) -> void:
	var was_staggered := state == &"staggered"
	_drive = Vector3.ZERO
	poise = 0.0
	_set_state(&"staggered")
	rig.play_clip(clip)
	if not was_staggered:
		staggered.emit(hit_point)


func _physics_process(delta: float) -> void:
	_poise_recovery_delay = maxf(0.0, _poise_recovery_delay - delta)
	if state != &"staggered" and _poise_recovery_delay <= 0.0:
		poise = minf(max_poise, poise + 30.0 * delta)
	snow_stride_scale = 1.0 / (1.0 + _snow_drag())
	var desired := Vector3.ZERO
	var offset := Vector3.ZERO
	if is_instance_valid(target):
		offset = (target.global_position - global_position).slide(Vector3.UP)
	match state:
		&"idle", &"approach":
			if not is_instance_valid(target):
				_set_locomotion(&"idle")
			elif offset.length() > CLEAVE_RANGE:
				_set_locomotion(&"approach")
				_turn(offset, delta * 4.0)
				desired = offset.normalized() * (1.95 * snow_stride_scale)
			else:
				_turn(offset, delta * 4.0)
				_set_state(&"windup")
				rig.play_clip(&"heavy_cleave")
		&"windup":
			# Late windup locks the aim at the omen peak.
			var clock := rig.animation_player
			var omen_time := clock.get_animation(&"heavy_cleave").get_marker_time(&"omen_peak")
			if clock.current_animation_position < omen_time:
				_turn(offset, delta * 2.35)
	_drive = _drive.move_toward(desired, 7.5 * delta)
	var planar := _drive + _kick
	velocity = Vector3(planar.x, velocity.y, planar.z) + get_gravity() * delta
	move_and_slide()
	CharacterSupport.after_slide(self, mass)
	_kick = _kick.move_toward(Vector3.ZERO, 6.8 * delta)
	rig.step(delta * snow_stride_scale if state == &"approach" else delta)


func _snow_drag() -> float:
	if not is_on_floor() or get_slide_collision_count() == 0:
		return 0.0
	var footing: PhysicsBody3D
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		if contact.get_normal().dot(up_direction) >= cos(floor_max_angle):
			footing = contact.get_collider() as PhysicsBody3D
			break
	if not footing:
		return 0.0
	var hall: Node = _snow_hall.get_ref() if _snow_hall else null
	if not is_instance_valid(hall):
		hall = footing
		while hall and not hall.has_method("snow_drag_coefficient"):
			hall = hall.get_parent()
		# The courtyard can keep static architecture beside its HallWorld.
		if not hall:
			hall = get_tree().get_first_node_in_group(&"world_law_hall")
		if hall:
			_snow_hall = weakref(hall)
	return hall.snow_drag_coefficient(global_position, footing) if hall else 0.0


func _turn(offset: Vector3, max_angle: float) -> void:
	if offset.length_squared() > 0.0001:
		var angle := atan2(-offset.x, -offset.z)
		global_rotation.y = rotate_toward(global_rotation.y, angle, max_angle)


func _set_state(next: StringName) -> void:
	if state != next:
		state = next
		state_changed.emit(next)


func _set_locomotion(next: StringName) -> void:
	if next != state:
		_set_state(next)
		rig.play_clip(&"idle" if next == &"idle" else &"move", 0.15)


func _release_cleave() -> void:
	if state == &"windup":
		_set_state(&"heavy_cleave")
		cleave_requested.emit(global_position, -global_basis.z)


func _on_clip_finished(clip: StringName) -> void:
	if clip in [&"stagger", &"poise_break"]:
		poise = max_poise
	if clip in [&"heavy_cleave", &"stagger", &"poise_break"]:
		_set_locomotion(&"idle")
