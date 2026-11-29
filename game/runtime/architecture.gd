extends Node3D

const STONE = preload("res://art_kit/stone.gdshader")
const PLINTH = preload("res://art_kit/props/plinth.glb")
const PROBE_LAYER := 17
var batches := {}
var meshes := {}
var mats := {}
var sconces: Array[OmniLight3D] = []
var rng := RandomNumberGenerator.new()
var fire_time := 0.0
var cinder_drift := ParticleProcessMaterial.new()
var cinder := QuadMesh.new()


func stone(key: String, color: Color, masonry: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = STONE
	mat.set_shader_parameter("tone", color)
	mat.set_shader_parameter("rock", preload("res://art_kit/props/textures/rock_face_03_diff_2k.jpg"))
	mat.set_shader_parameter("strata_normal", preload("res://art_kit/props/textures/rock_face_03_nor_gl_2k.jpg"))
	mat.set_shader_parameter("stone_arm", preload("res://art_kit/props/textures/rock_face_03_arm_2k.jpg"))
	mat.set_shader_parameter("slate", preload("res://art_kit/slate.jpg"))
	mat.set_shader_parameter("masonry", masonry)
	mat.set_shader_parameter("wetness", 0.96 if key == "floor" else 0.14)
	mats[key] = mat


func block(p: Vector3, size: Vector3, mat: String, rot := 0.0) -> void:
	instance("box", mat, Transform3D(Basis(Vector3.FORWARD, rot).scaled_local(size), p))


func instance(shape: String, mat: String, xf: Transform3D) -> void:
	var key = shape + "/" + mat
	if not batches.has(key):
		batches[key] = []
	batches[key].append(xf)


func column(p: Vector3, radius: float, height: float, mat: String) -> void:
	instance("round", mat, Transform3D(Basis().scaled(Vector3(radius * 2, height, radius * 2)), p))


func segment(a: Vector3, b: Vector3, w: float, depth: float, mat: String) -> void:
	var along = (b - a).normalized()
	var z_axis = Vector3.FORWARD if absf(along.dot(Vector3.FORWARD)) < 0.8 else Vector3.RIGHT
	var x_axis = along.cross(z_axis).normalized()
	var basis = Basis(x_axis, along, x_axis.cross(along)).scaled_local(
		Vector3(w, a.distance_to(b) + .045, depth)
	)
	instance("box", mat, Transform3D(basis, (a + b) / 2))


func arch(a: Vector3, b: Vector3, rise: float, width: float, depth: float, mat: String) -> void:
	var mid = (a + b) / 2
	for start in [a, b]:
		var prev: Vector3 = start
		for j in range(1, 10):
			var t = float(j) / 9.
			var q: Vector3 = start.lerp(mid, t) + Vector3.UP * rise * sqrt(t)
			segment(prev, q, width, depth, mat)
			prev = q


func collision_box(p: Vector3, size: Vector3) -> void:
	var body = StaticBody3D.new()
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.position = p
	body.add_child(col)
	add_child(body)


func glazing(p: Vector3, radius: float) -> void:
	var brass = "bronze"
	for j in range(48):
		var t = TAU * j / 48
		var u = TAU * (j + 1) / 48
		for r in [radius, radius * .77, radius * .27]:
			segment(
				p + Vector3(cos(t), sin(t), 0) * r,
				p + Vector3(cos(u), sin(u), 0) * r,
				.085,
				.22,
				brass
			)
	for j in range(12):
		var t = TAU * j / 12
		var dir = Vector3(cos(t), sin(t), 0)
		segment(p + dir * radius * .27, p + dir * radius, .08, .19, brass)
		var center = p + dir * radius * .54
		for k in range(12):
			var a = TAU * k / 12
			var b = TAU * (k + 1) / 12
			segment(
				center + Vector3(cos(a), sin(a), 0) * radius * .22,
				center + Vector3(cos(b), sin(b), 0) * radius * .22,
				.048,
				.12,
				"trim"
			)
	var glow = StandardMaterial3D.new()
	glow.albedo_color = Color("#516a75")
	glow.emission_enabled = true
	glow.emission = Color("#526e80")
	glow.emission_energy_multiplier = .48
	var disk = CylinderMesh.new()
	disk.top_radius = radius
	disk.bottom_radius = radius
	disk.height = .06
	var glass = MeshInstance3D.new()
	glass.mesh = disk
	glass.material_override = glow
	glass.rotation.x = PI / 2
	glass.position = p + Vector3.FORWARD * .16
	add_child(glass)


# Revolved sections in metres. Each ring is (radius, height) above the basket seat.
func ring_surface(surface: SurfaceTool, profile: Array, center: Vector3, sides: int) -> void:
	for row in range(profile.size() - 1):
		for j in sides:
			for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1),
					Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var section: Vector2 = profile[row + corner.y]
				var u := float(j + corner.x) / sides
				var direction := Vector3(cos(TAU * u), 0, sin(TAU * u))
				surface.set_uv(Vector2(u, float(row + corner.y) / (profile.size() - 1)))
				surface.add_vertex(center + direction * section.x + Vector3.UP * section.y)


func make_brazier_meshes() -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#393537")
	iron.metallic = .72
	iron.roughness = .46
	mats["iron"] = iron
	var bowl := SurfaceTool.new()
	bowl.begin(Mesh.PRIMITIVE_TRIANGLES)
	ring_surface(bowl, [Vector2(.052, -.12), Vector2(.11, -.105), Vector2(.225, .006),
			Vector2(.247, .025), Vector2(.245, .054), Vector2(.215, .055),
			Vector2(.145, -.012), Vector2(.001, -.010)], Vector3.ZERO, 16)
	bowl.generate_normals()
	meshes["basket"] = bowl.commit()
	var fire := ShaderMaterial.new()
	fire.shader = preload("res://art_kit/props/brazier_flame.gdshader")
	mats["fire"] = fire
	var flame := SurfaceTool.new()
	flame.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tongue in [Vector3(.018, .50, .016), Vector3(-.093, .31, -.02), Vector3(.07, .36, -.075)]:
		var h: float = tongue.y
		ring_surface(flame, [Vector2(h * .17, 0), Vector2(h * .25, h * .23),
				Vector2(h * .17, h * .52), Vector2(h * .075, h * .77), Vector2(.002, h)],
				Vector3(tongue.x, 0, tongue.z), 9)
	flame.generate_normals()
	meshes["flame"] = flame.commit()
	var ember := StandardMaterial3D.new()
	ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ember.albedo_color = Color(2.3, .42, .05)
	cinder.size = Vector2(.012, .024)
	cinder.material = ember
	cinder_drift.direction = Vector3(.13, 1, 0)
	cinder_drift.spread = 19.0
	cinder_drift.initial_velocity_min = .38
	cinder_drift.initial_velocity_max = .76
	cinder_drift.gravity = Vector3(.04, .10, 0)
	var fade := Curve.new()
	fade.add_point(Vector2(0, .5))
	fade.add_point(Vector2(.24, 1))
	fade.add_point(Vector2(1, 0))
	var size_over_life := CurveTexture.new()
	size_over_life.curve = fade
	cinder_drift.scale_curve = size_over_life


func brazier(foot: Vector3, side: int) -> void:
	var inward := Vector3(-side, 0, 0)
	var seat := foot + inward * 1.22 + Vector3.UP * 2.60
	var plate := foot + inward * .78 + Vector3.UP * 2.34
	block(plate, Vector3(.12, .50, .24), "iron")
	segment(plate - Vector3.UP * .16, seat - Vector3.UP * .12, .072, .072, "iron")
	segment(plate + Vector3.UP * .12, seat - Vector3.UP * .11, .055, .085, "iron")
	instance("basket", "iron", Transform3D(Basis.IDENTITY, seat))
	instance("flame", "fire", Transform3D(Basis.IDENTITY, seat))
	for i in 4:
		var spoke := Vector3(cos(i * PI / 2), 0, sin(i * PI / 2))
		segment(seat + spoke * .17, seat + spoke * .255 + Vector3.UP * .13, .022, .026, "iron")
	var light := OmniLight3D.new()
	light.position = seat + Vector3.UP * .19
	light.light_color = Color("#ff9a4f")
	light.set_layer_mask_value(PROBE_LAYER, true)
	light.light_energy = 3.6
	light.omni_range = 5.6
	light.omni_attenuation = 1.55
	light.shadow_enabled = is_equal_approx(foot.z, -19) or is_equal_approx(foot.z, 1)
	light.light_size = .10
	add_child(light)
	sconces.append(light)
	var sparks := GPUParticles3D.new()
	sparks.position = seat + Vector3.UP * .24
	sparks.amount = 4
	sparks.lifetime = 1.15
	sparks.randomness = .65
	sparks.visibility_aabb = AABB(Vector3(-.5, -.1, -.5), Vector3(1, 1.45, 1))
	sparks.visibility_range_end = 19.0
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.process_material = cinder_drift
	sparks.draw_pass_1 = cinder
	add_child(sparks)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	fire_time = fmod(fire_time + delta, TAU * 1000.0)
	for i in sconces.size():
		var phase := float(i) * 2.39
		sconces[i].light_energy = 3.6 + .24 * sin(fire_time * 3.2 + phase) + .13 * sin(fire_time * 6.7 - phase)


func add_hall_probe(label: String, z: float, length: float) -> void:
	var probe := ReflectionProbe.new()
	probe.name = label
	probe.position = Vector3(0, 6.2, z)
	probe.size = Vector3(21.6, 15.6, length)
	probe.origin_offset = Vector3(0, -3.8, 0)
	probe.box_projection = true
	# The vault has open ribs; those directions should return the real night sky.
	probe.interior = false
	probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	probe.enable_shadows = true
	probe.blend_distance = 1.8
	probe.cull_mask = 1 << (PROBE_LAYER - 1)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)


func _ready() -> void:
	rng.seed = 11617
	stone("stone", Color("#58606a"), 1.)
	stone("trim", Color("#777a77"), .28)
	stone("dark", Color("#373f48"), .8)
	stone("floor", Color("#73777c"), 1.)
	stone("bronze", Color("#85765a"), .08)
	meshes.box = BoxMesh.new()
	var plinth := PLINTH.instantiate()
	var carving: MeshInstance3D = plinth.find_child("PlinthStonework", true, false)
	meshes["plinth"] = carving.mesh
	plinth.free()
	make_brazier_meshes()
	var drum = CylinderMesh.new()
	drum.radial_segments = 10
	drum.rings = 1
	drum.top_radius = .5
	drum.bottom_radius = .5
	drum.height = 1.
	meshes.round = drum
	block(Vector3(0, -.35, -4), Vector3(24, .7, 40), "floor")
	collision_box(Vector3(0, -.35, -4), Vector3(24, .7, 40))
	for side in [-1, 1]:
		var x = side * 10.
		block(Vector3(x, 4, -4), Vector3(.8, 8, 40), "stone")
		collision_box(Vector3(x, 6, -4), Vector3(.8, 12, 40))
		for z in range(-19, 15, 5):
			var foot = Vector3(side * 6.6, 0, z)
			instance("plinth", "carved", Transform3D(Basis.IDENTITY, foot))
			column(foot + Vector3.UP * 4.4, .73, 7.4, "stone")
			collision_box(foot + Vector3.UP * 4, Vector3(1.45, 8, 1.45))
			for j in range(8):
				var off = Vector3(cos(j * PI / 4), 0, sin(j * PI / 4)) * .67
				column(foot + off + Vector3.UP * 4.4, .17, 7.4, "trim")
			for y in [1., 5.8, 7.85, 8.12]:
				column(foot + Vector3.UP * y, .93, .20, "trim")
			if z < 11:
				arch(foot + Vector3.UP * 8, foot + Vector3(0, 8, 5), 2.5, .32, .46, "trim")
				arch(foot + Vector3.UP * 8, Vector3(-foot.x, 8, z + 5), 5.9, .24, .33, "dark")
			if side == 1:
				arch(foot + Vector3.UP * 8, Vector3(-foot.x, 8, z), 6.1, .56, .65, "stone")
				arch(foot + Vector3.UP * 7.75, Vector3(-foot.x, 7.75, z), 6.1, .14, .72, "trim")
			block(Vector3(x - side * .52, 3.4, z), Vector3(.6, 6.8, 1.1), "trim")
			brazier(foot, side)
	for side in [-1, 1]:
		block(Vector3(side * 7.6, 7.3, -22.5), Vector3(7.4, 14.6, 1), "stone")
		block(Vector3(side * 5.3, .042, -4), Vector3(.10, .045, 37), "bronze")
		block(Vector3(side * 5.56, .045, -4), Vector3(.05, .05, 37), "trim")
	block(Vector3(0, 9.2, -22.9), Vector3(8, 5.8, .35), "dark")
	block(Vector3(0, 3.55, -22.7), Vector3(8, 7.1, 1), "dark")
	block(Vector3(0, 12.7, -22.7), Vector3(8, 2.6, 1), "stone")
	glazing(Vector3(0, 9.2, -22.25), 2.85)
	for side in [-1, 1]:
		for j in range(3):
			var x = side * (3.9 + j * .32)
			column(Vector3(x, 4.8, -22.0), .13, 9.5, "trim")
			arch(
				Vector3(-x, 6.65, -22.05),
				Vector3(x, 6.65, -22.05),
				5.35 + j * .32,
				.18,
				.46,
				"trim"
			)
		for z in [-17, -7, 3]:
			var root = Node3D.new()
			root.position = Vector3(side * 6.2, 7.35, z)
			root.scale = Vector3(1., 1., .22)
			root.rotation.y = side * .6
			add_child(root)
			preload("res://art_kit/vestment.gd").fabric(root, 3.25, .9, 0., Color("#5a3836"), false)
	for i in range(5):
		block(Vector3(0, i * .17, -16 - i * .65), Vector3(10 - i * .24, .27, 2.2), "trim")
		collision_box(Vector3(0, i * .17, -16 - i * .65), Vector3(10 - i * .24, .27, 2.2))
	collision_box(Vector3(0, 7, -23.1), Vector3(22, 14, 1))
	collision_box(Vector3(0, 4, 15.9), Vector3(24, 8, .5))
	for i in range(110):
		var side = rng.randf_range(6., 9.5) * (1 if i % 2 else -1)
		block(
			Vector3(side, .18, rng.randf_range(-21, 14)),
			Vector3(
				rng.randf_range(.18, .85), rng.randf_range(.16, .65), rng.randf_range(.22, .85)
			),
			"dark",
			rng.randf_range(-.5, .5)
		)
	for key in batches:
		var pieces = key.split("/")
		var multi = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes[pieces[0]]
		multi.instance_count = batches[key].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, batches[key][i])
		var node = MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = mats.get(pieces[1])
		if pieces[0] == "flame":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	# Capture only the static building and opaque flame mantles. Actors and spells
	# can sample both boxes without leaving a frozen image of themselves in either.
	for surface in find_children("*", "GeometryInstance3D", true, false):
		if not surface is GPUParticles3D:
			surface.set_layer_mask_value(PROBE_LAYER, true)
	add_hall_probe("NaveReflection", 2.2, 27.2)
	add_hall_probe("AltarReflection", -15.8, 18.0)
