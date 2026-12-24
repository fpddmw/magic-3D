extends MultiMeshInstance3D
## Inspection only. One glyph per committed portion. The bright end is
## its current position, the tail indicates velocity, not a recorded path.
const Vectors = preload("portion_vectors.gdshader")
const ROW := 128
var _texture: ImageTexture
var _material := ShaderMaterial.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = QuadMesh.new()
	_material.shader = Vectors
	material_override = _material


func read_stock(air) -> void:
	var data: PackedByteArray = air.reaction.motion_sample()
	var count := data.size() >> 5
	if not count:
		multimesh.visible_instance_count = 0
		return
	if count > multimesh.instance_count:
		multimesh.instance_count = maxi(ROW,nearest_po2(count))
		multimesh.custom_aabb = air.bounds.grow(.5)
		_texture = null
	data.resize(multimesh.instance_count*32)
	var frame := Image.create_from_data(ROW*2,multimesh.instance_count/ROW,false,Image.FORMAT_RGBAF,data)
	if _texture:
		_texture.update(frame)
	else:
		_texture = ImageTexture.create_from_image(frame)
		_material.set_shader_parameter("samples",_texture)
	multimesh.visible_instance_count = count
