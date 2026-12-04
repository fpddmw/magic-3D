class_name IceFracturePoolV2
extends Node3D
## Pre-warmed zero-runtime-node-allocation pool for GS1 Ice v2:
##   - Hosts IceNaturalCleaverV2 (100% real-time stress-plane mesh cleaving, ZERO preset seams!)
##   - Pre-warmed Jolt RigidBody3D slots receiving exact complementary cleaved ArrayMeshes (C10)
##   - NO static D08_ice_cavity_rim_v2.glb octagon mounting & NO uniform circle prefab scatter!
##   - Pre-warmed D06 3D crystal flake GPU bursts + Sonniss layered audio voices

const SHARD_POOL_SIZE: int = 24
const FLAKE_POOL_SIZE: int = 8
const AUDIO_POOL_SIZE: int = 8

var cleaver: IceNaturalCleaverV2
var mass_field_ref: Node = null
var _bob_ripple_tick: int = 0

var shard_bodies: Array[RigidBody3D] = []
var shard_meshes: Array[MeshInstance3D] = []
var shard_boxes: Array[BoxShape3D] = []
var shard_shapes: Array[CollisionShape3D] = []
var shard_lease_gen := PackedInt32Array()
var shard_buoyant := PackedByteArray()
var shard_float_vel := PackedVector3Array()
var shard_float_ang := PackedVector3Array()
var _shard_cursor: int = 0

var flake_emitters: Array[GPUParticles3D] = []
var _flake_cursor: int = 0

var audio_players: Array[AudioStreamPlayer3D] = []
var _audio_cursor: int = 0

var mat_ext_pool: ShaderMaterial
var mat_frac_pool: ShaderMaterial
var flake_draw_mesh: Mesh

var sfx_shatter: AudioStream
var sfx_scrape: AudioStream
var sfx_impact: AudioStream
var sfx_splash: AudioStream


func warmup_pool(frost_tex: Texture2D, normal_tex: Texture2D) -> void:
	var solid_shader: Shader = load("res://art_kit/atoms_v2/ice/shaders/ice_solid_v2.gdshader")
	mat_ext_pool = ShaderMaterial.new()
	mat_ext_pool.shader = solid_shader
	mat_ext_pool.set_shader_parameter("frost_fissure_tex", frost_tex)
	mat_ext_pool.set_shader_parameter("facet_normal_tex", normal_tex)
	mat_ext_pool.set_shader_parameter("is_fracture_slot", false)
	mat_ext_pool.set_shader_parameter("growth_mode", 0)

	mat_frac_pool = ShaderMaterial.new()
	mat_frac_pool.shader = solid_shader
	mat_frac_pool.set_shader_parameter("frost_fissure_tex", frost_tex)
	mat_frac_pool.set_shader_parameter("facet_normal_tex", normal_tex)
	mat_frac_pool.set_shader_parameter("is_fracture_slot", true)
	mat_frac_pool.set_shader_parameter("growth_mode", 0)

	sfx_shatter = load("res://art_kit/media/ice/audio/ice_shatter.wav")
	sfx_scrape = load("res://art_kit/media/ice/audio/ice_scrape.wav")
	sfx_impact = load("res://art_kit/media/ice/audio/ice_impact.wav")
	sfx_splash = load("res://art_kit/media/water/audio/drop.wav")

	# Warm up IceNaturalCleaverV2 with source A01.a & A01.b triangle soups (zero runtime file loads!)
	var lance_ps: PackedScene = load("res://art_kit/atoms_v2/ice/meshes/A01a_cast_ice_lance_v2.glb")
	var l_root := lance_ps.instantiate()
	var l_mesh: Mesh = null
	for c in l_root.find_children("*", "MeshInstance3D", true, false):
		l_mesh = (c as MeshInstance3D).mesh
		break
	l_root.free()

	var crest_ps: PackedScene = load("res://art_kit/atoms_v2/ice/meshes/A01b_ground_ice_crest_v2.glb")
	var c_root := crest_ps.instantiate()
	var c_mesh: Mesh = null
	for c in c_root.find_children("*", "MeshInstance3D", true, false):
		c_mesh = (c as MeshInstance3D).mesh
		break
	c_root.free()

	cleaver = IceNaturalCleaverV2.new()
	cleaver.warmup_sources(l_mesh, c_mesh)
	# Pre-warm Metal ArrayMesh RID allocator once at startup so first runtime cleave has zero cold spike!
	cleaver.cleave_lance_on_impact(0.85, Transform3D.IDENTITY, Vector3.BACK, 42, mat_ext_pool, mat_frac_pool)

	# 1. Pre-warm empty RigidBody3D slots for runtime-cleaved complementary ArrayMesh shards (C10)
	shard_lease_gen.resize(SHARD_POOL_SIZE)
	shard_buoyant.resize(SHARD_POOL_SIZE)
	shard_float_vel.resize(SHARD_POOL_SIZE)
	shard_float_ang.resize(SHARD_POOL_SIZE)

	for i in range(SHARD_POOL_SIZE):
		var rb := RigidBody3D.new()
		rb.name = "C10CleavedSlot_%02d" % i
		rb.mass = 2.5
		rb.freeze = true
		rb.visible = false
		rb.collision_layer = 2
		rb.collision_mask = 1 | 2

		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.20, 0.12, 0.20)
		cs.shape = box
		cs.disabled = true
		rb.add_child(cs)

		var mi := MeshInstance3D.new()
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		rb.add_child(mi)

		add_child(rb)
		shard_bodies.append(rb)
		shard_meshes.append(mi)
		shard_boxes.append(box)
		shard_shapes.append(cs)
		shard_lease_gen[i] = 1
		shard_buoyant[i] = 0

	# 2. Pre-warm D06 3D crystal flake GPU bursts
	var flake_scene: PackedScene = load("res://art_kit/atoms_v2/ice/meshes/D06_ice_flakes_v2.glb")
	var flake_tmp := flake_scene.instantiate()
	flake_draw_mesh = null
	for child in flake_tmp.find_children("*", "MeshInstance3D", true, false):
		flake_draw_mesh = (child as MeshInstance3D).mesh
		break
	flake_tmp.free()
	if flake_draw_mesh:
		flake_draw_mesh.surface_set_material(0, mat_frac_pool)
		if flake_draw_mesh.get_surface_count() > 1:
			flake_draw_mesh.surface_set_material(1, mat_frac_pool)

	for i in range(FLAKE_POOL_SIZE):
		var gp := GPUParticles3D.new()
		gp.name = "D06FlakesSlot_%02d" % i
		gp.amount = 26
		gp.lifetime = 0.85
		gp.one_shot = true
		gp.explosiveness = 0.92
		gp.emitting = false
		gp.local_coords = false
		gp.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pm := ParticleProcessMaterial.new()
		pm.particle_flag_rotate_y = true
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.angular_velocity_min = -320.0
		pm.angular_velocity_max = 320.0
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 68.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 5.4
		pm.gravity = Vector3(0.0, -11.5, 0.0)
		pm.scale_min = 0.14
		pm.scale_max = 0.34
		pm.damping_min = 1.4
		pm.damping_max = 2.6
		gp.process_material = pm
		gp.draw_pass_1 = flake_draw_mesh
		add_child(gp)
		flake_emitters.append(gp)

	# 3. Pre-warm 3D Sonniss audio voices
	for i in range(AUDIO_POOL_SIZE):
		var ap := AudioStreamPlayer3D.new()
		ap.name = "IceAudioVoice_%02d" % i
		ap.max_distance = 26.0
		ap.unit_size = 5.5
		add_child(ap)
		audio_players.append(ap)


func bind_mass_field(mf: Node) -> void:
	mass_field_ref = mf


func _physics_process(delta: float) -> void:
	# Channel ③: Buoyant C10 ice shards hydrostatics, bobbing concentric ripples, E13 wind drift & wall/ice-edge rebound!
	_bob_ripple_tick = (_bob_ripple_tick + 1) & 1
	var damp := 1.0 - minf(delta * 3.4, 0.30)
	var wind_xz := Vector2.ZERO
	if is_instance_valid(mass_field_ref) and mass_field_ref.has_method("get_effective_wind_xz"):
		wind_xz = mass_field_ref.get_effective_wind_xz()

	for i in range(shard_buoyant.size()):
		var rb := shard_bodies[i]
		if not rb.visible:
			continue

		# Convert airborne C10 shards from A01.a / A01.b that plunge into open canal water into buoyant floating ice!
		if shard_buoyant[i] == 0:
			var p_air := rb.global_position
			if p_air.x > 0.24 and p_air.x < 2.96 and absf(p_air.z) < 5.44 and p_air.y <= -0.015:
				var p_xz := Vector2(p_air.x, p_air.z)
				var blocked_by_ice := false
				if is_instance_valid(mass_field_ref) and mass_field_ref.has_method("is_point_solid_ice"):
					blocked_by_ice = mass_field_ref.is_point_solid_ice(p_xz)
				if not blocked_by_ice:
					var fall_v := rb.linear_velocity
					var fall_ang := rb.angular_velocity
					rb.freeze = true
					rb.collision_layer = 0
					rb.collision_mask = 0
					shard_shapes[i].disabled = true
					shard_buoyant[i] = 1
					shard_float_vel[i] = Vector3(fall_v.x * 0.25, clampf(fall_v.y * 0.35, -1.2, -0.25), fall_v.z * 0.25)
					shard_float_ang[i] = fall_ang * 0.35
					rb.global_position.y = -0.025
					if is_instance_valid(mass_field_ref):
						mass_field_ref.inject_water_impulse(p_xz, 0.42, -0.95, Vector2(fall_v.x, fall_v.z) * 0.15)
					play_sfx(sfx_splash, p_air, -4.5, randf_range(0.95, 1.12))
			continue

		var v := shard_float_vel[i]
		var w := shard_float_ang[i]
		var depth := -0.005 - rb.global_position.y
		v.y += depth * 56.0 * delta

		# Active E13 wind pushes floating C10 floes smoothly downwind!
		if wind_xz.length_squared() > 0.01:
			v.x += (wind_xz.x * 0.065 - v.x * 0.85) * delta * 2.2
			v.z += (wind_xz.y * 0.065 - v.z * 0.85) * delta * 2.2
			w.x += wind_xz.y * 0.08 * delta
			w.z -= wind_xz.x * 0.08 * delta

		v.x *= damp
		v.y *= (1.0 - minf(delta * 2.6, 0.25))
		v.z *= damp
		w *= damp

		var cur_pos := rb.global_position
		var next_pos := cur_pos + v * delta

		# Collide & rebound cleanly against canal stone curbs (0.28..2.92, -5.40..5.40) and intact solid ice rims!
		if next_pos.x < 0.28:
			next_pos.x = 0.28; v.x = absf(v.x) * 0.42
		elif next_pos.x > 2.92:
			next_pos.x = 2.92; v.x = -absf(v.x) * 0.42
		if next_pos.z < -5.40:
			next_pos.z = -5.40; v.z = absf(v.z) * 0.42
		elif next_pos.z > 5.40:
			next_pos.z = 5.40; v.z = -absf(v.z) * 0.42

		if is_instance_valid(mass_field_ref) and mass_field_ref.has_method("is_point_solid_ice"):
			var probe_xz := Vector2(next_pos.x, next_pos.z) + Vector2(v.x, v.z).normalized() * 0.14
			if (v.x * v.x + v.z * v.z) > 0.0004 and mass_field_ref.is_point_solid_ice(probe_xz):
				next_pos.x = cur_pos.x
				next_pos.z = cur_pos.z
				v.x = -v.x * 0.35
				v.z = -v.z * 0.35

		# Emit gentle concentric bobbing/drift ripples into the 2D shallow-water field!
		if _bob_ripple_tick == (i & 1) and is_instance_valid(mass_field_ref):
			var bob_strength := absf(v.y) * 0.55 + sqrt(v.x * v.x + v.z * v.z) * 0.38
			if bob_strength > 0.025:
				mass_field_ref.inject_water_impulse(
					Vector2(next_pos.x, next_pos.z),
					0.24,
					clampf(v.y * 0.48, -0.32, 0.32),
					Vector2(v.x, v.z)
				)

		shard_float_vel[i] = v
		shard_float_ang[i] = w
		rb.global_position = next_pos
		var w_len := w.length()
		if w_len > 0.005:
			rb.global_basis = (Basis(w / w_len, w_len * delta) * rb.global_basis).orthonormalized()


func set_debug_view_mode(mode: int) -> void:
	if mat_ext_pool:
		mat_ext_pool.set_shader_parameter("debug_view_mode", mode)
	if mat_frac_pool:
		mat_frac_pool.set_shader_parameter("debug_view_mode", mode)


func clear_all_active() -> void:
	for i in range(SHARD_POOL_SIZE):
		shard_bodies[i].freeze = true
		shard_bodies[i].visible = false
		shard_shapes[i].disabled = true
		shard_buoyant[i] = 0
		shard_lease_gen[i] += 1
	for f in flake_emitters:
		f.emitting = false


## Mount exact runtime-cleaved complementary ArrayMesh shards into pre-warmed RigidBody3D slots!
func mount_cleaved_shards(
	shards: Array[Dictionary],
	fx_origin: Vector3,
	fx_normal: Vector3,
	water_splash: bool = false
) -> void:
	for item in shards:
		var slot := _shard_cursor
		_shard_cursor = (_shard_cursor + 1) % SHARD_POOL_SIZE
		shard_lease_gen[slot] += 1

		var rb := shard_bodies[slot]
		var mi := shard_meshes[slot]
		var box := shard_boxes[slot]
		var cs := shard_shapes[slot]

		var is_buoyant := bool(item.get("buoyant", false))
		rb.freeze = true
		rb.collision_layer = 0 if is_buoyant else 2
		rb.collision_mask = 0 if is_buoyant else 1
		rb.mass = maxf(0.12, float(item.get("mass_kg", 1.5)))
		rb.global_transform = item["transform"] as Transform3D

		mi.mesh = item["mesh"] as Mesh
		mi.position = item.get("mesh_offset", Vector3.ZERO) as Vector3
		mi.scale = Vector3.ONE

		var sz: Vector3 = item.get("aabb_size", Vector3(0.20, 0.08, 0.20))
		box.size = sz.clamp(Vector3(0.06, 0.015, 0.06), Vector3(1.10, 0.85, 1.10))
		cs.scale = Vector3.ONE
		cs.disabled = is_buoyant

		var lin_v := item.get("linear_velocity", Vector3(0.0, 2.5, 0.0)) as Vector3
		var ang_v := item.get("angular_velocity", Vector3.ZERO) as Vector3
		shard_buoyant[slot] = 1 if is_buoyant else 0
		rb.visible = true
		if is_buoyant:
			shard_float_vel[slot] = lin_v + Vector3(0.0, -0.36, 0.0)
			shard_float_ang[slot] = ang_v
			if is_instance_valid(mass_field_ref):
				mass_field_ref.inject_water_impulse(
					Vector2(rb.global_position.x, rb.global_position.z),
					0.30,
					-0.52,
					Vector2(lin_v.x, lin_v.z)
				)
		else:
			rb.freeze = false
			rb.linear_velocity = lin_v
			rb.angular_velocity = ang_v

	trigger_d06_flakes(fx_origin + Vector3(0.0, 0.06, 0.0), fx_normal, true)
	play_sfx(sfx_shatter, fx_origin, 0.0, randf_range(0.94, 1.06))
	if water_splash:
		play_sfx(sfx_splash, fx_origin, -2.0, randf_range(0.90, 1.05))


func get_active_shards_centroid(fallback: Vector3) -> Vector3:
	var sum_p := Vector3.ZERO
	var cnt: int = 0
	for rb in shard_bodies:
		if rb.visible:
			sum_p += rb.global_position
			cnt += 1
	return (sum_p / float(cnt)) if cnt > 0 else fallback


## Trigger atom.D06 crystal flakes: heavy=true for C10 shatter, heavy=false for G03 low-load graze!
func trigger_d06_flakes(origin: Vector3, normal_dir: Vector3, heavy: bool) -> void:
	if flake_emitters.is_empty():
		return
	var gp := flake_emitters[_flake_cursor]
	_flake_cursor = (_flake_cursor + 1) % FLAKE_POOL_SIZE
	gp.global_position = origin
	var pm := gp.process_material as ParticleProcessMaterial
	if pm:
		pm.direction = (normal_dir + Vector3(0.0, 0.45, 0.0)).normalized()
		pm.initial_velocity_min = 2.0 if heavy else 0.8
		pm.initial_velocity_max = 5.2 if heavy else 1.9
		pm.scale_min = 0.14 if heavy else 0.10
		pm.scale_max = 0.34 if heavy else 0.22
	gp.restart()
	gp.emitting = true
	if not heavy:
		play_sfx(sfx_scrape, origin, -3.5, randf_range(1.02, 1.15))


func play_sfx(stream: AudioStream, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if stream == null or audio_players.is_empty():
		return
	var ap := audio_players[_audio_cursor]
	_audio_cursor = (_audio_cursor + 1) % AUDIO_POOL_SIZE
	ap.stop()
	ap.stream = stream
	ap.global_position = pos
	ap.volume_db = vol_db
	ap.pitch_scale = pitch
	ap.play()
