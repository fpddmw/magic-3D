extends RefCounted
## Capture the actual paid casts on the bench. Headless verification never captures frames.
const CAPTURE_NAMES := ["f03", "b1", "j08", "t3"]


func generate(clock: SceneTree, scene: Node3D, path: String) -> bool:
	var destination := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(destination) != OK:
		return false
	var manifest := {}
	for index in scene.RECIPES.size():
		scene.load_sample(index)
		var id: String = scene.RECIPES[index]
		if not scene.start_spell():
			return false
		var frames := []
		var next_tick := Engine.get_physics_frames() + 12
		for frame in 6:
			while Engine.get_physics_frames() < next_tick:
				await clock.physics_frame
			await RenderingServer.frame_post_draw
			var capture := clock.root.get_texture().get_image()
			var name := "%s_%02d.png" % [CAPTURE_NAMES[index], frame]
			if capture.save_png(destination.path_join(name)) != OK:
				return false
			frames.append({"file":name, "tick":Engine.get_physics_frames(), "cast_active":scene.stage.cast_active,
				"runtime_allocations_during_cast":scene.stage.runtime_allocations_during_cast})
			next_tick += 18
		manifest[id] = {"frames":frames, "receipts":scene.receipt_counts.duplicate(),
			"quality":scene.lights.audit_render_quality(scene)}
		scene.session.cancel()
	var stream := FileAccess.open(destination.path_join("canonical_spell_evidence.json"), FileAccess.WRITE)
	if not stream:
		return false
	stream.store_string(JSON.stringify(manifest, "  ") + "\n")
	return true
