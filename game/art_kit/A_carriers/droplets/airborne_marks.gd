extends MultiMeshInstance3D
## A single imported carrier and a single material. It can subscribe
## independently, or share the same read-only texture with another atom.
const DropProjection = preload("res://art_kit/A_carriers/droplets/drop_projection.gd")
@export var subject := "suspension"
@export var carrier: PackedScene
@export_range(1, 64) var samples := 1
var surface: ShaderMaterial
var _projection: DropProjection
var _copies := 1


func _ready() -> void:
	# The atlas contains world positions, including when the observer is
	# attached to a moving node. Do not apply the parent transform twice.
	top_level = true
	global_transform = Transform3D.IDENTITY
	surface = material_override.duplicate()
	material_override = surface
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var model := carrier.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = model.find_children("*", "MeshInstance3D", true, false)[0].mesh
	model.free()
	multimesh.instance_count = samples * DropProjection.ROWS
	multimesh.visible_instance_count = 0
	# World-space positions in the atlas supersede the identity transforms.
	var buffer := PackedFloat32Array()
	buffer.resize(12 * multimesh.instance_count)
	for i in range(0,buffer.size(),12):
		buffer[i] = 1.
		buffer[i+5] = 1.
		buffer[i+10] = 1.
	multimesh.buffer = buffer
	set_density(1.)


func bind(bus: Object, shared: DropProjection = null) -> void:
	if _projection: _projection.updated.disconnect(_refresh)
	_projection = shared if shared else DropProjection.new(subject)
	assert(_projection.subject == subject)
	if not bus.published.is_connected(_projection.read_flow):
		bus.published.connect(_projection.read_flow)
	_projection.updated.connect(_refresh)
	_refresh()


func set_density(gain: float) -> void:
	_copies = clampi(roundi(samples * gain), 0, samples)
	surface.set_shader_parameter("copies", maxi(1,_copies))
	_refresh()


func set_clay(value: bool) -> void:
	surface.set_shader_parameter("clay", value)


func _refresh() -> void:
	if not _projection: return
	if _projection.texture and surface.get_shader_parameter("moments") != _projection.texture:
		surface.set_shader_parameter("moments", _projection.texture)
	if _projection.count:
		multimesh.custom_aabb = _projection.bounds
	multimesh.visible_instance_count = _copies * _projection.count
