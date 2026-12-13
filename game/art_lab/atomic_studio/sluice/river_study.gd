extends "res://art_lab/atomic_studio/sluice/water_bench.gd"
## The input track has no access to water meshes, contact effects or wheel state.
@onready var river = $Flow
const Immersion = preload("res://world_law/capabilities/spherical_immersion.gd")
var _cut := false
var _brake := false
var _near := false
var _wide := Vector3.ZERO
var _cursor := Vector2.ZERO
var _weather: Dictionary
var _wind_path := 0.
var _prev_wind := 0.
@export var wind_radius_m := 70.


func _ready() -> void:
	super()
	_reflect_banks()
	_wide = camera.position
	_cursor = get_viewport().get_visible_rect().get_center()
	_weather = stage.begin_phenomenon(&"breeze", null, "terrain")
	_prev_wind = river.wind_m_s
	_wind_path = (
		river.wind_m_s
		* ceili(river.prior_flow_s * Engine.physics_ticks_per_second)
		/ Engine.physics_ticks_per_second
	)
	for node in setting.find_children("*", "", true, false):
		if node.has_method("read_wind"):
			stage.readout_bus.published.connect(node.read_wind)
	if get_tree().has_meta("river_replay"):
		get_tree().remove_meta("river_replay")
		operator.play(&"take")
	for reader in $BelfrySetting/Courses.get_children():
		if reader.has_method("read_flow"):
			stage.readout_bus.published.connect(reader.read_flow)


func _physics_process(dt: float) -> void:
	_move_abutment(dt)
	var pointer := _on_plane(_cursor)
	river.interrupt_at(pointer if _cut else Vector3.INF)
	river.resist_near(pointer if _brake else Vector3.INF)
	camera.position = camera.position.lerp(
		Vector3(-.97, 1.98, 10.8) if _near else _wide, 1. - exp(-dt * 5.)
	)
	_wind_path += river.wind_m_s * dt
	stage.readout_bus.publish(
		&"realized_extent",
		{
			"phenomenon_id": _weather.phenomenon_id,
			"phenomenon_generation": _weather.generation,
			"step_id": "atmosphere",
			"radius_m": wind_radius_m,
			"center": setting.global_position,
			"wind": Vector3.RIGHT * river.wind_m_s,
			"wind_path_m": _wind_path
		}
	)
	river.step(dt)
	river.flow.receipts.drain()
	stage.advance(dt)


func toss(at: Vector3) -> void:
	var weight := drop_weight(at)
	var shape := weight.get_node("Shape") as CollisionShape3D
	var immersion := Immersion.new(weight, (shape.shape as SphereShape3D).radius)
	river.water.hulls.append(immersion)
	var record = river.hall.ledger.create_world(
		"drifter" + str(river.water.hulls.size()), "hollow_hull", weight
	)
	record.geometry = {"mass_kg": weight.mass, "radius_m": immersion.radius}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_cursor = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		operator.stop(true)
		_brake = event.pressed
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		operator.stop(true)
		_cut = event.pressed
	if not event is InputEventKey or event.echo or not event.pressed:
		return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if key == KEY_P:
		get_tree().set_meta("river_replay", true)
		get_tree().reload_current_scene()
		return
	if key in [KEY_G, KEY_SPACE, KEY_V, KEY_X, KEY_W]:
		operator.stop(true)
	match key:
		KEY_G:
			river.opening = 1. - river.opening
		KEY_SPACE:
			river.guided = not river.guided
		KEY_V:
			river.guided = false
		KEY_B:
			river.drop_leaf()
		KEY_T:
			var p := _on_plane(_cursor)
			toss(Vector3(p.x, maxf(.96, p.y), 0.))
		KEY_X:
			retract = not retract
		KEY_W:
			if not is_zero_approx(river.wind_m_s):
				_prev_wind = river.wind_m_s
				river.wind_m_s = 0.
			else:
				river.wind_m_s = _prev_wind
		KEY_C:
			_near = not _near
		KEY_H:
			hints.visible = not hints.visible
		KEY_R:
			get_tree().reload_current_scene()
		KEY_F8:
			get_tree().change_scene_to_file("res://art_lab/atomic_studio/IceAtomStudio.tscn")
