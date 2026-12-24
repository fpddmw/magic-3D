extends RefCounted
## Non-destructive material domains for existing multi-surface objects.
## The caller supplies the inventory. There is no geometry, solver or costume knowledge here.
const Blocks := preload("res://art_lab/old_sea/motion/finishing/blocks.gdshader")
const Lamps := preload("res://art_lab/old_sea/motion/finishing/lamps.gd")

var zones := {}
var layers := {}
var original := {}
var versions := {}
var labels := {}
var ramps := {}
var brushes := {}
var previous := ""
var map_folder: String


static func read(file:String) -> Dictionary:
	if not FileAccess.file_exists(file):return {}
	var value=JSON.parse_string(FileAccess.get_file_as_string(file))
	return value if value is Dictionary else {}


func bind(inventory:Dictionary,root:String,book:String) -> String:
	map_folder=book.get_base_dir()
	zones=read(book)
	if zones.get("schema",0)!=1 or not zones.has_all(["slots","groups","tones","source"]):
		return "找不到对应的分区表"
	for file:String in zones.source:
		if not file.is_relative_path() or ".." in file or FileAccess.get_sha256(root.path_join(file))!=zones.source[file]:
			return "底稿版本不符 · "+file
	if inventory.size()!=zones.slots.size():return "实际表面清单与分区数据不符"
	for id in zones.slots:
		var item:MeshInstance3D=inventory.get(id)
		if not item or not item.mesh:return "缺件 · "+id
		var tones:Array=zones.slots[id]
		if item.mesh.get_surface_count()!=tones.size():return "材质槽变化 · "+id
		var before:=[item.material_override]
		for i in tones.size():
			if not zones.tones.has(tones[i]) or not zones.groups.has(zones.tones[tones[i]].group):
				return "未登记的分区 · "+str(tones[i])
			before.append(item.get_surface_override_material(i))
		original[item]=before
		layers[item]=tones
	for key in zones.tones:
		var code: String = zones.tones[key].base
		if not Color.html_is_valid(code) or code.length()!=6: return "检查色板 · "+key
		if not zones.groups.has(zones.tones[key].group):return "检查色板分区 · "+key
	return ""


func check_gradients(gradients: Dictionary) -> String:
	for key in gradients:
		if not zones.tones.has(key): return "未知渐变 · "+key
		var marks:Array=gradients[key]
		if marks.size()<2 or marks.size()>12:return "色标数量不符 · "+key
		var last:=-INF
		for mark in marks:
			if not mark is Array or mark.size()!=2: return "检查渐变 · "+key
			if mark[0]<=last or not zones.tones.has(mark[1]):return "色标次序或色名错误 · "+key
			last=mark[0]
	return ""


func add(key:String,file:String) -> String:
	var data:=read(map_folder.path_join(file))
	if not data.has_all(["label","colours","base"]):return "无法装入色稿 · "+key
	if read(map_folder.path_join(data.base))!=zones:return "色稿的底版不符 · "+key
	var chips:={}
	for name in zones.tones:
		var tone=zones.tones[name]
		chips[name]=Color.html(tone.base)
	for name in data.colours:
		var code:String=data.colours[name]
		if not chips.has(name) or not Color.html_is_valid(code) or code.length()!=6:
			return "检查固有色 · "+name
		chips[name]=Color.html(code)
	var gradients: Dictionary = zones.get("ramps",{}).duplicate(true)
	gradients.merge(data.get("ramps",{}),true)
	var error:=check_gradients(gradients)
	if not error.is_empty():return error
	ramps[key]=gradients
	versions[key]=chips
	labels[key]=data.label
	brushes.clear()
	previous=""
	return ""


func make(tone:String,edition:String,mode:String) -> Material:
	var key:=edition+"."+mode+"."+tone
	if brushes.has(key):return brushes[key]
	var data:Dictionary=zones.tones[tone]
	var chip:Color=versions[edition][tone]
	if mode in ["mask","base"]:
		var flat:=StandardMaterial3D.new()
		flat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		flat.cull_mode=BaseMaterial3D.CULL_DISABLED
		flat.albedo_color=Color(zones.groups[data.group].mask) if mode=="mask" else chip
		brushes[key]=flat
		return flat
	var mat:=ShaderMaterial.new()
	mat.shader=Blocks
	mat.set_shader_parameter("colour",Color("cecac2") if mode=="clay" else chip)
	if mode!="clay" and ramps[edition].has(tone):
		var stops:=PackedVector4Array()
		for stop in ramps[edition][tone]:
			var ink:Color=versions[edition][stop[1]].srgb_to_linear()
			stops.append(Vector4(ink.r,ink.g,ink.b,stop[0]))
		mat.set_shader_parameter("count",stops.size())
		stops.resize(12)
		mat.set_shader_parameter("stops",stops)
	brushes[key]=mat
	return mat


func put(edition:String,mode:="lit") -> void:
	for item:MeshInstance3D in layers:
		item.material_override=null
		for i in layers[item].size():
			item.set_surface_override_material(i,make(layers[item][i],edition,mode))
	previous=edition+"."+mode


func restore() -> void:
	if previous=="":return
	for item:MeshInstance3D in original:
		var values:Array=original[item]
		item.material_override=values[0]
		for i in values.size()-1:
			item.set_surface_override_material(i,values[i+1])
	previous=""


static func environment(room,light:int,mode:String,scale_m:=1.8) -> void:
	Lamps.apply(room,light,scale_m)
	var flat:=mode in ["mask","base"]
	var env:Environment=room.eye.environment
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR if flat else Environment.TONE_MAPPER_AGX
	env.tonemap_exposure=1.0 if flat else 1.055
	env.ssao_enabled=not flat
	if flat:env.background_color=Color("eae7df")
	room.get_node("Floor").visible=not flat
