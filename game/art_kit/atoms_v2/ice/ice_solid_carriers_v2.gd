extends Node
## GS1 Ice v2 Solid Ice Carriers implementing IceAtomContractV2 (5-interface, zero chunk visibility toggling,
## 100% real-time stress-plane cleavage via IceNaturalCleaverV2!).
## 1. IceCrestCarrierV2: atom.A01.b + B01 + C01 + C24 + C10 + D08 (Ground-rooted erupting ice ridge)
## 2. IceLanceCarrierV2: atom.A01.a + B01 + C01 + C34.c + C09 + C10 (Airborne controlled-custody ice lance)


class IceCrestCarrierV2 extends IceAtomContractV2:
	const MAX_CREST_LENGTH_M: float = 3.45
	const MAX_CREST_HEIGHT_M: float = 1.66
	const MAX_CREST_MASS_MG: int = 165000000 # 165 kg full glacial ridge
	const CREST_FAIL_IMPULSE_NS: float = 950.0
	const MONOLITH_SLOT_COUNT: int = 28

	var base_crest_mesh: Mesh
	var mesh_inst: MeshInstance3D
	var monolith_slots: Array[MeshInstance3D] = []
	var mat_ext: ShaderMaterial
	var mat_frac: ShaderMaterial
	var static_body: StaticBody3D
	var col_shape: CollisionShape3D
	var box_shape: BoxShape3D

	var realized_length_m: float = 0.0
	var realized_height_m: float = 0.0
	var accreted_mass_mg: int = 0
	var height_cap: float = 0.0
	var water_starved: bool = false
	var cleave_count: int = 0
	var working_cleaved_soup: Dictionary = {}
	var _auto_seed_counter: int = 1007
	var stress_timer: float = 0.0
	var fracture_pool: IceFracturePoolV2

	func setup(frost_tex: Texture2D, normal_tex: Texture2D, pool: IceFracturePoolV2) -> void:
		fracture_pool = pool
		var shader: Shader = load("res://art_kit/atoms_v2/ice/shaders/ice_solid_v2.gdshader")
		mat_ext = ShaderMaterial.new()
		mat_ext.shader = shader
		mat_ext.set_shader_parameter("frost_fissure_tex", frost_tex)
		mat_ext.set_shader_parameter("facet_normal_tex", normal_tex)
		mat_ext.set_shader_parameter("is_fracture_slot", false)
		mat_ext.set_shader_parameter("growth_mode", 1)

		mat_frac = ShaderMaterial.new()
		mat_frac.shader = shader
		mat_frac.set_shader_parameter("frost_fissure_tex", frost_tex)
		mat_frac.set_shader_parameter("facet_normal_tex", normal_tex)
		mat_frac.set_shader_parameter("is_fracture_slot", true)
		mat_frac.set_shader_parameter("growth_mode", 1)

		var packed: PackedScene = load("res://art_kit/atoms_v2/ice/meshes/A01b_ground_ice_crest_v2.glb")
		var inst := packed.instantiate()
		base_crest_mesh = null
		for c in inst.find_children("*", "MeshInstance3D", true, false):
			base_crest_mesh = (c as MeshInstance3D).mesh
			break
		inst.free()

		mesh_inst = MeshInstance3D.new()
		mesh_inst.name = "A01bCrestMesh"
		mesh_inst.mesh = base_crest_mesh
		mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mesh_inst)

		for s_i in range(MONOLITH_SLOT_COUNT):
			var pmi := MeshInstance3D.new()
			pmi.name = "A01bStumpPart_%02d" % s_i
			pmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			pmi.visible = false
			add_child(pmi)
			monolith_slots.append(pmi)

		static_body = StaticBody3D.new()
		static_body.name = "A01bCoverBody"
		col_shape = CollisionShape3D.new()
		box_shape = BoxShape3D.new()
		box_shape.size = Vector3(1.15, 0.10, 0.10)
		col_shape.shape = box_shape
		col_shape.disabled = true
		static_body.add_child(col_shape)
		add_child(static_body)
		if pool:
			for rb in pool.shard_bodies:
				rb.add_collision_exception_with(static_body)
		reset_crest()

	func reset_crest() -> void:
		realized_length_m = 0.0
		realized_height_m = 0.0
		accreted_mass_mg = 0
		height_cap = 0.0
		water_starved = false
		cleave_count = 0
		working_cleaved_soup = {}
		stress_timer = 0.0
		visible = false
		col_shape.disabled = true
		if mesh_inst and base_crest_mesh:
			mesh_inst.visible = true
			mesh_inst.mesh = base_crest_mesh
			mesh_inst.set_surface_override_material(0, mat_ext)
			if base_crest_mesh.get_surface_count() > 1:
				mesh_inst.set_surface_override_material(1, mat_frac)
		for pmi in monolith_slots:
			pmi.visible = false
			pmi.mesh = null
		for m in [mat_ext, mat_frac]:
			if m:
				m.set_shader_parameter("growth_mode", 1)
		_sync_materials()

	func set_debug_view_mode(mode: int) -> void:
		for m in [mat_ext, mat_frac]:
			if m:
				m.set_shader_parameter("debug_view_mode", mode)

	func _on_bind(_context: Dictionary) -> void:
		reset_crest()
		visible = true
		active_state = &"erupting"

	func _on_sample(readout: Dictionary, dt: float) -> void:
		if stress_timer > 0.0:
			stress_timer = maxf(0.0, stress_timer - dt * 2.2)

		var growing := bool(readout.get("growing", false))
		var use_advected := bool(readout.get("advected_gather", true))
		var mass_field: IceMassFieldAuthority = readout.get("mass_field", null)

		if growing and active_state == &"erupting" and not water_starved and cleave_count == 0:
			var req_mass_mg := int(round(62000000.0 * dt)) # ~62 kg/s eruption rate
			var granted_mg := req_mass_mg
			if use_advected and mass_field != null:
				if global_position.x > -0.15:
					granted_mg = mass_field.drain_canal_for_crest(req_mass_mg, Vector2(global_position.x, global_position.z))
				else:
					granted_mg = mass_field.drain_shallow_pool_for_crest(req_mass_mg)
				if granted_mg <= 0:
					water_starved = true
					active_state = &"persisting_cover"

			if granted_mg > 0:
				var headroom := maxi(MAX_CREST_MASS_MG - accreted_mass_mg, 0)
				var added := mini(granted_mg, headroom)
				accreted_mass_mg += added
				var mass_frac := float(accreted_mass_mg) / float(MAX_CREST_MASS_MG)
				realized_length_m = clampf(pow(mass_frac, 0.72) * MAX_CREST_LENGTH_M, 0.0, MAX_CREST_LENGTH_M)
				height_cap = clampf(pow(mass_frac, 0.58) * 1.08, 0.0, 1.0)
				realized_height_m = height_cap * MAX_CREST_HEIGHT_M
				if accreted_mass_mg >= MAX_CREST_MASS_MG:
					active_state = &"persisting_cover"

		if realized_length_m > 0.18:
			col_shape.disabled = false
			var cur_h := maxf(0.25, realized_height_m)
			box_shape.size = Vector3(1.18, cur_h, realized_length_m)
			col_shape.position = Vector3(0.0, cur_h * 0.5, -realized_length_m * 0.46)
		else:
			col_shape.disabled = true

		_sync_materials()

	func _on_transition(next_mode: StringName, payload: Dictionary) -> void:
		if next_mode == &"release_channel":
			active_state = &"persisting_cover"
		elif next_mode == &"resume_channel":
			if not water_starved and cleave_count == 0 and accreted_mass_mg < MAX_CREST_MASS_MG:
				active_state = &"erupting"
		elif next_mode == &"impact_load":
			var impulse_ns := float(payload.get("impulse_ns", 0.0))
			var hit_point: Vector3 = payload.get("hit_point", global_position + Vector3(0.0, 0.95, -2.0))
			var hit_normal: Vector3 = payload.get("hit_normal", Vector3(0.22, 0.42, 0.88).normalized())
			if impulse_ns >= CREST_FAIL_IMPULSE_NS and height_cap > 0.24 and fracture_pool and fracture_pool.cleaver:
				# 100% Real-Time Multi-Plane Stress Cleavage at arbitrary hit_point (supports repeated hits!)
				active_state = &"persisting_cover"
				if working_cleaved_soup.is_empty():
					var path_r := clampf(realized_length_m / MAX_CREST_LENGTH_M, 0.0, 1.0)
					for m in [mat_ext, mat_frac]:
						m.set_shader_parameter("growth_mode", 0)
					working_cleaved_soup = fracture_pool.cleaver.realize_crest_soup(path_r, height_cap, mat_ext, mat_frac)
					mesh_inst.visible = false

				_auto_seed_counter += 7919
				var seed_val := int(payload.get("seed", Time.get_ticks_usec() + _auto_seed_counter))
				var res := fracture_pool.cleaver.cleave_crest_at_hit(
					working_cleaved_soup,
					global_transform,
					hit_point,
					hit_normal,
					seed_val,
					mat_ext,
					mat_frac
				)
				working_cleaved_soup = res["stump_soup"]
				var stump_parts: Array[Dictionary] = working_cleaved_soup["parts"]
				for s_i in range(MONOLITH_SLOT_COUNT):
					if s_i < stump_parts.size():
						monolith_slots[s_i].mesh = stump_parts[s_i].get("mesh", null) as Mesh
						monolith_slots[s_i].visible = (monolith_slots[s_i].mesh != null)
					else:
						monolith_slots[s_i].visible = false
				cleave_count += 1
				accreted_mass_mg = maxi(12000000, accreted_mass_mg - int(res.get("detached_mass_mg", 0)))
				_recompute_stump_peak_height()
				stress_timer = 0.85
				fracture_pool.mount_cleaved_shards(res["shards"], hit_point, hit_normal, false)
			elif height_cap > 0.15:
				# Sub-critical load: C24 + D11 stress whitening + light D06 ice dust (G03!)
				stress_timer = clampf(impulse_ns / CREST_FAIL_IMPULSE_NS, 0.35, 0.95)
				if fracture_pool:
					fracture_pool.trigger_d06_flakes(hit_point, hit_normal, false)
			_sync_materials()

	func _recompute_stump_peak_height() -> void:
		if working_cleaved_soup.is_empty() or not working_cleaved_soup.has("parts"):
			return
		var parts_arr: Array[Dictionary] = working_cleaved_soup["parts"]
		var max_y := 0.20
		for p in parts_arr:
			var py := (p["aabb_max"] as Vector3).y
			if py > max_y:
				max_y = py
		realized_height_m = max_y

	func _sync_materials() -> void:
		var path_ratio := clampf(realized_length_m / MAX_CREST_LENGTH_M, 0.0, 1.0)
		for m in [mat_ext, mat_frac]:
			if m:
				m.set_shader_parameter("realized_path_ratio", path_ratio)
				m.set_shader_parameter("height_envelope_cap", height_cap)
				m.set_shader_parameter("load_stress_ratio", stress_timer)
				m.set_shader_parameter("custody_sheen", 0.32 if active_state == &"erupting" else 0.0)

	func _on_capture_visual() -> Dictionary:
		return {
			"realized_length_m": snappedf(realized_length_m, 0.01),
			"realized_height_m": snappedf(realized_height_m, 0.01),
			"accreted_mass_kg": snappedf(float(accreted_mass_mg) / 1000000.0, 0.1),
			"water_starved": water_starved,
			"cleave_count": cleave_count,
		}


class IceLanceCarrierV2 extends IceAtomContractV2:
	const MAX_LANCE_MASS_MG: int = 18000000 # 18.0 kg dense crystal javelin
	const FULL_LANCE_LENGTH_M: float = 2.12
	const LAUNCH_SPEED_MPS: float = 23.5
	const SHATTER_IMPULSE_NS: float = 160.0

	var rigid_body: RigidBody3D
	var mesh_inst: MeshInstance3D
	var frost_wake: GPUParticles3D
	var wake_mat: ParticleProcessMaterial
	var col_shape: CollisionShape3D
	var box_shape: BoxShape3D
	var mat_ext: ShaderMaterial
	var mat_frac: ShaderMaterial
	var fracture_pool: IceFracturePoolV2

	var accreted_mass_mg: int = 0
	var accretion_env: float = 0.0
	var hover_anchor: Vector3 = Vector3.ZERO
	var aim_target: Vector3 = Vector3(0.0, 1.1, -4.0)
	var hover_clock: float = 0.0
	var windup_timer: float = 0.0
	var graze_only_mode: bool = false
	var flight_resolved: bool = false
	var pre_impact_speed: float = 0.0
	var next_cleave_seed: int = 514229

	signal lance_impacted(result: Dictionary)

	func setup(frost_tex: Texture2D, normal_tex: Texture2D, pool: IceFracturePoolV2) -> void:
		fracture_pool = pool
		var shader: Shader = load("res://art_kit/atoms_v2/ice/shaders/ice_solid_v2.gdshader")
		mat_ext = ShaderMaterial.new()
		mat_ext.shader = shader
		mat_ext.set_shader_parameter("frost_fissure_tex", frost_tex)
		mat_ext.set_shader_parameter("facet_normal_tex", normal_tex)
		mat_ext.set_shader_parameter("is_fracture_slot", false)
		mat_ext.set_shader_parameter("growth_mode", 2)

		mat_frac = ShaderMaterial.new()
		mat_frac.shader = shader
		mat_frac.set_shader_parameter("frost_fissure_tex", frost_tex)
		mat_frac.set_shader_parameter("facet_normal_tex", normal_tex)
		mat_frac.set_shader_parameter("is_fracture_slot", true)
		mat_frac.set_shader_parameter("growth_mode", 2)

		var packed: PackedScene = load("res://art_kit/atoms_v2/ice/meshes/A01a_cast_ice_lance_v2.glb")
		var inst := packed.instantiate()
		var lance_mesh: Mesh = null
		for c in inst.find_children("*", "MeshInstance3D", true, false):
			lance_mesh = (c as MeshInstance3D).mesh
			break
		inst.free()

		rigid_body = RigidBody3D.new()
		rigid_body.name = "A01aLanceBody"
		rigid_body.freeze = true
		rigid_body.continuous_cd = true
		rigid_body.contact_monitor = true
		rigid_body.max_contacts_reported = 4
		rigid_body.collision_layer = 4
		rigid_body.collision_mask = 1 | 2 | 3
		rigid_body.body_entered.connect(_on_body_entered)

		col_shape = CollisionShape3D.new()
		box_shape = BoxShape3D.new()
		box_shape.size = Vector3(0.28, 0.20, 1.65)
		col_shape.shape = box_shape
		col_shape.disabled = true
		rigid_body.add_child(col_shape)

		mesh_inst = MeshInstance3D.new()
		mesh_inst.name = "A01aLanceMesh"
		mesh_inst.mesh = lance_mesh
		mesh_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if lance_mesh:
			mesh_inst.set_surface_override_material(0, mat_ext)
			if lance_mesh.get_surface_count() > 1:
				mesh_inst.set_surface_override_material(1, mat_frac)
		rigid_body.add_child(mesh_inst)

		# Pre-allocated crystalline frost-filament wake (zero runtime node creation!)
		frost_wake = GPUParticles3D.new()
		frost_wake.name = "A01aFrostFilamentWake"
		frost_wake.amount = 28
		frost_wake.lifetime = 0.36
		frost_wake.local_coords = false
		frost_wake.emitting = false
		frost_wake.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		frost_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wake_mat = ParticleProcessMaterial.new()
		wake_mat.particle_flag_rotate_y = true
		wake_mat.angle_min = -180.0
		wake_mat.angle_max = 180.0
		wake_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		wake_mat.emission_box_extents = Vector3(0.08, 0.06, 0.55)
		wake_mat.direction = Vector3(0.0, 0.0, 1.0)
		wake_mat.spread = 18.0
		wake_mat.initial_velocity_min = 0.6
		wake_mat.initial_velocity_max = 2.2
		wake_mat.gravity = Vector3(0.0, -1.8, 0.0)
		wake_mat.scale_min = 0.08
		wake_mat.scale_max = 0.20
		frost_wake.process_material = wake_mat
		if pool and pool.flake_draw_mesh:
			frost_wake.draw_pass_1 = pool.flake_draw_mesh
		rigid_body.add_child(frost_wake)

		add_child(rigid_body)
		reset_lance()

	func reset_lance() -> void:
		accreted_mass_mg = 0
		accretion_env = 0.0
		hover_clock = 0.0
		windup_timer = 0.0
		graze_only_mode = false
		flight_resolved = false
		rigid_body.freeze = true
		rigid_body.linear_velocity = Vector3.ZERO
		rigid_body.angular_velocity = Vector3.ZERO
		rigid_body.visible = false
		if frost_wake:
			frost_wake.emitting = false
		col_shape.disabled = true
		active_state = &"idle"
		_sync_materials()

	func set_debug_view_mode(mode: int) -> void:
		for m in [mat_ext, mat_frac]:
			if m:
				m.set_shader_parameter("debug_view_mode", mode)

	func _on_bind(context: Dictionary) -> void:
		reset_lance()
		hover_anchor = context.get("hover_anchor", Vector3(-1.4, 1.42, 1.2))
		aim_target = context.get("aim_target", Vector3(1.8, 1.15, -1.6))
		accreted_mass_mg = 1200000 # Initial 1.2 kg needle seed
		accretion_env = 0.12
		rigid_body.visible = true
		if frost_wake:
			wake_mat.initial_velocity_min = 0.45
			wake_mat.initial_velocity_max = 1.35
			wake_mat.scale_min = 0.07
			wake_mat.scale_max = 0.16
			frost_wake.emitting = true
		_update_hover_pose(0.0)
		active_state = &"condensing"
		_sync_materials()

	func _on_sample(readout: Dictionary, dt: float) -> void:
		hover_clock += dt
		if readout.has("hover_anchor"):
			hover_anchor = readout["hover_anchor"]
		if active_state == &"condensing" and readout.has("aim_target"):
			aim_target = readout["aim_target"]

		if active_state == &"condensing":
			if bool(readout.get("charging", false)):
				var add_mg := int(round(9800000.0 * dt))
				accreted_mass_mg = mini(accreted_mass_mg + add_mg, MAX_LANCE_MASS_MG)
				accretion_env = clampf(float(accreted_mass_mg) / float(MAX_LANCE_MASS_MG), 0.08, 1.0)
				rigid_body.mass = maxf(1.2, float(accreted_mass_mg) / 1000000.0)
			_update_hover_pose(0.0)
			_sync_materials()
		elif active_state == &"windup_launch":
			windup_timer -= dt
			var pull_back := clampf(windup_timer / 0.11, 0.0, 1.0) * 0.28
			_update_hover_pose(pull_back)
			if windup_timer <= 0.0:
				_commit_jolt_launch()

	func _update_hover_pose(pullback_m: float) -> void:
		var bob := Vector3(0.0, sin(hover_clock * 4.2) * 0.032, 0.0)
		var dir := (aim_target - hover_anchor).normalized()
		if dir.length_squared() < 0.1:
			dir = Vector3(0.0, 0.0, -1.0)
		var pos := hover_anchor + bob - dir * pullback_m
		rigid_body.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos)

	func _commit_jolt_launch() -> void:
		active_state = &"in_flight"
		var dir := (aim_target - rigid_body.global_position).normalized()
		box_shape.size = Vector3(
			lerpf(0.08, 0.28, accretion_env),
			lerpf(0.08, 0.20, accretion_env),
			lerpf(0.45, 1.65, clampf(accretion_env * 1.35, 0.2, 1.0))
		)
		col_shape.disabled = false
		rigid_body.freeze = false
		var speed := LAUNCH_SPEED_MPS if not graze_only_mode else 9.5
		pre_impact_speed = speed
		rigid_body.linear_velocity = dir * speed
		rigid_body.angular_velocity = Vector3.ZERO
		if frost_wake:
			wake_mat.direction = -dir
			wake_mat.initial_velocity_min = 2.4
			wake_mat.initial_velocity_max = 5.6
			wake_mat.scale_min = 0.10
			wake_mat.scale_max = 0.24
			frost_wake.emitting = true
		_sync_materials()
		if fracture_pool:
			fracture_pool.play_sfx(fracture_pool.sfx_scrape, rigid_body.global_position, -4.0, 1.28)

	func _on_transition(next_mode: StringName, payload: Dictionary) -> void:
		if next_mode == &"launch_c34c" and active_state == &"condensing":
			graze_only_mode = bool(payload.get("graze_only", false))
			if payload.has("aim_target"):
				aim_target = payload["aim_target"]
			if payload.has("seed"):
				next_cleave_seed = int(payload["seed"])
			else:
				next_cleave_seed += 104729
			active_state = &"windup_launch"
			windup_timer = 0.11
		elif next_mode == &"interrupt_c09" and (active_state == &"condensing" or active_state == &"windup_launch"):
			# U05 Counterfactual: Interrupted BEFORE launch -> atom.C09 releases custody to Jolt gravity!
			active_state = &"dropped_c09"
			if frost_wake:
				frost_wake.emitting = false
			box_shape.size = Vector3(
				lerpf(0.08, 0.28, accretion_env),
				lerpf(0.08, 0.20, accretion_env),
				lerpf(0.45, 1.65, clampf(accretion_env * 1.35, 0.2, 1.0))
			)
			col_shape.disabled = false
			rigid_body.freeze = false
			rigid_body.linear_velocity = Vector3(0.35, -0.8, -0.45)
			rigid_body.angular_velocity = Vector3(2.4, 0.8, 3.1)
			_sync_materials()

	func _on_body_entered(body: Node) -> void:
		if flight_resolved:
			return
		var speed := maxf(rigid_body.linear_velocity.length(), pre_impact_speed)
		var mass_kg := maxf(1.2, float(accreted_mass_mg) / 1000000.0)
		var est_impulse := mass_kg * speed
		var hit_pos := rigid_body.global_position
		var back_dir := -rigid_body.linear_velocity.normalized()
		if back_dir.length_squared() < 0.1:
			back_dir = Vector3.UP

		if active_state == &"in_flight":
			flight_resolved = true
			if frost_wake:
				frost_wake.emitting = false
			if not graze_only_mode and est_impulse >= SHATTER_IMPULSE_NS and fracture_pool and fracture_pool.cleaver:
				# High-impulse direct hit -> step out of collider penetration & cleave THIS exact lance into 4..6 segments!
				var lance_xf := rigid_body.global_transform
				lance_xf.origin += back_dir * 0.58
				rigid_body.freeze = true
				rigid_body.visible = false
				col_shape.disabled = true
				active_state = &"shattered_c10"
				var res := fracture_pool.cleaver.cleave_lance_on_impact(
					accretion_env,
					lance_xf,
					back_dir,
					next_cleave_seed,
					fracture_pool.mat_ext_pool,
					fracture_pool.mat_frac_pool
				)
				fracture_pool.mount_cleaved_shards(res["shards"], lance_xf.origin, back_dir, false)
				lance_impacted.emit({
					"outcome": "shattered_c10",
					"collider": body.name,
					"hit_pos": hit_pos,
					"impulse_ns": est_impulse,
					"cleave_ms": res["cleave_ms"],
				})
			else:
				# G03 Low-impulse glancing skim -> ONLY D06 fine powder + scrape audio, lance stays intact!
				active_state = &"grazed_intact_g03"
				rigid_body.linear_velocity = (back_dir * 0.4 + Vector3(0.65, 0.25, 0.2)).normalized() * 4.2
				rigid_body.angular_velocity = Vector3(1.8, 4.5, 2.2)
				if fracture_pool:
					fracture_pool.trigger_d06_flakes(hit_pos, back_dir, false)
				lance_impacted.emit({
					"outcome": "grazed_intact_g03",
					"collider": body.name,
					"hit_pos": hit_pos,
					"impulse_ns": est_impulse,
				})
		elif active_state == &"dropped_c09":
			flight_resolved = true
			if fracture_pool:
				fracture_pool.trigger_d06_flakes(hit_pos, Vector3.UP, false)
				fracture_pool.play_sfx(fracture_pool.sfx_impact, hit_pos, -2.0, 1.05)
			lance_impacted.emit({
				"outcome": "dropped_c09_landed",
				"collider": body.name,
				"hit_pos": hit_pos,
				"impulse_ns": est_impulse,
			})

	func _sync_materials() -> void:
		var sheen := 0.72 if (active_state == &"condensing" or active_state == &"windup_launch") else (0.38 if active_state == &"in_flight" else 0.0)
		for m in [mat_ext, mat_frac]:
			if m:
				m.set_shader_parameter("accretion_envelope", accretion_env)
				m.set_shader_parameter("custody_sheen", sheen)

	func _on_capture_visual() -> Dictionary:
		var realized_len_m := clampf(accretion_env * 1.45, 0.08, 1.0) * FULL_LANCE_LENGTH_M
		return {
			"state": active_state,
			"realized_length_m": snappedf(realized_len_m, 0.01),
			"accreted_mass_kg": snappedf(float(accreted_mass_mg) / 1000000.0, 0.01),
		}
