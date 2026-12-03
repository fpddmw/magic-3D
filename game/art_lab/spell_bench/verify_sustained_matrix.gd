extends "readout_verifier.gd"

const Court = preload("res://art_lab/courtyard_slice/CourtyardSlice.tscn")
const Cases := [
	["pure_gravity_gather", Vector3(-4.4, .15, -2.7), "realized_extent"],
	["molten_reactor_sun", Vector3(-4.4, 0, -2.7), "compression_phase"],
	["gravity_horizon_ritual", Vector3(-4.4, 0, -2.7), "compression_phase"],
	["zero_g_lift", Vector3(-4.15, .34, 5.75), "realized_extent"],
	["heavy_g_crush", Vector3(-4.15, .34, 5.75), "realized_extent"],
	["gale_pry_barricade", Vector3(-6.35, .55, 1.4), "realized_extent"],
	["ward_load_barrier", Vector3(1.0, .8, 0.0), "support_pressure"],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var court = Court.instantiate()
	court.playable_mode = false
	root.add_child(court)
	await ticks(12)
	var visited := {}
	for row in Cases:
		var name: String = row[0]
		var before: int = court.world.ledger.account(court.props.MANA_ID).available_micro
		var opened: bool = court.start_spell(StringName(name), row[1], true)
		expect(name + " begins on the real runner", opened and court.runner.running and court.stage.cast_active)
		await ticks(66)
		if court.channel_live():
			court.end_channel()
		await ticks(75)
		var packet: Dictionary = court.stage.readout_bus.latest(StringName(row[2]))
		expect(name + " publishes realized readout", not packet.is_empty())
		expect(name + " paid and conserves matter", court.world.ledger.account(court.props.MANA_ID).available_micro < before and balanced(court.world))
		expect(name + " completes and returns pools", not court.runner.running and not court.stage.cast_active and pool_intact(court.stage))
		if name == "zero_g_lift" or name == "heavy_g_crush":
			var physical_delta: float = packet.get("delta_g_m_s2", 0.0)
			visited[name] = physical_delta
			expect(name + " keeps signed provider acceleration", physical_delta > 0.0 if name == "zero_g_lift" else physical_delta < 0.0)
		if name == "gale_pry_barricade":
			expect("charge reaches a funded travelling front", not packet.get("segment_states", []).is_empty())
	court.free()
	await process_frame
	finish("SUSTAINED MATRIX", visited)
