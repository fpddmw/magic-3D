extends RigidBody3D

const WorldLawDebug = preload("res://world_law/world_law_debug.gd")
## A material lot bound to Jolt. Authored sections locate contact on a compound;
## newly exposed surfaces are cut from the struck convex domain at settlement.
const Ledger = preload("res://world_law/world_ledger.gd")
const Brittle = preload("res://world_law/capabilities/brittle_response.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const Pressure = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Registry = preload("res://world_law/capabilities/medium_physics_registry.gd")
const Snow = preload("res://world_law/capabilities/snow_field.gd")

signal contact_committed(observation: Dictionary, partition: bool)
signal fragment_spawned(piece: RigidBody3D, section: int)
signal fracture_committed(observation: Dictionary)

var ledger: Ledger
var record: Ledger.WorldRecord
var receipts := ChannelReceipt.TickQueue.new()
var failure_threshold := 7.
var fracture_capacity_N := 0.0
var fracture_moment_Nm := 0.0
var puncture_limit_Pa := 0.0
var _parts: Array[Dictionary]
var _seams: Array[Vector2i]
var control_grant: Ledger.RelationRecord
var _partition_pending := false
var _touching := {}
var _can_fracture := true
var _preimpact_spin := Vector3.ZERO
var _fracture_serial := 0
var _bearing := {}
var _establishment := {}
var _establishment_bus: WeakRef
var _establishment_readout_meta: Dictionary
var _last_partition_pieces: Array[RigidBody3D] = []
var last_spawned_shard_ids: Array[String] = []
var reports_established_load := false
var _reported_load_contacts: Dictionary
var pre_cut_visibility_toggles := 0
var _snow_yielding: Dictionary = {}
var part_mass_mg: Array[int] = []
var part_initial_mass_mg: Array[int] = []
var part_neck_ratio: PackedFloat32Array = PackedFloat32Array()
var anchored_part_mask: PackedByteArray = PackedByteArray()


static func _static_init() -> void:
	Registry.warmup_materials()


static func default_density_mg_m3(medium: String) -> float:
	return Registry.density_mg_m3(medium)


static func _axis_basis(axis: Vector3) -> Basis:
	var up := axis.normalized()
	if up.is_zero_approx():
		up = Vector3.UP
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := up.cross(ref).normalized()
	var z_axis := x_axis.cross(up).normalized()
	return Basis(x_axis, up, z_axis)


static func _compute_box_inertia(mass_kg: float, size_m: Vector3, part_basis: Basis) -> Vector3:
	if mass_kg <= 0.0:
		return Vector3(1.0e-6, 1.0e-6, 1.0e-6)
	var ix := (1.0 / 12.0) * mass_kg * (size_m.y * size_m.y + size_m.z * size_m.z)
	var iy := (1.0 / 12.0) * mass_kg * (size_m.x * size_m.x + size_m.z * size_m.z)
	var iz := (1.0 / 12.0) * mass_kg * (size_m.x * size_m.x + size_m.y * size_m.y)
	var diag := Vector3(maxf(1.0e-6, ix), maxf(1.0e-6, iy), maxf(1.0e-6, iz))
	var bx := part_basis.x.abs()
	var by := part_basis.y.abs()
	var bz := part_basis.z.abs()
	return Vector3(
		bx.x * bx.x * diag.x + by.x * by.x * diag.y + bz.x * bz.x * diag.z,
		bx.y * bx.y * diag.x + by.y * by.y * diag.y + bz.y * bz.y * diag.z,
		bx.z * bx.z * diag.x + by.z * by.z * diag.y + bz.z * bz.z * diag.z
	)


static func box_part(size: Vector3, frame: Transform3D) -> Dictionary:
	var shape := BoxShape3D.new()
	shape.size = size
	var mesh := BoxMesh.new()
	mesh.size = size
	return {"shape": shape, "mesh": mesh, "frame": frame, "weight": size.x * size.y * size.z}


## For a found or manifested solid, issue its unique original lot once.
## Cut frames are local mass centers. An ordered strip defaults to i/i+1 seams.
## Panels and blocks can supply their baked adjacency as pairs of cut indices.
func register_solid(book: Ledger, id: String, origin: String, medium: String, mass_mg: int,
		cuts: Array[Dictionary], grade := 1, seams: Array[Vector2i] = []) -> bool:
	if record or cuts.is_empty() or cuts.size() > 16 or mass_mg < cuts.size() or medium.is_empty():
		return false
	for part in cuts:
		if not part.has_all(["shape", "frame", "weight"]) or not (part.shape is BoxShape3D
				or part.shape is CapsuleShape3D or part.shape is CylinderShape3D or part.shape is SphereShape3D
				or part.shape is ConvexPolygonShape3D):
			return false
		if not part.frame is Transform3D or not is_finite(part.weight) or part.weight <= 0.:
			return false
	for seam in seams:
		if seam.x == seam.y or mini(seam.x, seam.y) < 0 or maxi(seam.x, seam.y) >= cuts.size():
			return false
	var lot_id := id + "/lot"
	if not book.lot_origin(lot_id).is_empty():
		return false
	var holder := book.create_world(id, origin, self)
	if not holder:
		return false
	book.issue_lot(id, lot_id, medium, mass_mg)
	_seams = seams.duplicate()
	if _seams.is_empty():
		for i in cuts.size() - 1:
			_seams.append(Vector2i(i, i + 1))
	_bind(book, holder, cuts, mass_mg, grade, medium)
	return true


func _bind(book: Ledger, holder: Ledger.WorldRecord, cuts: Array[Dictionary], mass_mg: int, grade: int, medium: String) -> void:
	ledger = book
	record = holder
	_parts = cuts.duplicate(true)
	set_meta("world_id", record.world_id)
	set_meta("stiffness_grade", clampi(grade, 0, 2))
	record.geometry = {"carrier": "Body", "sections": cuts.size(), "seams": _seams.duplicate()}
	record.components = {"motion": "jolt", "medium_profile": medium, "structure": {"broken_edges": []}}
	record.natural_capabilities = ["rigid_contact", "brittle_response"]
	mass = mass_mg / 1000000.
	contact_monitor = true
	max_contacts_reported = 16
	continuous_cd = true
	var profile := Registry.profile(medium)
	physics_material_override = Registry.physics_material(medium)
	linear_damp = profile.linear_damp
	angular_damp = profile.angular_damp
	for i in _parts.size():
		_parts[i].section = _parts[i].get("section", i)
		if _parts[i].shape is BoxShape3D and not _parts[i].has("initial_size"):
			_parts[i].initial_size = (_parts[i].shape as BoxShape3D).size
		_mount_part(_parts[i])
	_init_section_neck_arrays(mass_mg)
	_update_center()
	add_to_group("world_body")


func _mount_part(part: Dictionary) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = part.shape
	collision.transform = part.frame
	add_child(collision)
	part.collider = collision
	if part.get("mesh") is Mesh:
		var visual := MeshInstance3D.new()
		visual.mesh = part.mesh
		visual.transform = part.frame * Transform3D(part.get("mesh_basis", Basis.IDENTITY.scaled(Vector3.ONE * part.get("mesh_scale", 1.))), Vector3.ZERO)
		visual.material_override = part.get("material_override")
		visual.visible = not part.get("debug_visual", false) or WorldLawDebug.show_raw_bodies
		add_child(visual)
		part.visual = visual
	part.radius_m = _extent(part.shape).size.length() * 0.5


func _update_center() -> void:
	var weight := 0.0
	var centroid := Vector3.ZERO
	for part in _parts:
		weight += part.weight
		centroid += part.frame.origin * part.weight
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = centroid / weight


func take_control(controller_id: String) -> bool:
	if _retired(): return false
	if not record or (control_grant and ledger.relation(control_grant.relation_id) == control_grant):
		return false
	var id := "%s/guides/%s" % [controller_id, record.world_id]
	var endpoints: Dictionary[String, String] = {"controller": controller_id, "body": record.world_id}
	var link := ledger.create_relation(id, endpoints, "mechanical", "kinetic", 0, [], [controller_id])
	if not link:
		return false
	control_grant = link
	record.grants.append(id)
	return true


func release_control(expected: Ledger.RelationRecord = null) -> void:
	if not control_grant or (expected and expected != control_grant):
		return
	if ledger.relation(control_grant.relation_id) == control_grant:
		ledger.remove_relation(control_grant.relation_id)
	control_grant = null


## A generation handed to material sections has exactly one destruction
## path. This guard covers deferred collision and explicit legacy calls.
func _retired() -> bool:
	return record!=null and (record.components.has("solid_motion") or record.components.has("material_owner"))


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _retired(): return
	if not record or _partition_pending or freeze:
		return
	if _snow_porosity() >= Snow.YIELD_POROSITY:
		if _snow_yielding.get("active", false):
			state.linear_velocity = Vector3.ZERO
			state.angular_velocity = Vector3.ZERO
			return
		if state.get_contact_count() > 0 and not _establishment.get("active", false):
			var count := state.get_contact_count()
			var strongest := 0.0
			var strongest_point := state.get_contact_local_position(0)
			var centroid := Vector3.ZERO
			for i in count:
				var pt := state.get_contact_local_position(i)
				centroid += pt
				var impulse := state.get_contact_impulse(i).length()
				if impulse > strongest:
					strongest = impulse
					strongest_point = pt
			var centroid_point := centroid / float(count)
			var v_n := maxf(0.8, state.linear_velocity.length())
			var eff_impulse := maxf(strongest, mass * v_n)
			var base_aabb := collider_local_aabb()
			var base_size := base_aabb.size if base_aabb.size.length_squared() > 1.0e-5 else Vector3(0.5, 0.5, 0.5)
			var h0 := maxf(0.25, base_size.y)
			var total_steps := clampi(roundi(clampf(1.65 * h0 / maxf(v_n, 1.2), 0.09, 0.16) * 60.0), 5, 8)
			_snow_yielding = {
				"active": true,
				"step": 0,
				"total_steps": total_steps,
				"initial_mg": Flow.total_mg(record.content.lot),
				"transferred_mg": 0,
				"point_world": centroid_point,
				"fallback_world": strongest_point,
				"impulse_Ns": eff_impulse,
				"phi": _snow_porosity(),
				"base_size": base_size,
				"impact_emitted": false,
				"support_locked": false,
			}
			state.linear_velocity = Vector3.ZERO
			state.angular_velocity = Vector3.ZERO
			gravity_scale = 0.0
			lock_rotation = true
		return
	if state.get_contact_count() == 0:
		_preimpact_spin = state.angular_velocity
		_touching.clear()
		return
	var contacts := {}
	var peak := {}
	var local := {}
	var limits := _load_limits(state.step)
	for i in state.get_contact_count():
		var body := state.get_contact_collider_object(i) as PhysicsBody3D
		if not body or not is_instance_valid(body):
			continue
		var receiver := ChannelReceipt.body_id(body)
		var hit := Brittle.observe(state, i, get_meta("stiffness_grade"),
			clampi(body.get_meta("stiffness_grade", 1), 0, 2), failure_threshold)
		hit.collider_id = receiver
		hit.collider_instance = body.get_instance_id()
		var other_mass := mass
		if body is RigidBody3D and not body.freeze:
			other_mass = 1.0 / (state.inverse_mass + 1.0 / body.mass)
		hit.load_N = other_mass * hit.v_n / state.step
		hit.moment = (hit.position - state.transform.origin - state.center_of_mass).cross(hit.stress_axis * hit.load_N)
		hit.section_index = _section_for_shape(hit.shape_index)
		var target_radius := Pressure.contact_radius(ledger, body, hit.other_shape_index, hit.normal)
		var own_radius := Pressure.contact_radius(ledger, self, hit.shape_index, hit.normal)
		if hit.section_index >= 0 and hit.tangent_m_s > hit.v_n and not record.components.has("contact_radius_m"):
			# A graze on the thin edge of a convex part settles on that edge,
			# not the full projected area of its broad face.
			var part := _parts[hit.section_index]
			if part.shape is ConvexPolygonShape3D:
				var frame: Transform3D = state.transform * part.frame
				var bounds := _extent(part.shape)
				var thin := bounds.size.min_axis_index()
				var at: Vector3 = frame.affine_inverse() * hit.position - bounds.get_center()
				if absf(at[thin]) >= bounds.size[thin] * 0.4 and absf(frame.basis[thin].dot(hit.normal)) < 0.35:
					own_radius = minf(own_radius, bounds.size[thin] * 0.5)
		hit.contact_radius_m = minf(target_radius, own_radius)
		var pressure_force := maxf(hit.load_N, hit.estimated_normal_impulse_Ns / state.step)
		hit.pressure_Pa = PhysicsScalesV04.contact_pressure_Pa(pressure_force, hit.contact_radius_m)
		hit.incident_linear_velocity = hit.incident_velocity - _preimpact_spin.cross(
			hit.position - state.transform.origin - state.center_of_mass)
		if not contacts.has(receiver) or hit.load_score > contacts[receiver].load_score:
			contacts[receiver] = hit
		if hit.failed and (peak.is_empty() or hit.load_N > peak.load_N):
			peak = hit
		if hit.v_n > 0.25 and hit.contact_radius_m > 0.0 and hit.section_index >= 0 and hit.pressure_Pa > limits.pressure:
			if local.is_empty() or hit.pressure_Pa > local.pressure_Pa:
				local = hit
	var combined_load := 0.0
	var combined_moment := Vector3.ZERO
	for hit: Dictionary in contacts.values():
		combined_load += hit.load_N
		combined_moment += hit.moment
	var failure := {}
	if _can_fracture and not peak.is_empty() and (combined_load > limits.load or combined_moment.length() > limits.moment):
		failure = peak.duplicate()
		failure.fracture_mode = "collapse"
	elif _can_fracture and not local.is_empty():
		failure = local.duplicate()
		failure.fracture_mode = "puncture"
	for receiver: String in contacts:
		var hit: Dictionary = contacts[receiver]
		hit.make_read_only()
		if not _touching.has(receiver) and hit.velocity_changed:
			var changes := {"velocity_changed": true}
			if hit.deflected:
				changes.deflected = true
			_contact_receipt(receiver, hit, "mechanical", changes)
			if failure.is_empty() or failure.collider_id != receiver:
				contact_committed.emit.call_deferred(hit, false)
	if not failure.is_empty():
		failure.capacity_N = limits.load
		failure.puncture_limit_Pa = limits.pressure
		failure.combined_load_N = combined_load
		failure.combined_moment_Nm = combined_moment.length()
		_partition_pending = true
		_partition.call_deferred(failure, state.transform, state.transform.origin + state.center_of_mass,
			state.linear_velocity, state.angular_velocity)
	_preimpact_spin = state.angular_velocity
	_touching = contacts


func _snow_porosity() -> float:
	return float(record.components.get("porosity_air", 0.0)) if record and record.components.get("medium_profile") == "ice" else 0.0


func _settle_snow(point: Vector3, impulse_Ns: float, fallback_point: Vector3 = Vector3.INF) -> bool:
	_partition_pending = false
	if not record or is_queued_for_deletion() or not is_inside_tree():
		return false
	var hall := get_parent()
	while hall and not hall.has_method("deposit_snow"):
		hall = hall.get_parent()
	if not hall or hall.ledger != ledger:
		return false
	var extent := collider_local_aabb().size
	var sample: Dictionary = hall.deposit_snow(self, record, point, maxf(extent.x, extent.z) * 0.5, _snow_porosity())
	if sample.is_empty() and fallback_point.is_finite():
		sample = hall.deposit_snow(self, record, fallback_point, maxf(extent.x, extent.z) * 0.5, _snow_porosity())
	if sample.is_empty():
		return false
	_partition_pending = true
	release_control()
	record.engine_binding = null
	collision_layer = 0
	collision_mask = 0
	remove_from_group("world_body")
	var source := record.world_id
	sample.impulse_Ns = impulse_Ns
	sample.source_world_id = source
	sample.event_id = source + "/snow/yield"
	sample.response = "yield"
	receipts.enqueue(ChannelReceipt.committed(sample.event_id, source, sample.world_id, "surface_deposit", "mechanical",
		{"position": sample.position, "normal": Vector3.UP}, {"medium_profile": "snow", "response": "yield"}, sample))
	var bus: Object = _establishment_bus.get_ref() if _establishment_bus else null
	if is_instance_valid(bus):
		sample.merge(_establishment_readout_meta)
		bus.publish(&"surface_deposit", sample)
	hide()
	queue_free()
	return true


func _yield_rooted_snow() -> void:
	if not _settle_snow(global_position, 0.0) and not is_queued_for_deletion():
		freeze = false


func _advance_snow_yield_step(_dt: float) -> void:
	if not record or is_queued_for_deletion() or not is_inside_tree():
		_snow_yielding.clear()
		return
	var hall := get_parent()
	while hall and not hall.has_method("deposit_snow_step"):
		hall = hall.get_parent()
	if not hall or hall.ledger != ledger:
		_snow_yielding.clear()
		return
	var step := int(_snow_yielding.step) + 1
	var total_steps := int(_snow_yielding.total_steps)
	_snow_yielding.step = step
	var p := clampf(float(step) / float(maxi(1, total_steps)), 0.0, 1.0)
	var initial_mg := int(_snow_yielding.initial_mg)
	var transferred := int(_snow_yielding.transferred_mg)
	var target_cum := initial_mg if step >= total_steps else mini(initial_mg, roundi(float(initial_mg) * (p * p * (3.0 - 2.0 * p))))
	var step_mg := maxi(0, target_cum - transferred)
	var base_size: Vector3 = _snow_yielding.base_size
	var phi := float(_snow_yielding.phi)
	var impulse_Ns := float(_snow_yielding.impulse_Ns)
	var is_final := (step >= total_steps) or (transferred + step_mg >= initial_mg)
	var sample: Dictionary = hall.deposit_snow_step(
		self, record, _snow_yielding.point_world, maxf(base_size.x, base_size.z) * 0.5,
		phi, step_mg, p, is_final, _snow_yielding.fallback_world
	)
	if sample.is_empty():
		if not bool(_snow_yielding.support_locked):
			_snow_yielding.clear()
			gravity_scale = 1.0
			lock_rotation = false
		return
	_snow_yielding.support_locked = true
	var actual_delta := int(sample.get("delta_snow_mg", step_mg))
	_snow_yielding.transferred_mg = transferred + actual_delta
	var rem_mg := Flow.total_mg(record.content.lot)
	if rem_mg == 0 and not is_final:
		is_final = true
	var bus: Object = _establishment_bus.get_ref() if _establishment_bus else null

	if not bool(_snow_yielding.impact_emitted):
		_snow_yielding.impact_emitted = true
		collision_layer = 0
		collision_mask = 0
		if is_instance_valid(bus):
			var impact_pkt := {
				"world_id": record.world_id,
				"medium": "snow",
				"event": "snow_impact",
				"response": "snow_impact",
				"position": sample.position,
				"normal": Vector3.UP,
				"actor_hit": false,
				"impulse_Ns": impulse_Ns,
				"mass_mg": initial_mg,
				"porosity_air": phi,
			}
			impact_pkt.merge(_establishment_readout_meta, false)
			bus.publish(&"contact_settlement", impact_pkt)

	var sy := lerpf(1.0, 0.14, p)
	var sxz := lerpf(1.0, 1.62, sqrt(p))
	var scale_def := Vector3(sxz, sy, sxz)
	var deformed_size := Vector3(base_size.x * sxz, maxf(0.02, base_size.y * sy), base_size.z * sxz)
	if not _parts.is_empty():
		var part := _parts[0]
		if part.get("shape") is BoxShape3D:
			(part.shape as BoxShape3D).size = deformed_size
	mass = maxf(0.01, float(maxi(1, rem_mg)) / 1_000_000.0)
	var support_y := float((sample.position as Vector3).y)
	global_position.y = support_y + 0.5 * deformed_size.y * (1.0 - 0.55 * p)

	var source := record.world_id
	sample.impulse_Ns = impulse_Ns
	sample.source_world_id = source
	sample.response = "yield" if is_final else "yield_slump"
	sample.slump_progress = p
	if is_final:
		sample.event_id = source + "/snow/yield"
		receipts.enqueue(ChannelReceipt.committed(sample.event_id, source, sample.world_id, "surface_deposit", "mechanical",
			{"position": sample.position, "normal": Vector3.UP}, {"medium_profile": "snow", "response": "yield"}, sample))
	if is_instance_valid(bus):
		var pf_pkt := {
			"world_id": source,
			"fraction": 1.0 - p,
			"slump_progress": p,
			"bed": sample.position,
			"footprint": deformed_size,
			"mode": "snow_slump",
			"initial_mass_mg": initial_mg,
			"remaining_mass_mg": rem_mg,
			"ice_mass_mg": rem_mg,
			"porosity_air": phi,
		}
		pf_pkt.merge(_establishment_readout_meta, false)
		bus.publish(&"phase_fraction", pf_pkt)
		sample.merge(_establishment_readout_meta, false)
		bus.publish(&"surface_deposit", sample)

	if is_final:
		_partition_pending = true
		_snow_yielding.active = false
		release_control()
		record.engine_binding = null
		remove_from_group("world_body")
		hide()
		queue_free()


func _physics_process(dt: float) -> void:
	if _retired(): return
	if _snow_yielding.get("active", false):
		_advance_snow_yield_step(dt)
		return
	if not record or not freeze or not _can_fracture or _partition_pending or _snow_porosity() >= Snow.YIELD_POROSITY:
		return
	_bearing = Brittle.bearing_contacts(self, ledger, _bearing, max_contacts_reported, false)
	if _bearing.is_empty():
		_reported_load_contacts.clear()
		return
	var limits := _load_limits(dt)
	var center := to_global(center_of_mass)
	var moment := Vector3.ZERO
	var total := 0.0
	var peak := {}
	var local := {}
	for hit: Dictionary in _bearing.values():
		total += hit.impact_force_N
		moment += (hit.position - center).cross(hit.stress_axis * hit.impact_force_N)
		if peak.is_empty() or hit.impact_force_N > peak.impact_force_N:
			peak = hit
		if hit.pressure_Pa > limits.pressure and hit.contact_radius_m > 0.0 and hit.get("section_shape", -1) >= 0:
			if local.is_empty() or hit.pressure_Pa > local.pressure_Pa:
				local = hit
	if reports_established_load:
		if total <= limits.load:
			if total > 0.0 and _reported_load_contacts.keys() != _bearing.keys():
				_publish_established_load(total, limits.load, peak.position, -Vector3(peak.stress_axis), peak.get("estimated_normal_impulse_Ns", 0.0))
			_reported_load_contacts = _bearing.duplicate()
			return
		var overload := _established_detach_hit(peak.position, peak.stress_axis, 3)
		overload.combined_load_N = total
		overload.combined_moment_Nm = moment.length()
		overload.estimated_normal_impulse_Ns = peak.get("estimated_normal_impulse_Ns", 0.0)
		_partition_pending = true
		_partition.call_deferred(overload, global_transform, center, Vector3.ZERO, Vector3.ZERO)
		return
	var collapse: bool = total > limits.load or moment.length() > limits.moment
	var selected := peak if collapse else local
	if selected.is_empty():
		return
	var hit := selected.duplicate()
	var shape_index: int = hit.get("section_shape", -1)
	hit.merge({"fracture_mode": "collapse" if collapse else "puncture", "threshold": failure_threshold,
		"load_score": hit.impact_force_N * dt / mass, "capacity_N": limits.load, "puncture_limit_Pa": limits.pressure,
		"combined_load_N": total, "combined_moment_Nm": moment.length(), "deflected": false,
		"section_index": _section_for_shape(shape_index) if shape_index >= 0 else -1,
		"v_n": 0.0, "tangent_m_s": 0.0, "estimated_normal_impulse_Ns": 0.0,
		"stiffness_grades": [get_meta("stiffness_grade"), 1]})
	if collapse or hit.section_index >= 0:
		_partition_pending = true
		_partition.call_deferred(hit, global_transform, center, Vector3.ZERO, Vector3.ZERO)


func _section_for_shape(index: int) -> int:
	var owner := shape_owner_get_owner(shape_find_owner(index))
	for i in _parts.size():
		if _parts[i].collider == owner:
			return i
	return -1


func _load_limits(step: float) -> Dictionary:
	var capacity := fracture_capacity_N if fracture_capacity_N > 0.0 else mass * failure_threshold / step
	var lever := 0.25
	for part in _parts:
		lever = maxf(lever, (part.frame.origin - center_of_mass).length() + part.radius_m)
	return {"load": capacity, "moment": fracture_moment_Nm if fracture_moment_Nm > 0.0 else capacity * lever,
		"pressure": puncture_limit_Pa if puncture_limit_Pa > 0.0 else Brittle.puncture_limit(record.components.medium_profile)}


func _bound_readout_bus() -> Object:
	var bus: Object = _establishment_bus.get_ref() if _establishment_bus else null
	if not is_instance_valid(bus):
		var parent := get_parent()
		if is_instance_valid(parent) and "readout_bus" in parent:
			bus = parent.readout_bus
	return bus


func _publish_established_detachment(hit: Dictionary, changes: Dictionary) -> void:
	var id := record.world_id + "/detach/%d" % _fracture_serial
	var where := {"position": hit.position, "normal": hit.normal}
	var facts := {"load_N": hit.combined_load_N, "capacity_N": hit.capacity_N}
	changes.impulse_Ns = float(hit.get("estimated_normal_impulse_Ns", 0.0))
	changes.porosity_air = _snow_porosity()
	changes.latent_flux_w = float(_establishment.get("latent_flux_w", 0.0)) if _establishment.get("active", false) else 0.0
	var bus := _bound_readout_bus()
	if is_instance_valid(bus):
		facts.world_readout = true
	receipts.enqueue(ChannelReceipt.committed(id, record.world_id, record.world_id,
		"structural_detachment", "mechanical", where, facts, changes))
	if is_instance_valid(bus):
		var packet := _establishment_readout_meta.duplicate()
		packet.merge(changes.duplicate(true))
		packet.merge(where)
		var medium: String = record.components.medium_profile
		packet.merge({"event_id": id, "world_id": record.world_id, "medium": medium,
			"weakening_factor": 1.0, "tier": _fracture_tier(medium), "size_m": collider_local_aabb().size})
		bus.publish(&"structural_detach", packet)


static func _fracture_tier(medium: String) -> String:
	return Registry.structural_tier(medium)


func _contact_receipt(receiver: String, hit: Dictionary, channel: String, changes: Dictionary) -> void:
	var id := "%s/%s/%s/%d" % [record.world_id, channel, receiver, Engine.get_physics_frames()]
	var facts := {"contact": true, "collider_id": hit.collider_id, "v_n": hit.v_n, "tangent_m_s": hit.tangent_m_s,
		"estimated_normal_impulse_Ns": hit.estimated_normal_impulse_Ns, "stiffness_grades": hit.stiffness_grades,
		"medium_profile": record.components.medium_profile, "mass_mg": established_mass_mg(),
		"porosity_air": _snow_porosity(), "actor_hit": instance_from_id(int(hit.get("collider_instance", 0))) is CharacterBody3D,
		"load_score": hit.load_score, "threshold": hit.threshold}
	if channel == "structure":
		for field in ["pressure_Pa", "puncture_limit_Pa", "capacity_N", "combined_load_N", "combined_moment_Nm"]:
			facts[field] = hit[field]
	var receipt := ChannelReceipt.committed(id, record.world_id, receiver,
		"brittle_response" if channel == "structure" else "rigid_contact", channel,
		{"region_key": "body", "position": hit.position, "normal": hit.normal}, facts, changes)
	receipts.enqueue(receipt)


func _extent(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		return AABB(-shape.size * 0.5, shape.size)
	if shape is ConvexPolygonShape3D and not shape.points.is_empty():
		var points: PackedVector3Array = shape.points
		var bounds := AABB(points[0], Vector3.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		return bounds
	return shape.get_debug_mesh().get_aabb()


func _init_section_neck_arrays(total_mg: int) -> void:
	part_mass_mg = _compute_weight_masses(total_mg)
	part_initial_mass_mg = part_mass_mg.duplicate()
	part_neck_ratio.resize(_parts.size())
	part_neck_ratio.fill(1.0)
	anchored_part_mask.resize(_parts.size())
	anchored_part_mask.fill(0)


func set_anchored_sections(indices: PackedInt32Array) -> void:
	anchored_part_mask.resize(_parts.size())
	anchored_part_mask.fill(0)
	for idx in indices:
		if idx >= 0 and idx < anchored_part_mask.size():
			anchored_part_mask[idx] = 1


func has_anchored_sections() -> bool:
	for b in anchored_part_mask:
		if b != 0:
			return true
	return false


func _compute_weight_masses(total_mg: int) -> Array[int]:
	var total_weight := 0.0
	for part in _parts:
		total_weight += part.weight
	var masses: Array[int] = []
	var weight := 0.0
	var moved := 0
	for i in _parts.size():
		weight += _parts[i].weight
		var boundary := total_mg if i == _parts.size() - 1 else clampi(roundi(total_mg * weight / total_weight),
			moved + 1, total_mg - (_parts.size() - i - 1))
		masses.append(boundary - moved)
		moved = boundary
	return masses


func _section_masses(total_mg: int) -> Array[int]:
	if part_mass_mg.size() == _parts.size() and not part_mass_mg.is_empty():
		var sum_p := 0
		var all_pos := true
		for m in part_mass_mg:
			sum_p += m
			if m < 1:
				all_pos = false
		if sum_p == total_mg and all_pos:
			return part_mass_mg.duplicate()
	return _compute_weight_masses(total_mg)


## Split unsupported upper sections off an anchored compound ice RigidProxy upon localized melt_sever.
func execute_melt_sever(sever_idx: int, readout_bus: Object = null, meta: Dictionary = {}) -> RigidBody3D:
	if _retired() or not record or ledger == null or _partition_pending or _parts.size() < 2:
		return null
	if sever_idx < 0 or sever_idx >= _parts.size():
		return null
	var total_mg := Flow.total_mg(record.content.lot)
	if total_mg < 2:
		return null
	if part_mass_mg.size() != _parts.size():
		part_mass_mg = _compute_weight_masses(total_mg)

	# Build seam graph omitting links across the severed throat
	var adj := {}
	for i in _parts.size():
		adj[i] = []
	var sever_empty := part_mass_mg[sever_idx] <= 0
	for seam: Vector2i in _seams:
		if sever_empty and (seam.x == sever_idx or seam.y == sever_idx):
			continue
		if not sever_empty and ((seam.x == sever_idx and seam.y > sever_idx) or (seam.y == sever_idx and seam.x > sever_idx)):
			continue
		adj[seam.x].append(seam.y)
		adj[seam.y].append(seam.x)

	# BFS from anchored base parts (fallback to indices < sever_idx if no explicit mask)
	var visited := {}
	var queue_bfs: Array[int] = []
	for i in _parts.size():
		if i < anchored_part_mask.size() and anchored_part_mask[i] != 0 and (not sever_empty or i != sever_idx):
			visited[i] = true
			queue_bfs.append(i)
	if queue_bfs.is_empty():
		var stop_a := sever_idx if sever_empty else mini(_parts.size() - 1, sever_idx + 1)
		for i in stop_a:
			visited[i] = true
			queue_bfs.append(i)
	while not queue_bfs.is_empty():
		var cur: int = queue_bfs.pop_front()
		for nb: int in adj.get(cur, []):
			if not visited.has(nb):
				visited[nb] = true
				queue_bfs.append(nb)

	var keep_indices: Array[int] = []
	var detach_indices: Array[int] = []
	for i in _parts.size():
		if visited.has(i) and (part_mass_mg[i] > 0 or not sever_empty):
			keep_indices.append(i)
		elif i != sever_idx or sever_empty:
			if part_mass_mg[i] > 0:
				detach_indices.append(i)

	if detach_indices.is_empty() or keep_indices.is_empty():
		return null

	var released_mg := 0
	for idx in detach_indices:
		released_mg += part_mass_mg[idx]
	var retained_mg := total_mg - released_mg
	if released_mg <= 0 or retained_mg <= 0:
		return null

	var upper_id := record.world_id + "/melt_sever_upper"
	var u_suffix := 1
	while ledger.world(upper_id) != null:
		upper_id = "%s/melt_sever_upper_%d" % [record.world_id, u_suffix]
		u_suffix += 1

	var upper_proxy: RigidBody3D = get_script().new()
	var upper_holder := ledger.create_world(upper_id, "melt_sever:" + record.world_id, upper_proxy)
	if not upper_holder:
		upper_proxy.queue_free()
		return null

	# Transfer exact released_mg across lots (0 mg ledger error)
	var left := released_mg
	var lot_keys: Array = record.content.lot.keys()
	lot_keys.sort()
	for lot_id: String in lot_keys:
		if left <= 0:
			break
		var take := mini(left, int(record.content.lot[lot_id]))
		if take > 0 and ledger.split_lot(record.world_id, upper_id, lot_id, take):
			left -= take

	var upper_centroid_local := Vector3.ZERO
	for idx in detach_indices:
		upper_centroid_local += _parts[idx].frame.origin * float(part_mass_mg[idx])
	upper_centroid_local /= float(released_mg)

	var upper_cuts: Array[Dictionary] = []
	var upper_map := {}
	var upper_masses: Array[int] = []
	var upper_init_masses: Array[int] = []
	var upper_necks := PackedFloat32Array()
	for new_k in detach_indices.size():
		var old_idx := detach_indices[new_k]
		upper_map[old_idx] = new_k
		var src_p := _parts[old_idx]
		var up_p := src_p.duplicate()
		up_p.erase("collider")
		up_p.erase("visual")
		up_p.frame = Transform3D(src_p.frame.basis, src_p.frame.origin - upper_centroid_local)
		up_p.weight = float(part_mass_mg[old_idx])
		if src_p.has("material_override"):
			up_p.material_override = src_p.material_override
			up_p.fragment_material = src_p.get("fragment_material", src_p.material_override)
		upper_cuts.append(up_p)
		upper_masses.append(part_mass_mg[old_idx])
		upper_init_masses.append(part_initial_mass_mg[old_idx] if old_idx < part_initial_mass_mg.size() else part_mass_mg[old_idx])
		upper_necks.append(part_neck_ratio[old_idx] if old_idx < part_neck_ratio.size() else 1.0)

	var upper_seams: Array[Vector2i] = []
	for seam: Vector2i in _seams:
		if upper_map.has(seam.x) and upper_map.has(seam.y):
			upper_seams.append(Vector2i(int(upper_map[seam.x]), int(upper_map[seam.y])))
	if upper_seams.is_empty():
		for k in upper_cuts.size() - 1:
			upper_seams.append(Vector2i(k, k + 1))

	var medium: String = String(record.components.get("medium_profile", "ice"))
	if is_instance_valid(get_parent()):
		get_parent().add_child(upper_proxy)
	upper_proxy.global_transform = Transform3D(global_transform.basis, global_transform * upper_centroid_local)
	upper_proxy._seams = upper_seams
	upper_proxy._bind(ledger, upper_holder, upper_cuts, released_mg, get_meta("stiffness_grade", 1), medium)
	upper_proxy.part_mass_mg = upper_masses
	upper_proxy.part_initial_mass_mg = upper_init_masses
	upper_proxy.part_neck_ratio = upper_necks
	upper_proxy.receipts = receipts
	upper_proxy.collision_layer = collision_layer
	upper_proxy.collision_mask = collision_mask
	upper_proxy.freeze = false
	upper_proxy.gravity_scale = 1.0
	upper_proxy._can_fracture = true
	upper_proxy.failure_threshold = 1.6
	upper_proxy.fracture_capacity_N = 65.0
	upper_proxy.fracture_moment_Nm = 12.0
	upper_holder.components.porosity_air = float(record.components.get("porosity_air", 0.05))
	upper_holder.geometry.part_neck_ratios = upper_necks

	var neck_world_pos: Vector3 = global_transform * (_parts[sever_idx].frame as Transform3D).origin
	# Apply small overhanging bend-recoil angular kick at failed throat
	var cantilever: Vector3 = (upper_proxy.global_position - neck_world_pos).slide(Vector3.UP)
	if cantilever.length_squared() < 0.0025:
		cantilever = global_transform.basis.x * 0.25 + global_transform.basis.z * 0.15
	var tip_axis := Vector3.UP.cross(cantilever.normalized()).normalized()
	upper_proxy.angular_velocity = tip_axis * 1.15
	upper_proxy.linear_velocity = Vector3(cantilever.x, -0.35, cantilever.z).normalized() * 0.65

	# Retain anchored base stump in self
	var keep_map := {}
	var new_parts: Array[Dictionary] = []
	var new_masses: Array[int] = []
	var new_inits: Array[int] = []
	var new_necks := PackedFloat32Array()
	var new_anchor := PackedByteArray()
	for idx in detach_indices:
		_unmount_part(_parts[idx])
	if sever_empty:
		_unmount_part(_parts[sever_idx])
	for old_i in keep_indices:
		keep_map[old_i] = new_parts.size()
		new_parts.append(_parts[old_i])
		new_masses.append(part_mass_mg[old_i])
		new_inits.append(part_initial_mass_mg[old_i] if old_i < part_initial_mass_mg.size() else part_mass_mg[old_i])
		new_necks.append(part_neck_ratio[old_i] if old_i < part_neck_ratio.size() else 1.0)
		new_anchor.append(anchored_part_mask[old_i] if old_i < anchored_part_mask.size() else 0)
	var new_seams: Array[Vector2i] = []
	for seam: Vector2i in _seams:
		if keep_map.has(seam.x) and keep_map.has(seam.y):
			new_seams.append(Vector2i(int(keep_map[seam.x]), int(keep_map[seam.y])))
	_parts = new_parts
	_seams = new_seams
	part_mass_mg = new_masses
	part_initial_mass_mg = new_inits
	part_neck_ratio = new_necks
	anchored_part_mask = new_anchor
	mass = maxf(0.05, float(retained_mg) / Flow.MG_PER_KG)
	freeze = true
	_can_fracture = false
	_update_center()
	record.geometry.sections = _parts.size()
	record.geometry.seams = _seams.duplicate()
	record.geometry.size_m = collider_local_aabb().size
	record.geometry.part_neck_ratios = new_necks

	var sever_id := record.world_id + "/melt_sever/%d" % _fracture_serial
	_fracture_serial += 1
	var changes := {
		"fracture_mode": "melt_sever",
		"detached_world_id": upper_id,
		"shard_ids": [upper_id],
			"stump_mount": get_instance_id(),
			"shard_mounts": {upper_id: upper_proxy.get_instance_id()},
		"retained_mass_mg": retained_mg,
		"released_mass_mg": released_mg,
		"medium_profile": medium,
	}
	receipts.enqueue(ChannelReceipt.committed(sever_id, record.world_id, upper_id,
		"melt_sever", "structure", {"position": neck_world_pos, "normal": Vector3.UP},
		{"sever_section": sever_idx}, changes))
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		var pkt := meta.duplicate(true)
		pkt.merge({
			"event_id": sever_id,
			"world_id": record.world_id,
			"detached_world_id": upper_id,
			"fracture_mode": "melt_sever",
			"tier": _fracture_tier(medium),
			"medium": medium,
			"medium_profile": medium,
			"position": neck_world_pos,
			"normal": Vector3.UP,
			"size_m": collider_local_aabb().size,
			"weakening_factor": 1.0,
			"retained_mass_mg": retained_mg,
			"released_mass_mg": released_mg,
			"shard_ids": [upper_id],
			"stump_mount": get_instance_id(),
			"shard_mounts": {upper_id: upper_proxy.get_instance_id()},
		}, true)
		readout_bus.publish(&"structural_detach", pkt)
	return upper_proxy


## Contiguous rectangles are one volume. Preserve the registration's per-section
## mass quotas, even when the replacement plane crosses the authored seam.
func _continuous_box() -> AABB:
	if _parts.size() < 2 or _parts.size() > 5:
		return AABB()
	var boxes: Array[AABB] = []
	var combined := AABB()
	for part in _parts:
		if not part.shape is BoxShape3D or not part.frame.basis.is_equal_approx(Basis.IDENTITY):
			return AABB()
		var bounds := _extent(part.shape as Shape3D)
		bounds.position += part.frame.origin
		for other in boxes:
			if bounds.intersection(other).get_volume() > 0.0000001:
				return AABB()
		combined = bounds if boxes.is_empty() else combined.merge(bounds)
		boxes.append(bounds)
	var covered := 0.0
	for box in boxes:
		covered += box.get_volume()
	return combined if is_equal_approx(covered, combined.get_volume()) else AABB()


func _shard_parts(shards: Array[Dictionary], parent_part: Dictionary, frame: Transform3D) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var material: Material = parent_part.get("fragment_material")
	for shard in shards:
		shard.frame = frame.translated_local(shard.offset_local)
		var parent_planes: Array[Plane] = []
		for plane: Plane in shard.cut_planes_domain_local:
			parent_planes.append(frame * plane)
		shard.cut_planes_parent_local = parent_planes
		shard.weight = float(shard.mass_mg)
		shard.section = parent_part.section
		shard.fragment_material = material
		shard.material_override = material
		parts.append(shard)
	return parts


func _established_partition(hit: Dictionary, point: Vector3, axis: Vector3, total: int,
		seed: int, medium: String) -> Dictionary:
	var part: Dictionary = _parts[0]
	var box := part.shape as BoxShape3D
	var frame: Transform3D = part.frame
	var size := box.size
	var local_point := frame.affine_inverse() * point
	var local_axis := (frame.basis.inverse() * axis).normalized()
	var fraction: float = Registry.fracture_law(medium).stump_saddle_ratio
	var retained := roundi(total * fraction) if _establishment.get("anchor_mode") == "ground_rooted" \
		and size.y >= 0.35 and total >= int(hit.shard_count) + 2 else 0
	if retained < 2:
		retained = 0
	var upper_cuts: Array[Plane] = []
	var saddle: Array[Plane] = []
	var residual: Array[Dictionary] = []
	if retained > 0:
		var half := size.x * 0.5
		var strike := clampf(local_point.x, -half * 0.86, half * 0.86)
		var left_width := half + strike
		var right_width := half - strike
		var slope := 0.38 * size.y / size.x
		# Solve the dip height from the mean of the two trapezoidal shoulders.
		var mean_rise := slope * (left_width * left_width + right_width * right_width) / (2.0 * size.x)
		var dip := size.y * (float(retained) / total - 0.5) - mean_rise
		var left_n := Vector3(slope, 1.0, 0.0)
		var right_n := Vector3(-slope, 1.0, 0.0)
		var left := Plane(left_n, dip + slope * strike).normalized()
		var right := Plane(right_n, dip - slope * strike).normalized()
		saddle.assign([frame * left, frame * right])
		upper_cuts.assign([-left, -right])
		var left_ratio := left_width * (dip + size.y * 0.5 + slope * left_width * 0.5) / (size.x * size.y)
		var left_mass := clampi(roundi(total * left_ratio), 1, retained - 1)
		var left_cuts: Array[Plane] = [left, Plane(Vector3.RIGHT, strike)]
		var right_cuts: Array[Plane] = [right, Plane(Vector3.LEFT, -strike)]
		var shoulders := Partitioner.clip_box_planes(size, left_cuts, left_mass, local_point, local_axis, 1, seed, medium)
		shoulders.append_array(Partitioner.clip_box_planes(size, right_cuts, retained - left_mass,
			local_point, local_axis, 1, seed, medium))
		if shoulders.size() != 2:
			return {}
		residual = _shard_parts(shoulders, part, frame)
	var fragments := Partitioner.clip_box_planes(size, upper_cuts, total - retained, local_point, local_axis,
		int(hit.shard_count), seed, medium)
	if fragments.is_empty():
		return {}
	return {"pieces": _shard_parts(fragments, part, frame), "residual": residual, "replace": [part],
		"stump_cut_planes": saddle}


func _fracture_plan(hit: Dictionary, frame: Transform3D, masses: Array[int], total: int, seed: int) -> Dictionary:
	var point: Vector3 = frame.affine_inverse() * hit.position
	var axis: Vector3 = (frame.basis.inverse() * hit.stress_axis).normalized()
	var medium: String = record.components.medium_profile
	if hit.has("shard_count") and _parts.size() == 1 and _parts[0].shape is BoxShape3D:
		return _established_partition(hit, point, axis, total, seed, medium)
	var pieces: Array[Dictionary] = []
	var residual: Array[Dictionary] = []
	var full: bool = hit.fracture_mode == "collapse"
	var bounds := _continuous_box() if full else AABB()
	if bounds.has_volume():
		var box := BoxShape3D.new()
		box.size = bounds.size
		var count := int(hit.get("shard_count", _parts.size()))
		var weights: Array[int] = [] if hit.has("shard_count") else masses
		var cells := Partitioner.partition_shape(box, total, point - bounds.get_center(), axis,
			count, seed, medium, [], Vector3.ONE, weights)
		if not cells.is_empty():
			for i in cells.size():
				var one: Array[Dictionary] = [cells[i]]
				pieces.append_array(_shard_parts(one, _parts[mini(i, _parts.size() - 1)], Transform3D(Basis.IDENTITY, bounds.get_center())))
			return {"pieces": pieces, "residual": residual, "replace": _parts.duplicate()}
	var replace: Array[Dictionary] = []
	for i in _parts.size():
		var part := _parts[i]
		var section_frame: Transform3D = part.frame
		var clip: Array = part.get("clip_planes", [])
		if not full and i != hit.section_index:
			var remainder := part.duplicate()
			remainder.weight = float(masses[i])
			residual.append(remainder)
			continue
		replace.append(part)
		var local_point: Vector3 = section_frame.affine_inverse() * point
		var local_axis := (section_frame.basis.inverse() * axis).normalized()
		if not full and (masses[i] > total * 0.55 or _parts.size() == 1):
			var opening := Partitioner.puncture_shape(part.shape, masses[i], local_point, local_axis,
				hit.contact_radius_m, seed, medium, clip)
			if opening.is_empty():
				return {}
			pieces.append_array(_shard_parts(opening.shards, part, section_frame))
			residual.append_array(_shard_parts(opening.retained, part, section_frame))
			continue
		var count := mini(masses[i], int(hit.get("shard_count", 3 if not full or _parts.size() == 1 else 2)))
		var shards: Array[Dictionary] = []
		if count > 1:
			shards = Partitioner.partition_shape(part.shape, masses[i], local_point, local_axis, count, seed + i, medium, clip)
		if shards.is_empty():
			return {}
		pieces.append_array(_shard_parts(shards, part, section_frame))
	return {"pieces": pieces, "residual": residual, "replace": replace}


func _partition(hit: Dictionary, parent_frame: Transform3D, center: Vector3, velocity: Vector3, spin: Vector3) -> void:
	if _retired(): return
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var lots: Dictionary = record.content.lot
	var total := Flow.total_mg(lots)
	var seed := hash([record.world_id, _fracture_serial, hit.section_index, hit.position])
	if total < maxi(2, _parts.size()):
		_partition_pending = false
		return
	var plan := _fracture_plan(hit, parent_frame, _section_masses(total), total, seed)
	if plan.is_empty():
		_partition_pending = false
		return
	var cuts: Array[Dictionary] = plan.pieces
	var masses: Array[int] = []
	var ids: Array[String] = []
	var released := 0
	for cut in cuts:
		masses.append(cut.mass_mg)
		released += cut.mass_mg
		var id := "%s/part/%d" % [record.world_id, ids.size()]
		while ledger.world(id) or ledger.effect(id):
			id += "/part"
		ids.append(id)
	var remaining := total - released
	if remaining > 0:
		masses.append(remaining)
	var envelope := collider_local_aabb()
	var shard_planes := {}
	var shard_centers := {}
	var shard_bases := {}
	for i in cuts.size():
		shard_planes[ids[i]] = cuts[i].cut_planes_parent_local
		shard_centers[ids[i]] = cuts[i].frame.origin
		shard_bases[ids[i]] = cuts[i].frame.basis
	var stump_cells: Array[Array] = []
	if plan.has("stump_cut_planes"):
		for part: Dictionary in plan.residual:
			if part.has("cut_planes_parent_local"):
				stump_cells.append(part.cut_planes_parent_local)
	# The saddle is the union of two convex cells. Each cell supplies the
	# slope and divider whose nonpositive half-spaces define its interior.
	var fracture_geometry := {"parent_world_id": record.world_id, "parent_pose": parent_frame,
		"parent_envelope_min": envelope.position,
		"parent_envelope_max": envelope.end, "stump_cut_planes": plan.get("stump_cut_planes", [] as Array[Plane]),
		"stump_plane_cells": stump_cells, "shard_cut_planes": shard_planes,
		"shard_centroids_local": shard_centers, "shard_bases_parent_local": shard_bases,
		"anchor_mode": record.geometry.get("anchor_mode", ""), "medium_profile": record.components.medium_profile,
		"tier": _fracture_tier(record.components.medium_profile), "size_m": envelope.size,
		"shard_ids": ids, "retained_mass_mg": remaining}
	if hit.has("shard_count"):
		record.geometry.fracture_geometry = fracture_geometry
	var shares := Partitioner.apportion_lots(lots, masses, total)
	var broken_edges := _broken_seams(cuts, ids)
	var pieces: Array[RigidBody3D] = []
	var partial := remaining > 0
	var retained_velocity := velocity
	var shard_velocity := velocity
	if partial and not freeze:
		# Jolt already resolved the impact on the compound. Give unstruck
		# material its share of incident motion while preserving settled momentum.
		var recovered: Vector3 = hit.incident_linear_velocity - velocity
		retained_velocity += recovered * minf(1.0, float(released) / remaining)
		shard_velocity -= (retained_velocity - velocity) * (float(remaining) / released)
	for i in cuts.size():
		var part := cuts[i]
		var frame: Transform3D = parent_frame * part.frame
		part.frame = Transform3D.IDENTITY
		var piece = get_script().new()
		var child := ledger.create_world(ids[i], "partition:" + record.world_id, piece)
		for lot: String in shares[i]:
			ledger.split_lot(record.world_id, ids[i], lot, shares[i][lot])
		var single: Array[Dictionary] = [part]
		piece._bind(ledger, child, single, masses[i], get_meta("stiffness_grade"), record.components.medium_profile)
		child.geometry.parent_section = part.section
		child.geometry.clip_planes = part.clip_planes
		child.geometry.cut_planes_parent_local = part.cut_planes_parent_local
		child.geometry.volume_m3 = part.volume_m3
		child.geometry.fracture_geometry = fracture_geometry
		if hit.has("shard_count"):
			child.components.structural_relay_shard = true
		for edge in broken_edges:
			if ids[i] in edge:
				child.components.structure.broken_edges.append(edge.duplicate())
		piece.set_meta("phase", get_meta("phase", "solid"))
		piece.receipts = receipts
		piece._can_fracture = false
		piece.collision_layer = collision_layer
		piece.collision_mask = collision_mask
		piece.gravity_scale = 1.0 if hit.has("shard_count") else gravity_scale
		piece.linear_damp_mode = linear_damp_mode
		piece.angular_damp_mode = angular_damp_mode
		piece.transform = get_parent().global_transform.affine_inverse() * frame
		piece.linear_velocity = shard_velocity + spin.cross(frame.origin - center)
		piece.angular_velocity = spin
		pieces.append(piece)
	record.components.structure.broken_edges.append_array(broken_edges)
	if partial:
		for part: Dictionary in plan.replace:
			_unmount_part(part)
		_parts = plan.residual
		for part: Dictionary in _parts:
			if not part.has("collider"):
				_mount_part(part)
		record.geometry.sections = _parts.size()
		mass = float(remaining) / Flow.MG_PER_KG
		_update_center()
		linear_velocity = retained_velocity + spin.cross(to_global(center_of_mass) - center)
		angular_velocity = spin
	else:
		release_control()
		record.engine_binding = null
		remove_from_group("world_body")
		collision_layer = 0
		collision_mask = 0
		hide()
	_last_partition_pieces = pieces
	last_spawned_shard_ids.assign(ids)
	if hit.has("shard_count"):
		if not _establishment.is_empty():
			_establishment.active = false
			_establishment.established_mass_mg = remaining
			_establishment.current_length_m = collider_local_aabb().size.y if partial else 0.0
			record.geometry.established_length_m = _establishment.current_length_m
		if partial:
			freeze = true
			_can_fracture = false
			record.geometry.size_m = collider_local_aabb().size
			record.components.structure.retained_mass_mg = remaining
	for piece in pieces:
		get_parent().add_child(piece)
	if partial and hit.has("shard_count"):
		preload("res://world_law/capabilities/shard_surface.gd").apply(self)
	for piece in pieces:
		preload("res://world_law/capabilities/shard_surface.gd").apply(piece)
	var changes := {"partitioned": ids, "shard_ids": ids, "broken_edges": broken_edges,
		"cavity_locus": hit.position, "stress_axis": hit.stress_axis, "irregular_seed": seed,
		"medium_profile": record.components.medium_profile, "fracture_mode": hit.fracture_mode,
		"retained_mass_mg": remaining, "released_mass_mg": released, "child_masses_mg": masses.slice(0, ids.size()),
		"punctured": partial, "support_collapsed": not partial}
	changes.shard_mounts = {}
	for piece: RigidBody3D in pieces:
		changes.shard_mounts[String(piece.get_meta("world_id"))] = piece.get_instance_id()
	if partial:
		changes.stump_mount = get_instance_id()
	if record.geometry.has("volumetric_stream_tube"):
		changes.body_mount = get_instance_id()
		changes.shard_cut_planes = shard_planes
		changes.shard_centroids_local = shard_centers
		changes.shard_bases_parent_local = shard_bases
	if partial and record.geometry.has("volumetric_stream_tube"):
		# Preserve sample addresses and publish the occupancy of the retained
		# sections. The renderer can then clip the original skin in parent space.
		var tube: Dictionary = record.geometry.volumetric_stream_tube.duplicate()
		var occupied := PackedFloat32Array()
		occupied.resize(tube.spine_points.size())
		for part: Dictionary in _parts:
			if part.has("axial_samples"):
				for index in range(part.axial_samples.x, part.axial_samples.y + 1):
					occupied[index] = 1.0
		if occupied.has(1.0):
			tube.bin_alive_mask = occupied
			record.geometry.volumetric_stream_tube = tube
			changes.stump_tube = tube
	if hit.has("shard_count"):
		changes.merge(fracture_geometry, true)
	if hit.has("shard_count") or _bound_readout_bus() != null:
		_publish_established_detachment(hit, changes)
	_contact_receipt(record.world_id, hit, "structure", changes)
	hit.merge(changes)
	hit.make_read_only()
	contact_committed.emit(hit, true)
	fracture_committed.emit(hit)
	for i in pieces.size():
		fragment_spawned.emit(pieces[i], cuts[i].section)
	_fracture_serial += 1
	_partition_pending = false
	if not partial:
		queue_free()


func _broken_seams(cuts: Array[Dictionary], ids: Array[String]) -> Array:
	var by_section := {}
	for i in cuts.size():
		if not by_section.has(cuts[i].section):
			by_section[cuts[i].section] = ids[i]
	var broken := []
	for seam in _seams:
		if by_section.has(seam.x) or by_section.has(seam.y):
			broken.append([by_section.get(seam.x, record.world_id), by_section.get(seam.y, record.world_id)])
	return broken


func _unmount_part(part: Dictionary) -> void:
	for key in ["collider", "visual"]:
		var node: Node = part.get(key)
		if is_instance_valid(node):
			remove_child(node)
			node.queue_free()


## Begin a continuous solid accretion envelope (GS1-WL).
## Tracks the paid extent and collision sections as material is established.
func begin_continuous_establishment(book: Ledger, id: String, origin: String, medium: String,
		config: Dictionary) -> bool:
	if record or not book or id.is_empty() or origin.is_empty() or medium.is_empty():
		return false
	var provenance: String = config.get("provenance_mode", "advected_gather")
	if provenance not in ["advected_gather", "arcane_creation"]:
		return false
	var anchor_mode: String = config.get("anchor_mode", "ground_rooted")
	if anchor_mode not in ["ground_rooted", "airborne_custody", "airborne_locus"]:
		return false
	var cross: Vector2 = config.get("cross_section_m", Vector2(0.36, 0.36))
	var max_len := float(config.get("max_length_m", 2.0))
	var axis: Vector3 = config.get("growth_axis_local", Vector3.UP)
	if not cross.is_finite() or cross.x <= 0.0 or cross.y <= 0.0 or not is_finite(max_len) or max_len <= 0.0 \
			or not axis.is_finite() or axis.is_zero_approx():
		return false
	var holder := book.create_world(id, origin, self)
	if not holder:
		return false
	var phi := Snow.porosity(config.get("porosity_air", 0.0)) if medium == "ice" else 0.0
	var density := Snow.density(phi) if phi > 0.0 else float(config.get("density_mg_m3", default_density_mg_m3(medium)))
	var axis_norm := axis.normalized()
	var part_basis := _axis_basis(axis_norm)
	var init_size := Vector3(cross.x, 0.001, cross.y)
	var single := box_part(init_size, Transform3D(part_basis, Vector3.ZERO))
	single.debug_visual = true
	_seams.clear()
	var cuts: Array[Dictionary] = [single]
	_bind(book, holder, cuts, 1, int(config.get("grade", 1)), medium)
	record.components.porosity_air = phi
	_parts[0].collider.disabled = true
	if is_instance_valid(_parts[0].get("visual")):
		_parts[0].visual.hide()
	var unfreeze_custody := bool(config.get("unfreeze_during_establishment", false)) \
		and anchor_mode in ["airborne_custody", "airborne_locus"]
	if unfreeze_custody:
		freeze = false
		gravity_scale = 0.0
		lock_rotation = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	else:
		freeze = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = Vector3(1.0e-6, 1.0e-6, 1.0e-6)
	_establishment = {
		"active": true,
		"provenance_mode": provenance,
		"anchor_mode": anchor_mode,
		"unfreeze_custody": unfreeze_custody,
		"growth_axis_local": axis_norm,
		"root_supported": bool(config.get("root_supported", true)),
		"part_basis": part_basis,
		"cross_section_m": cross,
		"max_length_m": max_len,
		"mass_limit_mg": int(config.get("mass_limit_mg", 0)),
		"current_length_m": 0.0,
		"density_mg_m3": density,
		"established_mass_mg": 0,
		"source_deducted_mg": 0,
		"source_ids": Array(config.get("source_ids", [])),
		"flow_helper": config.get("flow_helper"),
		"creation_account_id": String(config.get("creation_account_id", "")),
		"micro_per_mg": maxi(1, int(config.get("micro_per_mg", 1))),
		"headroom_blocked": false,
		"source_exhausted": false,
		"blocker_id": "",
		"step_serial": 0,
	}
	record.geometry.merge({
		"continuous_establishment": true,
		"provenance_mode": provenance,
		"anchor_mode": anchor_mode,
		"cross_section_m": cross,
		"max_length_m": max_len,
	}, true)
	return true


func established_mass_mg() -> int:
	if not _establishment.is_empty():
		return int(_establishment.get("established_mass_mg", 0))
	return Flow.total_mg(record.content.lot) if record else 0


func establishment_snapshot() -> Dictionary:
	if not record or _establishment.is_empty():
		return {}
	var length_m := float(_establishment.current_length_m)
	var cross: Vector2 = _establishment.cross_section_m
	var axis: Vector3 = _establishment.growth_axis_local
	var size_m := Vector3(cross.x, length_m, cross.y)
	var env_aabb := collider_local_aabb()
	var pose := global_transform if is_inside_tree() else transform
	var snapshot := {
		"world_id": record.world_id,
		"world_generation": ledger.current_world_generation(record.world_id) if ledger else 1,
		"medium": String(record.components.get("medium_profile", "ice")),
		"provenance_mode": String(_establishment.provenance_mode),
		"anchor_mode": String(_establishment.anchor_mode),
		"active": bool(_establishment.active),
		"mass_mg": int(_establishment.established_mass_mg),
		"source_deducted_mg": int(_establishment.source_deducted_mg),
		"porosity_air": _snow_porosity(),
		"latent_flux_w": float(_establishment.get("latent_flux_w", 0.0)),
		"length_m": length_m,
		"max_length_m": float(_establishment.max_length_m),
		"size_m": size_m,
		"growth_axis": (global_basis * axis).normalized() if is_inside_tree() else axis,
		"base_position": global_position if is_inside_tree() else position,
		"pose": pose,
		"envelope_min": env_aabb.position,
		"envelope_max": env_aabb.end,
		"center_of_mass": center_of_mass,
		"inertia": inertia,
		"headroom_blocked": bool(_establishment.headroom_blocked),
		"source_exhausted": bool(_establishment.source_exhausted),
		"blocker_id": String(_establishment.blocker_id),
		"body_mount": get_instance_id(),
		"part_count": _parts.size(),
	}
	snapshot.merge(record.geometry.get("fracture_geometry", {
		"parent_pose": pose, "parent_envelope_min": env_aabb.position, "parent_envelope_max": env_aabb.end,
		"stump_cut_planes": [], "shard_cut_planes": {}, "shard_centroids_local": {},
	}))
	return snapshot


func collider_local_aabb() -> AABB:
	if _parts.is_empty() or _establishment.get("established_mass_mg", 1) <= 0:
		return AABB(Vector3.ZERO, Vector3.ZERO)
	var first := true
	var bounds := AABB()
	for part in _parts:
		var frame: Transform3D = part.frame
		if part.shape is ConvexPolygonShape3D:
			for vertex: Vector3 in part.shape.points:
				var point := frame * vertex
				if first:
					bounds = AABB(point, Vector3.ZERO)
					first = false
				else:
					bounds = bounds.expand(point)
		else:
			var extent := _extent(part.shape)
			for i in 8:
				var point := frame * extent.get_endpoint(i)
				if first:
					bounds = AABB(point, Vector3.ZERO)
					first = false
				else:
					bounds = bounds.expand(point)
	return bounds


## Advance continuous establishment by up to requested_mg, enforcing overhead/forward
## headroom clearance (J08) and exact source-pool or paid-creation caps.
func step_continuous_establishment(requested_mg: int, operation_prefix := "",
		readout_bus: Object = null, readout_meta: Dictionary = {}) -> Dictionary:
	if _retired(): return {}
	if not record or _establishment.is_empty() or not _establishment.get("active", false) or requested_mg <= 0:
		return establishment_snapshot()
	_establishment.step_serial = int(_establishment.step_serial) + 1
	var cross: Vector2 = _establishment.cross_section_m
	var area := cross.x * cross.y
	var rho := float(_establishment.density_mg_m3)
	var cur_mg := int(_establishment.established_mass_mg)
	var cur_len := float(_establishment.current_length_m)
	var max_len := float(_establishment.max_length_m)
	var mass_limit := int(_establishment.mass_limit_mg)
	var max_mg := float(mass_limit) if mass_limit > 0 else rho * area * max_len
	var desired_fraction := clampf(float(cur_mg + requested_mg) / max_mg, 0.0, 1.0)
	var target_len := max_len * desired_fraction
	var test_cross := cross

	# Headroom / obstacle clearance check along growth_axis (e.g. J08 overhead stone slab).
	var axis_local: Vector3 = _establishment.growth_axis_local
	var part_basis: Basis = _establishment.part_basis
	if is_inside_tree() and get_world_3d() and target_len > cur_len + 1.0e-6:
		var space := get_world_3d().direct_space_state
		var excluded: Array[RID] = [get_rid()]
		for src_id in _establishment.source_ids:
			var src_rec := ledger.world(String(src_id))
			if src_rec and is_instance_valid(src_rec.engine_binding) and src_rec.engine_binding is CollisionObject3D:
				excluded.append((src_rec.engine_binding as CollisionObject3D).get_rid())
		var offsets := [
			Vector3.ZERO,
			part_basis.x * (test_cross.x * 0.42) + part_basis.z * (test_cross.y * 0.42),
			-part_basis.x * (test_cross.x * 0.42) + part_basis.z * (test_cross.y * 0.42),
			part_basis.x * (test_cross.x * 0.42) - part_basis.z * (test_cross.y * 0.42),
			-part_basis.x * (test_cross.x * 0.42) - part_basis.z * (test_cross.y * 0.42),
		]
		var start_along := maxf(0.002, cur_len - 0.002)
		var allowed_len := target_len
		var hit_blocker := ""
		for lateral: Vector3 in offsets:
			var from_w := to_global(lateral + axis_local * start_along)
			var to_w := to_global(lateral + axis_local * target_len)
			var ray := PhysicsRayQueryParameters3D.create(from_w, to_w)
			ray.exclude = excluded
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				var hit_local := to_local(hit.position)
				var clear_d := clampf(hit_local.dot(axis_local), cur_len, target_len)
				if clear_d < allowed_len:
					allowed_len = clear_d
					hit_blocker = ChannelReceipt.body_id(hit.collider)
		if allowed_len < target_len - 1.0e-5:
			_establishment.headroom_blocked = true
			_establishment.blocker_id = hit_blocker
			target_len = allowed_len

	var max_total_mg := roundi(max_mg * target_len / max_len)
	var allowed_delta_mg := mini(requested_mg, maxi(0, max_total_mg - cur_mg))
	var actual_mg := 0
	var op_id := "%s/est/%s/%d" % [record.world_id, operation_prefix if not operation_prefix.is_empty() else "step", int(_establishment.step_serial)]

	if allowed_delta_mg > 0:
		if _establishment.provenance_mode == "advected_gather":
			var gather := ledger.commit_advected_gather(_establishment.source_ids, record.world_id,
				allowed_delta_mg, _establishment.get("flow_helper"))
			actual_mg = int(gather.transferred_mg)
			_establishment.source_deducted_mg = int(_establishment.source_deducted_mg) + actual_mg
			if gather.source_exhausted:
				_establishment.source_exhausted = true
		else:
			var create := ledger.commit_arcane_creation(_establishment.creation_account_id, op_id,
				record.world_id, record.world_id + "/lot", String(record.components.medium_profile),
				allowed_delta_mg, int(_establishment.micro_per_mg))
			actual_mg = int(create.created_mg)
			_establishment.source_deducted_mg = int(_establishment.source_deducted_mg) + actual_mg
			if create.quota_exhausted:
				_establishment.source_exhausted = true

	var new_total_mg := cur_mg + actual_mg
	_establishment.established_mass_mg = new_total_mg
	var new_len := max_len * float(new_total_mg) / max_mg
	_establishment.current_length_m = new_len

	if new_total_mg > 0:
		var size_m := Vector3(cross.x, maxf(0.0005, new_len), cross.y)
		var com_local := axis_local * (new_len * 0.5)
		var part := _parts[0]
		(part.shape as BoxShape3D).size = size_m
		if part.get("mesh") is BoxMesh:
			(part.mesh as BoxMesh).size = size_m
		part.frame = Transform3D(part_basis, com_local)
		part.weight = float(new_total_mg)
		part.radius_m = size_m.length() * 0.5
		part.collider.transform = part.frame
		part.collider.disabled = false
		if is_instance_valid(part.get("visual")):
			part.visual.transform = part.frame * Transform3D(part.get("mesh_basis", Basis.IDENTITY), Vector3.ZERO)
			part.visual.visible = WorldLawDebug.show_raw_bodies
		if bool(_establishment.get("unfreeze_custody", false)):
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
		var mass_kg := float(new_total_mg) / 1_000_000.0
		mass = mass_kg
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = com_local
		inertia = _compute_box_inertia(mass_kg, size_m, part_basis)
		record.geometry.size_m = collider_local_aabb().size
		record.geometry.established_length_m = new_len

	var interval := float(readout_meta.get("phase_dt_s", 0.0))
	_establishment.latent_flux_w = float(actual_mg * Snow.FUSION_UJ_PER_MG) / (1_000_000.0 * interval) if interval > 0.0 and record.components.medium_profile == "ice" else 0.0
	var snap := establishment_snapshot()
	var receipt := ChannelReceipt.committed(op_id, record.world_id, record.world_id,
		"solid_establishment", "material",
		{"region_key": record.world_id, "position": global_position if is_inside_tree() else position},
		{"provenance_mode": _establishment.provenance_mode, "anchor_mode": _establishment.anchor_mode,
			"requested_mg": requested_mg},
		{"added_mass_mg": actual_mg, "mass_mg": new_total_mg, "length_m": new_len,
			"center_of_mass": center_of_mass, "inertia": inertia,
			"headroom_blocked": _establishment.headroom_blocked,
			"source_exhausted": _establishment.source_exhausted})
	receipts.enqueue(receipt)
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		if not _establishment_bus or _establishment_bus.get_ref() != readout_bus:
			_establishment_bus = weakref(readout_bus)
			_establishment_readout_meta = readout_meta.duplicate()
		var pkt := snap.duplicate(true)
		pkt.merge(readout_meta, true)
		readout_bus.publish(&"solid_establishment", pkt)
	return snap


func finish_continuous_establishment(interrupted := false, launch_impulse := Vector3.ZERO,
		readout_bus: Object = null, readout_meta: Dictionary = {}) -> Dictionary:
	if _retired() or not record or _establishment.is_empty():
		return {}
	_establishment.active = false
	gravity_scale = 1.0
	lock_rotation = false
	if _establishment.anchor_mode == "ground_rooted":
		freeze = true
		if _snow_porosity() >= Snow.YIELD_POROSITY and _establishment.established_mass_mg > 0 and is_inside_tree():
			_partition_pending = true
			_yield_rooted_snow.call_deferred()
	elif _establishment.anchor_mode in ["airborne_custody", "airborne_locus"]:
		release_control()
		if _establishment.established_mass_mg > 0:
			freeze = false
			if not interrupted and not launch_impulse.is_zero_approx():
				apply_central_impulse(launch_impulse)
	var snap := establishment_snapshot()
	snap.interrupted = interrupted
	if is_instance_valid(readout_bus) and readout_bus.has_method("publish"):
		var pkt := snap.duplicate(true)
		pkt.merge(readout_meta, true)
		readout_bus.publish(&"solid_establishment", pkt)
	return snap


## Explicit fracture/detach entry point (atom.C10 / T05).
## Calls ShardPartitioner ONLY at the real fracture/detach instant against the
## currently established mass and envelope.
func detach_established(locus_world: Vector3, stress_axis_world := Vector3.DOWN, shard_count := 2) -> bool:
	if _retired(): return false
	if not record or not is_inside_tree() or is_queued_for_deletion() or _partition_pending:
		return false
	if _snow_porosity() >= Snow.YIELD_POROSITY:
		return _settle_snow(locus_world, 0.0)
	var total := Flow.total_mg(record.content.lot)
	if shard_count < 2 or shard_count > 4 or total < shard_count:
		return false
	if _parts.size() != 1 and not _continuous_box().has_volume():
		return false
	last_spawned_shard_ids.clear()
	var hit := _established_detach_hit(locus_world, stress_axis_world, shard_count)
	_partition_pending = true
	_partition(hit, global_transform, to_global(center_of_mass), linear_velocity, angular_velocity)
	return not last_spawned_shard_ids.is_empty()


func _established_detach_hit(locus_world: Vector3, stress_axis_world: Vector3, shard_count: int) -> Dictionary:
	var axis := stress_axis_world.normalized()
	if axis.is_zero_approx():
		axis = Vector3.DOWN
	var limits := _load_limits(1.0 / float(Engine.physics_ticks_per_second))
	return {
		"collider_id": record.world_id, "position": locus_world, "normal": -axis, "stress_axis": axis,
		"fracture_mode": "collapse", "section_index": 0, "shard_count": shard_count,
		"contact_radius_m": 0.12, "v_n": 0.0, "tangent_m_s": 0.0, "estimated_normal_impulse_Ns": 0.0,
		"incident_linear_velocity": linear_velocity, "stiffness_grades": [get_meta("stiffness_grade", 1), 1],
		"load_score": failure_threshold, "threshold": failure_threshold, "pressure_Pa": limits.pressure,
		"puncture_limit_Pa": limits.pressure, "capacity_N": limits.load,
		"combined_load_N": 0.0, "combined_moment_Nm": 0.0, "deflected": false,
	}


func _publish_established_load(force_N: float, capacity_N: float, point: Vector3, normal: Vector3, impulse_Ns: float) -> void:
	if not receipts or force_N <= 0.0 or capacity_N <= 0.0:
		return
	var id := "%s/support/%d" % [record.world_id, Engine.get_physics_frames()]
	var facts := {"load_N": force_N, "capacity_N": capacity_N, "load_ratio": clampf(force_N / capacity_N, 0.0, 0.99),
		"medium_profile": record.components.medium_profile}
	var where := {"position": point, "normal": normal}
	receipts.enqueue(ChannelReceipt.committed(id, record.world_id, record.world_id, "mechanical_support", "mechanical",
		where, facts, {}))
	receipts.enqueue(ChannelReceipt.committed(id + "/contact", record.world_id, record.world_id,
		"world_contact", "mechanical", where, facts, {"impulse_Ns": impulse_Ns, "event": "supported"}))


## Direct external structural load port (e.g. heavy impact or pressure wave hitting
## a ground-rooted ice barrier). Fractures via ShardPartitioner ONLY at real overload.
func apply_structural_load(force_vec: Vector3, _mode: String, _radius: float, _source: String, point: Vector3) -> Dictionary:
	if _retired(): return {"broken":false,"shard_ids":[]}
	if not freeze or not record or not is_inside_tree() or _partition_pending or not force_vec.is_finite():
		return {"broken": false, "shard_ids": []}
	var force_mag := force_vec.length()
	var step_s := 1.0 / float(Engine.physics_ticks_per_second)
	var cap := float(_load_limits(step_s).load)
	if _snow_porosity() >= Snow.YIELD_POROSITY:
		var yielded := force_mag > cap and _settle_snow(point, force_mag * step_s)
		return {"broken": yielded, "applied_load": force_mag, "capacity": cap, "shard_ids": []}
	if not _can_fracture or force_mag <= cap:
		if reports_established_load and _can_fracture:
			_publish_established_load(force_mag, cap, point, -force_vec.normalized(), force_mag * step_s)
		return {"broken": false, "applied_load": force_mag, "capacity": cap, "shard_ids": []}
	_last_partition_pieces.clear()
	var axis := force_vec.normalized() if force_mag > 1.0e-4 else Vector3.DOWN
	var hit_pt := point if point.is_finite() else global_position
	var hit := _established_detach_hit(hit_pt, axis, 3)
	if _parts.size() != 1:
		hit.erase("shard_count")
	hit.combined_load_N = force_mag
	_partition_pending = true
	_partition(hit, global_transform, to_global(center_of_mass), linear_velocity, angular_velocity)
	var ok := not _last_partition_pieces.is_empty()
	var shard_ids: Array[String] = []
	for piece: RigidBody3D in _last_partition_pieces:
		if not is_instance_valid(piece):
			continue
		piece.freeze = false
		piece.contact_monitor = true
		piece.max_contacts_reported = maxi(8, piece.max_contacts_reported)
		piece.continuous_cd = true
		var impulse_dir := (axis * 0.30 + Vector3.UP * 0.25).normalized()
		piece.apply_central_impulse(impulse_dir * piece.mass * 2.4)
		shard_ids.append(String(piece.get_meta("world_id", "")))
	return {"broken": ok and not shard_ids.is_empty(), "applied_load": force_mag,
		"capacity": cap, "shard_ids": shard_ids}
