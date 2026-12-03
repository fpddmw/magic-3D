extends Node3D
## Fixed-input fixtures use the hall's production cast, world and host controllers.
const Masonry = preload("hall_stonework.gd")
const Template = preload("res://runtime/solid_template.gd")
const Solid = preload("res://world_law/proxies/rigid_proxy.gd")
const ArrayControl = preload("res://world_law/host_array.gd")
const Arc = preload("res://runtime/arc_cast.gd")
const Wave = preload("res://runtime/wave_cast.gd")
const ARC_DIR := "res://art_kit/families/F03_arc_blade/recipes/"
const WAVE_DIR := "res://art_kit/families/F04_wave/recipes/"
const TAKES := ["block", "panel", "direct", "graze", "release", "pressure", "optical", "ring",
	"windup_ice", "windup_pressure", "windup_optical", "vent_cut", "optical_control"]

# A reproducible socket takes the place of analog input in this court.
class Socket extends CharacterBody3D:
	var intent := ""
	var socket := Transform3D.IDENTITY
	func blade_socket() -> Transform3D: return socket
	func pose_weapon(_progress: float, _weight: float) -> void: pass
	func release_weapon(_pose := "") -> void: pass

var world := preload("res://world_law/hall_world.gd").new()
var stage := preload("res://art_lab/scenes/stage.gd").new()
var player := Socket.new()
var director := preload("res://art_kit/director.gd").new()
var camera := Camera3D.new()
var registry: Dictionary
var tariff: Dictionary
var mana := 300.
var take := "pressure"
var tick := 0
var stop := 220
var cast
var trial: Dictionary
var quote: Dictionary
var checks := {}
var audit := {}
var events: Array = []
var pieces: Array = []
var record
var stock: Solid
var split_queue
var rock: RigidBody3D
var rear: RigidBody3D
var shadow: RigidBody3D
var rear_start: Vector3
var shadow_start: Vector3
var post: StaticBody3D
var lifts: Array = []
var feet := {}
var lift_balance := {"mana": 300.}
var launch_tick := -1
var release_tick := -1
var released_at: Vector3
var releases := {}
var grounded := {}
var heights := {}
var visual_counts := {}
var last_tail := -1
var tail_at_cut := {}
var observed_tail := {}
var grounded_at_lift := {}
var drift := {}
var start_points := {}
var roll := {}
var lowest_transmission := 1.
var shadow_travel := 0.
var rear_travel := 0.
var observed_bins := {}
var detail_piece: RigidBody3D
var followed_center := Vector3.ZERO
var follow_distance := 5.
var severity := {}
var max_vram := 0
var max_draws := 0
var sample_dir := ""
var measure_pacing := false
var frame_times := PackedFloat64Array()
var prior_us := 0
var min_rock_vz := 0.
var last_contact_tick := -1

func data(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func cast_origin() -> Vector3: return player.socket.origin
func aim() -> Vector3: return -player.socket.basis.z

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sample-dir="):
			sample_dir = arg.trim_prefix("--sample-dir=")
		if arg == "--timing":
			measure_pacing = true
		if arg.begins_with("--take="):
			take = arg.trim_prefix("--take=")
	if take not in TAKES:
		get_tree().quit(2)
		return
	seed(1729)
	add_child(stage)
	if measure_pacing:
		get_window().borderless = true
		get_window().size = Vector2i(1920,1080)
	audit.stage = {"probes": stage.hall.find_children("*","ReflectionProbe",true,false).size(),
		"sconces":stage.hall.sconces.size(),"moon_energy":stage.moon.light_energy}
	add_child(world)
	add_child(player)
	add_child(director)
	add_child(camera)
	registry = data("res://data/magic_v0_3/registry.json")
	tariff = data("res://data/magic_v0_3/tariff.json")
	world.units = tariff.world_units
	world.director = director
	world.slots.caster = player
	world.controller_id(player)
	director.kit = registry.artkit
	_watch_visual_branch(self)
	var floor_body: StaticBody3D = stage.hall.find_children("*","StaticBody3D",true,false)[0]
	floor_body.set_meta("world_id", "floor")
	floor_body.set_meta("stiffness_grade", 2)
	setup_fixture()

func _watch_visual_branch(node: Node) -> void:
	if not node.child_entered_tree.is_connected(observe_visual):
		node.child_entered_tree.connect(observe_visual)
	for child in node.get_children():
		_watch_visual_branch(child)


func observe_visual(node: Node) -> void:
	_watch_visual_branch(node)
	var key := node.scene_file_path.get_file()
	if node is AudioStreamPlayer3D and node.stream:
		key = node.stream.resource_path.get_file()
	if not key.is_empty():
		visual_counts[key] = int(visual_counts.get(key, 0)) + 1

func view(eye: Vector3, target: Vector3, fov: float) -> void:
	camera.global_position = eye
	camera.look_at(target)
	camera.fov = fov
	camera.current = true

func pillar(p: Vector3, radius: float, height: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("stiffness_grade", 2)
	body.set_meta("world_id", "pillar")
	body.position = p
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var shaft := CylinderMesh.new()
	shaft.top_radius = radius * .92
	shaft.bottom_radius = radius
	shaft.height = height * .72
	shaft.radial_segments = 32
	var skin := MeshInstance3D.new()
	skin.mesh = shaft
	skin.material_override = stage.hall.mats.trim
	body.add_child(skin)
	var crown := Vector3(radius*2.08,height*.15,radius*2.08)
	for sign_y in [-1,1]:
		Masonry.fit(body, Masonry.PLINTH, crown, Vector3.UP * sign_y * (height-crown.y)*.5)
	world.add_child(body)
	return body

func stone(id: String, p: Vector3, kg: float, scale_m: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	var model = preload("res://art_kit/hosts/H01/models/granite_erratic.glb").instantiate()
	var source: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
	source.material_override = preload("res://art_kit/media/rock/rock_surface.tres")
	var collider := CollisionShape3D.new()
	var hull := source.mesh.create_convex_shape()
	var points := hull.points
	var ratio: float = scale_m / source.mesh.get_aabb().size.length()
	for i in points.size():
		points[i] = source.transform * points[i] * ratio
	hull.points = points
	collider.shape = hull
	body.add_child(collider)
	model.scale *= ratio
	body.add_child(model)
	body.mass = kg
	body.continuous_cd = true
	body.position = p
	body.set_meta("world_id", id)
	body.set_meta("stiffness_grade", 2)
	world.add_child(body)
	return body

func watch_solid(form: String, p: Vector3, size: float, basis := Basis.IDENTITY) -> void:
	stock = Template.spawn(world, "stock", "found", form, "ice", Transform3D(basis, p), size)
	record = stock.record
	split_queue = stock.receipts
	audit.template = form
	audit.issued_mg = world.ledger.lot_origin("stock/lot").issued_mg
	audit.cut_count = record.geometry.sections
	stock.fragment_spawned.connect(func(piece, _section):
		pieces.append(piece)
		start_points[piece.record.world_id] = piece.position)

func recipe(file: String) -> void:
	var folder := WAVE_DIR if file == "a4.json" else ARC_DIR
	trial = data(folder + file)
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string(folder + "catalog.json"))
	for row in catalog:
		if row.file == file and trial.contract == row.admitted_contract:
			quote = row.quote
	checks.sealed_quote = not quote.is_empty()

func setup_fixture() -> void:
	var at := Vector3(0, 1.5, 2.8)
	var direction := Vector3.FORWARD
	view(Vector3(4.5, 4.6, 5.3), Vector3(0, 1., 0), 41.)
	match take:
		"block":
			watch_solid("H01_block_chunks", Vector3(0, 4.2, 0), .57, Basis(Vector3.BACK, .16))
			stock.freeze = true
			view(Vector3(4.6, 3.5, 5.1), Vector3(0, 1.8, 0), 39.)
			stop = 398
		"panel":
			watch_solid("F08_panel_chunks", Vector3(0, .025, 0), .76)
			rock = stone("projectile", Vector3(.25, .76, 3.1), 55., .86)
			rock.freeze = true
			view(Vector3(3.8, 2.75, 5.7), Vector3(0, .82, .1), 39.)
			stop = 398
		"graze", "direct", "release", "windup_ice":
			recipe("v4.json")
			stop = 413
			if take == "graze":
				at = Vector3(-1.24, 1.25, .73)
				direction = Vector3(.04, .08, -1.).normalized()
				trial.front.speed_m_s = 3.
				view(Vector3(-3.6, 2.8, 3.6), Vector3(-.35, 1.05, .25), 36.)
			elif take == "release":
				at = Vector3(0, 2.8, 3.)
				direction = Vector3(0, .20, -1.).normalized()
				trial.front.speed_m_s = 4.
			if take != "release" and not take.begins_with("windup"):
				post = pillar(Vector3(0, 1.35, 0), .60, 2.7)
			else:
				view(Vector3(3.65, 3.65, 4.5), Vector3(0, 1.7, 1.15), 42.)
			watch_solid("F03_arc_chunks", at, .71, Basis.looking_at(direction, Vector3.UP))
			stock.freeze = true
			if take == "direct":
				view(Vector3(2.62,2.85,4.60), Vector3(-.05,1.25,.65), 36.)
			world.slots.target = stock
		"pressure", "optical", "optical_control", "vent_cut", "windup_pressure", "windup_optical":
			recipe("v3.json" if "optical" in take else "v2.json")
			trial.front.width_m = 4.
			trial.front.roll_deg = 0.
			trial.front.span_deg = 110.
			trial.front.speed_m_s = 4.
			trial.front.range_m = 7.6
			trial.front.kick_m_s = 3.5
			if take == "vent_cut":
				trial.front.range_m = 1.90
			if take == "optical_control":
				trial.art.distortion = 0.
			if not take.begins_with("windup"):
				post = pillar(Vector3(-1.42, 1.24, .25), .68, 2.48)
				# Put the optical sheet's centre line through the opaque column.
				if "optical" in take:
					at.x = -1.42
				rear = stone("open_target", Vector3(.85, at.y, -2.1), 1., .78)
				shadow = stone("shadow_target", Vector3(-1.42, at.y, -2.1), 1., .78)
				for b in [rear, shadow]: b.gravity_scale = 0.
				world.slots.observed_site = shadow
				view(Vector3(3.5, 6.1, 5.7), Vector3(-.30, 1.05, -.65), 48.)
			stop = 290
		"ring":
			recipe("a4.json")
			trial.front.range_m = 5.6
			at = Vector3(0, .6, 0)
			post = pillar(Vector3(1.9, .88, .51), .59, 1.76)
			rear = stone("open_target", Vector3(3.10, .14, -2.36), 1.35, .68)
			shadow = stone("shadow_target", Vector3(3.5, .14, .88), 1.35, .68)
			view(Vector3(.65, 9.8, 6.8), Vector3(.85, 0., -.3), 55.)
			stop = 246
	if take.begins_with("windup"):
		# Identical crop, geometry, pose and normalized preparation for the contact sheet.
		at = Vector3(0, 1.65, 0)
		trial.front.width_m = 4.
		trial.front.span_deg = 110.
		trial.front.roll_deg = 0.
		trial.art.form = "wide_crescent"
		trial.art.formation = "gather_in_place"
		trial.art.erase("edge_open_s")
		trial.art.weight = .35
		trial.art.erase("pressure_atom")
		if stock:
			stock.hide()
		stop = 15 + roundi((trial.contract.Contracts[0].max_s - trial.art.hold_s) * 60.) - 2
		view(Vector3(.1, 4.7, 2.9), at, 35.)
	player.socket = Transform3D(Basis.looking_at(direction, Vector3.UP), at)
	player.position = at

func receipts_from(queue) -> void:
	for r: ChannelReceipt in queue.drain():
		var row := {"tick": tick, "commit_tick": r.commit_tick, "id": r.receipt_id, "source": r.source, "receiver": r.receivers[0],
			"channel": r.channel, "facts": r.facts, "changes": r.changes, "locality": r.locality}
		events.append(row)
		if r.channel == "structure":
			last_contact_tick = tick
			severity = row

func sample_front() -> void:
	if not cast.active.has(trial.binding.flight) or not cast.front.has_method("segment_states"):
		return
	var states: Array = cast.front.segment_states()
	var carrier = cast.wave if cast is Wave else cast.effect
	if not is_instance_valid(carrier): return
	var gpu: PackedVector2Array = carrier.skin.get_shader_parameter("segment_states")
	var live := []
	var blocked := []
	for i in states.size():
		var s = states[i]
		if gpu[i] != Vector2(float(s.alive), s.disturbed):
			checks.read_only_shader_mirror = false
		if s.alive: live.append(i)
		elif not s.normal.is_zero_approx(): blocked.append(i)
	if not live.is_empty() and not blocked.is_empty():
		observed_bins = {"tick": tick, "live": live, "blocked": blocked, "distance_m": cast.front.distance}

func _physics_process(dt: float) -> void:
	tick += 1
	if tick == 15:
		if take == "panel":
			rock.freeze = false
			rock.linear_velocity = Vector3(0, 0, -17.)
		elif take == "block":
			stock.freeze = false
		else:
			cast = Wave.new() if take == "ring" else Arc.new()
			cast.trial = trial
			checks.cast_started = cast.setup(self, trial.contract, quote, 17)
			if rear:
				rear_start = rear.position
				shadow_start = shadow.position
			if take in ["pressure", "ring", "vent_cut"]: checks.read_only_shader_mirror = true
	if cast:
		var active_before: bool = not cast.active.is_empty()
		cast.step(dt)
		if take == "vent_cut" and active_before and cast.active.is_empty():
			for node in get_children():
				if node.scene_file_path.ends_with("pressure_dissipate.tscn"):
					tail_at_cut[node.get_instance_id()] = node.global_position
			audit.exit_tick = tick
		if take == "vent_cut" and tick == audit.get("exit_tick", -100) + 6:
			for id in tail_at_cut:
				var vent := instance_from_id(id) as GPUParticles3D
				if vent and not vent.local_coords and vent.global_position == tail_at_cut[id]:
					observed_tail[str(id)] = vent.global_position
		if take.begins_with("windup"):
			if tick == stop:
				audit.windup = str(cast.effect.skin.get_shader_parameter("windup_shape"))
				audit.envelope = cast.effect.skin.get_shader_parameter("windup_envelope")
				checks.visible_windup = cast.effect.reveal > .25 and audit.envelope > .6
		elif take in ["ring", "pressure", "vent_cut"]:
			sample_front()
		if cast is Arc and cast.in_flight and launch_tick < 0:
			launch_tick = tick
			if take == "release":
				stock.angular_velocity = Vector3(.45, .7, .8) # Measured initial spin in this take.
		if take == "release" and tick == launch_tick + 8 and launch_tick > 0 and is_instance_valid(stock):
			released_at = stock.position
			var v := stock.linear_velocity
			var w := stock.angular_velocity
			var granted := stock.control_grant != null
			cast.input_event("release")
			release_tick = tick
			releases = {"before_v": v, "after_v": stock.linear_velocity, "before_w": w, "after_w": stock.angular_velocity,
				"position": released_at, "tick": tick}
			checks.inertial_cut = granted and not stock.control_grant and stock.linear_velocity == v and stock.angular_velocity == w and w.length() > .1
		if take == "release" and release_tick > 0 and tick == release_tick + 12 and is_instance_valid(stock):
			releases.later_position = stock.position
			releases.later_v = stock.linear_velocity
			checks.ballistic = stock.position.z < released_at.z - .5 and stock.linear_velocity.y < releases.before_v.y - 1.6
		if "optical" in take:
			lowest_transmission = minf(lowest_transmission, world.sight_transmission(Vector3(-1.42, 1.5, -.65), Vector3(-1.42, 1.5, -1.68)))
		receipts_from(cast.channel_receipts)
	if split_queue: receipts_from(split_queue)
	if rock and take == "panel" and tick in range(16, 78):
		if tick == 16: min_rock_vz = rock.linear_velocity.z
		audit.projectile_post_vz = rock.linear_velocity.z
		audit.projectile_min_z = minf(audit.get("projectile_min_z", 3.1), rock.position.z)
	if take == "ring" and tick in [110, 130, 144, 151]:
		var pixel := camera.unproject_position(rear.position)
		audit["rear_pixel_%d" % tick] = [pixel.x, pixel.y]
	if shadow and tick > 15:
		rear_travel = maxf(rear_travel, Vector2(rear.position.x - rear_start.x, rear.position.z - rear_start.z).length())
		shadow_travel = maxf(shadow_travel, Vector2(shadow.position.x - shadow_start.x, shadow.position.z - shadow_start.z).length())
	for piece in pieces:
		var id: String = piece.record.world_id
		if heights.is_empty():
			drift[id] = maxf(drift.get(id, 0.), piece.position.distance_to(start_points[id]))
			roll[id] = maxf(roll.get(id, 0.), piece.angular_velocity.length())
		if piece.get_colliding_bodies().any(func(b): return b.get_meta("world_id", "") == "floor"):
			grounded[id] = true
		if heights.has(id):
			heights[id] = maxf(heights[id], piece.position.y - feet[id])
	if tick == stop - 115 and not pieces.is_empty() and not take.begins_with("windup"):
		begin_lifts()
	for control in lifts:
		control.step(dt)
	if tick == stop - 10:
		for control in lifts: control.interrupt()
	if last_contact_tick > 0 and tick == last_contact_tick + 3:
		for node in world.get_children():
			if node is GPUParticles3D and not node.local_coords and node.scene_file_path.ends_with("ice_shatter_burst.tscn"):
				last_tail = tick
	if DisplayServer.get_name() != "headless":
		max_vram = maxi(max_vram, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		max_draws = maxi(max_draws, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if take == "block" and pieces.is_empty() and is_instance_valid(stock):
		var center := stock.global_position
		view(center + Vector3(1.55, .78, 2.25), center, 35.)
	if not pieces.is_empty() and last_contact_tick > 0:
		frame_debris(dt)
	if not sample_dir.is_empty() and "optical" in take and tick in [10, 142]:
		RenderingServer.frame_post_draw.connect(save_sample.bind(tick), CONNECT_ONE_SHOT)
	if tick >= stop:
		finish()

func save_sample(at_tick: int) -> void:
	var path := sample_dir.path_join("%s_%d.png" % [take, at_tick])
	var frame := get_viewport().get_texture().get_image()
	if frame.save_png(path) != OK:
		push_error("Cannot save optical control frame " + path)

func _process(_dt: float) -> void:
	if not measure_pacing: return
	var now := Time.get_ticks_usec()
	if tick > 30 and prior_us > 0:
		frame_times.append((now - prior_us) / 1000.)
	prior_us = now


func frame_debris(dt: float) -> void:
	# A close tracking shot favours the bulk of the lot. Keep the camera inside
	# the nave so pillars and hanging banners cannot occlude the pickup.
	var center := Vector3.ZERO
	var kg := 0.
	for piece in pieces:
		center += piece.position * piece.mass
		kg += piece.mass
	center /= kg
	var variance := 0.
	for piece in pieces:
		variance += piece.mass * piece.position.distance_squared_to(center) / kg
	var axis := Vector3(-.23 if take == "graze" else .23, .52, .82).normalized()
	if tick <= last_contact_tick + 1:
		followed_center = center
		follow_distance = camera.position.distance_to(center)
	followed_center = followed_center.lerp(center, 1. - exp(-6. * dt))
	var framing := clampf(sqrt(variance) * 2.5 + 1.1, 2.6, 6.)
	follow_distance = lerpf(follow_distance, framing, 1. - exp(-3. * dt))
	# After the wide floor inventory, follow a surviving original shard into the lift.
	if take in ["block","direct"] and tick >= stop - 150:
		if not is_instance_valid(detail_piece):
			for piece in pieces:
				if not detail_piece or piece.mass > detail_piece.mass: detail_piece = piece
		var detail := smoothstep(0.,38.,float(tick - (stop-150)))
		followed_center = followed_center.lerp(detail_piece.global_position, detail)
		follow_distance = lerpf(follow_distance, 2.0 if take == "block" else 1.50, detail)
		axis = axis.lerp(Vector3(.2,.75,.63).normalized(),detail).normalized()
	var eye := followed_center + axis * follow_distance
	eye.x = clampf(eye.x, -4.5, 4.5)
	camera.position = camera.position.lerp(eye, 1. - exp(-7. * dt))
	camera.look_at(followed_center)


func begin_lifts() -> void:
	grounded_at_lift = grounded.duplicate()
	var cfg := data("res://art_kit/families/F10_array/b1.json")
	for piece in pieces:
		var id: String = piece.record.world_id
		feet[id] = piece.position.y
		heights[id] = 0.
		var control := ArrayControl.new()
		control.begin([piece], piece.position, cfg, 1, lift_balance, world.controller_id(player))
		lifts.append(control)

func finish() -> void:
	set_physics_process(false)
	if cast and take.begins_with("windup"):
		cast.input_event("interrupt")
	elif take in ["block", "panel", "direct", "release", "graze"]:
		var expected := int(audit.cut_count)
		var total := 0
		for piece in pieces: total += int(piece.record.content.lot.get("stock/lot", 0))
		audit.merge({"parts": pieces.size(), "sum_mg": total, "ground_contacts": grounded.keys(),
			"J01_rise_m": heights, "J01_mana": 300. - float(lift_balance.mana), "split": severity,
			"cut": releases, "tail_tick": last_tail, "fragment_travel_m": drift, "fragment_peak_spin_rad_s": roll,
			"fragments": pieces.map(func(p): return {"id": p.record.world_id, "mg": p.record.content.lot["stock/lot"], "mass_kg": p.mass})})
		if take != "graze" or not pieces.is_empty():
			checks.real_partition = pieces.size() == expected and total == audit.issued_mg and record.engine_binding == null and record.content.lot.is_empty()
			checks.world_tail = last_tail > last_contact_tick and last_contact_tick > 0
			checks.authored_chunks = pieces.size() == expected and pieces.all(func(p):
				var hull = p.get_child(0).shape
				var mesh = p.get_child(1).mesh
				return hull is ConvexPolygonShape3D and mesh.surface_get_material(0).resource_path.ends_with("ice_surface.tres") and mesh.surface_get_material(1).resource_path.ends_with("ice_fracture.tres"))
			checks.all_grounded = grounded_at_lift.size() == expected
			checks.all_picked_up = heights.size() == expected and heights.values().all(func(v): return v > .25) and float(lift_balance.mana) < 300.
		if take == "graze":
			checks.glancing_bounce = events.any(func(e): return e.receiver == "pillar" and e.facts.load_score < e.facts.threshold and e.changes.get("deflected", false))
			checks.surface_feedback = visual_counts.has_all(["ice_scrape.wav", "frost_attach.tscn"])
		else:
			var wanted: String = {"panel":"projectile", "direct":"pillar"}.get(take, "floor")
			checks.expected_impact = severity.get("facts", {}).get("collider_id") == wanted
		if take == "panel":
			audit.projectile_initial_vz = min_rock_vz
			checks.wall_slows_rock = min_rock_vz < -10. and audit.projectile_post_vz > .5 * min_rock_vz
	else:
		var hits := events.filter(func(e): return e.changes.has("applied_impulse_Ns"))
		var blocks := events.filter(func(e): return e.changes.get("local_block", false))
		audit.merge({"rear_travel_m":rear_travel, "shadow_travel_m":shadow_travel, "partial_front":observed_bins})
		if "optical" in take:
			audit.transmission = lowest_transmission
			audit.form_distance = cast.front.distance
			checks.behind_pillar = is_equal_approx(lowest_transmission, cast.front.transmission) and lowest_transmission < 1.
			checks.range_only = cast.exit_reason == "completed" and is_equal_approx(cast.front.distance, trial.front.range_m)
			checks.pure_optics = not events.is_empty() and events.all(func(e): return e.channel == "optical") and rear_travel < .001 and shadow_travel < .001 and world.optical.is_empty()
			checks.no_impact_art = not visual_counts.has("pressure_dissipate.tscn") and not visual_counts.has("X06_contact_spark.tscn")
		else:
			var spent := 0.
			for e in hits: spent += e.changes.applied_impulse_Ns.length()
			for e in blocks: spent += float(e.changes.dissipated_Ns)
			audit.budget = {"committed":quote.total_impulse_budget, "spent":spent, "remaining":cast.front.remaining_capacity}
			if take == "vent_cut":
				checks.tail_anchored_after_exit = observed_tail.size() > 0 and cast.exit_reason == "completed"
				audit.vent_positions_after_exit = observed_tail.values()
			else:
				checks.one_delivery = hits.size() == 1 and hits[0].receiver == "open_target"
				checks.shadow_protected = rear_travel > .3 and shadow_travel < .12
			checks.partial_gap = not observed_bins.is_empty() and blocks.size() > 0 and blocks.all(func(e): return e.receiver == "pillar")
			checks.finite_budget = absf(quote.total_impulse_budget - spent - cast.front.remaining_capacity) < .00001
			checks.world_vent = visual_counts.get("pressure_dissipate.tscn", 0) == blocks.size() and not visual_counts.has("X06_contact_spark.tscn")
	audit.merge({"take":take, "checks":checks, "events":events, "visuals":visual_counts, "ticks":tick,
		"launch_tick":launch_tick, "mana_end":mana, "peak_renderer_bytes":max_vram, "peak_draw_calls":max_draws})
	if measure_pacing and not frame_times.is_empty():
		frame_times.sort()
		var n := frame_times.size()
		var elapsed_ms := 0.
		for ms in frame_times: elapsed_ms += ms
		audit.pacing = {"n": n, "mean_fps": n * 1000. / elapsed_ms,
			"median_ms": frame_times[n / 2], "p95_ms": frame_times[floori(.95 * (n - 1))],
			"max_ms": frame_times[-1], "over_33ms": Array(frame_times).filter(func(ms): return ms > 1000./30.).size(),
			"over_100ms": Array(frame_times).filter(func(ms): return ms > 100.).size(),
			"vsync_mode":DisplayServer.window_get_vsync_mode(), "viewport": str(get_viewport().get_texture().get_size())}
	print("WA_B1 ", JSON.stringify(json_value(audit)))
	var tree := get_tree()
	var code := 1 if checks.values().has(false) else 0
	if DisplayServer.get_name() == "headless":
		# Let the renderer retire queued particle materials before server shutdown.
		for child in get_children():
			child.queue_free()
		await tree.process_frame
		await tree.process_frame
	tree.quit(code)

func json_value(value):
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = json_value(value[key])
		return result
	if value is Array:
		return value.map(json_value)
	return value
