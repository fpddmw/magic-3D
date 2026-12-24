extends MultiMeshInstance3D
## A single population of surface marks OR ejecta. All clocks come from
## committed observations so pause, re-aiming and clay cannot age them.
@export var subject := ""
@export var carrier: PackedScene
@export var surface: ShaderMaterial
@export_range(32,4096) var capacity := 480
@export var lifetime_s := .78
@export var sensitivity := 1.
var paint: ShaderMaterial
var time := 0.
var cursor := 0
var last := -INF
var _generation := -1
var _revision := -1
var random := RandomNumberGenerator.new()


func _ready() -> void:
	var model := carrier.instantiate()
	var target: Mesh = model.find_children("*","MeshInstance3D",true,false)[0].mesh
	model.free()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = target
	multimesh.instance_count = capacity
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint = surface.duplicate()
	material_override = paint
	top_level = true
	global_transform = Transform3D.IDENTITY
	extra_cull_margin = 2.
	reset_source()


func reset_source() -> void:
	last = -INF
	time = 0.
	cursor = 0
	_revision = -1
	_generation = -1
	random.seed = hash(surface.resource_path)
	multimesh.visible_instance_count = 0
	paint.set_shader_parameter("clock_s",time)
	paint.set_shader_parameter("lifetime_s",lifetime_s)


func stamp(pose: Transform3D, parameters: Color, tint: Color) -> int:
	var slot := cursor
	multimesh.set_instance_transform(slot,pose)
	multimesh.set_instance_custom_data(slot,parameters)
	multimesh.set_instance_color(slot,tint)
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count,slot+1)
	cursor = (slot+1)%capacity
	last = time
	return slot


func read_surface(kind: StringName, packet: Dictionary) -> void:
	if kind!=&"surface_motion" or (subject and packet.world_id!=subject): return
	if packet.world_generation<_generation: return
	if packet.world_generation!=_generation:
		reset_source()
		_generation = packet.world_generation
	if packet.revision<=_revision: return
	_revision = packet.revision
	time += packet.dt_s
	paint.set_shader_parameter("clock_s",time)
	expose(packet)
	if time-last>lifetime_s: multimesh.visible_instance_count = 0


func expose(_packet: Dictionary) -> void:
	pass
