extends MeshInstance3D
func configure(dimensions:Vector2,kind:int)->void:
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane:=PlaneMesh.new()
	plane.size=dimensions
	mesh=plane
	var ink:=ShaderMaterial.new()
	ink.shader=preload("scar.gdshader")
	ink.set_shader_parameter("mineral",preload("res://art_kit/media/rock/textures/slate_brush_stylized.png"))
	ink.set_shader_parameter("fault",preload("res://art_kit/effects/X13_load_cracks/load_crack_mask.png"))
	ink.set_shader_parameter("kind",kind)
	ink.render_priority=3
	material_override=ink
