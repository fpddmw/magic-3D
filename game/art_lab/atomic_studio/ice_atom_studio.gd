extends Node3D
## Pure Single-Atom Asset Inspection Workbench (IceAtomStudio.tscn)
## Inspects each standalone A/B/C/D atomic asset cleanly on its own pedestal or deck,
## under standardized moonlight + soft sky fill, with zero prescribed spell combos.

const CanalAtom = preload("res://art_kit/A_carriers/ice/canal_phase_field_atom.gd")
const TerrainAtom = preload("res://art_kit/A_carriers/ice/terrain_phase_overlay_atom.gd")
const StreamAtom = preload("res://art_kit/A_carriers/water_volumetric_stream_v2.gd")
const IceSolidKitMat = preload("res://art_kit/B_media/ice/ice_solid_kit.tres")
const IceSolidCleavedMat = preload("res://art_kit/B_media/ice/ice_solid_cleaved.tres")

enum StudioMode {
	ICE_SOLID_KIT = 0,
	TERRAIN_PHASE_FIELD = 1,
	CANAL_PHASE_FIELD = 2,
	WATER_VOLUMETRIC_STREAM = 3,
	STONE_MASONRY_ASSETS = 4,
	CARRIER_AND_FRACTURE_ATOMS = 5,
	D_EVENT_ATOMS = 6,
}

enum ViewMode {
	LIT_COLOR = 0,
	PURE_CLAY = 1,
}

var world_env: WorldEnvironment
var env: Environment
var moonlight: DirectionalLight3D
var fill_light: DirectionalLight3D
var warm_bounce_light: DirectionalLight3D
var reflection_probe: ReflectionProbe
var camera: Camera3D
var arch_root: Node3D
var showcase_root: Node3D
var clay_shared_mat: StandardMaterial3D

var arch_meshes: Array[MeshInstance3D] = []
var arch_orig_mats: Array[Material] = []
var _canal_bench_nodes: Array[Node3D] = []
var _flat_fill_slab: MeshInstance3D

var current_mode: int = StudioMode.ICE_SOLID_KIT
var current_sub_state: int = 0
var current_view: int = ViewMode.LIT_COLOR
var close_camera_enabled: bool = false
var _custom_cam_locked: bool = false
var _hud_layer: CanvasLayer
var _hud_label: Label
var _hud_visible: bool = true

var _active_canal: CanalAtom
var _active_wind: Vector3 = Vector3.ZERO
var _active_streams: Array[Dictionary] = []
var _stream_angle := 0 # Gallery, side, oblique


func _ready() -> void:
	_setup_environment_and_camera()
	_build_courtyard_backdrop()
	showcase_root = Node3D.new()
	showcase_root.name = "AtomShowcaseRoot"
	add_child(showcase_root)
	_build_hud()
	set_studio_mode(current_mode, 0)


func _setup_environment_and_camera() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0b141c")
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#091320")
	sky_mat.sky_horizon_color = Color("#2e4d66")
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color("#0c141b")
	sky_mat.ground_horizon_color = Color("#3d2517")
	sky_mat.ground_curve = 0.14
	var sky_res := Sky.new()
	sky_res.sky_material = sky_mat
	env.sky = sky_res
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#4a5c66")
	env.ambient_light_energy = 0.62
	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.65
	env.ssao_power = 1.5
	env.ssao_detail = 0.65
	env.ssao_horizon = 0.06
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color("#0f1e27")
	env.fog_light_energy = 0.40
	env.fog_density = 0.0028
	env.fog_height = -0.35
	env.fog_height_density = 0.055
	env.volumetric_fog_enabled = false

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	reflection_probe = ReflectionProbe.new()
	reflection_probe.name = "StudioReflectionProbe"
	reflection_probe.box_projection = true
	reflection_probe.size = Vector3(24.0, 10.0, 20.0)
	reflection_probe.position = Vector3(-2.0, 2.5, 0.0)
	reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(reflection_probe)

	moonlight = DirectionalLight3D.new()
	moonlight.name = "ColdMoonlight"
	moonlight.rotation_degrees = Vector3(-48.0, -34.0, 0.0)
	moonlight.light_color = Color("#b8d4ec")
	moonlight.light_energy = 1.55
	moonlight.light_indirect_energy = 0.9
	moonlight.light_specular = 0.55
	moonlight.shadow_enabled = true
	moonlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moonlight.directional_shadow_max_distance = 32.0
	moonlight.shadow_bias = 0.03
	moonlight.shadow_blur = 2.0
	add_child(moonlight)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "SkyFillLight"
	fill_light.rotation_degrees = Vector3(-35.0, 145.0, 0.0)
	fill_light.light_color = Color("#6f8da4")
	fill_light.light_energy = 0.36
	fill_light.light_specular = 0.15
	fill_light.shadow_enabled = false
	add_child(fill_light)

	warm_bounce_light = DirectionalLight3D.new()
	warm_bounce_light.name = "WarmTorchBounce"
	warm_bounce_light.rotation_degrees = Vector3(-24.0, 132.0, 0.0)
	warm_bounce_light.light_color = Color("#b89e86")
	warm_bounce_light.light_energy = 0.14
	warm_bounce_light.light_specular = 0.42
	warm_bounce_light.shadow_enabled = false
	add_child(warm_bounce_light)

	camera = Camera3D.new()
	camera.name = "StudioCamera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 30.0
	camera.near = 0.25
	camera.far = 85.0
	add_child(camera)
	camera.make_current()

	clay_shared_mat = StandardMaterial3D.new()
	clay_shared_mat.albedo_color = Color(0.50, 0.53, 0.56)
	clay_shared_mat.roughness = 0.72
	clay_shared_mat.metallic = 0.0


func _build_courtyard_backdrop() -> void:
	arch_root = Node3D.new()
	arch_root.name = "StudioStoneBench"
	add_child(arch_root)

	var orm_tex: Texture2D = load("res://art_kit/architecture/textures/flagstone_orm.png")
	var deck_flagstone := StandardMaterial3D.new()
	deck_flagstone.albedo_texture = load("res://art_kit/architecture/textures/flagstone_albedo.png")
	deck_flagstone.albedo_color = Color(0.30, 0.35, 0.39)
	deck_flagstone.normal_enabled = true
	deck_flagstone.normal_texture = load("res://art_kit/architecture/textures/flagstone_normal.png")
	deck_flagstone.normal_scale = 1.18
	deck_flagstone.ao_enabled = true
	deck_flagstone.ao_texture = orm_tex
	deck_flagstone.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	deck_flagstone.ao_light_affect = 0.72
	deck_flagstone.roughness_texture = orm_tex
	deck_flagstone.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	deck_flagstone.roughness = 0.92
	deck_flagstone.uv1_triplanar = true
	deck_flagstone.uv1_world_triplanar = true
	deck_flagstone.uv1_scale = Vector3(0.26, 0.26, 0.26)

	var mat_trim: Material = load("res://art_kit/architecture/trim.tres")
	var add_stone := func(n_label: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
		var bm := BoxMesh.new()
		bm.size = sz
		var mi := MeshInstance3D.new()
		mi.name = n_label
		mi.mesh = bm
		mi.material_override = mat
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.position = pos
		arch_root.add_child(mi)
		arch_meshes.append(mi)
		arch_orig_mats.append(mat)
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bsh := BoxShape3D.new()
		bsh.size = sz
		cs.shape = bsh
		sb.add_child(cs)
		mi.add_child(sb)

	add_stone.call("WestTerraceDeck", Vector3(11.0, 0.80, 14.0), Vector3(-5.30, -0.40, 0.0), deck_flagstone)
	add_stone.call("EastTerraceDeck", Vector3(6.50, 0.80, 14.0), Vector3(6.25, -0.40, 0.0), deck_flagstone)
	add_stone.call("NorthEndDeck", Vector3(2.80, 0.80, 1.50), Vector3(1.60, -0.40, -6.25), deck_flagstone)
	add_stone.call("SouthEndDeck", Vector3(2.80, 0.80, 1.50), Vector3(1.60, -0.40, 6.25), deck_flagstone)
	add_stone.call("CanalSunkenBed", Vector3(3.10, 0.28, 11.4), Vector3(1.60, -0.66, 0.0), deck_flagstone)
	add_stone.call("CanalWestCurb", Vector3(0.22, 0.58, 11.30), Vector3(0.11, -0.25, 0.0), mat_trim)
	add_stone.call("CanalEastCurb", Vector3(0.22, 0.58, 11.30), Vector3(3.09, -0.25, 0.0), mat_trim)
	for cname in ["CanalSunkenBed", "CanalWestCurb", "CanalEastCurb"]:
		var cn := arch_root.get_node_or_null(cname) as Node3D
		if cn:
			_canal_bench_nodes.append(cn)
	add_stone.call("CenterFlatDeckFill", Vector3(2.84, 0.80, 11.30), Vector3(1.60, -0.40, 0.0), deck_flagstone)
	_flat_fill_slab = arch_root.get_node_or_null("CenterFlatDeckFill") as MeshInstance3D


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "StudioHUD"
	add_child(_hud_layer)
	_hud_label = Label.new()
	_hud_label.position = Vector2(18, 16)
	_hud_label.add_theme_font_size_override(&"font_size", 15)
	_hud_label.add_theme_color_override(&"font_color", Color("#dce8ee"))
	_hud_layer.add_child(_hud_label)
	_hud_layer.visible = _hud_visible


func _clear_showcase() -> void:
	_active_canal = null
	_active_streams.clear()
	_active_wind = Vector3.ZERO
	for ch in showcase_root.get_children():
		ch.queue_free()


func set_studio_mode(mode: int, sub_state: int = 0) -> void:
	current_mode = clampi(mode, 0, StudioMode.D_EVENT_ATOMS)
	current_sub_state = sub_state
	var is_canal := (current_mode == StudioMode.CANAL_PHASE_FIELD)
	for cn in _canal_bench_nodes:
		cn.visible = is_canal
	if is_instance_valid(_flat_fill_slab):
		_flat_fill_slab.visible = not is_canal
	_clear_showcase()
	match current_mode:
		StudioMode.ICE_SOLID_KIT:
			_populate_ice_solid_kit()
		StudioMode.TERRAIN_PHASE_FIELD:
			_populate_terrain_phase()
		StudioMode.CANAL_PHASE_FIELD:
			_populate_canal_phase(sub_state)
		StudioMode.WATER_VOLUMETRIC_STREAM:
			_populate_water_stream()
		StudioMode.STONE_MASONRY_ASSETS:
			_populate_stone_masonry()
		StudioMode.CARRIER_AND_FRACTURE_ATOMS:
			_populate_carriers_and_fracture()
		StudioMode.D_EVENT_ATOMS:
			_populate_d_events()
	_refresh_view_materials()
	if not _custom_cam_locked:
		apply_camera_framing()
	_update_hud_text()


func set_sub_state(sub_state: int) -> void:
	set_studio_mode(current_mode, sub_state)


func _bind_ice_material(node: Node, base_mat: ShaderMaterial, porosity := 0.08, melt := 0.0, rime := 0.0) -> void:
	var mat := base_mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter("porosity_air", porosity)
	mat.set_shader_parameter("melt_progress", melt)
	mat.set_shader_parameter("rime_coat_weight", rime)
	mat.set_shader_parameter("front_progress", 1.0)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
		mi.set_meta("_orig_mat", mat)
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
		node.set_meta("_orig_mat", mat)


func _spawn_glb(path: String, at: Vector3, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> Node3D:
	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = at
	inst.rotation_degrees = rot_deg
	inst.scale = scl
	showcase_root.add_child(inst)
	return inst


func _populate_ice_solid_kit() -> void:
	# Back row: standalone macro carriers + all 5 kit solids
	var a01a := _spawn_glb("res://art_kit/A_carriers/ice/A01a_cast_ice_lance_v2.glb", Vector3(-6.4, 0.95, -2.0), Vector3(-8.0, 68.0, 0.0))
	if a01a:
		_bind_ice_material(a01a, IceSolidKitMat, 0.05, 0.0, 0.0)
	var a01b := _spawn_glb("res://art_kit/A_carriers/ice/A01b_ground_ice_crest_v2.glb", Vector3(-4.2, 0.0, -2.0), Vector3(0.0, 12.0, 0.0))
	if a01b:
		_bind_ice_material(a01b, IceSolidKitMat, 0.12, 0.0, 0.15)
	var kit_paths := [
		"res://art_kit/A_carriers/ice/kit/kit_spire_primary.glb",
		"res://art_kit/A_carriers/ice/kit/kit_crest_blade.glb",
		"res://art_kit/A_carriers/ice/kit/kit_buttress_chunk.glb",
		"res://art_kit/A_carriers/ice/kit/kit_arc_segment.glb",
		"res://art_kit/A_carriers/ice/kit/kit_bolus_core.glb",
	]
	for i in kit_paths.size():
		var k := _spawn_glb(kit_paths[i], Vector3(-2.1 + float(i) * 1.45, 0.0, -2.0), Vector3(0.0, 18.0, 0.0))
		if k:
			_bind_ice_material(k, IceSolidKitMat, 0.08, 0.0, 0.05)

	# Front row: 4-state parameter sweep of kit_spire_primary (clear -> rime+hoarfrost -> melting -> snowy alpine)
	var sweep := [
		[0.04, 0.00, 0.00],
		[0.36, 0.00, 0.65],
		[0.18, 0.72, 0.00],
		[0.78, 0.12, 0.85],
	]
	for i in sweep.size():
		var sp := _spawn_glb("res://art_kit/A_carriers/ice/kit/kit_spire_primary.glb", Vector3(-6.2 + float(i) * 2.25, 0.0, 2.0), Vector3(0.0, 14.0, 0.0), Vector3.ONE * 1.25)
		if sp:
			_bind_ice_material(sp, IceSolidKitMat, sweep[i][0], sweep[i][1], sweep[i][2])


func _populate_terrain_phase() -> void:
	var overlay := TerrainAtom.new()
	overlay.name = "TerrainPhaseOverlayAtom"
	showcase_root.add_child(overlay)
	var deck_bounds: Array[Vector4] = [Vector4(-10.8, -7.0, 0.2, 7.0)]
	overlay.configure_bounds(deck_bounds, 0.0)
	# 4 spatially distinct circular patches on the West terrace deck:
	# (1) Dry frost/rime, (2) Damp wet stone puddle, (3) Glaze ice + stress, (4) Snow deposit + slush rim
	overlay.apply_dry_frost(Vector2(-6.6, -2.2), 1.45, 0.95)
	overlay.paint_wet_water(Vector2(-2.5, -2.2), Vector2(-2.5, -2.2), 1.45, 0.95)
	overlay.paint_wet_water(Vector2(-6.6, 2.0), Vector2(-6.6, 2.0), 1.45, 0.85)
	overlay.apply_glaze(Vector2(-6.6, 2.0), 1.45, true, 0.95)
	var cells: Array[Vector3] = []
	var hs: Array[float] = []
	cells.append(Vector3(-2.5, 0.0, 2.0))
	hs.append(0.055)
	for ring_i in 8:
		var ang := float(ring_i) * TAU / 8.0
		cells.append(Vector3(-2.5 + cos(ang) * 0.55, 0.0, 2.0 + sin(ang) * 0.50))
		hs.append(0.032)
	overlay.sync_snow_deposit(cells, hs, 0, Vector2(-2.5, 2.0), 1.45, "studio_snow")
	overlay.sync_snow_deposit([], [], 1200, Vector2(-1.45, 2.0), 0.75, "studio_slush")


func _populate_canal_phase(sub_state: int) -> void:
	var s := posmod(sub_state, 4)
	var canal := CanalAtom.new()
	canal.name = "CanalPhaseFieldAtom"
	showcase_root.add_child(canal)
	canal.configure_pool("studio_canal", Vector2(0.20, -5.50), Vector2(2.80, 11.0), 0.0)
	match s:
		0:
			canal.set_uniform_preview(0.0, 0.45)
			canal.set_flow_velocity(Vector2.ZERO)
			canal.advance(0.0, Vector3.ZERO)
		1:
			canal.set_uniform_preview(0.30, 0.16, Vector2(-999.0, -999.0), 0.0, 0.14)
		2:
			canal.set_uniform_preview(0.26, 0.20, Vector2(1.60, 0.0), 1.15, 0.10)
			canal.set_melt_hole(Vector2(1.60, 0.0), 1.15, 0.85)
		3:
			canal.set_uniform_preview(0.0, 0.45)
			canal.set_flow_velocity(Vector2(0.0, 0.85))
			canal.add_ripple(Vector2(1.60, -0.45), 0.90, 0.06)
			_active_wind = Vector3(5.2, 0.0, 2.4)
			for _i in 18:
				canal.advance(0.05, _active_wind)
	_active_canal = canal


func _populate_water_stream() -> void:
	var sub := posmod(current_sub_state, 3)
	if _stream_angle:
		# A fixed inspection pose only. Actual inputs live in the adjacent study.
		var sample := StreamAtom.new()
		showcase_root.add_child(sample)
		sample.set_stream_preview(Vector3(-6.82, 0.28, 0), Vector3(-3.35, 1.4, 0),
				Vector3(0.82, 0.28, 0), 0.3, [0.0, 0.8, 1.0][sub], 0.0,
				[0.0, 0.15, 1.0][sub], 0.08, 0.3, 0.24)
		return
	var liq_speed := 3.8 if sub == 0 else (6.4 if sub == 1 else 0.9)
	var liq_turb := 0.68 if sub == 0 else (0.90 if sub == 1 else 0.22)
	var slush_speed := 1.05 if sub == 0 else (1.50 if sub == 1 else 0.25)
	var specs := [
		[-2.4, 0.12, 0.00, 0.00, 0.00, liq_turb, 0.45, 0.05, liq_speed], # liquid kinetic braided stream
		[0.0,  0.13, 0.50, 0.70, 0.25, 0.30,     0.35, 0.28, slush_speed], # half-frozen slush/shell
		[2.4,  0.14, 1.00, 0.00, 1.00, 0.00,     0.00, 0.14, 0.00], # solid faceted ice-bridge crest (frozen rigid)
	]
	for sp in specs:
		var stream := StreamAtom.new()
		showcase_root.add_child(stream)
		var z_off := float(sp[0])
		stream.set_stream_preview(
			Vector3(-5.8, 0.22, z_off),
			Vector3(-3.3, 1.95, z_off),
			Vector3(-0.8, 0.22, z_off),
			float(sp[1]), float(sp[2]), float(sp[3]), float(sp[4]), float(sp[5]), float(sp[6]), float(sp[7])
		)
		_active_streams.append({"node": stream, "speed": float(sp[8])})


func _populate_stone_masonry() -> void:
	var props_paths := [
		"res://art_kit/A_carriers/props/plinth.tscn",
		"res://art_kit/A_carriers/props/cistern.tscn",
		"res://art_kit/A_carriers/props/cistern_wall.tscn",
		"res://art_kit/A_carriers/props/j09_bridge_panel.tscn",
		"res://art_kit/A_carriers/props/j09_bridge_pier.tscn",
	]
	for i in props_paths.size():
		_spawn_glb(props_paths[i], Vector3(-7.4 + float(i) * 2.55, 0.0, -2.2), Vector3(0.0, 14.0, 0.0))

	var h01_paths := [
		"res://art_kit/A_carriers/H01/models/cornice.glb",
		"res://art_kit/A_carriers/H01/models/fluted_drum.glb",
		"res://art_kit/A_carriers/H01/models/leaf_capital.glb",
		"res://art_kit/A_carriers/H01/models/sill_fragment.glb",
		"res://art_kit/A_carriers/H01/models/voussoir.glb",
	]
	for i in h01_paths.size():
		_spawn_glb(h01_paths[i], Vector3(-6.4 + float(i) * 2.15, 0.0, 2.1), Vector3(0.0, 14.0, 0.0))


func _populate_carriers_and_fracture() -> void:
	var f03 := _spawn_glb("res://art_kit/A_carriers/F03_arc_blade/F03_arc_blade.tscn", Vector3(-6.8, 1.0, -2.1), Vector3(0.0, -25.0, 0.0))
	if f03 and f03.has_method("configure"):
		f03.configure({"form": "narrow_edge", "palette": "P01"}, 1.35, 0.72)
		if f03.has_method("prepare"):
			f03.prepare(1.0)

	var f04 := _spawn_glb("res://art_kit/A_carriers/F04_wave/F04_wave.tscn", Vector3(-3.2, 0.02, -2.1), Vector3(0.0, 15.0, 0.0))
	if f04 and f04.has_method("realized"):
		f04.realized(1.10, 0.78)

	var f08 := _spawn_glb("res://art_kit/A_carriers/F08_open_veil/F08_open_veil.tscn", Vector3(1.2, 0.0, -2.3), Vector3(0.0, 18.0, 0.0), Vector3.ONE * 0.65)
	if f08 and f08.has_method("configure"):
		f08.configure("P04", "ArcVeil")

	var f16 := _spawn_glb("res://art_kit/A_carriers/F16_sigil/F16_sigil.tscn", Vector3(-6.6, 0.015, 2.0), Vector3(-90.0, 0.0, 0.0), Vector3.ONE * 1.35)
	if f16:
		f16.set("sampled", true)
		f16.set("written", 1.0)
		f16.set("front", 1.0)
		if f16.has_method("reserve"):
			f16.reserve(0.55)
		if f16.has_method("set_presentation"):
			f16.set_presentation(Color(0.90, 0.76, 0.46), 0.22, -1)
		if f16.has_method("sync_surface"):
			f16.sync_surface()

	var core := _spawn_glb("res://art_kit/A_carriers/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn", Vector3(-3.5, 0.95, 2.0))
	if core and core.has_method("set_compression_state"):
		core.set_compression_state({"compaction_progress": 0.75, "radius_m": 0.65, "temperature_K": 270.0})

	var c10 := _spawn_glb("res://art_kit/C_dynamics/meshes/C10_ice_cleavage_shards_v2.glb", Vector3(-0.6, 0.0, 2.0), Vector3(0.0, 20.0, 0.0), Vector3.ONE * 1.85)
	if c10:
		_bind_ice_material(c10, IceSolidCleavedMat, 0.10, 0.0, 0.0)

	_spawn_glb("res://art_kit/B_media/thermal/ThermalBrazier.tscn", Vector3(2.2, 0.0, 1.8))


func _populate_d_events() -> void:
	var mist_modes := [
		[0, -5.8, 1.45, 0.85, 0.18], # ColdMist
		[2, -3.2, 1.35, 0.82, 0.12], # SnowFlake
		[3, -0.6, 1.45, 0.90, 0.20], # VaporCloud
	]
	for mm in mist_modes:
		var spawn_y := 0.24 if int(mm[0]) == 0 else 0.45
		var m := _spawn_glb("res://art_kit/D_events/D03_lit_vapor_mist/D03_lit_vapor_mist.tscn", Vector3(float(mm[1]), spawn_y, -1.7))
		if m and m.has_method("set_mist_state"):
			m.set_mist_state(int(mm[0]), float(mm[2]), float(mm[3]), float(mm[4]), true)

	var d02_drops := _spawn_glb("res://art_kit/D_events/D02_water_spray/D02_water_spray.tscn", Vector3(-6.4, 0.45, 1.9))
	if d02_drops and d02_drops.has_method("set_spray_state"):
		d02_drops.set_spray_state(0, 1.35, Vector3(2.2, 1.9, 0.0), 26.0, true)

	var d02_veil := _spawn_glb("res://art_kit/D_events/D02_water_spray/D02_water_spray.tscn", Vector3(-3.8, 0.45, 1.9))
	if d02_veil and d02_veil.has_method("set_spray_state"):
		d02_veil.set_spray_state(1, 1.20, Vector3(0.4, 1.1, 0.0), 32.0, true)

	var d06 := _spawn_glb("res://art_kit/D_events/D06_ice_flakes/D06_ice_flakes.tscn", Vector3(-1.2, 0.45, 1.9), Vector3(0.0, 20.0, 0.0), Vector3.ONE * 1.25)
	if d06 and d06.has_method("set_flake_state"):
		d06.set_flake_state(0.08, 0.0, 1.0)

	var d08 := _spawn_glb("res://art_kit/D_events/D08_ice_cavity_rim/D08_ice_cavity_rim.tscn", Vector3(1.6, 0.05, 1.9), Vector3(0.0, 15.0, 0.0))
	if d08 and d08.has_method("set_rim_state"):
		d08.set_rim_state(0.85, 0.06, 0.0, 1.0)


func _physics_process(dt: float) -> void:
	if is_instance_valid(_active_canal) and current_mode == StudioMode.CANAL_PHASE_FIELD:
		if posmod(current_sub_state, 4) == 3:
			_active_canal.advance(dt, _active_wind)
	elif current_mode == StudioMode.WATER_VOLUMETRIC_STREAM:
		for item: Dictionary in _active_streams:
			var st_node := item.get("node") as StreamAtom
			var spd := float(item.get("speed", 0.0))
			if is_instance_valid(st_node) and spd > 0.001:
				st_node.advance_preview_phase(spd * dt)


func set_view_mode(vmode: int) -> void:
	current_view = clampi(vmode, 0, ViewMode.PURE_CLAY)
	if env:
		env.glow_enabled = (current_view == ViewMode.LIT_COLOR)
	_refresh_view_materials()
	_update_hud_text()


func _refresh_view_materials() -> void:
	var clay := current_view == ViewMode.PURE_CLAY
	for i in arch_meshes.size():
		var mi := arch_meshes[i]
		if is_instance_valid(mi):
			mi.material_override = clay_shared_mat if clay else arch_orig_mats[i]
	for child_mi: MeshInstance3D in showcase_root.find_children("*", "MeshInstance3D", true, false):
		if clay:
			if not child_mi.has_meta("_orig_mat") and child_mi.material_override != null:
				child_mi.set_meta("_orig_mat", child_mi.material_override)
			child_mi.material_override = clay_shared_mat
		elif child_mi.has_meta("_orig_mat"):
			child_mi.material_override = child_mi.get_meta("_orig_mat") as Material


func set_hud_visible(visible_flag: bool) -> void:
	_hud_visible = visible_flag
	if is_instance_valid(_hud_layer):
		_hud_layer.visible = visible_flag


func reset_canonical_camera() -> void:
	_custom_cam_locked = false
	close_camera_enabled = false
	apply_camera_framing()


func apply_camera_framing() -> void:
	_custom_cam_locked = false
	var focus := Vector3(-2.5, 0.35, 0.0)
	var dist := 15.2
	var pitch_deg := 38.0 if close_camera_enabled else 46.0
	var yaw_deg := 12.0
	match current_mode:
		StudioMode.CANAL_PHASE_FIELD:
			focus = Vector3(1.6, 0.0, 0.0)
			dist = 12.5 if not close_camera_enabled else 7.2
		StudioMode.TERRAIN_PHASE_FIELD:
			focus = Vector3(-4.5, 0.0, 0.0)
			dist = 12.0
			pitch_deg = 54.0
		StudioMode.WATER_VOLUMETRIC_STREAM:
			if _stream_angle:
				set_custom_camera(Vector3(-3, 1.2, 0), 8.0 if _stream_angle == 1 else 52.0, 0.0,
						7.2 if close_camera_enabled else 10.5)
				return
			focus = Vector3(-3.3, 0.95, 0.0)
			dist = 9.4
			pitch_deg = 28.0
			yaw_deg = 26.0
		StudioMode.STONE_MASONRY_ASSETS:
			focus = Vector3(-2.3, 0.35, 0.0)
			dist = 15.5
		StudioMode.CARRIER_AND_FRACTURE_ATOMS:
			focus = Vector3(-2.2, 0.45, 0.0)
			dist = 15.4
		StudioMode.D_EVENT_ATOMS:
			focus = Vector3(-2.5, 0.55, 0.2)
			dist = 13.6
			pitch_deg = 32.0
	if close_camera_enabled:
		dist *= 0.65
	camera.fov = 30.0
	var rot := Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0))
	camera.global_transform = Transform3D(rot, focus + rot.z * dist)


func set_custom_camera(focus: Vector3, pitch_deg: float, yaw_deg: float, dist: float, fov_deg: float = 30.0) -> void:
	_custom_cam_locked = true
	camera.fov = fov_deg
	var rot := Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0))
	camera.global_transform = Transform3D(rot, focus + rot.z * dist)


func _update_hud_text() -> void:
	if not is_instance_valid(_hud_label):
		return
	var names := [
		"1 IceSolidKit+Sweep",
		"2 TerrainPhaseOverlay",
		"3 CanalPhaseField (sub %d)" % posmod(current_sub_state, 4),
		"4 A10  I View %s (sub %d)" % [["Gallery", "Side", "Oblique"][_stream_angle], posmod(current_sub_state, 3)],
		"5 StoneMasonry (Props+H01)",
		"6 Carriers & Fracture",
		"7 D-Event Atoms (D02/D03/D06/D08)",
	]
	_hud_label.text = "%s  |  View: %s  |  [1-7] Mode  [/] Sub-state  V Clay/Lit  C Close  F8 River  F9 Hydric  F10 Continuity" % [
		names[current_mode],
		"PURE_CLAY" if current_view == ViewMode.PURE_CLAY else "LIT_COLOR",
	]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code == KEY_F10:
		get_tree().change_scene_to_file("res://art_lab/atomic_studio/hydric/ContinuityStudio.tscn")
		return
	if code == KEY_F9:
		get_tree().change_scene_to_file("res://art_lab/atomic_studio/hydric/HydricStudio.tscn")
		return
	if code == KEY_F8:
		get_tree().change_scene_to_file("res://art_lab/atomic_studio/sluice/RiverStudy.tscn")
	elif code == KEY_I and current_mode == StudioMode.WATER_VOLUMETRIC_STREAM:
		_stream_angle = (_stream_angle + 1) % 3
		_custom_cam_locked = false
		set_studio_mode(current_mode, current_sub_state)
	elif code >= KEY_1 and code <= KEY_7:
		_stream_angle = 0
		_custom_cam_locked = false
		set_studio_mode(code - KEY_1, 0)
	elif code == KEY_BRACKETLEFT:
		set_sub_state(current_sub_state - 1)
	elif code == KEY_BRACKETRIGHT:
		set_sub_state(current_sub_state + 1)
	elif code == KEY_V:
		set_view_mode(ViewMode.PURE_CLAY if current_view == ViewMode.LIT_COLOR else ViewMode.LIT_COLOR)
	elif code == KEY_C:
		close_camera_enabled = not close_camera_enabled
		_custom_cam_locked = false
		apply_camera_framing()
