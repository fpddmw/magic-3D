extends RefCounted
## A sculpt study on the existing F10 chart. A light or pigment change never steps a pose.
const Chart := preload("res://art_lab/old_sea/motion/finishing/colours.gd")
var cloth := Chart.new()
var room
var book := {"active":"05"}
var chosen := ""
var preview := "" # inherited layer selector


func attach(stage,folder:String) -> String:
	room=stage
	var inventory:Dictionary=room.pieces.duplicate()
	for obj:MeshInstance3D in room.outfits.hair:
		inventory["hair/"+str(obj.name)]=obj
	var path:=folder.path_join("zones.json")
	if not FileAccess.file_exists(path):
		path=ProjectSettings.globalize_path("res://../tools/asset_pipeline/old_sea_world/c2/wardrobe/colour/zones.json").simplify_path()
	var message:=cloth.bind(inventory,folder,path)
	if message!="":return message
	return cloth.add("05","05.json")


func parents() -> Dictionary:
	return room.data.extra.get("sculpt",{}).get("inlay",{})


func show(edition:String,mode:String,light:int,grid:=false,plain:=false) -> void:
	var next:=edition+"."+mode+"."+str(light)+"."+str(grid)+"."+str(plain)
	if chosen==next:return
	chosen=next
	cloth.put(edition,mode)
	cloth.environment(room,light,mode)
	var variants:=parents()
	for key in variants:
		var obj:MeshInstance3D=room.pieces[key]
		obj.set_blend_shape_value(0,1. if plain else 0.)
		if plain:
			var pigment:=cloth.make(variants[key].plain,edition,mode)
			for index in obj.mesh.get_surface_count():
				obj.set_surface_override_material(index,pigment)
