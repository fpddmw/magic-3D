extends Node3D
## Fixed open reach. A unit sweep is bent along the observed trajectory.
@export var stream_id := ""
const Water = preload("res://art_kit/B_media/water/open_water.gdshader")
const Wave = preload("res://art_kit/B_media/water/textures/wave_normal.png")
var material := ShaderMaterial.new()
var _flux: Image
var _texture: ImageTexture


func _ready() -> void:
	visible = false
	var skin := find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	material.shader = Water
	material.set_shader_parameter("wave", Wave)
	skin.material_override = material
	skin.extra_cull_margin = 10
	skin.lod_bias = 6.0


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind != &"flow_transfer" or packet.get("stream_id", "") != stream_id or not packet.has("flux_mg_s"):
		return
	visible = packet.in_flight_mg > 0
	if not visible:
		return
	global_position = packet.source_point
	var rates: PackedFloat32Array = packet.flux_mg_s
	if not _flux or _flux.get_width() != rates.size():
		_flux = Image.create(rates.size(), 1, false, Image.FORMAT_RF)
		_texture = ImageTexture.create_from_image(_flux)
		material.set_shader_parameter("local_flux", _texture)
	for i in rates.size():
		_flux.set_pixel(i, 0, Color(rates[i] / 998000000.0, 0, 0))
	_texture.update(_flux)
	for key in ["launch_m_s", "acceleration_m_s2", "travel_s", "flow_time_s"]:
		material.set_shader_parameter(key, packet[key])
