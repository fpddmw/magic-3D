extends "res://art_lab/atomic_studio/sluice/sluice_study.gd"


func _ready() -> void:
	super()
	_reflect_banks()
	stage.readout_bus.published.connect($Guide/Section.read_flow)
	for reader in $BelfrySetting/Courses.get_children():
		stage.readout_bus.published.connect(reader.read_flow)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and $Guide/Section.visible:
		$Guide/Section.point_at(event.position.x)
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_TAB:
			$Guide/Section.visible = not $Guide/Section.visible
			$Guide/Section.point_at(NAN)
			return
		if operator.is_playing() and code in [KEY_SPACE, KEY_D, KEY_B, KEY_X, KEY_V, KEY_G]:
			fixture.cool = false
		if code in [KEY_V, KEY_G]:
			operator.stop(true)
			if code == KEY_V:
				$Flow.release()
			else:
				$Flow.gate_open = not $Flow.gate_open
			return
	super(event)
