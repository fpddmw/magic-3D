extends Node3D

const WATER = preload("res://art_kit/media/water/water_surface_stylized.tres")
const WET = preload("res://art_kit/media/water/wet_film.tscn")
const RIPPLE = preload("res://art_kit/media/water/ripple.tscn")
const FOAM = preload("res://art_kit/media/water/foam_attach.tscn")
const PAINT = preload("res://art_kit/media/rock/rock_stylized.tres")
const BASALT = preload("res://art_kit/media/rock/rock_surface.tres")
const ICE = preload("res://art_kit/media/ice/ice_surface_stylized.tres")
const WATER_REFLECTION = preload("res://art_kit/media/water/water_emitter_reflection.gd")
const STEAM = preload("res://art_kit/media/thermal/brazier_smoke.tres")
const WATER_SIZE := Vector2(4.7, 1.70)
const WATER_HEIGHT := 0.86
const SHADOW_SIZE := 4096
const SHADOW_FILTER := RenderingServer.SHADOW_QUALITY_SOFT_HIGH

@export var floor_material: Material
@export var mist_material: FogMaterial
var channels: Array[Node3D] = []
var samples: Array[MeshInstance3D] = []
var static_parts: Array[MeshInstance3D] = []
var lights: Array[Node3D] = []
var steam: GPUParticles3D
var steam_contact := Vector3.ZERO
var ripple_clock := 0.0
var water_capture
var hot_contact := false
var conductor_tip: Marker3D
var contact_foam: GPUParticles3D
var previous_aa: Viewport.ScreenSpaceAA
var metal: StandardMaterial3D
var edge: StandardMaterial3D
var enamel: StandardMaterial3D


func surface(color: String, rough: float, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = rough
	mat.metallic = metallic
	return mat


func mesh_at(
	parent: Node3D, label: String, geo: Mesh, mat: Material, at: Vector3
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = geo
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node


func rect_outline(x: float, z: float, cut: float) -> PackedVector2Array:
	var corner := minf(cut, minf(x, z) * .40)
	return PackedVector2Array(
		[
			Vector2(-x + corner, -z),
			Vector2(x - corner, -z),
			Vector2(x, -z + corner),
			Vector2(x, z - corner),
			Vector2(x - corner, z),
			Vector2(-x + corner, z),
			Vector2(-x, z - corner),
			Vector2(-x, -z + corner)
		]
	)


func triangle(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, wear: float, moss: float
) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < .8:
		return
	var tangent := Vector3.RIGHT if absf(n.y) > .72 else n.cross(Vector3.UP).normalized()
	var bitangent := n.cross(tangent)
	for p: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(p.dot(tangent), p.dot(bitangent)) * .80)
		st.set_color(
			Color(wear * (.28 + .72 * absf(sin(p.x * 2.4 + p.y * 3.1 + p.z))), moss, 0.5, 1)
		)
		st.add_vertex(p)


func cut_mesh(
	outline: PackedVector2Array,
	height: float,
	bevel: float,
	slant := Vector2.ZERO,
	damp := 0.0,
	frost := false
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels := []
	var width := Vector2.ZERO
	for p in outline:
		width = width.max(p.abs())
	for k in 4:
		var ring := PackedVector3Array()
		for p in outline:
			var inner := p
			var y := (
				[-height * .5, -height * .5 + bevel, height * .5 - bevel, height * .5][k] as float
			)
			if k == 0 or k == 3:
				inner *= Vector2.ONE - Vector2.ONE * bevel / width
			if k >= 2:
				y += inner.dot(slant)
			ring.append(Vector3(inner.x, y, inner.y))
		levels.append(ring)
	for k in 3:
		for i in outline.size():
			var j := (i + 1) % outline.size()
			var a: Vector3 = levels[k][i]
			var b: Vector3 = levels[k][j]
			var c: Vector3 = levels[k + 1][j]
			var d: Vector3 = levels[k + 1][i]
			var wear := (.013 + .059 * pow(absf(sin(i * 6.81)), 2.0)) if k == 2 else 0.0
			if frost and (k == 2 or k == 0):
				wear = .71 + .25 * sin(i * 4.1)
			triangle(st, a, b, c, wear, damp if k == 0 else 0.0)
			triangle(st, a, c, d, wear, damp if k == 0 else 0.0)
	for i in range(1, outline.size() - 1):
		triangle(st, levels[3][0], levels[3][i], levels[3][i + 1], 0, 0)
		triangle(st, levels[0][0], levels[0][i + 1], levels[0][i], 0, 0)
	st.generate_tangents()
	return st.commit()


func block(
	parent: Node3D, label: String, size: Vector3, at: Vector3, mat: Material, bevel := .034
) -> MeshInstance3D:
	var geometry := cut_mesh(rect_outline(size.x * .5, size.z * .5, bevel * 2), size.y, bevel)
	var part := mesh_at(parent, label, geometry, mat, at)
	static_parts.append(part)
	return part


func batch_static_parts() -> void:
	# Each movable fixture retains its own local frame. Merge identical finishes
	# inside that frame, preserving the original triangles, UVs and vertex masks.
	var fixtures := {}
	for part in static_parts:
		var fixture := part.get_parent()
		if not fixtures.has(fixture):
			fixtures[fixture] = {}
		var material := part.material_override
		if not fixtures[fixture].has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			fixtures[fixture][material] = st
		fixtures[fixture][material].append_from(part.mesh, 0, part.transform)
		fixture.remove_child(part)
		part.free()
	static_parts.clear()
	for fixture: Node3D in fixtures:
		for material: Material in fixtures[fixture]:
			mesh_at(
				fixture,
				"Fixed hardware",
				fixtures[fixture][material].commit(),
				material,
				Vector3.ZERO
			)


func basin(center: Vector3, degrees: float) -> Node3D:
	var rig := Node3D.new()
	rig.name = "Channel%02d" % int(degrees)
	rig.position = center
	rig.rotation.y = deg_to_rad(degrees)
	add_child(rig)
	channels.append(rig)
	block(rig, "Reservoir bed", Vector3(5.22, .32, 2.22), Vector3(0, .25, 0), enamel, .07)
	# Submerged steps expose different absorption paths; small inlays give
	# refraction a visible, physical receiver in both identical specimens.
	for i in 3:
		var h := .068 + i * .102
		block(
			rig,
			"Depth step",
			Vector3(.54, h, 1.67),
			Vector3(-1.98 + i * .55, .41 + h * .5, 0),
			enamel,
			.022
		)
	for i in 9:
		if i > 2:
			block(
				rig,
				"Bed graduation",
				Vector3(.044, .021, 1.58),
				Vector3(-2 + i * .5, .416, 0),
				edge,
				.005
			)
	for sign_z in [-1, 1]:
		block(
			rig, "Long bank", Vector3(5.14, .63, .23), Vector3(0, .675, sign_z * .963), PAINT, .045
		)
		block(
			rig, "Rim inlay", Vector3(4.83, .017, .032), Vector3(0, .990, sign_z * .998), edge, .005
		)
	for sign_x in [-1, 1]:
		block(
			rig, "End bank", Vector3(.22, .63, 1.76), Vector3(sign_x * 2.456, .675, 0), PAINT, .042
		)
	var geometry := PlaneMesh.new()
	geometry.size = WATER_SIZE
	var water := mesh_at(rig, "Water", geometry, WATER, Vector3(0, WATER_HEIGHT, 0))
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var film := WET.instantiate() as Decal
	film.name = "Overflow film"
	film.position = Vector3(-1.56, .992, .96)
	film.size = Vector3(.93, .080, .23)
	rig.add_child(film)
	var mist := FogVolume.new()
	mist.name = "Water surface mist"
	mist.material = mist_material
	mist.size = Vector3(WATER_SIZE.x - .06, .17, WATER_SIZE.y - .06)
	mist.position.y = WATER_HEIGHT + mist.size.y * .5
	rig.add_child(mist)
	var probe := ReflectionProbe.new()
	probe.name = "Water reflection"
	probe.position.y = 1.28
	probe.size = Vector3(5.60, 4.1, 4.7)
	probe.origin_offset = Vector3(0, WATER_HEIGHT - probe.position.y, 0)
	probe.box_projection = true
	probe.enable_shadows = true
	probe.intensity = 1.20
	probe.max_distance = 14
	rig.add_child(probe)
	inscription(rig, "%d°" % int(degrees), Vector3(1.94, .996, .961), .10)
	return rig


func make_steam() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Water contact vapor"
	p.draw_pass_1 = STEAM
	p.amount = 12
	p.lifetime = 1.64
	p.preprocess = 1.64
	p.local_coords = false
	p.use_fixed_seed = true
	p.seed = 7811
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2, -.5, -2), Vector3(4, 4, 4))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = .10
	m.direction = Vector3.UP
	m.spread = 17
	m.initial_velocity_min = .47
	m.initial_velocity_max = .72
	m.gravity = Vector3(.19, .28, .05)
	m.anim_offset_max = 1
	m.scale_min = .52
	m.scale_max = .97
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0, .14, .57, 1])
	ramp.colors = PackedColorArray(
		[Color(1, 1, 1, 0), Color(1, 1, 1, .60), Color(1, 1, 1, .39), Color(1, 1, 1, 0)]
	)
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	m.color_ramp = ramp_tex
	p.process_material = m
	p.emitting = false
	add_child(p)
	return p


func update_contact() -> void:
	# Only the boiling station has a conductive lip. Closest point on the
	# real water rectangle moves with either fixture or heat source.
	var rig := channels[0]
	var local := rig.to_local(conductor_tip.global_position)
	var nearest := Vector3(
		clampf(local.x, -WATER_SIZE.x * .5, WATER_SIZE.x * .5),
		WATER_HEIGHT,
		clampf(local.z, -WATER_SIZE.y * .5, WATER_SIZE.y * .5)
	)
	var reach := local.distance_to(nearest)
	hot_contact = reach < .09 and local.y <= WATER_HEIGHT + .01 and lights[0].get("intensity") > .25
	steam_contact = rig.to_global(nearest)
	steam.global_position = steam_contact
	steam.emitting = hot_contact
	contact_foam.emitting = hot_contact
	if hot_contact:
		steam.amount_ratio = clampf((.10 - reach) * 20.0, 0, 1) * float(lights[0].get("intensity"))


func set_camera(target: Vector3, degrees: float, distance: float, yaw := 8.0) -> void:
	var pitch := deg_to_rad(degrees)
	var azimuth := deg_to_rad(yaw)
	$Camera.position = (
		target
		+ Vector3(sin(azimuth) * cos(pitch), sin(pitch), cos(azimuth) * cos(pitch)) * distance
	)
	$Camera.look_at(target)
	if water_capture:
		water_capture.sync_camera()


func inscription(parent: Node3D, value: String, position_m: Vector3, size_m: float) -> void:
	var label := Label3D.new()
	label.name = "Material identification"
	label.text = value
	label.position = position_m
	label.rotation.x = -PI * .5
	label.font_size = 52
	label.pixel_size = size_m / 52.0
	label.outline_size = 0
	label.modulate = Color("#b7b6a4")
	label.shaded = true
	label.double_sided = false
	parent.add_child(label)


func overview() -> void:
	set_camera(Vector3(0, .46, .25), 52.5, 18)


func _ready() -> void:
	previous_aa = get_viewport().screen_space_aa
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZE, false)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER)
	metal = surface("#475055", .55, .38)
	edge = surface("#887c65", .43, .55)
	enamel = surface("#334e50", .76)
	var ground := PlaneMesh.new()
	ground.size = Vector2(90, 90)
	mesh_at(self, "Studio floor", ground, floor_material, Vector3(0, -.39, 0))
	block(self, "Plinth shadow gap", Vector3(12.92, .23, 7.52), Vector3(0, -.23, .0), metal, .075)
	block(
		self,
		"Slate instrument table",
		Vector3(13.30, .28, 7.88),
		Vector3(0, -.055, 0),
		surface("#39474c", .83),
		.085
	)
	basin(Vector3(-2.66, 0, -.85), 0)
	basin(Vector3(3.25, 0, -.29), 90)
	lights = [$StillBrazier, $WindBrazier]
	var reflected_geometry: Array[MeshInstance3D] = []
	for source in lights:
		for body in source.get_children():
			if body is MeshInstance3D:
				reflected_geometry.append(body)
		block(
			self,
			"Burner mount",
			Vector3(1.17, .91, 1.06),
			source.position - Vector3(0, .46, 0),
			PAINT,
			.075
		)
	var shape := PackedVector2Array(
		[
			Vector2(-.68, -.39),
			Vector2(-.35, -.61),
			Vector2(.40, -.58),
			Vector2(.71, -.25),
			Vector2(.55, .41),
			Vector2(.22, .55),
			Vector2(-.49, .49),
			Vector2(-.75, .11)
		]
	)
	var rock := cut_mesh(shape, .89, .12, Vector2(-.16, .15), .16)
	for i in 3:
		var pos: Vector3 = [Vector3(-3.88, 0, 2.20), Vector3(-1.48, 0, 2.20), Vector3(.84, 0, 2.20)][i]
		var stage := block(
			self, "Specimen plinth", Vector3(1.96, .16, 1.76), pos + Vector3.UP * .17, metal, .048
		)
		var geom := cut_mesh(shape, 1.23, .22, Vector2(.27, -.23), 0.0, true) if i == 0 else rock
		var sample := mesh_at(
			self,
			["Ice", "Painted slate", "Reference basalt"][i],
			geom,
			[ICE, PAINT, BASALT][i],
			stage.position + Vector3.UP * (.72 if i == 0 else .54)
		)
		sample.rotation.y = -.22
		samples.append(sample)
		inscription(
			self, ["OPTICAL ICE", "PAINTED SLATE", "BASALT"][i], pos + Vector3(0, .093, 1.16), .18
		)
	# A copper immersion finger conducts heat from the first bowl through the
	# rim and below its waterline. Its tip is the vapor and meniscus source.
	var copper := surface("#a06e47", .40, .63)
	block(lights[0], "Heat conductor", Vector3(.13, .09, .61), Vector3(0, .51, .67), copper, .023)
	block(lights[0], "Immersion finger", Vector3(.13, .69, .11), Vector3(0, .21, .95), copper, .024)
	conductor_tip = Marker3D.new()
	conductor_tip.position = Vector3(0, -.14, .95)
	lights[0].add_child(conductor_tip)
	contact_foam = FOAM.instantiate() as GPUParticles3D
	contact_foam.name = "Boiling meniscus"
	contact_foam.amount = 5
	contact_foam.scale = Vector3.ONE * .17
	conductor_tip.add_child(contact_foam)
	contact_foam.position.y = .035
	batch_static_parts()
	water_capture = WATER_REFLECTION.new()
	water_capture.name = "Coplanar reflection"
	add_child(water_capture)
	water_capture.bind(
		[channels[0].get_node("Water"), channels[1].get_node("Water")], $Camera, reflected_geometry
	)
	steam = make_steam()
	update_contact()
	overview()


func _process(delta: float) -> void:
	update_contact()
	ripple_clock += delta
	if hot_contact and ripple_clock >= 1.75:
		ripple_clock = 0.0
		var ring := RIPPLE.instantiate() as GPUParticles3D
		ring.scale *= .38
		add_child(ring)
		# Leave a full ring radius inside the wetted footprint.
		var local := channels[0].to_local(steam_contact)
		local.z = clampf(local.z, -WATER_SIZE.y * .5 + .28, WATER_SIZE.y * .5 - .28)
		ring.global_position = channels[0].to_global(local + Vector3.UP * .012)


func _exit_tree() -> void:
	get_viewport().screen_space_aa = previous_aa
	RenderingServer.directional_shadow_atlas_set_size(
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size"),
		ProjectSettings.get_setting(
			"rendering/lights_and_shadows/directional_shadow/16_bits", false
		)
	)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		ProjectSettings.get_setting(
			"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"
		)
	)
