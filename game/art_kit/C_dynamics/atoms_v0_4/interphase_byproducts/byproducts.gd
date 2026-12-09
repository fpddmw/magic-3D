extends Node3D
## Independent derivative channels, in units of progress / second. Humidity is
## explicit: a dry incident can't generate steam from temperature alone.
const FIELD=preload("byproducts.gdshader")
var clock:=0.
var rates:=Vector4.ZERO
var prior:Dictionary={}
var cloud:=MultiMeshInstance3D.new()
var ink:=ShaderMaterial.new()

func _ready()->void:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=QuadMesh.new()
	batch.instance_count=56
	var rng:=RandomNumberGenerator.new()
	rng.seed=4103
	for i in 56:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color((i%4+.2)/4.,rng.randf(),rng.randf(),rng.randf()))
	cloud.multimesh=batch
	cloud.custom_aabb=AABB(Vector3(-4,-3,-4),Vector3(8,9,8))
	cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.shader=FIELD
	ink.set_shader_parameter("atlas",preload("res://art_kit/B_media/fluid_textures/fluid_burst_8x8.png"))
	ink.set_shader_parameter("smoke_atlas",preload("res://art_kit/B_media/thermal/textures/steam_plume_8x8.png"))
	cloud.material_override=ink
	add_child(cloud)
	hide()

func reset_state(initial:Dictionary={})->void:
	prior=initial.duplicate()
	rates=Vector4.ZERO
	clock=0.
	hide()

func update_state(state:Dictionary,dt:float)->void:
	if dt<=0.:return
	if prior.is_empty():prior=state.duplicate()
	var dc:float=maxf(0.,state.get("compaction_progress",0.)-prior.get("compaction_progress",0.))/dt
	var dm:float=maxf(0.,state.get("melt_nucleation",0.)-prior.get("melt_nucleation",0.))/dt
	var di:float=maxf(0.,state.get("degenerate_crush",0.)-prior.get("degenerate_crush",0.))/dt
	var dq:float=maxf(0.,state.get("redshift_quench",0.)-prior.get("redshift_quench",0.))/dt
	var steam:=maxf(0.,float(state.get("vapor_mass_kg",0.))-float(prior.get("vapor_mass_kg",0.)))/dt
	var forcing:=Vector4(dc*.60,dm*.85,steam*2.1,di+.36*dq)
	# Analytic integration leaves a decaying plume when a front stops advancing.
	for i in 4:rates[i]=lerpf(rates[i],clampf(forcing[i],0.,1.),1.-exp(-dt*(6.5 if forcing[i]>rates[i] else 2.1)))
	clock+=dt
	prior=state.duplicate()
	ink.set_shader_parameter("seconds",clock)
	ink.set_shader_parameter("rates",rates)
	ink.set_shader_parameter("radius",maxf(.12,state.get("radius_m",0.)))
	ink.set_shader_parameter("transmission",1.-clampf(state.get("redshift_quench",0.),0.,1.))
	visible=rates.length_squared()>.0001
