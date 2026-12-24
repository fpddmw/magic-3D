extends RefCounted
## A density, a lighting setup and an optional material replacement per surface.
## Loading another display never touches the source mesh or a motion controller.

const ShaderPlate := preload("res://art_lab/old_sea/motion/finishing/plate.gdshader")
const Lamps := preload("res://art_lab/old_sea/motion/finishing/lamps.gd")
const MODES := ["整件","白泥","撤烘焙","撤镶嵌与织线","仅底座","撤笔触","撤微纹","固有色"]
const LODS := ["near","far","hi"]
const LABELS := ["近景","远景","源面"]
var folder: String
var room
var source: Dictionary
var edition: Dictionary
var baked: Dictionary
var inputs: Dictionary
var forms: Dictionary
var collection: Node3D
var pieces := {}
var maps := {}
var current := ""
var compressed := true
var bound := Vector3.ZERO
var centre := Vector3.ZERO
var substitutions := {}
var hidden := {}
var loaded_bytes := 0
var backing := ""

func read(file:String) -> Dictionary:
	var content=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))
	return content if content is Dictionary else {}


func start(s,path:String) -> String:
	room=s
	room.guide=room.get_node("Floor").mesh.material
	folder=path
	edition=read("edition.json")
	if edition.get("schema",0)!=1 or not edition.has("runtime"): return "需要已发布的 F10 版次"
	for name in edition.runtime:
		if not name.is_relative_path() or ".." in name or FileAccess.get_sha256(folder.path_join(name))!=edition.runtime[name]:
			return "材料和网格版次不同 · "+name
	source=read("recipe.json")
	baked=read("bake.json")
	forms=read("forms.json")
	if not source or not baked or not forms or source.parts.size()!=baked.frames.size():return "材料域缺失"
	var lo:=vec3(forms.bounds[0])
	var hi:=vec3(forms.bounds[1])
	bound=(hi-lo).abs()
	centre=(lo+hi)*.5
	compressed=RenderingServer.has_os_feature("bptc")
	return ""


func vec3(p:Array) -> Vector3:
	return Vector3(p[0],p[2],-p[1])


func texture(key:String) -> Texture2D:
	if not maps.has(key):
		var path=folder.path_join("maps/"+key)
		var image:Image
		if compressed:
			var width:=int(edition.resources[key].size)
			image=Image.create_from_data(width,width,true,Image.FORMAT_BPTC_RGBA,FileAccess.get_file_as_bytes(path+".bc7"))
		else:
			image=Image.load_from_file(path+".png")
			image.generate_mipmaps()
		if not image or image.is_empty():return null
		maps[key]=ImageTexture.create_from_image(image)
		loaded_bytes+=image.get_data_size()
	return maps[key]


func open_mesh(key:String) -> String:
	if key==current:return ""
	if key not in LODS:return "无此显示级"
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(folder.path_join(key+".glb"),state)!=OK:return "网格打开失败"
	var instance:=doc.generate_scene(state)
	if not instance:return "网格不完整"
	var nodes:={}
	for obj:MeshInstance3D in instance.find_children("*","MeshInstance3D",true,false):
		nodes[str(obj.name)]=obj
	for part in source.parts:
		if not nodes.has(part.id) or nodes[part.id].mesh.get_surface_count()!=1:
			instance.free()
			return "缺少独立部件 "+part.id
	if collection:collection.free()
	collection=instance
	room.add_child(collection)
	pieces=nodes
	current=key
	return ""


func light(index:int) -> void:
	Lamps.apply(room,index,maxf(bound.length(),.065),true)


func set_look(key:String,mode:int,only:="",bc:=true) -> String:
	var message:=open_mesh(key)
	if message!="":return message
	compressed=bc and RenderingServer.has_os_feature("bptc")
	var plate:="far" if key=="far" else "near"
	var next:=plate+str(compressed)
	if backing!=next:
		backing=next
		maps.clear()
		loaded_bytes=0
	for j in source.parts.size():
		var part:Dictionary=source.parts[j]
		var obj:MeshInstance3D=pieces[part.id]
		obj.visible=not hidden.has(part.id) and (only=="" or part.id==only) and not ((mode==3 and part.role=="inlay") or (mode==4 and part.role!="body"))
		var mat:=ShaderMaterial.new()
		mat.shader=ShaderPlate
		var ink:Dictionary=source.materials[substitutions.get(part.id,part.material)]
		var frame:Array=baked.frames[j]
		var o:=Vector2(frame[0][0],frame[0][1])
		var millimetres:Array=part.get("grain_plane",{}).get("mm",part.mm)
		var props:={
			"relief_atlas":texture(plate),"reserve_atlas":texture("reserve"),
			"grain_map":texture("grain_"+ink.style),"brush_map":texture("grain_brush"),
			"vein":ink.get("vein",0.),"base":Color(ink.base),"tint":Color(ink.tint),
			"weft":(Vector2(frame[1][0],frame[1][1])-o).normalized(),
			"warp":(Vector2(frame[3][0],frame[3][1])-o).normalized(),
			"planar":part.has("grain_plane"),"material_mm":Vector2(millimetres[0],millimetres[1]),"shine":ink.specular,
			"transfer":key!="hi" and mode!=2,"clay":mode==1,
			"finish":mode!=6,"paint":mode!=5,"unlit":mode==7,
		}
		for prop in ["metal","rough","sheen","hair","thread","grain"]:
			props[prop]=float(ink[prop])
		for prop in props:
			if props[prop]==null:return "贴图缺失 "+prop
			mat.set_shader_parameter(prop,props[prop])
		obj.material_override=mat
	return ""


func orbit(yaw:float,pitch:float,span:float,shift:=Vector2.ZERO) -> void:
	var direction:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
	var d:=maxf(.107,bound.length()*2.25)
	var target:=centre+direction*Vector3(shift.x,shift.y,0.)
	room.camera_at(target,yaw,pitch,d,rad_to_deg(2.*atan(.5*span/d)),true)
	room.eye.far=maxf(.46,d*3.)
	room.eye.near=.003
