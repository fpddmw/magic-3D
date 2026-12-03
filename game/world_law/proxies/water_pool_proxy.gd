extends RigidBody3D
## One finite pool, channel section or hanging sheet. Outlets are authored
## downhill paths. A collider stops only the path on which it is observed.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Brittle = preload("res://world_law/capabilities/brittle_response.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const ICE_DENSITY_MG_M3 := 917_000_000.
const BEARING_CONTACTS := 32

var flow: Flow
var record: Ledger.WorldRecord
var _ice_shape: CollisionShape3D
var _footprint: Vector2
var _cut: Dictionary
var _skin: MeshInstance3D
var _ice_material: Material
var _residual: Array[Dictionary]
var _residual_nodes: Array[Node]
var _residual_mg := 0
var _bearing := {}
var _character_loads := {}
var _pierced := {}
var _fracture_pending := false
var _fracture_serial := 0


func configure(provider: Flow, id: String, capacity_mg: int, footprint_m: Vector2,
		origin := "world") -> bool:
	if not provider or record or capacity_mg <= 0 or not footprint_m.is_finite() or footprint_m.x <= 0 or footprint_m.y <= 0:
		return false
	var holder := provider.ledger.world(id)
	if holder:
		if holder.components.has("water_cell") or holder.components.has("structure") or holder.components.get("medium_profile", "water") != "water":
			return false
		if holder.engine_binding != null and holder.engine_binding != self:
			return false
		if Flow.total_mg(holder.content.lot) > capacity_mg:
			return false
		holder.engine_binding = self
	else:
		holder = provider.ledger.create_world(id, origin, self)
		if not holder:
			return false
	record = holder
	flow = provider
	_footprint = footprint_m
	record.geometry.merge({"carrier": "Region", "footprint_m": footprint_m}, true)
	record.components.water_cell = {"capacity_mg": capacity_mg, "ice_lots": {}, "outlets": []}
	record.components.medium_profile = "water"
	record.natural_capabilities.append("material_flow")
	set_meta("world_id", id)
	freeze = true
	_ice_shape = CollisionShape3D.new()
	add_child(_ice_shape)
	return true


## The caller can attach an existing mechanical support relation. Its supplier
## can suppress or sever it without a special callback into the water law.
func hold_by(link: Ledger.RelationRecord) -> bool:
	if not record or not link or flow.ledger.relation(link.relation_id) != link:
		return false
	if link.channel == "arcane":
		if "mechanical_support" not in link.conditions or link.endpoints.get("holder") != record.world_id or link.endpoints.has("subject"):
			return false
	elif link.channel != "mechanical":
		return false
	if link.capacity_unit != "support_capacity" or record.world_id not in link.endpoints.values() or record.world_id in link.controllers:
		return false
	record.components.water_cell.support = link
	return true


## Conductance between opposing X faces of the finite liquid section.
## The caller supplies the medium's measured conductivity in siemens/metre.
func liquid_conductance_S(conductivity_S_m: float) -> float:
	if not record or not is_finite(conductivity_S_m) or conductivity_S_m <= 0.:
		return 0.
	var mg := 0
	for lot in record.content.lot:
		mg += flow.liquid_mg(record, lot)
	var volume := mg / (998. * Flow.MG_PER_KG)
	return conductivity_S_m * volume / (_footprint.x * _footprint.x)


func add_outlet(destination_id: String, mg_per_tick: int, from_local := Vector3.ZERO,
		to_local := Vector3.ZERO, bed_id := "") -> bool:
	if not record:
		return false
	var dest := flow.ledger.world(destination_id)
	if not dest or dest == record or not dest.components.has("water_cell") or mg_per_tick <= 0:
		return false
	if not from_local.is_finite() or not to_local.is_finite():
		return false
	record.components.water_cell.outlets.append({"to": destination_id, "rate": mg_per_tick, "start": from_local,
		"end": to_local, "bed": bed_id})
	return true


func _physics_process(_delta: float) -> void:
	if record:
		flow.advance(record)
		if freeze and not _fracture_pending and "brittle_response" in record.natural_capabilities:
			_measure_bearing()


## One finite convex ice section. Partial freezes shrink all dimensions, so a
## milligram cannot make a full-span bridge. The cell origin is its bed.
func refresh_ice() -> void:
	var cell: Dictionary = record.components.water_cell
	var ice_mg := Flow.total_mg(cell.ice_lots)
	flow.refresh_profile(record)
	if ice_mg == 0:
		_clear_residual_nodes()
		_residual.clear()
		_bearing.clear()
		_pierced.clear()
		_ice_shape.shape = null
		max_contacts_reported = 0
		if _skin:
			_skin.hide()
		freeze = true
		for ability in ["rigid_structure", "rigid_contact", "brittle_response"]:
			record.natural_capabilities.erase(ability)
		record.components.erase("structure")
		return
	var fraction := pow(float(ice_mg) / cell.capacity_mg, 1. / 3.)
	var depth := float(cell.capacity_mg) / (ICE_DENSITY_MG_M3 * _footprint.x * _footprint.y)
	var box := BoxShape3D.new()
	box.size = Vector3(_footprint.x, depth, _footprint.y) * fraction
	_ice_shape.disabled = not _residual.is_empty()
	if not _residual.is_empty():
		_mount_residual(pow(float(ice_mg) / _residual_mg, 1.0 / 3.0))
	else:
		_ice_shape.shape = box
		_ice_shape.position.y = box.size.y * .5
	if not _cut.is_empty() and _residual.is_empty():
		var hull: ConvexPolygonShape3D = _cut.shape.duplicate()
		var points := hull.points
		for i in points.size():
			points[i] *= fraction
		hull.points = points
		_ice_shape.shape = hull
		_ice_shape.position = Vector3.ZERO
		_skin.basis = _cut.mesh_basis.scaled(Vector3.ONE * fraction)
		_skin.show()
	elif _ice_material and _residual.is_empty():
		if not _skin:
			_skin = MeshInstance3D.new()
			add_child(_skin)
		var mesh := BoxMesh.new()
		mesh.size = box.size
		_skin.mesh = mesh
		_skin.position = _ice_shape.position
		_skin.material_override = _ice_material
		_skin.show()
	mass = float(ice_mg) / Flow.MG_PER_KG
	if "rigid_structure" not in record.natural_capabilities:
		record.natural_capabilities.append_array(["rigid_structure", "rigid_contact"])
		if not cell.get("partitioned_section", false):
			record.natural_capabilities.append("brittle_response")
	if "brittle_response" in record.natural_capabilities:
		max_contacts_reported = BEARING_CONTACTS
	# Capacity scales with the surviving cross section as ice is lost.
	record.components.structure = {"medium_profile": "ice", "failure_load_N": 20000. * box.size.y * box.size.z}


func set_ice_material(material: Material) -> void:
	_ice_material = material
	if _skin:
		_skin.material_override = material
	for node in _residual_nodes:
		if node is MeshInstance3D:
			node.material_override = material
	if record and not _skin and not record.components.water_cell.ice_lots.is_empty():
		refresh_ice()


## A real character floor contact can be supplied by an existing motion adapter.
func character_contact(body: CharacterBody3D, mass_kg: float, point: Vector3, normal: Vector3) -> void:
	if not freeze or not record or not is_finite(mass_kg) or mass_kg <= 0.0:
		return
	if normal.dot(global_basis.y.normalized()) > 0.5:
		_character_loads[body.get_instance_id()] = {"collider_id": ChannelReceipt.body_id(body), "position": point,
			"normal": normal, "stress_axis": -normal, "load_N": maxf(0.0, -body.get_gravity().dot(normal)) * mass_kg}


func _measure_bearing() -> void:
	var sites := Brittle.bearing_contacts(self, flow.ledger, _bearing, BEARING_CONTACTS)
	_bearing = sites
	for id: int in _pierced.keys():
		if not sites.has(id):
			_pierced.erase(id)
	var capacity: float = record.components.structure.failure_load_N
	var pressure_limit := Brittle.puncture_limit("ice")
	var total := 0.0
	var moment := Vector3.ZERO
	var peak := {}
	var puncture := {}
	for id: int in sites:
		var site: Dictionary = sites[id]
		if _pierced.has(id):
			continue
		if site.contact_radius_m > 0.0 and site.pressure_Pa > pressure_limit:
			if puncture.is_empty() or site.pressure_Pa > puncture.pressure_Pa:
				puncture = site
				puncture.body_instance = id
			continue
		total += site.load_N
		moment += (site.position - global_position).cross(site.stress_axis * site.load_N)
		if peak.is_empty() or site.load_N > peak.load_N:
			peak = site
	for site: Dictionary in _character_loads.values():
		total += site.load_N
		moment += (site.position - global_position).cross(site.stress_axis * site.load_N)
		if peak.is_empty() or site.load_N > peak.load_N:
			peak = site
	_character_loads.clear()
	var moment_limit := capacity * maxf(_footprint.x, _footprint.y) * 0.5
	if not peak.is_empty() and (total > capacity or moment.length() > moment_limit):
		var load := peak.duplicate()
		load.merge({"fracture_mode": "collapse", "combined_load_N": total, "combined_moment_Nm": moment.length(),
			"puncture_limit_Pa": pressure_limit})
		_fracture_pending = true
		_settle_ice.call_deferred(load, {})
	elif not puncture.is_empty():
		var load := puncture.duplicate()
		load.merge({"fracture_mode": "puncture", "combined_load_N": total, "combined_moment_Nm": moment.length(),
			"puncture_limit_Pa": pressure_limit})
		_fracture_pending = true
		_settle_ice.call_deferred(load, {})


## Direct callers keep the same total-load gate and may supply an authored
## material. Impact settlement instead enters through the contact manifold.
func fracture_ice(load_N: float, template: Dictionary = {}) -> bool:
	if not record or not is_inside_tree() or not is_finite(load_N) or not "brittle_response" in record.natural_capabilities or _fracture_pending:
		return false
	if load_N <= float(record.components.structure.failure_load_N):
		return false
	return _settle_ice({"fracture_mode": "collapse", "position": global_position, "normal": global_basis.y.normalized(),
		"stress_axis": -global_basis.y.normalized(), "combined_load_N": load_N, "combined_moment_Nm": 0.0,
		"puncture_limit_Pa": Brittle.puncture_limit("ice")}, template)


func _settle_ice(site: Dictionary, template: Dictionary) -> bool:
	_fracture_pending = false
	if not is_inside_tree() or is_queued_for_deletion() or not "brittle_response" in record.natural_capabilities:
		return false
	var frozen: Dictionary = record.components.water_cell.ice_lots
	var total := Flow.total_mg(frozen)
	if total < 2:
		return false
	for lot: String in frozen:
		if int(record.content.lot.get(lot, 0)) < int(frozen[lot]):
			return false
	var partial: bool = site.fracture_mode == "puncture"
	var seed := hash([record.world_id, _fracture_serial, site.position])
	var shards: Array[Dictionary] = []
	var residual: Array[Dictionary] = []
	var domains := _domains(total)
	var point := to_local(site.position)
	var stress: Vector3 = (global_basis.inverse() * site.stress_axis).normalized()
	var struck := _domain_at(domains, point) if partial else -1
	if partial and struck < 0:
		return false
	for i in domains.size():
		var domain := domains[i]
		if partial and i != struck:
			residual.append(domain)
			continue
		var local_point: Vector3 = point - domain.offset_local
		var added: Array[Dictionary]
		if partial:
			var opening := Partitioner.puncture_shape(domain.shape, domain.mass_mg, local_point, stress,
				site.contact_radius_m, seed, "ice", domain.get("clip_planes", []))
			if opening.is_empty():
				return false
			for rim: Dictionary in opening.retained:
				rim.offset_local += domain.offset_local
				residual.append(rim)
			added = opening.shards
		else:
			var count := clampi(template.get("cuts", []).size(), 2, 5)
			added = Partitioner.partition_shape(domain.shape, domain.mass_mg, local_point, stress,
				mini(count, domain.mass_mg), seed + i, "ice", domain.get("clip_planes", []))
			if added.is_empty():
				return false
		for shard in added:
			shard.offset_local += domain.offset_local
			shards.append(shard)
	var capacity: float = record.components.structure.failure_load_N
	var material := _ice_material
	var cuts: Array = template.get("cuts", [])
	if not material and _skin and _skin.mesh and _skin.mesh.get_surface_count() > 0:
		material = _skin.get_active_material(0)
	if not material and not cuts.is_empty() and cuts[0].get("mesh") is Mesh and cuts[0].mesh.get_surface_count() > 0:
		material = cuts[0].mesh.surface_get_material(0)
	var ids: Array[String] = []
	var masses: Array[int] = []
	var released := 0
	for shard in shards:
		masses.append(shard.mass_mg)
		released += shard.mass_mg
	var remaining := total - released
	if remaining > 0:
		masses.append(remaining)
	var transfers := Partitioner.apportion_lots(frozen, masses, total)
	for i in shards.size():
		var shard := shards[i]
		var piece = get_script().new()
		var id := "%s/ice/%d" % [record.world_id, i]
		while flow.ledger.world(id) or flow.ledger.effect(id):
			id += "/part"
		piece.configure(flow, id, masses[i], Vector2(shard.size_m.x, shard.size_m.z), "partition:" + record.world_id)
		piece._cut = {"shape": shard.shape, "mesh_basis": Basis.IDENTITY}
		piece._ice_material = material
		piece._skin = MeshInstance3D.new()
		piece._skin.mesh = shard.mesh
		piece._skin.material_override = material
		piece.add_child(piece._skin)
		piece.transform = transform.translated_local(shard.offset_local)
		piece.collision_layer = collision_layer
		piece.collision_mask = collision_mask
		get_parent().add_child(piece)
		preload("res://world_law/capabilities/shard_surface.gd").apply(piece)
		for lot: String in transfers[i]:
			var share: int = transfers[i][lot]
			flow.ledger.split_lot(record.world_id, id, lot, share)
			piece.record.components.water_cell.ice_lots[lot] = share
			frozen[lot] -= share
			if frozen[lot] == 0:
				frozen.erase(lot)
		piece.record.geometry.clip_planes = shard.clip_planes
		piece.record.components.water_cell.partitioned_section = true
		piece.record.components.water_cell.outlets = record.components.water_cell.outlets.duplicate(true)
		piece.refresh_ice()
		piece.freeze = false
		piece.linear_velocity = linear_velocity + angular_velocity.cross(piece.global_position - global_position)
		piece.angular_velocity = angular_velocity
		ids.append(id)
	_residual = residual
	_residual_mg = remaining
	_ice_material = material
	if partial:
		_pierced[site.body_instance] = true
	refresh_ice()
	_fracture_serial += 1
	flow.publish(record.world_id, record.world_id, "brittle_response", "structure",
		{"position": site.position, "normal": site.normal},
		{"load_N": site.combined_load_N, "moment_Nm": site.combined_moment_Nm, "capacity_N": capacity,
			"pressure_Pa": site.get("pressure_Pa", 0.0), "puncture_limit_Pa": site.puncture_limit_Pa,
			"collider_id": site.get("collider_id", record.world_id)},
		{"partitioned": ids, "shard_ids": ids, "seams": template.get("seams", []), "cavity_locus": site.position,
			"stress_axis": site.stress_axis, "irregular_seed": seed, "medium_profile": "ice",
			"fracture_mode": site.fracture_mode, "punctured": partial, "support_collapsed": not partial,
			"released_mass_mg": released, "retained_mass_mg": remaining})
	return true


func _domains(total: int) -> Array[Dictionary]:
	if _residual.is_empty():
		return [{"shape": _ice_shape.shape, "offset_local": _ice_shape.position, "mass_mg": total}]
	var domains: Array[Dictionary] = []
	var factor := pow(float(total) / _residual_mg, 1.0 / 3.0)
	var allocated := 0
	var cumulative := 0
	for i in _residual.size():
		var domain := _residual[i].duplicate()
		cumulative += domain.mass_mg
		var boundary := total if i == _residual.size() - 1 else roundi(float(total) * cumulative / _residual_mg)
		domain.mass_mg = boundary - allocated
		allocated = boundary
		if domain.mass_mg > 0:
			if factor != 1.0:
				domain.shape = _scale_hull(domain.shape, factor)
				domain.erase("clip_planes")
			domains.append(domain)
	return domains


func _domain_at(domains: Array[Dictionary], point: Vector3) -> int:
	if domains.size() == 1:
		return 0
	for i in domains.size():
		var domain := domains[i]
		var local: Vector3 = point - domain.offset_local
		var bounds: AABB = domain.shape.get_debug_mesh().get_aabb()
		if bounds.grow(0.015).has_point(local) and domain.get("clip_planes", []).all(
				func(plane: Plane): return plane.distance_to(local) <= 0.015):
			return i
	return -1


func _scale_hull(shape: ConvexPolygonShape3D, factor: float) -> ConvexPolygonShape3D:
	if factor == 1.0:
		return shape
	var hull := ConvexPolygonShape3D.new()
	var points := shape.points
	for i in points.size():
		points[i] *= factor
	hull.points = points
	return hull


func _clear_residual_nodes() -> void:
	for node in _residual_nodes:
		remove_child(node)
		node.queue_free()
	_residual_nodes.clear()


func _mount_residual(fraction: float) -> void:
	_clear_residual_nodes()
	if _skin:
		_skin.hide()
	for domain in _residual:
		var collision := CollisionShape3D.new()
		collision.shape = _scale_hull(domain.shape, fraction)
		collision.position = domain.offset_local
		add_child(collision)
		_residual_nodes.append(collision)
		var visual := MeshInstance3D.new()
		visual.mesh = domain.mesh
		visual.material_override = _ice_material
		visual.position = domain.offset_local
		visual.scale = Vector3.ONE * fraction
		add_child(visual)
		_residual_nodes.append(visual)
