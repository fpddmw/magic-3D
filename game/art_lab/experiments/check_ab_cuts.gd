extends SceneTree
## Exercise the same hall catalog, payment, physics ticks and exit hooks as play.
var cuts := []
var failures := []


func _initialize() -> void:
	call_deferred("check_hall")


func check_hall() -> void:
	var hall = preload("res://scenes/main.tscn").instantiate()
	root.add_child(hall)
	hall.info.get_parent().hide()
	hall.player.position.x = -2.65
	hall.pitch = .21
	hall.yaw = .045
	# An empty lane keeps each front alive through the requested flight fraction.
	# Pier receipts and committed impulses are exercised by the filmed takes.
	for item in get_nodes_in_group("world_body"):
		item.freeze = true
		item.collision_layer = 0
		item.collision_mask = 0
	for i in 48:
		await physics_frame
	for entry in hall.catalog:
		if not entry.has("trial"):
			continue
		for phase in ["prepare", "flight"]:
			for fraction: float in [.25, .55, .85]:
				await try_cut(hall, entry, phase, fraction)
	hall.shutdown_audio()
	for i in 8:
		await physics_frame
	print("AB HALL CUTS ", JSON.stringify({"cases": cuts, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func try_cut(hall, entry: Dictionary, phase: String, fraction: float) -> void:
	hall.mana = 300.
	var cast = hall.cast_entry(entry)
	var trial: Dictionary = entry.trial
	var pid: String = trial.binding[phase]
	var radial: bool = trial.binding.driver == "radial_front"
	var windup: float = cast.contracts[cast.nodes[trial.binding.prepare].contract].max_s
	var seconds := windup * fraction
	if phase == "flight":
		var span: float = cast.subs.field.spatial.geometry.extent_m if radial else cast.front.limit
		seconds = windup + fraction * span / trial.front.speed_m_s
	for tick in roundi(seconds * 60.):
		await physics_frame
	if not cast.active.has(pid):
		failures.append([entry.path, phase, fraction, "process not active"])
		return
	var model = cast.wave if radial else cast.effect
	var before := surface_state(model)
	cast.event(pid, "interrupt")
	model.sample_tail(0.)
	var stable := before == surface_state(model)
	cuts.append(
		{
			"recipe": entry.path,
			"phase": phase,
			"fraction": fraction,
			"age_s": cast.elapsed,
			"state_equal": stable,
			"channels": before.size()
		}
	)
	if not stable:
		failures.append(cuts.back())
	for tick in 90:
		await physics_frame


func surface_state(model: Node3D) -> Array:
	var values := [model.global_transform]
	for node: Node3D in model.find_children("*", "Node3D", true, false):
		values.append_array([node.global_transform, node.visible])
		if node is MeshInstance3D:
			for i in node.get_blend_shape_count():
				values.append(node.get_blend_shape_value(i))
		if node is Light3D:
			values.append(node.light_energy)
		if node is GPUParticles3D and node.process_material is ShaderMaterial:
			values.append(node.process_material.get_shader_parameter("front_m"))
			values.append(node.process_material.get_shader_parameter("strength"))
	for key in ["erosion", "reveal", "retreat"]:
		values.append(model.skin.get_shader_parameter(key))
	return values
