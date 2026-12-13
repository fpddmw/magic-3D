extends "res://art_lab/atomic_studio/sluice/water_bench.gd"

var _local_cold:=false


func _physics_process(dt: float) -> void:
	_move_abutment(dt)
	if _local_cold:
		fixture.reach = 1.25
		fixture.focus = _on_plane(get_viewport().get_mouse_position())
	fixture.step(dt)
	fixture.flow.receipts.drain()
	stage.advance(dt)


func play_inputs() -> void:
	if operator.is_playing():
		return
	if fixture.stream.total_drawn_mg > 0 or retract:
		hints.text = "R  重置后再按 P 回放       ·       R  Reset before replay"
		hints.show()
		return
	hints.hide()
	operator.play(&"take")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		operator.stop(true)
		_local_cold = event.pressed
		fixture.cool = _local_cold
		fixture.focus = fixture.center
		fixture.reach = 1.25 if _local_cold else fixture.full_radius
	if not event is InputEventKey or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code in [KEY_SPACE, KEY_F, KEY_D, KEY_B, KEY_X] and event.pressed:
		operator.stop(true)
	if code == KEY_F:
		fixture.cool = event.pressed
		_local_cold = false
		fixture.focus = fixture.center
		fixture.reach = fixture.full_radius
	if not event.pressed:
		return
	match code:
		KEY_P:
			play_inputs()
		KEY_SPACE:
			fixture.feed = not fixture.feed
			fixture.drive = fixture.feed
		KEY_D:
			fixture.feed = false
			fixture.drive = true
		KEY_B:
			var p := _on_plane(get_viewport().get_mouse_position())
			drop_weight(Vector3(p.x, 2.4, p.z))
		KEY_X:
			retract = not retract
		KEY_H:
			hints.visible = not hints.visible
		KEY_R:
			get_tree().reload_current_scene()
		KEY_F8:
			get_tree().change_scene_to_file("res://art_lab/atomic_studio/IceAtomStudio.tscn")
