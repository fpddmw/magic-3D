extends RigidBody3D
## One finite pool, channel section or hanging sheet. Outlets are authored
## downhill paths. A collider stops only the path on which it is observed.
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const ICE_DENSITY_MG_M3 := 917_000_000.

var flow: Flow
var record: Ledger.WorldRecord
var _ice_shape: CollisionShape3D
var _footprint: Vector2
var _cut: Dictionary
var _skin: MeshInstance3D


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


## One finite convex ice section. Partial freezes shrink all dimensions, so a
## milligram cannot make a full-span bridge. The cell origin is its bed.
func refresh_ice() -> void:
	var cell: Dictionary = record.components.water_cell
	var ice_mg := Flow.total_mg(cell.ice_lots)
	flow.refresh_profile(record)
	if ice_mg == 0:
		_ice_shape.shape = null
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
	_ice_shape.shape = box
	_ice_shape.position.y = box.size.y * .5
	if not _cut.is_empty():
		var hull: ConvexPolygonShape3D = _cut.shape.duplicate()
		var points := hull.points
		for i in points.size():
			points[i] *= fraction
		hull.points = points
		_ice_shape.shape = hull
		_ice_shape.position = Vector3.ZERO
		_skin.basis = _cut.mesh_basis.scaled(Vector3.ONE * fraction)
		_skin.show()
	mass = float(ice_mg) / Flow.MG_PER_KG
	if "rigid_structure" not in record.natural_capabilities:
		record.natural_capabilities.append_array(["rigid_structure", "rigid_contact"])
		if not cell.get("partitioned_section", false):
			record.natural_capabilities.append("brittle_response")
	# Finite seam load in gameplay newtons, proportional to its cross section.
	record.components.structure = {"medium_profile": "ice", "failure_load_N": 20000. * box.size.y * box.size.z}


## A resolved support load can split the section along one precut seam. Only
## frozen shares detach. Each fragment remains a ledger-bound body that can melt.
func fracture_ice(load_N: float, template: Dictionary = {}) -> bool:
	if not record or "brittle_response" not in record.natural_capabilities or not is_inside_tree() or not is_finite(load_N):
		return false
	var frozen: Dictionary = record.components.water_cell.ice_lots
	var total := Flow.total_mg(frozen)
	if total < 2 or load_N <= float(record.components.structure.failure_load_N):
		return false
	var held: Dictionary = record.content.lot
	for lot: String in frozen:
		if int(held.get(lot, 0)) < int(frozen[lot]):
			return false
	var box: BoxShape3D = _ice_shape.shape
	var cuts: Array = template.get("cuts", [])
	var total_weight := 0.
	for cut in cuts:
		if not cut is Dictionary or not cut.has_all(["shape", "frame", "weight", "mesh", "mesh_basis"]):
			return false
		if not cut.shape is ConvexPolygonShape3D or not cut.mesh is Mesh or not cut.frame is Transform3D or not cut.mesh_basis is Basis:
			return false
		if not is_finite(cut.weight) or cut.weight <= 0.:
			return false
		total_weight += float(cut.weight)
	var count := cuts.size() if not cuts.is_empty() else 2
	if total < count or (not cuts.is_empty() and total != record.components.water_cell.capacity_mg):
		return false
	var pieces: Array[String] = []
	var weight := 0.
	var allocated := 0
	for i in count:
		weight += float(cuts[i].weight) / total_weight if not cuts.is_empty() else .5
		var boundary := total if i == count - 1 else clampi(roundi(total * weight), allocated + 1, total - (count - 1 - i))
		if cuts.is_empty() and i == 0:
			boundary = total >> 1
		var mg := boundary - allocated
		allocated = boundary
		var width := box.size.x * (float(mg) / total)
		var piece = get_script().new()
		var id := "%s/ice/%d" % [record.world_id, i]
		while flow.ledger.world(id) or flow.ledger.effect(id):
			id += "/part"
		piece.configure(flow, id, mg, Vector2(width, box.size.z), "partition:" + record.world_id)
		if cuts.is_empty():
			var x := (width - box.size.x) * .5 if i == 0 else (box.size.x - width) * .5
			piece.transform = transform.translated_local(Vector3.RIGHT * x)
		else:
			piece._cut = cuts[i]
			piece._skin = MeshInstance3D.new()
			piece._skin.mesh = cuts[i].mesh
			piece.add_child(piece._skin)
			piece.transform = transform * cuts[i].frame
		get_parent().add_child(piece)
		var remaining := mg
		for lot: String in frozen.keys():
			var share := mini(remaining, frozen[lot])
			flow.ledger.split_lot(record.world_id, id, lot, share)
			piece.record.components.water_cell.ice_lots[lot] = share
			frozen[lot] -= share
			if frozen[lot] == 0:
				frozen.erase(lot)
			remaining -= share
			if remaining == 0:
				break
		piece.record.components.water_cell.partitioned_section = true
		piece.record.components.water_cell.outlets = record.components.water_cell.outlets.duplicate(true)
		piece.refresh_ice()
		piece.freeze = false
		piece.linear_velocity = linear_velocity + angular_velocity.cross(piece.global_position - global_position)
		piece.angular_velocity = angular_velocity
		pieces.append(id)
	refresh_ice()
	flow.publish(record.world_id, record.world_id, "brittle_response", "structure",
		{"position": global_position}, {"load_N": load_N}, {"partitioned": pieces, "seams": template.get("seams", [])})
	return true
