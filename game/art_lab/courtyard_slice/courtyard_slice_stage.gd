extends Node3D
## Assembly and preview ports. The shared animation clock and funded effects own the action.
const Batch = preload("res://art_kit/architecture/baked_masonry.gd")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const World = preload("res://world_law/hall_world.gd")
const SpellStage = preload("res://art_kit/stage/spell_stage.gd")
const Session = preload("res://art_lab/admitted_spell_session.gd")
const Props = preload("courtyard_world_props.gd")
const Warmup = preload("courtyard_spell_warmup.gd")
const ARSENAL := [&"f03", &"b1", &"j08", &"gravity_horizon_ritual", &"molten_reactor_sun",
	&"zero_g_lift", &"heavy_g_crush", &"gale_pry_barricade"]
const ARSENAL_LABELS := ["F03 弧刃", "B1 牵石", "J08 冰桥", "T3 引力", "熔岩炉", "失重域", "超重域", "风撬"]
const ICE_ARSENAL := [&"gather_ice_sustain", &"project_ice_volley", &"raise_ice_barrier", &"thermal_warm_pulse"]
const ICE_ARSENAL_KEYS := [KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]
const ICE_ARSENAL_LABELS := ["择冰悬停", "碎冰齐射", "借水冰障", "温脉融蒸"]
const POISE_BREAK_LIMIT := 3
const CLEAVE_IMPULSE_NS := 270.0
const Reflection = preload("res://art_kit/B_media/water/water_emitter_reflection.gd")
const Member = preload("res://runtime/material_member.gd")
const MemberFlow = preload("res://world_law/capabilities/material_flow.gd")
const MemberFinish = preload("res://art_kit/B_media/rock/stone_section.tres")
var _members: Array[Member] = []
var _material_flow: MemberFlow
const Spalls = preload("res://art_kit/architecture/meshes/balustrade_rubble_kit.glb")
const Stone = preload("res://art_kit/B_media/rock/rock_stylized.tres")
const BAKE = "res://art_lab/courtyard_slice/lightmaps/courtyard_slice.lmbake"
const POOL_DIMENSIONS = Vector3(2.8,.40,11.0)
const DUST_RADII = Vector3(3.7,2.3,3.0)
const CAMERA_HOME = Vector3(-0.2, 0, -0.35)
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
var world := World.new()
var props: Props
var session: Session
var runner:
	get: return session.runner if is_instance_valid(session) else null
var column: StaticBody3D
var heading: Vector3
var rocks: Array[RigidBody3D] = []
var player: CharacterBody3D:
	get: return mage
var cast_aim := Vector3.ZERO
var reflection
var visible_fire: Array[MeshInstance3D] = []
var valid_assets := false
var dust_basis := Basis()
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
var _play_camera_offset := Vector3.ZERO
var _field_camera_offset := Vector3.ZERO
var _channel_key := 0
var _channel_mouse := false
func _ready() -> void:
	add_child(world)
	_prepare_masonry()
	_bind_lightmap()
	_light_chapel()
	moon_batches.build(masonry,lights.moonlight,lights.get_node("RoomReflectionProbe"),gi)
	_channel_wisps()
	Rig.register_character_texture_uids()
	valid_assets = _dress(mage,"mage","mage_staff",&"StaffSocket") and _dress(knight,"stone_knight","stone_greatsword",&"SwordSocket")
	assert(valid_assets, "Courtyard preview requires both production UAL1 characters and weapons")
	for actor: Node3D in [mage, knight]:
		preload("courtyard_shadow_mesh.gd").bind_actor(actor)
	mage.set_meta("world_id","caster")
	knight.set_meta("world_id","knight")
	mage.follow_light.hide()
	lights.register_actor(mage)
	heading = (knight.global_position-mage.global_position).slide(Vector3.UP).normalized()
	if not playable_mode:
		mage.set_aim_point(mage.global_position + heading*6.)
	mage.look_at(mage.global_position+heading)
	knight.look_at(knight.global_position-heading)
	_scatter_spalls()

	_mount_session()
	mage.cast_window.connect(_on_animation_beat)
	knight.cleave_requested.connect(_on_cleave)
	knight.staggered.connect(_on_poise_break)
	set_playable(playable_mode)
	# The kit's furnace preset emits HDR cinders. This quiet chapel uses the
	# same cinder mesh/material with a lower local radiance for glowing coals.
	var cinder:=preload("res://art_kit/B_media/thermal/coal_mesh.tres").duplicate(true) as PrismMesh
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
	_bind_water_reflection()
	_update_view()

func _mount_session() -> void:
	world.ledger.create_world("caster", "courtyard", mage)
	world.ledger.create_world("knight", "courtyard", knight)
	world.ledger.create_world("column", "courtyard", column)
	props = Props.new()
	props.name = "CourtyardWorldProps"
	world.add_child(props)
	props.configure(world, water, POOL_DIMENSIONS, knight)
	session = Session.new()
	world.add_child(session)
	lens.camera.make_current()
	Warmup.prepare(stage, lights, lens)
	stage.configure_surface_bounds(_compute_walkable_rects(), 0.0)
	props.bind_spell_stage(stage)
	session.mount(world, stage, props.queue, Props.MANA_ID)
	shadow_lights.clear()
	for light: Light3D in find_children("*", "Light3D", true, false):
		if light != lights.moonlight:
			shadow_lights.append(light)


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

func _compute_walkable_rects() -> Array[Vector4]:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for module: Node3D in masonry.get_children():
		if not String(module.name).begins_with("floor_flagstone"):
			continue
		for part in _meshes(module):
			var box := part.global_transform * part.get_aabb()
			if box.end.y < -0.20:
				continue
			lo = lo.min(Vector2(box.position.x, box.position.z))
			hi = hi.max(Vector2(box.end.x, box.end.z))
	if not lo.is_finite() or not hi.is_finite():
		lo = Vector2(-10.0, -10.0)
		hi = Vector2(10.0, 12.0)
	var pool_pos: Vector3 = water.get_parent_node_3d().global_position
	var px0 := pool_pos.x - POOL_DIMENSIONS.x * 0.5
	var px1 := pool_pos.x + POOL_DIMENSIONS.x * 0.5
	var pz0 := pool_pos.z - POOL_DIMENSIONS.z * 0.5
	var pz1 := pool_pos.z + POOL_DIMENSIONS.z * 0.5
	var rects: Array[Vector4] = []
	if px0 > lo.x:
		rects.append(Vector4(lo.x, lo.y, px0, hi.y))
	if hi.x > px1:
		rects.append(Vector4(px1, lo.y, hi.x, hi.y))
	if pz0 > lo.y:
		rects.append(Vector4(px0, lo.y, px1, pz0))
	if hi.y > pz1:
		rects.append(Vector4(px0, pz1, px1, hi.y))
	return rects


func _light_chapel() -> void:
	lights.moonlight.rotation=Vector3(-.964,2.635,0)
	lights.moonlight.light_bake_mode=Light3D.BAKE_DYNAMIC
	lights.moonlight.light_color=Color(.72,.87,.92)
	lights.moonlight.light_energy=1.95
	lights.moonlight.light_indirect_energy=1.10
	# The polished water Fresnel lobe is very narrow. Limit direct lunar glints;
	# its probe and the real planar fire/spell reflections still supply radiance.
	lights.moonlight.light_specular=.0012
	lights.moonlight.light_angular_distance=0.0
	lights.moonlight.shadow_blur=2.8
	lights.moonlight.light_volumetric_fog_energy=2.2
	var env:Environment=lights.world_environment.environment
	env.ambient_light_color=Color("#535c5c")
	env.ambient_light_energy=.52
	env.volumetric_fog_density=.0075
	env.volumetric_fog_emission=Color("#101315")
	env.volumetric_fog_albedo=Color("#495256")
	env.volumetric_fog_ambient_inject=.14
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
	var sheet:=preload("res://art_kit/B_media/thermal/brazier_smoke.tres").duplicate() as QuadMesh
	sheet.size=Vector2(1.05,.65)
	sheet.center_offset=Vector3(0,.09,0)
	pool.draw_pass_1=sheet
	pool.visibility_aabb=AABB(Vector3(-1.48,-.22,-5.6),Vector3(2.96,1.53,11.2))
	$WaterChannelZone.add_child(pool)
	pool.position.y=.69

func _scatter_spalls() -> void:
	_members.clear()
	_material_flow = MemberFlow.new(world.ledger) if OS.get_cmdline_user_args().has("--material-stock") else null
	var donor := Spalls.instantiate()
	var stones := donor.find_children("Spall_*","MeshInstance3D",true,false)
	# Six pieces lie in the west fall. Two nearer nave voussoirs are within
	# the strong portion of the original, finite inverse-gravity field.
	var marks := [Vector3(-5.43,0,-3.78),Vector3(-4.38,0,-3.45),Vector3(-3.55,0,-2.94),Vector3(-4.69,0,-2.51),Vector3(-5.39,0,-2.0),Vector3(-3.95,0,-1.83),Vector3(-2.72,0,-6.30),Vector3(.94,0,-6.89)]
	for i in marks.size():
		var source: MeshInstance3D=stones[[0,1,0,2,1,0,1,0][i]]
		var size := [1.76,1.93,1.62,2.36,1.68,1.53,1.52,1.34][i] as float
		var id := "stone/%d"%i
		var piece:=MeshInstance3D.new()
		piece.mesh=source.mesh
		piece.gi_mode=GeometryInstance3D.GI_MODE_DYNAMIC
		piece.material_override=Stone
		var center := piece.mesh.get_aabb().get_center()
		piece.transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),-center*size)
		var placement := Transform3D(Basis(Vector3.UP,i*2.399),
			marks[i]+Vector3.UP*(piece.mesh.get_aabb().size.y*size*.5+.013))
		# Choose an owner before constructing any legacy physics body.
		# Material stock uses the mesh's volume and its actual world pose.
		if _material_flow:
			var member := Member.new()
			world.add_child(member)
			$RubbleSpawnRoot.add_child(piece)
			piece.transform = placement*piece.transform
			if member.take(piece,_material_flow,id,"rock",MemberFinish,288.):
				_members.append(member)
			else:
				member.free()
				push_error("Rejected closed solid " + id)
			piece.free()
			continue
		var rock := RigidBody3D.new()
		rock.name="Spall%d"%(i+1)
		rock.set_meta("world_id",id)
		rock.mass=16.+i*2.5
		rock.contact_monitor=true
		rock.max_contacts_reported=8
		rock.continuous_cd=true
		rock.angular_damp=1.6
		rock.linear_damp=.24
		$RubbleSpawnRoot.add_child(rock)
		rock.add_to_group("world_body")
		rock.add_child(piece)
		var hull := piece.mesh.create_convex_shape()
		hull.points=piece.transform*hull.points
		var collision:=CollisionShape3D.new()
		collision.shape=hull
		rock.add_child(collision)
		rock.transform=placement
		var rec=world.ledger.create_world(id,"courtyard",rock)
		var extent := hull.get_debug_mesh().get_aabb().size
		rec.geometry.comminution_span_m = extent[extent.max_axis_index()]
		rec.components.medium_profile="rock"
		world.ledger.issue_lot(id,id+"/lot","rock",roundi(rock.mass*1.e6))
		rocks.append(rock)
	donor.free()
	# The first material owner drives the shared interval. Bodies still
	# keep independent lots and leases, even after a split.
	for i in range(1,_members.size()):
		if not _members[0].stock.share_motion(_members[i].stock):
			push_error("Material neighbours could not join the courtyard step")

func _update_view(delta := 0.0) -> void:
	if not is_equal_approx(lens._pitch, home_pitch_degrees):
		lens._set_pitch(home_pitch_degrees)
	var desired := Vector3.ZERO
	if stage.cast_active and not stage.readout_bus.latest(&"compression_phase").is_empty():
		desired = _field_camera_translation(cast_aim)
	_field_camera_offset = _field_camera_offset.move_toward(desired, delta * 9.0)
	if playable_mode and delta > 0.0 and mage.get_real_velocity().slide(Vector3.UP).length() > 0.05:
		var foot: Vector3 = mage.global_position
		var offset := Vector3(foot.x-clampf(foot.x,-5.0,4.8),0.0,foot.z-clampf(foot.z,-6.2,3.3))
		_play_camera_offset = _play_camera_offset.move_toward(offset, delta * 9.0)
	var camera_position := CAMERA_HOME + _play_camera_offset + _field_camera_offset
	if not lens.position.is_equal_approx(camera_position):
		lens.position = camera_position
	var view:Basis=lens.camera.global_basis.orthonormalized()
	if not view.is_equal_approx(dust_basis):
		dust_basis=view
		$VaultDust.global_basis=view
		$VaultDust.size=2.*(Vector3((view.x*DUST_RADII).length(),(view.y*DUST_RADII).length(),(view.z*DUST_RADII).length())+Vector3.ONE*.16)
	var environment: Environment = lights.world_environment.environment
	var saturation := .94 if lights.spell_light.visible else .65
	if not is_equal_approx(environment.adjustment_saturation, saturation):
		environment.adjustment_saturation = saturation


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


func _bind_water_reflection() -> void:
	var canal_surf: MeshInstance3D = stage.canal_surface(&"pool")
	if not is_instance_valid(canal_surf):
		return
	if not is_instance_valid(reflection):
		reflection = ChannelReflection.new()
		reflection.name = "WaterEmitterReflection"
		add_child(reflection)
		reflection.bind([canal_surf], lens.camera, visible_fire)
	reflection.radiance_age = 1.0


func start_spell(id: StringName = &"", aim: Vector3 = Vector3.INF, held := false) -> bool:
	var dag := session.document(preview_recipe if id.is_empty() else String(id))
	if dag.is_empty() or runner.running or mage._action != &"":
		return false
	var origin: Vector3 = mage.global_position + Vector3.UP * 1.02
	var point := aim if aim.is_finite() else default_aim(StringName(dag.id))
	var profile: Dictionary = dag.cast_profile
	var sustained: bool = profile.sustain_mode != "instant"
	var detached := []
	for piece in props.structures.values():
		detached.append(piece)
	var options := {"caster_node":mage, "detach_targets":detached, "thermal_records":props.thermal_records,
		"override_loci":{"origin":origin, "condense/anchor":origin, "well/anchor":point + Vector3.UP * 2.15,
			"reactor/anchor":point + Vector3.UP * 1.4}}
	if not session.start(dag, origin, point, options, true):
		return false
	cast_aim = point
	if sustained:
		if not mage.begin_channel(point):
			session.cancel()
			return false
		session.notify_beat(&"channel_start")
		if not held and profile.sustain_mode == "charge_release":
			session.release_when_ready(.72)
	elif not mage.begin_cast(point, int(profile.tier)):
		session.cancel()
		return false
	return true


func default_aim(id: StringName) -> Vector3:
	match id:
		&"freeze_water_surface", &"j08", &"gather_ice_sustain", &"raise_ice_barrier", &"raise_ice_pillar", &"thermal_warm_pulse":
			return water.global_position
		&"gravity_horizon_ritual", &"molten_reactor_sun", &"pure_gravity_gather": return Vector3(-4.4, 0, -2.7)
		&"zero_g_lift": return props.stock.global_position if is_instance_valid(props.stock) else Vector3(-4.15, 0.34, 5.75)
		&"gale_pry_barricade": return Vector3(-6.35, .55, 1.40)
		&"project_ice_volley", &"guided_ice_volley", &"condense_ice_lance":
			return knight.global_position + Vector3.UP
	return knight.global_position + Vector3.UP


func switch_or_start_spell(id: StringName, aim: Vector3 = Vector3.INF, held := false) -> bool:
	if channel_live():
		session.release_active_channels("handoff")
		_channel_key = 0
		_channel_mouse = false
		if is_instance_valid(runner) and runner.running:
			runner._physics_process(1.0 / 60.0)
		if mage._action in [&"channel_loop", &"channel_start", &"channel_end"]:
			mage._action = &""
	return start_spell(id, aim, held)


func cast_dsl(path: String, aim: Vector3) -> bool:
	if path.get_base_dir() + "/" != Session.DAG_DIR or path.get_extension() != "json":
		return false
	return start_spell(StringName(path.get_file().get_basename()), aim)


func _on_animation_beat(beat: StringName, _point: Vector3) -> void:
	if is_instance_valid(runner) and runner.running:
		session.notify_beat(&"commit" if beat == &"commit_release" else beat)


func channel_live() -> bool:
	return is_instance_valid(runner) and runner.running and mage._action == &"channel_loop"


func end_channel(reason := "released") -> void:
	_channel_key = 0
	_channel_mouse = false
	if channel_live():
		session.release_when_ready(0.0, "", reason)
		mage.end_channel()


func interrupt_spell() -> void:
	_channel_key = 0
	_channel_mouse = false
	if is_instance_valid(session):
		session.cancel()
	if not mage.interrupt_channel() and String(mage._action).begins_with("cast"):
		mage._action = &""
		mage.rig.play_clip(&"idle")
	mage.apply_external_wind(Vector3.ZERO)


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


func reset_courtyard() -> void:
	interrupt_spell()
	stage.free()
	world.free()
	for rock in rocks:
		if is_instance_valid(rock):
			rock.free()
	rocks.clear()
	world = World.new()
	add_child(world)
	stage = SpellStage.new()
	stage.name = "SpellStage"
	add_child(stage)
	_scatter_spalls()
	_mount_session()
	preview_recipe = "f03"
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
	water.hide()
	if is_instance_valid(reflection):
		reflection.free()
		reflection = null
	_bind_water_reflection()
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
			props.push_ballast(_cursor_aim(get_viewport().get_mouse_position()))
		_:
			var id := &""
			if code >= KEY_1 and code <= KEY_8:
				id = ARSENAL[code - KEY_1]
			else:
				var ice_slot := ICE_ARSENAL_KEYS.find(code)
				if ice_slot < 0:
					return
				id = ICE_ARSENAL[ice_slot]
			preview_recipe = String(id)
			if switch_or_start_spell(id, _cursor_aim(get_viewport().get_mouse_position()), true) and channel_live():
				_channel_key = code
	get_viewport().set_input_as_handled()


func toggle_test_screen() -> bool:
	return props.set_screen_enabled(not props.screen_enabled)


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
	keys.text = "1 弧刃  2 牵石  3 冰桥  4 引力  5 熔岩炉  6 失重  7 超重  8 风撬  9 择冰  0 碎冰  - 冰障  = 温脉\nWASD 移动 · 空格 翻滚 · 长按 3/4–7/9/- / 右键维持 · E 轻推 · P 目标盾 · Esc 中断 · R 重置 · H 隐藏"
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys.add_theme_font_size_override(&"font_size", 14)
	labels.add_child(keys)


func _physics_process(dt: float) -> void:
	if not is_node_ready() or capture_hold:return
	if _material_flow:
		if _members and not _members[0].stock.advance(dt):
			push_error("Material member lost its world binding")
			return
		for member in _members:
			if not member.skin.observe(member.stock): return
		_material_flow.receipts.drain()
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
	var was_running: bool = runner.running
	stage.light_scale = spell_light_scale
	if playable_mode and is_instance_valid(session) and is_instance_valid(session.aim_node):
		var live_aim := _cursor_aim(get_viewport().get_mouse_position())
		if live_aim.is_finite():
			session.aim_node.global_position = live_aim
			if channel_live():
				cast_aim = live_aim
				mage._cast_aim = live_aim
	session.advance(dt)
	if not runner.running and mage._action == &"channel_loop":
		mage.end_channel()
	if was_running or stage.cast_active:
		mage.apply_external_wind(stage.active_field_wind(mage.global_position))
	if is_instance_valid(reflection):
		var canal_surf: MeshInstance3D = stage.canal_surface(&"pool")
		if not is_instance_valid(canal_surf) or not canal_surf.visible:
			reflection.process_mode = Node.PROCESS_MODE_DISABLED
			reflection.reflected_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif reflection.process_mode == Node.PROCESS_MODE_DISABLED:
			reflection.process_mode = Node.PROCESS_MODE_INHERIT
			reflection.radiance_age = 1.0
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
			var ice_slot := ICE_ARSENAL.find(StringName(preview_recipe))
			var ritual: String = ARSENAL_LABELS[slot] if slot >= 0 else (ICE_ARSENAL_LABELS[ice_slot] if ice_slot >= 0 else preview_recipe.to_upper())
			ritual += "  ·  魔力 %.1f%%" % (100. * world.ledger.account(Props.MANA_ID).available_micro / Props.MANA_MICRO)
			if props.screen_enabled:
				ritual += "  ·  目标盾已开"
			if channel_live():
				ritual += "  ·  维持中 %.1f 秒" % session.elapsed
			_hud_status.text = "%s  ·  石甲骑士 %s  韧性 %d/%d  破势 %d/%d%s" % [
				ritual, condition, roundi(knight.poise), roundi(knight.max_poise), poise_breaks, POISE_BREAK_LIMIT,
				"  ·  已抵达北侧祭坛" if reached_exit else ""]
	_update_view(dt)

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
			var strength: Variant = shared.get_shader_parameter("short_wave_strength")
			var slope := sqrt(2.) * (.48 + (float(strength) if strength != null else 0.12))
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
