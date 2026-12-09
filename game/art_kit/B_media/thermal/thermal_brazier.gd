extends Node3D
## Root is the foot of the vessel. Wind is expressed in world metres/second.

const FLAME = preload("res://art_kit/B_media/thermal/brazier_flame.gdshader")
const EMBER = preload("res://art_kit/B_media/thermal/brazier_coals.gdshader")
const FUEL = preload("res://art_kit/B_media/thermal/textures/brazier_fire_8x8.png")
const CRUST = preload("res://art_kit/B_media/thermal/lookdev/basalt_relief.png")
const SMOKE = preload("res://art_kit/B_media/thermal/brazier_smoke.tres")
const SPARK = preload("res://art_kit/B_media/thermal/coal_mesh.tres")
@export_range(0, 1) var intensity := 0.9
@export var wind_bias := Vector3.ZERO
@export var phase_offset := 0.0
var animation_time := 0.0
var fuel: MeshInstance3D
var tongues: Array[MeshInstance3D] = []
var wisps: GPUParticles3D
var sparks: GPUParticles3D


func _mesh(label: String, geometry: Mesh, material: Material = null) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = geometry
	instance.material_override = material
	add_child(instance)
	return instance


func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.length_squared() < 0.5:
		return
	for p: Vector3 in [a, b, c]:
		st.set_normal(normal)
		st.set_color(color)
		st.set_uv(Vector2(p.x + 0.39 * p.y, p.z + 0.71 * p.y) * 2.6)
		st.add_vertex(p)


func _rings(st: SurfaceTool, rings: Array, color: Color, charred := false) -> void:
	for level in range(rings.size() - 1):
		var lo: PackedVector3Array = rings[level]
		var hi: PackedVector3Array = rings[level + 1]
		var face_color := color
		if charred:
			face_color.r += [0.76, 0.37, 0.045, 0.0][level]
		for i in lo.size():
			var j := (i + 1) % lo.size()
			_face(st, lo[i], lo[j], hi[j], face_color)
			_face(st, lo[i], hi[j], hi[i], face_color)


func _vessel(profile: Array, sides: int, label: String, metal: Color, roughness: float) -> void:
	var rings := []
	for point: Vector2 in profile:
		var ring := PackedVector3Array()
		for i in sides:
			var angle := TAU * (i + 0.5) / sides
			ring.append(Vector3(cos(angle) * point.x, point.y, sin(angle) * point.x))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rings(st, rings, Color.WHITE)
	var finish := StandardMaterial3D.new()
	finish.albedo_color = metal
	finish.metallic = 0.61
	finish.roughness = roughness
	_mesh(label, st.commit(), finish)


func _coals() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9587
	# Closed fuel bed with raised lumps embedded in the incandescent substrate.
	var rings := []
	for p: Vector2 in [
		Vector2(.0, .48), Vector2(.47, .52), Vector2(.42, .57), Vector2(.20, .59), Vector2(.0, .60)
	]:
		var ring := PackedVector3Array()
		for i in 18:
			ring.append(Vector3(cos(TAU * i / 18) * p.x, p.y, sin(TAU * i / 18) * p.x))
		rings.append(ring)
	_rings(st, rings, Color(.71, 0, .2))
	for i in 35:
		var angle := i * 2.399963
		var radius := .416 * sqrt((i + .5) / 35)
		var center := Vector3(
			cos(angle) * radius, .58 + .056 * (1 - radius / .42), sin(angle) * radius
		)
		var size := rng.randf_range(.065, .115)
		var irregular := PackedFloat32Array()
		for j in 7:
			irregular.append(rng.randf_range(.78, 1.20))
		var faces := []
		for p: Vector2 in [
			Vector2(.39, -.48),
			Vector2(1.0, -.08),
			Vector2(.78, .54),
			Vector2(.24, .91),
			Vector2(0, .96)
		]:
			var layer := PackedVector3Array()
			for j in 7:
				var theta := TAU * j / 7 + angle + p.y * .19
				layer.append(
					(
						center
						+ (
							Vector3(
								cos(theta) * p.x * irregular[j],
								p.y,
								sin(theta) * p.x * irregular[j]
							)
							* size
						)
					)
				)
			faces.append(layer)
		_rings(st, faces, Color(rng.randf_range(.0, .08), 0, rng.randf()), true)
	var mat := ShaderMaterial.new()
	mat.shader = EMBER
	mat.set_shader_parameter("crust", CRUST)
	fuel = _mesh("Coal bed", st.commit(), mat)


func _plume(
	label: String, mesh: Mesh, n: int, life: float, speed: float, alpha: float
) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = label
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	motion.emission_sphere_radius = .15
	motion.direction = Vector3.UP
	motion.spread = 18
	motion.initial_velocity_min = speed * .55
	motion.initial_velocity_max = speed
	motion.scale_min = .48
	motion.scale_max = 1.1
	motion.anim_offset_max = 1.0
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, .16, .55, 1])
	gradient.colors = PackedColorArray(
		[Color(1, 1, 1, 0), Color(1, 1, 1, alpha), Color(1, 1, 1, alpha * .63), Color(1, 1, 1, 0)]
	)
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	motion.color_ramp = ramp
	particles.process_material = motion
	particles.draw_pass_1 = mesh
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.amount = n
	particles.lifetime = life
	particles.preprocess = life
	particles.local_coords = true
	particles.use_fixed_seed = true
	particles.seed = 137
	particles.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
	particles.position.y = .79
	add_child(particles)
	return particles


func _ready() -> void:
	_vessel(
		[
			Vector2(.34, .0),
			Vector2(.39, .035),
			Vector2(.38, .10),
			Vector2(.25, .15),
			Vector2(.21, .28),
			Vector2(.32, .32),
			Vector2(.47, .45),
			Vector2(.54, .61),
			Vector2(.55, .68),
			Vector2(.47, .68),
			Vector2(.43, .54),
			Vector2(.0, .48)
		],
		14,
		"Hammered bowl",
		Color("#53493f"),
		.56
	)
	for height in [.09, .33, .61]:
		var r := .386 if height < .2 else (.336 if height < .4 else .544)
		_vessel(
			[
				Vector2(r - .012, height - .022),
				Vector2(r + .014, height - .008),
				Vector2(r + .014, height + .013),
				Vector2(r - .009, height + .019)
			],
			14,
			"Cast band",
			Color("#81664c"),
			.43
		)
	_coals()
	var mat := ShaderMaterial.new()
	mat.shader = FLAME
	mat.set_shader_parameter("combustion", FUEL)
	for offset: Vector3 in [
		Vector3(-.135, .56, .02), Vector3(.14, .55, -.09), Vector3(.04, .54, .25)
	]:
		var plane := QuadMesh.new()
		plane.size = Vector2(.90, 1.61) * (1.0 - .095 * tongues.size())
		plane.center_offset.y = plane.size.y * .39
		var sheet := _mesh("Combustion", plane, mat)
		sheet.position = offset
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.extra_cull_margin = 1.8
		tongues.append(sheet)
	sparks = _plume("Sparks", SPARK, 10, 1.1, .83, .94)
	wisps = _plume("Lit smoke", SMOKE, 5, 1.75, .52, .19)
	set_intensity(intensity)
	set_wind_bias(wind_bias)
	set_combustion_time(0)


func set_intensity(value: float) -> void:
	intensity = clampf(value, 0, 1)
	if fuel == null:
		return
	fuel.set_instance_shader_parameter("strength", intensity)
	for tongue in tongues:
		tongue.set_instance_shader_parameter("strength", intensity)
	for particles in [wisps, sparks]:
		particles.amount_ratio = intensity
		particles.emitting = intensity > .01
	$ThermalLight.set_output(0.14 + 2.48 * intensity)


func set_wind_bias(wind_vec: Vector3) -> void:
	wind_bias = wind_vec.limit_length(4.0)
	if not is_node_ready() and wisps == null:
		return
	for tongue in tongues:
		tongue.set_instance_shader_parameter("drift", wind_bias * .43)
	var local_wind := global_transform.basis.inverse() * wind_bias
	for particles in [wisps, sparks]:
		var motion: ParticleProcessMaterial = particles.process_material
		motion.direction = (Vector3.UP + local_wind * .33).normalized()
		motion.gravity = Vector3.UP * .39 + local_wind * .67


func set_combustion_time(seconds: float) -> void:
	animation_time = seconds
	for i in tongues.size():
		tongues[i].set_instance_shader_parameter(
			"frame", fposmod((seconds + phase_offset) * 60 + i * 17.0, 64)
		)


func _process(delta: float) -> void:
	set_combustion_time(animation_time + delta)
