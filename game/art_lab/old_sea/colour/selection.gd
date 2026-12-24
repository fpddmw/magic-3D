extends RefCounted
## Refit fitting adapter. Nothing here advances time or changes a joint, a mesh or a contact.

const Chart := preload("res://art_lab/old_sea/motion/finishing/colours.gd")
const DATA := "../tools/asset_pipeline/old_sea_world/c2/wardrobe/colour"
var cloth := Chart.new()
var room
var history
var book := {}
var chosen := ""


func attach(stage,folder:String,atelier,base:="") -> String:
	room=stage
	history=atelier
	var root:=base
	if root=="":root=ProjectSettings.globalize_path("res://").path_join(DATA).simplify_path()
	book=Chart.read(root.path_join("book.json"))
	if book.get("schema",0)!=1:return "缺少试穿色稿"
	var inventory:Dictionary=room.pieces.duplicate()
	for group:String in book.layers:
		if not room.outfits.has(group):return "试穿包缺少 "+group
		for obj:MeshInstance3D in room.outfits[group]:
			inventory[group+"/"+str(obj.name)]=obj
	var message:=cloth.bind(inventory,folder,root.path_join(book.zones))
	if message!="":return message
	for key in book.editions:
		message=cloth.add(key,book.editions[key])
		if message!="":return message
	if not cloth.versions.has(book.active):return "缺少选定色稿"
	return ""


func show(edition:String,mode:String,light:int,grid:=false) -> void:
	var next:=edition+"."+mode+"."+str(light)+"."+str(grid)
	if chosen==next:return
	chosen=next
	# Restore the parent desk's exact look before switching to the new data.
	cloth.restore()
	history.preview=""
	history.show_sample(0,"all",grid)
	if mode!="legacy":cloth.put(edition,mode)
	cloth.environment(room,light,mode)
