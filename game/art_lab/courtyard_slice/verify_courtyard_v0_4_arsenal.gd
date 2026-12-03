extends "res://art_lab/spell_bench/readout_verifier.gd"
## Filename retained for existing gate commands. Every slot executes an admitted v0.5 DAG.
const Court = preload("CourtyardSlice.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room = Court.instantiate()
	room.playable_mode = false
	root.add_child(room)
	await ticks(30)
	var runner_id: int = room.runner.get_instance_id()
	expect("ballast and separate medium stock were registered", room.props.stock.mass == 450.0 \
		and room.world.ledger.world("west_rubble_feed_a").content.lot.size() == 1)
	var profiles := {}
	for index in room.ARSENAL.size():
		var id: StringName = room.ARSENAL[index]
		var dag: Dictionary = room.session.document(String(id))
		var before: int = room.world.ledger.account(room.props.MANA_ID).available_micro
		expect(String(id) + " resolves an admitted canonical DAG", dag.get("format") == "magic_dag_v0_5")
		expect(String(id) + " mounts through the courtyard cast entry", room.start_spell(id))
		await ticks(106)
		var anchor: Dictionary = room.stage.readout_bus.latest(&"anchor_pose")
		expect(String(id) + " publishes the bound aim", anchor.get("aim_ground") == room.cast_aim)
		expect(String(id) + " uses funded execution", room.world.ledger.account(room.props.MANA_ID).available_micro < before)
		room.interrupt_spell()
		for i in 130:
			if room.mage._action == &"":
				break
			await physics_frame
		await ticks(32)
		expect(String(id) + " closes cleanly on the original runner", not room.runner.running and not room.stage.cast_active \
			and room.runner.get_instance_id() == runner_id and pool_intact(room.stage) and balanced(room.world))
		profiles[dag.id] = dag.cast_profile.sustain_mode
	expect("legacy recipe files cannot enter the cast API", not room.cast_dsl("res://art_kit/spells/obsolete.tres", Vector3.ZERO))
	room.free()
	await process_frame
	finish("COURTYARD ARSENAL v0.5", profiles)
