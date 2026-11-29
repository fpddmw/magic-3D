extends "court.gd"

const Template = preload("res://runtime/solid_template.gd")
const F11 = preload("res://art_kit/families/F11_ice_pillar/F11_ice_pillar.tscn")
const SIZE := Vector3(6., 1.5, 2.)
const BED := .55
const MASS := 16_506_000_000 # 6 × 1.5 × 2 m³ of ice at 917 kg/m³.
const SURFACE := BED + MASS / (998_000_000. * SIZE.x * SIZE.z)
var pool: Pool
var water: MeshInstance3D
var water_volume: MeshInstance3D
var ice: Node3D
var walk_grant: Grant
var support: Support
var frozen_template: Dictionary
var ice_floor_steps := 0
var walked_load := 0.
var shards: Array = []
var birth := {}
var cut_y := 0.
var cut_fall_tick := -1
var wet_entry_tick := -1
var reached_bank := false

func build() -> void:
	view(Vector3(4.2, 5.95, 10.6), Vector3(0, 1.9, 0), 36.)
	pool = cell("cistern", Vector3.UP * BED, MASS, Vector2(SIZE.x, SIZE.z))
	issue("cistern", "spring", "water", MASS)
	water = water_skin(pool, Vector2(SIZE.x, SIZE.z), SURFACE - BED)
	slab("bed", Vector3(0, BED * .5, 0), Vector3(SIZE.x, BED, SIZE.z + .25))
	# A cutaway side exposes the swimmer and the water column below the ripples.
	var water_side := QuadMesh.new()
	water_side.size = Vector2(SIZE.x, SURFACE - BED)
	var tint := StandardMaterial3D.new()
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.albedo_color = Color(.085, .35, .39, .52)
	tint.roughness = .28
	tint.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_volume = mesh_on(pool, water_side, tint)
	water_volume.position = Vector3(0, (SURFACE - BED) * .5, SIZE.z * .5)

	for side in [-1, 1]:
		slab("bank/%d" % side, Vector3(side * 4., (BED + SIZE.y) * .5, 0), Vector3(2., BED + SIZE.y, 2.6))
		var lip := slab("lip/%d" % side, Vector3(side * 2.88, (SURFACE + BED + SIZE.y) * .5 - .095, 0), Vector3(.70, .18, 2.))
		lip.rotation.z = side * atan2(BED + SIZE.y - SURFACE, .52)
	# A narrow rear retaining wall leaves the near face visible to the camera.
	slab("coping", Vector3(0, SURFACE * .5, -1.14), Vector3(6., SURFACE, .24))
	spawn_player(Vector3(-3.95, BED + SIZE.y + .04, 0))
	walk_grant = grant("surface/walker", "cistern", "mechanical_support", 160., "caster", "walker")
	support = patch("cistern", Vector3.UP * SURFACE, Vector3(6., .12, 2.), 160., walk_grant)
	if take == "walk":
		stop = 355
		caption.text = "S3   /   Water walk"
		note("Liquid surface  ·  private support for the walker")
	else:
		stop = 375
		caption.text = "J08   /   Ice crossing"
		note("Cistern water at the freezing point  ·  finite heat sink")
		thermal_account("sink", MASS * Phase.FUSION_UJ_PER_MG)
		var no_sink := {}
		var no_pool := {}
		var sink_status := Phase.freeze(pool, "spring", 1, "", "no_sink", no_sink)
		var pool_status := Phase.freeze(null, "spring", 1, "sink", "no_pool", no_pool)
		audit.refusals = {"missing_sink": {"status": sink_status, "reason": no_sink.reason},
			"missing_pool": {"status": pool_status, "reason": no_pool.reason}}
		check("atomic_refusal", sink_status == "missing_source" and pool_status == "missing_source" and
			no_sink.reason == "missing_heat_sink" and no_pool.reason == "missing_water_cell" and
			book.account("sink").available_micro == MASS * Phase.FUSION_UJ_PER_MG and pool.record.components.water_cell.ice_lots.is_empty())
		ice = F11.instantiate()
		ice.scale = SIZE / Vector3(1.6, 1.8, 1.4)
		pool.add_child(ice)
		ice.set_phase_fraction(0.)
		var reference: Dictionary = ice.chunk_reference()
		var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(reference.manifest))
		var behavior: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MEDIA + "ice/behavior.json"))
		frozen_template = Template.read_cuts(spec, behavior, ice.transform * reference.carrier_from_template)

func advance() -> void:
	if tick % 10 == 0:
		samples.append({"t": tick, "x": player.position.x, "foot_y": player.position.y, "vy": player.velocity.y,
			"floor": player.is_on_floor(), "support_ratio": support.load_ratio})
	if take == "walk":
		if tick >= 22 and tick < 145: Input.action_press("move_right")
		if tick == 22:
			sound("water/audio/wave.wav", pool.position)
		if tick == 145: Input.action_release("move_right")
		if tick >= 166 and tick < 226: Input.action_press("move_left")
		if tick == 226:
			Input.action_release("move_left")
			cut_y = player.position.y
			check("loaded_at_cut", support.load_ratio > .35 and player.is_on_floor() and absf(player.position.x) < 1.)
			check("sever_private_grant", walk_grant.sever_relation("withdrawn"))
			note("Grant withdrawn  ·  native gravity")
		if player.position.x > 3.35 and player.is_on_floor(): reached_bank = true
		walked_load = maxf(walked_load, support.load_ratio)
		if tick > 226 and not player.is_on_floor() and cut_fall_tick < 0:
			cut_fall_tick = tick
		if tick > 226 and player.position.y < SURFACE - .15 and wet_entry_tick < 0:
			wet_entry_tick = tick
			fx("water/water_pour_splash.tscn", Vector3(player.position.x, SURFACE, 0))
			sound("water/audio/drop.wav", player.position)
		if tick < 226 and support.load_ratio > 0. and tick % 14 == 0:
			fx("water/ripple.tscn", Vector3(player.position.x, SURFACE + .01, 0))
	else:
		if not shards.is_empty():
			var close := smoothstep(0., 47., float(tick - int(audit.failure.tick)))
			view(Vector3(4.2, 5.95, 10.6).lerp(Vector3(2.0, 3.15, 6.1), close),
				Vector3(0, 1.9, 0).lerp(Vector3(.2, 1.65, .05), close), 36.)
		if tick >= 30 and tick < 90 and tick % 5 == 0:
			@warning_ignore("integer_division")
			check("paid_freeze", Phase.freeze(pool, "spring", MASS / 12, "sink", "freeze/%d" % tick) == "committed")
			var fraction := float(pool.record.components.water_cell.ice_lots.spring) / MASS
			ice.set_phase_fraction(fraction)
			water.visible = fraction < 1.
			water_volume.visible = water.visible
		if tick == 95:
			check("ice_survives_sever", walk_grant.sever_relation("withdrawn") and pool.record.grants.is_empty()
				and pool.record.components.water_cell.ice_lots.get("spring") == MASS and pool.record.engine_binding == pool)
			note("Grant withdrawn  ·  crossing on natural ice")
			sound("ice/audio/ice_scrape.wav", pool.position)
		if tick >= 103 and tick < 230: Input.action_press("move_right")
		if tick == 230: Input.action_release("move_right")
		if tick > 103 and absf(player.position.x) < 2.8 and player.is_on_floor():
			var ray := PhysicsRayQueryParameters3D.create(player.position + Vector3.UP * .06, player.position - Vector3.UP * .1)
			ray.exclude = [player.get_rid()]
			if get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == pool:
				ice_floor_steps += 1
		if tick == 240:
			reached_bank = player.position.x > 3.35 and player.is_on_floor()
			# The instrumented surface is mounted only after the unsupported crossing.
			# Its single collapse receipt carries the actual test mass's normal load.
			var limit: float = pool.record.components.structure.failure_load_N
			pool.record.natural_capabilities.append("mechanical_support")
			support = patch("cistern", Vector3.UP * (BED + SIZE.y + .025), Vector3(6., .015, 2.), limit)
			note("Proof load  ·  the walker has reached the far bank")
			var test_stone := specimen("proof_stone", "granite_erratic", Vector3(.45, 4.25, -1.8),
				Vector3(1.85, 1.76, 2.1), 7800., "rock")
			test_stone.linear_velocity.z = 5.1

func react(r: ChannelReceipt) -> void:
	if r.changes.has("support_collapsed") and r.source == "cistern":
		audit.failure = {"tick": tick, "load_N": r.facts.load_N, "capacity_N": r.facts.capacity_N}
		check("template_fracture", pool.fracture_ice(r.facts.load_N, frozen_template))
		ice.set_phase_fraction(0.)
		pool.record.natural_capabilities.erase("mechanical_support")
		note("Overload  ·  five convex ice fragments")
		fx("ice/ice_shatter_burst.tscn", r.locality.position)
		sound("ice/audio/ice_shatter.wav", r.locality.position)
	if r.changes.has("partitioned"):
		shards = r.changes.partitioned
		for id in shards:
			birth[id] = book.world(id).engine_binding.global_position
		audit.seams = r.changes.seams.size()

func examine() -> void:
	check("reached_far_bank", reached_bank)
	if take == "walk":
		audit.cut = {"tick": 226, "first_airborne_tick": cut_fall_tick, "entry_tick": wet_entry_tick,
			"foot_y_before": cut_y, "foot_y_after": player.position.y, "peak_load_ratio": walked_load}
		check("fell_into_liquid", cut_fall_tick in [227, 228] and wet_entry_tick > 226 and player.position.y < SURFACE - 1.)
		check("liquid_preserved", flow.liquid_mg(pool.record, "spring") == MASS)
	else:
		audit.native_ice_floor_ticks = ice_floor_steps
		check("walked_natural_ice", reached_bank and ice_floor_steps > 60)
		check("five_free_rigid_shards", shards.size() == 5 and shards.all(func(id):
			var part := book.world(id)
			return (part.engine_binding is RigidBody3D and not part.engine_binding.freeze and
				part.components.water_cell.ice_lots.spring == part.content.lot.spring and
				part.engine_binding.get_child(0).shape is ConvexPolygonShape3D)))
		check("no_ice_left_in_parent", pool.record.content.lot.is_empty())
		audit.fragment_travel_m = {}
		var furthest := 0.
		for id in shards:
			var displacement: float = birth[id].distance_to(book.world(id).engine_binding.global_position)
			audit.fragment_travel_m[id] = displacement
			furthest = maxf(furthest, displacement)
		check("loose_fragment_motion", furthest > .1)
