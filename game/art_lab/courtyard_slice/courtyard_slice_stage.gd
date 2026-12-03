extends Node3D
## Assembly and preview ports. The shared animation clock and funded effects own the action.
const Batch = preload("res://art_lab/kit_bench/baked_masonry.gd")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const World = preload("res://world_law/hall_world.gd")
const PreviewLaw = preload("res://art_lab/spell_bench/spell_bench_law.gd")
const ENCOUNTER_LAW := "res://art_lab/courtyard_slice/courtyard_encounter_law.gd"
const SpellStage = preload("res://art_kit/spells/spell_stage.gd")
const SpellAudio = preload("res://art_kit/spells/spell_audio_player.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const DSL = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const ARSENAL := [&"f03", &"b1", &"j08", &"gravity_horizon_ritual", &"molten_reactor_sun",
	&"zero_g_lift", &"heavy_g_crush", &"gale_pry_barricade"]
const ARSENAL_LABELS := ["F03 弧刃", "B1 牵石", "J08 冰桥", "T3 引力", "熔岩炉", "失重域", "超重域", "风撬"]
const RECIPES := [&"f03", &"b1", &"j08", &"t3", &"gravity_horizon_ritual", &"molten_reactor_sun",
	&"zero_g_lift", &"heavy_g_crush", &"gale_pry_barricade", &"gravity_novice_compact"]
const RECIPE_DIR := "res://art_kit/spells/recipes/"
const POISE_BREAK_LIMIT := 3
const CLEAVE_IMPULSE_NS := 270.0
const Reflection = preload("res://art_kit/media/water/water_emitter_reflection.gd")
const Spalls = preload("res://art_kit/architecture/meshes/balustrade_rubble_kit.glb")
const Stone = preload("res://art_kit/media/rock/rock_stylized.tres")
const BAKE = "res://art_lab/courtyard_slice/lightmaps/courtyard_slice.lmbake"
const WATER_BED = Vector3(3.8,-.40,5.9)
const POOL_DIMENSIONS = Vector3(2.8,.40,11.0)
const HOME_FOCUS = Vector3(0,.65,0)
const DUST_RADII = Vector3(3.7,2.3,3.0)
const CAMERA_HOME = Vector3(-0.2, 0, -0.35)
const GATE_PREVIEW_FOCUS = Vector3(-0.20, 1.25, -2.82)
const GATE_PREVIEW_FOV := 43.0
const NORTH_EXIT_Z := -8.2
@export var playable_mode := true
@export var hud_visible := true
@export_enum("f03","b1","j08","t3") var preview_recipe := "f03"
@onready var mage = $CourtyardMage
@onready var knight = $StoneKnight
@onready var lights = $StyleLightRig
@onready var lens = $StyleCameraRig
@onready var stage = $SpellStage
@onready var masonry: Node3D = $Masonry
@onready var gi: LightmapGI = $LightmapGI
@onready var water: MeshInstance3D = $WaterChannelZone/Water
@onready var eclipse_origin: Vector3 = $EclipseSkyAnchor.global_position
var world := World.new()
var law
var recipe: Spec
var column: StaticBody3D
var heading: Vector3
var rocks: Array[RigidBody3D] = []
var player: CharacterBody3D:
	get: return null if gate_preview_enabled and recipe and recipe.has_capability("field") else mage
var _prepared_recipes: Dictionary[String, Spec] = {}
var _lens_programs: RefCounted
var reflection
var reflected_carrier: Node3D
var visible_fire: Array[MeshInstance3D] = []
var valid_assets := false
var dust_basis := Basis()
var wind_weight := -1.0
var capture_hold := false
var moon_batches := preload("courtyard_baked_masonry.gd").new()
var shadow_lights: Array[Light3D] = []
var knight_defeated := false
var poise_breaks := 0
var cleave_attempts := 0
var cleave_hits := 0
var dodge_evades := 0
var reached_exit := false
var home_pitch_degrees := 52.5
var spell_light_scale := 1.0
var _yield_after := -1.0
var _hud: CanvasLayer
var _hud_status: Label
var _legacy_capture := false
var gate_preview_enabled := false
var _play_camera_offset := Vector3.ZERO
var _field_camera_offset := Vector3.ZERO
var _channel_key := 0
var _channel_mouse := false
var _charge_release_requested := false
var _front_wind := Vector3.ZERO
var spell_audio: SpellAudio

func _ready() -> void:
	# Stage 2A's standalone runner predates the playable export.
	var runner := get_tree().get_script() as Script
	_legacy_capture = runner != null and runner.resource_path.get_file() == "capture_courtyard_stage2a.gd"
	if _legacy_capture or gate_preview_enabled:
		playable_mode = false
		gate_preview_enabled = true
	stage.camera_managed = not gate_preview_enabled
	stage.gate_preview = gate_preview_enabled
	recipe = load(RECIPE_DIR + preview_recipe + ".tres") as Spec
	law = PreviewLaw.new() if gate_preview_enabled else (load(ENCOUNTER_LAW) as Script).new()
	add_child(world)
	_prepare_masonry()
	_bind_lightmap()
	_light_chapel()
	moon_batches.build(masonry,lights.moonlight,lights.get_node("RoomReflectionProbe"),gi)
	for light: Light3D in find_children("*","Light3D",true,false):
		_watch_shadow_light(light)
	get_tree().node_added.connect(_watch_shadow_light)
	_channel_wisps()
	Rig.register_character_texture_uids()
	valid_assets = _dress(mage,"mage","mage_staff",&"StaffSocket") and _dress(knight,"stone_knight","stone_greatsword",&"SwordSocket")
	assert(valid_assets, "Courtyard preview requires both production UAL1 characters and weapons")
	for actor: Node3D in [mage, knight]:
		preload("courtyard_shadow_mesh.gd").bind_actor(actor)
	mage.set_meta("world_id","caster")
	knight.set_meta("world_id","knight")
	_bind_encounter_bodies()
	mage.follow_light.hide()
	lights.register_actor(mage)
	heading = (knight.global_position-mage.global_position).slide(Vector3.UP).normalized()
	if gate_preview_enabled and recipe.has_capability("field"): heading=(eclipse_origin-mage.global_position).slide(Vector3.UP).normalized()
	if not playable_mode:
		mage.set_aim_point(mage.global_position + heading*6.)
	mage.look_at(mage.global_position+heading)
	knight.look_at(knight.global_position-heading)
	_scatter_spalls()
	_prepare_spell_art()
	spell_audio = SpellAudio.new()
	spell_audio.name = "SpellAudio"
	add_child(spell_audio)
	_bind_spell_stage()
	if gate_preview_enabled: stage.stone_sources.assign(rocks)
	add_child(law)
	law.bind(self)
	knight.cleave_requested.connect(_on_cleave)
	knight.staggered.connect(_on_poise_break)
	set_playable(playable_mode)
	# The kit's furnace preset emits HDR cinders. This quiet chapel uses the
	# same cinder mesh/material with a lower local radiance for glowing coals.
	var cinder:=preload("res://art_kit/media/thermal/coal_mesh.tres").duplicate(true) as PrismMesh
	var cinder_finish:=cinder.material as StandardMaterial3D
	cinder_finish.emission_energy_multiplier=.22
	cinder_finish.metallic_specular=0.0
	cinder_finish.roughness=1.0
	cinder_finish.albedo_color=Color("#211813")
	for burner in $Braziers.get_children():
		burner.sparks.draw_pass_1=cinder
		burner.set_intensity(.85)
		for flame in burner.tongues: flame.transparency=.42
		var lamp:OmniLight3D=burner.get_node("ThermalLight")
		lamp.light_color=Color("#e6b488")
		lamp.light_specular=.005 if burner.name==&"Brazier4" else .17
		lamp.omni_attenuation=1.65
		lamp.set_output(1.10)
		for part in burner.find_children("*","MeshInstance3D",true,false):
			visible_fire.append(part)
			if part==burner.fuel or part.material_override is StandardMaterial3D:
				moon_batches.register_fixture(part)
	_reflect(null)
	_update_view()

func _prepare_spell_art() -> void:
	stage.wake_stretch = 1.38
	stage.ribbon_scale = Vector2(1.27, 1.18)
	stage.ribbon_offset = Vector3(.30, .07, 0)
	stage.ribbon_density = 5.1
	if DisplayServer.get_name() == "headless": return
	var recipes := [load(RECIPE_DIR + "f03.tres"), load(RECIPE_DIR + "t3.tres")]
	if not gate_preview_enabled:
		recipes.append(load(RECIPE_DIR + "v0_4/gravity_horizon_ritual.tres"))
	for prepared: Spec in recipes:
		_prepared_recipes[prepared.resource_path] = prepared
	stage.prepare_presentation(recipes)
	var warmup := preload("courtyard_spell_warmup.gd").new()
	add_child(warmup)
	if not gate_preview_enabled:
		if not _lens_programs:
			_lens_programs = preload("res://art_kit/atoms_v0_4/optical_field_lens/field_pass.gd").shared_programs()
			RenderingServer.call_on_render_thread(_lens_programs.compile)
		stage.prepare_readout_atoms({"optical_field_lens":true, "compressed_matter_core":true,
			"byproducts":true, "comminution":true, "irregular_cavity":false,
			"clipped_shards":false, "structural_tear_puncture":false, "energy_release_shock":false})
	warmup.prepare(recipes, lens.camera, not gate_preview_enabled)

func _dress(actor, skin: String, prop: String, socket: StringName) -> bool:
	return actor.rig.set_assets(load(Rig.CHARACTER_DIR+skin+".glb"),null)==OK and actor.rig.motion_source==Rig.UAL_SOURCE and actor.attach_prop(load(Rig.CHARACTER_DIR+prop+".glb"),socket)!=null

func _meshes(node: Node3D) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	if node is MeshInstance3D: parts.append(node)
	parts.append_array(node.find_children("*","MeshInstance3D",true,false))
	return parts

func _prepare_masonry() -> void:
	var shapes := {}
	for module: Node3D in masonry.get_children():
		var label := String(module.name)
		if label.begins_with("Clerestory_"):
			for part in _meshes(module):
				part.gi_mode=GeometryInstance3D.GI_MODE_DYNAMIC
		if label.begins_with("canopy_"):
			for mesh in _meshes(module): mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			continue
		if label.begins_with("floor_flagstone"): continue # production GLBs own their walk planes
		if label.begins_with("roof_"): continue
		var body := StaticBody3D.new()
		module.add_child(body)
		if label=="F03BlockerPillar":
			column=body
			body.set_meta("world_id","column")
		for mesh in _meshes(module):
			if not shapes.has(mesh.mesh):
				shapes[mesh.mesh] = mesh.mesh.create_trimesh_shape()
			var collider := CollisionShape3D.new()
			collider.shape=shapes[mesh.mesh]
			body.add_child(collider)
			collider.global_transform=mesh.global_transform

func _bind_lightmap() -> void:
	var sidecar:=ConfigFile.new()
	var image_path:=BAKE.get_basename()+".exr"
	if sidecar.load(image_path+".import")==OK:
		var image_uid:=ResourceUID.text_to_id(sidecar.get_value("remap","uid",""))
		if image_uid!=ResourceUID.INVALID_ID and not ResourceUID.has_id(image_uid):
			ResourceUID.add_id(image_uid,image_path)
	var source := load(BAKE) as LightmapGIData
	var grouped := source.duplicate(false) as LightmapGIData
	var users: Array = source.get("user_data")
	var bed := StandardMaterial3D.new()
	bed.albedo_color = Color("#051015")
	bed.roughness = .92
	bed.normal_enabled = true
	bed.normal_texture = preload("res://art_kit/architecture/textures/flagstone_normal.png")
	bed.metallic_specular = .12
	var districts := {}
	var entry_frustum: Array[Plane] = lens.camera.get_frustum()
	var draws := []
	for i in range(0, users.size(), 4):
		var entry := users.slice(i, i + 4)
		var path := String(users[i])
		if path.contains("/canopy_") or path.contains("arch_doorway_ruined"):
			draws.append_array(entry)
			continue
		var part := gi.get_node(users[i]) as MeshInstance3D
		if path.contains("/stone_plinth_altar_486/"):
			# The east fire has moved to the channel head. Sample the native
			# probes at its new position, keeping the original solid collision.
			part.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			continue
		var pivot := masonry.to_local(part.global_position)
		if path.contains("/floor_flagstone") and pivot.y < -.35:
			part.material_override = bed
			part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		# Keep offscreen modules from inflating an onscreen batch. This key only
		# groups meshes; the renderer still tests each batch for every camera,
		# shadow cascade and reflection-probe face.
		var box := part.global_transform * part.get_aabb()
		var outside := 0
		for plane_index in entry_frustum.size():
			var plane: Plane = entry_frustum[plane_index]
			if plane.distance_to(box.get_center()) > plane.normal.abs().dot(box.size * .5):
				outside |= 1 << plane_index
		var key := Vector3i(floori((pivot.x + 12.) / 8.), floori((pivot.z + 12.) / 8.), outside)
		if not districts.has(key):
			districts[key] = []
		districts[key].append_array(entry)
	var removed := 0
	for key: Vector3i in districts:
		var district := Node3D.new()
		district.name = "MasonrySector_%d_%d_%d" % [key.x, key.y, key.z]
		masonry.add_child(district)
		grouped.set("user_data", districts[key])
		var batch := Batch.bind(gi, district, grouped)
		for draw: MeshInstance3D in district.get_children():
			if String(draw.name).begins_with("Baked_flagstone_"):
				draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draws.append_array(batch.get("user_data"))
		removed += int(batch.get_meta("buried_floor_triangles_removed"))
	grouped.set("user_data", draws)
	grouped.set_meta("buried_floor_triangles_removed", removed)
	grouped.set_meta("source_mesh_count", source.get_user_count())
	grouped.set_meta("bake_source", BAKE)
	gi.light_data = grouped

func _light_chapel() -> void:
	lights.moonlight.rotation=Vector3(-.964,2.635,0)
	lights.moonlight.light_bake_mode=Light3D.BAKE_DYNAMIC
	lights.moonlight.light_color=Color(.72,.87,.92)
	lights.moonlight.light_energy=2.50
	lights.moonlight.light_indirect_energy=1.24
	# The polished water Fresnel lobe is very narrow. Limit direct lunar glints;
	# its probe and the real planar fire/spell reflections still supply radiance.
	lights.moonlight.light_specular=.0012
	lights.moonlight.light_angular_distance=0.0
	lights.moonlight.shadow_blur=2.8
	lights.moonlight.light_volumetric_fog_energy=7.1
	var env:Environment=lights.world_environment.environment
	env.ambient_light_color=Color("#535c5c")
	env.ambient_light_energy=.85
	env.volumetric_fog_density=.011
	env.volumetric_fog_emission=Color("#101315")
	env.volumetric_fog_albedo=Color("#495256")
	env.volumetric_fog_ambient_inject=.28
	env.fog_light_color=Color("#434c50")
	env.adjustment_enabled=true
	env.adjustment_saturation=.65
	env.fog_sky_affect=.085
	env.volumetric_fog_sky_affect=.11
	var twilight := ProceduralSkyMaterial.new()
	twilight.sky_top_color = Color(.06,.11,.19)
	twilight.sky_horizon_color = Color(.14,.23,.34)
	twilight.ground_horizon_color = twilight.sky_horizon_color
	twilight.ground_curve = 1.3
	twilight.ground_energy_multiplier = 1.4
	twilight.ground_bottom_color = Color(.04,.07,.11)
	twilight.sky_energy_multiplier = .85
	twilight.sun_angle_max = 0.
	lights.moonlight.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	env.sky = Sky.new()
	# The visible sky is analytical. This small cubemap stores only its
	# low-frequency indirect radiance; the room retains its native box probe.
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky.sky_material = twilight
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.
	lights.get_node("RoomReflectionProbe").size=Vector3(25,10,25)

func _channel_wisps() -> void:
	# Low evaporative wisps nucleate only in the pool, inside both banks.
	var pool := GPUParticles3D.new()
	pool.name="ColdWaterWisps"
	pool.amount=12
	pool.gi_mode=GeometryInstance3D.GI_MODE_DYNAMIC
	pool.lifetime=3.8
	pool.preprocess=3.8
	pool.use_fixed_seed=true
	pool.seed=1429
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drift:=ParticleProcessMaterial.new()
	drift.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents=Vector3(.91,.035,4.45)
	drift.direction=Vector3(-.3,.06,-.52)
	drift.spread=24.
	drift.turbulence_enabled=true
	drift.turbulence_noise_strength=.24
	drift.turbulence_influence_min=.02
	drift.turbulence_influence_max=.065
	drift.initial_velocity_min=.12
	drift.initial_velocity_max=.23
	drift.gravity=Vector3.ZERO
	drift.scale_min=.62
	drift.scale_max=1.3
	var fade:=Gradient.new()
	fade.offsets=PackedFloat32Array([0.,.22,.67,1.])
	fade.colors=PackedColorArray([Color(1,1,1,0),Color(1,1,1,.23),Color(1,1,1,.14),Color(1,1,1,0)])
	var ramp:=GradientTexture1D.new()
	ramp.gradient=fade
	drift.color_ramp=ramp
	pool.process_material=drift
	var sheet:=preload("res://art_kit/media/thermal/brazier_smoke.tres").duplicate() as QuadMesh
	sheet.size=Vector2(1.05,.65)
	sheet.center_offset=Vector3(0,.09,0)
	pool.draw_pass_1=sheet
	pool.visibility_aabb=AABB(Vector3(-1.48,-.22,-5.6),Vector3(2.96,1.53,11.2))
	$WaterChannelZone.add_child(pool)
	pool.position.y=.69

func _scatter_spalls() -> void:
	var donor := Spalls.instantiate()
	var stones := donor.find_children("Spall_*","MeshInstance3D",true,false)
	# Six pieces lie in the west fall. Two nearer nave voussoirs are within
	# the strong portion of the original, finite inverse-gravity field.
	var marks := [Vector3(-5.43,0,-3.78),Vector3(-4.38,0,-3.45),Vector3(-3.55,0,-2.94),Vector3(-4.69,0,-2.51),Vector3(-5.39,0,-2.0),Vector3(-3.95,0,-1.83),Vector3(-2.72,0,-6.30),Vector3(.94,0,-6.89)]
	for i in marks.size():
		var source: MeshInstance3D=stones[[0,1,0,2,1,0,1,0][i]]
		var size := [1.76,1.93,1.62,2.36,1.68,1.53,1.52,1.34][i] as float
		var rock := RigidBody3D.new()
		rock.name="Spall%d"%(i+1)
		var id := "stone/%d"%i
		rock.set_meta("world_id",id)
		rock.mass=16.+i*2.5
		rock.contact_monitor=true
		rock.max_contacts_reported=8
		rock.continuous_cd=true
		rock.angular_damp=1.6
		rock.linear_damp=.24
		$RubbleSpawnRoot.add_child(rock)
		rock.add_to_group("world_body")
		var piece:=MeshInstance3D.new()
		piece.mesh=source.mesh
		piece.gi_mode=GeometryInstance3D.GI_MODE_DYNAMIC
		piece.material_override=Stone
		rock.add_child(piece)
		var center := piece.mesh.get_aabb().get_center()
		piece.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),-center*size)
		var hull := piece.mesh.create_convex_shape()
		hull.points=piece.transform*hull.points
		var collision:=CollisionShape3D.new()
		collision.shape=hull
		rock.add_child(collision)
		rock.rotation.y=i*2.399
		rock.position=marks[i]+Vector3.UP*(piece.mesh.get_aabb().size.y*size*.5+.013)
		var rec=world.ledger.create_world(id,"courtyard",rock)
		if not gate_preview_enabled:
			# This single collider remains in body-local coordinates. Measure once
			# using the same bounds the cascade would query on first contact.
			var extent := hull.get_debug_mesh().get_aabb().size
			rec.geometry.comminution_span_m = extent[extent.max_axis_index()]
		rec.components.medium_profile="rock"
		world.ledger.issue_lot(id,id+"/lot","rock",roundi(rock.mass*1.e6))
		rocks.append(rock)
	donor.free()

func _update_view(delta := 0.0) -> void:
	var home_pitch := home_pitch_degrees
	var amount := 0.0
	var focus := CAMERA_HOME
	var destination_fov := 30.0
	if gate_preview_enabled:
		amount = clampf((home_pitch - float(lens._pitch)) / maxf(home_pitch - 35.0, 0.1), 0.0, 1.0)
		focus = GATE_PREVIEW_FOCUS - HOME_FOCUS
		destination_fov = GATE_PREVIEW_FOV
	else:
		if not is_equal_approx(lens._pitch, home_pitch):
			lens._set_pitch(home_pitch)
		var desired := Vector3.ZERO
		if stage.spec and not stage._ending and stage.spec.has_capability("field"):
			desired = _field_camera_translation(stage.aim_ground)
		_field_camera_offset = _field_camera_offset.move_toward(desired, delta * 9.)
	if playable_mode and delta > 0.0:
		if amount > 0.0 or stage._follow_omen:
			_play_camera_offset = _play_camera_offset.move_toward(Vector3.ZERO, delta * 14.0)
		elif mage.get_real_velocity().slide(Vector3.UP).length() > 0.05:
			var foot: Vector3 = mage.global_position
			var offset := Vector3(foot.x-clampf(foot.x,-5.0,4.8),0.0,foot.z-clampf(foot.z,-6.2,3.3))
			_play_camera_offset = _play_camera_offset.move_toward(offset, delta * 9.0)
	var camera_position := (CAMERA_HOME + _play_camera_offset + _field_camera_offset).lerp(focus, amount)
	if not lens.position.is_equal_approx(camera_position):
		lens.position = camera_position
	var fov := lerpf(30.0,destination_fov,amount)
	if not is_equal_approx(lens.camera.fov, fov):
		lens.camera.fov = fov
	var view:Basis=lens.camera.global_basis.orthonormalized()
	if not view.is_equal_approx(dust_basis):
		dust_basis=view
		$VaultDust.global_basis=view
		$VaultDust.size=2.*(Vector3((view.x*DUST_RADII).length(),(view.y*DUST_RADII).length(),(view.z*DUST_RADII).length())+Vector3.ONE*.16)
	var environment: Environment = lights.world_environment.environment
	var saturation := .94 if lights.spell_light.visible else .65
	if not is_equal_approx(environment.adjustment_saturation, saturation):
		environment.adjustment_saturation = saturation
	if is_equal_approx(wind_weight,amount):return
	wind_weight=amount
	for burner in $Braziers.get_children():
		burner.set_wind_bias(burner.to_local(stage.center).normalized()*amount*.64)

func _field_camera_translation(aim: Vector3) -> Vector3:
	var base := global_transform * Transform3D(Basis.IDENTITY,CAMERA_HOME + _play_camera_offset)
	var eye: Transform3D = base * lens.camera.transform
	var relative := eye.affine_inverse() * aim
	var half_view := maxf(0., -relative.z * tan(deg_to_rad(15.)))
	var up := eye.basis.y.slide(Vector3.UP)
	if up.is_zero_approx():
		return Vector3.ZERO
	var excess := relative.y - clampf(relative.y,-half_view * .69,half_view * .69)
	return (up * excess / up.length_squared()).limit_length(2.4)


func _reflect(carrier: Node3D) -> void:
	if not is_instance_valid(reflection):
		reflection = ChannelReflection.new()
		reflection.name = "WaterEmitterReflection"
		add_child(reflection)
		reflection.bind([water], lens.camera, visible_fire)
		reflection.shared.set_shader_parameter("rectangular_pool_size_m", (water.mesh as PlaneMesh).size)
		reflection.shared.set_shader_parameter("short_wave_strength", .12)
		reflection.shared.set_shader_parameter("pool_absorption", 4.0)
		reflection.shared.set_shader_parameter("pool_tint", Color("#092028"))
	_detach_reflection()
	if is_instance_valid(carrier):
		reflection.add_emitters(_meshes(carrier))
		reflected_carrier = carrier
		reflection.has_spell = true
		carrier.tree_exiting.connect(_detach_reflection, CONNECT_ONE_SHOT)
	reflection.radiance_age = 1.0


func start_spell(id: StringName = &"", aim: Vector3 = Vector3.INF, held := false) -> bool:
	var selected := id if id != &"" else StringName(preview_recipe)
	if selected not in RECIPES:
		return false
	var path := RECIPE_DIR + ("v0_4/" if selected not in [&"f03",&"b1",&"j08",&"t3"] else "") + String(selected) + ".tres"
	if not ResourceLoader.exists(path, "Resource"):
		return false
	var next: Spec = _prepared_recipes.get(path)
	if not next: next = load(path) as Spec
	if not _cast(next, aim, held):
		return false
	preview_recipe = String(selected)
	return true


func cast_dsl(recipe_path: String, aim: Vector3) -> bool:
	return cast_legacy_dsl([recipe_path], aim)


## The old slice can stage independent catalog recipes together. Providers and
## their allowances stay with the encounter, outside the presentation Resource.
func cast_legacy_dsl(recipe_paths: PackedStringArray, aim: Vector3) -> bool:
	if gate_preview_enabled or not aim.is_finite() or recipe_paths.is_empty():
		return false
	var combined: Spec
	var steps: Array[Dictionary] = []
	for path in recipe_paths:
		if not FileAccess.file_exists(path):
			return false
		var document = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not document is Dictionary:
			return false
		var quote := DSL.legacy_catalog_quote(document)
		if quote.is_empty():
			return false
		var presentation := DSL.compile_legacy_preview(document)
		if not presentation or (recipe_paths.size() > 1 and presentation.sustain_mode == "charge_release"):
			return false
		var providers: Array[Dictionary] = law.legacy_dsl_steps(presentation, document.scale, quote)
		if providers.is_empty():
			return false
		if not combined:
			combined = presentation
		else:
			var first := combined.operations.size()
			if not combined.append_presentation(presentation):
				return false
			var ids := presentation.operations.map(func(step): return step.id)
			for provider in providers:
				var index := ids.find(provider.id)
				if index < 0 or steps.any(func(step): return step.kind == provider.kind):
					return false
				provider.id = combined.operations[first + index].id
		steps.append_array(providers)
	return _cast(combined, aim, false, steps)


func cast_presentation(presentation: Spec, aim: Vector3) -> bool:
	return not gate_preview_enabled and aim.is_finite() and _cast(presentation, aim)


func _cast(next: Spec, aim: Vector3, held := false, legacy_steps: Array[Dictionary] = []) -> bool:
	if not next or not next.valid() or stage.spec or mage._action != &"":
		return false
	var foot: Vector3 = mage.global_position
	var point: Vector3 = aim if aim.is_finite() else knight.global_position
	point.y = 0.0
	var origin := Vector3(foot.x, 0.0, foot.z)
	var locus := point
	var config := next.resolved_atoms()
	for atom in config.carrier_atoms:
		if float(atom.hover_height_m) > 0.0 and atom.renderer == "core":
			locus = point + Vector3.UP * float(atom.hover_height_m)
			break
	# The frozen capture runner supplies its named preview without an aim.
	# This is the sole route to its authored sky marker and caster-side disc.
	if gate_preview_enabled and not aim.is_finite() and next.has_capability("field"):
		locus = eclipse_origin
		point = Vector3(locus.x,0.0,locus.z)
	elif gate_preview_enabled and not aim.is_finite() and next.has_capability("front"):
		locus = origin + (point-origin).normalized() * 3.1
	var cast_direction := (point-origin).normalized()
	if cast_direction.is_zero_approx():
		cast_direction = mage.facing
	if not gate_preview_enabled and next.sustain_mode != "instant":
		if not mage.begin_channel(point):
			return false
		law.arm(next, legacy_steps)
		if not stage.begin_channel(next, origin, cast_direction, point, true):
			law.interrupt()
			mage.interrupt_channel()
			return false
		recipe = next
		heading = cast_direction
		_charge_release_requested = next.sustain_mode == "charge_release" and not held
		if next.has_capability("compression_field") or next.has_capability("gravity_counteract"):
			law.arsenal.open(next)
		return true
	# The frozen Stage 2A capture runner samples the original tier-two timeline.
	if not mage.begin_cast(point, 2 if _legacy_capture else next.tier):
		return false
	if not stage.begin(next, origin, cast_direction, locus, point):
		_stop_instant_cast()
		return false
	recipe = next
	heading = cast_direction
	if not gate_preview_enabled:
		law.arm(next, legacy_steps)
	return true


func channel_live() -> bool:
	return stage.channel_status().open and mage._action == &"channel_loop"


func end_channel(reason := "released") -> void:
	if not channel_live():
		return
	_channel_key = 0
	_channel_mouse = false
	if recipe.sustain_mode == "charge_release" and reason in ["released", "completed"]:
		# A tap still gets a complete windup. Only the release clip submits the front.
		_charge_release_requested = true
		return
	if reason == "released" and not stage.channel_status().committed:
		reason = "interrupted"
	if reason == "interrupted":
		stage.interrupt()
	else:
		if law.arsenal.live:
			law.arsenal.end(reason)
		elif reason == "released":
			law.interrupt()
		stage.end_channel(reason)
	law.advance(0.)


func interrupt_spell() -> void:
	if channel_live():
		end_channel("interrupted")
		mage.clear_aim_point()
		return
	if mage._action == &"channel_release" and not mage.interrupt_channel():
		return
	if stage.spec:
		stage.interrupt()
	# Stop the windup clock immediately. Its future markers must not submit.
	_stop_instant_cast()
	mage.clear_aim_point()


func _stop_instant_cast() -> void:
	if mage._action in mage.CAST_TIERS.values():
		mage._action = &""
		mage.rig.play_clip(&"idle", 0.12)


func _on_channel_ended(reason: StringName) -> void:
	_charge_release_requested = false
	_channel_key = 0
	_channel_mouse = false
	if reason in [&"released", &"completed", &"depleted"]:
		mage.end_channel()
	else:
		mage.interrupt_channel()


func set_playable(active: bool) -> void:
	playable_mode = active
	mage.player_controlled = active
	knight.target = mage if active and not knight_defeated else null
	if not active:
		_play_camera_offset = Vector3.ZERO
	if active:
		mage.clear_aim_point()
		if not is_instance_valid(_hud):
			_build_hud()
	if is_instance_valid(_hud):
		_hud.visible = active and hud_visible


func tune_camera(pitch: float, distance: float) -> void:
	home_pitch_degrees = pitch
	lens.pitch_degrees = pitch
	lens.distance = distance
	if not stage._follow_omen:
		lens._set_pitch(pitch)
	_update_view()


func _cursor_aim(pixel: Vector2) -> Vector3:
	var camera: Camera3D = lens.camera
	var hit = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel))
	return hit if hit is Vector3 else Vector3.INF


func _input(event: InputEvent) -> void:
	if not playable_mode:
		return
	if event is InputEventKey and (event.physical_keycode == KEY_H or (event.physical_keycode == 0 and event.keycode == KEY_H)):
		if event.pressed and not event.echo and is_instance_valid(_hud):
			hud_visible = not hud_visible
			_hud.visible = hud_visible
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	if event.is_action_pressed(&"cast_primary"):
		if start_spell(&"", _cursor_aim(event.position), true) and channel_live():
			_channel_mouse = true
		get_viewport().set_input_as_handled()
	elif _channel_mouse and event.is_action_released(&"cast_primary"):
		end_channel()
		get_viewport().set_input_as_handled()


func _on_cleave(origin: Vector3, direction: Vector3) -> void:
	if not playable_mode or knight_defeated:
		return
	cleave_attempts += 1
	var offset: Vector3 = (mage.global_position - origin).slide(Vector3.UP)
	if offset.length() > 2.6 or direction.dot(offset.normalized()) < 0.60:
		return
	if mage._action == &"dodge":
		dodge_evades += 1
		return
	cleave_hits += 1
	if channel_live():
		interrupt_spell()
	mage.apply_central_impulse(offset.normalized() * CLEAVE_IMPULSE_NS)


func _on_poise_break(_point: Vector3) -> void:
	poise_breaks += 1
	if poise_breaks >= POISE_BREAK_LIMIT and not knight_defeated:
		knight_defeated = true
		knight.target = null
		_yield_after = 0.36


func _on_spell_actor_contact(point: Vector3) -> void:
	if (not knight_defeated or _yield_after > 0.0) and knight.state == &"staggered" and knight.poise <= 0.0:
		knight.trigger_poise_break(point)


func _on_front_launched(pose: Transform3D, direction: Vector3) -> void:
	var weight := 1.0 - smoothstep(0.5, 4.0, pose.origin.distance_to(mage.global_position))
	_front_wind = -direction * 1.35 * weight


func _update_spell_wind(dt: float) -> void:
	var wind := _front_wind
	_front_wind = _front_wind.move_toward(Vector3.ZERO, 3.8 * dt)
	if not gate_preview_enabled:
		var field: Node3D = law.field
		if is_instance_valid(field) and field._active:
			var offset: Vector3 = field.global_position - mage.global_position
			var radius: float = field.effect.geometry.radius_m
			var sign_weight := -1.0 if field._law.Relations.direction == "radial_out" else 1.0
			wind += offset.normalized() * (1.0 - smoothstep(0.0, radius, offset.length())) * sign_weight
		var well: Node3D = law.arsenal.well
		if is_instance_valid(well) and well.active:
			var offset: Vector3 = well.global_position - mage.global_position
			var weight := 1.0 - smoothstep(0.0, well._radius_m, offset.length())
			wind += offset.normalized() * weight * well._field_G
	mage.apply_external_wind(wind)


func _bind_spell_stage() -> void:
	stage.bind_clock(mage.rig, lights, lens)
	stage.channel_ended.connect(_on_channel_ended)
	stage.actor_contact.connect(_on_spell_actor_contact)
	stage.front_launched.connect(_on_front_launched)
	spell_audio.bind_stage(stage)


func _bind_encounter_bodies() -> void:
	world.ledger.create_world("caster", "courtyard", mage)
	world.ledger.create_world("knight", "courtyard", knight)
	world.ledger.create_world("column", "courtyard", column)


func reset_courtyard() -> void:
	interrupt_spell()
	_charge_release_requested = false
	spell_audio.clear()
	_front_wind = Vector3.ZERO
	mage.apply_external_wind(Vector3.ZERO)
	law.free()
	stage.free()
	world.free()
	world = World.new()
	add_child(world)
	_bind_encounter_bodies()
	for rock in rocks:
		if is_instance_valid(rock):
			rock.free()
	rocks.clear()
	_scatter_spalls()
	_rebuild_cast_stage()


func _rebuild_cast_stage() -> void:
	stage = SpellStage.new()
	stage.name = "SpellStage"
	for label in ["Ground", "Shapes", "Volume", "Fragments"]:
		var layer := Node3D.new()
		layer.name = label
		stage.add_child(layer)
	add_child(stage)
	stage.camera_managed = not gate_preview_enabled
	stage.gate_preview = gate_preview_enabled
	_prepare_spell_art()
	_bind_spell_stage()
	if gate_preview_enabled: stage.stone_sources.assign(rocks)
	preview_recipe = "f03"
	recipe = load(RECIPE_DIR + preview_recipe + ".tres") as Spec
	law = PreviewLaw.new() if gate_preview_enabled else (load(ENCOUNTER_LAW) as Script).new()
	add_child(law)
	law.bind(self)
	for actor in [mage, knight]:
		actor.global_position = ($MageSpawn if actor == mage else $KnightSpawn).global_position + Vector3.UP * 0.01
		actor.velocity = Vector3.ZERO
		actor._drive = Vector3.ZERO
		actor._kick = Vector3.ZERO
		actor.rig._hold_left = 0.0
		actor.rig.animation_player.speed_scale = 1.0
		actor.rig.play_clip(&"idle")
	heading = (knight.global_position - mage.global_position).slide(Vector3.UP).normalized()
	mage.look_at(mage.global_position + heading)
	mage.facing = heading
	mage._action = &""
	mage.clear_aim_point()
	knight.look_at(knight.global_position - heading)
	knight.poise = knight.max_poise
	knight._set_state(&"idle")
	knight_defeated = false
	poise_breaks = 0
	_yield_after = -1.0
	cleave_hits = 0
	cleave_attempts = 0
	dodge_evades = 0
	reached_exit = false
	_play_camera_offset = Vector3.ZERO
	_field_camera_offset = Vector3.ZERO
	lens.set_omen_active(false, 0.0)
	lens._set_pitch(home_pitch_degrees)
	lens.camera.v_offset = 0.0
	water.show()
	_reflect(null)
	set_playable(playable_mode)
	_update_view()


func _unhandled_key_input(event: InputEvent) -> void:
	if not playable_mode or not event is InputEventKey or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if not event.pressed:
		if _channel_key != 0 and _channel_key == code:
			end_channel()
			get_viewport().set_input_as_handled()
		return
	match code:
		KEY_ESCAPE: interrupt_spell()
		KEY_R: reset_courtyard.call_deferred()
		KEY_P:
			toggle_test_screen()
		KEY_E:
			if not gate_preview_enabled:
				law.arsenal.light_push(_cursor_aim(get_viewport().get_mouse_position()))
		_:
			if code < KEY_1 or code > KEY_8:
				return
			var id: StringName = ARSENAL[code - KEY_1]
			preview_recipe = String(id)
			if start_spell(id, _cursor_aim(get_viewport().get_mouse_position()), true) and channel_live():
				_channel_key = code
	get_viewport().set_input_as_handled()


func toggle_test_screen() -> bool:
	return not gate_preview_enabled and law.arsenal.set_screen_enabled(not law.arsenal.screen_enabled)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "EncounterHUD"
	add_child(_hud)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#111e24e8")
	style.border_color = Color("#56686d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override(&"panel", style)
	_hud.add_child(panel)
	var labels := VBoxContainer.new()
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(labels)
	_hud_status = Label.new()
	_hud_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(_hud_status)
	var keys := Label.new()
	keys.text = "1 弧刃  2 牵石  3 冰桥  4 引力  5 熔岩炉  6 失重  7 超重  8 风撬\nWASD 移动 · 空格 翻滚 · 长按 4–7 / 右键维持 · E 轻推 · P 目标盾 · Esc 中断 · R 重置 · H 隐藏"
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys.add_theme_font_size_override(&"font_size", 14)
	labels.add_child(keys)


func _watch_shadow_light(node: Node) -> void:
	if node is Light3D and node != lights.moonlight and node.get_viewport()==get_viewport():
		shadow_lights.append(node)
		node.tree_exiting.connect(func(): shadow_lights.erase(node), CONNECT_ONE_SHOT)

func _physics_process(dt: float) -> void:
	if not is_node_ready() or capture_hold:return
	var fixed_moon: bool = lights.moonlight.global_basis.z.is_equal_approx(moon_batches.moon_direction)
	for light in shadow_lights:
		if light.shadow_enabled and light.is_visible_in_tree():
			fixed_moon = false
			break
	moon_batches.set_active(fixed_moon)
	moon_batches.update_fixtures()
	var eye := get_viewport().get_camera_3d()
	moon_batches.update_receivers(eye, lights.moonlight)
	moon_batches.set_interior(fixed_moon and eye != null and moon_batches.EYE_REGION.has_point(eye.global_position))
	# Submit any newly committed hold before its providers are advanced.
	stage.advance(dt)
	law.advance(dt)
	if not gate_preview_enabled:
		law.arsenal.advance(dt)
	if channel_live():
		if stage.age + .000001 >= recipe.max_channel_s:
			end_channel("completed")
		if _charge_release_requested and stage.age + .000001 >= recipe.min_commit_s:
			mage.end_channel()
			_charge_release_requested = false
	_update_spell_wind(dt)
	if water.visible and is_instance_valid(stage.carrier) and stage.carrier!=reflected_carrier \
			and (is_instance_valid(stage.sweep_wash) or not stage.atom_for("core").is_empty()):
		_reflect(stage.carrier)
	if is_instance_valid(reflection):
		if not water.visible:
			reflection.process_mode = Node.PROCESS_MODE_DISABLED
			reflection.reflected_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif reflection.process_mode == Node.PROCESS_MODE_DISABLED:
			reflection.process_mode = Node.PROCESS_MODE_INHERIT
			reflection.radiance_age = 1.0
	if lights.spell_light.visible and stage._owns_light and spell_light_scale != 1.0:
		lights.spell_light.light_energy = lights._spell_energy * spell_light_scale
	if _yield_after > 0.0:
		_yield_after -= dt
		if _yield_after <= 0.0:
			knight.rig.animation_player.pause()
	if playable_mode:
		if not reached_exit and absf(mage.global_position.x) < 1.9 and mage.global_position.z <= NORTH_EXIT_Z + 0.25:
			reached_exit = true
		if is_instance_valid(_hud):
			_hud.visible = hud_visible
			var condition := "已让步" if knight_defeated else str(knight.state)
			var slot := ARSENAL.find(StringName(preview_recipe))
			var ritual: String = ARSENAL_LABELS[slot] if slot >= 0 else preview_recipe.to_upper()
			if not gate_preview_enabled:
				ritual += "  ·  魔力 %.1f%%" % (100. * law.arsenal.mana.available_micro / law.arsenal.MANA_MICRO)
			if not gate_preview_enabled and law.arsenal.screen_enabled:
				ritual += "  ·  目标盾已开"
			if channel_live():
				ritual += "  ·  维持中 %.1f 秒" % stage.age
			_hud_status.text = "%s  ·  石甲骑士 %s  韧性 %d/%d  破势 %d/%d%s" % [
				ritual, condition, roundi(knight.poise), roundi(knight.max_poise), poise_breaks, POISE_BREAK_LIMIT,
				"  ·  已抵达北侧祭坛" if reached_exit else ""]
	_update_view(dt)

func _detach_reflection() -> void:
	if not is_instance_valid(reflection) or not is_instance_valid(reflected_carrier): return
	if reflected_carrier.tree_exiting.is_connected(_detach_reflection):
		reflected_carrier.tree_exiting.disconnect(_detach_reflection)
	for source: MeshInstance3D in reflection.drawings.keys():
		if reflected_carrier.is_ancestor_of(source) or source == reflected_carrier:
			reflection.drawings[source].queue_free()
			reflection.drawings.erase(source)
			reflection.parameters.erase(source)
	reflected_carrier = null
	reflection.has_spell = false

# The emitter target contains only the image seen through the channel. Clip
# draws outside its projected aperture, including the water shader's maximum
# UV distortion. The main eye and the native room probe are unaffected.
class ChannelReflection extends Reflection:
	var has_spell := false
	var radiance_age := 1.
	var last_eye := Transform3D()
	var last_fov := 0.
	var emitter_window := Vector4()

	func _process(delta: float) -> void:
		if not is_instance_valid(source_eye):
			return
		radiance_age += delta
		var surface := plane as MeshInstance3D
		if not is_instance_valid(surface) or not surface.is_visible_in_tree():
			return
		var aperture := projected_box(source_eye, surface.global_transform * surface.get_aabb())
		if aperture.has_area() and not aperture.intersects(source_eye.get_viewport().get_visible_rect().grow(2.0)):
			return
		var moving := not last_eye.is_equal_approx(source_eye.global_transform) or not is_equal_approx(last_fov,source_eye.fov)
		# Keep reflection alignment on camera motion. At a fixed eye the
		# independent water normals still animate every display frame.
		var period := 1. / 30. if has_spell else 1. / 24.
		if not moving and radiance_age < period:
			return
		radiance_age = fmod(radiance_age,period)
		last_eye = source_eye.global_transform
		last_fov = source_eye.fov
		sync_camera()
		reflected_view.render_target_update_mode = SubViewport.UPDATE_ONCE

	# A point on the reflecting plane projects at (1-u, v) in the mirrored
	# camera. Keep all rays the receiver can sample, including wave distortion.
	# Rasterize directly at the original quarter-resolution texel density.
	func configure_projection(target_size: Vector2i) -> void:
		var full := Vector2i((Vector2(target_size) * .75).round()).max(Vector2i(1,1))
		var rect := Rect2(Vector2.ZERO, Vector2.ONE)
		var surface := plane as MeshInstance3D
		var bounds := projected_box(source_eye, surface.global_transform * surface.get_aabb())
		if bounds.has_area():
			var extent := source_eye.get_viewport().get_visible_rect().size
			var slope := sqrt(2.) * (.48 + float(shared.get_shader_parameter("short_wave_strength")))
			var bend := .13 * sqrt(2. - 2./sqrt(1. + slope*slope))
			var safe := bounds.grow(extent.y * bend + 4.0).intersection(Rect2(Vector2.ZERO, extent))
			if safe.has_area():
				rect = Rect2(Vector2(1. - safe.end.x/extent.x, safe.position.y/extent.y), safe.size/extent)
		var lo := Vector2i((rect.position * Vector2(full)).floor())
		var hi := Vector2i((rect.end * Vector2(full)).ceil())
		var size := (hi-lo).max(Vector2i.ONE)
		if reflected_view.size != size:
			reflected_view.size = size
		var mid := (Vector2(lo) + .5 * Vector2(size)) / Vector2(full)
		var height := 2. * source_eye.near * tan(deg_to_rad(source_eye.fov)*.5)
		var offset := Vector2((mid.x-.5) * float(full.x)/full.y, .5-mid.y) * height
		reflected_eye.set_frustum(height * float(size.y)/full.y, offset, source_eye.near, source_eye.far)
		var window := Vector4(float(lo.x)/full.x, float(lo.y)/full.y,
			float(size.x)/full.x, float(size.y)/full.y)
		if window != emitter_window:
			shared.set_shader_parameter("emitter_window", window)
			emitter_window = window

	func projected_box(eye: Camera3D, box: AABB) -> Rect2:
		var rect := Rect2()
		for i in 8:
			var p := box.get_endpoint(i)
			if eye.is_position_behind(p):
				return Rect2()
			var screen := eye.unproject_position(p)
			rect = Rect2(screen, Vector2.ZERO) if i == 0 else rect.expand(screen)
		return rect

	func sync_camera() -> void:
		super.sync_camera()
		# The mirror frustum already covers the receiver and all displaced
		# samples. Native bounds include the donor's extra cull margin.
		for source: MeshInstance3D in drawings:
			var mirrored: MeshInstance3D = drawings[source]
			if not mirrored.visible:
				continue
			for i in source.get_blend_shape_count():
				var weight := source.get_blend_shape_value(i)
				if mirrored.get_blend_shape_value(i) != weight:
					mirrored.set_blend_shape_value(i, weight)
