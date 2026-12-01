extends Node3D
## 24x24 m ruined gothic chapel courtyard greybox for Gate #1 style-frame capture.
## Built solely from engine primitives/SurfaceTool so zero external image imports are required.

const COURTYARD_HALF := 12.0
const MAGE_POS := Vector3(-2.7, 0.0, 1.45)
const KNIGHT_POS := Vector3(3.1, 0.0, -1.15)
const MAGE_HEIGHT_M := 1.80

var camera := Camera3D.new()
var world_env := WorldEnvironment.new()
var environment := Environment.new()
var moonlight := DirectionalLight3D.new()
var follow_light := OmniLight3D.new()

var still_group := Node3D.new()
var f03_group := Node3D.new()
var t3_group := Node3D.new()

var current_shot := "01_still"
var base_cam_transform := Transform3D.IDENTITY

var mat_stone_floor: StandardMaterial3D
var mat_stone_dark: StandardMaterial3D
var mat_stone_trim: StandardMaterial3D
var mat_water: StandardMaterial3D
var mat_mage_cloak: StandardMaterial3D
var mat_mage_trim: StandardMaterial3D
var mat_knight_stone: StandardMaterial3D
var mat_knight_trim: StandardMaterial3D
var mat_brazier_iron: StandardMaterial3D
var mat_ember: StandardMaterial3D


func _ready() -> void:
	_init_materials()
	_build_environment()
	_build_architecture()
	_build_water_channel()
	_build_rubble_cluster()
	_build_braziers()
	_build_mage()
	_build_stone_knight()
	_build_f03_layer()
	_build_t3_omen_layer()
	_setup_camera()
	apply_shot(current_shot)


func _init_materials() -> void:
	# Desaturated matte grey-blue stone palette (value <= 0.42, saturation <= 0.16)
	# Leaves headroom for chiaroscuro moonlight highlight without exceeding 60% env luminance.
	mat_stone_floor = StandardMaterial3D.new()
	mat_stone_floor.albedo_color = Color.from_hsv(0.59, 0.12, 0.30)
	mat_stone_floor.roughness = 0.90
	mat_stone_floor.metallic = 0.0

	mat_stone_dark = StandardMaterial3D.new()
	mat_stone_dark.albedo_color = Color.from_hsv(0.58, 0.14, 0.22)
	mat_stone_dark.roughness = 0.92
	mat_stone_dark.metallic = 0.0

	mat_stone_trim = StandardMaterial3D.new()
	mat_stone_trim.albedo_color = Color.from_hsv(0.57, 0.10, 0.38)
	mat_stone_trim.roughness = 0.86
	mat_stone_trim.metallic = 0.0

	mat_water = StandardMaterial3D.new()
	mat_water.albedo_color = Color(0.03, 0.09, 0.13)
	mat_water.roughness = 0.06
	mat_water.metallic = 0.04
	mat_water.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	mat_mage_cloak = StandardMaterial3D.new()
	mat_mage_cloak.albedo_color = Color.from_hsv(0.60, 0.18, 0.25)
	mat_mage_cloak.roughness = 0.86

	mat_mage_trim = StandardMaterial3D.new()
	mat_mage_trim.albedo_color = Color.from_hsv(0.11, 0.10, 0.62)
	mat_mage_trim.roughness = 0.72

	mat_knight_stone = StandardMaterial3D.new()
	mat_knight_stone.albedo_color = Color.from_hsv(0.58, 0.11, 0.36)
	mat_knight_stone.roughness = 0.84

	mat_knight_trim = StandardMaterial3D.new()
	mat_knight_trim.albedo_color = Color.from_hsv(0.57, 0.09, 0.48)
	mat_knight_trim.roughness = 0.72

	mat_brazier_iron = StandardMaterial3D.new()
	mat_brazier_iron.albedo_color = Color(0.09, 0.10, 0.12)
	mat_brazier_iron.roughness = 0.78

	mat_ember = StandardMaterial3D.new()
	mat_ember.albedo_color = Color(1.0, 0.56, 0.18)
	mat_ember.emission_enabled = true
	mat_ember.emission = Color(1.0, 0.50, 0.14)
	mat_ember.emission_energy_multiplier = 2.6


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_deg := Vector3.ZERO, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, pos: Vector3, top_r: float, bottom_r: float, h: float, radial: int, mat: Material, rot_deg := Vector3.ZERO, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bottom_r
	cyl.height = h
	cyl.radial_segments = radial
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.11, 0.16, 0.26)
	sky_mat.sky_horizon_color = Color(0.16, 0.23, 0.34)
	sky_mat.ground_bottom_color = Color(0.03, 0.05, 0.08)
	sky_mat.ground_horizon_color = Color(0.09, 0.14, 0.20)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# Deep teal-indigo shadows (NO crushed pure black, keep env saturation <= 25%)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.135, 0.160, 0.185)
	environment.ambient_light_energy = 0.36
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.0

	# Glow strictly reserved for magic > 1.15
	environment.glow_enabled = true
	environment.glow_hdr_threshold = 1.15
	environment.glow_intensity = 0.68
	environment.glow_bloom = 0.22

	# Depth + height fog + lightweight temporal volumetric fog for moonlight beam
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.09, 0.14, 0.19)
	environment.fog_density = 0.0040
	environment.fog_height = 1.6
	environment.fog_height_density = 0.065
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.014
	environment.volumetric_fog_albedo = Color(0.28, 0.40, 0.50)
	environment.volumetric_fog_emission = Color(0.010, 0.020, 0.032)
	environment.volumetric_fog_length = 34.0
	environment.volumetric_fog_temporal_reprojection_enabled = true

	world_env.environment = environment
	add_child(world_env)

	# Single primary static light: cold moonlight slashing through broken chapel roof
	moonlight.name = "Moonlight"
	moonlight.light_color = Color(0.84, 0.90, 0.98)
	moonlight.light_energy = 2.55
	moonlight.shadow_enabled = true
	moonlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moonlight.directional_shadow_max_distance = 36.0
	moonlight.directional_shadow_blend_splits = true
	moonlight.shadow_blur = 2.0
	moonlight.shadow_opacity = 0.94
	moonlight.rotation_degrees = Vector3(-44.0, -32.0, 0.0)
	add_child(moonlight)

	# Soft shadowless follow light on mage for top-down readability
	follow_light.name = "MageFollowLight"
	follow_light.light_color = Color(0.76, 0.85, 0.94)
	follow_light.light_energy = 1.15
	follow_light.omni_range = 4.6
	follow_light.omni_attenuation = 1.6
	follow_light.shadow_enabled = false
	follow_light.position = MAGE_POS + Vector3(0.0, 2.1, 0.0)
	add_child(follow_light)


func _build_pillar(parent: Node3D, base_pos: Vector3, height: float, broken_top := false) -> void:
	# Stepped heavy chamfered plinth + fluted/octagonal column + capital
	_add_box(parent, base_pos + Vector3(0, 0.22, 0), Vector3(1.85, 0.44, 1.85), mat_stone_dark)
	_add_box(parent, base_pos + Vector3(0, 0.56, 0), Vector3(1.48, 0.28, 1.48), mat_stone_trim)
	var shaft_h := height - 0.70
	_add_cyl(parent, base_pos + Vector3(0, 0.70 + shaft_h * 0.5, 0), 0.50, 0.56, shaft_h, 8, mat_stone_floor)
	if not broken_top:
		_add_box(parent, base_pos + Vector3(0, height + 0.16, 0), Vector3(1.42, 0.34, 1.42), mat_stone_trim)
	else:
		_add_box(parent, base_pos + Vector3(-0.14, height + 0.05, 0.08), Vector3(0.72, 0.38, 0.66), mat_stone_dark, Vector3(12, 18, -15))


func _build_architecture() -> void:
	var arch := Node3D.new()
	arch.name = "CourtyardArchitecture"
	add_child(arch)

	# Main 24x24 m courtyard slab with sunken cutout framing around water channel
	_add_box(arch, Vector3(0.0, -0.30, 0.0), Vector3(24.0, 0.60, 24.0), mat_stone_dark, Vector3.ZERO, false)

	# Even flagstone paving slabs capped strictly at y <= 0.015 so ground sigils at y = 0.045 never z-clip
	var rng := RandomNumberGenerator.new()
	rng.seed = 4041
	var tile := 2.4
	for ix in range(-5, 5):
		for iz in range(-5, 5):
			var cx := (ix + 0.5) * tile
			var cz := (iz + 0.5) * tile
			# Leave sunken water channel open on east-south strip (x in [2.6, 5.2], z in [0.8, 11.2])
			if cx > 2.4 and cx < 5.0 and cz > 0.2 and cz < 11.4:
				continue
			var h_jit := rng.randf_range(0.035, 0.055)
			var slab_mat := mat_stone_floor if (ix + iz) % 2 == 0 else mat_stone_dark
			_add_box(arch, Vector3(cx, 0.015 - h_jit * 0.5, cz), Vector3(tile - 0.10, h_jit, tile - 0.10), slab_mat)

	# Perimeter west & east stepped wall bays + tall colonnade (keep south side z > 7 open for camera!)
	for side in [-1.0, 1.0]:
		var wx: float = side * 11.2
		_add_box(arch, Vector3(wx, 2.4, -2.5), Vector3(1.3, 4.8, 19.0), mat_stone_dark)
		# Jagged ruined upper parapet
		for b in range(5):
			var bz: float = -10.0 + b * 3.8
			var bh: float = rng.randf_range(1.2, 3.2)
			_add_box(arch, Vector3(wx, 4.8 + bh * 0.5, bz), Vector3(1.15, bh, 2.7), mat_stone_floor)
		# Interior colonnade at x = +/- 8.6
		for row in range(4):
			var pz: float = -9.5 + row * 4.4
			var broken: bool = (float(side) > 0.0 and row == 2) or (float(side) < 0.0 and row == 1)
			var ph := 6.0 if broken else 7.2
			_build_pillar(arch, Vector3(float(side) * 8.6, 0.0, pz), ph, broken)

	# North Gothic Nave Wall (broken parapet & lancet arch apex framed cleanly against night sky in T3)
	_add_box(arch, Vector3(-7.4, 2.75, -11.0), Vector3(9.0, 5.5, 1.4), mat_stone_dark)
	_add_box(arch, Vector3(7.4, 2.75, -11.0), Vector3(9.0, 5.5, 1.4), mat_stone_dark)
	# Central jagged gothic arch piers & shattered tracery opening in North wall (apex visible around y=6.1)
	_add_box(arch, Vector3(-2.7, 2.9, -10.8), Vector3(1.1, 5.8, 1.6), mat_stone_floor)
	_add_box(arch, Vector3(2.7, 2.9, -10.8), Vector3(1.1, 5.8, 1.6), mat_stone_floor)
	_add_box(arch, Vector3(-1.55, 5.65, -10.8), Vector3(0.95, 2.4, 1.4), mat_stone_trim, Vector3(0, 0, -40))
	_add_box(arch, Vector3(1.55, 5.65, -10.8), Vector3(0.95, 2.4, 1.4), mat_stone_trim, Vector3(0, 0, 40))
	# Altar steps in front of North breach
	_add_box(arch, Vector3(0.0, 0.16, -8.8), Vector3(7.6, 0.32, 3.2), mat_stone_trim)
	_add_box(arch, Vector3(0.0, 0.36, -9.6), Vector3(5.8, 0.44, 1.9), mat_stone_floor)

	# Caravaggio Chiaroscuro Roof Canopy: broad broken vault overhangs leaving ONE focused diagonal aperture (~6x6 m)
	# Overhead light blockers use SHADOWS_ONLY for the unseen south-east eaves so shadows carve a dramatic shaft without blocking the camera!
	var canopy_shadow := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(11.0, 0.5, 16.0)
	canopy_shadow.mesh = cbox
	canopy_shadow.position = Vector3(-9.0, 10.2, 1.5)
	canopy_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	arch.add_child(canopy_shadow)

	var east_canopy := MeshInstance3D.new()
	var ebox := BoxMesh.new()
	ebox.size = Vector3(11.0, 0.5, 14.0)
	east_canopy.mesh = ebox
	east_canopy.position = Vector3(9.4, 10.2, -1.5)
	east_canopy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	arch.add_child(east_canopy)

	for z_rib in [-8.2, -4.6, -1.0]:
		_add_box(arch, Vector3(-6.2, 7.4, z_rib), Vector3(7.4, 0.72, 1.0), mat_stone_dark, Vector3(0, 0, 14))
		_add_box(arch, Vector3(6.4, 7.3, z_rib), Vector3(7.0, 0.72, 1.0), mat_stone_dark, Vector3(0, 0, -14))
	_add_box(arch, Vector3(-7.4, 8.0, -5.8), Vector3(7.0, 0.55, 8.6), mat_stone_dark, Vector3(0, 0, 12))
	_add_box(arch, Vector3(7.6, 7.9, -5.6), Vector3(6.6, 0.55, 8.2), mat_stone_dark, Vector3(0, 0, -12))
	_add_box(arch, Vector3(-2.6, 8.4, -7.8), Vector3(2.8, 0.55, 3.2), mat_stone_trim, Vector3(16, 12, 8))
	_add_box(arch, Vector3(3.1, 8.3, -6.4), Vector3(2.6, 0.55, 3.0), mat_stone_trim, Vector3(-14, -10, -10))

	# Low broken front threshold curb at south edge (below camera frustum clip, grounding foreground)
	_add_box(arch, Vector3(-7.4, 0.55, 11.2), Vector3(8.5, 1.1, 1.2), mat_stone_dark)
	_add_box(arch, Vector3(7.8, 0.55, 11.2), Vector3(7.5, 1.1, 1.2), mat_stone_dark)


func _build_water_channel() -> void:
	var ch := Node3D.new()
	ch.name = "WaterChannel"
	add_child(ch)

	# Sunken stone conduit on east-south quadrant (x = 3.7, z from 0.4 to 11.2)
	var cx := 3.7
	var z_mid := 5.8
	var ch_len := 10.8
	# Curbs left & right + far north headwall
	_add_box(ch, Vector3(cx - 1.35, 0.14, z_mid), Vector3(0.46, 0.34, ch_len + 0.5), mat_stone_trim)
	_add_box(ch, Vector3(cx + 1.35, 0.14, z_mid), Vector3(0.46, 0.34, ch_len + 0.5), mat_stone_trim)
	_add_box(ch, Vector3(cx, 0.14, 0.35), Vector3(3.16, 0.34, 0.48), mat_stone_trim)

	# Dark deep-teal reflective water plane
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.26, ch_len - 0.25)
	water.mesh = plane
	water.material_override = mat_water
	water.position = Vector3(cx, 0.04, z_mid + 0.1)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ch.add_child(water)


func _build_rubble_cluster() -> void:
	var rub := Node3D.new()
	rub.name = "RubbleCluster"
	add_child(rub)

	var blocks := [
		[Vector3(-5.6, 0.38, -3.2), Vector3(1.15, 0.76, 0.92), Vector3(4, 22, -6)],
		[Vector3(-4.3, 0.32, -2.5), Vector3(0.88, 0.64, 1.05), Vector3(-5, -35, 8)],
		[Vector3(-6.2, 0.48, -1.9), Vector3(1.25, 0.96, 1.10), Vector3(12, 48, 3)],
		[Vector3(-5.1, 0.85, -2.8), Vector3(0.74, 0.56, 0.72), Vector3(18, 12, -22)],
		[Vector3(-3.8, 0.24, -3.6), Vector3(0.70, 0.48, 0.65), Vector3(-8, 14, 5)],
		[Vector3(-6.7, 0.28, -3.9), Vector3(0.95, 0.56, 0.85), Vector3(6, -18, 11)],
		[Vector3(-4.9, 0.22, -1.2), Vector3(0.62, 0.44, 0.58), Vector3(3, 42, -9)],
	]
	for b in blocks:
		_add_box(rub, b[0], b[1], mat_stone_trim, b[2])
	# Fallen broken fluted column drum
	_add_cyl(rub, Vector3(-6.1, 0.45, -4.7), 0.45, 0.45, 1.45, 8, mat_stone_floor, Vector3(84, 28, 12))


func _build_braziers() -> void:
	var br := Node3D.new()
	br.name = "Braziers"
	add_child(br)

	var spots := [
		Vector3(-7.4, 0.0, -5.2),
		Vector3(7.4, 0.0, -5.2),
		Vector3(-7.4, 0.0, 3.6),
		Vector3(7.4, 0.0, 3.6),
		Vector3(-3.6, 0.0, -8.4),
		Vector3(3.6, 0.0, -8.4),
	]
	for s in spots:
		_add_box(br, s + Vector3(0, 0.22, 0), Vector3(0.78, 0.44, 0.78), mat_stone_dark)
		_add_cyl(br, s + Vector3(0, 0.64, 0), 0.26, 0.34, 0.42, 8, mat_stone_trim)
		_add_cyl(br, s + Vector3(0, 0.96, 0), 0.46, 0.22, 0.26, 8, mat_brazier_iron)
		# Warm ember core
		var ember := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.16
		sph.height = 0.26
		ember.mesh = sph
		ember.material_override = mat_ember
		ember.position = s + Vector3(0, 1.09, 0)
		ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		br.add_child(ember)

		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.56, 0.19)
		l.light_energy = 1.45
		l.omni_range = 4.2
		l.omni_attenuation = 1.75
		l.shadow_enabled = false
		l.position = s + Vector3(0, 1.32, 0)
		br.add_child(l)


func _build_mage() -> void:
	var mage := Node3D.new()
	mage.name = "MageSilhouette"
	mage.position = MAGE_POS
	mage.look_at_from_position(MAGE_POS, KNIGHT_POS, Vector3.UP)
	add_child(mage)

	# Heavy tapered cloak skirt + shoulder mantle + hood + head (total 1.80 m)
	_add_cyl(mage, Vector3(0, 0.58, 0), 0.23, 0.46, 1.16, 10, mat_mage_cloak)
	_add_box(mage, Vector3(0, 1.24, 0.02), Vector3(0.58, 0.34, 0.34), mat_mage_cloak)
	# Trim collar / stole
	_add_box(mage, Vector3(0, 1.38, -0.08), Vector3(0.42, 0.12, 0.26), mat_mage_trim)
	# Hood + head peak reaching y = 1.80 m
	_add_cyl(mage, Vector3(0, 1.61, 0), 0.08, 0.20, 0.38, 8, mat_mage_cloak, Vector3(10, 0, 0))
	# Flowing back cloak panel
	_add_box(mage, Vector3(0, 0.72, 0.26), Vector3(0.56, 1.18, 0.10), mat_mage_cloak, Vector3(14, 0, 0))
	# Extended casting arm + staff toward target (-Z in local space)
	_add_box(mage, Vector3(0.28, 1.24, -0.26), Vector3(0.14, 0.14, 0.58), mat_mage_cloak, Vector3(10, -14, 0))
	_add_cyl(mage, Vector3(0.36, 0.95, -0.58), 0.032, 0.028, 1.85, 8, mat_mage_trim, Vector3(-16, 0, -6))


func _build_stone_knight() -> void:
	var knight := Node3D.new()
	knight.name = "StoneKnightSilhouette"
	knight.position = KNIGHT_POS
	knight.look_at_from_position(KNIGHT_POS, MAGE_POS, Vector3.UP)
	add_child(knight)

	# Chunky stone-armored silhouette (~2.15 m tall)
	_add_box(knight, Vector3(-0.22, 0.45, 0), Vector3(0.26, 0.90, 0.28), mat_knight_stone)
	_add_box(knight, Vector3(0.22, 0.45, 0), Vector3(0.26, 0.90, 0.28), mat_knight_stone)
	_add_box(knight, Vector3(0, 1.24, 0), Vector3(0.76, 0.84, 0.48), mat_knight_stone)
	# Heavy layered stone pauldrons
	_add_box(knight, Vector3(-0.54, 1.56, 0), Vector3(0.42, 0.38, 0.46), mat_knight_trim, Vector3(0, 0, 14))
	_add_box(knight, Vector3(0.54, 1.56, 0), Vector3(0.42, 0.38, 0.46), mat_knight_trim, Vector3(0, 0, -14))
	# Greathelm
	_add_box(knight, Vector3(0, 1.90, 0), Vector3(0.36, 0.46, 0.38), mat_knight_trim)
	# Tower shield + heavy stone greatsword
	_add_box(knight, Vector3(-0.58, 1.05, -0.34), Vector3(0.14, 1.48, 0.72), mat_knight_stone, Vector3(0, 18, 0))
	_add_box(knight, Vector3(0.62, 1.10, -0.32), Vector3(0.10, 1.72, 0.24), mat_knight_trim, Vector3(-28, 0, -8))


func _add_ring_mesh(parent: Node3D, radius: float, thickness: float, y_pos: float, color: Color, energy: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 64
	var r0 := radius - thickness * 0.5
	var r1 := radius + thickness * 0.5
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := Vector3(cos(a0) * r0, y_pos, sin(a0) * r0)
		var p01 := Vector3(cos(a0) * r1, y_pos, sin(a0) * r1)
		var p10 := Vector3(cos(a1) * r0, y_pos, sin(a1) * r0)
		var p11 := Vector3(cos(a1) * r1, y_pos, sin(a1) * r1)
		st.set_normal(Vector3.UP)
		st.add_vertex(p00)
		st.add_vertex(p01)
		st.add_vertex(p11)
		st.add_vertex(p00)
		st.add_vertex(p11)
		st.add_vertex(p10)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_f03_layer() -> void:
	f03_group.name = "F03ReleaseLayer"
	add_child(f03_group)

	# Concentric silver-cyan ground ritual sigil (haze/gold-hint optional, silver-cyan per Water/Ether grammar)
	var sigil := Node3D.new()
	sigil.position = Vector3(MAGE_POS.x, 0.0, MAGE_POS.z)
	f03_group.add_child(sigil)
	_add_ring_mesh(sigil, 1.85, 0.08, 0.055, Color(0.55, 0.92, 1.0), 2.8)
	_add_ring_mesh(sigil, 1.48, 0.04, 0.055, Color(0.75, 0.96, 1.0), 2.0)
	_add_ring_mesh(sigil, 0.92, 0.05, 0.055, Color(0.45, 0.85, 0.98), 1.8)

	# Sweeping curved crescent arc blade mesh (~5.6 m wide) from mage toward knight & pillar
	var st_core := SurfaceTool.new()
	st_core.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trail := SurfaceTool.new()
	st_trail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 40
	var dir_to_knight := (KNIGHT_POS - MAGE_POS)
	dir_to_knight.y = 0.0
	dir_to_knight = dir_to_knight.normalized()
	var arc_origin := MAGE_POS + dir_to_knight * 3.1 + Vector3(0, 1.15, 0)
	var right_vec := Vector3(-dir_to_knight.z, 0.0, dir_to_knight.x)
	var radius_outer := 3.15

	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		for idx in range(2):
			pass
		var a0 := lerpf(-1.12, 1.12, u0)
		var a1 := lerpf(-1.12, 1.12, u1)
		var tap0 := sin(PI * u0)
		var tap1 := sin(PI * u1)

		var o0 := arc_origin + dir_to_knight * (cos(a0) * radius_outer - 1.35) + right_vec * (sin(a0) * radius_outer) + Vector3(0, 0.14 * (u0 - 0.5), 0)
		var o1 := arc_origin + dir_to_knight * (cos(a1) * radius_outer - 1.35) + right_vec * (sin(a1) * radius_outer) + Vector3(0, 0.14 * (u1 - 0.5), 0)

		var m0 := o0 - dir_to_knight * (0.24 * tap0 + 0.02)
		var m1 := o1 - dir_to_knight * (0.24 * tap1 + 0.02)
		var t0 := o0 - dir_to_knight * (1.75 * tap0 + 0.04)
		var t1 := o1 - dir_to_knight * (1.75 * tap1 + 0.04)

		st_core.add_vertex(o0); st_core.add_vertex(m0); st_core.add_vertex(m1)
		st_core.add_vertex(o0); st_core.add_vertex(m1); st_core.add_vertex(o1)

		st_trail.add_vertex(m0); st_trail.add_vertex(t0); st_trail.add_vertex(t1)
		st_trail.add_vertex(m0); st_trail.add_vertex(t1); st_trail.add_vertex(m1)

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.88, 0.99, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.75, 0.97, 1.0)
	core_mat.emission_energy_multiplier = 6.2
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var trail_mat := StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.albedo_color = Color(0.42, 0.90, 1.0, 0.52)
	trail_mat.emission_enabled = true
	trail_mat.emission = Color(0.32, 0.84, 0.98)
	trail_mat.emission_energy_multiplier = 2.6
	trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mi_core := MeshInstance3D.new()
	mi_core.mesh = st_core.commit()
	mi_core.material_override = core_mat
	mi_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f03_group.add_child(mi_core)

	var mi_trail := MeshInstance3D.new()
	mi_trail.mesh = st_trail.commit()
	mi_trail.material_override = trail_mat
	mi_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f03_group.add_child(mi_trail)

	# Temporary primary light takeover! Illuminates floor, water rim, knight, and pillars
	var spell_light := OmniLight3D.new()
	spell_light.light_color = Color(0.55, 0.92, 1.0)
	spell_light.light_energy = 14.5
	spell_light.omni_range = 15.5
	spell_light.omni_attenuation = 1.30
	spell_light.shadow_enabled = false
	spell_light.position = MAGE_POS.lerp(KNIGHT_POS, 0.48) + Vector3(0.0, 1.65, 0.0)
	f03_group.add_child(spell_light)


func _add_ribbon_trail(parent: Node3D, p0: Vector3, p1: Vector3, p2: Vector3, width: float, col: Color, energy: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 20
	var prev_a := Vector3.ZERO
	var prev_b := Vector3.ZERO
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var q0 := p0.lerp(p1, u)
		var q1 := p1.lerp(p2, u)
		var pt := q0.lerp(q1, u)
		var tang := (q1 - q0).normalized()
		var side := tang.cross(Vector3(0.0, 0.7, 0.7).normalized())
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		side = side.normalized() * (width * sin(PI * clampf(u, 0.05, 0.95)))
		var a := pt - side
		var b := pt + side
		if i > 0:
			st.add_vertex(prev_a); st.add_vertex(prev_b); st.add_vertex(b)
			st.add_vertex(prev_a); st.add_vertex(b); st.add_vertex(a)
		prev_a = a
		prev_b = b
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(col.r, col.g, col.b)
		mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_t3_omen_layer() -> void:
	t3_group.name = "T3OmenLayer"
	add_child(t3_group)

	# 1. Void / Gravity Floor Sigil (deep void-violet-black ink disc + razor cold-silver & indigo rings, NO yellow-gold)
	var center := Vector3(MAGE_POS.x, 0.0, MAGE_POS.z)
	var omen_ring := Node3D.new()
	omen_ring.position = center
	t3_group.add_child(omen_ring)

	var ink_disc := MeshInstance3D.new()
	var dmesh := CylinderMesh.new()
	dmesh.top_radius = 3.05
	dmesh.bottom_radius = 3.05
	dmesh.height = 0.02
	dmesh.radial_segments = 48
	ink_disc.mesh = dmesh
	ink_disc.position = Vector3(0.0, 0.035, 0.0)
	var ink_mat := StandardMaterial3D.new()
	ink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink_mat.albedo_color = Color(0.071, 0.043, 0.125, 0.68)
	ink_disc.material_override = ink_mat
	ink_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	omen_ring.add_child(ink_disc)

	_add_ring_mesh(omen_ring, 2.95, 0.075, 0.055, Color(0.824, 0.886, 1.0), 3.2)
	_add_ring_mesh(omen_ring, 2.30, 0.065, 0.055, Color(0.427, 0.361, 0.910), 2.2)
	_add_ring_mesh(omen_ring, 1.62, 0.050, 0.055, Color(0.824, 0.886, 1.0), 3.0)

	# 2. Explicit Ground -> Sky Causal Bridge (converging dark-indigo/silver streams + 16 lifted stone pebbles)
	var sky_breach_target := Vector3(0.0, 3.85, -12.4)
	var stream_origins := [
		Vector3(MAGE_POS.x - 2.6, 0.15, MAGE_POS.z + 0.5),
		Vector3(MAGE_POS.x + 2.4, 0.15, MAGE_POS.z + 0.9),
		Vector3(-5.2, 0.55, -2.6),
		Vector3(MAGE_POS.x - 0.8, 0.25, MAGE_POS.z - 2.3),
		Vector3(2.2, 0.20, -1.8),
		Vector3(-1.1, 0.20, -4.6),
	]
	for idx in range(stream_origins.size()):
		var p0: Vector3 = stream_origins[idx]
		var spiral_sign := -1.0 if idx % 2 == 0 else 1.0
		var p1 := p0.lerp(sky_breach_target, 0.45) + Vector3(spiral_sign * 1.15, 0.95, 0.6)
		var is_silver := idx % 2 == 1
		var scol := Color(0.76, 0.84, 0.98, 0.38) if is_silver else Color(0.16, 0.14, 0.38, 0.55)
		var seng := 1.6 if is_silver else 0.7
		_add_ribbon_trail(t3_group, p0, p1, sky_breach_target, 0.14 if is_silver else 0.24, scol, seng)

	# 16 swirling angular stone pebbles lifted toward the eclipse breach
	var prng := RandomNumberGenerator.new()
	prng.seed = 9093
	for k in range(16):
		var u := float(k) / 15.0
		var angle := u * TAU * 1.6 + 0.4
		var rad := lerpf(3.1, 0.75, u)
		var base_xy := center.lerp(Vector3(0.0, 0.0, -9.8), pow(u, 1.15))
		var pebble_pos := Vector3(
			base_xy.x + cos(angle) * rad * 0.75,
			lerpf(0.45, 3.9, pow(u, 0.92)),
			base_xy.z + sin(angle) * rad * 0.65
		)
		var sz := prng.randf_range(0.16, 0.38) * lerpf(1.15, 0.65, u)
		var rot := Vector3(prng.randf_range(-40, 40), prng.randf_range(0, 180), prng.randf_range(-40, 40))
		_add_box(t3_group, pebble_pos, Vector3(sz * 1.2, sz * 0.85, sz), mat_stone_trim, rot)

	# Brazier flames subtly pulled toward sky breach
	var pulled_braziers := [
		Vector3(-7.4, 1.15, -5.2),
		Vector3(-3.6, 1.15, -8.4),
		Vector3(3.6, 1.15, -8.4),
		Vector3(-7.4, 1.15, 3.6),
	]
	for bp in pulled_braziers:
		var streak := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = 0.14
		cm.height = 0.75
		streak.mesh = cm
		streak.material_override = mat_ember
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t3_group.add_child(streak)
		var dir_pull := (sky_breach_target - (bp as Vector3)).normalized()
		streak.global_position = (bp as Vector3) + dir_pull * 0.35
		streak.look_at_from_position(streak.global_position, sky_breach_target, Vector3.UP)
		streak.rotate_object_local(Vector3.RIGHT, -PI * 0.5)

	# 3. Concentric Sky Eclipse framed inside broken north gothic arch + glowing silver corona
	var eclipse_sky := Node3D.new()
	eclipse_sky.position = Vector3(0.0, 3.95, -13.2)
	eclipse_sky.look_at_from_position(eclipse_sky.position, Vector3(-0.3, 2.35, -2.8), Vector3.UP)
	t3_group.add_child(eclipse_sky)

	var orb := MeshInstance3D.new()
	var smesh := SphereMesh.new()
	smesh.radius = 0.85
	smesh.height = 1.70
	orb.mesh = smesh
	var orb_mat := StandardMaterial3D.new()
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb_mat.albedo_color = Color(0.031, 0.047, 0.078)
	orb.material_override = orb_mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eclipse_sky.add_child(orb)

	var corona := Node3D.new()
	corona.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	eclipse_sky.add_child(corona)
	_add_ring_mesh(corona, 1.12, 0.09, 0.0, Color(0.812, 0.886, 1.0), 3.0)

	# 4. Circular dark eclipse umbra shadow sweeping across central courtyard floor
	var eclipse_disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.6
	cyl.bottom_radius = 5.6
	cyl.height = 0.25
	eclipse_disc.mesh = cyl
	eclipse_disc.position = Vector3(2.2, 13.0, -1.8)
	eclipse_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	t3_group.add_child(eclipse_disc)

	# Cold void-silver rim spell fill over the ritual floor
	var omen_light := OmniLight3D.new()
	omen_light.light_color = Color(0.62, 0.68, 1.0)
	omen_light.light_energy = 4.2
	omen_light.omni_range = 10.5
	omen_light.omni_attenuation = 1.45
	omen_light.shadow_enabled = false
	omen_light.position = MAGE_POS + Vector3(0.0, 1.8, 0.0)
	t3_group.add_child(omen_light)


func _setup_camera() -> void:
	camera.name = "CourtyardCamera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 30.0
	camera.near = 0.2
	camera.far = 90.0
	add_child(camera)
	camera.current = true
	base_cam_transform = _compute_cam_transform(Vector3(-0.2, 0.65, -0.35), -52.5, 11.0, 18.0)


func _compute_cam_transform(target: Vector3, pitch_deg: float, yaw_deg: float, distance: float) -> Transform3D:
	var basis := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0), EULER_ORDER_YXZ)
	var offset := basis.z * distance
	var pos := target + offset
	var t := Transform3D(basis, pos)
	return t.looking_at(target, Vector3.UP)


func apply_shot(shot: String) -> void:
	current_shot = shot
	f03_group.visible = (shot == "02_f03_release")
	t3_group.visible = (shot == "03_t3_omen")

	if shot == "03_t3_omen":
		# Tilted up to ~31.5 deg (~35 deg band) revealing BOTH the full Void/Gravity floor circle below and complete eclipse in gothic breach above
		camera.global_transform = _compute_cam_transform(Vector3(-0.3, 2.35, -2.8), -31.5, 8.0, 20.8)
		moonlight.light_energy = 0.55
		environment.ambient_light_color = Color(0.06, 0.09, 0.16)
		environment.ambient_light_energy = 0.28
	else:
		camera.global_transform = base_cam_transform
		moonlight.light_energy = 2.55
		environment.ambient_light_color = Color(0.135, 0.160, 0.185)
		environment.ambient_light_energy = 0.36


func measure_mage_px_height() -> float:
	var foot_2d := camera.unproject_position(MAGE_POS)
	var head_2d := camera.unproject_position(MAGE_POS + Vector3(0.0, MAGE_HEIGHT_M, 0.0))
	return foot_2d.distance_to(head_2d)
