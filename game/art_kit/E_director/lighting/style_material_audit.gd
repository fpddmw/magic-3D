extends RefCounted
## Scan active materials, overlay/next passes and shader includes once per resource.

var violations: Array[String] = []
var shader_count := 0
var _seen_materials := {}
var _seen_sources := {}
var _comments := RegEx.create_from_string('"(?:[^"\\\\]|\\\\.)*"|/\\*[\\s\\S]*?\\*/|//[^\\r\\n]*')
var _includes := RegEx.create_from_string('(?m)^\\s*#include\\s+"([^"]+)"')
var _vertex_mode := RegEx.create_from_string('(?s)\\brender_mode\\s+[^;]*\\bvertex_lighting\\b')


func scan(node: Node) -> void:
	var label := String(node.get_path()) if node.is_inside_tree() else String(node.name)
	if node is GeometryInstance3D:
		_material(node.material_overlay, label)
		if node.material_override:
			_material(node.material_override, label)
		else:
			_surfaces(node, label)
	for child in node.get_children(true):
		scan(child)


func _surfaces(node: GeometryInstance3D, label: String) -> void:
	if node is MeshInstance3D and node.mesh:
		for surface in node.mesh.get_surface_count():
			_material(node.get_active_material(surface), label)
	elif node is MultiMeshInstance3D and node.multimesh:
		_mesh(node.multimesh.mesh, label)
	elif node is GPUParticles3D:
		for index in node.draw_passes:
			_mesh(node.get_draw_pass_mesh(index), label)
	elif node is CPUParticles3D:
		_mesh(node.mesh, label)
	elif node is CSGShape3D:
		if "material" in node:
			_material(node.get("material") as Material, label)
		if node is CSGMesh3D and not node.material:
			_mesh(node.mesh, label)


func _mesh(mesh: Mesh, label: String) -> void:
	if mesh:
		for surface in mesh.get_surface_count():
			_material(mesh.surface_get_material(surface), label)


func _material(material: Material, label: String) -> void:
	if not material or _seen_materials.has(material):
		return
	_seen_materials[material] = true
	if material is BaseMaterial3D and material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_VERTEX:
		violations.append(label + " · BaseMaterial3D.SHADING_MODE_PER_VERTEX")
	if material is ShaderMaterial and material.shader:
		var shader: Shader = material.shader
		_source(shader.code, shader.resource_path, shader, label)
	_material(material.next_pass, label)


func _source(code: String, path: String, key: Variant, label: String) -> void:
	if _seen_sources.has(key):
		return
	_seen_sources[key] = true
	shader_count += 1
	var clean := ""
	var last := 0
	for part in _comments.search_all(code):
		clean += code.substr(last, part.get_start() - last)
		var match_text := part.get_string()
		if match_text.begins_with('"'):
			clean += match_text
		else:
			clean += " " + "\n".repeat(match_text.count("\n"))
		last = part.get_end()
	clean += code.substr(last)
	if _vertex_mode.search(clean):
		violations.append(label + " · vertex_lighting · " + path)
	for include_match in _includes.search_all(clean):
		var include_path := include_match.get_string(1)
		if not include_path.begins_with("res://"):
			include_path = path.get_base_dir().path_join(include_path).simplify_path()
		var include: ShaderInclude
		if ResourceLoader.exists(include_path, "ShaderInclude"):
			include = ResourceLoader.load(include_path, "ShaderInclude") as ShaderInclude
		if include:
			_source(include.code, include_path, include, label)
		else:
			violations.append(label + " · unresolved shader include · " + include_path)
