extends RefCounted
## The two looks are for checking the same moving surface. The flat hues
## are the identification colours of the 781 patterns.
const TICKET := {
	"A1":"b4b9ba", "A2":"bab1a8", "A3":"bab1a8", "B1":"657e99",
	"C1":"bf9185", "C2":"83afbf", "C3":"79aa9c", "C4":"d6b074",
	"C5":"dba598", "C6":"91b7c8", "D1":"355568", "D2":"436a78",
	"D3":"527988", "F2":"7db6b6", "E1":"d6c2a4", "F1":"ddb079",
	"G1":"b6a2ca", "G2":"cea9b3", "H1":"c59763"
}


static func put(s, pieces: bool, grid := false, grazing := false) -> void:
	s.guide.shader=preload("res://art_lab/old_sea/stride/plinth.gdshader")
	s.lighting(4,grid)
	var env: Environment=s.eye.environment
	env.background_color=Color("2d373e")
	env.ambient_light_color=Color("dce3ec")
	env.ambient_light_energy=.111
	env.tonemap_exposure=1.0
	env.ssao_radius=.102
	env.ssao_intensity=4.28
	env.ssao_power=2.24
	env.ssao_light_affect=.93
	env.ssao_detail=1.72
	env.ssao_horizon=.025
	s.guide.set_shader_parameter("horizon",env.background_color)
	s.guide.set_shader_parameter("marble",Color("60696e"))
	s.guide.set_shader_parameter("far_tone",Color("363e47"))
	var key=s.get_node("Key")
	var edge=s.get_node("Rim")
	var bounce=s.get_node("Fill")
	key.light_energy=1.52
	key.light_color=Color("fff1df")
	key.rotation_degrees=Vector3(-33.,61.,0.) if grazing else Vector3(-41.,-39.,0.)
	key.shadow_opacity=.94
	key.shadow_blur=1.24
	key.shadow_normal_bias=.135
	key.shadow_bias=.008
	key.directional_shadow_max_distance=11.
	edge.light_energy=1.10
	edge.rotation_degrees=Vector3(-48.,122.,0.)
	edge.light_color=Color("f4f6ff")
	edge.shadow_opacity=.94
	edge.shadow_blur=1.27
	edge.shadow_bias=.009
	edge.shadow_normal_bias=.125
	edge.directional_shadow_max_distance=11.
	bounce.light_energy=.16
	bounce.rotation_degrees=Vector3(-26.,-158.,0.)
	bounce.light_color=Color("e3f4ff")
	for id in s.pieces:
		var role := str(id).get_slice(".",1)
		var item: MeshInstance3D=s.pieces[id]
		if role.is_empty() and not id in ["skin","rod"]: continue
		if not role.is_empty() and not TICKET.has(role) and not str(id).begins_with("hair."): continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color=Color(TICKET[role]) if pieces and TICKET.has(role) else Color("d5d1c9")
		mat.roughness=.86
		mat.metallic_specular=.27
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.diffuse_mode=BaseMaterial3D.DIFFUSE_BURLEY
		item.material_override=mat
