extends SceneTree
## The editor imports foreign formats. Check native resources and shader includes as well.
var loaded := {}
var failures: Array[String] = []

func scan(folder: String) -> void:
	if FileAccess.file_exists(folder.path_join(".gdignore")): return
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() not in ["glb","png","jpg","tscn","tres","gd","gdshader","gdshaderinc"]: continue
		var path := folder.path_join(name)
		var asset := ResourceLoader.load(path)
		if not asset:
			failures.append(path)
			continue
		loaded[path] = asset.get_class()
		if asset is PackedScene:
			var node: Node = asset.instantiate()
			if node: node.free()
			else: failures.append(path)
	for sub in DirAccess.get_directories_at(folder):
		scan(folder.path_join(sub))

func _initialize() -> void:
	for folder in ["props","media/ice","media/rock","media/water","media/thermal","families/F08_open_veil"]:
		scan("res://art_kit/" + folder)
	# MaterialStudio runs in the GPU pass. Its stage allocates nodes in _ready.
	print("LD_RESOURCES ", JSON.stringify({"loaded":loaded,"failed":failures}))
	quit(0 if failures.is_empty() and not loaded.is_empty() else 1)
