extends RefCounted
## Reference input only. A closed mesh in local metres supplies the same
## lower, extent and occupancy.r as a live phase field. No material images.
const Fill = preload("res://art_lab/atomic_studio/hydric/solids/closed_occupancy.glsl")
const BLOCK := 32 # width of a parity word
const RESOLUTION := 192
var field := Texture3DRD.new()
var lower: Vector3
var extent: Vector3
var _image: RID

func build(mesh: Mesh, surface: ShaderMaterial) -> void:
	var box := mesh.get_aabb()
	var pitch := box.size[box.size.max_axis_index()] / float(RESOLUTION - 4)
	if pitch <= 0.0: return
	var size := Vector3i.ONE
	for axis in 3:
		size[axis] = BLOCK * ceili((box.size[axis] / pitch + 4.0) / BLOCK - 0.00001)
	extent = Vector3(size) * pitch
	lower = box.get_center() - 0.5 * extent
	surface.set_shader_parameter("lower", lower)
	surface.set_shader_parameter("extent", extent)
	surface.set_shader_parameter("occupancy", field)
	if RenderingServer.get_rendering_device():
		var faces := mesh.get_faces().to_byte_array()
		RenderingServer.call_on_render_thread(_measure.bind(faces, size, 1.0/pitch))

func _measure(faces: PackedByteArray, n: Vector3i, freq: float) -> void:
	var rd := RenderingServer.get_rendering_device()
	var shader := rd.shader_create_from_spirv(Fill.get_spirv())
	if not shader.is_valid(): return
	var pipeline := rd.compute_pipeline_create(shader)
	var desc := RDTextureFormat.new()
	desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	desc.width = n.x
	desc.height = n.y
	desc.depth = n.z
	desc.format = RenderingDevice.DATA_FORMAT_R16_SFLOAT
	desc.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_image = rd.texture_create(desc, RDTextureView.new())
	var triangles := rd.storage_buffer_create(faces.size(), faces)
	var count_cells := n.x * n.y * n.z
	var bytes := (count_cells * 3 >> 3) + 4*count_cells
	var parity := rd.storage_buffer_create(bytes)
	rd.buffer_clear(parity, 0, bytes)
	var bindings: Array[RDUniform] = []
	for rid: RID in [triangles, parity, _image]:
		var u := RDUniform.new()
		u.binding = bindings.size()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if rid == _image else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.add_id(rid)
		bindings.append(u)
	var inputs := rd.uniform_set_create(bindings, shader, 0)
	var count := faces.size()/36.0
	var settings := PackedFloat32Array([lower.x, lower.y, lower.z, count, freq, freq, freq, 0.0])
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipeline)
	rd.compute_list_bind_uniform_set(list, inputs, 0)
	rd.compute_list_set_push_constant(list, settings.to_byte_array(), 32)
	rd.compute_list_dispatch(list, ceili(count/64.0), 1, 1)
	rd.compute_list_add_barrier(list)
	settings[7] = 1.0
	rd.compute_list_set_push_constant(list, settings.to_byte_array(), 32)
	rd.compute_list_dispatch(list, (n.x+63)>>6, n.y, n.z)
	rd.compute_list_end()
	field.texture_rd_rid = _image
	for rid: RID in [inputs, pipeline, parity, triangles, shader]:
		rd.free_rid(rid)

func release() -> void:
	if RenderingServer.get_rendering_device():
		RenderingServer.call_on_render_thread(_clear)

func _clear() -> void:
	field.texture_rd_rid = RID()
	if _image.is_valid(): RenderingServer.get_rendering_device().free_rid(_image)
	_image = RID()
