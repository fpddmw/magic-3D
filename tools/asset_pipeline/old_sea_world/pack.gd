extends SceneTree
## Offline only. Subassemblies stay separate so replacing one removes its supports too.

const DESTINATION := "res://art_lab/old_sea/blocks/"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var source := FileAccess.open(args[0], FileAccess.READ)
	var root := Node3D.new()
	root.name = args[1]
	while source.get_position() < source.get_length():
		var metadata_size := source.get_32()
		var vertices := source.get_32()
		var indices := source.get_32()
		var meta: Array = JSON.parse_string(source.get_buffer(metadata_size).get_string_from_utf8())
		var channels := []
		channels.resize(Mesh.ARRAY_MAX)
		var xyz := source.get_buffer(vertices * 12)
		var normals := source.get_buffer(vertices * 12)
		var uv := source.get_buffer(vertices * 8)
		var points := PackedVector3Array()
		var directions := PackedVector3Array()
		var weights := PackedVector2Array()
		points.resize(vertices)
		directions.resize(vertices)
		weights.resize(vertices)
		for i in vertices:
			points[i] = Vector3(xyz.decode_float(i*12), xyz.decode_float(i*12+4), xyz.decode_float(i*12+8))
			directions[i] = Vector3(normals.decode_float(i*12), normals.decode_float(i*12+4), normals.decode_float(i*12+8))
			weights[i] = Vector2(uv.decode_float(i*8), uv.decode_float(i*8+4))
		channels[Mesh.ARRAY_VERTEX] = points
		channels[Mesh.ARRAY_NORMAL] = directions
		channels[Mesh.ARRAY_TEX_UV] = weights
		channels[Mesh.ARRAY_INDEX] = source.get_buffer(indices*4).to_int32_array()
		var shape := ArrayMesh.new()
		shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, channels)
		shape.surface_set_name(0, meta[1])
		var piece := MeshInstance3D.new()
		piece.name = meta[0]
		piece.position = Vector3(meta[3], meta[4], meta[5])
		piece.rotation.y = meta[6]
		piece.mesh = shape
		piece.set_meta(&"solid", meta[2])
		root.add_child(piece)
		piece.owner = root
		if piece.name != meta[0]:
			push_error("Repeated component " + str(meta[0]))
			root.free()
			quit(1)
			return
	var scene := PackedScene.new()
	var error := scene.pack(root)
	if error == OK:
		error = ResourceSaver.save(scene, DESTINATION + str(root.name) + ".scn", ResourceSaver.FLAG_COMPRESS)
	root.free()
	if error != OK:
		push_error(error_string(error))
	quit(error)
