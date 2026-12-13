extends Node3D
## One imported mesh, one local material instance and one immutable readout.
## The owning stage chooses the subject. No knowledge of siblings or cast IDs.
@export var subject := ""
@export var carrier: PackedScene
@export var surface: ShaderMaterial
var paint: ShaderMaterial


func _ready() -> void:
	var item := carrier.instantiate()
	add_child(item)
	var model := item.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	paint = surface.duplicate()
	model.material_override = paint
	model.extra_cull_margin = 12.
	model.lod_bias = 18.
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()


func set_clay(enabled: bool) -> void:
	paint.set_shader_parameter("pure_clay", enabled)
