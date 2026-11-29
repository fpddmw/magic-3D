extends "court.gd"

const Guide = preload("res://world_law/proxies/constraint_proxy.gd")
const CURTAIN_MG := 750_000_000
const CATCH_EYE := Vector3(2.1, 5.1, 10.)
const CATCH_FOCUS := Vector3(0, 2.98, 0)
var sheet: Node3D
var waterfall: Node3D
var link: Grant
var water_link: Grant
var guide: Guide
var rock: RigidBody3D
var support: Support
var supply: Pool
var drain: Pool
var puddle: MeshInstance3D
var runoff: MultiMeshInstance3D
var outlet_foam: GPUParticles3D
var last_transfer_tick := -1
var runoff_ticks := 0
var deck: Array[Support] = []
var slabs: Array[RigidBody3D] = []
var cross_load := [0., 0., 0.]
var moved_mg := 0
var splash_count := 0
var caught_y := 0.
var cut_y := 0.
var catch_velocity := 0.
var catch_speed := 0.
var load_peak := 0.
var resting_at_cut := false
var local_breaks: Array[String] = []
var tether: MeshInstance3D
var tether_material := StandardMaterial3D.new()
var min_air_y := INF
var impulses := 0
var maximum_impulse := 0.

func build() -> void:
	if take == "stone":
		stop = 320
		caption.text = "J09   /   Keyed stone span"
		note("Three independent seams  ·  the walker loads each bay")
		view(Vector3(4.3, 4.85, 8.9), Vector3(0, 1.65, 0), 36.)
		for i in 3:
			var id := "bay/%d" % i
			var block := RigidBody3D.new()
			block.position = Vector3((i - 1) * 1.82, 1.66, 0)
			block.freeze = true
			block.mass = 210.
			block.set_meta("world_id", id)
			box_collider(block,Vector3(1.80,.5,1.7))
			Masonry.straight_deck(block,Vector3(1.80,.5,1.7))
			add_child(block)
			block.collision_layer = 0
			block.collision_mask = 0
			slabs.append(block)
			var record := book.create_world(id, "keystone", block)
			record.natural_capabilities.append("mechanical_support")
			issue(id, id + "/quarry", "rock", 210_000_000)
			deck.append(patch(id, block.position + Vector3.UP * .25, Vector3(1.80, .5, 1.7), 350.))
		for sign_x in [-1, 1]:
			slab("abutment/%d" % sign_x, Vector3(sign_x * 3.6, .955, 0), Vector3(1.75, 1.91, 2.1), Masonry.PIER)
		var chain := ["abutment/-1", "bay/0", "bay/1", "bay/2", "abutment/1"]
		for i in range(chain.size() - 1):
			var ends: Dictionary[String, String] = {"left": chain[i], "right": chain[i + 1]}
			var seam := book.create_relation("joint/%d" % i, ends, "mechanical", "support_capacity", 350_000_000, ["keyed_joint"], [])
			check("registered_keyed_joints", seam != null)
		spawn_player(Vector3(-3.6, 1.96, 0))
		return
	stop = 385
	caption.text = "S5   /   Sever and catch"
	note("Enemy light bears the stone  ·  the second grant holds water aloft")
	view(CATCH_EYE, CATCH_FOCUS, 39.)
	book.create_world("light", "enemy_sheet")
	link = grant("enemy/support", "light", "mechanical_support", 900.)
	var top := Vector3(-1.95, 4.1, 0)
	support = patch("light", top, Vector3(3.45, .12, 1.8), 900., link)
	sheet = veil(top + Vector3.FORWARD * .9, "", true)
	sheet.scale = Vector3(.575, .55, .55)
	rock = specimen("erratic", "sill_fragment", top + Vector3.UP * .78, Vector3(1.25, 1.02, 1.15), 70., "rock")
	supply = cell("curtain", Vector3(2.15, 1.7, -.2), CURTAIN_MG, Vector2(2.4, .16))
	issue("curtain", "aqueduct", "water", CURTAIN_MG)
	drain = cell("basin", Vector3(2.15, .015, -.15), CURTAIN_MG, Vector2(2.8, 2.))
	Flow.set_film_capacity(book.world("pavement"), 7000)
	water_link = grant("water/suspension", "curtain", "mechanical_support", 8000.)
	check("held_by_real_grant", water_link.bind_provider(supply) and supply.hold_by(water_link.relation))
	check("outlet", supply.add_outlet("basin", 8_000_000, Vector3.ZERO, Vector3.DOWN * .1, "pavement"))
	waterfall = veil(supply.position, "water/water_veil.tres", false)
	waterfall.scale = Vector3(.44, .76, .6)
	puddle = water_skin(drain, Vector2(2.8, 2.), .005)
	puddle.hide()
	# Gate 1's refracting ribbons overlap at the outlet while its receipts report flow.
	var ribbons := MultiMesh.new()
	ribbons.transform_format = MultiMesh.TRANSFORM_3D
	ribbons.use_custom_data = true
	ribbons.mesh = preload("res://art_kit/media/water/runoff_ribbon.tres")
	ribbons.instance_count = 3
	for i in ribbons.instance_count:
		ribbons.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3((i-1)*.43, 0, 0)))
		ribbons.set_instance_custom_data(i, Color(0, .46, 0, i*.32))
	runoff = MultiMeshInstance3D.new()
	runoff.multimesh = ribbons
	supply.add_child(runoff)
	runoff.hide()
	outlet_foam = fx("water/foam_attach.tscn", supply.position)
	outlet_foam.emitting = false
	outlet_foam.hide()
	spawn_player(Vector3(.3, .05, 2.3))
	tether_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tether_material.albedo_color = Color("#b7dfe2")
	tether = MeshInstance3D.new()
	tether.material_override = tether_material
	add_child(tether)

func aim() -> Vector3:
	if is_instance_valid(rock): return player.global_position.direction_to(rock.global_position)
	return super()

func advance() -> void:
	if take == "stone":
		if tick >= 22 and tick < 141: Input.action_press("move_right")
		if tick == 141: Input.action_release("move_right")
		if tick < 165:
			for i in 3: cross_load[i] = maxf(cross_load[i], deck[i].load_ratio)
		if tick == 170:
			check("crossed_span", player.position.x > 3.3 and player.is_on_floor())
			note("Concentrated load  ·  centre bay")
			specimen("test_weight", "granite_erratic", Vector3(0, 3.6, 0), Vector3(1.1, 1., .98), 80., "rock")
		if tick % 10 == 0:
			samples.append({"t": tick, "walker_x": player.position.x, "walker_y": player.position.y,
				"bay_y": [slabs[0].position.y, slabs[1].position.y, slabs[2].position.y]})
		return
	sheet.set_support_state(link.is_active(), support.load_ratio)
	load_peak = maxf(load_peak, support.load_ratio)
	var remaining := flow.liquid_mg(supply.record, "aqueduct")
	waterfall.set_pour_fraction(1. - float(remaining) / CURTAIN_MG)
	runoff.visible = last_transfer_tick == tick
	outlet_foam.visible = runoff.visible
	outlet_foam.emitting = runoff.visible
	if runoff.visible: runoff_ticks += 1
	puddle.visible = moved_mg > 0
	if puddle.visible:
		var liquid := flow.liquid_mg(drain.record, "aqueduct")
		puddle.position.y = .006 + liquid / (998_000_000. * 2.8 * 2.)
	if tick == 116:
		cut_y = rock.position.y
		resting_at_cut = rock.sleeping
		check("water_held_before_cut", remaining == CURTAIN_MG and drain.record.content.lot.is_empty())
		var enemy: Grant = Grant.from_relation(book, "enemy/support")
		check("targeted_enemy_relation", enemy.sever_relation("severed", "rescuer"))
		check("water_grant_severed", water_link.sever_relation("withdrawn"))
		sheet.enter("F08-06", .65)
		note("Both grants cut  ·  stone falls and water drains")
	if tick >= 116: min_air_y = minf(min_air_y, rock.position.y)
	if tick == 142:
		catch_velocity = rock.linear_velocity.y
		audit.engage_y = rock.position.y
		guide = Guide.new()
		guide.position = Vector3(rock.position.x, 2.8, rock.position.z)
		add_child(guide)
		var catch_grant := grant("rescue/guide", "erratic", "guided_motion", 4100., "rescuer")
		check("guided_in_flight", guide.attach(catch_grant, 3.) and catch_velocity < -2. and rock.position.y < cut_y - .5)
		player.gesture("cast")
		note("Rescuer engages guided motion in midair")
	if guide:
		if tick == 235:
			caught_y = rock.position.y
			catch_speed = rock.linear_velocity.length()
			note("Stable catch  ·  transfer to the receiving pier")
			guide.position += Vector3(2.05, .55, -1.05)
		draw_tether()
	# Keep the catch and drain together, then let the camera inspect the receiving pool.
	if tick >= 236:
		var travel := smoothstep(236., 316., float(tick))
		view(CATCH_EYE.lerp(Vector3(4.,4.5,8.7), travel),
			CATCH_FOCUS.lerp(Vector3(.9,2.15,-.1), travel), 39.)
	if tick == 306:
		var available := flow.liquid_mg(drain.record, "aqueduct")
		audit.conductance = {"liquid_mg": available, "conductivity_S_m": .05, "before_S": drain.liquid_conductance_S(.05)}
		const SAMPLE := 150_000_000
		thermal_account("basin_sink", SAMPLE * Phase.FUSION_UJ_PER_MG)
		check("collected_water_refreezes", Phase.freeze(drain, "aqueduct", SAMPLE, "basin_sink", "basin/freeze") == "committed")
		audit.conductance.after_S = drain.liquid_conductance_S(.05)
		check("remaining_conductive_liquid", audit.conductance.after_S > 0. and audit.conductance.before_S > audit.conductance.after_S)
		var ice_shape: CollisionShape3D = drain.get_child(0)
		var box: BoxShape3D = ice_shape.shape
		var ice := preload("res://art_kit/families/F11_ice_pillar/F11_ice_pillar.tscn").instantiate()
		drain.add_child(ice)
		ice.scale = box.size / Vector3(1.6,1.8,1.4)
		ice.position = ice_shape.position - Vector3.UP * box.size.y*.5
		note("Collected water  ·  part refrozen, liquid still conducts")
	if tick % 10 == 0:
		samples.append({"t": tick, "stone": [rock.position.x, rock.position.y, rock.position.z],
			"vy": rock.linear_velocity.y, "water_aloft_mg": remaining, "load_ratio": support.load_ratio})

func draw_tether() -> void:
	var thread := ImmediateMesh.new()
	thread.surface_begin(Mesh.PRIMITIVE_LINES)
	thread.surface_add_vertex(player.grip.global_position)
	thread.surface_add_vertex(rock.position)
	thread.surface_end()
	tether.mesh = thread

func react(r: ChannelReceipt) -> void:
	if r.changes.has("support_collapsed") and take == "stone":
		var block: RigidBody3D = book.world(r.source).engine_binding
		local_breaks.append(r.source)
		var released := []
		for id in book.world(r.source).relations.duplicate():
			var seam := book.relation(id)
			if "keyed_joint" in seam.conditions:
				book.remove_relation(id)
				released.append(id)
		audit.released_joints = released
		block.collision_layer = 1
		block.collision_mask = 1
		block.freeze = false
		block.sleeping = false
		audit.collapse = {"id": r.source, "tick": tick, "load_N": r.facts.load_N, "capacity_N": r.facts.capacity_N}
		note("Centre seam failed  ·  both neighbouring bays remain")
		sound("rock/audio/rock_impact.wav", block.position)
	if r.source == "curtain" and r.changes.has("transferred_mg"):
		moved_mg += r.changes.transferred_mg
		if r.changes.transferred_mg > 0: last_transfer_tick = tick
		if tick % 8 == 0 or splash_count == 0:
			fx("water/water_pour_splash.tscn", r.locality.position)
			fx("water/water_pour_splash.tscn", supply.position)
			fx("water/ripple.tscn", Vector3(r.locality.position.x, puddle.global_position.y + .015, r.locality.position.z))
			splash_count += 1
			if splash_count % 5 == 1: sound("water/audio/pour.wav", r.locality.position)
	if r.capability == "guided_motion" and r.channel == "mechanical":
		impulses += 1
		maximum_impulse = maxf(maximum_impulse, r.changes.applied_impulse_Ns.length())

func examine() -> void:
	if take == "stone":
		audit.crossing_peak_ratios = cross_load
		check("only_incident_joints_released", audit.get("released_joints", []) == ["joint/1", "joint/2"]
			and book.world("bay/0").relations == ["joint/0"] and book.world("bay/2").relations == ["joint/3"])
		check("all_native_floor_contacts", cross_load.all(func(x): return x > .1 and x < 1.))
		check("only_local_seam_failed", local_breaks == ["bay/1"] and slabs[1].position.y < .6 and
			slabs[0].position.y == slabs[2].position.y and slabs[0].freeze and slabs[2].freeze)
		return
	check("sleeping_before_sever", resting_at_cut and load_peak > .6)
	check("caught_above_floor", min_air_y > 1.75 and catch_speed < .12 and absf(caught_y - 2.8) < .07)
	check("transferred_intact", book.world("erratic").engine_binding == rock and not rock.freeze and
		guide.position.distance_to(rock.position) < .09 and rock.linear_velocity.length() < .1)
	check("bounded_guide", impulses > 160 and maximum_impulse <= 4100. / 60. + .001)
	audit.runoff_ticks = runoff_ticks
	check("pour_conserved", moved_mg == CURTAIN_MG and splash_count > 5 and runoff_ticks > 0 and not runoff.visible and supply.record.content.lot.is_empty()
		and drain.record.content.lot.aqueduct + Flow.wet_mass_mg(book.world("pavement")) == CURTAIN_MG)
	audit.merge({"cut_y": cut_y, "engage_vy": catch_velocity, "caught_y": caught_y, "settled_speed": catch_speed,
		"min_y": min_air_y, "guide_end_error_m": guide.position.distance_to(rock.position),
		"peak_load_ratio": load_peak, "impulses": impulses, "max_impulse_Ns": maximum_impulse, "poured_mg": moved_mg,
		"splash_pairs": splash_count, "collected_ice_mg": drain.record.components.water_cell.ice_lots.aqueduct})
