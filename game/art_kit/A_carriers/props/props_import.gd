@tool
extends EditorScenePostImport
## Bind stylized cold-slate material onto all 5 kept architectural prop GLBs
## (cistern, cistern_wall, j09_bridge_panel, j09_bridge_pier, plinth).

const STYLIZED_SLATE := "res://art_kit/B_media/rock/rock_stylized.tres"


func _post_import(scene: Node) -> Object:
	var slate := load(STYLIZED_SLATE) as Material
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		meshes.append(scene)
	for child in meshes:
		var item := child as MeshInstance3D
		if item == null or item.mesh == null or slate == null:
			continue
		for s in item.mesh.get_surface_count():
			item.mesh.surface_set_material(s, slate)
		item.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		item.layers = 1
	return scene
