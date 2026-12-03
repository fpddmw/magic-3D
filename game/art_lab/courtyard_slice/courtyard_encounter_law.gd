extends Node
## Routes typed steps to frozen WorldLaw providers in a single HallWorld.
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Segmented = preload("res://world_law/proxies/segmented_front.gd")
const Field = preload("res://world_law/proxies/field_proxy.gd")
const Guide = preload("res://world_law/proxies/constraint_proxy.gd")
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Phase = preload("res://world_law/capabilities/phase_change.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Support = preload("res://world_law/capabilities/mechanical_support.gd")
const Optical = preload("res://world_law/proxies/optical_proxy.gd")
const Arsenal = preload("courtyard_arsenal.gd")
const LEGACY_DSL_DATA := "res://data/magic_v0_3/"

class FieldPorts extends Node3D:
	var world
	var player: CharacterBody3D

var bench
var arsenal: Arsenal
var receipts := ChannelReceipt.TickQueue.new()
var pool: Pool
var ground_mg := 0
var field: Field
var guide_live := false
var audit: Dictionary
var history: Array[Dictionary] = []
var serial := 0
var clock := 0.0
var fired_at := -1.0
var ice_visual: Node3D
var support_samples := 0
var support_height_min := INF
var support_height_max := -INF
var _ports: FieldPorts
var _steps: Array[Dictionary] = []
var _beats: Array[String] = []
var _water_views: Dictionary
var _ice_views: Dictionary
var _rock_origins: Dictionary
var _incoming: Dictionary
var _observed_bodies: Dictionary
var _hit_pairs: Dictionary
var _retired := true


func bind(scene) -> void:
	bench = scene
	_ports = FieldPorts.new()
	_ports.world = bench.world
	add_child(_ports)
	pool = Pool.new()
	pool.position = bench.to_local(bench.water.get_parent_node_3d().global_position)
	var dimensions: Vector3 = bench.POOL_DIMENSIONS
	ground_mg = roundi(dimensions.x * dimensions.y * dimensions.z * Pool.ICE_DENSITY_MG_M3)
	add_child(pool)
	assert(pool.configure(Flow.new(bench.world.ledger, receipts), "pool", ground_mg, Vector2(dimensions.x, dimensions.z)))
	assert(bench.world.ledger.issue_lot("pool", "spring_water", "water", ground_mg))
	pool.set_meta("mechanical_support", self)
	_water_views[pool.get_instance_id()] = bench.water
	bench.stage.cast_omen.connect(_on_beat.bind("omen_peak"))
	bench.stage.cast_release.connect(_on_beat.bind("commit_release"))
	bench.stage.interrupted.connect(interrupt)
	arsenal = Arsenal.new()
	add_child(arsenal)
	arsenal.bind(bench, self)
	if bench.stage.has_signal("channel_ended"):
		bench.stage.connect("channel_ended", _on_channel_ended)


func _on_channel_ended(reason: StringName) -> void:
	arsenal.end(String(reason))
	_read_receipts()


## Only the catalog-checked v0.3 port calls this. These provider settings never
## enter SpellPresentationSpec or the formal v0.5 admission handoff.
func legacy_dsl_steps(presentation: Spec, scale_name: String, quote: Dictionary) -> Array[Dictionary]:
	var steps := presentation.capability_steps()
	var tariff: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEGACY_DSL_DATA + "tariff.json"))
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LEGACY_DSL_DATA + "registry.json"))
	if not tariff.scale.has(scale_name) or quote.tariff_version != tariff.version:
		steps.clear()
		return steps
	var multiplier: float = tariff.scale[scale_name]
	var units: Dictionary = tariff.world_units
	for declaration in presentation.operations:
		if not quote.rates.has(declaration.node):
			continue
		var extent: float = declaration.geometry.get("extent_m", 0.0)
		var seconds: float = declaration.contract.max_s
		if extent <= 0.0 or seconds <= 0.0:
			continue
		var params := {"duration_s": seconds}
		match declaration.kind:
			"field":
				if declaration.axis not in ["up", "down", "aim"]:
					continue
				params.merge({"axis": declaration.axis, "radius_m": extent, "max_receivers": int(registry.limits.targets),
					"peak_m_s2": units.acceleration * multiplier, "fund_local_field": true})
			"load_bearing_barrier":
				params.merge({"width_m": minf(extent, 4.5), "height_m": 0.7,
					"capacity_N": units.load_capacity * multiplier * PhysicsScalesV04.G0_M_S2})
			"thermal_warm":
				params.merge({"radius_m": minf(extent, 3.0), "joules": units.heat_per_s * multiplier * seconds})
			"phase_change":
				var propagation: Dictionary = declaration.params.propagation
				var reach := minf(extent, propagation.get("reach_m", extent))
				var travel := minf(seconds, reach / float(propagation.speed_m_s)) if propagation.has("speed_m_s") else seconds
				params.merge({"slices": 12, "cadence_s": travel / 12.0, "reach_m": minf(reach, 1.6)})
			"optical_screen", "sensing":
				params.merge({"width_m": minf(extent, 4.5), "transmission": units.transmission if declaration.ability == "attenuate" else 1.0,
					"light_level": units.light_level * multiplier if declaration.ability == "illuminate" else 0.0})
			"conduct":
				params.radius_m = extent
			_:
				continue
		steps.append({"id": declaration.id, "kind": declaration.kind, "beat": declaration.beat, "params": params})
	return steps


func arm(next: Spec, legacy_steps: Array[Dictionary] = []) -> void:
	if serial > 0:
		history.append(audit.duplicate(true))
	serial += 1
	clock = 0.0
	fired_at = -1.0
	_steps = next.capability_steps() if legacy_steps.is_empty() else legacy_steps.duplicate(true)
	for i in _steps.size():
		var step := _steps[i]
		step.id = step.get("id", "main")
		step.process = "courtyard/%d/%s%s" % [serial, step.kind, "" if i == 0 else "/%d" % i]
		step.started = false
		step.done = false
	_beats.clear()
	_retired = false
	_incoming.clear()
	_hit_pairs.clear()
	_rock_origins.clear()
	for row in _materials():
		_rock_origins[row.record.world_id] = row.body.global_position
	audit = {"family": String(next.family), "serial":serial, "receipts":{}, "operations":[],
		"first_column_time_s":-1.0, "first_actor_time_s":-1.0, "partial_front":{},
		"actor_stagger":false, "actor_hitstop_ms":0.0, "rock_contacts":[], "guided_ids":[],
		"rock_peak_lift_m":0.0, "rock_peak_speed_m_s":0.0, "rocks_released":false,
		"ice_frozen_mg":0, "ice_signed_thermal_uJ":0, "ice_after_cancel_mg":0, "actor_support_samples":0,
		"actor_crossed":false, "field_rock_receipts":0, "field_rock_ascent_m":0.0,
		"field_lifts_m":{}, "field_cancelled":false, "thermal_J":0.0}


func _on_beat(_recipe: Spec, beat: String) -> void:
	_beats.append(beat)


func advance(dt: float) -> void:
	if _retired:
		_read_receipts()
		return
	clock += dt
	if "commit_release" in _beats:
		fired_at = clock
	for step in _steps:
		if not step.started and step.beat in _beats:
			step.started = true
			step.at_s = clock
			_start(step)
		if step.started and not step.done:
			_tick(step, dt)
	_beats.clear()
	_read_receipts()
	_sample_positions()
	if not arsenal.live and fired_at >= 0.0 and _steps.all(func(step): return step.done):
		_retired = true
		bench.stage.finish()


func _start(step: Dictionary) -> void:
	audit.operations.append(step.kind)
	match step.kind:
		"front": _front_started(step)
		"guided_motion": _guides_started(step)
		"phase_change": _freeze_started(step)
		"field": _field_started(step)
		"load_bearing_barrier": _support_started(step)
		"thermal_warm": _warm_started(step)
		"optical_screen", "sensing": _optical_started(step)
		"conduct": _conduct_started(step)
		"compression_field", "gravity_counteract", "thermal_radiation", "structural_detach":
			step.done = true


func _tick(step: Dictionary, dt: float) -> void:
	match step.kind:
		"front":
			var front: Segmented = step.provider
			var ended := front.advance_sections(dt)
			bench.stage.front_sample(front.pose, front.segment_states(), step.id)
			step.done = not ended.is_empty()
		"guided_motion": _guide_tick(step)
		"phase_change": _freeze_tick(step)
		"field":
			if step.get("axis_field", false):
				_axis_field_tick(step, dt)
			if clock - step.at_s >= float(step.params.get("duration_s", 1.55)):
				_close(step, false)
		_:
			if clock - step.at_s >= float(step.params.get("duration_s", 1.0)):
				_close(step, false)


func _records() -> Array:
	# The frozen ledger exposes lookup by ID and stores its registry here.
	# Read the authoritative records so provider eligibility follows rebindings.
	return bench.world.ledger._worlds.values()


func _moving_stone(record) -> RigidBody3D:
	if not record or record.components.get("medium_profile", "") not in ["rock", "earth"]:
		return null
	var body = record.engine_binding
	if is_instance_valid(body) and body is RigidBody3D and body.is_inside_tree() and not body.freeze and body.collision_layer != 0:
		return body
	return null


func _materials() -> Array[Dictionary]:
	var bodies: Array[Dictionary] = []
	for record in _records():
		var body := _moving_stone(record)
		if body:
			bodies.append({"record":record, "body":body})
	return bodies


func _within(point: Vector3, radius: float, count: int, planar: bool, field_sources_only := false) -> Array[Dictionary]:
	var sources: Array[Dictionary] = []
	if field_sources_only:
		# The compression field already indexes its live bodies with this group.
		# Ledger entries for airborne mass packets have no visual body to orbit.
		for node in get_tree().get_nodes_in_group(&"world_body"):
			if node is RigidBody3D:
				var record = bench.world.ledger.world(ChannelReceipt.body_id(node))
				if _moving_stone(record) == node:
					sources.append({"record":record, "body":node})
	else:
		sources = _materials()
	var jobs: Array[Dictionary] = []
	for row in sources:
		var delta: Vector3 = row.body.global_position - point
		if planar:
			delta.y = 0.0
		var distance := delta.length()
		if distance <= radius:
			row.distance = distance
			jobs.append(row)
	jobs.sort_custom(func(a,b): return a.record.world_id < b.record.world_id if a.distance == b.distance else a.distance < b.distance)
	return jobs.slice(0, maxi(count, 0))


func _front_started(step: Dictionary) -> void:
	var config: Dictionary = step.params.duplicate()
	for sibling in _steps:
		if sibling.kind == "structural_detach" and sibling.params.get("axis") == "shear":
			step.structural_force_N = sibling.params.force_N
			step.id = "front"
	var impulse: float = config.get("impulse_Ns", step.get("structural_force_N",0.) * config.get("segments",12) / Engine.physics_ticks_per_second)
	var charge: Dictionary = config.get("reserve", {})
	if not charge.is_empty():
		var paid_fraction := clampf(clock / float(charge.full_charge_s), 0.0, 1.0)
		audit.reserve_fraction = paid_fraction
		if paid_fraction < float(charge.min_release_ratio):
			step.done = true
			return
		impulse *= paid_fraction
	var front := Segmented.new()
	front.configure(bench, config, config.range_m)
	var origin: Vector3 = bench.mage.global_position + Vector3.UP * .88 + bench.heading * .65
	front.attach(Transform3D(Basis.looking_at(bench.heading, Vector3.UP), origin))
	step.provider = front
	if front.begin(step.process, impulse, receipts):
		bench.stage.front_started(front.pose, front.arc_mix, step.id)
		bench.stage.front_sample(front.pose, front.segment_states(), step.id)
	else:
		step.done = true


func _guides_started(step: Dictionary) -> void:
	var settings: Dictionary = step.params
	var source: Vector3 = bench.stage.anchor_point(settings.get("source_anchor", "aim_point"))
	var chosen := _within(source, settings.source_radius_m, settings.max_receivers, true)
	# A compacted body is a single costly guided shot. The normal rubble cast
	# keeps its multi-body radius and ordering when there is no dense product.
	for row in chosen:
		if row.record.components.has("compression_phase"):
			chosen = [row]
			break
	step.guides = []
	audit.guide_source_m = _vec(source)
	audit.guide_target_m = _vec(bench.stage.aim_ground)
	audit.guide_radius_m = settings.source_radius_m
	if chosen.is_empty():
		step.done = true
		return
	var account = bench.world.ledger.open_account(step.process, "support_capacity",
		roundi(settings.force_N * chosen.size() * 1.e6))
	var sources: Array[RigidBody3D] = []
	for row in chosen:
		var body: RigidBody3D = row.body
		var id: String = row.record.world_id
		var grant := Grant.new()
		var anchor := Guide.new()
		add_child(grant)
		add_child(anchor)
		anchor.global_position = body.global_position
		if grant.grant_capability(bench.world.ledger, step.process + "/" + id,
				"caster", id, "guided_motion", settings.force_N, account, 0, receipts, id) \
				and anchor.attach(grant, settings.speed_m_s, .095):
			var goal: Vector3 = bench.stage.aim_ground + Vector3.UP * .85
			step.guides.append({"body":body, "anchor":anchor, "grant":grant, "start":body.global_position,
				"goal":goal, "launch_from":Vector3.INF})
			audit.guided_ids.append(id)
			sources.append(body)
			if not _observed_bodies.has(id):
				_observed_bodies[id] = true
				body.contact_monitor = true
				body.max_contacts_reported = maxi(body.max_contacts_reported, 8)
				body.body_entered.connect(_queue_rock_contact.bind(body))
		else:
			anchor.queue_free()
			grant.queue_free()
	guide_live = not step.guides.is_empty()
	bench.stage.stone_sources.assign(sources)
	bench.stage.guide_started(source)
	step.done = not guide_live


func _guide_tick(step: Dictionary) -> void:
	if step.get("released", false):
		step.done = clock - fired_at > 1.65
		return
	for job in step.guides:
		var body: RigidBody3D = job.body
		if not is_instance_valid(body):
			continue
		_incoming[body.get_instance_id()] = body.linear_velocity
		if fired_at < 0.0:
			job.anchor.global_position = job.start + Vector3.UP * float(step.params.lift_m)
		else:
			if not job.launch_from.is_finite():
				job.launch_from = job.anchor.global_position
			var progress := clampf((clock-fired_at)/float(step.params.guidance_s),0,1)
			job.anchor.global_position = job.launch_from.lerp(job.goal, progress)
		audit.rock_peak_lift_m = maxf(audit.rock_peak_lift_m, body.global_position.y - job.start.y)
		audit.rock_peak_speed_m_s = maxf(audit.rock_peak_speed_m_s, body.linear_velocity.length())
	if fired_at >= 0.0 and clock - fired_at >= float(step.params.guidance_s):
		_release_guides(step)


func _release_guides(step: Dictionary) -> void:
	for job in step.guides:
		job.grant.sever_relation("released")
		job.anchor.queue_free()
		job.grant.queue_free()
	step.guides.clear()
	step.released = true
	guide_live = false
	audit.rocks_released = true


func _queue_rock_contact(other: Node, body: RigidBody3D) -> void:
	if _retired or fired_at < 0.0 or str(body.get_meta("world_id","")) not in audit.guided_ids:
		return
	if other == bench.column or other == bench.knight:
		_resolve_impact.call_deferred(other, body, _incoming.get(body.get_instance_id(), body.linear_velocity), serial)


func _resolve_impact(other: Node3D, body: RigidBody3D, incoming: Vector3, cast_serial: int) -> void:
	if cast_serial != serial or not is_instance_valid(other) or not is_instance_valid(body):
		return
	var key := "%s/%s" % [body.get_instance_id(), other.get_instance_id()]
	if _hit_pairs.has(key):
		return
	var at := body.global_position
	var direction := (other.global_position-at).slide(Vector3.UP).normalized()
	var closing_speed := maxf(0.0, incoming.dot(direction))
	var impulse := body.mass * closing_speed
	if impulse < 12.0:
		return
	_hit_pairs[key] = true
	var actor_hit: bool = other == bench.knight
	var poise_before: float = bench.knight.poise if actor_hit else 0.
	if actor_hit and not bench.knight_defeated:
		bench.knight.apply_world_impulse(direction*impulse, at, impulse*.88)
	audit.rock_contacts.append({"body":body.get_meta("world_id"),"receiver":ChannelReceipt.body_id(other),
		"at_s":clock,"tick":Engine.get_physics_frames(),"impulse_Ns":impulse,"actor_stagger":actor_hit and bench.knight.state==&"staggered",
		"poise_before":poise_before,"poise_after":bench.knight.poise if actor_hit else 0.})
	bench.stage.committed_contact(at,-direction,actor_hit)


func _liquid_lots(cell: Pool) -> Dictionary:
	var lots := {}
	for id in cell.record.content.lot:
		var amount := cell.flow.liquid_mg(cell.record, id)
		if amount > 0:
			lots[id] = amount
	return lots


func _nearest_pool(point: Vector3, reach: float) -> Pool:
	var selected: Pool
	var nearest := reach
	for record in _records():
		var cell = record.engine_binding
		if not is_instance_valid(cell) or not cell is Pool or not record.components.has("water_cell") or _liquid_lots(cell).is_empty():
			continue
		var local: Vector3 = cell.to_local(point)
		var half: Vector2 = record.geometry.footprint_m * .5
		var outside := Vector2(maxf(0,absf(local.x)-half.x), maxf(0,absf(local.z)-half.y))
		var distance := outside.length()
		if distance <= nearest and (distance < nearest or not selected or record.world_id < selected.record.world_id):
			nearest = distance
			selected = cell
	return selected


func _freeze_started(step: Dictionary) -> void:
	var cell := _nearest_pool(bench.stage.aim_ground, step.params.reach_m)
	if not cell:
		bench.stage.dry_phase(bench.stage.aim_ground)
		audit.dry_phase_m = _vec(bench.stage.aim_ground)
		return
	step.cell = cell
	step.lots = _liquid_lots(cell)
	step.mass_mg = Flow.total_mg(step.lots)
	step.slice = 0
	step.frozen = 0
	step.sink = step.process + "/heat_sink"
	bench.world.ledger.open_account(step.sink, "thermal_J", int(step.mass_mg) * Phase.FUSION_UJ_PER_MG)
	audit.phase_receiver = cell.record.world_id


func _freeze_tick(step: Dictionary) -> void:
	var age: float = clock - step.at_s
	if age > 3.25:
		step.done = true
		return
	if not step.has("cell"):
		if age > .85: step.done = true
		return
	if step.slice >= int(step.params.slices) or age < step.slice * float(step.params.cadence_s):
		return
	step.slice += 1
	var target := roundi(step.mass_mg * float(step.slice) / int(step.params.slices))
	var remaining: int = target - step.frozen
	var cell: Pool = step.cell
	var sequence := 0
	for lot in _liquid_lots(cell):
		var increment := mini(remaining, cell.flow.liquid_mg(cell.record, lot))
		if increment <= 0: break
		var status := Phase.freeze(cell, lot, increment, step.sink, "%s/%d/%d" % [step.process,step.slice,sequence])
		if status != "committed":
			audit.freeze_failure = status
			break
		sequence += 1
		remaining -= increment
		step.frozen += increment


func _field_started(step: Dictionary) -> void:
	var center: Vector3 = bench.stage.center
	var body: Node3D = bench.stage.carrier_nodes.get(step.id)
	if is_instance_valid(body):
		center = body.global_position
	var p: Dictionary = step.params
	audit.field_center_m = _vec(center)
	if p.get("axis","") in ["up","down","aim"]:
		step.center = center
		step.axis_field = true
		var impulse: float = p.get("impulse_Ns", 0.0)
		var work: float = p.get("work_J", 0.0)
		if p.get("fund_local_field", false):
			# Bound the legacy preview by the declared acceleration and lifetime
			# over the live masses at commit, including their initial kinetic work.
			var speed_gain: float = p.peak_m_s2 * p.duration_s
			for row in _within(center, p.radius_m, p.max_receivers, false):
				var receiver: RigidBody3D = row.body
				var budget_Ns := receiver.mass * speed_gain
				impulse += budget_Ns
				work += budget_Ns * (receiver.linear_velocity.length() + 0.5 * speed_gain)
		step.budget = bench.world.ledger.create_effect(step.process, "funded_region", "mechanical", "kinetic", roundi(impulse*1.e6)) if impulse > 0.0 else null
		step.work = work
		audit.field_attached = step.budget != null
	else:
		var provider := Field.new()
		add_child(provider)
		provider.global_position = center
		var definition := {"Subjects":{"radius_m":p.radius_m,"max_receivers":p.max_receivers},
			"Relations":{"direction":"radial_out" if p.get("axis")=="radial_out" else "radial_in",
				"softening_m":p.softening_m,"peak_m_s2":p.peak_m_s2}}
		audit.field_attached = provider.attach(_ports, step.process, definition, p.impulse_Ns, p.work_J, p.reaction_Ns, receipts)
		step.provider = provider
		field = provider
	bench.stage.committed_contact(center,Vector3.UP,false,false)


func _axis_field_tick(step: Dictionary, dt: float) -> void:
	if not step.budget or step.budget.remaining_micro <= 0 or step.work <= 0.0:
		return
	var p: Dictionary = step.params
	var axis: Vector3 = bench.world.axis(p.axis, step.center, bench.heading, step.center)
	for row in _within(step.center, p.radius_m, p.max_receivers, false):
		var body: RigidBody3D = row.body
		var weight := pow(1.0 - pow(float(row.distance)/float(p.radius_m),2),2)
		var cap := sqrt(pow(body.mass*maxf(0.0,body.linear_velocity.dot(axis)),2)+2*body.mass*step.work) \
			- body.mass*maxf(0.0,body.linear_velocity.dot(axis))
		var impulse := minf(cap,minf(body.mass*p.peak_m_s2*weight*dt,step.budget.remaining_micro/1.e6))
		if impulse <= 0.0: continue
		var work := maxf(0.0,impulse*body.linear_velocity.dot(axis)+impulse*impulse/(2.0*body.mass))
		if bench.world.deliver(body,axis*impulse):
			step.budget.remaining_micro -= roundi(impulse*1.e6)
			step.work -= work
			_publish(step,row.record.world_id,"field_acceleration","mechanical",body.global_position,{"applied_impulse_Ns":axis*impulse})


func _support_started(step: Dictionary) -> void:
	var provider := Support.new()
	var grant := Grant.new()
	add_child(provider)
	add_child(grant)
	provider.global_position = bench.stage.aim_ground + Vector3.UP * float(step.params.height_m)
	var body: Node3D = bench.stage.carrier_nodes.get(step.id)
	if is_instance_valid(body): provider.global_position = body.global_position
	var record = bench.world.ledger.create_world(step.process,"manifested",provider)
	var account = bench.world.ledger.open_account(step.process,"support_capacity",roundi(step.params.capacity_N*1.e6))
	var admitted := grant.grant_capability(bench.world.ledger,step.process+"/grant","caster",record.world_id,
		"mechanical_support",step.params.capacity_N,account,0,receipts)
	audit.barrier_attached = admitted and provider.attach(bench.world.ledger,record.world_id,
		Vector3(step.params.width_m,.12,step.params.width_m*.6),step.params.capacity_N,false,receipts,grant)
	step.provider = provider
	step.grant = grant
	if audit.barrier_attached:
		_publish(step,record.world_id,"mechanical_support","mechanical",provider.global_position,{"capacity_N":step.params.capacity_N})


func _warm_started(step: Dictionary) -> void:
	var aim: Vector3 = bench.stage.aim_ground
	var nearby := _within(aim,step.params.radius_m,1,true)
	var record
	if nearby.is_empty():
		var query := PhysicsRayQueryParameters3D.create(aim+Vector3.UP*.65,aim-Vector3.UP*.5)
		var hit: Dictionary = bench.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty(): return
		var id: String = bench.world.controller_id(hit.collider)
		record = bench.world.ledger.world(id)
	else:
		record = nearby[0].record
	if not record.components.has("thermal"):
		Thermal.configure(record,288.0,1200.0)
	var account = bench.world.ledger.open_account(step.process,"thermal_J",roundi(step.params.joules*1.e6))
	var exchange := Thermal.new(Flow.new(bench.world.ledger,receipts))
	var status := exchange.exchange(record.world_id,account.account_id,step.process,int(account.available_micro))
	audit.thermal_receiver = record.world_id
	audit.thermal_status = status
	if status == "committed":
		audit.thermal_J += float(step.params.joules)
		bench.stage.committed_contact(aim,Vector3.UP,false,false)


func _optical_started(step: Dictionary) -> void:
	var proxy := Optical.new()
	proxy.configure(bench,{"speed_m_s":1.0,"width_m":step.params.width_m,
		"transmission":step.params.transmission,"light_level":step.params.light_level},1.0)
	proxy.attach(Transform3D(Basis.looking_at(bench.heading,Vector3.UP),bench.stage.aim_ground+Vector3.UP*.7))
	proxy.begin(step.process,receipts)
	step.provider = proxy


func _conduct_started(step: Dictionary) -> void:
	# An admitted network can be unbound in the courtyard. Preserve that
	# diagnosis instead of manufacturing a conductor or a committed receipt.
	audit.conduct_status = "missing_live_conductor"
	for record in _records():
		if is_instance_valid(record.engine_binding) and record.components.get("conductivity_S_m",0.0)>0.0:
			audit.conduct_status = "requires_connected_source"
			break


func _publish(step: Dictionary, receiver: String, ability: String, channel: String, at: Vector3, changes: Dictionary) -> void:
	receipts.enqueue(ChannelReceipt.committed("%s/%s/%s/%d"%[step.process,receiver,ability,Engine.get_physics_frames()],
		step.process,receiver,ability,channel,{"position":at},{},changes))


func _read_receipts() -> void:
	for item in receipts.drain():
		if not audit.has("receipts"):
			continue
		arsenal.observe(item)
		audit.receipts[item.capability] = int(audit.receipts.get(item.capability,0))+1
		if item.capability == "front_propagation" and item.changes.get("local_block",false):
			for step in _steps:
				if item.source == step.process:
					_front_contact(step,item)
					break
		elif item.capability == "phase_change" and item.changes.has("ice_delta_mg"):
			_ice_receipt(item)
		elif item.capability == "field_acceleration" and item.changes.has("applied_impulse_Ns"):
			audit.field_rock_receipts += 1


func _front_contact(step: Dictionary, item: ChannelReceipt) -> void:
	arsenal.wind_contact(step, item)
	var receiver: String = item.receivers[0]
	var at: Vector3 = item.locality.position
	var normal: Vector3 = item.locality.normal
	if receiver == "column" and audit.first_column_time_s < 0:
		audit.first_column_time_s = clock
		var bins: Array = step.provider.segment_states()
		var left := 0
		var right := 0
		for i in bins.size():
			if bins[i].alive:
				if i < bins.size()*.5: left += 1
				else: right += 1
		audit.partial_front = {"left_alive":left,"right_alive":right,"blocked":bins.size()-left-right}
		bench.stage.committed_contact(at,normal,false)
	elif receiver == "knight" and not step.get("actor_hit",false):
		step.actor_hit = true
		audit.first_actor_time_s = clock
		var impulse: float = item.changes.dissipated_Ns
		bench.knight.apply_world_impulse(bench.heading*impulse,at,step.params.get("poise_damage", 0.))
		audit.actor_impulse_Ns = impulse
		audit.actor_stagger = bench.knight.state == &"staggered"
		audit.actor_hitstop_ms = bench.knight.HITSTOP_SECONDS*1000.0 if bench.knight.rig.animation_player.speed_scale==0.0 else 0.0
		bench.stage.committed_contact(at,normal,true,false)


func _ice_receipt(item: ChannelReceipt) -> void:
	for step in _steps:
		if not step.has("cell") or step.cell.record.world_id != item.receivers[0]:
			continue
		var cell: Pool = step.cell
		var quantity := Flow.total_mg(cell.record.components.water_cell.ice_lots)
		var capacity: int = cell.record.components.water_cell.capacity_mg
		var xz: Vector2 = cell.record.geometry.footprint_m
		var dim := Vector3(xz.x,capacity/(Pool.ICE_DENSITY_MG_M3*xz.x*xz.y),xz.y)
		var key := cell.get_instance_id()
		var sheet: Node3D = bench.stage.freeze_sample(pow(float(quantity)/capacity,1./3.),
			cell.global_position,dim,_ice_views.get(key),step.id)
		_ice_views[key] = sheet
		if cell == pool: ice_visual = sheet
		audit.ice_frozen_mg += int(item.changes.ice_delta_mg)
		audit.ice_signed_thermal_uJ += int(item.changes.latent_micro_J)
		if not step.get("ice_cue",false):
			step.ice_cue = true
			bench.stage.committed_contact(cell.global_position+Vector3.UP*dim.y,Vector3.UP,false,false)
		if quantity == capacity and _water_views.has(key):
			_water_views[key].hide()
			for sign_z in [-1.0,1.0]:
				for fraction_x in [-.72,0.,.72]:
					bench.stage.project_mark(cell.global_position+Vector3(dim.x*.5*fraction_x,dim.y+.03,sign_z*(dim.z*.5+.11)),.87,2,.44)
		break


func _sample_positions() -> void:
	if "field" in audit.operations:
		# Only bodies present when the cast began have a baseline height.
		for id in _rock_origins:
			var body := _moving_stone(bench.world.ledger.world(id))
			if not body: continue
			var gain: float = maxf(0.0,body.global_position.y-_rock_origins[id].y)
			audit.field_lifts_m[id] = maxf(audit.field_lifts_m.get(id,0.0),gain)
			audit.field_rock_ascent_m = maxf(audit.field_rock_ascent_m,gain)
	audit.actor_support_samples = support_samples


func _close(step: Dictionary, cancelled: bool) -> void:
	var provider = step.get("provider")
	if step.kind == "guided_motion" and step.has("guides") and not step.get("released",false):
		_release_guides(step)
	elif step.kind == "field":
		audit.field_cancelled = cancelled
		if step.get("axis_field",false) and step.budget:
			step.budget.geometry.ended_tick = Engine.get_physics_frames()
			step.budget.remaining_micro = 0
		if provider and is_instance_valid(provider):
			provider.release()
			provider.queue_free()
			if field == provider: field = null
	elif step.kind in ["optical_screen","sensing","front"] and provider:
		provider.release()
	elif step.kind == "load_bearing_barrier" and is_instance_valid(provider):
		step.grant.sever_relation("released")
		provider.queue_free()
		step.grant.queue_free()
	elif step.kind == "phase_change" and cancelled:
		audit.ice_after_cancel_mg = ice_mass_mg()
	step.done = true


func interrupt() -> void:
	arsenal.end("interrupted")
	_beats.clear()
	for step in _steps:
		if step.started and not step.done:
			_close(step,true)
	_read_receipts()
	_retired = true


func character_contact(body: CharacterBody3D, mass_kg: float, point: Vector3, normal: Vector3) -> void:
	if body == bench.mage and is_equal_approx(mass_kg,bench.mage.mass) and normal.y > .6:
		support_samples += 1
		support_height_min = minf(support_height_min,point.y)
		support_height_max = maxf(support_height_max,point.y)


func ice_mass_mg() -> int:
	return Flow.total_mg(pool.record.components.water_cell.ice_lots)


func _vec(p: Vector3) -> Array[float]:
	return [p.x,p.y,p.z]
