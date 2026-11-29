extends SceneTree
## Load native scenes and materials too: editor --import converts source assets.
const ROOTS := ["res://art_kit/chunks", "res://art_kit/media", "res://art_kit/families/F03_arc_blade",
	"res://art_kit/families/F04_wave", "res://art_kit/effects/X07_pressure_dust_ring"]
const TYPES := ["glb", "png", "wav", "tscn", "tres", "gdshader"]
var loaded := {}
var failed: Array[String] = []

func scan(folder: String) -> void:
	for name in DirAccess.get_files_at(folder):
		var ext := name.get_extension()
		if ext not in TYPES:
			continue
		var path := folder.path_join(name)
		var asset := ResourceLoader.load(path)
		if not asset:
			failed.append(path)
			continue
		if asset is PackedScene:
			var node: Node = asset.instantiate()
			if not node:
				failed.append(path)
				continue
			node.free()
		loaded[path] = asset.get_class()
	for sub in DirAccess.get_directories_at(folder):
		scan(folder.path_join(sub))

func _initialize() -> void:
	for folder in ROOTS:
		scan(folder)
	print("WA_RESOURCES ", JSON.stringify({"loaded":loaded, "failed":failed}))
	quit(0 if failed.is_empty() and not loaded.is_empty() else 1)
