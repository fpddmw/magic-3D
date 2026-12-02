extends Node3D
## Independent greybox counterfactuals. Readouts sample the actual Jolt bodies
## and committed ledger transactions.
signal case_finished(take: int, metrics: Dictionary)

const Ledger = preload("res://world_law/world_ledger.gd")
const Support = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Zone = preload("res://world_law/proxies/gravity_zone_proxy.gd")
const G := PhysicsScalesV04.G0_M_S2
const BEAM_KG := 4500.
const ZERO_G_2M_MICRO := 840_000
const SLAB_SIZE := Vector3(.9, .2, PI * .45 * .45 / .9)
const LEFT := Vector3(-4.3, 0., 0.)
const RIGHT := Vector3(4.3, 0., 0.)
const GROUND := Color("#294049")
const STONE := Color("#b7c8c9")
const GOLD := Color("#dbaf77")
const FIELD := Color("#9c92fa")
const HEADINGS := [
	["S8-1  Contact support", "Two wide slabs", "Wide slab + dense core"],
	["S8-2  Weightlessness", "2 m³ · Empty", "2 m³ · 0.2 / 120 / 4,500 kg"],
	["S8-3  Volume and exhaustion", "2 m³ · 4,500 kg", "8 m³ · 4,500 kg"],
	["S8-4  Supergravity", "Ambient gravity", "Extra +3g · Total +4g"],
]

var auto_start := true
var _fixture: Node3D
var _book: Ledger
var _queue: ChannelReceipt.TickQueue
var _receipts: Array[ChannelReceipt]
var _bodies: Dictionary[String, RigidBody3D]
var _supports: Dictionary[String, Support]
var _zones: Dictionary[String, Zone]
var _zone_edges: Dictionary[String, Node3D]
var _metrics: Dictionary
var _take := 0
var _age := -1
var _running := false
var _start: Vector3
var _beam_heights: Array[float]
var _readout: Label


func _ready() -> void:
	process_physics_priority = -120
	_readout = $HUD/Readout
	if auto_start:
		var take := 1
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--take="):
				take = clampi(arg.trim_prefix("--take=").to_int(), 1, HEADINGS.size())
		start_case(take)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			start_case(event.keycode - KEY_1 + 1)
		elif event.keycode == KEY_R and _take > 0:
			start_case(_take)


func start_case(take: int) -> void:
	if is_instance_valid(_fixture):
		_fixture.free()
	_fixture = Node3D.new()
	add_child(_fixture)
	_book = Ledger.new()
	_queue = ChannelReceipt.TickQueue.new()
	_receipts.clear()
	_bodies.clear()
	_supports.clear()
	_zones.clear()
	_zone_edges.clear()
	_beam_heights.clear()
	_metrics = {"setup_ok": true}
	_age = -1
	_take = take
	_running = true
	$HUD/Title.text = HEADINGS[take - 1][0]
	$HUD/Left.text = HEADINGS[take - 1][1]
	$HUD/Right.text = HEADINGS[take - 1][2]
	_readout.text = ""
	for side in [LEFT, RIGHT]:
		_floor(side)
	match take:
		1: _setup_contact()
		2: _setup_zero_g()
		3: _setup_upkeep()
		4: _setup_hypergravity()


func _mesh(parent: Node3D, point: Vector3, size: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = .84
	box.size = size
	box.material = material
	instance.mesh = box
	instance.position = point
	parent.add_child(instance)


func _collider(body: PhysicsBody3D, point: Vector3, size: Vector3, color: Color) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	_mesh(body, Vector3.ZERO, size, color)
	body.position = point
	_fixture.add_child(body)


func _floor(side: Vector3) -> void:
	_collider(StaticBody3D.new(), side + Vector3.DOWN * .18, Vector3(7.8, .36, 3.6), GROUND)
	for x in [-3., -2., -1., 0., 1., 2., 3.]:
		_mesh(_fixture, side + Vector3(x, .004, 0.), Vector3(.012, .008, 3.6), Color("#344a52"))


func _body(id: String, point: Vector3, size: Vector3, kg: float, color := STONE, radius := 0.) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = kg
	body.lock_rotation = true
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.
	body.continuous_cd = true
	body.set_meta("world_id", id)
	_collider(body, point, size, color)
	_bodies[id] = body
	var record := _book.create_world(id, "found", body)
	if radius > 0.:
		record.components["contact_radius_m"] = radius
	return body


func _patch(id: String, position: Vector3) -> void:
	var support := Support.new()
	support.position = position
	_fixture.add_child(support)
	_supports[id] = support
	_book.create_world(id, "found")
	var size := Vector3(3.5, .08, 1.25)
	var ok := support.configure(_book, id, size, 2200., 48_000., _queue)
	_metrics.setup_ok = _metrics.setup_ok and ok
	if ok:
		_mesh(support.surface, Vector3.DOWN * .04, size, GOLD)


func _zone(id: String, center: Vector3, size: Vector3, delta_y: float, opening_micro: int) -> Zone:
	var account := _book.open_account(id + "/mana", "mana", opening_micro)
	var zone := Zone.new()
	_fixture.add_child(zone)
	_zones[id] = zone
	var ok := zone.attach(_book, id, center, size, Vector3.UP * delta_y, account, _queue)
	_metrics.setup_ok = _metrics.setup_ok and ok
	var frame := Node3D.new()
	frame.position = center
	_fixture.add_child(frame)
	_zone_edges[id] = frame
	for a in [-.5, .5]:
		for b in [-.5, .5]:
			_mesh(frame, Vector3(0., a * size.y, b * size.z), Vector3(size.x, .018, .018), FIELD)
			_mesh(frame, Vector3(a * size.x, 0., b * size.z), Vector3(.018, size.y, .018), FIELD)
			_mesh(frame, Vector3(a * size.x, b * size.y, 0.), Vector3(.018, .018, size.z), FIELD)
	return zone


func _setup_contact() -> void:
	_patch("overload", LEFT + Vector3.UP * 1.8)
	_patch("local", RIGHT + Vector3.UP * 1.8)
	_body("control_slab", LEFT + Vector3(-.7, 2.25, 0.), SLAB_SIZE, 120., STONE, .45)
	_body("kept_slab", RIGHT + Vector3(-.7, 2.25, 0.), SLAB_SIZE, 120., STONE, .45)


func _setup_zero_g() -> void:
	var size := Vector3(2.8, .8, 2. / (2.8 * .8))
	_zone("empty", LEFT + Vector3.UP * 1.6, size, G, 52_000_000)
	_zone("loaded", RIGHT + Vector3.UP * 1.6, size, G, 52_000_000)
	for side in [LEFT, RIGHT]:
		for x in [-1.15, 1.15]:
			_collider(StaticBody3D.new(), side + Vector3(x, .51, 0.), Vector3(.31, 1.02, .88), GROUND.lightened(.2))
	_body("chip", RIGHT + Vector3(-.18, 1.78, -.26), Vector3.ONE * .07, .2, GOLD)
	_body("core", RIGHT + Vector3(.26, 1.4, .27), Vector3.ONE * .15, 120., GOLD)
	_body("beam", RIGHT + Vector3(-1.1, 1.6, 0.), Vector3(.27, .22, .3), BEAM_KG)


func _setup_upkeep() -> void:
	_zone("small", LEFT + Vector3.UP * 1.7, Vector3(2., 1., 1.), G, ZERO_G_2M_MICRO)
	_zone("large", RIGHT + Vector3.UP * 1.7, Vector3(2., 2., 2.), G, 4 * ZERO_G_2M_MICRO)
	_body("small_beam", LEFT + Vector3.UP * 1.7, Vector3(.7, .21, .32), BEAM_KG)
	_body("large_beam", RIGHT + Vector3.UP * 1.7, Vector3(.7, .21, .32), BEAM_KG)


func _setup_hypergravity() -> void:
	_zone("pressed", RIGHT + Vector3(.9, 1.6, 0.), Vector3(5.2, 3.2, 1.7), -3. * G, 90_000_000)
	for side in [LEFT, RIGHT]:
		var id := "control" if side == LEFT else "pressed"
		var hover := _body(id + "_float", side + Vector3(.2, 1.8, .62), Vector3.ONE * .24, 12., GOLD)
		hover.constant_force = Vector3.UP * hover.mass * G
		var shot := _body(id + "_shot", side + Vector3(-2.4, 2.2, -.35), Vector3.ONE * .2, 4.)
		shot.apply_central_impulse(Vector3.RIGHT * 7. * shot.mass)


func _physics_process(_dt: float) -> void:
	if not _running:
		return
	_age += 1
	_receipts.append_array(_queue.drain())
	match _take:
		1: _sample_contact()
		2: _sample_zero_g()
		3: _sample_upkeep()
		4: _sample_hypergravity()


func _sample_contact() -> void:
	if _age == 60:
		_start = _bodies.kept_slab.position
	if _age == 240:
		_metrics.slab_drift_3s_m = _bodies.kept_slab.position.distance_to(_start)
		_body("second_slab", LEFT + Vector3(.7, 2.25, 0.), SLAB_SIZE, 120., STONE, .45)
		_body("core", RIGHT + Vector3(.7, 2.25, 0.), Vector3.ONE * .15, 120., GOLD, .075)
	if _age != 340:
		return
	_metrics.slab_y_m = _bodies.kept_slab.position.y
	_metrics.slab_drift_after_puncture_m = _bodies.kept_slab.position.distance_to(_start)
	_metrics.core_y_m = _bodies.core.position.y
	_metrics.overload_slab_y_m = maxf(_bodies.control_slab.position.y, _bodies.second_slab.position.y)
	_metrics.local_load_ratio = _supports.local.load_ratio
	_metrics.overload_load_ratio = _supports.overload.load_ratio
	_metrics.punctured_ids = _supports.local.punctured_ids
	_metrics.normal_receipts = 0
	_metrics.puncture_receipts = 0
	_metrics.collapse_receipts = 0
	for receipt in _receipts:
		if receipt.changes.get("supported", false) and receipt.receivers == ["kept_slab"]:
			_metrics.normal_receipts += 1
			_metrics.slab_pressure_Pa = receipt.facts.pressure_Pa
		if receipt.capability == "structural_puncture" and receipt.receivers == ["core"]:
			_metrics.puncture_receipts += 1
			_metrics.core_pressure_Pa = receipt.facts.pressure_Pa
		if receipt.changes.get("support_collapsed", false):
			_metrics.collapse_receipts += 1
	_supports.overload.surface.hide()
	_finish("Core y %.2f m    ·    Slab y %.2f m" % [_metrics.core_y_m, _metrics.slab_y_m])


func _sample_zero_g() -> void:
	if _age == 60:
		_start = _bodies.beam.position
		_beam_heights.assign([_bodies.chip.position.y, _bodies.core.position.y, _start.y])
		_metrics.loaded_micro_1s = 52_000_000 - _book.account("loaded/mana").available_micro
		_metrics.empty_micro_1s = 52_000_000 - _book.account("empty/mana").available_micro
		_bodies.beam.apply_central_impulse(Vector3.RIGHT * 180.)
	if _age % 60 == 0 and _age > 60:
		_readout.text = "%.2f m travel    ·    %d s after 180 N·s impulse" % [
			_bodies.beam.position.x - _start.x, (_age - 60) / 60.]
	if _age != 3300:
		return
	_metrics.beam_travel_m = _bodies.beam.position.x - _start.x
	_metrics.beam_vx_m_s = _bodies.beam.linear_velocity.x
	_metrics.beam_flight_s = (_age - 60) / 60.
	_metrics.loaded_micro_total = _zones.loaded.spent_micro
	_metrics.empty_micro_total = _zones.empty.spent_micro
	_metrics.start_heights_m = _beam_heights.duplicate()
	_metrics.end_heights_m = [_bodies.chip.position.y, _bodies.core.position.y, _bodies.beam.position.y]
	_finish("%.2f m travel in %.0f s    ·    %d µmana/s in both domains" % [
		_metrics.beam_travel_m, _metrics.beam_flight_s, _metrics.loaded_micro_1s])


func _sample_upkeep() -> void:
	if _age == 60:
		_metrics.small_micro = ZERO_G_2M_MICRO - _book.account("small/mana").available_micro
		_metrics.large_micro = 4 * ZERO_G_2M_MICRO - _book.account("large/mana").available_micro
		_metrics.small_steps = _zones.small.funded_steps
		_metrics.large_steps = _zones.large.funded_steps
		_metrics.funded_y_m = _bodies.large_beam.position.y
	if _age == 61:
		_metrics.first_unpaid_vy_m_s = _bodies.large_beam.linear_velocity.y
		_metrics.ended_before_second_unpaid_step = not _zones.small.active and not _zones.large.active
	if _age != 126:
		return
	_metrics.beam_floor_y_m = _bodies.large_beam.position.y
	_metrics.end_receipts = _receipts.filter(func(r):
		return r.changes.get("field_ended", false) and r.facts.reason == "mana_exhausted").size()
	_finish("%d / %d µmana    ·    Beams fell on the first unpaid step" % [
		_metrics.small_micro, _metrics.large_micro])


func _sample_hypergravity() -> void:
	for id in ["control", "pressed"]:
		var shot := _bodies[id + "_shot"]
		var range_key: String = id + "_range_m"
		if not _metrics.has(range_key) and _age % 4 == 0:
			_mesh(_fixture, shot.position, Vector3.ONE * .035, FIELD if id == "pressed" else STONE)
		if not _metrics.has(range_key) and shot.position.y < .115:
			var side := LEFT if id == "control" else RIGHT
			_metrics[range_key] = shot.position.x - side.x + 2.4
			_mesh(_fixture, Vector3(shot.position.x, .025, shot.position.z), Vector3(.16, .05, .48), GOLD)
	if _age != 65:
		return
	_metrics.control_hover_y_m = _bodies.control_float.position.y
	_metrics.pressed_hover_y_m = _bodies.pressed_float.position.y
	_metrics.delta_y_m_s2 = _zones.pressed.delta_g_vec.y
	_finish("Landing range %.2f m / %.2f m    ·    Identical launch impulses" % [
		_metrics.get("control_range_m", 0.), _metrics.get("pressed_range_m", 0.)])


func _finish(readout: String) -> void:
	_running = false
	for body in _bodies.values():
		body.freeze = true
	for zone in _zones.values():
		zone.release()
	_readout.text = readout
	case_finished.emit(_take, _metrics.duplicate(true))
