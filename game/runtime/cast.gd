extends RefCounted

const MaterialSolid = preload("res://world_law/proxies/rigid_proxy.gd")

signal process_ended(pid: String, reason: String, continuing: bool)

var arena
var d: Dictionary
var quote: Dictionary
var nodes: Dictionary = {}
var contracts: Dictionary = {}
var subs: Dictionary = {}
var relations: Dictionary = {}
var parents: Dictionary = {}
var arrived: Dictionary = {}
var active: Dictionary = {}
var started: Dictionary = {}
var holds: Dictionary = {}
var bodies: Dictionary = {}
var solid_grants := {}
var surfaces: Dictionary = {}
var lights: Dictionary = {}
var broken: Dictionary = {}
var reached: Dictionary = {}
var captured: Dictionary = {}
var poses_at_cast: Dictionary = {}
var events: Array = []
var reserve := 0.
var scale_factor := 1.
var elapsed := 0.
var pending_events: Dictionary = {}
var serial: int


func setup(host, recipe: Dictionary, receipt: Dictionary, id: int) -> bool:
	arena = host
	d = recipe
	quote = receipt
	serial = id
	scale_factor = arena.tariff.scale[d.scale]
	for s in d.Subjects:
		subs[s.id] = s
	for r in d.Relations:
		relations[r.id] = r
	for c in d.Contracts:
		contracts[c.id] = c
	for n in d.Processes.nodes:
		nodes[n.id] = n
		for edge in n.on:
			for dest in edge.to:
				if not parents.has(dest):
					parents[dest] = []
				if not n.id in parents[dest]:
					parents[dest].append(n.id)
	if arena.mana < quote.upfront_mana:
		return false
	arena.mana -= quote.upfront_mana
	for s in d.Subjects:
		if s.has("spatial"):
			poses_at_cast[s.id] = capture(s)
	for pid in d.Processes.entry:
		start(pid)
	return true


func source(s: Dictionary):
	while s.source.kind in ["Borrow", "Derived"]:
		s = subs[s.source.ref]
	return arena.world.slots.get(s.source.get("slot", ""))


func capture(s: Dictionary) -> Dictionary:
	var p: Vector3 = arena.cast_origin()
	var aim: Vector3 = arena.aim()
	match s.spatial.reference.anchor:
		"source", "target":
			var b = (
				source(s)
				if s.spatial.reference.anchor == "source"
				else arena.world.slots.get("target")
			)
			if not is_instance_valid(b):
				return {}
			p = b.global_position
		"aim_point":
			p = arena.aim_point()
	return {"p": p, "aim": aim}


func pose(s: Dictionary) -> Dictionary:
	return capture(s) if s.spatial.reference.bind == "live" else captured.get(s.id, {})


func ratio() -> float:
	return clampf(reserve / quote.reserve_capacity, 0., 1.) if quote.reserve_capacity > 0. else 0.


func art(pid: String, cue: String, location = null) -> void:
	for i in d.Expression.size():
		var tr = d.Expression[i]
		if tr.process != pid or tr.cue != cue:
			continue
		if tr.has("director"):
			var remaining = contracts[nodes[pid].contract].max_s - active[pid].time
			if remaining <= arena.registry.artkit.silence_window_s:
				arena.director.quiet(serial, remaining)
			continue
		if tr.has("pose"):
			arena.player.gesture(tr.pose)
		var s: Dictionary = subs.get(tr.get("subject", ""), {})
		var ref_pose = pose(s) if not s.is_empty() else {}
		var point: Vector3 = ref_pose.get("p", arena.cast_origin())
		var beat = (
			ratio()
			if tr.bind == "fill_ratio"
			else clampf(active[pid].time / contracts[nodes[pid].contract].max_s, 0., 1.)
		)
		if cue == "impact":
			beat = 1.
		arena.director.cue(
			"%s/%s" % [serial, i],
			tr,
			s.get("spatial", {}),
			point if location == null else location,
			beat
		)


func start(pid: String) -> void:
	if started.has(pid):
		return
	started[pid] = true
	active[pid] = {"time": 0., "pulses": 0}
	for op in nodes[pid].enter:
		if not action(pid, op, 1.):
			finish(pid, {}, "missing_condition")
			return
	art(pid, "enter")
	event(pid, "ready")


func close(handle: String) -> void:
	if lights.has(handle):
		lights[handle].queue_free()
		lights.erase(handle)
	if surfaces.has(handle):
		arena.world.remove_support(surfaces[handle])
		surfaces.erase(handle)
	if is_instance_valid(bodies.get(handle)) and str(bodies[handle].get_meta("control", "world")) == str(serial):
		if solid_grants.has(handle):
			bodies[handle].release_control(solid_grants[handle])
		bodies[handle].set_meta("control", "world")
	solid_grants.erase(handle)
	# Temporary optical and sensing properties belong to this cast and handle.
	for b in arena.get_tree().get_nodes_in_group("world_body"):
		var key = "layer_%d_%s" % [serial, handle]
		if b.has_meta(key):
			b.remove_meta(key)
	arena.world.optical.erase("%d/%s" % [serial, handle])
	holds.erase(handle)


func finish(pid: String, edge: Dictionary, reason: String) -> void:
	art(pid, "exit")
	for op in nodes[pid].exit:
		if holds.get(op.target) == pid:
			if op.ability == "handoff_world":
				events.append({"event": "handoff_world", "body": bodies[op.target]})
			close(op.target)
	for h in edge.get("handoff", []):
		holds[h.handle] = h.to
	for h in holds.keys():
		if holds[h] == pid:
			close(h)
	active.erase(pid)
	var exit_kind: String = {"timeout":"completed", "contact":"completed", "release":"released",
		"interrupt":"interrupted", "supply_exhausted":"depleted", "supply_unavailable":"source_lost"
	}.get(reason,reason)
	process_ended.emit(pid, exit_kind, not edge.get("to", []).is_empty())
	events.append({"event": "exit", "reason": reason})
	for dest in edge.get("to", []):
		if not arrived.has(dest):
			arrived[dest] = []
		arrived[dest].append(pid)
		if nodes[dest].join == "any" or arrived[dest].size() == parents[dest].size():
			start(dest)


func event(pid: String, kind: String) -> void:
	if not active.has(pid):
		return
	var ready = false
	for c in contracts.values():
		if c.has("reserve"):
			ready = reserve > 0 and ratio() + .0000001 >= c.reserve.min_release_ratio
	for edge in nodes[pid].on:
		if (
			edge.event == kind
			and edge.when in ["always", "reserve_ready" if ready else "reserve_low"]
		):
			finish(pid, edge, kind)
			return
	if kind in ["timeout", "interrupt"]:
		finish(pid, {}, kind)


func input_event(kind: String) -> void:
	for pid in active.keys():
		if contracts[nodes[pid].contract].controller == "caster":
			event(pid, kind)


func step(dt: float) -> void:
	elapsed += dt
	var observed = pending_events.duplicate()
	pending_events.clear()
	for pid in observed:
		for kind in observed[pid]:
			event(pid, kind)
	for pid in active.keys():
		if not active.has(pid):
			continue
		var n = nodes[pid]
		var state = active[pid]
		var c = contracts[n.contract]
		var host_body = source(subs[c.provider]) if c.provider != "@caster" else null
		if (
			c.provider != "@caster"
			and (not is_instance_valid(host_body) or not host_body.get_meta("linked", false))
		):
			finish(pid, {}, "supply_unavailable")
			continue
		var rate: float = quote.rates[pid]
		var charge = c.has("reserve")
		var t = minf(dt, c.max_s - state.time)
		var balance: float = arena.mana if host_body == null else host_body.get_meta("mana", 0.)
		var paid = minf(rate * t, quote.reserve_capacity - reserve) if charge else rate * t
		if paid > balance:
			paid = balance
			t = paid / rate
		if host_body == null:
			arena.mana -= paid
		else:
			host_body.set_meta("mana", balance - paid)
		if charge:
			reserve += paid
		state.time += t
		for op in n.active:
			if not action(pid, op, t):
				finish(pid, {}, "missing_condition")
				break
		if not active.has(pid):
			continue
		paid_step(pid, t)
		if not active.has(pid):
			continue
		art(pid, "active")
		if n.has("repeat"):
			while (
				state.pulses < n.repeat.times
				and state.time + .000001 >= (state.pulses + 1) * n.repeat.interval_s
			):
				for op in n.repeat.actions:
					action(pid, op, 1.)
				state.pulses += 1
		if t + 0.000001 < minf(dt, c.max_s - state.time + t):
			finish(pid, {}, "supply_exhausted")
		elif state.time + .000001 >= c.max_s:
			event(pid, "timeout")


func camera_load() -> float:
	return 0.


func paid_step(_pid: String, _dt: float) -> void:
	pass


func action(pid: String, op: Dictionary, dt: float) -> bool:
	var a = op.ability
	var t = op.target
	if a == "charge":
		return true
	var rel = relations.get(t, {})
	var s: Dictionary = subs[rel.get("from", t)]
	var law = arena.world
	if a == "form":
		if s.has("medium") and s.medium not in law.media:
			return false
		if not rel.is_empty():
			if subs[rel.to].kind == "WorldRef" and not is_instance_valid(source(subs[rel.to])):
				return false
		else:
			captured[t] = poses_at_cast[t] if s.spatial.reference.bind == "cast" else capture(s)
			if captured[t].is_empty():
				return false
			if s.kind == "Material":
				var b
				match s.source.kind:
					"Manifest":
						b = arena.spawn_material(
							captured[t].p, scale_factor, s.spatial.geometry.extent_m
						)
					"Derived":
						b = bodies.get(s.source.ref)
					_:
						b = source(s)
				if (
					not is_instance_valid(b)
					or not b is RigidBody3D
					or (s.has("initial_phase") and b.get_meta("phase", "") != s.initial_phase)
				):
					return false
				var controller = str(b.get_meta("control", "world"))
				if controller != "world" and controller != str(serial):
					return false
				if s.source.kind == "Derived":
					close(s.source.ref)
				if b is MaterialSolid:
					if not b.take_control(law.controller_id(arena.player)):
						return false
					solid_grants[t] = b.control_grant
				bodies[t] = b
				b.set_meta("control", serial)
		holds[t] = pid
		return true
	var sp = s.spatial
	var at = pose(s)
	if at.is_empty():
		return false
	var p: Vector3 = at.p
	var channel = arena.registry.delivery[a]
	var u = law.units
	if a == "bear_load":
		if broken.has(t):
			return true
		if not surfaces.has(t):
			surfaces[t] = law.support(p, sp.geometry.extent_m)
		var load_kg = law.load_on(surfaces[t])
		if load_kg > scale_factor * u.load_capacity:
			broken[t] = true
			law.remove_support(surfaces[t])
			surfaces.erase(t)
			events.append({"event": "overload", "load": load_kg})
			law.director.play_at("stone_strain", p, 1.)
			art(pid, "impact", p)
		return true
	if a in ["project", "grow", "fracture", "solidify", "melt"]:
		var b = bodies.get(t)
		if not is_instance_valid(b):
			return false
		# The v0.3 box modifiers index a single mesh/shape pair and cannot
		# settle lot-backed phase, growth or structural changes.
		if b is MaterialSolid and a != "project":
			return false
		if a == "project":
			law.deliver(
				b,
				law.axis(op.axis, p, at.aim, b.global_position) * scale_factor * u.project_impulse
			)
		if a == "grow":
			var g = minf(u.max_growth, b.get_meta("growth", 0.) + dt * u.growth_per_s)
			if not b.has_meta("original_size"):
				b.set_meta("original_size", b.get_child(1).shape.size)
			b.set_meta("growth", g)
			b.get_child(1).shape.size = b.get_meta("original_size") * (1. + g)
			b.get_child(0).mesh.size = b.get_child(1).shape.size
		if a == "fracture":
			arena.fracture(b, int(u.max_fragments))
		if a in ["solidify", "melt"]:
			if (
				b.mass > scale_factor * u.phase_mass
				or b.get_meta("phase", "") != ("liquid" if a == "solidify" else "solid")
			):
				return false
			arena.phase(b, "solid" if a == "solidify" else "liquid")
		return true
	var targets: Dictionary = law.candidates(sp, p, at.aim, channel)
	if a in ["impulse", "accelerate", "sustain_force", "warm", "conduct", "freeze"]:
		if a == "conduct" or a == "freeze":
			var eligible = {}
			if not reached.has(t):
				reached[t] = {}
			var root = source(s) if a == "freeze" else null
			for b in targets:
				if (
					(a == "conduct" and b.get_meta("conductive", false))
					or (
						a == "freeze" and (b.get_meta("phase", "") == "liquid" or reached[t].has(b))
					)
				):
					eligible[b] = targets[b]
					if (
						a == "conduct"
						and (
							root == null
							or (
								p.distance_squared_to(b.global_position)
								< p.distance_squared_to(root.global_position)
							)
						)
					):
						root = b
			var pol = op.get("propagation", {})
			var reach = minf(sp.geometry.extent_m, pol.get("reach_m", 30.))
			if a == "freeze":
				reach = minf(reach, active[pid].time * pol.speed_m_s)
			var route = law.network(
				root,
				"material" if a == "freeze" else "electric",
				eligible,
				reach,
				pol.get("hops", 12),
				sp.geometry
			)
			targets.clear()
			for b in route:
				if a == "freeze":
					if 1. - pol.attenuation * route[b] > 0 and b.get_meta("phase") == "liquid":
						arena.phase(b, "solid")
						reached[t][b] = true
				else:
					targets[b] = eligible[b]
			if a == "freeze":
				return true
		var budget: float
		match a:
			"impulse":
				budget = ratio() * quote.total_impulse_budget
				reserve = 0.
			"accelerate":
				budget = scale_factor * u.acceleration * dt
			"sustain_force":
				budget = scale_factor * u.force_n * dt
			"warm":
				budget = scale_factor * u.heat_per_s * dt
			"conduct":
				budget = scale_factor * u.charge_per_pulse
		var total = 0.
		for b in targets:
			if op.get("allocation") == "distance_weighted":
				targets[b] /= 1. + p.distance_to(b.global_position)
			total += targets[b]
		if a == "sustain_force":
			total = maxf(1., total)
		var hit = false
		var impact = null
		for b in targets:
			var value = (
				budget * targets[b] * b.mass if a == "accelerate" else budget * targets[b] / total
			)
			if a == "sustain_force":
				law.deliver(b, law.column_direction(op.field_vector, b.global_position - p) * value)
			elif a in ["impulse", "accelerate"]:
				var j = law.axis(op.axis, p, at.aim, b.global_position) * value
				if law.deliver(b, j, null, a == "impulse"):
					hit = true
					var surface: Dictionary = law.surface_contact(p,b)
					if not surface.is_empty():
						impact = surface.position
			elif a == "warm":
				b.set_meta(
					"temperature_delta", b.get_meta("temperature_delta", 0.) + value / b.mass
				)
			else:
				b.set_meta("charge", b.get_meta("charge", 0.) + value)
		if hit and impact != null and a == "impulse":
			art(pid, "impact", impact)
		return true
	if a in ["attenuate", "notify", "illuminate"]:
		var key = "layer_%d_%s" % [serial, t]
		if a == "illuminate":
			if (
				not lights.has(t)
				and (
					arena.get_tree().get_nodes_in_group("field_light").size()
					< arena.registry.limits.point_lights
				)
			):
				var emitter = OmniLight3D.new()
				emitter.light_color = Color("#b0cbd9")
				arena.add_child(emitter)
				emitter.add_to_group("field_light")
				lights[t] = emitter
			if lights.has(t):
				lights[t].position = p
				lights[t].omni_range = sp.geometry.extent_m
				lights[t].light_energy = u.light_level * scale_factor
		if a == "attenuate":
			law.optical["%d/%s" % [serial, t]] = {
				"center": p,
				"normal": at.aim,
				"radius": sp.geometry.extent_m,
				"transmission": u.transmission
			}
		for b in arena.get_tree().get_nodes_in_group("world_body"):
			if b.has_meta(key):
				b.remove_meta(key)
		for b in targets:
			if a == "attenuate" and b.get_meta("sight", false):
				b.set_meta(key, {"transmission": u.transmission})
			if (
				a == "notify"
				and (
					b.get_meta("disturbance", false)
					or b.get_meta("disturbed_until", -1) >= Engine.get_physics_frames()
				)
			):
				source(subs[rel.to]).set_meta("last_signal", b.get_instance_id())
				observe(pid, "signal")
			if a == "illuminate":
				b.set_meta(key, {"illumination": u.light_level * scale_factor * targets[b]})
		return true
	return false


func observe(pid: String, kind: String) -> void:
	if not active.has(pid):
		return
	if not pending_events.has(pid):
		pending_events[pid] = []
	if kind not in pending_events[pid]:
		pending_events[pid].append(kind)
