extends RefCounted
## One choice of light and exposure for furniture, neutral samples and the fitted look.
## Existing atelier lighting stays available for exact historical comparisons.

const LABELS := ["正面柔光","右侧掠光","身后逆光","暖天光","冷廊光"]
# Light: elevation, yaw, energy, sRGB. Background and ambient use independent swatches.
const BOOK := [
	[[-36.,-37.,1.48,"fff5ee"],[-24.,131.,1.49,"ffeed7"],[-9.,42.,.30,"d5e6ff"],"958e87","e6edff",.246],
	[[-23.,72.,1.75,"fff2dc"],[-42.,-126.,.8,"eaf7ff"],[-9.,-56.,.17,"ffe9d5"],"615d5f","e1eaff",.207],
	[[-20.,-148.,2.64,"fff1dc"],[-39.,38.,.57,"e6eaff"],[-22.,-51.,.23,"ffe8cc"],"b9afa3","e8ecff",.24],
	[[-37.,-19.,1.25,"fff0d2"],[-23.,-134.,2.23,"ffd199"],[-39.,103.,.21,"ffe6c9"],"d4bfab","fff2ed",.269],
	[[-50.,41.,1.16,"d7ebff"],[-13.,163.,1.32,"b0d4ef"],[-20.,-80.,.24,"ffd7af"],"56646c","c3d5f5",.231],
]

static func apply(stage,index:int,scale_m:=1.8,table:=false) -> void:
	var choice:Array=BOOK[index]
	var light_environment:Environment=stage.eye.environment
	if not light_environment:
		light_environment=stage.get_node("Studio").environment.duplicate()
		stage.eye.environment=light_environment
	light_environment.background_color=Color(choice[3])
	light_environment.ambient_light_color=Color(choice[4])
	light_environment.ambient_light_energy=choice[5]
	light_environment.ssao_radius=scale_m*.047
	light_environment.ssao_intensity=3.12
	light_environment.ssao_power=1.89
	light_environment.ssao_light_affect=.71
	light_environment.ssao_detail=1.23
	light_environment.ssao_horizon=.036
	light_environment.tonemap_exposure=1.055
	stage.guide.set_shader_parameter("horizon",light_environment.background_color)
	stage.guide.set_shader_parameter("marble",light_environment.background_color.lightened(.26))
	stage.guide.set_shader_parameter("far_tone",light_environment.background_color.lightened(.13))
	if table:
		stage.get_node("Floor").visible=false
		if not light_environment.sky:
			# A broad studio reflection for metal, independent of the visible background.
			var sky:=Sky.new()
			var paint:=ProceduralSkyMaterial.new()
			paint.sky_top_color=Color("bac9d4")
			paint.sky_horizon_color=Color("fde6c8")
			paint.ground_horizon_color=Color("bfac97")
			paint.ground_bottom_color=Color("322d26")
			paint.sun_angle_max=.01
			paint.sky_energy_multiplier=.66
			paint.ground_energy_multiplier=.45
			sky.sky_material=paint
			light_environment.sky=sky
			light_environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	for i in 3:
		var source:DirectionalLight3D=stage.get_node(["Key","Rim","Fill"][i])
		var data:Array=choice[i]
		source.rotation_degrees=Vector3(data[0],data[1],0.)
		source.light_energy=data[2]
		source.light_color=Color(data[3])
		source.shadow_enabled=i<2
		source.shadow_opacity=.94
		source.shadow_blur=1.36
		source.shadow_normal_bias=.23 if table else .14
		source.shadow_bias=.015 if table else .01
		source.directional_shadow_max_distance=scale_m*6.
