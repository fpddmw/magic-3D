extends Node3D
## Sampleable ballistic splinters and advected, independently rolling gas puffs.
## Coordinates are local; callers orient the Y axis along the struck surface.
const BURST=preload("res://art_kit/spells/textures/fluid_burst_8x8.png")
const CARD=preload("billow.gdshader")
const CHIP=preload("res://art_kit/media/rock/aggregate_chip.tres")
var smoke:MultiMesh
var grains:MultiMesh
var ink:=ShaderMaterial.new()
var grit:=ShaderMaterial.new()
var count:=0
var mode:=0
var radius:=1.
var strength:=1.
var height:=0.
var grain_scale:=Vector3.ONE
var sector:=false

func _batch(mesh:Mesh,mat:Material,n:int,custom:bool)->MultiMesh:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=custom
	batch.mesh=mesh
	batch.instance_count=n
	var draw:=MultiMeshInstance3D.new()
	draw.multimesh=batch
	draw.material_override=mat
	draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw.custom_aabb=AABB(Vector3(-16,-4,-16),Vector3(32,22,32))
	add_child(draw)
	return batch

func configure(kind:int,reach:float,energy:float,origin_height:float,tint:Color,partial:=false)->void:
	for child in get_children():child.free()
	mode=kind
	radius=maxf(.05,reach)
	strength=clampf(energy,0.,1.8)
	height=origin_height
	sector=partial
	count=24 if partial else (37 if mode==2 else 32)
	ink.shader=CARD
	ink.set_shader_parameter("atlas",BURST)
	ink.set_shader_parameter("family",tint)
	ink.set_shader_parameter("mode",mode)
	# The volume mask vanishes outside the unit circle. The tangent
	# octagon preserves the entire luminous footprint and skips its corners.
	var card:=SurfaceTool.new()
	card.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q:=sqrt(.5)-.5
	var hull:=[Vector2(-q,-.5),Vector2(q,-.5),Vector2(.5,-q),Vector2(.5,q),Vector2(q,.5),Vector2(-q,.5),Vector2(-.5,q),Vector2(-.5,-q)]
	for i in 8:
		for pt:Vector2 in [Vector2.ZERO,hull[i],hull[(i+1)%8]]:
			card.set_uv(Vector2(.5+pt.x,.5-pt.y))
			card.add_vertex(Vector3(pt.x,pt.y,0.))
	smoke=_batch(card.commit(),ink,count,true)
	grit.shader=preload("ballistic_grit.gdshader")
	grit.set_shader_parameter("pigment",[Color("#7c746b"),Color("#ff9836"),Color("#a095bb")][mode])
	grit.set_shader_parameter("glow",tint if mode==2 else Color("#ff952e"))
	grit.set_shader_parameter("glow_gain",[0.,3.,.9][mode])
	grit.set_shader_parameter("tangential",.65 if mode==2 else .13)
	grit.set_shader_parameter("shape",Vector3(1.,3.25,.72) if mode==2 else Vector3(.82,1.,.78)*grain_scale)
	for mat in [ink,grit]:
		mat.set_shader_parameter("reach",radius)
		mat.set_shader_parameter("energy",strength)
		mat.set_shader_parameter("launch_height",height)
	ink.set_shader_parameter("sector_scale",.71 if partial else 1.)
	grains=_batch(CHIP,grit,count,true)
	var rng:=RandomNumberGenerator.new()
	rng.seed=41781
	for i in count:
		var seed_color:=Color(rng.randf(),rng.randf(),rng.randf(),rng.randf())
		for draw in [smoke,grains]:
			draw.set_instance_transform(i,Transform3D.IDENTITY)
			draw.set_instance_custom_data(i,seed_color)
	sample(0.)

func sample(t:float)->void:
	if not smoke:return
	visible=t>=0. and t<1.84 and strength>.001
	if not visible:return
	ink.set_shader_parameter("age",t)
	ink.set_shader_parameter("heat",clampf(strength*(1.34-.68*t),.0,1.38))
	grit.set_shader_parameter("age",t)
