@tool
extends EditorScenePostImport

func _post_import(scene: Node) -> Object:
	var key := get_source_file().get_file().get_basename()
	var stone := load("res://art_kit/architecture/flagstone.tres" if key.begins_with("floor_flagstone") else "res://art_kit/architecture/trim.tres") as ShaderMaterial
	var meshes := scene.find_children("*","MeshInstance3D",true,false)
	if scene is MeshInstance3D:
		meshes.append(scene)
	for item: MeshInstance3D in meshes:
		for surface in item.mesh.get_surface_count():
			item.mesh.surface_set_material(surface,stone)
		var size := 256 if key.begins_with("floor_flagstone") or key.begins_with("wall_") or key.begins_with("arch_") else 192
		if str(item.name).begins_with("Spall_"):
			size = 64
		item.mesh.lightmap_size_hint = Vector2i(size,size)
		item.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		item.layers = 1
		if key.begins_with("floor_flagstone"):
			# A single uninterrupted walk plane keeps joints and loose chips out of locomotion.
			var body := StaticBody3D.new()
			body.name = "WalkSurface"
			item.add_child(body)
			body.owner = scene
			var collider := CollisionShape3D.new()
			collider.name = "ContinuousDeck"
			var box := BoxShape3D.new()
			box.size = Vector3(4.0,0.28,4.0)
			collider.shape = box
			collider.position.y = -0.14
			body.add_child(collider)
			collider.owner = scene
	return scene
