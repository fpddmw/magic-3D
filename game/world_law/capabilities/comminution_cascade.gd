class_name ComminutionCascade
extends RefCounted
## Receives mechanical samples from any field or contact provider. Only ledger
## lots fund shards and grit. The caller supplies a core receiver or lets grit fall.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")

const MIN_SPALL_MG := 8_000_000
const TAIL_MG := 150_000
const MAX_PACKET_MG := 1_000_000
const MAX_CORE_INTAKE_MG := 5_900_000
const MIN_FLIGHT_S := 0.18
const MAX_FLIGHT_S := 0.35
const AMBIENT_K := 293.15
const GRIT_NEIGHBOR_M := 0.48
const GRIT_RECENT_LIMIT := 48
const PARTITIONER_PATH := "res://world_law/capabilities/shard_partitioner.gd"
const SHARD_COLOR := Color(0.22, 0.08, 0.48, 1.0)

signal spall_committed(event: Dictionary)

var _book: Ledger
var _world: Node3D
var _queue: ChannelReceipt.TickQueue
var _source: String
var _serial := 0
var _events: Array[Dictionary]
var _packets: Array[Dictionary]
var _tracked: Dictionary
var _stress_sum := 0.0
var _stress_samples := 0
var _flight_mg := 0
var _intake_tick := -1
var _intake_mg := 0
var _recent_grit: Array[Ledger.WorldRecord]


func _init(book: Ledger, world: Node3D, queue: ChannelReceipt.TickQueue, source: String) -> void:
	_book = book
	_world = world
	_queue = queue
	_source = source


func begin_step() -> void:
	_events.clear()
	_stress_sum = 0.0
	_stress_samples = 0
	for id in _tracked.keys():
		if not _live(_book.world(id)):
			_tracked.erase(id)


func span_m(record: Ledger.WorldRecord) -> float:
	if not _live(record):
		return 0.0
	var track := _track(record)
	return track.span_m * track.scale


## A sample commits either fracture or one ablation debit. A later sample in
## the same tick cannot debit that body twice. Work is supplied per kg removed.
func sample(record: Ledger.WorldRecord, stress_ratio: float, fracture_limit_reached: bool, rate_s: float,
		direction: Vector3, stream_velocity: Vector3, dt: float, radial_work_J_per_kg := 0.0) -> Dictionary:
	if not _live(record) or dt <= 0.0 or not is_finite(dt) or not is_finite(stress_ratio) 			or not is_finite(rate_s) or not direction.is_finite() or not stream_velocity.is_finite() 			or not is_finite(radial_work_J_per_kg):
		return {}
	var track := _track(record)
	var tick := Engine.get_physics_frames()
	if track.tick == tick:
		return {}
	track.tick = tick
	var stress := clampf(stress_ratio, 0.0, 1.0)
	track.stress = maxf(move_toward(track.stress, 0.0, dt * 0.35), stress)
	_stress_sum += track.stress
	_stress_samples += 1
	record.components.comminution_stress = track.stress
	var mass_mg := Flow.total_mg(record.content.lot)
	if mass_mg >= MIN_SPALL_MG and not record.components.has("comminution_parent") 			and fracture_limit_reached:
		return _spall(record, mass_mg, direction)
	if rate_s <= 0.0 or mass_mg <= 0:
		return {}
	var requested := clampi(roundi(mass_mg * clampf(rate_s * dt, 0.0, 1.0)), 1, MAX_PACKET_MG)
	if mass_mg - requested <= TAIL_MG and mass_mg <= MAX_PACKET_MG:
		requested = mass_mg
	return _ablate(record, track, mass_mg, requested, stream_velocity, maxf(0.0, radial_work_J_per_kg))


## Packets accumulate age and stay in ledger custody along their visible flight.
## The callable must consume the holder's complete lot before returning true.
func advance(dt: float, center: Vector3, ingest := Callable()) -> void:
	if _packets.is_empty() or dt <= 0.0 or not is_finite(dt) or not center.is_finite():
		return
	var toward_core := ingest.is_valid()
	var ready: Array[Dictionary] = []
	var keep: Array[Dictionary] = []
	var tick := Engine.get_physics_frames()
	if tick != _intake_tick:
		_intake_tick = tick
		_intake_mg = 0
	for packet in _packets:
		packet.age_s += dt
		var p := minf(packet.age_s / packet.flight_s, 1.0)
		if toward_core:
			var radial: Vector3 = packet.origin - center
			var tangential: Vector3 = packet.velocity.slide(radial.normalized())
			var bend := tangential.normalized() * minf(tangential.length() * 0.12, 0.48)
			packet.position = center + radial.rotated(Vector3.UP, p * 1.75) * (1.0 - p) 				+ bend * sin(PI * p)
		else:
			packet.position += packet.velocity * dt
			packet.velocity += Vector3.DOWN * PhysicsScalesV04.G0_M_S2 * dt
		packet.holder.geometry.position = packet.position
		if p < 1.0:
			keep.append(packet)
		elif not toward_core:
			ready.append(packet)
		else:
			packet.holder.components.ablation_arrived = true
			if _intake_mg + int(packet.mass_mg) <= MAX_CORE_INTAKE_MG and ingest.call(packet.holder):
				_intake_mg += int(packet.mass_mg)
				_flight_mg -= int(packet.mass_mg)
			else:
				keep.append(packet)
	_packets = keep
	_settle_grit(ready)


## When a sink vanishes, all its in-flight matter becomes physical fallout at
## the observed packet positions. Shards themselves keep their existing velocity.
func release(parent: Node3D = null) -> int:
	if is_instance_valid(parent) and parent.is_inside_tree():
		_world = parent
	if not is_instance_valid(_world) or not _world.is_inside_tree():
		return 0
	var cancelled_mg := _flight_mg
	_settle_grit(_packets)
	_packets.clear()
	_stress_sum = 0.0
	_stress_samples = 0
	for id in _tracked:
		var holder := _book.world(id)
		if _live(holder):
			holder.components.comminution_stress = 0.0
	return cancelled_mg


## Physics consumers can read the current totals without materializing positions.
func step_totals() -> Dictionary:
	return _totals([], false)


func _totals(positions: Array[Vector3], capture_positions: bool) -> Dictionary:
	var active := 0
	for id in _tracked:
		var record := _book.world(id)
		if _live(record) and record.components.has("comminution_parent"):
			active += 1
			if capture_positions:
				positions.append((record.engine_binding as Node3D).global_position)
	return {"active_shards":active, "total_in_flight_mg":_flight_mg,
		"mean_stress_ratio":_stress_sum / maxf(1.0, _stress_samples)}


## A detached snapshot of the current step, also used by physics diagnostics.
func readout() -> Dictionary:
	var packets: Array[Dictionary] = []
	for packet in _packets:
		packets.append({"world_id": packet.holder.world_id, "source": packet.source, "origin": packet.origin,
			"position": packet.position, "velocity": packet.velocity, "temperature_K": packet.temperature_K,
			"medium_profile": packet.medium_profile, "mass_mg": packet.mass_mg, "age_s": packet.age_s,
			"flight_s": packet.flight_s})
	var shard_positions: Array[Vector3] = []
	var result := _totals(shard_positions, true)
	result.shard_positions = shard_positions
	result.spall_events = _events.duplicate(true)
	result.ablation_packets = packets
	return result


func _live(record: Ledger.WorldRecord) -> bool:
	if not record or _book.world(record.world_id) != record or record.components.get("comminution_grit", false) \
			or record.content.lot.is_empty():
		return false
	var body := record.engine_binding as RigidBody3D
	return is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion() and not body.freeze


func _track(record: Ledger.WorldRecord) -> Dictionary:
	if _tracked.has(record.world_id):
		return _tracked[record.world_id]
	var body := record.engine_binding as RigidBody3D
	var span := float(record.geometry.get("comminution_span_m", 0.0))
	var transforms := {}
	var colliders := {}
	var bounds := AABB()
	for child in body.get_children():
		if child is CollisionShape3D and child.shape:
			if span <= 0.0:
				var shape: Shape3D = child.shape
				var local_bounds: AABB
				if shape.has_meta(&"_partition_collider_bounds"):
					local_bounds = shape.get_meta(&"_partition_collider_bounds")
				else:
					local_bounds = shape.get_debug_mesh().get_aabb()
				var shape_bounds: AABB = child.transform * local_bounds
				bounds = shape_bounds if colliders.is_empty() else bounds.merge(shape_bounds)
			colliders[child] = child.transform
		elif child is Node3D and (child is MeshInstance3D or not child.find_children("*", "MeshInstance3D", true, false).is_empty()):
			transforms[child] = child.transform
	if span <= 0.0:
		span = bounds.size[bounds.size.max_axis_index()]
	var track := {"span_m": maxf(0.12, span), "scale": 1.0, "collider_scale": 1.0,
		"initial_mg": Flow.total_mg(record.content.lot), "visuals": transforms, "colliders": colliders,
		"stress": 0.0, "tick": -1}
	_tracked[record.world_id] = track
	return track


func _spall(record: Ledger.WorldRecord, mass_mg: int, direction: Vector3) -> Dictionary:
	var parent := record.engine_binding as RigidBody3D
	var lots: Dictionary = record.content.lot
	var profile := _profile(record, lots)
	var heat: Dictionary = record.components.get("thermal", {}).duplicate()
	var count := clampi(ceili(pow(mass_mg / 3_000_000.0, 1.0 / 3.0)), 3, 5)
	var span := span_m(record)
	var axis := direction.normalized() if not direction.is_zero_approx() else Vector3.FORWARD
	var tangent := axis.cross(Vector3.UP).normalized()
	if tangent.is_zero_approx():
		tangent = Vector3.RIGHT
	var vertical := tangent.cross(axis)
	var source_material := _source_material(parent)
	var tint := _tint(profile)
	var partition := _partition_box(parent, mass_mg, axis, count, hash(record.world_id), profile)
	var children: Array[String] = []
	var child_masses: Array[int] = []
	var child_heat_uJ: Array[int] = []
	var bodies: Array[RigidBody3D] = []
	var offsets: Array[Vector3] = []
	var separations: Array[Vector3] = []
	var drift := Vector3.ZERO
	var centroid := Vector3.ZERO
	var allocated := 0
	var separation_J := 0.0
	for i in count:
		var size_m := span * 0.48 * pow(1.0 / count, 1.0 / 3.0)
		var cut: Dictionary = partition[i] if not partition.is_empty() else {}
		var body := _piece(size_m, source_material, tint, i) if cut.is_empty() \
			else _mesh_body(cut.shape, _with_shard_attributes(cut.mesh), source_material, tint)
		body.gravity_scale = parent.gravity_scale
		body.collision_layer = parent.collision_layer
		body.collision_mask = parent.collision_mask
		body.physics_material_override = parent.physics_material_override
		body.angular_velocity = parent.angular_velocity
		var child := _make_record("shard", record.world_id, body)
		var allotment: int = cut.get("mass_mg", _boundary(mass_mg, i + 1, count) - allocated)
		var moving := _split_mass(record, child, mass_mg - allocated, allotment)
		child.components = {"medium_profile": profile, "comminution_parent": record.world_id,
			"comminution_root": record.components.get("comminution_root", record.world_id)}
		var extent: Vector3 = cut.get("size_m", Vector3.ONE * size_m * 2.15)
		child.geometry = {"carrier": "Body", "comminution_span_m": extent[extent.max_axis_index()]}
		var body_heat_uJ := _inherit_heat(heat, child, allocated, moving, mass_mg)
		body.mass = moving / 1_000_000.0
		var angle := TAU * i / count
		var spread := tangent * cos(angle) + vertical * sin(angle)
		var offset := (spread * 0.48 + axis * (0.075 if i % 2 == 0 else -0.075)) * span
		centroid += offset * (float(moving) / mass_mg)
		if not cut.is_empty():
			offset = parent.global_basis * cut.offset_local + spread * span * 0.12
		var local_drift := offset.normalized() * 0.65 + spread * 0.15
		separations.append(local_drift)
		drift += local_drift * (float(moving) / mass_mg)
		offsets.append(offset)
		bodies.append(body)
		children.append(child.world_id)
		child_masses.append(moving)
		child_heat_uJ.append(body_heat_uJ)
		allocated += moving
	for i in bodies.size():
		var body := bodies[i]
		var offset := offsets[i] - centroid
		var release_velocity := separations[i] - drift
		# Translate the parent's spin to the new mass centres; symmetric
		# fracture recoil supplies only the explicitly reported extra work.
		var relative := parent.angular_velocity.cross(offset) + release_velocity
		separation_J += 0.5 * body.mass * relative.length_squared()
		body.transform = _world.global_transform.affine_inverse() * Transform3D(parent.global_basis, parent.global_position + offset)
		_world.add_child(body, true)
		preload("res://world_law/capabilities/shard_surface.gd").apply(body)
		body.linear_velocity = parent.linear_velocity + relative
		_track(_book.world(children[i]))
	var event := {"source": record.world_id, "shard_ids": children, "child_masses_mg": child_masses,
		"child_sensible_micro_J": child_heat_uJ, "mass_mg": mass_mg, "position": parent.global_position,
		"velocity": parent.linear_velocity, "relative_kinetic_J": separation_J,
		"partition": "convex_planes" if not partition.is_empty() else "local_hull"}
	_events.append(event)
	_retire(record)
	_publish(record.world_id, _source, "comminution_spall", "structure", event.position, event)
	if spall_committed.has_connections():
		spall_committed.emit(event.duplicate(true))
	return event.duplicate(true)


func _ablate(record: Ledger.WorldRecord, track: Dictionary, mass_mg: int, requested: int,
		velocity: Vector3, work_per_kg: float) -> Dictionary:
	var body := record.engine_binding as RigidBody3D
	var lots: Dictionary = record.content.lot
	var snapshot: Dictionary = record.components.get("thermal", {}).duplicate()
	var holder := _make_record("packet", record.world_id)
	var origin := body.global_position
	var medium := _profile(record, lots)
	var removed := _split_mass(record, holder, mass_mg, requested)
	var temperature: float = snapshot.get("temperature_K", AMBIENT_K)
	var sensible := _inherit_heat(snapshot, holder, 0, removed, mass_mg)
	var relative_work_J := minf(work_per_kg, 0.5 * body.linear_velocity.length_squared()) * removed / 1_000_000.0
	holder.components.merge({"ablation_packet": true, "medium_profile": medium,
		"radial_work_micro_J": roundi(relative_work_J * 1_000_000.0),
		"comminution_root": record.components.get("comminution_root", record.world_id)}, true)
	holder.geometry = {"carrier": "Region", "position": origin}
	var packet := {"holder": holder, "source": record.world_id, "origin": origin, "position": origin,
		"velocity": velocity, "temperature_K": temperature, "medium_profile": medium, "mass_mg": removed,
		"age_s": 0.0, "flight_s": lerpf(MAX_FLIGHT_S, MIN_FLIGHT_S, clampf(velocity.length() / 16.0, 0.0, 1.0))}
	_packets.append(packet)
	_flight_mg += removed
	var remaining := mass_mg - removed
	if remaining == 0:
		_retire(record)
	else:
		body.mass = remaining / 1_000_000.0
		var scale_factor := pow(float(remaining) / track.initial_mg, 1.0 / 3.0)
		_resize(track, scale_factor)
		record.components.comminution_scale = scale_factor
		if not snapshot.is_empty():
			var heat: Dictionary = record.components.thermal
			heat.heat_capacity_J_per_K = float(snapshot.heat_capacity_J_per_K) * remaining / mass_mg
			Thermal.add_sensible(heat, -sensible)
	return {"ablation_mg": removed, "radial_work_J": relative_work_J}


func _split_mass(record: Ledger.WorldRecord, holder: Ledger.WorldRecord, mass_mg: int, requested: int) -> int:
	var removed := 0
	var prefix := 0
	var lots: Dictionary = record.content.lot
	var ids := lots.keys()
	ids.sort()
	for lot in ids:
		var available: int = lots[lot]
		prefix += available
		var boundary := _boundary(requested, prefix, mass_mg)
		var amount := clampi(boundary - removed, maxi(0, requested - removed - (mass_mg - prefix)), mini(available, requested - removed))
		if amount > 0 and _book.split_lot(record.world_id, holder.world_id, lot, amount):
			removed += amount
	return removed


func _resize(track: Dictionary, amount: float) -> void:
	track.scale = amount
	for visual in track.visuals:
		if is_instance_valid(visual):
			var base: Transform3D = track.visuals[visual]
			visual.transform = Transform3D(base.basis.scaled(Vector3.ONE * amount), base.origin * amount)
	if track.collider_scale - amount >= 0.045:
		track.collider_scale = amount
		for collider in track.colliders:
			if is_instance_valid(collider):
				var base: Transform3D = track.colliders[collider]
				collider.transform = Transform3D(base.basis.scaled(Vector3.ONE * amount), base.origin * amount)


func _inherit_heat(thermal: Dictionary, holder: Ledger.WorldRecord, before: int, share: int, total: int) -> int:
	if thermal.is_empty() or share <= 0:
		return 0
	var energy: int = thermal.sensible_micro_J
	var sensible := _boundary(energy, before + share, total) - _boundary(energy, before, total)
	var capacity: float = thermal.heat_capacity_J_per_K * share / total
	var temperature := sensible / (capacity * 1_000_000.0)
	if Thermal.configure(holder, temperature, capacity, thermal.ignition_K):
		Thermal.add_sensible(holder.components.thermal, sensible - int(holder.components.thermal.sensible_micro_J))
		holder.components.thermal.burning = thermal.burning
	return sensible


func _settle_grit(packets: Array[Dictionary]) -> void:
	if packets.is_empty():
		return
	var groups := {}
	for packet in packets:
		var cell := Vector3i((packet.position / 0.45).floor())
		var key := [packet.medium_profile, cell]
		var group: Array = groups.get_or_add(key, [])
		group.append(packet)
	for group: Array in groups.values():
		var merged_mg := 0
		var position := Vector3.ZERO
		var velocity := Vector3.ZERO
		var heat_uJ := 0
		var capacity := 0.0
		for packet: Dictionary in group:
			position += packet.position * packet.mass_mg
			velocity += packet.velocity * packet.mass_mg
			merged_mg += int(packet.mass_mg)
			var heat: Dictionary = packet.holder.components.get("thermal", {})
			heat_uJ += int(heat.get("sensible_micro_J", 0))
			capacity += float(heat.get("heat_capacity_J_per_K", 0.0))
		var at := position / merged_mg
		var speed := velocity / merged_mg
		var profile: String = group[0].medium_profile
		var grit := _nearby_grit(profile, at, speed)
		var body: RigidBody3D
		var previous_mg := 0
		if grit:
			body = grit.engine_binding
			previous_mg = Flow.total_mg(grit.content.lot)
			var thermal: Dictionary = grit.components.get("thermal", {})
			heat_uJ += int(thermal.get("sensible_micro_J", 0))
			capacity += float(thermal.get("heat_capacity_J_per_K", 0.0))
		else:
			var radius := _grit_radius(merged_mg)
			body = _piece(radius, null, _tint(profile), 1)
			# Fine debris collides with terrain and avoids grit-on-grit contact.
			body.collision_layer = 0
			body.collision_mask = 1
			body.mass = merged_mg / 1_000_000.0
			grit = _make_record("grit", group[0].source, body)
			grit.components = {"medium_profile": profile, "comminution_grit": true, "grit_radius_m": radius}
			body.position = _world.to_local(at)
			_world.add_child(body, true)
			preload("res://world_law/capabilities/shard_surface.gd").apply(body)
			_recent_grit.append(grit)
			if _recent_grit.size() > GRIT_RECENT_LIMIT:
				_recent_grit.pop_front()
		for packet: Dictionary in group:
			_book.merge_lots(packet.holder.world_id, grit.world_id)
			packet.holder.components.settled_to = grit.world_id
			packet.holder.components.erase("thermal")
		var combined_mg := previous_mg + merged_mg
		if capacity > 0.0:
			var heat: Dictionary = grit.components.get("thermal", {})
			if heat.is_empty():
				Thermal.configure(grit, heat_uJ / (capacity * 1_000_000.0), capacity)
				heat = grit.components.thermal
			heat.heat_capacity_J_per_K = capacity
			Thermal.add_sensible(heat, heat_uJ - int(heat.sensible_micro_J))
		if previous_mg > 0:
			var radius := _grit_radius(combined_mg)
			var growth := radius / float(grit.components.grit_radius_m)
			body.get_child(0).scale = Vector3.ONE * growth
			body.get_child(1).scale = Vector3.ONE * growth
		body.mass = combined_mg / 1_000_000.0
		body.linear_velocity = (body.linear_velocity * previous_mg + velocity) / combined_mg
		_flight_mg -= merged_mg


func _nearby_grit(profile: String, at: Vector3, speed: Vector3) -> Ledger.WorldRecord:
	var nearest: Ledger.WorldRecord
	var distance_sq := GRIT_NEIGHBOR_M * GRIT_NEIGHBOR_M
	for grit in _recent_grit:
		var body := grit.engine_binding as RigidBody3D
		if grit.components.medium_profile != profile or not is_instance_valid(body) or body.is_queued_for_deletion():
			continue
		var d := at.distance_squared_to(body.global_position)
		if d < distance_sq and speed.distance_squared_to(body.linear_velocity) < 16.0:
			nearest = grit
			distance_sq = d
	return nearest


static func _grit_radius(mg: int) -> float:
	return clampf(pow(mg / 1_000_000.0 / 2600.0, 1.0 / 3.0), 0.027, 0.18)


func _make_record(kind: String, origin: String, body: RigidBody3D = null) -> Ledger.WorldRecord:
	_serial += 1
	var id := "%s/c3/%s/%d" % [_source, kind, _serial]
	while _book.world(id) or _book.effect(id):
		_serial += 1
		id = "%s/c3/%s/%d" % [_source, kind, _serial]
	var holder := _book.create_world(id, origin, body)
	if body:
		body.set_meta("world_id", id)
		body.add_to_group("world_body")
	return holder


func _retire(record: Ledger.WorldRecord) -> void:
	if not record.content.lot.is_empty():
		return
	var body := record.engine_binding as RigidBody3D
	if body.has_method("release_control"):
		body.call("release_control")
	record.engine_binding = null
	for component in ["surface", "water_cell", "thermal"]:
		record.components.erase(component)
	body.collision_layer = 0
	body.collision_mask = 0
	body.freeze = true
	body.hide()
	body.queue_free()


func _partition_box(body: RigidBody3D, mass_mg: int, axis: Vector3, count: int, seed_value: int,
		profile: String) -> Array:
	if not ResourceLoader.exists(PARTITIONER_PATH):
		return []
	var provider: Script = load(PARTITIONER_PATH)
	if not provider or not provider.has_method("partition"):
		return []
	var colliders := body.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1:
		return []
	var collider := colliders[0] as CollisionShape3D
	if not collider.shape is BoxShape3D or not collider.transform.is_equal_approx(Transform3D.IDENTITY):
		return []
	# Reuse the geometry-only port. This cascade remains the sole lot owner.
	return provider.partition(collider.shape.size, mass_mg, Vector3.ZERO,
		body.global_basis.inverse() * axis, count, seed_value, profile)


func _piece(radius: float, source_material: Material, tint: Color, variation: int) -> RigidBody3D:
	var points := PackedVector3Array([
		Vector3(1.0, 0.03, 0.08), Vector3(-0.76, 0.0, -0.02),
		Vector3(0.14, 0.77 + 0.07 * variation, 0.12), Vector3(-0.07, -0.72, 0.05),
		Vector3(-0.08, 0.11, 0.91), Vector3(0.08, -0.15, -0.77 - 0.04 * variation)])
	for i in points.size():
		points[i] *= radius
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [0, 1]:
		for y in [2, 3]:
			for z in [4, 5]:
				var a := points[x]
				var b := points[y]
				var c := points[z]
				if (c - a).cross(b - a).dot(a + b + c) < 0.0:
					var swap := c
					c = b
					b = swap
				var normal := (c - a).cross(b - a).normalized()
				for point in [a, b, c]:
					surface.set_normal(normal)
					surface.set_uv(_box_uv(point, normal))
					surface.set_color(SHARD_COLOR)
					surface.add_vertex(point)
	surface.generate_tangents()
	return _mesh_body(hull, surface.commit(), source_material, tint)


## Select the dominant face plane. Metre-based coordinates keep the texture
## density consistent across shards, with the frame mirrored on opposite faces.
static func _box_uv(point: Vector3, normal: Vector3) -> Vector2:
	match normal.abs().max_axis_index():
		Vector3.AXIS_X: return Vector2(-point.z * signf(normal.x), point.y)
		Vector3.AXIS_Y: return Vector2(point.x, -point.z * signf(normal.y))
		_: return Vector2(point.x * signf(normal.z), point.y)


## Lane 1 supplies the cut geometry. Fill absent shader inputs on a new
## ArrayMesh, preserving the provider's existing UVs, colors and normals.
static func _with_shard_attributes(mesh: ArrayMesh) -> ArrayMesh:
	var required := Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TANGENT
	var needs_attributes := false
	for index in mesh.get_surface_count():
		if (mesh.surface_get_format(index) & required) != required:
			needs_attributes = true
			break
	if not needs_attributes:
		return mesh
	var result := ArrayMesh.new()
	for index in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var primitive := mesh.surface_get_primitive_type(index)
		if arrays[Mesh.ARRAY_TEX_UV] == null:
			var uv := PackedVector2Array()
			uv.resize(vertices.size())
			for i in vertices.size():
				uv[i] = _box_uv(vertices[i], normals[i])
			arrays[Mesh.ARRAY_TEX_UV] = uv
		if arrays[Mesh.ARRAY_COLOR] == null:
			var colors := PackedColorArray()
			colors.resize(vertices.size())
			colors.fill(SHARD_COLOR)
			arrays[Mesh.ARRAY_COLOR] = colors
		if arrays[Mesh.ARRAY_TANGENT] == null and primitive == Mesh.PRIMITIVE_TRIANGLES:
			var surface := SurfaceTool.new()
			surface.create_from_arrays(arrays, primitive)
			surface.generate_tangents()
			arrays[Mesh.ARRAY_TANGENT] = surface.commit_to_arrays()[Mesh.ARRAY_TANGENT]
		result.add_surface_from_arrays(primitive, arrays)
		result.surface_set_material(index, mesh.surface_get_material(index))
	return result


func _mesh_body(shape: ConvexPolygonShape3D, mesh: Mesh, source_material: Material, tint: Color) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.continuous_cd = true
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var material := source_material
	if not material:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = tint
		fallback.roughness = 0.88
		fallback.metallic_specular = 0.14
		material = fallback
	visual.material_override = material
	body.add_child(visual)
	return body


static func _boundary(value: int, prefix: int, total: int) -> int:
	return value if prefix == total else roundi(value * (float(prefix) / total))


func _profile(record: Ledger.WorldRecord, lots: Dictionary) -> String:
	if record.components.has("medium_profile"):
		return record.components.medium_profile
	var ids := lots.keys()
	ids.sort()
	return _book.lot_origin(ids.front()).medium_profile


func _source_material(body: RigidBody3D) -> Material:
	for child in body.find_children("*", "MeshInstance3D", true, false):
		var visual := child as MeshInstance3D
		if visual.mesh and visual.mesh.get_surface_count() > 0:
			var material := visual.get_active_material(0)
			if material:
				return material
	return null


func _tint(profile: String) -> Color:
	match profile:
		"wood": return Color("#4a3525")
		"ice": return Color("#6ea4b5")
		_: return Color("#243135")


func _publish(provider: String, receiver: String, capability: String, channel: String,
		position: Vector3, changes: Dictionary) -> void:
	var receipt := ChannelReceipt.committed("%s/%s/%s" % [_source, capability, provider],
		provider, receiver, capability, channel, {"position": position}, {}, changes)
	_queue.enqueue(receipt)
