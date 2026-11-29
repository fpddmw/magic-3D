extends Node3D
## Reproducible inputs to production providers. Art only consumes their outputs.
const Masonry = preload("res://art_lab/wa_b1/hall_stonework.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Support = preload("res://world_law/capabilities/mechanical_support.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Player = preload("res://runtime/player.gd")
const VEIL = preload("res://art_kit/families/F08_open_veil/F08_open_veil.tscn")
const MEDIA := "res://art_kit/media/"
var book := Ledger.new()
var queue := ChannelReceipt.TickQueue.new()
var flow := Flow.new(book, queue)
var heat := Thermal.new(flow)
var stage := preload("res://art_lab/scenes/stage.gd").new()
var camera := Camera3D.new()
var player: Player
var yaw := 0.
var take: String
var tick := 0
var stop := 300
var caption := Label.new()
var subhead := Label.new()
var checks := {}
var audit := {}
var history := []
var accounts := {}
var samples := []
var timing := false
var frame_ms := PackedFloat64Array()
var previous_us := 0
var vram_peak := 0
var static_peak := 0

func _ready() -> void:
	add_child(stage)
	audit.stage = {"probes":stage.hall.find_children("*","ReflectionProbe",true,false).size(),
		"sconces":stage.hall.sconces.size(),"moon_energy":stage.moon.light_energy}
	var floor_body: StaticBody3D = stage.hall.find_children("*", "StaticBody3D", true, false)[0]
	floor_body.set_meta("world_id", "pavement")
	book.create_world("pavement", "architecture", floor_body)
	book.create_world("caster", "world")
	book.create_world("rescuer", "world")
	add_child(camera)
	camera.current = true
	camera.make_current()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	for label in [caption, subhead]:
		overlay.add_child(label)
		label.position = Vector2(56, 42 if label == caption else 104)
		label.add_theme_font_size_override("font_size", 43 if label == caption else 27)
		label.add_theme_color_override("font_color", Color("#fff0d8") if label == caption else Color("#dbebe9"))
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .92))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.add_theme_constant_override("shadow_outline_size", 4)
	timing = "--timing" in OS.get_cmdline_user_args()
	if timing:
		get_window().borderless = true
		get_window().size = Vector2i(1920, 1080)
	build()

func build() -> void: pass
func advance() -> void: pass
func react(_r: ChannelReceipt) -> void: pass
func examine() -> void: pass
func aim() -> Vector3: return player.facing
func mobility() -> float: return 1.

func view(eye: Vector3, focus: Vector3, fov := 38.) -> void:
	camera.position = eye
	camera.look_at(focus)
	camera.fov = fov

func note(message: String) -> void:
	subhead.text = message
	history.append({"tick": tick, "event": message})

func check(id: String, ok: bool) -> void:
	checks[id] = ok and checks.get(id, true)

func spawn_player(pos: Vector3) -> Player:
	player = Player.new()
	player.position = pos
	player.arena = self
	player.set_meta("world_id", "walker")
	add_child(player)
	player.wear_astronomer()
	for item in player.grip.get_children():
		if item is MeshInstance3D: item.hide()
	player.add_child(preload("walker_pose.gd").new())
	audit.walker_art = player.artist.artist.scene_file_path
	check("production_walker_art", audit.walker_art == "res://assets/models/astronomer.glb" and not player.figure.visible)
	book.create_world("walker", "world", player)
	return player

func cell(id: String, pos: Vector3, cap: int, footprint: Vector2) -> Pool:
	var p := Pool.new()
	p.position = pos
	add_child(p)
	check("cell/" + id, p.configure(flow, id, cap, footprint))
	return p

func issue(id: String, lot: String, medium: String, mg: int) -> void:
	check("issued/" + lot, book.issue_lot(id, lot, medium, mg))

func thermal_account(id: String, opening: int) -> void:
	book.open_account(id, "thermal_J", opening)
	accounts[id] = {"opening_uJ": opening, "sensible_uJ": 0, "latent_uJ": 0, "absolute_exchange_uJ": 0}

func grant(id: String, holder: String, ability: String, limit: float, supplier := "caster", subject := "") -> Grant:
	var g := Grant.new()
	add_child(g)
	var a := book.open_account(id + "/capacity", "support_capacity", roundi(limit * 1e6))
	check("grant/" + id, g.grant_capability(book, id, supplier, holder, ability, limit, a, 0, queue, subject))
	return g

func patch(id: String, pos: Vector3, size: Vector3, limit: float, g: Grant = null) -> Support:
	var support := Support.new()
	support.position = pos
	add_child(support)
	check("support/" + id, support.attach(book, id, size, limit, false, queue, g))
	return support

func mesh_on(parent: Node3D, mesh: Mesh, surface: Material) -> MeshInstance3D:
	var skin := MeshInstance3D.new()
	skin.mesh = mesh
	skin.material_override = surface
	parent.add_child(skin)
	return skin

func box_collider(body: PhysicsBody3D, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

func slab(id: String, pos: Vector3, size: Vector3, art: PackedScene = Masonry.PLINTH) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.set_meta("world_id", id)
	b.position = pos
	box_collider(b, size)
	if art: Masonry.fit(b, art, size)
	add_child(b)
	book.create_world(id, "architecture", b)
	return b

## Fit each imported host and its convex collider in the same body-local frame.
func specimen(id: String, model: String, pos: Vector3, size: Vector3, kg: float, medium: String, fixed := false) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.position = pos
	b.freeze = fixed
	b.mass = kg
	b.set_meta("world_id", id)
	var scene: Node3D = load("res://art_kit/hosts/H01/models/" + model + ".glb").instantiate()
	var source: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var bounds := source.mesh.get_aabb()
	var scale_by := size / bounds.size
	var fit := Transform3D(Basis.IDENTITY.scaled(scale_by), -bounds.get_center() * scale_by)
	var hull := source.mesh.create_convex_shape()
	var pts := hull.points
	for i in pts.size():
		pts[i] = fit * pts[i]
	hull.points = pts
	var col := CollisionShape3D.new()
	col.shape = hull
	b.add_child(col)
	var skin := MeshInstance3D.new()
	skin.mesh = source.mesh
	if medium == "rock": skin.material_override = preload("res://art_kit/media/rock/rock_surface.tres")
	skin.transform = fit
	b.add_child(skin)
	scene.free()
	add_child(b)
	var record := book.create_world(id, "world", b)
	record.components.medium_profile = medium
	issue(id, id + "/lot", medium, roundi(kg * 1e6))
	return b

func water_skin(parent: Node3D, size: Vector2, level: float) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = size
	var skin := mesh_on(parent, plane, preload("res://art_kit/media/water/water_surface.tres"))
	skin.position.y = level
	return skin

func veil(pos: Vector3, medium: String, horizontal: bool) -> Node3D:
	var v := VEIL.instantiate()
	add_child(v)
	v.configure("P19", "FlatVeil")
	if not medium.is_empty():
		v.set_medium_visual(load(MEDIA + medium))
	v.position = pos
	if horizontal:
		v.rotation.x = PI / 2.
	v.enter("F08-04", 1.)
	return v

func fx(uri: String, at: Vector3) -> Node3D:
	var instance: Node3D = load(MEDIA + uri).instantiate()
	instance.position = at
	add_child(instance)
	return instance

func sound(uri: String, at: Vector3, db := -5.) -> void:
	var stream: AudioStreamWAV = load(MEDIA + uri)
	if DisplayServer.get_name() == "headless": return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	audio.position = at
	audio.volume_db = db
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()

func _physics_process(_dt: float) -> void:
	tick += 1
	for r in queue.drain():
		check("valid_receipts", r.is_valid())
		if r.channel == "thermal" and r.account_refs.size() == 1:
			var a: Dictionary = accounts[r.account_refs[0]]
			a.sensible_uJ += r.changes.sensible_micro_J
			a.latent_uJ += r.changes.latent_micro_J
			a.absolute_exchange_uJ += absi(r.changes.sensible_micro_J + r.changes.latent_micro_J)
		react(r)
	advance()
	if tick == stop:
		examine()
		audit.lots = book.lot_balances()
		for lot in audit.lots:
			check("mass/" + lot, audit.lots[lot].issued_mg == audit.lots[lot].balance_mg)
		for id in accounts:
			var a: Dictionary = accounts[id]
			a.closing_uJ = book.account(id).available_micro
			a.residual_uJ = a.opening_uJ - a.closing_uJ - a.absolute_exchange_uJ
			check("enthalpy/" + id, a.residual_uJ == 0)
		audit.accounts = accounts
		audit.events = history
		audit.samples = samples
		if timing and frame_ms.size() > 1:
			var wall_ms := 0.
			for ms in frame_ms:
				wall_ms += ms
			frame_ms.sort()
			audit.performance = {"frames": frame_ms.size(), "mean_fps": 1000. * frame_ms.size() / wall_ms,
				"p50_ms": frame_ms[frame_ms.size() >> 1], "p95_ms": frame_ms[floori(.95 * frame_ms.size())],
				"max_ms": frame_ms[-1], "over_33ms": Array(frame_ms).filter(func(ms): return ms > 1000./30.).size(),
				"over_100ms": Array(frame_ms).filter(func(ms): return ms > 100.).size(), "render_bytes_peak": vram_peak, "static_bytes_peak": static_peak,
				"adapter": RenderingServer.get_video_adapter_name(), "vsync_mode": DisplayServer.window_get_vsync_mode(),
				"window_px": [get_window().size.x, get_window().size.y],
				"viewport_px": [get_viewport().get_texture().get_width(), get_viewport().get_texture().get_height()]}
		print("WA_B2 ", JSON.stringify({"take": take, "ticks": tick, "checks": checks, "audit": audit}))
		Input.action_release("move_right")
		Input.action_release("move_left")
		set_physics_process(false)
		var tree := get_tree()
		if DisplayServer.get_name() == "headless":
			for child in get_children(): child.queue_free()
			await tree.process_frame
			await tree.process_frame
		tree.quit(1 if false in checks.values() else 0)

func _process(_dt: float) -> void:
	if timing and tick >= 30:
		var now := Time.get_ticks_usec()
		if previous_us:
			frame_ms.append((now - previous_us) / 1000.)
		previous_us = now
		vram_peak = maxi(vram_peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		static_peak = maxi(static_peak, OS.get_static_memory_usage())
