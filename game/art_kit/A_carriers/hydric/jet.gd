extends "res://art_kit/A_carriers/hydric/part.gd"
## OpenWaterReach samples are fluxes in mg/s, not opacity or normalized progress.
var image: Image
var profile: ImageTexture


func read(kind: StringName, p: Dictionary) -> void:
	if kind != &"flow_transfer" or p.get("stream_id") != subject or not p.has("flux_mg_s"):
		return
	var rates: PackedFloat32Array = p.flux_mg_s
	visible = false
	for rate in rates:
		if rate > 0.:
			visible = true
			break
	if not visible:
		return
	if not image or image.get_width() != rates.size():
		image = Image.create(rates.size(), 1, false, Image.FORMAT_RF)
		profile = ImageTexture.create_from_image(image)
		paint.set_shader_parameter("flux", profile)
	for i in rates.size():
		image.set_pixel(i, 0, Color(rates[i] / 998000000., 0., 0.))
	profile.update(image)
	global_position = p.source_point
	for key in ["launch_m_s", "acceleration_m_s2", "travel_s", "flow_time_s"]:
		paint.set_shader_parameter(key, p[key])
