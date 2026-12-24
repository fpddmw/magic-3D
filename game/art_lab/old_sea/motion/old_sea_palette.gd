extends RefCounted
const Paint = preload("res://art_lab/old_sea/motion/old_sea_paint.gdshader")
var gallery: Environment
var enabled:=true
var cloth:={}
var painted:={}
var neutral:={}

func _pigment(key:String,slot:int,name:String)->Array:
	if key=="skin":return [1,"ffe0b5",.59] if slot==0 else [4,"d8c5ac",.78]
	if key.begins_with("eye.Globe"):return [2,"e9dcd3",.15]
	if key.begins_with("eye.Arch"):return [0,"563524",.75]
	if key.begins_with("eye."):return [0,"35201c",.76]
	if key=="hair":return [3,"be8f62",.53]
	if key.begins_with("fabric."):
		if slot>0:return [5,"bf8743",.47]
		if key.contains("灰蓝"):return [4,"536580",.78]
		if key.contains("左内"):return [4,"e7d4b8",.80]
		if key.contains("前斜"):return [4,"fff0d5",.73]
		return [4,"f5e4ca",.78]
	if key.contains("靴"):
		if key.contains("绳"):return [6,"613a27",.66]
		return [6,["936344","4b3228","b38a58","bd9869"][slot],.59]
	if slot==0 and key.contains("腰上"):return [9,"293d59",.59]
	if key.contains("绉带") or key.contains("腰上") or key.contains("织口"):
		if slot==1:return [5,"cf994e",.48]
		return [4,"dbc5a0" if key.contains("织口") else ("34465f" if slot==0 else "60758b"),.65]
	if key.contains("短衫"):return [4,"e6d3ba",.80] if slot==0 else [5,"b88b4c",.45]
	if key.contains("针床") or key.contains("袢"):return [4,"d5bc94",.8] if slot==0 else [5,"db9f51",.31]
	if name.contains("Olivewood"):return [8,"513222",.39]
	if name.contains("Sapphire"):return [7,"173e67",.18]
	if name.contains("Electrum"):return [5,"ffc060",.29]
	if name.contains("Incision"):return [5,"82462a",.49]
	if name.contains("Pearl"):return [0,"ffe6c1",.34]
	if key.contains("双织线"):return [5,"e0b16c",.44]
	return [5,"bd7432",.32]

func attach(room,folder:String,plan:Dictionary)->String:
	var path:=folder.path_join("paint/index.json")
	if FileAccess.file_exists(path):
		var entry=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not entry is Dictionary or entry.get("body","")!=room.data.sha256 or entry.get("locks","")!=FileAccess.get_sha256(folder.path_join("locks.glb")):
			return "笔触索引与人物或发束版本不一致"
		if not entry.has("atlas") or entry.atlas.size()!=plan.atlas.size():return "织纹层数不符"
		for k in plan.atlas:
			if not entry.atlas.has(k) or entry.atlas[k].file!=plan.atlas[k].file:return "织纹对应更改 "+k
		plan=entry
	for key in plan.atlas:
		var job:Dictionary=plan.atlas[key]
		var f:=folder.path_join("paint").path_join(str(job.file)+".bc")
		if not FileAccess.file_exists(f) or FileAccess.get_sha256(f)!=str(job.get("sha256","")):
			return "缺织纹或校验不符 "+key
		var im:=Image.create_from_data(job.size,job.size,true,int(job.gpu),FileAccess.get_file_as_bytes(f))
		if not im:return "纹理格式不符 "+key
		cloth[key]=ImageTexture.create_from_image(im)
	for ob:MeshInstance3D in room.colors:
		var k=room.pieces.find_key(ob)
		var key:String=k if k else "hair"
		var mats:Array[Material]=[]
		neutral[ob]=room.colors[ob]
		for slot in ob.mesh.get_surface_count():
			var raw=ob.mesh.surface_get_material(slot)
			var recipe:=_pigment(key,slot,raw.resource_name if raw else "")
			var m:=ShaderMaterial.new()
			m.shader=Paint
			m.set_shader_parameter("surface",recipe[0])
			m.set_shader_parameter("pigment",Color(recipe[1]))
			m.set_shader_parameter("gloss",recipe[2])
			if slot==0 and cloth.has(key):
				m.set_shader_parameter("loom",cloth[key])
				m.set_shader_parameter("chart",true)
				m.set_shader_parameter("stitching",.82 if key.contains("袖") or key.contains("披") else .68)
			mats.append(m)
			ob.set_surface_override_material(slot,m)
		painted[ob]=mats
	return ""


func toggle():
	enabled=not enabled
	var options:Dictionary=painted if enabled else neutral
	for ob:MeshInstance3D in options:
		for slot in ob.mesh.get_surface_count():
			ob.set_surface_override_material(slot,options[ob][slot])


func light(room,mode:int):
	if mode!=4:return
	if not gallery:
		gallery=room.relief.duplicate()
		gallery.background_color=Color("8898a1")
		gallery.background_mode=Environment.BG_SKY
		gallery.sky=Sky.new()
		var sky:=ProceduralSkyMaterial.new()
		sky.sky_horizon_color=gallery.background_color
		sky.ground_horizon_color=gallery.background_color
		sky.sky_top_color=Color("1b2d43")
		sky.ground_bottom_color=Color("233546")
		sky.sky_curve=.079
		sky.ground_curve=1.
		sky.sun_angle_max=.1
		gallery.sky.sky_material=sky
		gallery.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
		gallery.ambient_light_color=Color("becced")
		gallery.ambient_light_energy=.236
		gallery.tonemap_exposure=.99
		gallery.ssao_intensity=2.14
		gallery.ssao_power=1.63
		gallery.ssao_radius=.089
	room.eye.environment=gallery
	room.guide.set_shader_parameter("horizon",gallery.background_color)
	room.guide.set_shader_parameter("marble",Color("72685e"))
	room.guide.set_shader_parameter("far_tone",Color("52616b"))
	var key=room.get_node("Key")
	var rim=room.get_node("Rim")
	var fill=room.get_node("Fill")
	key.light_color=Color("ffe6cd")
	key.rotation_degrees=Vector3(-36,-52,0)
	key.light_energy=2.21
	key.shadow_opacity=.82
	key.shadow_blur=2.0
	rim.light_color=Color("ffdda2")
	rim.rotation_degrees=Vector3(-24,137,0)
	rim.light_energy=2.48
	rim.shadow_opacity=.87
	fill.light_color=Color("b5d9ff")
	fill.rotation_degrees=Vector3(-12,47,0)
	fill.light_energy=.26
