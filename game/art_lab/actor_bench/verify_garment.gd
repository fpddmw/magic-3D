extends SceneTree
## Export actual post-modifier garment poses. The offline check skins the GLB with these matrices.
const Bench = preload("res://art_lab/actor_bench/ActorBench.tscn")
const QA = preload("res://art_lab/actor_bench/motion_qa.gd")
const DT := 1.0 / 240.0

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Expected an absolute scratch directory for the garment trace")
		quit(2)
		return
	var folder := args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	var bench = Bench.instantiate()
	root.add_child(bench)
	bench.set_physics_process(false)
	var rig = bench.mage.rig
	var sk: Skeleton3D = rig.skeleton
	var spring: SpringBoneSimulator3D = rig.cloth
	if not spring or spring.setting_count != 4:
		printerr("Missing native garment chains")
		quit(1)
		return
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var names: Array = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	var guards: Array = []
	for child: SpringBoneCollisionCapsule3D in spring.get_children():
		var offset := child.position_offset
		var along := child.rotation_offset * Vector3.UP * (child.height * 0.5 - child.radius)
		var lo := offset - along
		var hi := offset + along
		guards.append({"bone":child.bone_name,"a":[lo.x,lo.y,lo.z],"b":[hi.x,hi.y,hi.z],"radius":child.radius})
	var file := FileAccess.open(folder.path_join("poses.f32"), FileAccess.WRITE)
	var runs: Array = []
	var origin: Transform3D = bench.mage.global_transform
	var gust_clips := {"gust_walk":"move", "gust_roll":"dodge", "gust_interrupt":"channel_interrupted",
		"moving_crosswind":"move", "rolling_crosswind":"dodge", "rising_force":"cast_t3_ritual"}
	for name in QA.PROFILES.mage + ["wind_left","wind_right","wind_off"] + gust_clips.keys():
		bench.mage.global_transform = origin
		var clip: String = "channel_loop" if name.begins_with("wind_") else gust_clips.get(name,name)
		var wind := Vector3.ZERO
		if name == "wind_left":
			wind = Vector3(-2.1, 0.6, 1.1)
		elif name == "wind_right":
			wind = Vector3(2.1, 0.6, 1.1)
		bench.mage.apply_external_wind(wind)
		var clock: AnimationPlayer = rig.animation_player
		clock.stop()
		sk.reset_bone_poses()
		rig.play_clip(clip)
		clock.advance(0)
		spring.reset()
		var frames := ceili(clock.get_animation(clip).length / DT)
		for i in frames:
			await process_frame
			if gust_clips.has(name):
				var sign_x := 1.0 if i < frames / 2 else -1.0
				bench.mage.apply_external_wind(Vector3(1.8*sign_x,0.5,0.6))
				if name == "moving_crosswind":
					bench.mage.rotate_y(DT * 0.9)
					bench.mage.global_position -= bench.mage.global_basis.z * 3.8 * DT
				elif name == "rolling_crosswind":
					var speed := 6.6 if float(i) / frames < 0.54 else 0.5
					bench.mage.global_position -= bench.mage.global_basis.z * speed * DT
				elif name == "rising_force":
					bench.mage.apply_external_wind(Vector3.UP * 1.8 * sin(TAU * i / frames))
			clock.advance(DT)
			sk.advance(DT)
			await sk.skeleton_updated
			var row := PackedFloat32Array()
			for index in names.size():
				var t := sk.get_bone_global_pose(index)
				for v: Vector3 in [t.basis.x, t.basis.y, t.basis.z, t.origin]:
					row.append_array(PackedFloat32Array([v.x,v.y,v.z]))
			file.store_buffer(row.to_byte_array())
		runs.append({"clip":name,"frames":frames})
	file.close()
	var meta := FileAccess.open(folder.path_join("trace.json"), FileAccess.WRITE)
	meta.store_string(JSON.stringify({
		"hz":240, "bones":names, "capsules":guards, "runs":runs,
		"model_sha256":FileAccess.get_sha256("res://assets/models/characters/mage.glb"),
		"motions_sha256":FileAccess.get_sha256("res://assets/animations/mage_motions.tres"),
		"engine":Engine.get_version_info().string,
	}))
	meta.close()
	await process_frame
	bench.free()
	quit(0)
