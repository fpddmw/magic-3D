extends "court.gd"

const PULSE := 900_000_000
const WET_WOOD_MG := 12_000
const POSITIONS := [Vector3(-2.45, .62, 1.15), Vector3(0, .62, 1.15), Vector3(2.45, .62, 1.15)]
var targets: Array[String] = []
var fire: Node3D
var support: Support
var link: Grant
var stone: RigidBody3D
var ewer: Pool
var runoff: Pool
var peak_load := 0.
var cut_y := 0.
var wet_max := {}
var steam := {}
var last_plume := {}
var ignitions := {}
var film_decals := {}
var touch := {}
var pulses := {}
var traces := {}
var wood_effects := {}
var char_fraction := {}
var peak_warm_lamps := 0
var source_pos: Vector3
var drop_speed := 0.

func build() -> void:
	stop = 445
	view(Vector3(3.65, 4.35, 10.5), Vector3(0, 1.3, .15), 37.)
	for i in 3:
		var id: String = ["basalt", "dry_beam", "wet_beam"][i]
		var model := "granite_erratic" if i == 0 else "scarf_beam"
		var medium := "rock" if i == 0 else "wood"
		slab(id + "/plinth", POSITIONS[i] - Vector3.UP * .45, Vector3(1.94, .34, 1.45))
		var host := specimen(id, model, POSITIONS[i], Vector3(1.8, .56, .78), 40., medium, true)
		if medium == "wood":
			var embers := fx("thermal/ember_ignite.tscn", POSITIONS[i] + Vector3.UP*.28)
			embers.set_wood_state(0.,0.,0.)
			embers.bind_wood(host.find_children("*","MeshInstance3D",true,false)[0])
			wood_effects[id] = embers
			char_fraction[id] = 0.
		Thermal.configure(book.world(id), 293., 30., 520. if medium == "wood" else 0.)
		targets.append(id)
	thermal_account("heat", 230 * PULSE)
	runoff = cell("gutter", Vector3.ZERO, 100_000, Vector2(1., 1.))
	ewer = cell("ewer", Vector3(0, 4.9, 0), 32_000, Vector2.ONE)
	issue("ewer", "rain", "water", WET_WOOD_MG + 4000 + (8000 if take == "fire" else 0))
	Flow.set_film_capacity(book.world("wet_beam"), WET_WOOD_MG)
	Flow.set_film_capacity(book.world("pavement"), 4000)
	# The three authored outlets strike the beam, veil and unoccluded pavement.
	# Each stream can only give up mass actually accepted at its contact.
	if take == "fire":
		caption.text = "S4   /   Load-bearing fire"
		source_pos = Vector3(0, 2.25, -1.1)
		book.create_world("veil", "cast")
		link = grant("fire/support", "veil", "mechanical_support", 880.)
		support = patch("veil", source_pos, Vector3(4.8, .12, 2.), 880., link)
		book.world("veil").engine_binding = support.surface
		Thermal.configure(book.world("veil"), 293., 50.)
		Flow.set_film_capacity(book.world("veil"), 8000)
		targets.append("veil")
		fire = veil(source_pos + Vector3.FORWARD, "thermal/fire_veil.tres", true)
		fire.scale = Vector3(.8, .62, .6)
		stone = specimen("load", "sill_fragment", source_pos + Vector3(-1.15, .75, 0),
			Vector3(1.34, .95, .96), 62., "rock")
		note("Fire transfers heat while a separate grant bears the stone")
	else:
		caption.text = "J04   /   One fire core, three materials"
		source_pos = Vector3(0, 1.9, -.72)
		fire = preload("res://art_kit/media/thermal/thermal_core.tscn").instantiate()
		add_child(fire)
		fire.position = source_pos
		fire.scale = Vector3.ONE * .55
		fire.set_pack("P12")
		note("Stone   /   dry timber   /   freshly wetted timber")

func outlet(at: Vector3, amount: int) -> void:
	var start := Vector3(at.x, ewer.position.y, at.z)
	check("downhill_outlet", ewer.add_outlet("gutter", amount, ewer.to_local(start), runoff.to_local(at), "pavement"))

func advance() -> void:
	peak_warm_lamps = maxi(peak_warm_lamps,get_tree().get_nodes_in_group(&"thermal_main_lights").size())
	for id in wood_effects:
		var target := book.world(id)
		var burning: bool = target.components.thermal.burning
		if burning: char_fraction[id] = minf(1., float(char_fraction[id]) + .008)
		wood_effects[id].set_wood_state(float(Flow.wet_mass_mg(target))/WET_WOOD_MG, char_fraction[id], float(burning))
	if tick == 36:
		note("Water contact  ·  the surface film receives its own lot")
		outlet(Vector3(2.45, -.12, 1.15), WET_WOOD_MG)
		if take == "fire":
			outlet(Vector3(.75, -.12, -1.1), 8000)
		outlet(Vector3(1.45, -.12, 2.1), 4000)
	if take == "core":
		fire.advance(1./60.)
		if tick == 20: fire.begin(2, 1.4)
	else:
		support_visual()
		if tick == 218:
			cut_y = stone.position.y
			check("sleeping_rock_on_loaded_veil", stone.sleeping and support.load_ratio > .5)
			check("fire_support_cut", link.sever_relation("withdrawn", "rescuer"))
			note("Support cut  ·  the sleeping load falls")
		if tick > 218 and tick < 246: drop_speed = minf(drop_speed, stone.linear_velocity.y)
	if tick >= 65 and tick <= 335 and tick % 6 == 0:
		# A bounded uniform heat region. Each receiver pays the same pulse from
		# the same source; its local material and film settle the outcome.
		for id in targets:
			if source_pos.distance_to(book.world(id).engine_binding.global_position) <= 4.2:
				check("heat_committed", heat.exchange(id, "heat", "%s/%d" % [id, tick], PULSE) == "committed")
				pulses[id] = pulses.get(id, 0) + 1
	if tick % 12 == 0:
		var states := {}
		for id in targets:
			var r := book.world(id)
			states[id] = {"K": r.components.thermal.temperature_K, "film_mg": Flow.wet_mass_mg(r),
				"burning": r.components.thermal.burning}
		samples.append({"t": tick, "targets": states, "load_ratio": support.load_ratio if support else 0.,
			"stone_y": stone.position.y if stone else 0.})

func support_visual() -> void:
	fire.set_support_state(link.is_active(), support.load_ratio)
	peak_load = maxf(peak_load, support.load_ratio)
	check("load_drives_blend", is_equal_approx(fire.cloth.get_blend_shape_value(fire.cloth.find_blend_shape_by_name("load_bulge")),
		clampf(support.load_ratio, 0., 1.) if link.is_active() else 0.))

func react(r: ChannelReceipt) -> void:
	var id := r.receivers[0]
	if r.changes.get("wet_delta_mg", 0) > 0:
		touch[id] = r.locality.position
		wet_max[id] = Flow.wet_mass_mg(book.world(id))
		if not wood_effects.has(id):
			film_decals[id] = fx("water/wet_film.tscn", r.locality.position)
		fx("water/water_pour_splash.tscn", r.locality.position)
		sound("water/audio/pour.wav", r.locality.position)
	if r.channel != "thermal": return
	var target := book.world(id)
	var pos := target.engine_binding.global_position + Vector3.UP * .28
	if r.changes.get("steam_mg", 0) > 0:
		steam[id] = steam.get(id, 0) + r.changes.steam_mg
		check("steam_at_film_contact", touch.has(id) and touch[id].distance_to(r.locality.position) < .002)
		if film_decals.has(id) and not film_decals[id].visible: check("film_present_during_evaporation", false)
		if tick - int(last_plume.get(id, -18)) >= 18:
			last_plume[id] = tick
			fx("thermal/steam_evaporate.tscn", r.locality.position)
			sound("thermal/audio/steam.wav", r.locality.position, -11.)
		if film_decals.has(id) and Flow.wet_mass_mg(target) == 0: film_decals[id].hide()
	if r.changes.get("sensible_micro_J", 0) > 0 and not traces.has(id):
		traces[id] = tick
		if not wood_effects.has(id): fx("thermal/scorch.tscn", pos)
	if r.changes.get("ignited", false):
		ignitions[id] = tick
		sound("thermal/audio/fire.wav", pos)
		if id == "dry_beam":
			note("Dry beam ignites  ·  wet beam spends heat on evaporation")
		else:
			note("Film exhausted  ·  the wet beam now ignites")

func examine() -> void:
	check("wood_finish_follows_ignition", wood_effects.values().all(func(e): return e.flame_strength > 0. and e.moisture == 0. and e.charring > .8 and e.beam.material_override == e.skin))
	check("bounded_warm_lights", peak_warm_lamps > 0 and peak_warm_lamps <= 4)
	audit.peak_magic_lights = peak_warm_lamps
	check("three_equal_exposures", pulses.basalt == pulses.dry_beam and pulses.dry_beam == pulses.wet_beam)
	check("stone_heat_only", traces.has("basalt") and not book.world("basalt").components.thermal.burning)
	check("wet_delays_then_ignites", ignitions.get("wet_beam", 0) > ignitions.get("dry_beam", 10000)
		and Flow.wet_mass_mg(book.world("wet_beam")) == 0 and steam.get("wet_beam") == WET_WOOD_MG)
	check("wet_ground_remains", Flow.wet_mass_mg(book.world("pavement")) == 4000)
	var energy := 0
	for id in targets:
		var h: Dictionary = book.world(id).components.thermal
		energy += int(h.sensible_micro_J) - roundi(293. * h.heat_capacity_J_per_K * 1e6) + int(h.film_latent_micro_J)
		var vapor := book.world(id + "/water_vapor")
		if vapor: energy += Flow.total_mg(vapor.content.lot) * Thermal.VAPORIZATION_UJ_PER_MG
	check("independent_enthalpy_inventory", energy == accounts.heat.opening_uJ - book.account("heat").available_micro)
	audit.merge({"pulse_uJ": PULSE, "pulses": pulses, "first_sensible_tick": traces, "ignition_tick": ignitions,
		"wet_max_mg": wet_max, "vaporized_mg": steam, "contacts_world": touch, "inventory_enthalpy_gain_uJ": energy})
	if take == "fire":
		audit.load = {"peak_ratio": peak_load, "before_cut_y": cut_y, "after_cut_y": stone.position.y, "minimum_vy": drop_speed}
		check("wet_veil_steamed", steam.get("veil") == 8000)
		check("stone_landed_intact", drop_speed < -2. and stone.position.y < cut_y - 1.5 and book.world("load").engine_binding == stone)
