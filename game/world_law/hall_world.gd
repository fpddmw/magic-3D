extends Node3D

const Ledger = preload("res://world_law/world_ledger.gd")
const Registry = preload("res://world_law/capabilities/medium_physics_registry.gd")
static var _live_worlds := 0


static func live_world_count() -> int:
	return _live_worlds


func _init() -> void:
	_live_worlds += 1
	Registry.acquire_cache_owner()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_live_worlds = maxi(0, _live_worlds - 1)
		Registry.release_cache_owner()
var media := ["ambient_air"]
var slots: Dictionary = {}
var ledger := Ledger.new()
var edges: Array = []
var units: Dictionary
var director
var max_bodies := 64
signal material_contact(body: RigidBody3D)
var target_limit := 16
var damage_events := 0
var shard_surface_hook: Callable
var snow_field := preload("res://world_law/capabilities/snow_field.gd").new()


func _enter_tree() -> void:
	add_to_group(&"world_law_hall")


func configure_surface(record: Ledger.WorldRecord) -> Dictionary:
	if not record:
		return {}
	var surf: Dictionary = record.components.get_or_add("surface", {})
	if not surf.has("area_m2"):
		surf.area_m2 = 4.0
	if not surf.has("frost_mass_mg"):
		surf.frost_mass_mg = 0
	if not surf.has("frost_thickness_m"):
		surf.frost_thickness_m = 0.0
	if not surf.has("dry_frost_coverage"):
		surf.dry_frost_coverage = 0.0
	return surf


func deposit_snow(body: RigidBody3D, source: Object, point: Vector3, radius: float, phi: float) -> Dictionary:
	return snow_field.deposit(ledger, body, source, point, radius, phi)


func deposit_snow_step(body: RigidBody3D, source: Object, point: Vector3, radius: float, phi: float,
		step_mg: int, slump_progress: float, is_final: bool, fallback_point: Vector3 = Vector3.INF) -> Dictionary:
	return snow_field.deposit_yield_step(ledger, body, source, point, radius, phi, step_mg, slump_progress, is_final, fallback_point)


func snow_depth_at(point: Vector3, support: PhysicsBody3D = null) -> float:
	return snow_field.depth_at(point, support)


func snow_drag_coefficient(point: Vector3, support: PhysicsBody3D = null) -> float:
	return 8.0 * snow_depth_at(point, support)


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


const VAPOR_KAPPA_M2_PER_MG := 5.2e-7

var optical: Dictionary = {}
var aero_fields: Dictionary = {}
var readout_bus: Object


static func compute_vapor_transmission(vapor_mg: int, radius_m: float) -> float:
	if vapor_mg <= 0:
		return 1.0
	var r := maxf(0.35, radius_m)
	var vol_m3 := (4.0 / 3.0) * PI * r * r * r * 0.55
	var path_m := (4.0 / 3.0) * r
	var tau := VAPOR_KAPPA_M2_PER_MG * (float(vapor_mg) / maxf(vol_m3, 1.0e-4)) * path_m
	return clampf(exp(-tau), 0.04, 1.0)


func register_steam_occlusion(id: String, center: Vector3, radius: float, transmission_val: float,
		ttl_s := 3.5, vapor_world_ids: Array = []) -> void:
	if id.is_empty() or not center.is_finite():
		return
	var merged_vapors: Array[String] = []
	var prev: Variant = optical.get(id, {}).get("vapor_world_ids", [])
	if prev is Array:
		for raw_v in prev:
			var v_id := String(raw_v)
			if not v_id.is_empty() and v_id not in merged_vapors:
				merged_vapors.append(v_id)
	for raw_v in vapor_world_ids:
		var v_id := String(raw_v)
		if not v_id.is_empty() and v_id not in merged_vapors:
			merged_vapors.append(v_id)
	var eff_rad := maxf(0.35, radius)
	var eff_tr := clampf(transmission_val, 0.05, 1.0)
	var total_v_mg := 0
	if not merged_vapors.is_empty():
		for v_id: String in merged_vapors:
			var v_rec := ledger.world(v_id)
			if v_rec:
				for mg in v_rec.content.lot.values():
					total_v_mg += int(mg)
		if total_v_mg <= 0:
			optical.erase(id)
			return
		eff_tr = compute_vapor_transmission(total_v_mg, eff_rad)
	var prev_init := int(optical.get(id, {}).get("initial_vapor_mg", 0))
	optical[id] = {
		"center": center,
		"normal": Vector3.UP,
		"radius": eff_rad,
		"transmission": eff_tr,
		"base_transmission": eff_tr,
		"vapor_mass_mg": total_v_mg,
		"initial_vapor_mg": maxi(total_v_mg, prev_init),
		"light_level": 0.0,
		"volumetric": true,
		"ttl_s": maxf(0.1, ttl_s),
		"vapor_world_ids": merged_vapors,
	}


func find_coolable_vapor_layers(center: Vector3, radius: float) -> Array[String]:
	var found: Array[String] = []
	for opt_id: String in optical:
		var layer: Dictionary = optical[opt_id]
		var lc: Vector3 = layer.get("center", Vector3.ZERO)
		var lr := float(layer.get("radius", 1.0))
		if center.is_finite() and is_finite(radius):
			if Vector2(lc.x - center.x, lc.z - center.z).length() > radius + lr:
				continue
		var has_vapor := false
		for raw_v in layer.get("vapor_world_ids", []):
			var v_rec := ledger.world(String(raw_v))
			if v_rec and not v_rec.content.lot.is_empty():
				for mg in v_rec.content.lot.values():
					if int(mg) > 0:
						has_vapor = true
						break
			if has_vapor:
				break
		if has_vapor:
			found.append(opt_id)
	found.sort()
	return found


static func _obstacle_vertical_span_m(body: Node3D) -> float:
	if not is_instance_valid(body):
		return 0.0
	var max_span := 0.0
	for child in body.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
			var shp := (child as CollisionShape3D).shape
			if shp is BoxShape3D:
				max_span = maxf(max_span, (shp as BoxShape3D).size.y)
			elif shp is CylinderShape3D:
				max_span = maxf(max_span, (shp as CylinderShape3D).height)
			elif shp is CapsuleShape3D:
				max_span = maxf(max_span, (shp as CapsuleShape3D).height)
			elif shp is ConvexPolygonShape3D:
				var pts := (shp as ConvexPolygonShape3D).points
				if not pts.is_empty():
					var min_y := INF
					var max_y := -INF
					for p: Vector3 in pts:
						min_y = minf(min_y, p.y)
						max_y = maxf(max_y, p.y)
					max_span = maxf(max_span, max_y - min_y)
	return max_span


func crystallize_vapor_layer(opt_id: String, account: Ledger.AccountRecord, operation: String,
		budget_uJ: int, center: Vector3, radius: float, ops_runner: Object = null,
		node_id: String = "", wind_dir: Vector3 = Vector3.RIGHT) -> Dictionary:
	if not optical.has(opt_id) or not account or account.unit != "thermal_J" or budget_uJ <= 0:
		return {"crystallized_mg": 0, "snow_mg": 0, "rime_mg": 0, "spent_uJ": 0}
	if not account.transaction(operation).is_empty():
		return {"crystallized_mg": 0, "snow_mg": 0, "rime_mg": 0, "spent_uJ": 0}
	var layer: Dictionary = optical[opt_id]
	var vapor_ids: Array = layer.get("vapor_world_ids", [])
	var avail_vapor := 0
	for raw_v in vapor_ids:
		var v_rec := ledger.world(String(raw_v))
		if v_rec:
			for mg in v_rec.content.lot.values():
				avail_vapor += int(mg)
	@warning_ignore("integer_division")
	var cryst_mg := mini(avail_vapor, mini(budget_uJ, account.available_micro) / snow_field.FUSION_UJ_PER_MG)
	if cryst_mg <= 0:
		return {"crystallized_mg": 0, "snow_mg": 0, "rime_mg": 0, "spent_uJ": 0}

	var cost_uJ := cryst_mg * snow_field.FUSION_UJ_PER_MG
	if not account.spend(operation, "thermal_J", cost_uJ):
		return {"crystallized_mg": 0, "snow_mg": 0, "rime_mg": 0, "spent_uJ": 0}

	var lc: Vector3 = layer.get("center", center)
	var lr := float(layer.get("radius", 1.8))
	var exclude_rids: Array[RID] = []
	var immersed: Array[Ledger.WorldRecord] = []
	for rec: Ledger.WorldRecord in ledger.bound_worlds():
		var b := rec.engine_binding
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		if Vector2(b.global_position.x - lc.x, b.global_position.z - lc.z).length() > lr + 0.55:
			continue
		var med := String(rec.components.get("medium_profile", ""))
		var is_tall_rigid := b is RigidBody3D and (med in ["ice", "rock", "wood"] or rec.components.has("surface"))
		var is_tall_col := b is StaticBody3D and _obstacle_vertical_span_m(b) >= 0.45 and rec.components.has("surface")
		if is_tall_rigid or is_tall_col:
			immersed.append(rec)
			if b is CollisionObject3D:
				exclude_rids.append((b as CollisionObject3D).get_rid())

	var rime_mg := 0
	var rime_targets: Array[Dictionary] = []
	if not immersed.is_empty() and cryst_mg >= 4:
		rime_mg = clampi(roundi(float(cryst_mg) * 0.22), 1, maxi(1, cryst_mg / 3))
		var left_rime := rime_mg
		var flow_cls := preload("res://world_law/capabilities/material_flow.gd")
		for idx in immersed.size():
			if left_rime <= 0:
				break
			var rec: Ledger.WorldRecord = immersed[idx]
			@warning_ignore("integer_division")
			var share := left_rime if idx == immersed.size() - 1 else maxi(1, left_rime / (immersed.size() - idx))
			var moved_r := 0
			var rime_shares := {}
			for raw_v in vapor_ids:
				if moved_r >= share:
					break
				var v_id := String(raw_v)
				var v_rec := ledger.world(v_id)
				if not v_rec:
					continue
				for lot_id: String in v_rec.content.lot.keys():
					var take := mini(share - moved_r, int(v_rec.content.lot[lot_id]))
					if take > 0 and ledger.split_lot(v_id, rec.world_id, lot_id, take):
						moved_r += take
						rime_shares[lot_id] = int(rime_shares.get(lot_id, 0)) + take
			if moved_r > 0:
				left_rime -= moved_r
				var med := String(rec.components.get("medium_profile", ""))
				if med == "ice":
					var prev_r := int(rec.components.get("rime_mass_mg", 0))
					rec.components.rime_mass_mg = prev_r + moved_r
					var tot_m := flow_cls.total_mg(rec.content.lot)
					var prev_phi := float(rec.components.get("porosity_air", 0.05))
					rec.components.porosity_air = snow_field.mixed_porosity(maxi(0, tot_m - moved_r), prev_phi, moved_r, 0.78)
					if rec.engine_binding is RigidBody3D:
						(rec.engine_binding as RigidBody3D).mass = maxf(0.05, float(tot_m) / float(flow_cls.MG_PER_KG))
				else:
					var surf := configure_surface(rec)
					var area := maxf(0.25, float(surf.get("area_m2", 4.0)))
					var rime_lots: Dictionary = surf.get_or_add("rime_lots", {})
					for lot_id: String in rime_shares:
						rime_lots[lot_id] = int(rime_lots.get(lot_id, 0)) + int(rime_shares[lot_id])
					surf.host_frost_mass_mg = int(surf.get("host_frost_mass_mg", 0)) + moved_r
					surf.frost_mass_mg = int(surf.get("frost_mass_mg", 0)) + moved_r
					surf.frost_thickness_m = float(surf.frost_mass_mg) / (917_000_000.0 * area)
				rime_targets.append({"rec": rec, "delta": moved_r})
		rime_mg -= left_rime

	var snow_mg := cryst_mg - rime_mg
	var snow_snap := {}
	if snow_mg > 0 and is_inside_tree() and get_world_3d() != null:
		var aero := sample_aerodynamic_context(lc, lr)
		var snow_phi := maxf(0.80, snow_field.phase_porosity({}, {}, aero))
		snow_snap = snow_field.deposit_precipitated(
			ledger, get_world_3d().direct_space_state, vapor_ids, lc, lr * 0.88, snow_mg, snow_phi, exclude_rids, Vector3(aero.wind_dir) * float(aero.wind_speed_mps)
		)
	var deposited_snow := int(snow_snap.get("delta_snow_mg", 0))
	var unplaced := snow_mg - deposited_snow
	if unplaced > 0:
		# Conservation fallback: attach remaining crystals to floor surface / condense_target so 0 mg is lost
		for rec: Ledger.WorldRecord in ledger.bound_worlds():
			if rec.components.has("surface") and is_instance_valid(rec.engine_binding):
				var moved_fb := 0
				var fallback_shares := {}
				for raw_v in vapor_ids:
					var v_id := String(raw_v)
					var v_rec := ledger.world(v_id)
					if not v_rec:
						continue
					for lot_id: String in v_rec.content.lot.keys():
						var take := mini(unplaced - moved_fb, int(v_rec.content.lot[lot_id]))
						if take > 0 and ledger.split_lot(v_id, rec.world_id, lot_id, take):
							moved_fb += take
							fallback_shares[lot_id] = int(fallback_shares.get(lot_id, 0)) + take
				if moved_fb > 0:
					var surf := configure_surface(rec)
					var area := maxf(0.25, float(surf.get("area_m2", 4.0)))
					var rime_lots: Dictionary = surf.get_or_add("rime_lots", {})
					for lot_id: String in fallback_shares:
						rime_lots[lot_id] = int(rime_lots.get(lot_id, 0)) + int(fallback_shares[lot_id])
					surf.host_frost_mass_mg = int(surf.get("host_frost_mass_mg", 0)) + moved_fb
					surf.frost_mass_mg = int(surf.get("frost_mass_mg", 0)) + moved_fb
					surf.frost_thickness_m = float(surf.frost_mass_mg) / (917_000_000.0 * area)
					break

	var rem_vapor := 0
	for raw_v in vapor_ids:
		var v_rec := ledger.world(String(raw_v))
		if v_rec:
			for mg in v_rec.content.lot.values():
				rem_vapor += int(mg)
	var new_tr := compute_vapor_transmission(rem_vapor, lr)
	layer.transmission = new_tr
	layer.vapor_mass_mg = rem_vapor
	if rem_vapor <= 0:
		optical.erase(opt_id)

	var bus: Object = readout_bus
	if ops_runner != null and ops_runner.get("readout_bus") != null:
		bus = ops_runner.get("readout_bus")
	var phen_id := String(ops_runner.get("_phenomenon_id")) if ops_runner != null and ops_runner.get("_phenomenon_id") != null else ""
	var phen_gen := int(ops_runner.get("_phenomenon_generation")) if ops_runner != null and ops_runner.get("_phenomenon_generation") != null else 0

	if is_instance_valid(bus) and bus.has_method("publish"):
		for rt: Dictionary in rime_targets:
			var r_rec: Ledger.WorldRecord = rt["rec"]
			var r_pkt := {
				"step_id": node_id,
				"world_id": r_rec.world_id,
				"medium": "rime",
				"mode": "vapor_deposition",
				"mass_mg": int(r_rec.components.get("rime_mass_mg", r_rec.components.get("surface", {}).get("host_frost_mass_mg", rt["delta"]))),
				"delta_rime_mg": int(rt["delta"]),
				"porosity_air": 0.78,
				"thickness_m": clampf(float(rt["delta"]) / 40_000_000.0, 0.005, 0.06),
				"position": r_rec.engine_binding.global_position if is_instance_valid(r_rec.engine_binding) else lc,
				"wind_dir": wind_dir,
				"radius_m": lr,
			}
			if not phen_id.is_empty():
				r_pkt.phenomenon_id = phen_id
				r_pkt.phenomenon_generation = phen_gen
			bus.publish(&"surface_deposit", r_pkt)

		if not snow_snap.is_empty():
			var s_pkt: Dictionary = snow_snap.duplicate(true)
			s_pkt.step_id = node_id
			s_pkt.optical_id = opt_id
			if not phen_id.is_empty():
				s_pkt.phenomenon_id = phen_id
				s_pkt.phenomenon_generation = phen_gen
			bus.publish(&"surface_deposit", s_pkt)

		var pc_pkt := {
			"step_id": node_id,
			"world_id": opt_id,
			"optical_id": opt_id,
			"channel": "steam_sight",
			"transmission": new_tr if rem_vapor > 0 else 1.0,
			"active": rem_vapor > 0,
			"position": lc,
			"radius_m": lr,
			"remaining_vapor_mg": rem_vapor,
		}
		if not phen_id.is_empty():
			pc_pkt.phenomenon_id = phen_id
			pc_pkt.phenomenon_generation = phen_gen
		bus.publish(&"perceptual_channel", pc_pkt)

	return {
		"crystallized_mg": cryst_mg,
		"snow_mg": deposited_snow,
		"rime_mg": rime_mg,
		"spent_uJ": cost_uJ,
		"remaining_vapor_mg": rem_vapor,
		"transmission": new_tr if rem_vapor > 0 else 1.0,
	}


func condense_steam_layer(opt_id: String) -> int:
	if not optical.has(opt_id):
		return 0
	var layer: Dictionary = optical[opt_id]
	var center: Vector3 = layer.get("center", Vector3.ZERO)
	var radius := float(layer.get("radius", 1.8))
	var last_dest: Ledger.WorldRecord = null
	var vapor_ids: Variant = layer.get("vapor_world_ids", [])
	var condensed_mg := 0
	if vapor_ids is Array:
		for raw_id in (vapor_ids as Array):
			var vapor_id := String(raw_id)
			var vapor_rec := ledger.world(vapor_id)
			if not vapor_rec or vapor_rec.content.lot.is_empty():
				continue
			var dest_id := String(vapor_rec.components.get("condense_target", ""))
			var dest_rec := ledger.world(dest_id)
			if not dest_rec:
				dest_rec = ledger.world("pool")
			if not dest_rec or dest_rec == vapor_rec:
				continue
			var moved := {}
			var moved_total := 0
			for lot_id: String in vapor_rec.content.lot.keys():
				var mg := int(vapor_rec.content.lot[lot_id])
				if mg > 0 and ledger.split_lot(vapor_id, dest_rec.world_id, lot_id, mg):
					moved[lot_id] = mg
					moved_total += mg
			if moved_total > 0:
				condensed_mg += moved_total
				if is_instance_valid(dest_rec.engine_binding) and dest_rec.engine_binding.has_method("on_advected_water_deducted"):
					var cell_dict: Dictionary = dest_rec.components.get("water_cell", {})
					if cell_dict.has("capacity_mg"):
						var cur_sum := 0
						for v_mg in dest_rec.content.lot.values():
							cur_sum += int(v_mg)
						cell_dict.capacity_mg = maxi(int(cell_dict.capacity_mg), cur_sum)
					dest_rec.engine_binding.on_advected_water_deducted(-moved_total)
				else:
					var flow_helper := preload("res://world_law/capabilities/material_flow.gd")
					var cur_cap := int(dest_rec.components.get("surface", {}).get("film_capacity_mg", 0))
					var cur_wet := flow_helper.wet_mass_mg(dest_rec)
					flow_helper.set_film_capacity(dest_rec, maxi(cur_cap, cur_wet + moved_total))
					flow_helper.adjust_film(dest_rec, moved, 1, ledger, center, radius)
				last_dest = dest_rec
	optical.erase(opt_id)
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		if condensed_mg > 0:
			var dep_pos := center
			if last_dest != null and is_instance_valid(last_dest.engine_binding):
				dep_pos = Vector3(center.x, last_dest.engine_binding.global_position.y, center.z)
			var area_c := maxf(1.0, float(last_dest.components.get("surface", {}).get("area_m2", PI * radius * radius)) if last_dest else PI * radius * radius)
			readout_bus.publish(&"surface_deposit", {
				"world_id": last_dest.world_id if last_dest else opt_id,
				"medium": "water",
				"mode": "condensation",
				"mass_mg": condensed_mg,
				"delta_wet_mg": condensed_mg,
				"thickness_m": float(condensed_mg) / (998_000_000.0 * area_c),
				"area_m2": area_c,
				"position": dep_pos,
				"radius_m": radius,
			})
		readout_bus.publish(&"perceptual_channel", {
			"world_id": opt_id,
			"optical_id": opt_id,
			"channel": "steam_sight",
			"transmission": 1.0,
			"active": false,
			"position": center,
			"radius_m": radius,
			"remaining_vapor_mg": 0,
		})
	return condensed_mg


func register_aero_field(id: String, center: Vector3, radius: float, wind_vec: Vector3,
		swirl_mps: float = 0.0, spray_dispersion: float = 0.0, ttl_s: float = 0.5) -> void:
	if id.is_empty() or not center.is_finite():
		return
	aero_fields[id] = {
		"center": center,
		"radius": maxf(0.4, radius),
		"wind_vec": wind_vec if wind_vec.is_finite() else Vector3.ZERO,
		"swirl_mps": maxf(0.0, swirl_mps),
		"spray_dispersion": clampf(spray_dispersion, 0.0, 1.0),
		"ttl_s": maxf(0.05, ttl_s),
	}


func sample_aerodynamic_context(center: Vector3, radius: float) -> Dictionary:
	var best_wind := 0.0
	var best_swirl := 0.0
	var best_spray := 0.0
	var wind_dir := Vector3.RIGHT
	for entry: Dictionary in aero_fields.values():
		var ec: Vector3 = entry.get("center", Vector3.ZERO)
		var er := float(entry.get("radius", 1.0))
		if center.is_finite() and is_finite(radius):
			if Vector2(ec.x - center.x, ec.z - center.z).length() > er + radius:
				continue
		var wv: Vector3 = entry.get("wind_vec", Vector3.ZERO)
		var spd := wv.length()
		if spd > best_wind:
			best_wind = spd
			if spd > 1e-4:
				wind_dir = wv / spd
		best_swirl = maxf(best_swirl, float(entry.get("swirl_mps", 0.0)))
		best_spray = maxf(best_spray, float(entry.get("spray_dispersion", 0.0)))
	# Check agitated airborne spray / gather streams inside cooling locus
	var Gather := preload("res://world_law/capabilities/advected_gather_stream.gd")
	var streams := Gather.find_freezable_streams(ledger, center, radius)
	if not streams.is_empty() and (best_swirl > 1.0 or best_wind > 2.5):
		best_spray = maxf(best_spray, 0.72)
	return {
		"wind_speed_mps": best_wind,
		"swirl_mps": best_swirl,
		"vortex_intensity": clampf(best_swirl / 6.5, 0.0, 1.0),
		"spray_dispersion": best_spray,
		"wind_dir": wind_dir,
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
	ledger.advance_handoff_leases(dt)
	for aero_id: String in aero_fields.keys():
		var af: Dictionary = aero_fields[aero_id]
		var rem_a := float(af.get("ttl_s", 0.0)) - dt
		if rem_a <= 0.0:
			aero_fields.erase(aero_id)
		else:
			af.ttl_s = rem_a
	for opt_id: String in optical.keys():
		var layer: Dictionary = optical[opt_id]
		if layer.has("ttl_s"):
			var rem: float = float(layer.ttl_s) - dt
			if rem <= 0.0:
				condense_steam_layer(opt_id)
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
