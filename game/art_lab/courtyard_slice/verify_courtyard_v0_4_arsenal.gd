extends SceneTree
## The production court, one HallWorld and one ledger for the entire run.
const Court = preload("CourtyardSlice.tscn")
const Finish = preload("courtyard_surface_finish.gd")
const OUT := "res://../.local/courtyard_build/arsenal_v0_4/audit.json"

var court
var world
var book
var checks := {}
var facts := {}
var _capture_path := ""
var _views: Array[Image]
var _camera_poses: Array[Transform3D]
var _strip: Array[Image]
var _strip_beats: Array[String]


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, passed: bool) -> void:
	checks[name] = passed
	if not passed:
		printerr("COURTYARD ARSENAL FAIL ", name)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _until(test: Callable, limit: int) -> bool:
	for i in limit:
		if test.call() == true:
			return true
		await physics_frame
	return test.call() == true


func _settled() -> bool:
	return not court.stage.spec and court.mage._action == &""


func _mass_error() -> int:
	var error := 0
	for lot in book.lot_balances().values():
		error += absi(lot.issued_mg - lot.balance_mg)
	return error


func _v(p: Vector3) -> Array[float]:
	return [p.x,p.y,p.z]


func _start(id: StringName, target: Vector3) -> bool:
	return court.start_spell(id, target) and court.world == world and court.world.ledger == book


func _aim_button(id: StringName, target: Vector3, pressed: bool) -> void:
	court.preview_recipe = String(id)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	event.position = court.lens.camera.unproject_position(target)
	court._input(event)


func _actors(mage_at: Vector3, knight_at: Vector3) -> void:
	for actor in [court.mage,court.knight]:
		actor.global_position = (mage_at if actor == court.mage else knight_at) + Vector3.UP * .015
		actor.velocity = Vector3.ZERO
		actor._drive = Vector3.ZERO
		actor._kick = Vector3.ZERO
	court.knight.target = null
	court.knight._set_state(&"idle")


func _compression() -> void:
	var empty := Vector3(-2.30,0.,3.4)
	court.set_playable(true)
	court.knight.target = null
	_aim_button(&"gravity_horizon_ritual", empty, true)
	await _ticks(82)
	var no_stock: bool = court.channel_live() and court.law.audit.get("compression_mass_mg",-1) == 0
	var empty_bus: Dictionary = court.stage.readout_bus.latest(&"compression_phase")
	await _view()
	_aim_button(&"gravity_horizon_ritual", empty, false)
	court.set_playable(false)
	var empty_release: Dictionary = court.law.audit.get("compression_release",{})
	_check("4 holds on empty ground and releases no body", no_stock and empty_bus.get("phase_index",-1) == 0
		and empty_release.get("mass_mg",-1) == 0 and empty_release.get("product_id","missing").is_empty()
		and court.law.audit.get("channel_end_reason") == "released")
	facts.empty = court.law.audit.duplicate(true)
	await _until(_settled, 240)

	var fed := Vector3(-4.40,0.,-2.95)
	_check("4 opens the fed source on the same ledger", _start(&"gravity_horizon_ritual",fed))
	var peak_light := 0.
	var kept_pitch := true
	var stream_bound := false
	var molten_view := false
	var progress_bound := false
	for i in 455:
		await physics_frame
		if not court.channel_live():
			break
		kept_pitch = kept_pitch and absf(court.lens._pitch - 52.5) < .01 and is_equal_approx(court.lens.camera.fov,30.)
		peak_light = maxf(peak_light,float(court.stage.readout_presentation().get("radiative_light_energy",0.)))
		var packet: Dictionary = court.stage.readout_bus.latest(&"compression_phase")
		progress_bound = progress_bound or packet.has_all(["compaction_progress","melt_nucleation",
			"degenerate_crush","redshift_quench","horizon_closure"])
		if not molten_view and ((packet.get("phase") == &"molten_reactor" and float(packet.get("melt_nucleation", 0.0)) >= 0.68 and peak_light > 1.2) or (packet.get("phase") == &"degenerate_core" and peak_light > 0.65)):
			molten_view = true
			await _view()
		var stream: Dictionary = court.stage.readout_bus.latest(&"comminution_stream")
		stream_bound = stream_bound or stream.get("total_in_flight_mg",0) > 0
	if court.channel_live():
		court.end_channel()
	await _ticks(1)
	var audit: Dictionary = court.law.audit
	var phases: Array = audit.get("phase_order",[])
	var output: Dictionary = audit.get("compression_release",{})
	var residue: RigidBody3D = court.law.arsenal.last_product
	_check("fed compression visits all five states and radiates through the molten phase",
		phases == ["bare_well","compacted_solid","molten_reactor","degenerate_core","horizon_collapsed"]
		and audit.get("radiative_peak_W",0.) > 0. and peak_light > 0. and output.get("shock_micro_J",0) > 0)
	_check("same view and real S10 live stream during the hold", kept_pitch and stream_bound and progress_bound
		and audit.get("peak_shards",0) > 0 and audit.get("compression_readouts",0) > 30)
	_check("released material stays in a dense live Jolt body with exact lot custody", is_instance_valid(residue)
		and output.get("mass_mg",0) >= 100_000_000 and _mass_error() == 0
		and book.world(output.product_id).engine_binding == residue)
	facts.fed = audit.duplicate(true)
	facts.fed.peak_view_light = peak_light
	facts.fed.total_lot_error_mg = _mass_error()


func _combo() -> void:
	await _until(_settled, 240)
	var id: String = court.law.arsenal.last_release.get("product_id","")
	var core: RigidBody3D = court.law.arsenal.last_product
	if not is_instance_valid(core):
		_check("B1 reuses the real compressed product", false)
		return
	var screen: Node3D = court.law.arsenal.screen
	var screen_enabled: bool = court.toggle_test_screen()
	var target := Vector3(-1.28,0.,screen.global_position.z)
	_actors(Vector3(-3.3,0.,-.8), target)
	await _ticks(15)
	facts.combo_start = {"core":_v(core.global_position),"screen":_v(screen.global_position),
		"knight":_v(court.knight.global_position),"id":id,"radius_m":book.world(id).components.contact_radius_m}
	_check("B1 reuses the real compressed product", _start(&"b1", target)
		and await _until(func(): return id in court.law.audit.guided_ids, 160))
	var saw_puncture := false
	var path: Array = []
	var poise_floor: float = court.knight.poise
	var framed_lift := false
	for i in 200:
		await physics_frame
		if i % 3 == 0:
			path.append(_v(core.global_position))
		if not framed_lift and core.global_position.y > 1.15:
			framed_lift = true
			_strip_view("B1 lifted the dense core",Vector3(-2.65,0.,-2.55))
		saw_puncture = saw_puncture or id in court.law.audit.get("puncture_receivers",[])
		poise_floor = minf(poise_floor,court.knight.poise)
		if court.law.audit.rock_contacts.any(func(hit): return hit.body == id and hit.receiver == "knight"):
			break
	_strip_view("B1 punctured the screen and hit the knight",Vector3(-2.65,0.,-2.55))
	var a: Dictionary = court.law.audit
	_check("dense core opens only its own collision pair on the ordinary screen", saw_puncture and screen_enabled
		and id in screen.punctured_ids and not screen.collapsed and a.get("puncture_pressure_Pa",0.) > 48_000.)
	_check("puncture precedes real knight contact and poise loss", a.rock_contacts.any(func(hit):
		return (hit.body == id and hit.receiver == "knight" and hit.actor_stagger
			and hit.get("poise_before",0.) > hit.get("poise_after",0.)
			and hit.get("tick",0) >= a.get("puncture_tick",1))) and poise_floor < 50.)
	facts.combo = a.duplicate(true)
	facts.combo.final_core = _v(core.global_position)
	facts.combo.poise_min = poise_floor
	facts.combo.trajectory_m = path
	await _until(_settled, 240)


func _zero_g() -> void:
	var stock: RigidBody3D = court.law.arsenal.stock
	var anchor := Vector3(stock.global_position.x,0.,stock.global_position.z)
	_check("6 accepts the native stock volume", _start(&"zero_g_lift",anchor)
		and await _until(func(): return is_instance_valid(court.law.arsenal.zone),60))
	var before := stock.global_position
	var mana_before: int = court.law.arsenal.mana.available_micro
	_strip_view("Zero-g before the light push",anchor + Vector3.RIGHT * .35)
	_check("light wind delivers one 180 N·s impulse to the 450 kg stock",
		court.law.arsenal.light_push(anchor + Vector3.RIGHT * 2.)
		and not court.law.arsenal.light_push(anchor + Vector3.RIGHT))
	await _ticks(97)
	_strip_view("Zero-g after the 180 N·s push",anchor + Vector3.RIGHT * .35)
	var moved := stock.global_position - before
	var paid: int = mana_before - court.law.arsenal.mana.available_micro
	var tariff: int = court.law.audit.get("zone_mana_rate_micro_s",0)
	_check("stock slides in zero g while the paid volume remains fixed", moved.x > .55 and moved.y > .055
		and absf(stock.linear_velocity.x - .393) < .035 and absf(paid - tariff * 97. / 60.) <= 2.)
	court.end_channel()
	await _ticks(2)
	_check("releasing 6 restores downward acceleration", stock.linear_velocity.y < -.10
		and not court.channel_live() and court.law.audit.receipts.get("gravity_counteract",0) == 1
		and court.law.audit.receipts.get("light_wind_impulse",0) == 1)
	facts.zero_g = court.law.audit.duplicate(true)
	facts.zero_g.movement_m = _v(moved)
	facts.zero_g.paid_micro = paid
	await _until(_settled, 240)


func _projectile(id: String, at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.position = at
	body.mass = 5.
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.continuous_cd = true
	body.set_meta("world_id",id)
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = .08
	body.add_child(shape)
	world.add_child(body)
	Finish.mounted(court.law.arsenal._stone_templates[0],Finish.STONE,Vector3.ONE * .16,Vector3.ZERO,body)
	var rec = book.create_world(id,"scene_probe",body)
	rec.components.medium_profile = "rock"
	book.issue_lot(id,id+"/lot","rock",5_000_000)
	world.deliver(body,Vector3.RIGHT*30.)
	return body


func _heavy_g() -> void:
	var center := Vector3(.4,0.,6.95)
	var mage_home := center + Vector3(0.,0.,3.6)
	_actors(mage_home, center)
	await _ticks(6)
	court.knight.target = court.mage
	await _ticks(18)
	var control_walk: float = court.knight.global_position.z - center.z
	_actors(mage_home,center)
	await _ticks(4)
	_check("7 opens the real downward acceleration domain", _start(&"heavy_g_crush",center)
		and await _until(func(): return is_instance_valid(court.law.arsenal.zone),60))
	court.knight.target = court.mage
	var outer := _projectile("control_trajectory", center + Vector3(-.96,1.34,-1.2))
	var inner := _projectile("pressed_trajectory", center + Vector3(-.96,1.34,-.24))
	await _ticks(2)
	_strip_view("Heavy-g projectile entry",center)
	await _ticks(16)
	_strip_view("Heavy-g pressed projectile and knight",center)
	var control_y := outer.global_position.y
	var pressed_y := inner.global_position.y
	var walk: float = court.knight.global_position.z - center.z
	_check("7 bends the live projectile down and reduces knight drive", control_y - pressed_y > .35
		and walk < control_walk * .6 and court.law.audit.get("heavy_g_drive_steps",0) >= 10)
	facts.heavy_g = {"control_y_m":control_y,"pressed_y_m":pressed_y,"control_walk_m":control_walk,
		"pressed_walk_m":walk,"audit":court.law.audit.duplicate(true)}
	court.knight.target = null
	court.end_channel()
	await _until(_settled, 240)


func _fence_hit(z: float) -> String:
	var region := court.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-5.55,.68,z),Vector3(-6.66,.68,z))
	var result := region.intersect_ray(ray)
	return ChannelReceipt.body_id(result.collider) if not result.is_empty() else ""


func _wind() -> void:
	_actors(Vector3(-3.35,0.,1.4), Vector3(1.,0.,-1.))
	await _ticks(10)
	var before := [_fence_hit(1.76),_fence_hit(1.06)]
	_strip_view("Timber blocking the western route",Vector3(-5.1,0.,1.45))
	_check("both wooden pieces physically block the route", before == ["west_fence_south","west_fence_north"])
	_check("8 starts a paid segmented front", _start(&"gale_pry_barricade",Vector3(-6.35,0.,1.4)))
	var framed_break := false
	for i in 254:
		await physics_frame
		if not framed_break and court.law.audit.receipts.get("structural_detachment",0) >= 2:
			framed_break = true
			_strip_view("Gale released both timber sections",Vector3(-5.1,0.,1.45))
	var after := [_fence_hit(1.76),_fence_hit(1.06)]
	var detached := 0
	for id in before:
		if id.is_empty():
			continue
		var source = book.world(id)
		if not source or not source.components.structural_binding.detached:
			continue
		for receiver in book.lot_balances()[id+"/lot"].holders_mg:
			var record = book.world(receiver)
			if record and is_instance_valid(record.engine_binding) and record.engine_binding is RigidBody3D:
				detached += 1
	_check("8 clears the native collision lane into ledger-backed Jolt pieces", detached >= 2 and after == ["",""]
		and court.law.audit.receipts.get("structural_detachment",0) >= 2)
	facts.wind = {"before":before,"after":after,"live_fragments":detached,"audit":court.law.audit.duplicate(true)}


func _channel_exits() -> void:
	await _until(_settled, 240)
	_actors(Vector3(.1,0.,2.0), Vector3(.1,0.,.09))
	court.set_playable(true)
	var last_hits: int = court.cleave_hits
	_check("a live knight cleave interrupts a funded hold",
		_start(&"zero_g_lift",Vector3(-4.15,0.,5.75))
		and await _until(func(): return court.cleave_hits > last_hits,200)
		and not court.channel_live() and court.law.audit.get("channel_end_reason") == "interrupted"
		and court.law.audit.get("mana_spent_micro",0) > 0)
	court.set_playable(false)
	await _until(_settled, 240)
	var stock: RigidBody3D = court.law.arsenal.stock
	var aim := stock.global_position
	_check("5 mounts its own thermal compression profile", _start(&"molten_reactor_sun",aim)
		and await _until(func(): return is_instance_valid(court.law.arsenal.well),60)
		and court.law.audit.operations.has("thermal_radiation")
		and await _until(func(): return court.law.audit.get("compression_readouts",0) > 20,50))
	court.end_channel()
	await _until(_settled, 240)

	_check("hold starts on the same finite budget before depletion", _start(&"heavy_g_crush",aim)
		and await _until(func(): return is_instance_valid(court.law.arsenal.zone),60))
	var mana = court.law.arsenal.mana
	var charged: bool = mana.spend("courtyard/verification/drain", "mana", mana.available_micro)
	_check("depleted mana ends the hold and commits the gravity receipt", charged
		and await _until(func(): return not court.channel_live(),6)
		and court.law.audit.get("channel_end_reason") == "depleted"
		and court.law.audit.receipts.get("gravity_counteract",0) == 1)


func _view() -> void:
	if _capture_path.is_empty():
		return
	await process_frame
	RenderingServer.force_draw(false, 0.)
	var frame := root.get_texture().get_image()
	if frame and not frame.is_empty():
		frame.convert(Image.FORMAT_RGB8)
		_views.append(frame)
		_camera_poses.append(court.lens.camera.global_transform)


func _save_comparison() -> bool:
	if _views.size() != 2 or not _camera_poses[0].is_equal_approx(_camera_poses[1]):
		return false
	var size := _views[0].get_size()
	var pair := Image.create_empty(size.x * 2,size.y,false,Image.FORMAT_RGB8)
	for i in 2:
		pair.blit_rect(_views[i],Rect2i(Vector2i.ZERO,size),Vector2i(i * size.x,0))
	DirAccess.make_dir_recursive_absolute(_capture_path.get_base_dir())
	return pair.save_png(_capture_path) == OK


func _strip_view(beat: String, point: Vector3) -> void:
	if _capture_path.is_empty():
		return
	var rig: Node3D = court.lens
	var before := rig.position
	rig.position = Vector3(clampf(point.x,-2.7,2.7),0.,clampf(point.z,-2.6,3.35))
	court.lens.camera.force_update_transform()
	court.reflection.sync_camera()
	court.reflection.reflected_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.force_draw(false, 0.)
	var frame := root.get_texture().get_image()
	rig.position = before
	court.lens.camera.force_update_transform()
	if not frame or frame.is_empty():
		return
	frame.convert(Image.FORMAT_RGB8)
	var inset := Vector2i(frame.get_size() * .092)
	frame = frame.get_region(Rect2i(inset,frame.get_size() - inset * 2))
	_strip.append(frame)
	_strip_beats.append(beat)


func _save_strip() -> bool:
	if _strip.size() != 8:
		return false
	var size := _strip[0].get_size()
	var board := Image.create_empty(size.x * 2,size.y * 4,false,Image.FORMAT_RGB8)
	for i in _strip.size():
		board.blit_rect(_strip[i],Rect2i(Vector2i.ZERO,size),Vector2i((i % 2) * size.x,(i >> 1) * size.y))
	facts.capture_strip = _strip_beats.duplicate()
	return board.save_png(_capture_path.get_base_dir().path_join("arsenal_combos_strip.png")) == OK


func _has_finish(body: Node3D, expected: ShaderMaterial) -> bool:
	var meshes := body.find_children("*","MeshInstance3D",true,false)
	if meshes.is_empty():
		return false
	for view: MeshInstance3D in meshes:
		if not view.mesh or view.mesh is BoxMesh or view.material_override != expected \
				or view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			return false
	return true


func _finish_check() -> void:
	var arsenal = court.law.arsenal
	var all_finished: bool = _has_finish(arsenal.stock, Finish.STONE)
	for body in arsenal._mantle:
		all_finished = all_finished and _has_finish(body,Finish.STONE)
	for id: String in arsenal.structures:
		var material := Finish.WALNUT if id.begins_with("west_fence") else Finish.FLAGSTONE
		all_finished = all_finished and _has_finish(arsenal.structures[id].static_body,material)
	_check("authored stone, paving and timber meshes have no extra shadow draws",all_finished)


func _fragment_finish_check() -> void:
	var count := 0
	var unfinished := 0
	for record in book._worlds.values():
		var body = record.engine_binding
		if not is_instance_valid(body) or not body is RigidBody3D or not (record.geometry.has("source_body") \
				or record.components.has("comminution_parent") or record.components.get("comminution_grit",false)):
			continue
		for view: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			count += 1
			if not view.has_meta("courtyard_cut_finish") or not view.material_override is ShaderMaterial:
				unfinished += 1
				continue
			var tint: PackedColorArray = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if tint.is_empty() or Array(tint).any(func(color): return color.r > .10 or color.g > .13):
				unfinished += 1
	var arsenal = court.law.arsenal
	facts.fracture_finish = {"live_fragments":count,"unfinished":unfinished,
		"material_admissions":arsenal.dressed_shards,"cavity_rims":arsenal.dressed_rims}
	_check("physical shards carry dark cut-face textures, including the settled wood",
		count > 0 and unfinished == 0 and arsenal.dressed_shards >= 6 and arsenal.dressed_rims >= 2)


func _run() -> void:
	var path := ProjectSettings.globalize_path(OUT).simplify_path()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			_capture_path = _absolute(arg.trim_prefix("--capture="))
			RenderingServer.render_loop_enabled = false
		elif not arg.begins_with("--"):
			path = _absolute(arg)
	if path.get_extension().is_empty() or DirAccess.dir_exists_absolute(path):
		var directory := path
		path = directory.path_join("audit.json")
		if DisplayServer.get_name() != "headless":
			path = directory.path_join("native_audit.json")
			if _capture_path.is_empty():
				_capture_path = directory.path_join("empty_vs_molten.png")
	court = Court.instantiate()
	court.playable_mode = false
	court.hud_visible = false
	root.add_child(court)
	world = court.world
	book = world.ledger
	await _ticks(45)
	_check("production scene and four registered attachment points", court.valid_assets
		and court.law.arsenal.structures.size() == 4 and court.ARSENAL.size() == 8)
	_finish_check()
	await _compression()
	await _combo()
	await _zero_g()
	await _heavy_g()
	await _wind()
	_fragment_finish_check()
	await _channel_exits()
	_check("same HallWorld and every material lot balances to 0 mg", court.world == world
		and court.world.ledger == book and _mass_error() == 0)
	if not _capture_path.is_empty():
		_check("empty and molten native frames share the same camera", _save_comparison())
		_check("eight native frames record the four physical spell chains", _save_strip())
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		quit(2)
		return
	file.store_string(JSON.stringify({"checks":checks,"facts":facts,
		"pass_count":checks.values().count(true),"check_count":checks.size()}, "\t") + "\n")
	file.close()
	print("COURTYARD ARSENAL %d/%d checks" % [checks.values().count(true),checks.size()])
	# The final channel release can queue a spatial tail on this physics tick.
	# Let pending playbacks finish before freeing their audio players.
	var tail_seconds := 0.0
	for voice: AudioStreamPlayer3D in court.spell_audio.get_children():
		if voice.playing and voice.stream != null:
			tail_seconds = maxf(tail_seconds, voice.stream.get_length() - voice.get_playback_position())
	await create_timer(tail_seconds + .15, true, false, true).timeout
	court.spell_audio.clear()
	court.free()
	# The mixer drops its playback references on subsequent audio callbacks.
	await create_timer(.2, true, false, true).timeout
	quit(1 if checks.values().has(false) else 0)


func _absolute(path: String) -> String:
	if path.is_relative_path() and not path.begins_with("res://"):
		path = "res://../" + path
	return ProjectSettings.globalize_path(path).simplify_path()
