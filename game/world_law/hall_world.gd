extends Node3D

var media := ["ambient_air"]
var slots: Dictionary = {}
var ledger := preload("res://world_law/world_ledger.gd").new()
var edges: Array = []
var units: Dictionary
var director
var max_bodies := 64
signal material_contact(body: RigidBody3D)
var target_limit := 16
var damage_events := 0
var shard_surface_hook: Callable


func apply_shard_surface(body: RigidBody3D) -> void:
	if shard_surface_hook.is_valid():
		shard_surface_hook.call(body)


func controller_id(body: PhysicsBody3D) -> String:
	var id := ChannelReceipt.body_id(body)
	if not ledger.world(id):
		ledger.create_world(id, "world", body)
	return id


func make_body(
	label: String, p: Vector3, mass_kg: float, size: Vector3, mat: Material, attrs: Dictionary
) -> RigidBody3D:
	if get_tree().get_nodes_in_group("world_body").size() >= max_bodies:
		return null
	var b = RigidBody3D.new()
	b.name = label
	b.position = p
	b.mass = mass_kg
	b.contact_monitor = true
	b.max_contacts_reported = 8
	b.continuous_cd = true
	for k in attrs:
		b.set_meta(k, attrs[k])
	var m = MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = size
	m.material_override = mat
	var c = CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	b.add_child(m)
	b.add_child(c)
	add_child(b, true)
	b.add_to_group("world_body")
	b.body_entered.connect(func(_other): material_contact.emit(b))
	return b


func axis(kind: String, origin: Vector3, aim: Vector3, p: Vector3) -> Vector3:
	match kind:
		"aim":
			return aim
		"up":
			return Vector3.UP
		"down":
			return Vector3.DOWN
		"radial_in":
			return (origin - p).normalized()
		"radial_out":
			return (p - origin).normalized()
		_:
			return Vector3.UP.cross(p - origin).normalized()


func column_weight(geometry: Dictionary, distribution, delta: Vector3) -> float:
	var r = Vector2(delta.x, delta.z).length() / geometry.radius_m
	var y = delta.y / geometry.height_m
	if r > 1. or y < 0. or y > 1.:
		return 0.
	var radial = distribution.radial if distribution is Dictionary else distribution
	var weight = 1.
	if radial == "bell":
		weight = pow(1. - r * r, 2.)
	elif radial == "linear_falloff":
		weight = 1. - r
	if distribution is Dictionary and distribution.axial == "linear_falloff":
		weight *= 1. - y
	return weight


func column_direction(v: Dictionary, delta: Vector3) -> Vector3:
	var radial = Vector3(delta.x, 0., delta.z).normalized()
	return radial * v.radial + Vector3.UP.cross(radial) * v.tangential + Vector3.UP * v.axial


func candidates(sp: Dictionary, origin: Vector3, aim: Vector3, channel: String) -> Dictionary:
	var out = {}
	var pool = (
		[slots.self]
		if sp.get("scope") == "self" and slots.has("self")
		else get_tree().get_nodes_in_group("world_body")
	)
	for b in pool:
		if sp.get("scope") == "self" and b != slots.get("self"):
			continue
		var delta: Vector3 = b.global_position - origin
		var d = delta.length()
		var g = sp.geometry
		var w: float
		if g.shape == "column":
			w = column_weight(g, sp.distribution, delta)
			if w <= 0.:
				continue
		else:
			if d > g.extent_m:
				continue
			if g.shape == "cone" and delta.dot(aim) < d * cos(deg_to_rad(g.half_angle_deg)):
				continue
			w = 1. if sp.distribution == "uniform" else maxf(0., 1. - d / g.extent_m)
		if (
			channel == "pressure"
			or (channel == "thermal" and b.get_meta("thermal_path", "radiation") == "radiation")
		):
			if d > .01:
				var ray = PhysicsRayQueryParameters3D.create(origin, b.global_position)
				if slots.has("caster"):
					ray.exclude = [slots.caster.get_rid()]
				var hit = get_world_3d().direct_space_state.intersect_ray(ray)
				if not hit.is_empty() and hit.collider != b:
					continue
		if channel == "thermal" and b.get_meta("thermal_path", "radiation") == "insulated":
			continue
		if channel == "optical":
			var exclude: Array[RID] = [b.get_rid()]
			if slots.has("caster"):
				exclude.append(slots.caster.get_rid())
			w *= sight_transmission(origin, b.global_position, exclude)
		if w > 0.:
			out[b] = w
	if out.size() <= target_limit:
		return out
	var nearest = out.keys()
	nearest.sort_custom(
		func(a, b):
			var da = origin.distance_squared_to(a.global_position)
			var db = origin.distance_squared_to(b.global_position)
			return a.get_instance_id() < b.get_instance_id() if da == db else da < db
	)
	for i in range(target_limit, nearest.size()):
		out.erase(nearest[i])
	return out


func surface_contact(origin: Vector3, target: PhysicsBody3D) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(origin,target.global_position)
	if slots.has("caster"):
		ray.exclude = [slots.caster.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit if hit.get("collider") == target else {}


## A field may carry a body without weakening its structure. Legacy strikes opt in.
func deliver(b: PhysicsBody3D, j: Vector3, contact = null, impact_response := false) -> bool:
	if not b is RigidBody3D or not j.is_finite() or j.is_zero_approx():
		return false
	if impact_response:
		apply_structure_response(b, j.length(), contact)
	b.set_meta("disturbed_until", Engine.get_physics_frames() + 12)
	if b.freeze:
		return false
	if contact != null:
		b.apply_impulse(j, contact - b.global_position)
	else:
		b.apply_central_impulse(j)
	return true


## Also usable after an engine-settled contact: this function never applies impulse.
func apply_structure_response(b: PhysicsBody3D, load_amount: float, contact = null) -> void:
	if not is_finite(load_amount) or load_amount <= 0.:
		return
	if b.has_meta("integrity"):
		var residual := float(b.get_meta("integrity")) - load_amount
		b.set_meta("integrity", maxf(0., residual))
		damage_events += 1
		if residual <= 0. and b is RigidBody3D and b.freeze:
			b.freeze = false
			b.set_meta("broken", true)
			if contact == null and director:
				director.play_at("stone_strain", b.global_position, 1.)
	if b.has_meta("poise"):
		b.set_meta("poise", maxf(0., float(b.get_meta("poise")) - load_amount))


func support(origin: Vector3, extent: float) -> StaticBody3D:
	var b = StaticBody3D.new()
	var c = CollisionShape3D.new()
	var shape = CylinderShape3D.new()
	shape.radius = extent
	shape.height = .08
	c.shape = shape
	b.add_child(c)
	b.position = origin
	add_child(b)
	return b


func load_on(support_body: StaticBody3D) -> float:
	var kg = 0.
	for b in get_tree().get_nodes_in_group("world_body"):
		if support_body in b.get_colliding_bodies():
			kg += b.mass
	return kg


# Remaining distance and hop count both constrain propagation along live material edges.
func network(
	root, kind: String, eligible: Dictionary, reach: float, hops: int, g: Dictionary, use_world_ids := false
) -> Dictionary:
	var states = [[root, 0., 0]]
	var visited = {}
	var best = {}
	var valid := []
	for edge in edges:
		if edge.kind != kind:
			continue
		var a: Variant = _network_id(edge.a) if use_world_ids else edge.a
		var b: Variant = _network_id(edge.b) if use_world_ids else edge.b
		if eligible.has(a) and eligible.has(b):
			valid.append({"a": a, "b": b, "intact": edge.intact, "length_m": edge.length_m})
	if valid.size() > g.edges or not eligible.has(root):
		return {}
	while not states.is_empty():
		var item = states.pop_front()
		var node = item[0]
		var distance = float(item[1])
		var depth = int(item[2])
		var state = [node, depth]
		if distance > reach or visited.get(state, INF) <= distance:
			continue
		visited[state] = distance
		best[node] = minf(best.get(node, INF), distance)
		if best.size() > g.nodes:
			return {}
		if depth >= hops:
			continue
		for e in valid:
			if e.intact and (e.a == node or e.b == node):
				states.append([e.b if e.a == node else e.a, distance + e.length_m, depth + 1])
	return best


func _network_id(endpoint: Variant) -> String:
	if endpoint is String or endpoint is StringName:
		return String(endpoint)
	if is_instance_valid(endpoint) and endpoint is Node3D:
		var record := ledger.record_for_body(endpoint)
		return record.world_id if record else ""
	return ""


func remove_support(surface: StaticBody3D) -> void:
	for b in get_tree().get_nodes_in_group("world_body"):
		if surface in b.get_colliding_bodies():
			b.sleeping = false
	surface.queue_free()


var optical: Dictionary = {}


func register_steam_occlusion(id: String, center: Vector3, radius: float, transmission_val: float, ttl_s := 3.5) -> void:
	if id.is_empty() or not center.is_finite():
		return
	optical[id] = {
		"center": center,
		"normal": Vector3.UP,
		"radius": maxf(0.35, radius),
		"transmission": clampf(transmission_val, 0.05, 1.0),
		"light_level": 0.0,
		"volumetric": true,
		"ttl_s": maxf(0.1, ttl_s),
	}


func transmission(from: Vector3, to: Vector3, source_layer := "") -> float:
	var ray = to - from
	var value = 1.
	for id in optical:
		if id == source_layer:
			continue
		var layer: Dictionary = optical[id]
		if bool(layer.get("volumetric", false)):
			var len_sq: float = ray.length_squared()
			var u: float = 0.0 if len_sq <= 1.0e-8 else clampf((layer.center - from).dot(ray) / len_sq, 0.0, 1.0)
			if (from + ray * u).distance_to(layer.center) <= float(layer.radius):
				value *= float(layer.transmission)
			continue
		var crossing = ray.dot(layer.normal)
		if absf(crossing) < .00001:
			continue
		var t = (layer.center - from).dot(layer.normal) / crossing
		if t >= 0. and t <= 1. and (from + ray * t).distance_to(layer.center) <= layer.radius:
			value *= layer.transmission
	return value


## Material occluders and registered optical sheets both contribute along this sight line.
func sight_transmission(from: Vector3, to: Vector3, exclude: Array[RID] = [], source_layer := "") -> float:
	var value := transmission(from, to, source_layer)
	if from.is_equal_approx(to):
		return value
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = exclude
	query.hit_from_inside = true
	var space := get_world_3d().direct_space_state
	while value > 0.:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		value *= clampf(hit.collider.get_meta("transmission", 0.), 0., 1.)
		var visited := query.exclude
		visited.append(hit.rid)
		query.exclude = visited
	return value


func optical_illumination(point: Vector3, exclude: Array[RID] = []) -> float:
	var level := 0.
	for id in optical:
		var layer: Dictionary = optical[id]
		var falloff: float = 1. - point.distance_to(layer.center) / layer.radius
		if falloff > 0. and layer.get("light_level", 0.) > 0.:
			level += layer.light_level * falloff * sight_transmission(layer.center, point, exclude, id)
	return level


func _physics_process(dt: float) -> void:
	for opt_id: String in optical.keys():
		var layer: Dictionary = optical[opt_id]
		if layer.has("ttl_s"):
			var rem: float = float(layer.ttl_s) - dt
			if rem <= 0.0:
				optical.erase(opt_id)
			else:
				layer.ttl_s = rem
	# Paired transfers conserve heat; mass supplies finite heat capacity.
	for edge in edges:
		if edge.kind != "thermal" or not edge.intact:
			continue
		var a: RigidBody3D = edge.a
		var b: RigidBody3D = edge.b
		var ta = float(a.get_meta("temperature_delta", 0.))
		var tb = float(b.get_meta("temperature_delta", 0.))
		var q = (ta - tb) * minf(.5, dt) / (1. / a.mass + 1. / b.mass)
		a.set_meta("temperature_delta", ta - q / a.mass)
		b.set_meta("temperature_delta", tb + q / b.mass)
