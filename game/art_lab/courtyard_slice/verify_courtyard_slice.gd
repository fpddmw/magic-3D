extends "res://art_lab/spell_bench/readout_verifier.gd"

const Court = preload("CourtyardSlice.tscn")
const Workbench = preload("res://art_lab/asset_viewer/CourtyardWorkbench.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room = Court.instantiate()
	room.playable_mode = false
	root.add_child(room)
	await ticks(30)
	var world_id: int = room.world.ledger.get_instance_id()
	var runner_id: int = room.runner.get_instance_id()
	expect("production actors standing in served courtyard", room.valid_assets and room.mage.is_on_floor() and room.knight.is_on_floor())
	var size: float = room.lens.measure_actor_screen_height_px(room.mage.global_position)
	expect("2.5D actor scale", size >= 110.0 and size <= 140.0)
	room.set_playable(true)
	room.knight.target = null
	var key := InputEventKey.new()
	key.physical_keycode = KEY_H
	key.pressed = true
	root.push_input(key)
	await process_frame
	expect("H-key hides HUD", not room._hud.visible)
	root.push_input(key)
	await process_frame
	expect("H-key restores HUD", room._hud.visible)
	room.set_playable(false)
	var origins := {}
	for body: RigidBody3D in room.rocks:
		origins[body] = body.global_position
	for id in ["west_rubble_feed_a", "west_rubble_feed_b"]:
		var body: RigidBody3D = room.world.ledger.world(id).engine_binding
		origins[body] = body.global_position
	var readouts := [&"realized_extent", &"body_custody", &"phase_fraction", &"compression_phase"]
	var results := {}
	var frozen := 0
	for index in 4:
		var id: StringName = room.ARSENAL[index]
		expect(String(id) + " uses the shared admitted session", room.start_spell(id))
		await ticks(205 if index == 1 else 108)
		var packet: Dictionary = room.stage.readout_bus.latest(readouts[index])
		expect(String(id) + " has an authoritative world observation", not packet.is_empty())
		room.interrupt_spell()
		for i in 130:
			if room.mage._action == &"":
				break
			await physics_frame
		await ticks(32)
		expect(String(id) + " retires the cast and leaves zero pool growth", pool_intact(room.stage) and not room.stage.cast_active)
		results[id] = not packet.is_empty()
		if index == 1:
			var displacement := 0.0
			for body in origins:
				if is_instance_valid(body):
					displacement = maxf(displacement, body.global_position.distance_to(origins[body]))
			results.guided_displacement_m = displacement
			results.project_receipts = int(room.props.receipts.get("project", 0))
			expect("funded stock projection produces motion above floor settling", displacement > .001 and results.project_receipts > 0)
		elif index == 2:
			frozen = room.props.ice_mass_mg()
			expect("committed freeze mounts a pooled waterline sheet", frozen > 0 and room.stage.form_pool.has_sheet_at(room.props.pool.global_position))
	expect("later casts preserve ice lot and world instance", frozen > 0 and room.props.ice_mass_mg() == frozen \
		and room.world.ledger.get_instance_id() == world_id and room.runner.get_instance_id() == runner_id and balanced(room.world))
	expect("P toggles the physical puncture target", room.toggle_test_screen() and room.props.screen.surface.collision_layer == 1)
	expect("test ballast impulse is explicit", room.props.push_ballast(room.props.stock.global_position + Vector3.RIGHT))
	room.reset_courtyard()
	expect("reset restores liquid and opens a fresh plot", room.props.ice_mass_mg() == 0 and room.water.visible \
		and room.world.ledger.get_instance_id() != world_id and pool_intact(room.stage))
	room.free()
	await process_frame
	var lab = Workbench.instantiate()
	root.add_child(lab)
	await ticks(20)
	expect("workbench hosts the production single-path courtyard", lab.stage_path == lab.SLICE and lab.stage.runner != null)
	expect("workbench loads its baseline fixture preset", lab.load_preset("gate_01_still") == OK)
	expect("workbench preview casts admitted F03", lab.preview_ritual(&"f03"))
	await ticks(100)
	expect("workbench has provider readouts and zero in-cast allocations", pool_intact(lab.spell_stage) \
		and not lab.spell_stage.readout_bus.latest(&"realized_extent").is_empty())
	lab.free()
	await process_frame
	finish("COURTYARD SLICE", results)
