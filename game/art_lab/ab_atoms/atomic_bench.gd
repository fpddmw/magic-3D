extends "res://art_lab/experiments/crown_lab.gd"

const ARC_FRONT = preload("res://world_law/arc_front.gd")
const MOUNT = preload("res://art_kit/effects/mount.gd")
const OBS = preload("res://art_lab/ab_atoms/observations.gd")
var player := CharacterBody3D.new()
var arc: Dictionary
var wave: Dictionary
var samples: Array = []
var cuts: Array = []
var failures: Array = []
var impacts: Array[Node3D] = []
var observing_drop := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plates="):
			capture_dir = arg.trim_prefix("--plates=")
	hint.free()
	build_studio()
	add_child(cam)
	cam.current = true
	cam.fov = 39.
	player.collision_layer = 0
	add_child(player)
	arc = read_recipe("res://art_kit/families/F03_arc_blade/recipes/v1.json")
	wave = read_recipe("res://art_kit/families/F04_wave/recipes/a4.json")
	cfg = read_recipe(RECIPE)
	catalog = JSON.parse_string(FileAccess.get_file_as_string(LIBRARY))
	child_entered_tree.connect(on_entry)
	call_deferred("run")


func _physics_process(_dt: float) -> void:
	pass


func read_recipe(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func on_entry(node: Node) -> void:
	if not node.child_entered_tree.is_connected(on_entry):
		node.child_entered_tree.connect(on_entry)
	if (
		observing_drop
		and (
			node.scene_file_path
			in [cfg.Expression.contact_atom.scene, cfg.Expression.ground_atom.scene]
		)
	):
		impacts.append(node)


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func aim_at(target: Vector3, arm: Vector3) -> void:
	cam.position = target + arm
	cam.look_at(target)


func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)


func plate(key: String, atom: Node3D, recipe_scene: String, carrier: String) -> void:
	var configured_particles := 0
	var emitters := atom.find_children("*", "GPUParticles3D", true, false)
	if atom is GPUParticles3D:
		emitters.append(atom)
	for particles: GPUParticles3D in emitters:
		configured_particles += particles.amount
	check(atom.scene_file_path == recipe_scene and atom.is_inside_tree(), key + ": scene")
	var entry := {
		"frame": key,
		"carrier": carrier,
		"scene": atom.scene_file_path,
		"position": [atom.global_position.x, atom.global_position.y, atom.global_position.z],
		"particle_capacity": configured_particles
	}
	samples.append(entry)
	if not capture_dir.is_empty():
		var frame := OBS.still(get_viewport())
		check(frame.save_png(capture_dir.path_join(key + ".png")) == OK, key + ": capture")


func run() -> void:
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	var spark: Dictionary = arc.art.contact_atom
	var ring: Dictionary = cfg.Expression.ground_atom
	for config: Dictionary in [spark, ring, cfg.Expression.support_mark, arc.art.wake_atom]:
		aim_at(Vector3.UP * .21, Vector3(1.8, 1.35, 2.1))
		var atom := MOUNT.at_contact(self, config, Vector3.ZERO, Vector3.UP)
		await ticks(8)
		plate(config.scene.get_file().get_basename(), atom, config.scene, "standalone")
		atom.free()

	await blade_receipt()
	var front = load(wave.art.carrier_scene).instantiate()
	add_child(front)
	front.configure("P15")
	front.mount_front(wave.art.front_atom)
	aim_at(Vector3.ZERO, Vector3(3.4, 2.45, 3.8))
	for i in 28:
		front.realized((i + 1) * .083, (i + 1) / 28., (i + 1) / 28.)
		await ticks(1)
	plate("front_wave", front.front_atom, wave.art.front_atom.scene, "F04.RealizedExtent")
	front.realized(.46, .12, 0.)
	# The same imprint can register a queried support for another grounded carrier.
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3.UP, Vector3.DOWN)
	)
	var mark := MOUNT.at_contact(
		floor_hit.collider, wave.art.support_mark, floor_hit.position, floor_hit.normal
	)
	aim_at(Vector3.ZERO, Vector3(1.6, 1.4, 1.8))
	plate("support_floor", mark, wave.art.support_mark.scene, "F04.support")
	mark.free()
	front.free()

	await host_receipt()
	for stage in cfg.Processes.layouts.size():
		for fraction: float in [.25, .55, .85]:
			await host_cut(stage, fraction)
	await ticks(24)
	print(
		"AB GATE1 ", JSON.stringify({"samples": samples, "host_cuts": cuts, "failures": failures})
	)
	if not capture_dir.is_empty():
		get_tree().quit(0 if failures.is_empty() else 1)


func blade_receipt() -> void:
	var pier := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(.58, 1.8, .42)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	pier.add_child(collider)
	var face := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	face.mesh = box
	pier.add_child(face)
	pier.position = Vector3(1.25, .9, -2.1)
	add_child(pier)
	var blade = load(arc.art.carrier_scene).instantiate()
	add_child(blade)
	var law = ARC_FRONT.new()
	law.configure(self, arc.front, arc.front.range_m)
	law.attach(Transform3D(Basis.IDENTITY, Vector3(0, .9, 0)))
	blade.configure(arc.art, law.half_width, law.arc_mix)
	blade.global_transform = law.pose
	blade.launch()
	await ticks(2)
	var receipt: Dictionary
	for i in 50:
		receipt = law.advance(1. / 60.)
		blade.global_transform = law.pose
		if not receipt.is_empty():
			break
		await ticks(1)
	check(receipt.get("body") == pier, "F03 swept pier")
	if not receipt.is_empty():
		var atom = blade.contact(receipt.point, receipt.normal, receipt.u)
		aim_at(receipt.point - Vector3(.35, 0, 0), Vector3(1.25, 1.3, 2.4))
		check(
			(
				atom.global_position.distance_to(
					receipt.point + receipt.normal * arc.art.contact_atom.offset_m
				)
				< .00001
			),
			"F03 receipt origin"
		)
		await ticks(6)
		plate("blade_contact", atom, arc.art.contact_atom.scene, "F03.ReceiptEvent")
		plate("blade_wake", blade.wake, arc.art.wake_atom.scene, "F03.flight")
	blade.free()
	pier.free()


func stone():
	var body = load(cfg.Expression.carrier_scene).instantiate()
	add_child(body)
	body.build(catalog[0], capture_dir.is_empty())
	body.position = Vector3(0, .65, 0)
	return body


func host_receipt() -> void:
	var body = stone()
	await ticks(54)
	var array = CONTROL.new()
	array.begin([body], Vector3.ZERO, cfg, 1, {"mana": 300.})
	var lift: Node3D
	var mark: Node3D
	for i in 95:
		array.step(1. / 60.)
		await ticks(1)
		if not lift and body.position.y - body.lift_y > .37:
			for node in find_children("*", "Node3D", true, false):
				if node.scene_file_path == cfg.Expression.lift_atom.scene:
					lift = node
				if node.scene_file_path == cfg.Expression.support_mark.scene:
					mark = node
			if lift and mark:
				aim_at(lift.global_position, Vector3(1.6, 1.05, 2.1))
				plate("lift_dust", lift, cfg.Expression.lift_atom.scene, "H01.lift")
				plate("lift_mark", mark, cfg.Expression.support_mark.scene, "H01.support")
	check(body.ground_marks == 1, "H01 supported pickup")
	observing_drop = true
	array.interrupt()
	await ticks(3)
	for child in get_children():
		if child.scene_file_path == cfg.Expression.shed_atom.scene:
			aim_at(body.position, Vector3(1.4, .95, 1.9))
			plate("host_shed", child, cfg.Expression.shed_atom.scene, "H01.handoff")
	for i in 125:
		await ticks(1)
		if impacts.size() >= 2:
			break
	observing_drop = false
	check(body.contact_count > 0 and impacts.size() >= 2, "Jolt ground manifold")
	if impacts.size() >= 2:
		var spark := impacts[0]
		var dust := impacts[1]
		check(
			spark.global_basis.y.dot(Vector3.UP) > .65 and absf(spark.global_position.y) < .10,
			"H01 ground normal and surface"
		)
		check(spark.global_position.distance_to(dust.global_position) < .04, "co-located contact")
		aim_at(spark.global_position + Vector3.UP * .13, Vector3(1.12, .84, 1.45))
		await ticks(5)
		dust.hide()
		plate("stone_contact", spark, cfg.Expression.contact_atom.scene, "H01.Jolt.contact")
		dust.show()
		spark.hide()
		await ticks(5)
		plate("stone_dust", dust, cfg.Expression.ground_atom.scene, "H01.Jolt.ground")
	body.free()
	await ticks(78)


func host_cut(stage: int, fraction: float) -> void:
	anchor = Vector3.ZERO
	populate()
	await ticks(52)
	var array = CONTROL.new()
	array.begin(hosts, anchor, cfg, count, {"mana": 300.})
	var start: float = cfg.Processes.layouts[stage].at
	var end := 6.8
	if stage + 1 < cfg.Processes.layouts.size():
		end = cfg.Processes.layouts[stage + 1].at
	for i in roundi(lerpf(start, end, fraction) * 60.):
		array.step(1. / 60.)
		await ticks(1)
	aim_at(anchor + Vector3.UP * 1.3, Vector3(3.2, 3.4, 6.2))
	# Zero physics delta does not freeze Forward+'s independent GPU particle clock.
	# Hold the live dust for both readbacks, then resume it at the same speed.
	var emitters := find_children("*", "GPUParticles3D", true, false)
	for emitter in emitters:
		emitter.speed_scale = 0.
	RenderingServer.force_draw(false, 0.)
	var first := OBS.still(get_viewport())
	var control_frame := OBS.still(get_viewport())
	check(first.get_data() == control_frame.get_data(), "same-tick render control")
	var before := hosts.map(signature)
	array.interrupt()
	var after := OBS.still(get_viewport())
	var equal_rgb := first.get_data() == after.get_data()
	var equal_state := before == hosts.map(signature)
	for emitter in emitters:
		emitter.speed_scale = 1.
	if not capture_dir.is_empty() and not equal_rgb:
		first.save_png(capture_dir.path_join("mismatch_%d_%s_a.png" % [stage, fraction]))
		after.save_png(capture_dir.path_join("mismatch_%d_%s_b.png" % [stage, fraction]))
	check(
		(
			equal_state
			and equal_rgb
			and hosts.all(func(b): return b.control_state in ["released", "world"])
		),
		"H01 cut %s/%s" % [stage, fraction]
	)
	cuts.append(
		{
			"stage": cfg.Processes.layouts[stage].layout,
			"fraction": fraction,
			"state_equal": equal_state,
			"rgb8_equal": equal_rgb,
			"members": hosts.size()
		}
	)
	for body in hosts:
		body.free()
	hosts.clear()


func signature(body) -> Array:
	return [
		body.get_instance_id(),
		body.global_transform,
		body.surface.global_transform,
		body.linear_velocity,
		body.angular_velocity,
		body.surface.material_overlay,
		body.overlay.get_shader_parameter("load_ratio")
	]
