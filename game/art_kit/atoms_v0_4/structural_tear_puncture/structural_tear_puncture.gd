extends Node3D
const Cloud=preload("../energy_release_shock/ejecta.gd")
const Mark=preload("../energy_release_shock/mark.gd")
const HEADER='#include "res://art_kit/atoms_v0_4/structural_tear_puncture/aperture.gdshaderinc"'
const CUT='\nvec2 cut=tear_distance((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,MODEL_MATRIX);\nif(cut.x<0.){discard;}\n'
const RIM='\nEMISSION += tear_dye.rgb*((1.-smoothstep(.0,.055,cut.x))*1.8+cut.y*.95);\n'
var receiver:MeshInstance3D
var original:Material
var local_skin:ShaderMaterial
var centres:=PackedVector4Array()
var axes_u:=PackedVector3Array()
var axes_v:=PackedVector3Array()
var profiles:Array[PackedFloat32Array]=[]
var cloud:=Cloud.new()
var mark:=Mark.new()
var sound:=AudioStreamPlayer3D.new()
var age:=0.

func _ready()->void:
	for n in [mark,cloud,sound]:add_child(n)
	cloud.hide()
	mark.hide()
	set_process(false)

func bind_receiver(surface:MeshInstance3D)->void:
	if surface==receiver:return
	_restore()
	receiver=surface

func _restore()->void:
	if is_instance_valid(receiver) and local_skin and receiver.material_override==local_skin:
		receiver.material_override=original
	local_skin=null
	original=null
	centres.clear()
	axes_u.clear()
	axes_v.clear()
	profiles.clear()

func _exit_tree()->void:_restore()

func trigger_tear(world_pos:Vector3,size_m:Vector3,tier:String)->void:
	if not is_inside_tree():return
	mark.global_transform=Transform3D(Basis.IDENTITY,world_pos+Vector3.UP*.018)
	var timber:=tier=="timber_light"
	var size:=Vector2(maxf(.12,size_m.x),maxf(.12,size_m.z))
	mark.configure(size*(1.5 if timber else 1.52),2 if timber else 0)
	mark.show()
	cloud.global_transform=mark.global_transform
	cloud.grain_scale=Vector3(.48,2.9,.52) if timber else Vector3(2.,1.,1.7)
	cloud.configure(0,clampf(size.length()*.92,.4,3.6),.94,0.,Color("#ae9777"),true)
	_start(preload("res://art_kit/media/rock/audio/rock_fracture.wav"))

## Extend the renderer's original fragment stage on a per-receiver material.
## Original vertex deformation, optical shading and other material users survive.
func _fragment_source(shader:Shader)->String:
	var code:=shader.code
	if not code.contains("void fragment()"):
		for line in code.split("\n"):
			var incl:=line.strip_edges()
			if incl.begins_with("#include"):
				var url:=incl.get_slice('"',1)
				var inc:=load(url) as ShaderInclude
				if inc and inc.code.contains("void fragment()"):
					code=code.replace(line,inc.code)
					break
	var entry:=code.find("void fragment()")
	if entry<0:return ""
	var start:=code.find("{",entry)
	var depth:=1
	var end:=start+1
	while end<code.length() and depth>0:
		match code[end]:
			"{":depth+=1
			"}":depth-=1
		end+=1
	code=code.insert(end-1,RIM).insert(start+1,CUT)
	return code.insert(entry,HEADER+"\n")

func trigger_puncture(hit_pos:Vector3,normal:Vector3,hole_radius_m:float,family_color:Color)->void:
	if not is_instance_valid(receiver) or hole_radius_m<=0. or normal.length_squared()<.001:return
	if not local_skin:
		var source:=receiver.get_active_material(0) as ShaderMaterial
		if not source:return
		var code:=_fragment_source(source.shader)
		if code.is_empty():return
		var shader:=Shader.new()
		shader.code=code
		local_skin=source.duplicate()
		local_skin.shader=shader
		for param in source.shader.get_shader_uniform_list():
			var val:Variant=source.get_shader_parameter(param.name)
			if val!=null:local_skin.set_shader_parameter(param.name,val)
		original=receiver.material_override
		receiver.material_override=local_skin
	if centres.size()==8:return
	var hit:=receiver.to_local(hit_pos)
	var n:=normal.normalized()
	var u:=Vector3.RIGHT.slide(n)
	if u.length_squared()<.01:u=Vector3.FORWARD.slide(n)
	u=u.normalized()
	var v:=n.cross(u)
	centres.append(Vector4(hit.x,hit.y,hit.z,hole_radius_m))
	axes_u.append(receiver.global_basis.inverse()*u)
	axes_v.append(receiver.global_basis.inverse()*v)
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([Vector3i((hit*1000.).round()),Vector3i((n*1000.).round()),roundi(hole_radius_m*1000.),centres.size()])
	var contour:=PackedFloat32Array()
	var angle:=rng.randf()*TAU
	for k in 32:
		contour.append(.99+.068*cos(k*TAU*3./32.+angle)+.043*sin(k*TAU*7./32.-angle)+rng.randf_range(-.085,.085))
	profiles.append(contour)
	var packed_profile:=PackedVector4Array()
	for profile in profiles:
		for k in range(0,32,4):packed_profile.append(Vector4(profile[k],profile[k+1],profile[k+2],profile[k+3]))
	packed_profile.resize(64)
	local_skin.set_shader_parameter("tear_profiles",packed_profile)
	var packed_c:=centres.duplicate()
	var packed_u:=axes_u.duplicate()
	var packed_v:=axes_v.duplicate()
	for values in [packed_c,packed_u,packed_v]:values.resize(8)
	local_skin.set_shader_parameter("tear_centres",packed_c)
	local_skin.set_shader_parameter("tear_axes_u",packed_u)
	local_skin.set_shader_parameter("tear_axes_v",packed_v)
	local_skin.set_shader_parameter("tear_count",centres.size())
	local_skin.set_shader_parameter("tear_dye",family_color)
	cloud.global_transform=Transform3D(Basis(u,n,-v),hit_pos)
	cloud.grain_scale=Vector3(1.3,2.5,1.15)
	cloud.configure(2,hole_radius_m*2.4,1.,0.,family_color,true)
	_start(preload("res://art_kit/media/ice/audio/ice_shatter.wav"))

func _start(stream:AudioStream)->void:
	age=0.
	sound.stream=stream
	sound.global_position=cloud.global_position
	sound.volume_db=-4.
	if DisplayServer.get_name()!="headless":sound.play()
	set_process(true)
	sample(0.)

func sample(t:float)->void:
	age=maxf(0.,t)
	cloud.sample(age)
	if age>1.9:set_process(false)

func _process(dt:float)->void:sample(age+dt)


func opening_radius(index:int,angle:float)->float:
	var u:=fposmod(angle,TAU)*32./TAU
	var i:=floori(u)%32
	var fraction:=fposmod(u,1.)*TAU/32.
	var radii:=profiles[index]
	return centres[index].w*sin(TAU/32.)/(sin(TAU/32.-fraction)/radii[i]+sin(fraction)/radii[(i+1)%32])
