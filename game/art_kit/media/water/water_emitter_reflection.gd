extends Node3D
## A planar radiance pass for bright moving geometry. Several coplanar water
## surfaces can share it. The local probes still supply the surrounding room.
## Call bind() after placing the water and assembling its emissive meshes and housings.

var reflected_view: SubViewport
var reflected_eye: Camera3D
var source_eye: Camera3D
var plane: Node3D
var shared: ShaderMaterial
var original: ShaderMaterial
var bound_surfaces: Array[MeshInstance3D] = []
var drawings: Dictionary[MeshInstance3D, MeshInstance3D] = {}
var parameters := {}


func bind(surfaces: Array, camera: Camera3D, geometry: Array[MeshInstance3D]) -> void:
	if surfaces.is_empty() or not is_instance_valid(camera):
		push_error("A water plane and a presentation camera are required.")
		return
	plane = surfaces[0]
	original = plane.get("material_override")
	for surface: MeshInstance3D in surfaces:
		var normal := plane.global_basis.y.normalized()
		if (
			surface.material_override != original
			or absf(normal.dot(surface.global_basis.y.normalized())) < .9999
			or absf(normal.dot(surface.global_position - plane.global_position)) > .002
		):
			push_error("Each planar radiance pass requires one water material and one water plane.")
			return
	source_eye = camera
	shared = original.duplicate()
	for water: MeshInstance3D in surfaces:
		water.material_override = shared
		bound_surfaces.append(water)
	reflected_view = SubViewport.new()
	reflected_view.name = "Emitter radiance"
	reflected_view.transparent_bg = true
	reflected_view.use_hdr_2d = true
	# Only emitted radiance belongs in this pass. Sharing the whole scene
	# would render its directional-shadow cascades again from beneath the pool.
	reflected_view.world_3d = World3D.new()
	reflected_view.positional_shadow_atlas_size = 0
	reflected_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(reflected_view)
	reflected_eye = Camera3D.new()
	reflected_eye.name = "Mirrored eye"
	# Measure emitted radiance against transparent black. Fog, glow, ambient
	# light and tone mapping are applied by the presentation viewport.
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	reflected_eye.environment = environment
	reflected_view.add_child(reflected_eye)
	reflected_eye.current = true
	add_emitters(geometry)
	shared.set_shader_parameter("emitter_radiance", reflected_view.get_texture())
	shared.set_shader_parameter("emitter_reflection", true)
	sync_camera()


func add_emitters(geometry: Array[MeshInstance3D]) -> void:
	for source in geometry:
		if drawings.has(source): continue
		var drawing := MeshInstance3D.new()
		drawing.mesh = source.mesh
		drawing.material_override = source.material_override
		for surface_id in source.get_surface_override_material_count():
			drawing.set_surface_override_material(
				surface_id, source.get_surface_override_material(surface_id)
			)
		drawing.extra_cull_margin = source.extra_cull_margin
		drawing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		reflected_view.add_child(drawing)
		drawings[source] = drawing
		var uniforms: Dictionary[StringName, Variant] = {}
		for property in source.get_property_list():
			var key := String(property.name)
			if key.begins_with("instance_shader_parameters/"):
				var param := StringName(key.get_slice("/", 1))
				var value: Variant = source.get_instance_shader_parameter(param)
				drawing.set_instance_shader_parameter(param, value)
				uniforms[param] = value
		parameters[source] = uniforms

func sync_camera() -> void:
	if not is_instance_valid(source_eye):
		return
	for source: MeshInstance3D in drawings.keys():
		var drawing: MeshInstance3D = drawings[source]
		if not is_instance_valid(source):
			drawing.queue_free()
			drawings.erase(source)
			parameters.erase(source)
			continue
		drawing.visible = source.is_visible_in_tree()
		if drawing.transform != source.global_transform:
			drawing.transform = source.global_transform
		var uniforms: Dictionary = parameters[source]
		for param: StringName in uniforms:
			var value: Variant = source.get_instance_shader_parameter(param)
			if not is_same(uniforms[param], value):
				drawing.set_instance_shader_parameter(param, value)
				uniforms[param] = value
	var size_px := Vector2i(source_eye.get_viewport().get_visible_rect().size)
	var target_size := Vector2i(
		maxi(32, roundi(size_px.x / 3.0)), maxi(32, roundi(size_px.y / 3.0))
	)
	var normal := plane.global_basis.y.normalized()
	var eye := source_eye.global_position
	var mirrored := eye - 2.0 * normal * (eye - plane.global_position).dot(normal)
	var forward := (-source_eye.global_basis.z).bounce(normal)
	var up := source_eye.global_basis.y.bounce(normal)
	var next_eye := Transform3D(Basis.looking_at(forward, up), mirrored)
	if reflected_eye.global_transform != next_eye:
		reflected_eye.global_transform = next_eye
	if reflected_eye.fov != source_eye.fov:
		reflected_eye.fov = source_eye.fov
	if reflected_eye.keep_aspect != source_eye.keep_aspect:
		reflected_eye.keep_aspect = source_eye.keep_aspect
	if reflected_eye.near != source_eye.near:
		reflected_eye.near = source_eye.near
	if reflected_eye.far != source_eye.far:
		reflected_eye.far = source_eye.far
	configure_projection(target_size)


func configure_projection(target_size: Vector2i) -> void:
	if reflected_view.size != target_size:
		reflected_view.size = target_size


func _process(_delta: float) -> void:
	sync_camera()


func _exit_tree() -> void:
	for surface in bound_surfaces:
		if is_instance_valid(surface) and surface.material_override == shared:
			surface.material_override = original
	bound_surfaces.clear()
