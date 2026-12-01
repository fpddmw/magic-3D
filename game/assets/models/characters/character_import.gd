@tool
extends EditorScenePostImport

const SOCKETS := [&"StaffSocket", &"SwordSocket", &"CloakAnchor"]

func _post_import(scene: Node) -> Object:
	var hero := get_source_file().get_file() in ["mage.glb", "mage_staff.glb"]
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		meshes.append(scene)
	for mesh: MeshInstance3D in meshes:
		mesh.layers = 3 if hero else 1
		for s in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(s) as BaseMaterial3D
			if material:
				material.emission_enabled = false
	for sk: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		_restore_marker_nodes(scene, sk)
	return scene

## The 4.5 editor may promote empty glTF children of a joint into bones.
## Keep the two authored local transforms as attachment nodes. The skin uses named binds.
func _restore_marker_nodes(scene: Node, sk: Skeleton3D) -> void:
	var saved: Array[Dictionary] = []
	var markers: Array[Dictionary] = []
	for i in sk.get_bone_count():
		var parent := sk.get_bone_parent(i)
		var entry := {"name": sk.get_bone_name(i), "rest": sk.get_bone_rest(i),
			"parent": sk.get_bone_name(parent) if parent >= 0 else &""}
		if entry.name in SOCKETS:
			markers.append(entry)
		else:
			saved.append(entry)
	if markers.is_empty():
		return
	sk.clear_bones()
	for entry in saved:
		var i := sk.add_bone(entry.name)
		if entry.parent != &"":
			sk.set_bone_parent(i, sk.find_bone(entry.parent))
		sk.set_bone_rest(i, entry.rest)
	sk.reset_bone_poses()
	for entry in markers:
		var attachment := BoneAttachment3D.new()
		attachment.name = String(entry.name) + "Attachment"
		sk.add_child(attachment)
		attachment.owner = scene
		attachment.bone_name = entry.parent
		var marker := Marker3D.new()
		marker.name = entry.name
		attachment.add_child(marker)
		marker.owner = scene
		marker.transform = entry.rest
