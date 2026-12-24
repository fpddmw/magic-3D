extends "res://art_kit/A_carriers/hydric/part.gd"
## A signed pressure exposure, independent of motes, sound and scattering.
## The wave is entirely in the observations. Never store a pulse clock here.
var _field := Texture3DRD.new()
var _rid: RID
var active := false


func _ready() -> void:
	super()
	top_level = true
	global_transform = Transform3D.IDENTITY
	paint.set_shader_parameter("occupancy",_field)


func observe(volume) -> bool:
	active = volume.observed.pulse_m_s>.032
	if not active or not RenderingServer.get_rendering_device(): return true
	var packet: PackedByteArray = volume.pulse_samples()
	var box: AABB = volume.bounds
	var n := Vector3i((box.size/volume.h).round())
	if packet.size()!=16*n.x*n.y*n.z: return false
	paint.set_shader_parameter("lower",box.position)
	paint.set_shader_parameter("extent",box.size)
	paint.set_shader_parameter("pitch",volume.h)
	RenderingServer.call_on_render_thread(_upload.bind(n,packet))
	return true


func _upload(n: Vector3i, packet: PackedByteArray) -> void:
	var rd := RenderingServer.get_rendering_device()
	if not _rid.is_valid():
		var desc := RDTextureFormat.new()
		desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
		desc.width = n.x
		desc.height = n.y
		desc.depth = n.z
		desc.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
		desc.usage_bits = RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		_rid = rd.texture_create(desc,RDTextureView.new())
		_field.texture_rd_rid = _rid
	rd.texture_update(_rid,0,packet)


func _exit_tree() -> void:
	if RenderingServer.get_rendering_device(): RenderingServer.call_on_render_thread(_release)


func _release() -> void:
	_field.texture_rd_rid = RID()
	if _rid.is_valid(): RenderingServer.get_rendering_device().free_rid(_rid)
