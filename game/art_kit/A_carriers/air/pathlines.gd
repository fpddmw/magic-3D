extends MultiMeshInstance3D
## Pure observation of a velocity field, in world space. Short exposure
## strips follow a history of passive probes, never a geometric emitter.
const Optics = preload("res://art_kit/B_media/air/exposure.gdshader")
const HISTORY := 18
const LIFETIME := 79
var paint := ShaderMaterial.new()
var previous := PackedVector3Array()
var _history: Array[PackedByteArray] = []
var _texture: ImageTexture
var _frame := 0
var _rng := RandomNumberGenerator.new()
var _bounds: AABB
var _count := 0


func _seed() -> Vector3:
	return _bounds.position+Vector3(_rng.randf(),_rng.randf(),_rng.randf())*_bounds.size


func bind(bounds: AABB, count: int) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_count = clampi(count,1,8192)
	_bounds = bounds
	_rng.seed = 82177
	for i in _count: previous.append(_seed())
	var first := _pack(previous)
	for i in HISTORY: _history.append(first)
	paint.shader = Optics
	paint.set_shader_parameter("lifetime",LIFETIME)
	paint.set_shader_parameter("lower",_bounds.position)
	paint.set_shader_parameter("upper",_bounds.end)
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A time cross-section. Neither width nor exposure ever returns to
	# the world. Instance id is only a column in the position history.
	var uv := PackedVector2Array()
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in HISTORY:
		for side in [-1,1]:
			uv.append(Vector2(i,side))
			vertices.append(Vector3(i,side,0.))
		if i>0:
			var j := 2*i
			indices.append_array(PackedInt32Array([j-2,j-1,j,j,j-1,j+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = strip
	multimesh.instance_count = _count
	multimesh.custom_aabb = _bounds.grow(1.)
	_upload()


func _pack(sample: PackedVector3Array) -> PackedByteArray:
	# Metal consumes four channels. Convert only the incoming row.
	var row := Image.create_from_data(_count,1,false,Image.FORMAT_RGBF,sample.to_byte_array())
	row.convert(Image.FORMAT_RGBAF)
	return row.get_data()


func _upload() -> void:
	var texels := PackedByteArray()
	for row in _history: texels.append_array(row)
	var image := Image.create_from_data(_count,HISTORY,false,Image.FORMAT_RGBAF,texels)
	if _texture:
		_texture.update(image)
	else:
		_texture = ImageTexture.create_from_image(image)
		paint.set_shader_parameter("positions",_texture)
	paint.set_shader_parameter("frame",_frame)


func observe(volume, dt: float) -> bool:
	var now: PackedVector3Array = volume.transport(previous,dt)
	if now.size()!=_count: return false
	_frame += 1
	for i in range(_frame%LIFETIME,_count,LIFETIME): now[i] = _seed()
	previous = now
	_history[_frame%HISTORY] = _pack(now)
	_upload()
	return true
