@tool
extends Node3D
## Read-only presentation endpoints shared by open and circular fronts.

signal contact_reported(point: Vector3, normal: Vector3, along: float)

const MOUNT = preload("res://art_kit/effects/mount.gd")
const MAX_SEGMENTS := 16

var skin := ShaderMaterial.new()
var contact_atom: Dictionary
var front_surface: MeshInstance3D
var _materials: Array[ShaderMaterial] = []
var _count := 0
var _states := PackedVector2Array()
var _alive := PackedFloat32Array()
var _disturb := PackedFloat32Array()
var _last_pose := Transform3D.IDENTITY
var _has_pose := false


func _init() -> void:
	_states.resize(MAX_SEGMENTS)
	_states.fill(Vector2(1., 0.))


# Late-mounted spray receives the same snapshot as the front surface.
func bind_segment_material(material: ShaderMaterial) -> void:
	if material not in _materials:
		_materials.append(material)
	material.set_shader_parameter("segment_states", _states)
	material.set_shader_parameter("segment_count", _count)


## N equal UV2.x bins, 8 <= N <= 16. Empty/empty restores a continuous front.
## A malformed packet leaves the last complete snapshot intact.
func apply_segment_states(alive: PackedFloat32Array, disturb: PackedFloat32Array) -> void:
	var count := alive.size()
	if count != disturb.size() or (count != 0 and (count < 8 or count > MAX_SEGMENTS)):
		return
	for i in count:
		if not is_finite(alive[i]) or not is_finite(disturb[i]):
			return
	var changed := count != _count
	var severed := PackedVector2Array()
	for i in count:
		var state := Vector2(clampf(alive[i], 0., 1.), clampf(disturb[i], 0., 1.))
		var just_blocked := _states[i].x > 0. and state.x == 0. and state.y > 0.
		if just_blocked and _has_pose and _count == count:
			if severed.is_empty():
				severed.resize(MAX_SEGMENTS)
			severed[i] = Vector2(_states[i].x, state.y)
		if _states[i] != state:
			_states[i] = state
			changed = true
	if changed:
		_count = count
		for material in _materials:
			material.set_shader_parameter("segment_states", _states)
			material.set_shader_parameter("segment_count", _count)
	if front_surface and front_surface.is_inside_tree():
		if not severed.is_empty():
			leave_torn_sections(severed, count)
		_last_pose = front_surface.global_transform
		_has_pose = count > 0


# A binary stop clears the moving front immediately. Keep only the newly torn
# strips at the last sampled pose for 180 ms, reusing the authored GLB surface.
func leave_torn_sections(severed: PackedVector2Array, count: int) -> void:
	var remnant := MeshInstance3D.new()
	remnant.mesh = front_surface.mesh
	remnant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in front_surface.get_blend_shape_count():
		remnant.set_blend_shape_value(i, front_surface.get_blend_shape_value(i))
	var folds := skin.duplicate() as ShaderMaterial
	folds.set_shader_parameter("segment_count", count)
	folds.set_shader_parameter("segment_states", severed)
	folds.set_shader_parameter("detached_decay", 0.)
	remnant.material_override = folds
	remnant.top_level = true
	get_parent().add_child(remnant)
	remnant.global_transform = _last_pose
	var fade := remnant.create_tween()
	fade.tween_property(folds, "shader_parameter/detached_decay", 1., .18)
	fade.tween_callback(remnant.queue_free)


## SegmentedFront's ordered, read-only snapshot also supplies world-space
## endpoints. Vent once on the live-to-blocked transition at the actual surface.
func set_segment_states(sections: Array[Dictionary]) -> void:
	var count := sections.size()
	if count != 0 and (count < 8 or count > MAX_SEGMENTS):
		return
	_alive.resize(count)
	_disturb.resize(count)
	var contacts := PackedInt32Array()
	for i in count:
		var section := sections[i]
		_alive[i] = 1. if section.alive else 0.
		_disturb[i] = section.disturbed
		var was_alive := _count != count or _states[i].x > 0.
		if was_alive and not section.alive and not section.normal.is_zero_approx():
			contacts.append(i)
	apply_segment_states(_alive, _disturb)
	for i in contacts:
		var section := sections[i]
		contact(section.position, section.normal, (i + .5) / count)


## Host listeners receive the committed contact in world space. Older recipes
## can explicitly mount their own responder and use its returned world node.
func contact(point: Vector3, normal: Vector3, along: float) -> Node3D:
	contact_reported.emit(point, normal, along)
	if contact_atom.is_empty():
		return null
	return MOUNT.at_contact(get_parent(), contact_atom, point, normal)
