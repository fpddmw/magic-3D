extends RefCounted

# Observe actual scene entries, including zero mounts on a missed receipt.
var scenes := {}
var tree: SceneTree


func watch(source: SceneTree) -> void:
	tree = source
	tree.node_added.connect(entered)


func entered(node: Node) -> void:
	var path := node.scene_file_path
	if not path.begins_with("res://art_kit/") or not path.ends_with(".tscn"):
		return
	scenes[path] = scenes.get(path, 0) + 1


func close() -> void:
	tree.node_added.disconnect(entered)
	print("AB MOUNTS ", JSON.stringify(scenes))


# Render the entry frame without advancing physics, particles or the art clock.
static func still(viewport: Viewport) -> Image:
	RenderingServer.force_draw(false, 0.)
	var img := viewport.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img
