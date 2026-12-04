extends Node3D
## GS1 Ice v2 Atomic Studio (IceAtomStudio.tscn)
## Showcases continuous, source-agnostic, mass-conserving GS1 Ice v2 atoms at 1080p 60 FPS on Apple M6 Metal:
##   - Mode 0: A13 + B01 + C20 + C10 + D06 + D08 (2.8m x 11.0m 50cm Canal + 3cm Puddle + 2mm Wet Film + Dry Stone)
##   - Mode 1: A01.b + B01 + C01 + C24 + C10 + D08 (Ground-rooted erupting ice crest + shallow pool water-drain cap)
##   - Mode 2: A01.a + B01 + C01 + C34.c + C09 + C10 (Airborne controlled-custody crystal lance)

const MageScene = preload("res://runtime/courtyard_actors/CourtyardMage.tscn")
const KnightScene = preload("res://runtime/courtyard_actors/StoneKnight.tscn")
const RigAdapter = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const SolidCarriers = preload("res://art_kit/atoms_v2/ice/ice_solid_carriers_v2.gd")

enum StudioMode {
	CANAL_FIELD = 0,
	GROUND_CREST = 1,
	AIR_LANCE = 2,
}

enum ViewMode {
	LIT_COLOR = 0,
	GRAYSCALE = 1,
	GLOW_OFF = 2,
	PURE_CLAY = 3,
}

var current_mode: int = StudioMode.CANAL_FIELD
var current_source: int = IceMassFieldAuthority.SourceKind.ACTIVE_SPELL
var current_view: int = ViewMode.LIT_COLOR
var close_camera_enabled: bool = false
var is_sustaining: bool = false
var synthetic_scrub_mode: bool = false

var world_env: WorldEnvironment
var env: Environment
var moonlight: DirectionalLight3D
var camera: Camera3D
var spell_light_tokens: Dictionary = {} # phenomenon_id -> {pos: Vector3, energy: float}
var spell_key_light: OmniLight3D
var brazier_lights: Array[OmniLight3D] = []

var arch_root: Node3D
var arch_meshes: Array[MeshInstance3D] = []
var arch_orig_mats: Array[Material] = []
var clay_shared_mat: StandardMaterial3D

var mage: CharacterBody3D
var knight: CharacterBody3D
var knight_goal_marker: Node3D
var actor_meshes: Array[MeshInstance3D] = []
var actor_orig_mats: Dictionary = {}
var target_pillar_body: StaticBody3D

var mass_field: IceMassFieldAuthority
var fracture_pool: IceFracturePoolV2
var crest_carrier
var lance_carrier

# Dynamic choreography / physics test state
var aura_walk_phase: float = 0.0
var knight_walk_active: bool = false
var knight_walk_target := Vector3.ZERO
var knight_walk_speed: float = 2.15
var knight_fell_in_canal: bool = false
var knight_plunge_checked: bool = false
var status_note: String = "就绪：WASD移动涉水 | 左键按住瞄准施法/凝矛(松手瞬射) | 右键指哪砸哪(切冰脊/击水波)"
var active_cast_id_display: String = "cast_gs1_001"
var runtime_expensive_allocs_during_cast: int = 0
var _hud_refresh_accum: float = 0.0

# Interactive 3D Cursor, Player Control, Wind & Orbit Camera State
var interactive_lmb_held: bool = false
var auto_patrol_aura: bool = false
var cursor_world_pos: Vector3 = Vector3(1.55, -0.02, -0.35)
var cursor_world_normal: Vector3 = Vector3.UP
var cursor_hits_crest: bool = false
var cursor_over_hud: bool = false
var cursor_aim_ring: MeshInstance3D
var cursor_ring_mat: StandardMaterial3D

var current_wind_preset: int = 0
var wind_dir_sign: float = 1.0
var base_wind_axis: Vector2 = Vector2(0.96, 0.28).normalized()

var cam_orbit_yaw_offset: float = 0.0
var cam_orbit_dist_override: float = -1.0
var cam_pan_offset: Vector3 = Vector3.ZERO
var _mmb_dragging: bool = false
var _custom_cam_locked: bool = false

# UI Nodes
var hud_layer: CanvasLayer
var hud_panel: PanelContainer
var gray_layer: CanvasLayer
var gray_rect: ColorRect
var badge_label: Label
var telemetry_label: Label
var sustain_toggle_btn: Button
var aura_patrol_btn: Button
var mode_buttons: Array[Button] = []
var source_buttons: Array[Button] = []
var view_buttons: Array[Button] = []
var wind_buttons: Array[Button] = []
var context_box: HBoxContainer


func _ready() -> void:
	_setup_environment_and_camera()
	_build_courtyard_stage()
	_spawn_actors()
	_setup_ice_v2_atoms()
	_build_studio_hud()
	set_studio_mode(StudioMode.CANAL_FIELD)
	apply_camera_framing()


func _setup_environment_and_camera() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#091219")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#0d1a22")
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.58
	env.glow_bloom = 0.07
	env.glow_hdr_threshold = 1.10
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color("#0b1820")
	env.fog_light_energy = 0.45
	env.fog_density = 0.0042
	env.fog_height = -0.35
	env.fog_height_density = 0.095
	env.volumetric_fog_enabled = false

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Restrained cool nocturnal skylight + 1 dramatic Caravaggio moonlight shaft from upper-left!
	moonlight = DirectionalLight3D.new()
	moonlight.name = "ColdMoonlight"
	moonlight.rotation_degrees = Vector3(-48.0, -34.0, 0.0)
	moonlight.light_color = Color("#9dc0de")
	moonlight.light_energy = 0.68
	moonlight.shadow_enabled = true
	moonlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moonlight.directional_shadow_max_distance = 28.0
	moonlight.shadow_bias = 0.04
	add_child(moonlight)

	var moon_shaft := SpotLight3D.new()
	moon_shaft.name = "BrokenRoofMoonShaft"
	moon_shaft.position = Vector3(-6.2, 11.5, -5.8)
	moon_shaft.look_at_from_position(Vector3(-6.2, 11.5, -5.8), Vector3(-0.6, 0.0, -0.4), Vector3.UP)
	moon_shaft.light_color = Color("#cce4fa")
	moon_shaft.light_energy = 5.4
	moon_shaft.spot_range = 24.0
	moon_shaft.spot_angle = 21.5
	moon_shaft.spot_angle_attenuation = 2.2
	moon_shaft.shadow_enabled = false
	add_child(moon_shaft)

	# E11 StageLightToken pooled dynamic magic light (arbitrated by phenomenon_id!)
	spell_key_light = OmniLight3D.new()
	spell_key_light.name = "E11SpellKeyLight"
	spell_key_light.light_color = Color("#7be6f8")
	spell_key_light.light_energy = 0.0
	spell_key_light.omni_range = 10.5
	spell_key_light.omni_attenuation = 1.35
	spell_key_light.shadow_enabled = false
	spell_key_light.visible = false
	add_child(spell_key_light)

	# Canonical 52.5 deg / FOV 30 deg / 18.0 m perspective camera
	camera = Camera3D.new()
	camera.name = "StudioCamera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 30.0
	camera.near = 0.25
	camera.far = 75.0
	add_child(camera)
	camera.make_current()

	clay_shared_mat = StandardMaterial3D.new()
	clay_shared_mat.albedo_color = Color(0.54, 0.57, 0.60)
	clay_shared_mat.roughness = 0.68
	clay_shared_mat.metallic = 0.0


func _build_courtyard_stage() -> void:
	arch_root = Node3D.new()
	arch_root.name = "CourtyardArchitecture"
	add_child(arch_root)

	var mat_flagstone: Material = load("res://art_kit/architecture/flagstone.tres")
	var mat_trim: Material = load("res://art_kit/architecture/trim.tres")

	# Helper to add static beveled masonry boxes with clean UVs & GI_MODE_DISABLED
	var add_stone_box := func(n_label: String, sz: Vector3, pos: Vector3, mat: Material, with_col: bool = true) -> MeshInstance3D:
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
		if with_col:
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bsh := BoxShape3D.new()
			bsh.size = sz
			cs.shape = bsh
			sb.add_child(cs)
			mi.add_child(sb)
		return mi

	# World-scaled flagstone material for broad decks so stone slabs never stretch oversized!
	var deck_flagstone := StandardMaterial3D.new()
	deck_flagstone.albedo_texture = load("res://art_kit/architecture/textures/flagstone_albedo.png")
	deck_flagstone.albedo_color = Color(0.34, 0.42, 0.46)
	deck_flagstone.normal_enabled = true
	deck_flagstone.normal_texture = load("res://art_kit/architecture/textures/flagstone_normal.png")
	deck_flagstone.normal_scale = 1.05
	deck_flagstone.roughness = 0.78
	deck_flagstone.uv1_triplanar = true
	deck_flagstone.uv1_world_triplanar = true
	deck_flagstone.uv1_scale = Vector3(0.26, 0.26, 0.26)

	# Courtyard Decks surrounding the 2.8m x 11.0m sunken canal (x in [0.20..3.00], z in [-5.50..+5.50]):
	add_stone_box.call("WestTerraceDeck", Vector3(8.70, 0.80, 16.0), Vector3(-4.15, -0.40, 0.0), deck_flagstone)
	add_stone_box.call("EastTerraceDeck", Vector3(5.50, 0.80, 16.0), Vector3(5.75, -0.40, 0.0), deck_flagstone)
	add_stone_box.call("NorthEndDeck", Vector3(2.80, 0.80, 2.50), Vector3(1.60, -0.40, -6.75), deck_flagstone)
	add_stone_box.call("SouthEndDeck", Vector3(2.80, 0.80, 2.50), Vector3(1.60, -0.40, 6.75), deck_flagstone)
	add_stone_box.call("CanalSunkenBed", Vector3(3.10, 0.28, 11.4), Vector3(1.60, -0.66, 0.0), deck_flagstone)

	# Dressed Stone Curbs framing the 2.8m x 11.0m canal & the 3cm shallow basin on the West terrace
	add_stone_box.call("CanalWestCurb", Vector3(0.22, 0.58, 11.30), Vector3(0.11, -0.25, 0.0), mat_trim, false)
	add_stone_box.call("CanalEastCurb", Vector3(0.22, 0.58, 11.30), Vector3(3.09, -0.25, 0.0), mat_trim, false)
	add_stone_box.call("CanalNorthCurb", Vector3(3.20, 0.58, 0.22), Vector3(1.60, -0.25, -5.60), mat_trim, false)
	add_stone_box.call("CanalSouthCurb", Vector3(3.20, 0.58, 0.22), Vector3(1.60, -0.25, 5.60), mat_trim, false)

	# Low stone coping around the 3cm shallow basin (-2.50..-0.55, 1.25..4.05) so it visually reads as a sunken stone hollow!
	add_stone_box.call("PuddleRimN", Vector3(2.15, 0.06, 0.12), Vector3(-1.52, 0.02, 1.20), mat_trim, false)
	add_stone_box.call("PuddleRimS", Vector3(2.15, 0.06, 0.12), Vector3(-1.52, 0.02, 4.10), mat_trim, false)
	add_stone_box.call("PuddleRimW", Vector3(0.12, 0.06, 2.95), Vector3(-2.56, 0.02, 2.65), mat_trim, false)
	add_stone_box.call("PuddleRimE", Vector3(0.12, 0.06, 2.95), Vector3(-0.49, 0.02, 2.65), mat_trim, false)

	# Gothic Chapel Ruined Columns, Archways & Rubble (authentic signed Gothic masonry kit!)
	var props_spec := [
		["res://art_kit/architecture/meshes/arch_doorway_ruined.glb", Vector3(-5.8, 0.0, -3.2), 90.0, Vector3.ONE],
		["res://art_kit/architecture/meshes/wall_masonry_breached.glb", Vector3(-1.2, 0.0, -6.8), 0.0, Vector3.ONE],
		["res://art_kit/architecture/meshes/pillar_ruined_tall.glb", Vector3(-3.8, 0.0, -5.2), 15.0, Vector3.ONE],
		["res://art_kit/architecture/meshes/pillar_ruined_tall.glb", Vector3(4.6, 0.0, -5.0), -20.0, Vector3.ONE],
		["res://art_kit/architecture/meshes/pillar_ruined_broken.glb", Vector3(-0.35, 0.0, -3.55), 35.0, Vector3.ONE], # Target Stone Pillar for A01.a!
		["res://art_kit/architecture/meshes/pillar_ruined_broken.glb", Vector3(4.8, 0.0, 2.4), 110.0, Vector3.ONE],
		["res://art_kit/architecture/meshes/balustrade_rubble_kit.glb", Vector3(-4.4, 0.0, 0.8), 28.0, Vector3.ONE],
		["res://art_kit/architecture/meshes/stone_plinth_altar.glb", Vector3(-4.8, 0.0, -4.8), 0.0, Vector3(0.7, 0.7, 0.7)],
		["res://art_kit/architecture/meshes/stone_plinth_altar.glb", Vector3(5.2, 0.0, -4.4), 0.0, Vector3(0.7, 0.7, 0.7)],
	]
	for spec in props_spec:
		var ps: PackedScene = load(spec[0])
		if ps:
			var node := ps.instantiate() as Node3D
			node.position = spec[1]
			node.rotation_degrees.y = spec[2]
			node.scale = spec[3]
			arch_root.add_child(node)
			for c in node.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				arch_meshes.append(mi)
				arch_orig_mats.append(mi.get_active_material(0))

	# Jolt collision cylinder on the ruined target stone pillar at (-0.35, 0.0, -3.55) for A01.a shatter & G03 graze!
	target_pillar_body = StaticBody3D.new()
	target_pillar_body.name = "TargetRuinedStonePillar"
	target_pillar_body.position = Vector3(-0.35, 1.15, -3.55)
	var pcs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.46
	cyl.height = 2.30
	pcs.shape = cyl
	target_pillar_body.add_child(pcs)
	arch_root.add_child(target_pillar_body)

	# Two sparse warm amber braziers in dark upper corners (#966844 -> warm ember point, unshadowed, tight range!)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color("#ff9d42")
	ember_mat.emission_enabled = true
	ember_mat.emission = Color("#ff7b24")
	ember_mat.emission_energy_multiplier = 2.6
	for bpos in [Vector3(-4.8, 0.72, -4.8), Vector3(5.2, 0.72, -4.4)]:
		var bowl := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.20
		sm.height = 0.24
		bowl.mesh = sm
		bowl.material_override = ember_mat
		bowl.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		bowl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bowl.position = bpos
		arch_root.add_child(bowl)

		var ol := OmniLight3D.new()
		ol.light_color = Color("#e89249")
		ol.light_energy = 1.65
		ol.omni_range = 5.4
		ol.omni_attenuation = 1.55
		ol.shadow_enabled = false
		ol.position = bpos + Vector3(0.0, 0.35, 0.0)
		arch_root.add_child(ol)
		brazier_lights.append(ol)


func _spawn_actors() -> void:
	RigAdapter.register_character_texture_uids()

	mage = MageScene.instantiate()
	mage.name = "CourtyardMage"
	mage.player_controlled = true
	add_child(mage)
	# Disable CourtyardMage's own _unhandled_input so RMB/cast_primary isn't swallowed, while keeping WASD + Space in _physics_process!
	mage.set_process_unhandled_input(false)
	mage.rig.set_assets(load("res://assets/models/characters/mage.glb"), null)
	mage.attach_prop(load("res://assets/models/characters/mage_staff.glb"), &"StaffSocket", &"MageStaff")

	knight = KnightScene.instantiate()
	knight.name = "StoneKnight"
	knight.target = null
	add_child(knight)
	knight.rig.set_assets(load("res://assets/models/characters/stone_knight.glb"), null)
	knight.attach_prop(load("res://assets/models/characters/stone_greatsword.glb"), &"StaffSocket", &"Greatsword")

	knight_goal_marker = Node3D.new()
	knight_goal_marker.name = "KnightWalkGoalMarker"
	add_child(knight_goal_marker)

	# Clean any residual debug Icosphere & disable dynamic GI on actor skins
	for actor in [mage, knight]:
		for c in actor.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if String(mi.name).begins_with("Icosphere"):
				mi.hide()
				continue
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			actor_meshes.append(mi)
			var slot_mats := []
			for s in range(mi.mesh.get_surface_count() if mi.mesh else 0):
				slot_mats.append(mi.get_active_material(s))
			actor_orig_mats[mi.get_instance_id()] = slot_mats


func _setup_ice_v2_atoms() -> void:
	var frost_tex: Texture2D = load("res://art_kit/atoms_v2/ice/textures/ice_v2_frost_fissure_packed.png")
	var normal_tex: Texture2D = load("res://art_kit/atoms_v2/ice/textures/ice_v2_facet_normal.png")
	var stone_tex: Texture2D = load("res://art_kit/architecture/textures/flagstone_albedo.png")
	var stone_rel: Texture2D = load("res://art_kit/architecture/textures/flagstone_normal.png")
	var wave_tex: Texture2D = load("res://art_kit/media/water/textures/wave_normal.png")

	fracture_pool = IceFracturePoolV2.new()
	fracture_pool.name = "IceFracturePoolV2"
	add_child(fracture_pool)
	fracture_pool.warmup_pool(frost_tex, normal_tex)

	mass_field = IceMassFieldAuthority.new()
	mass_field.name = "IceMassFieldAuthority"
	add_child(mass_field)
	mass_field.setup_visual_surfaces(frost_tex, normal_tex, stone_tex, stone_rel, wave_tex)
	fracture_pool.bind_mass_field(mass_field)
	mass_field.bind({
		"phenomenon_id": &"gs1_canal_mass_field",
		"world_id": &"world_courtyard_canal_01",
		"cast_id": &"cast_gs1_001",
		"provenance_tag": &"JOLT_LIVE",
	})

	crest_carrier = SolidCarriers.IceCrestCarrierV2.new()
	crest_carrier.name = "A01bGroundIceCrestCarrier"
	add_child(crest_carrier)
	crest_carrier.setup(frost_tex, normal_tex, fracture_pool)

	lance_carrier = SolidCarriers.IceLanceCarrierV2.new()
	lance_carrier.name = "A01aAirIceLanceCarrier"
	add_child(lance_carrier)
	lance_carrier.setup(frost_tex, normal_tex, fracture_pool)
	lance_carrier.lance_impacted.connect(_on_lance_impacted)

	# Subtle 3D ground cursor aim ring (automatically hidden whenever set_hud_visible(false) is called!)
	cursor_aim_ring = MeshInstance3D.new()
	cursor_aim_ring.name = "CursorAimRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.19
	torus.outer_radius = 0.235
	torus.rings = 28
	torus.ring_segments = 8
	cursor_aim_ring.mesh = torus
	cursor_ring_mat = StandardMaterial3D.new()
	cursor_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cursor_ring_mat.albedo_color = Color("#74f2ff")
	cursor_aim_ring.material_override = cursor_ring_mat
	cursor_aim_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cursor_aim_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cursor_aim_ring.position = Vector3(1.55, 0.015, -0.35)
	add_child(cursor_aim_ring)


func _set_spell_light_token(phenom_id: StringName, pos: Vector3, energy: float) -> void:
	if energy <= 0.01:
		spell_light_tokens.erase(phenom_id)
	else:
		spell_light_tokens[phenom_id] = {"pos": pos, "energy": energy}

	if spell_light_tokens.is_empty() or current_view == ViewMode.PURE_CLAY:
		spell_key_light.visible = false
		spell_key_light.light_energy = 0.0
		return

	var total_e := 0.0
	var weighted_pos := Vector3.ZERO
	for k in spell_light_tokens:
		var item: Dictionary = spell_light_tokens[k]
		var e := float(item["energy"])
		total_e += e
		weighted_pos += (item["pos"] as Vector3) * e
	spell_key_light.global_position = weighted_pos / maxf(total_e, 0.001)
	spell_key_light.light_energy = minf(total_e, 5.2)
	spell_key_light.visible = true


func set_studio_mode(mode: int) -> void:
	current_mode = mode
	is_sustaining = false
	interactive_lmb_held = false
	synthetic_scrub_mode = false
	_custom_cam_locked = false
	knight_walk_active = false
	knight_fell_in_canal = false
	knight_plunge_checked = false
	if is_instance_valid(knight):
		knight.target = null
	spell_light_tokens.clear()
	_set_spell_light_token(&"none", Vector3.ZERO, 0.0)
	fracture_pool.clear_all_active()
	mass_field.reset_field()
	crest_carrier.reset_crest()
	lance_carrier.reset_lance()
	_apply_wind_preset_internal(current_wind_preset, false)

	if mode == StudioMode.CANAL_FIELD:
		mage.global_position = Vector3(-0.55, 0.0, -0.30)
		mage.rotation.y = deg_to_rad(-95.0)
		knight.global_position = Vector3(3.65, 0.0, -2.40)
		knight.rotation.y = deg_to_rad(90.0)
		knight.velocity = Vector3.ZERO
		cursor_world_pos = Vector3(1.55, -0.02, -0.35)
		active_cast_id_display = "cast_gs1_canal" if current_source == 0 else "<NONE: 零 cast_id 全源驱动>"
		status_note = "模式 A (A13+C20)：WASD移动涉水 | 左键按住鼠标点抽热结冰 | 右键击水生波/破薄冰 | K派骑士横渡"
	elif mode == StudioMode.GROUND_CREST:
		mage.global_position = Vector3(-1.35, 0.0, 4.35)
		mage.rotation.y = 0.0
		knight.global_position = Vector3(-1.25, 0.0, 1.35)
		knight.rotation.y = PI
		knight.velocity = Vector3.ZERO
		crest_carrier.global_position = Vector3(-1.28, 0.0, 3.55)
		crest_carrier.rotation = Vector3.ZERO
		cursor_world_pos = Vector3(-1.28, 0.0, 1.85)
		active_cast_id_display = "cast_gs1_crest"
		status_note = "模式 B (A01.b)：左键按住朝准星扎根破土(抽浅滩/水渠活水，松手稳立掩体) | 右键指哪切哪(Shift轻击)"
	elif mode == StudioMode.AIR_LANCE:
		mage.global_position = Vector3(-2.45, 0.0, 0.65)
		var dir_to_pillar := (Vector3(-0.35, 0.0, -3.55) - mage.global_position).normalized()
		mage.rotation.y = atan2(-dir_to_pillar.x, -dir_to_pillar.z)
		knight.global_position = Vector3(0.45, 0.0, -2.75)
		knight.rotation.y = mage.rotation.y + PI
		knight.velocity = Vector3.ZERO
		cursor_world_pos = Vector3(-0.35, 1.22, -3.55)
		active_cast_id_display = "cast_gs1_lance"
		status_note = "模式 C (A01.a)：左键按住凝矛对准准星，松开左键即以 23.5 m/s 高速飞射！按 R 断蓝脱控坠地(C09)"

	_rebuild_context_buttons()
	_refresh_button_highlights()
	apply_camera_framing()


func set_source_kind(src: int) -> void:
	current_source = src
	aura_walk_phase = 0.0
	if src == IceMassFieldAuthority.SourceKind.ACTIVE_SPELL:
		active_cast_id_display = "cast_gs1_001"
		mass_field.bound_cast_id = &"cast_gs1_001"
		mass_field.phenomenon_id = &"phenom_active_freeze"
		status_note = "触发源：主动施法冷源 (cast_id=cast_gs1_001) -> 提交 -ΔQ(x,z)"
	elif src == IceMassFieldAuthority.SourceKind.PASSIVE_FROST_AURA:
		active_cast_id_display = "<NONE: 无 cast_id 光环>"
		mass_field.bound_cast_id = &""
		mass_field.phenomenon_id = &"aura_frost_walker_01"
		status_note = "触发源：角色移动被动寒霜光环 (cast_id=\"\" 零施法耦合！走过干地/2mm湿膜/3cm浅洼/50cm水渠)"
	else:
		active_cast_id_display = "<NONE: 无 cast_id 严寒气候>"
		mass_field.bound_cast_id = &""
		mass_field.phenomenon_id = &"climate_cold_snap_01"
		status_note = "触发源：全局反常严寒气候 (cast_id=\"\" 零施法耦合！湿膜2mm封顶、浅洼3cm封顶、深渠11m全池封冻)"
	_refresh_button_highlights()


func set_view_mode(vmode: int) -> void:
	current_view = vmode
	if gray_layer:
		gray_layer.visible = (vmode == ViewMode.GRAYSCALE)

	env.glow_enabled = (vmode == ViewMode.LIT_COLOR or vmode == ViewMode.GRAYSCALE)

	var clay_flag := 1 if vmode == ViewMode.PURE_CLAY else 0
	mass_field.set_debug_view_mode(clay_flag)
	fracture_pool.set_debug_view_mode(clay_flag)
	crest_carrier.set_debug_view_mode(clay_flag)
	lance_carrier.set_debug_view_mode(clay_flag)

	for i in range(arch_meshes.size()):
		var mi := arch_meshes[i]
		if is_instance_valid(mi):
			mi.material_override = clay_shared_mat if vmode == ViewMode.PURE_CLAY else arch_orig_mats[i]

	for mi in actor_meshes:
		if not is_instance_valid(mi):
			continue
		if vmode == ViewMode.PURE_CLAY:
			mi.material_override = clay_shared_mat
		else:
			mi.material_override = null

	for bl in brazier_lights:
		bl.visible = (vmode != ViewMode.PURE_CLAY)
	if vmode == ViewMode.PURE_CLAY:
		spell_key_light.visible = false
	if cursor_aim_ring:
		cursor_aim_ring.visible = (hud_layer == null or hud_layer.visible) and (vmode != ViewMode.PURE_CLAY)
	_refresh_button_highlights()


func reset_canonical_camera() -> void:
	_custom_cam_locked = false
	close_camera_enabled = false
	cam_orbit_yaw_offset = 0.0
	cam_orbit_dist_override = -1.0
	cam_pan_offset = Vector3.ZERO
	apply_camera_framing()
	status_note = "镜头已复位至标准 52.5° 俯视 / FOV 30° / 18.0 m 规范机位"


func apply_camera_framing() -> void:
	_custom_cam_locked = false
	var focus := Vector3(0.45, 0.15, -0.35)
	var yaw_deg := 14.0 + cam_orbit_yaw_offset
	var pitch_deg := 52.5
	var dist := 18.0

	if current_mode == StudioMode.GROUND_CREST:
		focus = Vector3(-1.35, 0.45, 2.15)
	elif current_mode == StudioMode.AIR_LANCE:
		focus = Vector3(-1.15, 0.75, -1.35)

	if close_camera_enabled:
		pitch_deg = 38.0
		dist = 7.4
		if current_mode == StudioMode.CANAL_FIELD:
			focus = Vector3(1.15, 0.05, -0.65)
	if cam_orbit_dist_override > 0.0:
		dist = clampf(cam_orbit_dist_override, 6.0, 24.0)
		pitch_deg = lerpf(35.0, 54.0, inverse_lerp(6.0, 20.0, dist))
	focus += cam_pan_offset
	camera.fov = 30.0
	var rot := Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0))
	camera.global_transform = Transform3D(rot, focus + rot.z * dist)


func measure_mage_screen_height_px() -> float:
	var foot := camera.unproject_position(mage.global_position)
	var head := camera.unproject_position(mage.global_position + Vector3(0.0, 1.80, 0.0))
	return absf(foot.y - head.y)


func begin_sustain_action() -> void:
	synthetic_scrub_mode = false
	is_sustaining = true
	if current_mode == StudioMode.CANAL_FIELD:
		if current_source == IceMassFieldAuthority.SourceKind.ACTIVE_SPELL:
			mage.begin_channel(Vector3(1.60, 0.0, -0.30))
	elif current_mode == StudioMode.GROUND_CREST:
		if crest_carrier.active_state == &"idle" or crest_carrier.realized_length_m <= 0.01:
			crest_carrier.bind({
				"phenomenon_id": &"phenom_ice_crest_01",
				"world_id": &"world_ice_crest_01",
				"cast_id": &"cast_gs1_crest",
				"provenance_tag": &"JOLT_LIVE",
			})
		mage.begin_channel(crest_carrier.global_position + Vector3(0.0, 0.5, -2.5))
	elif current_mode == StudioMode.AIR_LANCE:
		if lance_carrier.active_state != &"condensing":
			var staff_hover := mage.global_position + (-mage.global_basis.z).normalized() * 1.15 + Vector3(0.18, 1.42, 0.0)
			lance_carrier.bind({
				"phenomenon_id": &"phenom_ice_lance_01",
				"world_id": &"world_ice_lance_01",
				"cast_id": &"cast_gs1_lance",
				"provenance_tag": &"JOLT_LIVE",
				"hover_anchor": staff_hover,
				"aim_target": Vector3(-0.35, 1.25, -3.55),
			})
		mage.begin_channel(Vector3(-0.35, 1.25, -3.55))
	_refresh_button_highlights()


func end_sustain_action() -> void:
	is_sustaining = false
	mage.end_channel()
	if current_mode == StudioMode.GROUND_CREST and crest_carrier.active_state == &"erupting":
		crest_carrier.transition(&"release_channel")
		status_note = "已松手截断：贴地冰脊(A01.b)精确停在当前实有包络并稳立原地充当掩体（绝不悬空掉落！）"
	elif current_mode == StudioMode.CANAL_FIELD:
		mass_field.flush_gpu_and_colliders()
		_set_spell_light_token(&"canal_cold", Vector3.ZERO, 0.0)
		status_note = "已停止冷通量：已冻结冰层持久留存，未达区域立即停止生长"
	elif current_mode == StudioMode.AIR_LANCE and lance_carrier.active_state == &"condensing":
		status_note = "已停止付费创生：冰矛保持当前实有质量 %.2f kg 悬浮待发，可投射或测试打断坠落" % [float(lance_carrier.accreted_mass_mg) / 1000000.0]
	_refresh_button_highlights()


func start_knight_canal_test(cross_z: float) -> void:
	knight_fell_in_canal = false
	knight_plunge_checked = false
	knight.velocity = Vector3.ZERO
	knight.state = &"idle"
	knight.global_position = Vector3(3.35, 0.02, cross_z)
	knight.rotation.y = deg_to_rad(90.0) # Face West (-X) across the 2.8m canal!
	knight_walk_target = Vector3(-0.65, 0.0, cross_z)
	knight_goal_marker.global_position = Vector3(-3.80, 0.0, cross_z)
	knight.target = knight_goal_marker
	knight_walk_active = true
	var h_mid := mass_field.get_local_ice_thickness_m(Vector2(1.85, cross_z))
	status_note = "220kg 石甲骑士踏向 z=%.1fm 冰面（当前局部冰厚 %.2f cm，极限荷载 %.0f N）..." % [
		cross_z, h_mid * 100.0, mass_field.compute_failure_load_n(Vector2(1.85, cross_z))
	]


func set_custom_camera(focus: Vector3, pitch_deg: float, yaw_deg: float, dist_m: float, fov_deg: float = 28.0) -> void:
	_custom_cam_locked = true
	camera.fov = fov_deg
	var rot := Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0))
	camera.global_transform = Transform3D(rot, focus + rot.z * dist_m)


func set_wind_preset(preset_idx: int, snap_now: bool = false) -> void:
	current_wind_preset = clampi(preset_idx, 0, 3)
	_apply_wind_preset_internal(current_wind_preset, snap_now)
	var speeds := [0.0, 2.5, 7.0, 12.0]
	var labels := ["静风 0.0 m/s（水面如镜）", "微风 2.5 m/s", "劲风 7.0 m/s（迎风石岸风影对比）", "寒潮狂风 12.0 m/s"]
	status_note = "风场切换 -> %s（同源驱动水渠/浅洼波纹、浮冰漂移与法师240Hz披风）" % labels[current_wind_preset]
	_refresh_button_highlights()


func _apply_wind_preset_internal(preset_idx: int, snap_now: bool) -> void:
	var speeds := [0.0, 2.5, 7.0, 12.0]
	var spd: float = speeds[clampi(preset_idx, 0, 3)]
	var w_vec := base_wind_axis * (spd * wind_dir_sign)
	if mass_field:
		mass_field.set_wind_vector(w_vec, snap_now)
	if is_instance_valid(mage):
		mage.apply_external_wind(Vector3(w_vec.x, 0.0, w_vec.y) * 0.14)


func reverse_wind_direction() -> void:
	wind_dir_sign = -wind_dir_sign
	_apply_wind_preset_internal(current_wind_preset, false)
	status_note = "已逆转风向 -> 当前风矢 (%.1f, %.1f) m/s（迎风石岸风影遮蔽带随之切换！）" % [
		mass_field.wind_vector_xz.x, mass_field.wind_vector_xz.y
	]


func trigger_localized_gust() -> void:
	var from_xz := Vector2(mage.global_position.x, mage.global_position.z)
	var to_xz := Vector2(cursor_world_pos.x, cursor_world_pos.z)
	var g_dir := (to_xz - from_xz)
	if g_dir.length_squared() < 0.02:
		var fwd := -mage.global_basis.z
		g_dir = Vector2(fwd.x, fwd.z)
	g_dir = g_dir.normalized()
	mass_field.trigger_wind_gust(from_xz + g_dir * 0.55, g_dir, 12.5)
	if fracture_pool:
		fracture_pool.play_sfx(fracture_pool.sfx_scrape, mage.global_position + Vector3(0, 1.0, 0), -4.5, 0.78)
	status_note = "已吹出 E13 局域气压阵风 -> 扫掠水面掀起顺风涌浪、推动浮冰并吹拂法师披风！"


func _resolve_lance_aim_point(world_pt: Vector3) -> Vector3:
	if world_pt.y > 0.35:
		return world_pt
	# Over open canal water, keep low-altitude trajectory (y ~ 0.62 m) so the lance carves a crisp skim bow-wave!
	if world_pt.x >= 0.20 and world_pt.x <= 3.00 and absf(world_pt.z) <= 5.50:
		return Vector3(world_pt.x, 0.62, world_pt.z)
	return Vector3(world_pt.x, 1.08, world_pt.z)


func begin_interactive_lmb(world_pt: Vector3) -> void:
	synthetic_scrub_mode = false
	cursor_world_pos = world_pt
	interactive_lmb_held = true

	if current_mode == StudioMode.CANAL_FIELD:
		is_sustaining = true
		if current_source == IceMassFieldAuthority.SourceKind.ACTIVE_SPELL:
			mage.begin_channel(world_pt)
		status_note = "左键持续施法：围绕准星 (%.1f, %.1f) 连续抽热推进六角枝晶与冰厚..." % [world_pt.x, world_pt.z]
	elif current_mode == StudioMode.GROUND_CREST:
		var flat_delta := Vector3(world_pt.x - mage.global_position.x, 0.0, world_pt.z - mage.global_position.z)
		var aim_dir := flat_delta.normalized() if flat_delta.length_squared() > 0.02 else (-mage.global_basis.z).slide(Vector3.UP).normalized()
		if aim_dir.length_squared() < 0.01:
			aim_dir = Vector3.FORWARD

		var need_fresh_crest: bool = (
			crest_carrier.active_state == &"idle"
			or crest_carrier.realized_length_m <= 0.05
			or crest_carrier.cleave_count > 0
			or crest_carrier.water_starved
			or crest_carrier.accreted_mass_mg >= SolidCarriers.IceCrestCarrierV2.MAX_CREST_MASS_MG - 1500000
			or mage.global_position.distance_to(crest_carrier.global_position) > 1.55
		)
		if need_fresh_crest:
			var root_pos := Vector3(mage.global_position.x, 0.0, mage.global_position.z) + aim_dir * 0.76
			crest_carrier.global_position = root_pos
			crest_carrier.rotation = Vector3(0.0, atan2(-aim_dir.x, -aim_dir.z), 0.0)
			crest_carrier.bind({
				"phenomenon_id": &"phenom_ice_crest_01",
				"world_id": &"world_ice_crest_01",
				"cast_id": &"cast_gs1_crest",
				"provenance_tag": &"JOLT_LIVE",
			})
		else:
			crest_carrier.transition(&"resume_channel")
		is_sustaining = true
		mage.begin_channel(world_pt)
		status_note = "左键扎根破土 (A01.b)：朝准星连续拔高冰脊（松开左键即刻截断稳立为实体掩体）"
	elif current_mode == StudioMode.AIR_LANCE:
		var staff_hover := mage.global_position + (-mage.global_basis.z).normalized() * 1.15 + Vector3(0.18, 1.42, 0.0)
		var aim_pt := _resolve_lance_aim_point(world_pt)
		if lance_carrier.active_state != &"condensing":
			lance_carrier.bind({
				"phenomenon_id": &"phenom_ice_lance_01",
				"world_id": &"world_ice_lance_01",
				"cast_id": &"cast_gs1_lance",
				"provenance_tag": &"JOLT_LIVE",
				"hover_anchor": staff_hover,
				"aim_target": aim_pt,
			})
		is_sustaining = true
		mage.begin_channel(aim_pt)
		status_note = "杖端连续凝矛 (A01.a)：瞄准准星增厚蓄势，松开左键瞬间自动以 23.5 m/s 高速飞射！(按 R 断蓝坠地)"
	_refresh_button_highlights()


func end_interactive_lmb(world_pt: Vector3) -> void:
	if not interactive_lmb_held and not is_sustaining:
		return
	interactive_lmb_held = false
	cursor_world_pos = world_pt
	if current_mode == StudioMode.AIR_LANCE and lance_carrier.active_state == &"condensing":
		is_sustaining = false
		var aim_pt := _resolve_lance_aim_point(world_pt)
		trigger_lance_action(&"launch_shatter", aim_pt)
		_refresh_button_highlights()
	else:
		end_sustain_action()


func handle_world_right_click(world_pt: Vector3, world_nrm: Vector3, is_light_tap: bool = false) -> void:
	# 1. Direct arbitrary-point real-time stress-plane cleavage on A01.b Ground Ice Crest!
	var hits_crest := cursor_hits_crest
	if not hits_crest and crest_carrier.visible and crest_carrier.realized_length_m > 0.25:
		var inv_c: Transform3D = (crest_carrier as Node3D).global_transform.affine_inverse()
		var lp: Vector3 = inv_c * world_pt
		if absf(lp.x) <= 0.78 and lp.z <= 0.35 and lp.z >= -(crest_carrier.realized_length_m + 0.35) and lp.y >= -0.25 and lp.y <= crest_carrier.realized_height_m + 0.45:
			hits_crest = true

	if hits_crest and crest_carrier.visible and crest_carrier.realized_length_m > 0.25:
		var hit_p := Vector3(world_pt.x, clampf(world_pt.y, 0.36, maxf(crest_carrier.realized_height_m * 0.92, 0.48)), world_pt.z)
		var out_n := world_nrm
		if out_n.y > 0.88 or out_n.length_squared() < 0.05:
			out_n = ((hit_p - crest_carrier.global_position).slide(Vector3.UP).normalized() * 0.72 + Vector3(0.18, 0.52, 0.35)).normalized()
		var impulse := 410.0 if is_light_tap else 1380.0
		crest_carrier.transition(&"impact_load", {
			"impulse_ns": impulse,
			"hit_point": hit_p,
			"hit_normal": out_n.normalized(),
		})
		if is_light_tap:
			status_note = "Shift+右键轻敲冰脊 (G03/C24)：在点击点浮现临界应力微裂纹与 D06 冰粉，主体不碎！"
		else:
			status_note = "右键定点实切冰脊 (第 %d 处断口, %.2f ms)：点击点实时生成 Surface 1 斜残桩 + 互补真碎冰迸飞！" % [
				int(crest_carrier.cleave_count), fracture_pool.cleaver.get_last_cleave_ms()
			]
		return

	# 2. Canal ice sheet / open 50cm canal water strike!
	var xz := Vector2(world_pt.x, world_pt.z)
	if xz.x >= 0.16 and xz.x <= 3.04 and absf(xz.y) <= 5.54:
		if is_light_tap:
			mass_field.evaluate_actor_step_load(xz, 320.0, 0.45, fracture_pool)
			mass_field.inject_water_impulse(xz, 0.32, -0.48)
			fracture_pool.trigger_d06_flakes(Vector3(xz.x, 0.02, xz.y), Vector3.UP, false)
			status_note = "Shift+右键轻敲水面/冰面 (%.1f, %.1f)：激发微幅同心水波与临界应力纹" % [xz.x, xz.y]
		else:
			var ev := mass_field.evaluate_actor_step_load(xz, 3600.0, 0.76, fracture_pool)
			if bool(ev.get("had_ice", false)):
				if bool(ev.get("failed", false)):
					status_note = "右键重击破穿薄冰 (冰厚 %.2f cm, F_fail=%.0f N < 3600 N)！实时锯齿星裂破洞 + 浮冰片 + 扩圈反射水波！" % [
						float(ev.get("h_ice_m", 0.0)) * 100.0, float(ev.get("f_fail_n", 0.0))
					]
				else:
					mass_field.inject_water_impulse(xz, 0.45, -0.40)
					fracture_pool.trigger_d06_flakes(Vector3(xz.x, 0.05, xz.y), Vector3.UP, false)
					status_note = "右键重击厚坚冰 (冰厚 %.2f cm, F_fail=%.0f N > 3600 N)：坚冰稳固承重不穿，仅迸冰粉！" % [
						float(ev.get("h_ice_m", 0.0)) * 100.0, float(ev.get("f_fail_n", 0.0))
					]
			else:
				mass_field.inject_water_impulse(xz, 0.66, -1.68)
				fracture_pool.trigger_d06_flakes(Vector3(xz.x, 0.02, xz.y), Vector3.UP, true)
				fracture_pool.play_sfx(fracture_pool.sfx_splash, Vector3(xz.x, 0.0, xz.y), -1.5, randf_range(0.92, 1.06))
				status_note = "右键重击开阔水渠 (%.1f, %.1f)：激发 2D 浅水重力波 -> 撞击石岸全反射并在实冰边缘受阻！" % [xz.x, xz.y]
		return

	# 3. 3cm shallow basin splash ripple!
	if xz.x >= -2.55 and xz.x <= -0.50 and xz.y >= 1.20 and xz.y <= 4.10:
		mass_field.inject_water_impulse(xz, 0.30 if is_light_tap else 0.50, -0.45 if is_light_tap else -1.25)
		fracture_pool.trigger_d06_flakes(Vector3(xz.x, 0.02, xz.y), Vector3.UP, not is_light_tap)
		fracture_pool.play_sfx(fracture_pool.sfx_splash, Vector3(xz.x, 0.0, xz.y), -3.5, 1.12)
		status_note = "点击 3cm 浅水洼：激发浅水慢速扩圈波纹并在浅洼四壁石缘反射！"
		return

	# 4. Dry stone / 2mm wet film tap -> zero fake water wave!
	fracture_pool.trigger_d06_flakes(world_pt + Vector3(0, 0.03, 0), Vector3.UP, false)
	status_note = "点击石板/2mm湿膜 (%.1f, %.1f)：水深 <= 2mm 波速恒为 0，绝不产生假水波晃动！" % [xz.x, xz.y]


func trigger_crest_impact_test(heavy_break: bool, hit_zone: int = 0, explicit_seed: int = -1) -> void:
	if crest_carrier.realized_length_m < 0.65:
		begin_sustain_action()
		for _i in range(72):
			_step_simulation(1.0 / 60.0)
		end_sustain_action()
	var impulse := 1350.0 if heavy_break else 410.0
	var hit_pt: Vector3
	var hit_nrm: Vector3
	if hit_zone == 0:
		# Upper-left shoulder / flank crystal monolith!
		hit_pt = crest_carrier.global_position + Vector3(-0.34, 0.98, -minf(crest_carrier.realized_length_m * 0.52, 1.55))
		hit_nrm = Vector3(-0.62, 0.42, 0.66).normalized()
	else:
		# Forward prow apex / right-front tip!
		hit_pt = crest_carrier.global_position + Vector3(0.18, 1.22, -minf(crest_carrier.realized_length_m * 0.88, 2.55))
		hit_nrm = Vector3(0.36, 0.46, 0.81).normalized()

	var payload := {
		"impulse_ns": impulse,
		"hit_point": hit_pt,
		"hit_normal": hit_nrm,
	}
	if explicit_seed >= 0:
		payload["seed"] = explicit_seed
	crest_carrier.transition(&"impact_load", payload)
	if heavy_break:
		status_note = "实时随机应力面真劈裂 (第 %d 处断口, 耗时 %.2f ms)：母体更新为 Surface 1 新鲜残桩 + 互补真碎冰原位迸飞！" % [
			int(crest_carrier.cleave_count), fracture_pool.cleaver.get_last_cleave_ms()
		]
	else:
		status_note = "低冲量承压 (G03/C24)：浮现临界应力微裂纹与微量冰屑，主体完好不碎！"


func trigger_lance_action(action: StringName, aim_override: Variant = null, explicit_seed: int = -1) -> void:
	if lance_carrier.active_state != &"condensing":
		begin_sustain_action()
		for _i in range(76 if action != &"interrupt" else 38):
			_step_simulation(1.0 / 60.0)
		is_sustaining = false

	if action == &"launch_shatter":
		mage.end_channel()
		var tgt: Vector3 = aim_override if aim_override is Vector3 else Vector3(knight.global_position.x, 1.22, knight.global_position.z)
		var payload := {
			"graze_only": false,
			"aim_target": tgt,
		}
		if explicit_seed >= 0:
			payload["seed"] = explicit_seed
		lance_carrier.transition(&"launch_c34c", payload)
		status_note = "冰矛高速破空投射 (23.5 m/s) -> 沿矛轴随机斜劈面实时碎成 4–6 段长短断矛残片！"
	elif action == &"launch_graze":
		mage.end_channel()
		# Aim glancing edge of ruined stone pillar at (-0.35, 1.25, -3.55)
		lance_carrier.transition(&"launch_c34c", {
			"graze_only": true,
			"aim_target": Vector3(-0.76, 1.18, -3.55),
		})
		status_note = "G03 反事实测试：低冲量擦碰石柱侧棱 -> 仅迸出 D06 冰粉与刮擦音，冰矛不碎弹开！"
	elif action == &"interrupt":
		mage.interrupt_channel()
		lance_carrier.transition(&"interrupt_c09")
		_set_spell_light_token(&"lance_glow", Vector3.ZERO, 0.0)
		status_note = "U05 反事实测试：蓄力未射受击打断 -> C09 褪去控制光丝，半成冰矛按真实动量脱控砸落石板！"


func _on_lance_impacted(result: Dictionary) -> void:
	_set_spell_light_token(&"lance_glow", Vector3.ZERO, 0.0)
	var outcome := String(result.get("outcome", ""))
	if outcome == "shattered_c10":
		if String(result.get("collider", "")).contains("Knight"):
			var dir := (knight.global_position - mage.global_position).normalized()
			knight.apply_world_impulse(dir * 920.0, knight.global_position + Vector3(0.0, 1.2, 0.0), 130.0)
		status_note = "高冲量命中实时斜切 (%.0f N·s >= 160 N·s, 劈裂 %.2f ms)：长短断矛残片从原位崩飞！" % [
			float(result.get("impulse_ns", 0.0)), float(result.get("cleave_ms", 0.0))
		]


func _process(delta: float) -> void:
	if Input.is_key_pressed(KEY_Q):
		cam_orbit_yaw_offset -= 48.0 * delta
		if not _custom_cam_locked:
			apply_camera_framing()
	elif Input.is_key_pressed(KEY_E):
		cam_orbit_yaw_offset += 48.0 * delta
		if not _custom_cam_locked:
			apply_camera_framing()
	_update_3d_mouse_cursor()


func _update_3d_mouse_cursor() -> void:
	if camera == null or get_viewport() == null:
		return
	var mpos := get_viewport().get_mouse_position()
	cursor_over_hud = (hud_layer != null and hud_layer.visible and hud_panel != null and hud_panel.get_global_rect().has_point(mpos))
	if cursor_over_hud:
		return

	var ray_orig := camera.project_ray_origin(mpos)
	var ray_dir := camera.project_ray_normal(mpos)

	var hit_pos := cursor_world_pos
	var hit_nrm := Vector3.UP
	var hit_crest := false
	var got_hit := false

	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(ray_orig, ray_orig + ray_dir * 52.0, 1)
		var r := space.intersect_ray(q)
		if not r.is_empty():
			var p: Vector3 = r["position"]
			var n: Vector3 = r["normal"]
			var col: Object = r["collider"]
			# If the ray dipped into the sunken -0.52m canal bed through unfrozen liquid water, intersect y=-0.02 water surface instead!
			if p.y < -0.12 and p.x >= 0.18 and p.x <= 3.02 and absf(p.z) <= 5.52:
				var water_hit: Variant = Plane(Vector3.UP, -0.02).intersects_ray(ray_orig, ray_dir)
				if water_hit is Vector3:
					p = water_hit
					n = Vector3.UP
			hit_pos = p
			hit_nrm = n
			hit_crest = (col == crest_carrier.static_body)
			got_hit = true

	if not got_hit:
		var plane_hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_orig, ray_dir)
		if plane_hit is Vector3:
			hit_pos = plane_hit
			hit_nrm = Vector3.UP
			got_hit = true

	if got_hit:
		cursor_world_pos = Vector3(clampf(hit_pos.x, -7.8, 7.8), hit_pos.y, clampf(hit_pos.z, -7.5, 7.5))
		cursor_world_normal = hit_nrm
		cursor_hits_crest = hit_crest
		if is_instance_valid(mage) and mage.player_controlled and not (current_source == IceMassFieldAuthority.SourceKind.PASSIVE_FROST_AURA and auto_patrol_aura):
			mage.set_aim_point(cursor_world_pos)

	if cursor_aim_ring:
		cursor_aim_ring.visible = (hud_layer != null and hud_layer.visible and current_view != ViewMode.PURE_CLAY)
		cursor_aim_ring.global_position = Vector3(cursor_world_pos.x, maxf(cursor_world_pos.y, -0.01) + 0.018, cursor_world_pos.z)
		if cursor_ring_mat:
			cursor_ring_mat.albedo_color = Color("#ffbe55") if cursor_hits_crest else Color("#74f2ff")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			var base_d := cam_orbit_dist_override if cam_orbit_dist_override > 0.0 else (7.4 if close_camera_enabled else 18.0)
			cam_orbit_dist_override = clampf(base_d - 1.15, 6.0, 24.0)
			apply_camera_framing()
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			var base_d := cam_orbit_dist_override if cam_orbit_dist_override > 0.0 else (7.4 if close_camera_enabled else 18.0)
			cam_orbit_dist_override = clampf(base_d + 1.15, 6.0, 24.0)
			apply_camera_framing()
			return
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_mmb_dragging = mb.pressed
			return
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not cursor_over_hud:
				begin_interactive_lmb(cursor_world_pos)
			elif not mb.pressed:
				end_interactive_lmb(cursor_world_pos)
			return
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not cursor_over_hud:
			handle_world_right_click(cursor_world_pos, cursor_world_normal, mb.shift_pressed)
			return

	elif event is InputEventMouseMotion and _mmb_dragging:
		var mm := event as InputEventMouseMotion
		if mm.shift_pressed:
			var right_xz := Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z).normalized()
			var fwd_xz := right_xz.cross(Vector3.UP).normalized()
			cam_pan_offset += (-right_xz * mm.relative.x + fwd_xz * mm.relative.y) * 0.016
			cam_pan_offset = cam_pan_offset.clamp(Vector3(-5.0, -1.0, -5.5), Vector3(5.0, 1.5, 5.5))
		else:
			cam_orbit_yaw_offset -= mm.relative.x * 0.28
		apply_camera_framing()
		return

	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		match ke.keycode:
			KEY_1:
				set_studio_mode(StudioMode.CANAL_FIELD)
			KEY_2:
				set_studio_mode(StudioMode.GROUND_CREST)
			KEY_3:
				set_studio_mode(StudioMode.AIR_LANCE)
			KEY_K:
				start_knight_canal_test(clampf(cursor_world_pos.z, -4.8, 4.8))
			KEY_F:
				trigger_localized_gust()
			KEY_R:
				if current_mode == StudioMode.AIR_LANCE and (lance_carrier.active_state == &"condensing" or lance_carrier.active_state == &"windup_launch"):
					interactive_lmb_held = false
					is_sustaining = false
					trigger_lance_action(&"interrupt")
			KEY_C:
				reset_canonical_camera()


func _physics_process(delta: float) -> void:
	_constrain_actor_bounds_and_curb_step(delta)
	_step_simulation(delta)
	_hud_refresh_accum += delta
	if _hud_refresh_accum >= 0.12:
		_hud_refresh_accum = 0.0
		_update_hud_readouts()


func _constrain_actor_bounds_and_curb_step(_dt: float) -> void:
	if not is_instance_valid(mage):
		return
	var mp := mage.global_position
	mp.x = clampf(mp.x, -7.6, 7.6)
	mp.z = clampf(mp.z, -7.2, 7.2)
	# Smooth curb step-up assist so the player can wade into the -0.52m canal AND climb right back onto the stone terrace!
	if mp.y < -0.06:
		var v_planar := Vector2(mage.velocity.x, mage.velocity.z)
		var climbing_west := (mp.x <= 0.56 and v_planar.x < -0.25)
		var climbing_east := (mp.x >= 2.64 and v_planar.x > 0.25)
		var climbing_north := (mp.z <= -5.12 and v_planar.y < -0.25)
		var climbing_south := (mp.z >= 5.12 and v_planar.y > 0.25)
		if climbing_west:
			mp = Vector3(0.02, 0.02, mp.z)
		elif climbing_east:
			mp = Vector3(3.18, 0.02, mp.z)
		elif climbing_north:
			mp = Vector3(mp.x, 0.02, -5.68)
		elif climbing_south:
			mp = Vector3(mp.x, 0.02, 5.68)
	if mp.y < -0.56:
		mp.y = -0.52
	mage.global_position = mp


func _step_simulation(dt: float) -> void:
	# Always advance tri-source 2D shallow-water PDE + E13 wind phase & sync mage 240Hz cloak!
	if mass_field:
		mass_field.step_wave_and_wind(dt)
		var eff_w := mass_field.get_effective_wind_xz()
		if is_instance_valid(mage):
			mage.apply_external_wind(Vector3(eff_w.x, 0.0, eff_w.y) * 0.14)

		# Channel ①: Actor Wading Kelvin Wake (Mage & Knight moving through 3cm puddle or unfrozen canal!)
		for actor_node in [mage, knight]:
			var actor := actor_node as CharacterBody3D
			if not is_instance_valid(actor):
				continue
			var av: Vector3 = actor.velocity
			var planar_v := Vector2(av.x, av.z)
			var spd := planar_v.length()
			if spd > 0.16 and actor.global_position.y <= 0.12:
				var axz := Vector2(actor.global_position.x, actor.global_position.z)
				if mass_field.get_local_water_depth_m(axz) > 0.0035 and not mass_field.is_point_solid_ice(axz):
					mass_field.inject_water_impulse(axz, 0.36, clampf(spd * 0.38, 0.16, 1.35), planar_v)

		# Channel ⑤: Low-altitude (< 1.8m) high-speed A01.a ice lance skimming over unfrozen water!
		if lance_carrier and lance_carrier.active_state == &"in_flight":
			var lp: Vector3 = lance_carrier.rigid_body.global_position
			if lp.y < 1.80 and lp.y > -0.25:
				var lxz := Vector2(lp.x, lp.z)
				if mass_field.get_local_water_depth_m(lxz) > 0.0035 and not mass_field.is_point_solid_ice(lxz):
					var lv: Vector3 = lance_carrier.rigid_body.linear_velocity
					mass_field.inject_water_impulse(lxz, 0.44, clampf((1.85 - lp.y) * 0.85, 0.25, 1.35), Vector2(lv.x, lv.z))

	if current_mode == StudioMode.CANAL_FIELD:
		# Passive frost aura radiates continuously around the player's own WASD position (or when sustaining)!
		var aura_active := (current_source == IceMassFieldAuthority.SourceKind.PASSIVE_FROST_AURA) and (is_sustaining or interactive_lmb_held or auto_patrol_aura or mage.velocity.slide(Vector3.UP).length() > 0.12)
		if is_sustaining or aura_active:
			var src_pos := cursor_world_pos if interactive_lmb_held else Vector3(1.55, 0.0, -0.35)
			var sec_pos := mage.global_position if interactive_lmb_held else Vector3(-1.55, 0.0, 0.85)
			var power := 38.0
			if current_source == IceMassFieldAuthority.SourceKind.PASSIVE_FROST_AURA:
				if auto_patrol_aura:
					aura_walk_phase += dt * 0.65
					mage.global_position = Vector3(
						-0.85 + 0.55 * sin(aura_walk_phase * 1.4),
						0.0,
						-3.2 + 6.8 * (0.5 + 0.5 * sin(aura_walk_phase * 0.75 - 1.1))
					)
					mage.rotation.y = atan2(-cos(aura_walk_phase * 0.75 - 1.1), 0.0)
				src_pos = mage.global_position + (-mage.global_basis.z).normalized() * 0.95
				sec_pos = mage.global_position
				power = 34.0
			elif current_source == IceMassFieldAuthority.SourceKind.CLIMATE_COLD_SNAP:
				power = 46.0
				sec_pos = Vector3.ZERO

			mass_field.sample({
				"source_kind": current_source,
				"source_pos": src_pos,
				"secondary_pos": sec_pos,
				"flux_power": power,
			}, dt)
			_set_spell_light_token(&"canal_cold", src_pos + Vector3(0.0, 1.35, 0.0), 3.6)

		if knight_walk_active:
			var to_goal := knight_walk_target - knight.global_position
			to_goal.y = 0.0
			if to_goal.length() < 0.22:
				knight_walk_active = false
				knight.target = null
				mass_field.set_load_stress_world(Vector2.ZERO, 0.0)
				if not knight_fell_in_canal:
					status_note = "验证通过：局部冰厚 >= 10 cm，220 kg 石甲骑士稳步走过 2.8 m 冰桥未碎裂！"
			else:
				var kxz := Vector2(knight.global_position.x, knight.global_position.z)
				if kxz.x >= 0.45 and kxz.x <= 2.65 and not knight_fell_in_canal:
					var eval := mass_field.evaluate_actor_step_load(kxz, 220.0 * 9.81 * 1.60, 0.82, fracture_pool)
					if bool(eval.get("failed", false)):
						knight_fell_in_canal = true
						knight_walk_active = false
						knight.target = null
						knight.velocity = Vector3(-0.5, -3.5, 0.0)
						var hole_pos := Vector3(kxz.x, -0.02, kxz.y)
						knight.trigger_poise_break(hole_pos)
						status_note = "薄冰踩穿 (实测冰厚 %.2f cm, F_fail=%.0f N < 3450 N)！实时锯齿星裂破洞 + 浮冰片 + 扩圈水波！" % [
							float(eval.get("h_ice_m", 0.0)) * 100.0,
							float(eval.get("f_fail_n", 0.0))
						]

	elif current_mode == StudioMode.GROUND_CREST:
		if is_sustaining or crest_carrier.active_state == &"erupting" or crest_carrier.stress_timer > 0.0:
			crest_carrier.sample({
				"growing": is_sustaining,
				"advected_gather": true,
				"mass_field": mass_field,
			}, dt)
			if is_sustaining and not crest_carrier.water_starved:
				var fwd_c: Vector3 = -crest_carrier.global_basis.z
				var tip_pos: Vector3 = crest_carrier.global_position + fwd_c * crest_carrier.realized_length_m
				_set_spell_light_token(&"crest_glow", tip_pos + Vector3(0.0, 1.35, 0.0) - fwd_c * 0.4, 3.8)
				if knight.global_position.distance_to(tip_pos) < 0.85:
					knight.apply_world_impulse(fwd_c * (480.0 * dt * 12.0), knight.global_position + Vector3.UP, 8.0 * dt)
			elif crest_carrier.water_starved and is_sustaining:
				is_sustaining = false
				interactive_lmb_held = false
				mage.end_channel()
				status_note = "存量硬封顶生效：周边活水已抽干至 0.00 cm！冰脊即刻停高（长 %.2f m · 高 %.2f m · 质量 %.1f kg [浅滩水尽停高]）！" % [
					crest_carrier.realized_length_m,
					crest_carrier.realized_height_m,
					float(crest_carrier.accreted_mass_mg) / 1000000.0
				]

	elif current_mode == StudioMode.AIR_LANCE:
		var staff_hover := mage.global_position + (-mage.global_basis.z).normalized() * 1.15 + Vector3(0.18, 1.42, 0.0)
		var live_aim := _resolve_lance_aim_point(cursor_world_pos) if interactive_lmb_held else Vector3(knight.global_position.x, 1.22, knight.global_position.z)
		lance_carrier.sample({
			"charging": is_sustaining,
			"hover_anchor": staff_hover,
			"aim_target": live_aim,
		}, dt)
		if lance_carrier.active_state == &"condensing" or lance_carrier.active_state == &"in_flight":
			_set_spell_light_token(&"lance_glow", lance_carrier.rigid_body.global_position + Vector3(0.0, 0.3, 0.0), 3.4)


func set_hud_visible(show_ui: bool) -> void:
	if hud_layer:
		hud_layer.visible = show_ui
		if show_ui:
			_update_hud_readouts()
	if cursor_aim_ring:
		cursor_aim_ring.visible = show_ui and (current_view != ViewMode.PURE_CLAY)


## Deterministic preset driver for Stage 4 automated 1080p Metal evidence capture & M6 benchmark!
func apply_evidence_preset(preset_id: String) -> void:
	set_view_mode(ViewMode.LIT_COLOR)
	close_camera_enabled = false
	if preset_id == "canal_step1_thin_dendrite":
		set_studio_mode(StudioMode.CANAL_FIELD)
		set_source_kind(IceMassFieldAuthority.SourceKind.ACTIVE_SPELL)
		begin_sustain_action()
		for _i in range(44):
			_step_simulation(1.0 / 60.0)
		end_sustain_action()
		_set_spell_light_token(&"canal_cold", Vector3(1.4, 1.4, -0.3), 3.4)
	elif preset_id == "canal_step2_shore_bridge":
		set_studio_mode(StudioMode.CANAL_FIELD)
		set_source_kind(IceMassFieldAuthority.SourceKind.ACTIVE_SPELL)
		begin_sustain_action()
		for _i in range(155):
			_step_simulation(1.0 / 60.0)
		end_sustain_action()
		_set_spell_light_token(&"canal_cold", Vector3(1.4, 1.5, -0.3), 3.9)
	elif preset_id == "canal_step3_full_11m_and_caps":
		set_studio_mode(StudioMode.CANAL_FIELD)
		set_source_kind(IceMassFieldAuthority.SourceKind.CLIMATE_COLD_SNAP)
		begin_sustain_action()
		for _i in range(360):
			_step_simulation(1.0 / 60.0)
		end_sustain_action()
		_set_spell_light_token(&"canal_cold", Vector3(1.4, 1.6, 0.0), 3.8)
	elif preset_id == "canal_knight_punch_thin":
		set_studio_mode(StudioMode.CANAL_FIELD)
		set_source_kind(IceMassFieldAuthority.SourceKind.ACTIVE_SPELL)
		mage.global_position = Vector3(-0.55, 0.0, 0.55)
		begin_sustain_action()
		for _i in range(54):
			mass_field.submit_cooling_flux(0, Vector3(1.55, 0.0, 0.65), 34.0, 1.0 / 60.0, Vector3(-1.55, 0.0, 0.85), false)
		for _i in range(16):
			mass_field.submit_cooling_flux(0, Vector3(1.85, 0.0, -2.15), 18.0, 1.0 / 60.0, Vector3.ZERO, _i == 15)
		end_sustain_action()
		_set_spell_light_token(&"canal_cold", Vector3(1.4, 1.5, 0.45), 4.2)
		start_knight_canal_test(-2.15)
		knight.global_position = Vector3(2.95, 0.02, -2.15)
	elif preset_id == "canal_knight_walk_thick":
		set_studio_mode(StudioMode.CANAL_FIELD)
		set_source_kind(IceMassFieldAuthority.SourceKind.ACTIVE_SPELL)
		begin_sustain_action()
		for _i in range(230):
			mass_field.submit_cooling_flux(0, Vector3(1.65, 0.0, -0.30), 46.0, 1.0 / 60.0, Vector3(-1.55, 0.0, 0.5), _i == 229)
		end_sustain_action()
		_set_spell_light_token(&"canal_cold", Vector3(1.4, 1.5, -0.3), 4.0)
		start_knight_canal_test(-0.30)
		knight.global_position = Vector3(2.95, 0.02, -0.30)
	elif preset_id == "crest_advected_water_cap":
		set_studio_mode(StudioMode.GROUND_CREST)
		mass_field.drain_shallow_pool_for_crest(int(mass_field.get_puddle_liquid_mass_mg() * 0.42))
		begin_sustain_action()
		for _i in range(165):
			_step_simulation(1.0 / 60.0)
			knight._physics_process(1.0 / 60.0)
		_set_spell_light_token(&"crest_glow", Vector3(-1.25, 1.45, 1.65), 4.1)
	elif preset_id == "lance_condense_and_crest_combo":
		# Target B side-by-side match: Ground-rooted A01.b crest confronting Knight + Mage firing sleek A01.a lance at pillar!
		set_studio_mode(StudioMode.GROUND_CREST)
		begin_sustain_action()
		for _i in range(140):
			_step_simulation(1.0 / 60.0)
			knight._physics_process(1.0 / 60.0)
		end_sustain_action()
		knight.global_position = Vector3(-0.75, 0.0, 0.55)
		knight.rotation.y = deg_to_rad(-25.0)
		mage.global_position = Vector3(-3.35, 0.0, -1.65)
		var dir_p := (Vector3(-0.35, 0.0, -3.55) - mage.global_position).normalized()
		mage.rotation.y = atan2(-dir_p.x, -dir_p.z)
		var sh := mage.global_position + dir_p * 1.18 + Vector3(0.0, 1.42, 0.0)
		lance_carrier.bind({
			"phenomenon_id": &"phenom_combo_lance",
			"world_id": &"world_combo_lance",
			"cast_id": &"cast_combo_lance",
			"hover_anchor": sh,
			"aim_target": Vector3(-0.35, 1.25, -3.55),
		})
		for _i in range(100):
			lance_carrier.sample({"charging": true, "hover_anchor": sh, "aim_target": Vector3(-0.35, 1.25, -3.55)}, 1.0 / 60.0)
		# Real-time oblique cleavage of a prior fired lance impacting the ruined stone pillar!
		var hit_xf := Transform3D(Basis.looking_at(dir_p, Vector3.UP), Vector3(-0.35, 1.22, -3.55) - dir_p * 1.92)
		var l_cleave := fracture_pool.cleaver.cleave_lance_on_impact(
			0.92,
			hit_xf,
			-dir_p,
			718293,
			fracture_pool.mat_ext_pool,
			fracture_pool.mat_frac_pool
		)
		fracture_pool.mount_cleaved_shards(l_cleave["shards"], Vector3(-0.35, 1.22, -3.55) - dir_p * 0.54, -dir_p, false)
		_set_spell_light_token(&"crest_glow", Vector3(-1.3, 1.4, 1.6), 3.1)
		_set_spell_light_token(&"lance_glow", sh, 3.2)
		camera.fov = 30.0
		var rot := Basis.from_euler(Vector3(deg_to_rad(-52.5), deg_to_rad(14.0), 0.0))
		var foc := Vector3(-1.25, 0.45, -0.25)
		camera.global_transform = Transform3D(rot, foc + rot.z * 18.0)


func _make_hud_btn(label_txt: String) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	return b


func verify_all_hud_buttons_focus_none() -> bool:
	if hud_layer == null:
		return false
	for node in hud_layer.find_children("*", "Button", true, false):
		if (node as Button).focus_mode != Control.FOCUS_NONE:
			return false
	return true


func _build_studio_hud() -> void:
	# Grayscale blind-test CanvasLayer (strictly hidden unless ViewMode.GRAYSCALE!)
	gray_layer = CanvasLayer.new()
	gray_layer.layer = 5
	gray_layer.visible = false
	add_child(gray_layer)
	gray_rect = ColorRect.new()
	gray_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gray_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://art_lab/atomic_studio/desaturate_post.gdshader")
	gray_rect.material = gmat
	gray_layer.add_child(gray_rect)

	# Main Interactive Studio HUD
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	hud_panel = PanelContainer.new()
	hud_panel.position = Vector2(14, 14)
	hud_panel.custom_minimum_size = Vector2(590, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.09, 0.12, 0.85)
	style.border_color = Color(0.35, 0.67, 0.72, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(9)
	hud_panel.add_theme_stylebox_override("panel", style)
	hud_layer.add_child(hud_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	hud_panel.add_child(vbox)

	var top_bar := HBoxContainer.new()
	vbox.add_child(top_bar)
	var title := Label.new()
	title.text = "GS1 寒冰 v2 · 常识连续演化、三源水波与实操工坊"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color("#d2fafd"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	badge_label = Label.new()
	badge_label.text = "[JOLT LIVE]"
	badge_label.add_theme_font_size_override("font_size", 12)
	badge_label.add_theme_color_override("font_color", Color("#7bf2a8"))
	top_bar.add_child(badge_label)

	# Row 1: Mode Switcher
	var mode_row := HBoxContainer.new()
	vbox.add_child(mode_row)
	var m_names := ["① A13+C20 水渠与四水深池", "② A01.b 贴地破土冰脊", "③ A01.a 空中凝矛投射"]
	for i in range(3):
		var b := _make_hud_btn(m_names[i])
		b.pressed.connect(set_studio_mode.bind(i))
		mode_row.add_child(b)
		mode_buttons.append(b)

	# Row 2: Source Switcher (Source-Agnostic Verification!)
	var src_row := HBoxContainer.new()
	vbox.add_child(src_row)
	var s_names := ["主动施法冷源", "被动寒霜光环 (无cast_id)", "全局反常严寒气候 (无cast_id)"]
	for i in range(3):
		var b := _make_hud_btn(s_names[i])
		b.pressed.connect(set_source_kind.bind(i))
		src_row.add_child(b)
		source_buttons.append(b)

	# Row 3: Hold-to-Channel / Instant Truncate + Sustain Toggle + Aura Patrol + Reset
	var act_row := HBoxContainer.new()
	vbox.add_child(act_row)
	var hold_btn := _make_hud_btn("【按住维持 / 松手截断】")
	hold_btn.button_down.connect(begin_sustain_action)
	hold_btn.button_up.connect(end_sustain_action)
	act_row.add_child(hold_btn)

	sustain_toggle_btn = _make_hud_btn("持续维持: 关")
	sustain_toggle_btn.pressed.connect(func():
		if is_sustaining:
			end_sustain_action()
		else:
			begin_sustain_action()
	)
	act_row.add_child(sustain_toggle_btn)

	aura_patrol_btn = _make_hud_btn("光环自动巡游: 关")
	aura_patrol_btn.pressed.connect(func():
		auto_patrol_aura = not auto_patrol_aura
		_refresh_button_highlights()
		status_note = "光环自动巡游已%s（关闭时完全由玩家 WASD 自由行走触发被动结冰）" % ["开启" if auto_patrol_aura else "关闭"]
	)
	act_row.add_child(aura_patrol_btn)

	var rst_btn := _make_hud_btn("重置现场")
	rst_btn.pressed.connect(func(): set_studio_mode(current_mode))
	act_row.add_child(rst_btn)

	# Row 4: Mode-Specific Physics / Counterfactual Tests
	context_box = HBoxContainer.new()
	vbox.add_child(context_box)

	# Row 5: E13 Tri-Source Wind & Water Wave Control Row
	var wind_row := HBoxContainer.new()
	vbox.add_child(wind_row)
	var w_names := ["静风 0m/s(如镜)", "微风 2.5m/s", "劲风 7m/s", "狂风 12m/s"]
	for i in range(4):
		var wb := _make_hud_btn(w_names[i])
		wb.pressed.connect(set_wind_preset.bind(i, false))
		wind_row.add_child(wb)
		wind_buttons.append(wb)

	var flip_w_btn := _make_hud_btn("逆转风向")
	flip_w_btn.pressed.connect(reverse_wind_direction)
	wind_row.add_child(flip_w_btn)

	var gust_btn := _make_hud_btn("F 阵风掠水")
	gust_btn.pressed.connect(trigger_localized_gust)
	wind_row.add_child(gust_btn)

	# Row 6: Visual Inspection & Camera Modes
	var view_row := HBoxContainer.new()
	vbox.add_child(view_row)
	var v_names := ["彩光实景", "全去色灰度", "关 Glow", "纯白模"]
	for i in range(4):
		var b := _make_hud_btn(v_names[i])
		b.pressed.connect(set_view_mode.bind(i))
		view_row.add_child(b)
		view_buttons.append(b)

	var cam_btn := _make_hud_btn("52.5°俯视 / 近景")
	cam_btn.pressed.connect(func():
		close_camera_enabled = not close_camera_enabled
		cam_orbit_dist_override = -1.0
		apply_camera_framing()
	)
	view_row.add_child(cam_btn)

	var rst_cam_btn := _make_hud_btn("C 复位镜头")
	rst_cam_btn.pressed.connect(reset_canonical_camera)
	view_row.add_child(rst_cam_btn)

	# Concise 2-line Interactive Controls Bar
	var hint_lbl := Label.new()
	hint_lbl.text = (
		"实操: [WASD]移动涉水 [Space]闪避 [左键按住]对准星抽热/破土/凝矛(松手瞬射) [右键]指哪砸哪(切冰脊/击水波/破薄冰, Shift轻敲)\n"
		+ "快捷: [1/2/3]切模式 [K]派骑士过渠 [F]吹气压阵风 [R]断蓝坠矛 [滚轮/中键拖拽/QE]缩放旋转平移镜头 [C]复位52.5°机位"
	)
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color("#8ecad6"))
	vbox.add_child(hint_lbl)

	telemetry_label = Label.new()
	telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	telemetry_label.add_theme_font_size_override("font_size", 11)
	telemetry_label.add_theme_color_override("font_color", Color("#b8d8e0"))
	vbox.add_child(telemetry_label)


func _rebuild_context_buttons() -> void:
	if context_box == null:
		return
	for c in context_box.get_children():
		c.queue_free()

	if current_mode == StudioMode.CANAL_FIELD:
		var b_thin := _make_hud_btn("骑士踏薄冰 (<3cm 踩穿落水)")
		b_thin.pressed.connect(func():
			if mass_field.get_local_ice_thickness_m(Vector2(1.60, -2.40)) < 0.004:
				for _i in range(28):
					mass_field.submit_cooling_flux(0, Vector3(1.60, 0.0, -2.40), 24.0, 1.0 / 60.0, Vector3.ZERO, _i == 27)
			start_knight_canal_test(-2.40)
		)
		context_box.add_child(b_thin)

		var b_thick := _make_hud_btn("骑士走厚冰 (≥10cm 稳走过桥)")
		b_thick.pressed.connect(func():
			while mass_field.get_local_ice_thickness_m(Vector2(1.60, -0.30)) < 0.115:
				mass_field.submit_cooling_flux(0, Vector3(1.60, 0.0, -0.30), 44.0, 1.0 / 60.0, Vector3.ZERO, false)
			mass_field.flush_gpu_and_colliders()
			start_knight_canal_test(-0.30)
		)
		context_box.add_child(b_thick)
	elif current_mode == StudioMode.GROUND_CREST:
		var b_smash_a := _make_hud_btn("重击左肩劈裂 (随机切面 A)")
		b_smash_a.pressed.connect(trigger_crest_impact_test.bind(true, 0, -1))
		context_box.add_child(b_smash_a)

		var b_smash_b := _make_hud_btn("重击前尖劈裂 (随机切面 B)")
		b_smash_b.pressed.connect(trigger_crest_impact_test.bind(true, 1, -1))
		context_box.add_child(b_smash_b)

		var b_light := _make_hud_btn("轻击承压不碎 (C24/G03)")
		b_light.pressed.connect(trigger_crest_impact_test.bind(false, 0, -1))
		context_box.add_child(b_light)
	elif current_mode == StudioMode.AIR_LANCE:
		var b_fire := _make_hud_btn("高速投射撞碎 (C34.c→C10)")
		b_fire.pressed.connect(trigger_lance_action.bind(&"launch_shatter", null, -1))
		context_box.add_child(b_fire)

		var b_graze := _make_hud_btn("擦碰石柱仅出冰粉 (G03)")
		b_graze.pressed.connect(trigger_lance_action.bind(&"launch_graze", null, -1))
		context_box.add_child(b_graze)

		var b_drop := _make_hud_btn("断蓝受击坠地 (C09/U05)")
		b_drop.pressed.connect(trigger_lance_action.bind(&"interrupt", null, -1))
		context_box.add_child(b_drop)


func _refresh_button_highlights() -> void:
	if sustain_toggle_btn:
		sustain_toggle_btn.text = "持续维持: 开" if is_sustaining else "持续维持: 关"
	if aura_patrol_btn:
		aura_patrol_btn.text = "光环自动巡游: 开" if auto_patrol_aura else "光环自动巡游: 关"
		aura_patrol_btn.modulate = Color("#ffd166") if auto_patrol_aura else Color.WHITE
	for i in range(mode_buttons.size()):
		mode_buttons[i].modulate = Color("#8ef6ff") if i == current_mode else Color.WHITE
	for i in range(source_buttons.size()):
		source_buttons[i].modulate = Color("#8ef6ff") if i == current_source else Color.WHITE
	for i in range(view_buttons.size()):
		view_buttons[i].modulate = Color("#8ef6ff") if i == current_view else Color.WHITE
	for i in range(wind_buttons.size()):
		wind_buttons[i].modulate = Color("#8ef6ff") if i == current_wind_preset else Color.WHITE


func _update_hud_readouts() -> void:
	if telemetry_label == null or not hud_layer.visible:
		return
	badge_label.text = "[SYNTHETIC SAMPLE]" if synthetic_scrub_mode else "[JOLT LIVE]"
	badge_label.add_theme_color_override("font_color", Color("#ffd166") if synthetic_scrub_mode else Color("#7bf2a8"))

	var tf := mass_field.get_telemetry_summary()
	var crest_snap: Dictionary = crest_carrier.capture_visual()
	var lance_snap: Dictionary = lance_carrier.capture_visual()

	var cxz := Vector2(cursor_world_pos.x, cursor_world_pos.z)
	var cur_hw_cm := mass_field.get_local_water_depth_m(cxz) * 100.0
	var cur_hi_cm := mass_field.get_local_ice_thickness_m(cxz) * 100.0
	var cur_ff_n := mass_field.compute_failure_load_n(cxz)
	var eff_w := mass_field.get_effective_wind_xz()

	var crest_tags := ""
	if bool(crest_snap.get("water_starved", false)):
		crest_tags += " [浅滩水尽停高]"
	var c_cnt := int(crest_snap.get("cleave_count", 0))
	if c_cnt > 0:
		crest_tags += " [实切 %d 处]" % c_cnt

	telemetry_label.text = (
		"cast_id: %s | 守恒误差: %d mg | 场CPU: %.2f ms | 水波CPU: %.2f ms | 劈裂: %.2f ms\n" % [
			active_cast_id_display,
			int(tf["mass_conservation_err_mg"]),
			float(tf["cpu_step_ms"]),
			float(tf["wave_cpu_ms"]),
			fracture_pool.cleaver.get_last_cleave_ms() if (fracture_pool and fracture_pool.cleaver) else 0.0,
		]
		+ "光标(%.1f, %.1f): 水深 %.1f cm · 冰厚 %.2f cm · 承重 %.0f N | 风场: %.1f m/s (%.1f, %.1f) | 波峰 %.1f mm\n" % [
			cxz.x, cxz.y, cur_hw_cm, cur_hi_cm, cur_ff_n, eff_w.length(), eff_w.x, eff_w.y, float(tf["wave_peak_eta_mm"]),
		]
		+ "水渠封冻面: %.1f / %.1f m² (峰值 %.2f cm) | 3cm浅洼: 水 %.2f / 冰 %.2f cm | 2mm湿膜: %.2f mm | 干石: %.2f mm\n" % [
			float(tf["canal_frozen_area_m2"]),
			float(tf["canal_total_area_m2"]),
			float(tf["canal_max_h_cm"]),
			float(tf["puddle_3cm_water_cm"]),
			float(tf["puddle_3cm_ice_cm"]),
			float(tf["wet_2mm_ice_mm"]),
			float(tf["dry_stone_ice_mm"]),
		]
		+ "A01.b 冰脊: 长 %.2f m · 高 %.2f m · 质量 %.1f kg%s | A01.a 冰矛: %s · 长 %.2f m · 质量 %.2f kg\n%s" % [
			float(crest_snap.get("realized_length_m", 0.0)),
			float(crest_snap.get("realized_height_m", 0.0)),
			float(crest_snap.get("accreted_mass_kg", 0.0)),
			crest_tags,
			String(lance_snap.get("state", "idle")),
			float(lance_snap.get("realized_length_m", 0.0)),
			float(lance_snap.get("accreted_mass_kg", 0.0)),
			status_note,
		]
	)
