extends Node3D
## One authored cross-section, repeated only at real discontinuities.
## Each atlas column is one world sample, shared by the top and underside.
const SurfaceAsset = preload("res://art_kit/A_carriers/water/channel_skin.glb")
const Water = preload("res://art_kit/B_media/water/shallow_water.gdshader")
const Wave = preload("res://art_kit/B_media/water/textures/wave_normal.png")
const Foam = preload("res://art_kit/B_media/water/textures/foam.png")
@export var stream_id := ""
@export_range(0, 32) var reserve := 8
var _loans: Array[Dictionary] = []


func _ready() -> void:
	for i in reserve:
		_rent().instance.hide()


func _rent() -> Dictionary:
	var node := SurfaceAsset.instantiate()
	add_child(node)
	var mesh := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mat := ShaderMaterial.new()
	mat.shader = Water
	mat.set_shader_parameter("noise_tex", Wave)
	mat.set_shader_parameter("foam_tex", Foam)
	var atlas := Image.create(192, 3, false, Image.FORMAT_RGBAF)
	var tex := ImageTexture.create_from_image(atlas)
	mat.set_shader_parameter("rows", tex)
	mesh.material_override = mat
	mesh.extra_cull_margin = 24.
	mesh.lod_bias = 20.
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var loan := {"instance": node, "mat": mat, "atlas": atlas, "tex": tex}
	_loans.append(loan)
	return loan


func read_flow(kind: StringName, p: Dictionary) -> void:
	if kind != &"flow_transfer" or not p.has("sections") or p.stream_id != stream_id:
		return
	var used := 0
	for strip: Array in p.sections:
		if not strip.any(func(row): return row.depth > .001):
			continue
		var skin := _loans[used] if used < _loans.size() else _rent()
		used += 1
		skin.instance.visible = true
		var img: Image = skin.atlas
		if strip.size() > img.get_width():
			img = Image.create(strip.size(), 3, false, Image.FORMAT_RGBAF)
			skin.atlas = img
			skin.tex.set_image(img)
		for i in strip.size():
			var row: Dictionary = strip[i]
			var at: Vector3 = row.position
			var axis: Vector3 = row.axis
			img.set_pixel(i, 0, Color(at.x, at.y, at.z, row.depth))
			img.set_pixel(i, 1, Color(axis.x, axis.y, axis.z, row.width))
			img.set_pixel(i, 2, Color(row.speed, row.signal_s, row.churn, row.bank_m))
		skin.tex.update(img)
		skin.mat.set_shader_parameter("samples", float(strip.size()))
		skin.mat.set_shader_parameter("detached", strip[0].get("free", false))
		skin.mat.set_shader_parameter("airborne", strip[0].get("air", false))
	for i in range(used, _loans.size()):
		_loans[i].instance.visible = false
