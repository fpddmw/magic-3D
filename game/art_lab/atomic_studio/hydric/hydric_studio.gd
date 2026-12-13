extends Node3D
## AtomicStudio. The stage binds subjects to independent readout consumers.
## Initial specimens are physical starting stocks or paid input to the same bench.
const Bench = preload("water_bench.gd")
const SCRIM = preload("scrim.gdshader")
const TITLES := ["静水", "水股", "流痕", "水团", "薄冰", "厚冰", "尖晶", "晶簇", "凝固前沿", "融化前沿", "托举受力"]
const FOCUS := ["Surface", "Rill", "Brush", "Globe", "Shelf", "Shelf", "Needle", "Cluster", "Freeze", "Thaw", "Counterforce"]
const A := "res://art_kit/A_carriers/hydric/"
const C := "res://art_kit/C_dynamics/hydric/"
const DT := 1. / 60.
var bench: Bench
var rack: Node3D
var parts := []
var index := 7
var clay := false
var solo := true
var close_up := false
var paused := true
var camera := Camera3D.new()
var hud := CanvasLayer.new()
var header: Label
var details: Label
var keys: Label
var readings: Label
var pitch := 0.
var yaw := 0.
var zoom := 1.


func _ready() -> void:
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	var env := Environment.new()
	camera.environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ShaderMaterial.new()
	sky.shader = SCRIM
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("90a6be")
	env.ambient_light_energy = .53
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_light(Vector3(-48., -32., 0.), Color("fff4de"), 1.65)
	_light(Vector3(-23., 140., 0.), Color("b9dfff"), 2.1)
	add_child(hud)
	header = _label(65, 46, 48, "f7f2df")
	details = _label(67, 117, 23, "8acfcf")
	readings = _label(65, 892, 24, "f1dbad")
	keys = _label(65, 947, 22, "aebed2")
	select_part(index)


func _label(x: float, y: float, size: int, color: String) -> Label:
	var label := Label.new()
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["PingFang SC", "Noto Sans CJK SC", "Microsoft YaHei"])
	face.font_weight = 500
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(color))
	label.position = Vector2(x, y)
	hud.add_child(label)
	return label


func _light(angles: Vector3, color: Color, intensity: float) -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = angles
	sun.light_color = color
	sun.light_energy = intensity


func _mount(key: String, id: String, principal: bool) -> void:
	var folder := C if key in ["Freeze","Thaw","Counterforce","Brush"] else A
	var scene := load(folder + key + ".tscn") as PackedScene
	var part = scene.instantiate()
	var socket := Node3D.new()
	rack.add_child(socket)
	socket.add_child(part)
	part.subject = id
	part.set_clay(clay)
	bench.bus.published.connect(part.read)
	parts.append({"key": key, "node": part, "socket": socket, "principal": principal})


func select_part(which: int, empty := false) -> void:
	index = which
	if rack:
		rack.free()
		bench.free()
	parts.clear()
	rack = Node3D.new()
	add_child(rack)
	bench = Bench.new()
	add_child(bench)
	var where := Bench.Receiver.SURFACE
	var fill := 2_350_000_000
	if index in [1, 2, 3, 10]:
		where = Bench.Receiver.VOLUME
		fill = 0 if index in [1, 2] else 930_000_000
	elif index in [6, 7]:
		where = Bench.Receiver.ROOT
		fill = 850_000_000
	bench.setup(where, 0 if empty else fill)
	_mount("Surface", "basin", false)
	for mouth in bench.mouths:
		_mount("Globe", mouth.holder.world_id, false)
	for reach in bench.routes():
		_mount("Rill", reach.holder.world_id, true)
		_mount("Brush", reach.holder.world_id, true)
	match where:
		Bench.Receiver.SURFACE:
			for key in ["Surface", "Shelf", "Freeze", "Thaw"]:
				_mount(key, "tray", true)
		Bench.Receiver.VOLUME:
			_mount("Globe", "stock", true)
			_mount("Surface", "tray", false)
			_mount("Counterforce", "stock", true)
		Bench.Receiver.ROOT:
			_mount("Surface", "stock", false)
			_mount(FOCUS[index], "stock", true)
	if not empty and index in [1, 2]:
		bench.open = true
		bench.flux_kg_s = 360.
		for i in ceili(bench.reaches[0].duration / DT):
			bench.advance(DT)
	if not empty and index in [4, 5, 6, 7, 9]:
		bench.exchange(-142_000_000 if index == 4 else -roundi(.91 * fill), true)
	if not empty and index in [8, 9]:
		bench.contact_m = .63
		bench.heat = -1 if index == 8 else 1
		bench.thermal_kg_s = 310.
		if index == 8:
			bench.exchange(-330_000_000)
	bench.spin = index == 3
	bench.publish(DT)
	bench.advance(DT)
	bench.publish(DT)
	paused = true
	yaw = 0.
	pitch = 0.
	zoom = 1.
	refresh_view()


func refresh_view() -> void:
	for entry in parts:
		entry.socket.visible = not solo or (entry.principal and entry.key == FOCUS[index])
		if close_up:
			entry.socket.visible = entry.node.subject in ["tray","stock"]
		entry.node.set_clay(clay)
	var center := Vector3(-.22, .24, 0.)
	var size := 4.62
	var elevation := 14.
	var angle := 7.
	if close_up:
		center = bench.center
		if bench.receiver == Bench.Receiver.SURFACE:
			center = Bench.TRAY + Vector3.UP * .32
			size = 3.43
			elevation = 38.
			angle = -21.
		elif bench.receiver == Bench.Receiver.ROOT:
			center += Vector3.UP * (1.61 if index == 6 else 1.13)
			size = 5.1 if index == 6 else 3.82
			angle = 17.
		else:
			center.y = .02
			size = 2.99
	elif solo:
		match index:
			0, 4, 5, 8, 9:
				center = Bench.TRAY + Vector3.UP * .25
				size = 3.14
				elevation = 31.
				angle = -23.
			1, 2:
				center = Vector3(-.61, .12, 0.)
				size = 3.22
				elevation = 7.
				angle = -8.
			3, 10:
				center = bench.center - Vector3.UP * (.38 if index == 10 else 0.)
				size = 1.92 if index == 3 else 1.52
				elevation = 21. if index == 10 else 11.
				angle = -8.
			6, 7:
				center = Bench.TRAY + Vector3.UP * (1.64 if index == 6 else 1.2)
				size = 4.92 if index == 6 else 3.68
				elevation = 10.
				angle = 19.
	camera.size = size * zoom
	camera.v_offset = -.056 * camera.size if hud.visible else 0.
	var dir := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(clampf(elevation + pitch, -75., 85.)))
	camera.position = center + dir.rotated(Vector3.UP, deg_to_rad(angle + yaw)) * 10.
	camera.look_at(center)
	_update_text()


func _update_text() -> void:
	if not hud.visible:
		return
	header.text = ("冰水   /   " + TITLES[index]) if solo else "冰水   /   " + ["水面","闭合体","晶体"][bench.receiver] + "接收"
	details.text = "%s     ·     %s     ·     %s" % ["接收端" if close_up else ("单件" if solo else "组合"), "PURE CLAY" if clay else "参考光", "已暂停" if paused else "实时"]
	var source := "创生" if bench.manifest else "取水"
	var left := bench.hall.ledger.account("supply").available_micro if bench.manifest else bench.source.total_liquid_mg()
	readings.text = "%s余量  %.1f kg     %s  %s      持有  %.1f kg      其中冰  %.1f kg     %s" % [
		source, left / 1e6, ["低位", "侧方", "上空"][bench.entry], ("供水" if left > 0 else "已耗尽") if bench.open else "已关闭",
		bench.stock_mg()/1e6, bench.solid_mg()/1e6, ["热交换关闭", "加热", "冷却"][bench.heat]]
	if bench.receiver == Bench.Receiver.SURFACE:
		readings.text += "     接触半径  %.2f m     中心  (%.2f, %.2f)" % [bench.contact_m, bench.locus.x, bench.locus.y]
	elif bench.receiver == Bench.Receiver.VOLUME:
		readings.text += "     %s     角速度  %.2f rad/s     落池  %.1f kg" % [
			"托举" if bench.grant.is_active() else "已撤力", bench.stock.omega, bench.landed_mg / 1e6]
	keys.text = "0–9 及 −  选件      Tab  单件 / 组合      M  接收端      V  白模      空格  运行 / 暂停      U  空台      R  复位      H  隐藏界面      F9  返回\n"
	keys.text += "S  水源      E  入口      F  供水      C / X  冷却 / 加热（再按关闭）      方向键  移动冷热源      [ ]  半径      G  托举      Z  旋转      拖动 / 滚轮  调镜头"


func _physics_process(dt: float) -> void:
	if paused or not bench:
		return
	bench.locus += 1.1 * dt * Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	bench.locus = bench.locus.clamp(-Bench.AREA*.5, Bench.AREA*.5)
	bench.advance(dt)
	bench.publish(dt)
	_update_text()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= event.relative.x * .28
		pitch += event.relative.y * .23
		refresh_view()
	if event is InputEventMouseButton and event.pressed and event.button_index in [4, 5]:
		zoom = clampf(zoom * (.9 if event.button_index == 4 else 1.11), .38, 2.6)
		refresh_view()
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var k: int = event.physical_keycode if event.physical_keycode else event.keycode
	if k >= KEY_0 and k <= KEY_9:
		select_part(k - KEY_0)
		return
	match k:
		KEY_MINUS: select_part(10)
		KEY_F9:
			get_tree().change_scene_to_file("res://art_lab/atomic_studio/IceAtomStudio.tscn")
			return
		KEY_TAB:
			solo = not solo if not close_up else true
			close_up = false
		KEY_M:
			close_up = not close_up
			solo = false
		KEY_U:
			close_up = false
			solo = false
			select_part(index, true)
		KEY_V: clay = not clay
		KEY_H: hud.visible = not hud.visible
		KEY_R: select_part(index)
		KEY_SPACE: paused = not paused
		KEY_S: bench.manifest = not bench.manifest
		KEY_E: bench.entry = (bench.entry + 1) % bench.reaches.size()
		KEY_F: bench.open = not bench.open
		KEY_C: bench.heat = 0 if bench.heat < 0 else -1
		KEY_X: bench.heat = 0 if bench.heat > 0 else 1
		KEY_Z:
			if bench.receiver == Bench.Receiver.VOLUME:
				bench.spin = not bench.spin
		KEY_G:
			if bench.receiver == Bench.Receiver.VOLUME:
				bench.grant.suppress_relation(bench.grant.is_active())
		KEY_BRACKETLEFT: bench.contact_m = maxf(.08, bench.contact_m - .1)
		KEY_BRACKETRIGHT: bench.contact_m = minf(3., bench.contact_m + .1)
		_: return
	refresh_view()
