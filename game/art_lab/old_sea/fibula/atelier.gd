extends RefCounted
## One look on the accepted movement desk. Changing the light or removing
## the raised insert never resets a pose, a collision or a hair chain.

const Loft := preload("res://art_lab/old_sea/stride/inspection.gd")
const Linen := preload("res://art_lab/old_sea/fibula/linen.gdshader")
const Tress := preload("res://art_lab/old_sea/fibula/tress.gdshader")
const CLOTH := ["E1","F1","F2","G1","G2"]
const WAVES := ["Cascade","Current","Nape","Rapids","Tendril","Foam"]
const FILES := {"ground":"Ground","relief":"Woven","reserve":"Mask"}
const LIGHTS := ["正光","侧光","逆光","暖天光"]
const SAMPLES := {
	"all":"局部成品", "no_gold":"撤金线", "seat":"只留扣座",
	"plain":"撤金线和浮雕", "naked":"整扣取下", "loom":"关法线",
	"bound":"收散发", "bald":"去发看肩背", "clay":"素面", "pieces":"分片",
}

var room
var maps := {}
var fabric := []
var hair := []
var layers := {}
var preview := ""
var compressed := true


func attach(s, folder:String) -> String:
	room=s
	var path=folder.path_join("atlas.json")
	if not FileAccess.file_exists(path): return "缺少局部图集，请使用 fibula/View.command"
	var atlas=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not atlas or not atlas.colour or atlas.game!=room.data.extra.fibula.get("chart",room.data.extra.fibula.game):
		return "局部烘焙和衣片版本不一致"
	var side:=int(atlas.size)
	for channel in FILES:
		var src:=folder.path_join(str(FILES[channel])+".bc7")
		if not FileAccess.file_exists(src): return "缺少贴图   "+src
		var bytes:=FileAccess.get_file_as_bytes(src)
		var image:=Image.create_from_data(side,side,true,Image.FORMAT_BPTC_RGBA,bytes)
		if not image or image.is_empty():return "图集数据有误   "+src
		if not RenderingServer.has_os_feature("bptc"):
			compressed=false
			if image.decompress()!=OK:return "本设备不支持 BC7   "+src
		maps[channel]=ImageTexture.create_from_image(image)
	for k in CLOTH+["H1"]:
		var key:String=("attached." if k=="H1" else "fabric.")+k
		var panel:MeshInstance3D=s.pieces[key]
		if panel.mesh.get_surface_count()!=2:return "需要片身与折返两面   "+k
		var pair:=[]
		for side_index in 2:
			var mat:=ShaderMaterial.new()
			mat.shader=Linen
			for channel in maps:mat.set_shader_parameter(channel,maps[channel])
			mat.set_shader_parameter("craft",side_index+(2 if k=="H1" else 0))
			mat.set_shader_parameter("lightness",.90 if k=="F2" else 1.)
			fabric.append(mat)
			pair.append(mat)
		layers[panel]=pair
	for lock: MeshInstance3D in room.outfits.hair:
		var key:=str(lock.name).trim_prefix("Flow_")
		var mat:=ShaderMaterial.new()
		mat.shader=Tress
		mat.set_shader_parameter("combed",key in WAVES)
		mat.set_shader_parameter("fine",key in ["Tendril","Foam","Arcs","Strays","Silk","Zephyr"])
		hair.append(mat)
		layers[lock]=[mat]
	return ""


static func lamps(s,index:int,separate:=false,grid:=false) -> void:
	Loft.put(s,separate,grid)
	var env:Environment=s.eye.environment
	env.background_color=Color("d7c0b0") if index==3 else Color("5a5555")
	env.ambient_light_color=Color("ede4e4") if index==3 else Color("e5e9ff")
	env.ambient_light_energy=.24 if index==3 else .179
	env.ssao_radius=.078
	env.ssao_intensity=2.85 if index==3 else 3.86
	env.ssao_power=1.64 if index==3 else 2.04
	env.ssao_light_affect=.59 if index==3 else .82
	env.ssao_detail=1.43
	env.ssao_horizon=.032
	env.tonemap_exposure=1.045
	s.guide.set_shader_parameter("horizon",env.background_color)
	s.guide.set_shader_parameter("marble",Color("d4c8bd") if index==3 else Color("94887d"))
	s.guide.set_shader_parameter("far_tone",Color("c1ac9e") if index==3 else Color("7d7168"))
	var key:DirectionalLight3D=s.get_node("Key")
	var rim:DirectionalLight3D=s.get_node("Rim")
	var fill:DirectionalLight3D=s.get_node("Fill")
	for source in [key,rim]:
		source.shadow_enabled=true
		source.shadow_opacity=.95 if index==3 else .953
		source.shadow_blur=1.29
		source.shadow_normal_bias=.14
		source.shadow_bias=.010
		source.directional_shadow_max_distance=9.5
	key.light_color=Color("fff7ee") if index==3 else Color("fff4ec")
	key.rotation_degrees=[Vector3(-36.,-39.,0.),Vector3(-26.,74.,0.),Vector3(-27.,-151.,0.),Vector3(-35.,-12.,0.)][index]
	key.light_energy=[1.38,1.64,1.91,1.032][index]
	rim.rotation_degrees=[Vector3(-23.,-134.,0.),Vector3(-48.,-140.,0.),Vector3(-24.,37.,0.),Vector3(-24.,-136.,0.)][index]
	rim.light_color=[Color("ffdfb3"),Color("e2e8ff"),Color("e2e8ff"),Color("ffdbac")][index]
	rim.light_energy=[1.35,.80,.46,2.45][index]
	fill.rotation_degrees=Vector3(-17.,32.,.0)
	fill.light_color=Color("fff2dd")
	fill.light_energy=[.134,.093,.134,.174][index]
	if index==3:
		fill.light_color=Color("ffe9d9")
		fill.rotation_degrees=Vector3(-29.,115.,0.)


func show_sample(index:int,mode:String,grid:bool) -> void:
	var next:="%d %s %d"%[index,mode,int(grid)]
	if preview==next:return
	preview=next
	lamps(room,index,mode=="pieces",grid)
	var unpainted:=mode=="clay" or mode=="pieces"
	for item:MeshInstance3D in layers:
		if not unpainted:item.material_override=null
		for i in layers[item].size():
			var mat=room.colors[item][i] if unpainted else layers[item][i]
			item.set_surface_override_material(i,mat)
	for mat in fabric:
		mat.set_shader_parameter("gilt",mode not in ["plain","no_gold","naked"])
		mat.set_shader_parameter("chased",mode not in ["plain","seat","naked"])
		mat.set_shader_parameter("emboss",mode!="loom")
	for lock:MeshInstance3D in room.outfits.hair:
		var fine:=str(lock.name) in ["Flow_Tendril","Flow_Foam"]
		lock.visible=mode!="bald" and not (mode=="bound" and fine)
	room.pieces["attached.H1"].visible=mode!="naked"

