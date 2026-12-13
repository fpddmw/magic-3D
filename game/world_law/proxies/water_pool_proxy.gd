extends RigidBody3D
## One finite pool, channel section or hanging sheet with a 2D spatial waterline
## and local ice thickness field h_ice(x,z). Ice nucleates at the free surface and
## thickens downward, strictly capped by local liquid inventory m_water(x,z).
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Brittle = preload("res://world_law/capabilities/brittle_response.gd")
const Partitioner = preload("res://world_law/capabilities/shard_partitioner.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const FUSION_UJ_PER_MG := 334_000
const MELTING_K := 273.15
const Snow = preload("res://world_law/capabilities/snow_field.gd")
const ICE_DENSITY_MG_M3 := 917_000_000.0
const ICE_FLEXURAL_K_N_M2 := 480_000.0
const NUCLEATION_SKIN_M := 0.0015
const BEARING_CONTACTS := 32

var flow: Flow
var record: Ledger.WorldRecord
var _ice_shape: CollisionShape3D
var _primary_box: BoxShape3D
var _footprint: Vector2
var _cut_shape: ConvexPolygonShape3D
var _residual: Array[Dictionary]
var _residual_nodes: Array[Node]
var _residual_mg := 0
var _bearing := {}
var _character_loads := {}
var _pierced := {}
var _fracture_pending := false
var _fracture_serial := 0
var _last_spawned_shards: Array[RigidBody3D] = []
var _ankle_pins: Dictionary = {}
var _wading_exemptions: Dictionary = {}
var _last_flux_locus := Vector3.INF

# 2D spatial subgrid state: idx = iz * _grid_nx + ix
var _grid_nx := 1
var _grid_nz := 1
var _cell_water_mg := PackedInt64Array()
var _cell_ice_mg := PackedInt64Array()
var _cell_cap_mg := PackedInt64Array()
var _cell_bed_y := PackedFloat32Array()
var _cell_dry_mask := PackedByteArray()
var _cell_broken_mask := PackedByteArray()
var _subgrid_spatial_mode := false
var _subgrid_warmed := false
var _last_phase_readout := 0
var _last_surface_velocity := Vector3.ZERO
var _subcell_colliders: Array[CollisionShape3D] = []
var _subcell_boxes: Array[BoxShape3D] = []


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
	var default_nx := clampi(roundi(footprint_m.x / 0.5), 1, 12)
	var default_nz := clampi(roundi(footprint_m.y / 0.5), 1, 12)
	_init_grid_arrays(default_nx, default_nz, capacity_mg)
	record.geometry.merge({"carrier": "Region", "footprint_m": footprint_m,
		"grid_dims": Vector2i(_grid_nx, _grid_nz)}, true)
	record.components.water_cell = {"capacity_mg": capacity_mg, "ice_lots": {}, "outlets": [],
		"grid_dims": Vector2i(_grid_nx, _grid_nz)}
	record.components.medium_profile = "water"
	record.natural_capabilities.append("material_flow")
	set_meta("world_id", id)
	set_meta("mechanical_support", self)
	freeze = true
	_primary_box = BoxShape3D.new()
	_ice_shape = CollisionShape3D.new()
	add_child(_ice_shape)
	_reconcile_subgrid_totals()
	return true


## Explicitly configure the 2D spatial subgrid resolution, optional per-cell capacities
## (e.g. shallow 2mm wet stone shoal vs deep channel), and optional dry-shore mask.
func configure_subgrid(nx: int, nz: int, cell_capacities_mg := PackedInt64Array(),
		dry_mask := PackedByteArray(), cell_bed_offsets := PackedFloat32Array()) -> bool:
	if not record or nx < 1 or nz < 1 or nx > 32 or nz > 32:
		return false
	var count := nx * nz
	if not cell_capacities_mg.is_empty() and cell_capacities_mg.size() != count:
		return false
	if not dry_mask.is_empty() and dry_mask.size() != count:
		return false
	if not cell_bed_offsets.is_empty() and cell_bed_offsets.size() != count:
		return false
	var cap_total: int = record.components.water_cell.capacity_mg
	_init_grid_arrays(nx, nz, cap_total)
	if not dry_mask.is_empty():
		_cell_dry_mask = dry_mask.duplicate()
		_subgrid_spatial_mode = true
	if not cell_bed_offsets.is_empty():
		_cell_bed_y = cell_bed_offsets.duplicate()
		_subgrid_spatial_mode = true
	if not cell_capacities_mg.is_empty():
		_cell_cap_mg = cell_capacities_mg.duplicate()
		var sum_cap := 0
		for i in count:
			if _cell_dry_mask[i] != 0:
				_cell_cap_mg[i] = 0
			sum_cap += _cell_cap_mg[i]
		if sum_cap > 0:
			record.components.water_cell.capacity_mg = sum_cap
		_subgrid_spatial_mode = true
	elif not dry_mask.is_empty():
		_redistribute_default_capacities(cap_total)
	record.geometry.grid_dims = Vector2i(_grid_nx, _grid_nz)
	record.components.water_cell.grid_dims = Vector2i(_grid_nx, _grid_nz)
	_cell_water_mg.fill(0)
	_cell_ice_mg.fill(0)
	_reconcile_subgrid_totals()
	if _subgrid_warmed:
		_rebuild_subcell_nodes()
	if total_ice_mg() > 0:
		refresh_ice()
	return true


## Pre-allocate subcell colliders and meshes ahead of gameplay/casts so runtime
## spatial freezing allocates zero Node/Mesh/Shape3D instances during casts.
func warmup_subgrid() -> void:
	if _subgrid_warmed or not record:
		return
	_rebuild_subcell_nodes()
	_subgrid_warmed = true
	if total_ice_mg() > 0:
		refresh_ice()


func _init_grid_arrays(nx: int, nz: int, capacity_mg: int) -> void:
	_grid_nx = maxi(1, nx)
	_grid_nz = maxi(1, nz)
	var count := _grid_nx * _grid_nz
	_cell_water_mg.resize(count)
	_cell_water_mg.fill(0)
	_cell_ice_mg.resize(count)
	_cell_ice_mg.fill(0)
	_cell_cap_mg.resize(count)
	_cell_bed_y.resize(count)
	_cell_bed_y.fill(0.0)
	_cell_dry_mask.resize(count)
	_cell_dry_mask.fill(0)
	_cell_broken_mask.resize(count)
	_cell_broken_mask.fill(0)
	_redistribute_default_capacities(capacity_mg)


func _redistribute_default_capacities(capacity_mg: int) -> void:
	var count := _grid_nx * _grid_nz
	var wet_indices: Array[int] = []
	for i in count:
		_cell_cap_mg[i] = 0
		if _cell_dry_mask[i] == 0:
			wet_indices.append(i)
	if wet_indices.is_empty():
		return
	var assigned := 0
	for k in wet_indices.size():
		var idx := wet_indices[k]
		var boundary := capacity_mg if k == wet_indices.size() - 1 else roundi(float(capacity_mg) * float(k + 1) / float(wet_indices.size()))
		_cell_cap_mg[idx] = maxi(0, boundary - assigned)
		assigned = boundary


func _rebuild_subcell_nodes() -> void:
	for node in _subcell_colliders:
		if is_instance_valid(node):
			remove_child(node)
			node.free()
	_subcell_colliders.clear()
	_subcell_boxes.clear()
	var count := _grid_nx * _grid_nz
	for i in count:
		var box := BoxShape3D.new()
		box.size = Vector3(0.01, 0.01, 0.01)
		var col := CollisionShape3D.new()
		col.name = "SubIceCol_%d" % i
		col.shape = box
		col.disabled = true
		add_child(col)
		_subcell_boxes.append(box)
		_subcell_colliders.append(col)


func grid_dimensions() -> Vector2i:
	return Vector2i(_grid_nx, _grid_nz)


func cell_area_m2() -> float:
	return (_footprint.x * _footprint.y) / float(maxi(1, _grid_nx * _grid_nz))


func cell_size_xz() -> Vector2:
	return Vector2(_footprint.x / float(_grid_nx), _footprint.y / float(_grid_nz))


func cell_center_local(ix: int, iz: int) -> Vector2:
	var step := cell_size_xz()
	return Vector2(-_footprint.x * 0.5 + (float(ix) + 0.5) * step.x,
		-_footprint.y * 0.5 + (float(iz) + 0.5) * step.y)


func world_to_cell(world_pos: Vector3) -> Vector2i:
	var local := to_local(world_pos)
	var u := (local.x + _footprint.x * 0.5) / maxf(1.0e-5, _footprint.x)
	var v := (local.z + _footprint.y * 0.5) / maxf(1.0e-5, _footprint.y)
	if u < -0.05 or u > 1.05 or v < -0.05 or v > 1.05:
		return Vector2i(-1, -1)
	return Vector2i(clampi(int(floorf(u * _grid_nx)), 0, _grid_nx - 1),
		clampi(clampi(int(floorf(v * _grid_nz)), 0, _grid_nz - 1), 0, _grid_nz - 1))


func total_liquid_mg() -> int:
	if not record or not flow:
		return 0
	var sum := 0
	for lot: String in record.content.lot:
		sum += flow.liquid_mg(record, lot)
	return sum


func total_ice_mg() -> int:
	if not record or not record.components.has("water_cell"):
		return 0
	return Flow.total_mg(record.components.water_cell.ice_lots)


func _sum_array(arr: PackedInt64Array) -> int:
	var total := 0
	for v in arr:
		total += v
	return total


## Keep the 2D subgrid sums strictly equal (0 mg error) to WorldRecord lots.
func _reconcile_subgrid_totals() -> void:
	if not record or _cell_water_mg.is_empty():
		return
	var target_liquid := total_liquid_mg()
	var target_ice := total_ice_mg()
	var count := _grid_nx * _grid_nz
	for i in count:
		if _cell_dry_mask[i] != 0:
			_cell_water_mg[i] = 0
			_cell_ice_mg[i] = 0
	var cur_liquid := _sum_array(_cell_water_mg)
	if cur_liquid != target_liquid:
		_adjust_grid_array(_cell_water_mg, target_liquid - cur_liquid, true)
	var cur_ice := _sum_array(_cell_ice_mg)
	if cur_ice != target_ice:
		_adjust_grid_array(_cell_ice_mg, target_ice - cur_ice, false)


func _adjust_grid_array(arr: PackedInt64Array, delta: int, respect_cap: bool) -> void:
	var count := _grid_nx * _grid_nz
	if delta > 0:
		var remaining := delta
		for pass_idx in 2:
			if remaining <= 0:
				break
			var eligible: Array[int] = []
			for i in count:
				if _cell_dry_mask[i] != 0:
					continue
				if not respect_cap and _cell_broken_mask[i] != 0 and pass_idx == 0:
					continue
				if respect_cap and pass_idx == 0:
					var room := _cell_cap_mg[i] - (_cell_water_mg[i] + _cell_ice_mg[i])
					if room <= 0:
						continue
				eligible.append(i)
			if eligible.is_empty():
				continue
			for k in eligible.size():
				if remaining <= 0:
					break
				var idx := eligible[k]
				@warning_ignore("integer_division")
				var share := maxi(1, remaining / (eligible.size() - k))
				if respect_cap and pass_idx == 0:
					var room := maxi(0, _cell_cap_mg[idx] - (_cell_water_mg[idx] + _cell_ice_mg[idx]))
					share = mini(share, room)
				share = mini(share, remaining)
				arr[idx] += share
				remaining -= share
	elif delta < 0:
		var to_remove := -delta
		var non_empty: Array[int] = []
		for i in count:
			if arr[i] > 0:
				non_empty.append(i)
		for k in non_empty.size():
			if to_remove <= 0:
				break
			var idx := non_empty[k]
			@warning_ignore("integer_division")
			var take := mini(arr[idx], maxi(1, to_remove / (non_empty.size() - k)))
			arr[idx] -= take
			to_remove -= take
		if to_remove > 0:
			for i in count:
				if to_remove <= 0:
					break
				var take := mini(arr[i], to_remove)
				arr[i] -= take
				to_remove -= take


## Called by WorldLedger.commit_advected_gather when liquid water is drawn out of this pool.
func on_advected_water_deducted(_deducted_mg: int) -> void:
	_reconcile_subgrid_totals()
	if flow and record:
		flow.refresh_profile(record)
	if total_ice_mg() > 0:
		refresh_ice()


func ice_thickness_m(ix: int, iz: int) -> float:
	if ix < 0 or ix >= _grid_nx or iz < 0 or iz >= _grid_nz:
		return 0.0
	var idx := iz * _grid_nx + ix
	if _cell_dry_mask[idx] != 0 or _cell_ice_mg[idx] <= 0:
		return 0.0
	return float(_cell_ice_mg[idx]) / (_ice_density() * cell_area_m2())


func water_depth_m(ix: int, iz: int) -> float:
	if ix < 0 or ix >= _grid_nx or iz < 0 or iz >= _grid_nz:
		return 0.0
	var idx := iz * _grid_nx + ix
	if _cell_dry_mask[idx] != 0 or _cell_water_mg[idx] <= 0:
		return 0.0
	return float(_cell_water_mg[idx]) / (ICE_DENSITY_MG_M3 * cell_area_m2())


func waterline_y_local(ix := -1, iz := -1) -> float:
	_reconcile_subgrid_totals()
	return _reconciled_waterline(ix, iz)


## Valid only within one already reconciled, non-mutating traversal.
func _reconciled_waterline(ix := -1, iz := -1) -> float:
	if ix >= 0 and ix < _grid_nx and iz >= 0 and iz < _grid_nz:
		var idx := iz * _grid_nx + ix
		if _cell_dry_mask[idx] != 0:
			return _cell_bed_y[idx]
		return _cell_bed_y[idx] + (float(_cell_water_mg[idx]) / ICE_DENSITY_MG_M3 + float(_cell_ice_mg[idx]) / _ice_density()) / cell_area_m2()
	var wet_area := 0.0
	var water_mg := 0
	var ice_mg := 0
	var area := cell_area_m2()
	for i in _grid_nx * _grid_nz:
		if _cell_dry_mask[i] == 0:
			wet_area += area
			water_mg += _cell_water_mg[i]
			ice_mg += _cell_ice_mg[i]
	if wet_area <= 0.0:
		return 0.0
	return (float(water_mg) / ICE_DENSITY_MG_M3 + float(ice_mg) / _ice_density()) / wet_area


## Keep the world waterline horizontal even when the footprint is yawed.
func nearest_liquid_surface_point(world_target: Vector3) -> Vector3:
	var frame := global_transform if is_inside_tree() else transform
	var local := frame.affine_inverse() * world_target
	var half := _footprint * 0.5
	var y := frame.origin.y + waterline_y_local()
	var nearest := frame * Vector3(clampf(local.x, -half.x, half.x), 0.0,
		clampf(local.z, -half.y, half.y))
	nearest.y = y
	if not _subgrid_spatial_mode:
		return nearest

	var half_cell := cell_size_xz() * 0.5
	# Inset a shared cell edge so world_to_cell cannot round it into a dry neighbor.
	var inset := Vector2(minf(half_cell.x, 0.00001), minf(half_cell.y, 0.00001))
	var best_dist := INF
	for iz in _grid_nz:
		for ix in _grid_nx:
			var idx := iz * _grid_nx + ix
			if _cell_dry_mask[idx] != 0 or _cell_water_mg[idx] <= 0:
				continue
			var center := cell_center_local(ix, iz)
			var lo := center - half_cell + inset
			var hi := center + half_cell - inset
			var candidate := frame * Vector3(clampf(local.x, lo.x, hi.x), 0.0, clampf(local.z, lo.y, hi.y))
			candidate.y = y
			var dist := candidate.distance_squared_to(world_target)
			if dist < best_dist:
				nearest = candidate
				best_dist = dist
	return nearest


func _readout_bus() -> Object:
	var parent := get_parent()
	return parent.readout_bus if is_instance_valid(parent) and "readout_bus" in parent else null


func publish_suction(world_point: Vector3, drawn_mg: int, dt: float) -> void:
	var bus := _readout_bus()
	if not is_instance_valid(bus) or drawn_mg <= 0 or dt <= 0.0:
		return
	bus.publish(&"flow_transfer", {
		"world_id": record.world_id, "medium": "water", "transferred_mg": drawn_mg,
		"suction_sinks": [{"world_pt": world_point, "flux_mg_s": float(drawn_mg) / dt, "dt_s": dt}],
	})


func _publish_surface_motion(transfers: Dictionary, dt: float) -> void:
	var bus := _readout_bus()
	if not is_instance_valid(bus) or record.components.water_cell.get("partitioned_section", false):
		return
	var moved_mg := int(transfers.get("moved_mg", 0))
	var velocity := Vector3.ZERO
	if moved_mg > 0:
		var cross_section := _footprint.x * waterline_y_local()
		velocity = transfers.direction.normalized() * float(moved_mg) / maxf(dt * cross_section * ICE_DENSITY_MG_M3, 1.0)
	var impacts: Array[Dictionary] = []
	if total_liquid_mg() > 0:
		for candidate in get_tree().get_nodes_in_group("world_body"):
			var body := candidate as RigidBody3D
			if not is_instance_valid(body) or body == self or body.freeze:
				continue
			var speed := body.linear_velocity.length()
			if speed <= 0.45:
				continue
			var point := body.global_position
			var cell := world_to_cell(point)
			if cell.x < 0 or water_depth_m(cell.x, cell.y) <= 0.0025 or ice_thickness_m(cell.x, cell.y) >= 0.025:
				continue
			if absf(point.y - global_position.y - waterline_y_local(cell.x, cell.y)) <= 0.32:
				impacts.append({"position": point, "speed_m_s": speed})
	if not impacts.is_empty() or velocity != _last_surface_velocity:
		_last_surface_velocity = velocity
		bus.publish(&"flow_transfer", {"world_id": record.world_id, "medium": "water",
			"transferred_mg": moved_mg, "surface_velocity": velocity, "surface_impacts": impacts})


func publish_phase_readout() -> void:
	var bus := _readout_bus()
	if not is_instance_valid(bus) or record.components.water_cell.get("partitioned_section", false):
		return
	var signature := hash([_cell_water_mg, _cell_ice_mg, _cell_dry_mask, _cell_broken_mask, global_position])
	if signature == _last_phase_readout:
		return
	_last_phase_readout = signature
	bus.publish(&"phase_fraction", phase_field_snapshot())


func phase_event_snapshot() -> Dictionary:
	var event := phase_field_snapshot()
	event.mode = event.get("mode", "pool_phase")
	return event


func _fracture_geometry(shards: Array[Dictionary], ids: Array[String]) -> Dictionary:
	var geometry := {}
	for i in shards.size():
		var arrays: Array = shards[i].mesh.surface_get_arrays(0)
		var tags := PackedInt32Array()
		for color: Color in arrays[Mesh.ARRAY_COLOR]:
			tags.append(int(color.r < 0.5))
		geometry[ids[i]] = {"vertices": arrays[Mesh.ARRAY_VERTEX], "tags": Array(tags)}
	return geometry


func _publish_fracture_readout(site: Dictionary, released: int, remaining: int, geometry: Dictionary) -> void:
	var bus := _readout_bus()
	if not is_instance_valid(bus):
		return
	var mounts := {}
	for shard: RigidBody3D in _last_spawned_shards:
		mounts[String(shard.get_meta("world_id"))] = shard.get_instance_id()
	bus.publish(&"structural_detach", {
		"event_id": "%s/ice_break/%d" % [record.world_id, _fracture_serial],
		"world_id": record.world_id, "tier": "crystalline_ice",
		"position": site.position, "normal": site.normal, "size_m": _footprint.length(),
		"weakening_factor": 1.0, "medium_profile": "ice", "fracture_mode": site.fracture_mode,
		"released_mass_mg": released, "retained_mass_mg": remaining,
		"shard_ids": mounts.keys(), "shard_mounts": mounts, "shard_geometry": geometry, "pool_partition": true,
	})
	publish_phase_readout()


func ice_thickness_at_world(world_pos: Vector3) -> float:
	_reconcile_subgrid_totals()
	var cell_ij := world_to_cell(world_pos)
	if cell_ij.x < 0:
		return 0.0
	return ice_thickness_m(cell_ij.x, cell_ij.y)


func local_failure_load_N(ix: int, iz: int) -> float:
	var h := ice_thickness_m(ix, iz)
	return ICE_FLEXURAL_K_N_M2 * h * h


func local_failure_load_at_world(world_pos: Vector3) -> float:
	var h := ice_thickness_at_world(world_pos)
	return ICE_FLEXURAL_K_N_M2 * h * h


func subcell_state(ix: int, iz: int) -> Dictionary:
	_reconcile_subgrid_totals()
	if ix < 0 or ix >= _grid_nx or iz < 0 or iz >= _grid_nz:
		return {}
	var idx := iz * _grid_nx + ix
	var h_ice := ice_thickness_m(ix, iz)
	var y_top := waterline_y_local(ix, iz)
	return {
		"ix": ix, "iz": iz,
		"dry": _cell_dry_mask[idx] != 0,
		"broken": _cell_broken_mask[idx] != 0,
		"water_mg": _cell_water_mg[idx],
		"ice_mg": _cell_ice_mg[idx],
		"capacity_mg": _cell_cap_mg[idx],
		"h_ice_m": h_ice,
		"h_water_m": water_depth_m(ix, iz),
		"y_top_local_m": y_top,
		"y_bottom_local_m": y_top - h_ice,
		"failure_load_N": ICE_FLEXURAL_K_N_M2 * h_ice * h_ice,
	}


func _ice_density() -> float:
	return Snow.density(float(record.components.get("porosity_air", 0.0)))


func phase_field_snapshot() -> Dictionary:
	_reconcile_subgrid_totals()
	var h_field: Array[float] = []
	var water_field: Array[float] = []
	var max_h := 0.0
	var sum_h := 0.0
	var wet_cells := 0
	var capped_cells := 0
	for iz in _grid_nz:
		for ix in _grid_nx:
			var idx := iz * _grid_nx + ix
			var h := ice_thickness_m(ix, iz)
			h_field.append(h)
			water_field.append(water_depth_m(ix, iz))
			if _cell_dry_mask[idx] == 0:
				wet_cells += 1
				sum_h += h
				max_h = maxf(max_h, h)
				if _cell_ice_mg[idx] > 0 and _cell_water_mg[idx] == 0:
					capped_cells += 1
	var tot_ice := total_ice_mg()
	var tot_all := tot_ice + total_liquid_mg()
	var mean_h := sum_h / float(maxi(1, wet_cells))
	var waterline := _reconciled_waterline()
	var cap_depth := float(maxi(1, int(record.components.water_cell.capacity_mg))) / (ICE_DENSITY_MG_M3 * _footprint.x * _footprint.y)
	var snap_dict := {
		"world_id": record.world_id,
		"world_generation": flow.ledger.current_world_generation(record.world_id),
		"ice_mass_mg": tot_ice,
		"porosity_air": float(record.components.get("porosity_air", 0.0)),
		"total_mass_mg": tot_all,
		"fraction": clampf(float(tot_ice) / float(maxi(1, tot_all)), 0.0, 1.0),
		"bed": global_position,
		"footprint": Vector3(_footprint.x, maxf(0.001, cap_depth), _footprint.y),
		"waterline_y": global_position.y + waterline,
		"grid_dims": Vector2i(_grid_nx, _grid_nz),
		"h_ice_field": h_field,
		"h_water_field": water_field,
		"dry_cells": Array(_cell_dry_mask),
		"broken_cells": Array(_cell_broken_mask),
		"subgrid_spatial": _subgrid_spatial_mode,
		"max_h_ice_m": max_h,
		"mean_h_ice_m": mean_h,
		"capped_cells": capped_cells,
		"bearing_capacity_N": float(record.components.get("structure", {}).get("failure_load_N", 0.0)),
	}
	if record.components.water_cell.get("partitioned_section", false):
		var capacity := int(record.components.water_cell.capacity_mg)
		snap_dict.mode = "partition_melt"
		snap_dict.body_mount = get_instance_id()
		snap_dict.partition_mass_fraction = clampf(float(tot_ice) / float(capacity), 0.0, 1.0)
	if _last_flux_locus.is_finite():
		snap_dict["locus"] = _last_flux_locus
	return snap_dict


## Source-agnostic heat extraction (-DeltaQ -> in_situ_transform liquid to ice).
## Works identically for active casts, castless passive frost auras, terrain cold
## springs, and anomalous cold snaps. Strictly capped by m_water(x,z) per subcell.
func apply_cooling_flux(cooling_micro_J: int, account_id: String, operation: String,
		locus_world := Vector3.INF, contact_radius_m := INF, diagnostic: Dictionary = {}, porosity_air := 0.0) -> Dictionary:
	diagnostic.clear()
	if cooling_micro_J <= 0 or operation.is_empty():
		return {"status": "invalid_request", "frozen_delta_mg": 0, "spent_micro_J": 0}
	if not record or not flow:
		diagnostic.reason = "missing_water_cell"
		return {"status": "missing_source", "frozen_delta_mg": 0, "spent_micro_J": 0}
	var account := flow.ledger.account(account_id)
	if not account or account.unit != "thermal_J":
		diagnostic.reason = "missing_heat_sink"
		return {"status": "missing_source", "frozen_delta_mg": 0, "spent_micro_J": 0}
	if not account.transaction(operation).is_empty():
		return {"status": "already_settled", "frozen_delta_mg": 0, "spent_micro_J": 0}

	_reconcile_subgrid_totals()
	var is_detached := bool(record.components.water_cell.get("partitioned_section", false))
	var pre_water_h := PackedFloat32Array()
	if not is_detached and _grid_nx * _grid_nz > 0:
		pre_water_h.resize(_grid_nx * _grid_nz)
		for i_cell in _grid_nx * _grid_nz:
			@warning_ignore("integer_division")
			var ix_pre := i_cell % _grid_nx
			@warning_ignore("integer_division")
			var iz_pre := i_cell / _grid_nx
			pre_water_h[i_cell] = water_depth_m(ix_pre, iz_pre)
	var budget := mini(cooling_micro_J, account.available_micro)
	var sensible := 0
	var thermal: Dictionary = record.components.get("thermal", {})
	if not thermal.is_empty():
		var eq_energy := MELTING_K * float(thermal.heat_capacity_J_per_K) * 1_000_000.0
		if eq_energy >= float(Thermal.MAX_MICRO_J):
			return {"status": "capacity_exceeded", "frozen_delta_mg": 0, "spent_micro_J": 0}
		var to_boundary := roundi(eq_energy) - int(thermal.sensible_micro_J)
		sensible = mini(0, to_boundary)
		if absi(sensible) > budget:
			# Spend available budget on sensible cooling toward 273.15 K before nucleation.
			if not account.spend(operation, "thermal_J", budget):
				return {"status": "capacity_exceeded", "frozen_delta_mg": 0, "spent_micro_J": 0}
			Thermal.add_sensible(thermal, -budget)
			return {"status": "sensible_cooled", "frozen_delta_mg": 0, "spent_micro_J": budget}

	var latent_budget_uJ := budget - absi(sensible)
	@warning_ignore("integer_division")
	var max_funded_mg := latent_budget_uJ / FUSION_UJ_PER_MG
	if max_funded_mg <= 0 and sensible == 0:
		return {"status": "insufficient_flux_for_mg", "frozen_delta_mg": 0, "spent_micro_J": 0}

	var localized := locus_world.is_finite() and is_finite(contact_radius_m)
	if locus_world.is_finite():
		_last_flux_locus = locus_world
	if localized and not is_detached and not is_instance_valid(_cut_shape):
		_subgrid_spatial_mode = true
	var area := cell_area_m2()
	var skin_mg := maxi(1, roundi(0.015 * ICE_DENSITY_MG_M3 * area))
	var reachable := _connected_cooling_cells(locus_world, contact_radius_m, localized, PackedInt64Array(), skin_mg)
	if reachable.is_empty():
		var any_ice := total_ice_mg() > 0
		diagnostic.reason = "stock_exhausted" if any_ice else "dry_shore"
		return {"status": "stock_capped" if any_ice else "dry_shore", "frozen_delta_mg": 0, "spent_micro_J": 0}

	# Distribute funded_mg across reachable connected wet subcells with exact local cap m_water(x,z).
	var remaining_mg := mini(max_funded_mg, total_liquid_mg())
	var cell_deltas := PackedInt64Array()
	cell_deltas.resize(_grid_nx * _grid_nz)
	cell_deltas.fill(0)

	# Iterative wavefront pass: as seed cells form a finite ice skin (>= 1.5 cm), cold conducts
	# outward across connected wet cells in the same flux step while strictly stopping at dry banks.
	for wave in _grid_nx + _grid_nz + 2:
		if remaining_mg <= 0:
			break
		if wave > 0:
			reachable = _connected_cooling_cells(locus_world, contact_radius_m, localized, cell_deltas, skin_mg)
		var active_targets: Array[Dictionary] = []
		var weight_sum := 0.0
		for item: Dictionary in reachable:
			var idx: int = item.idx
			var avail := _cell_water_mg[idx] - cell_deltas[idx]
			if avail > 0:
				active_targets.append(item)
				weight_sum += float(item.weight)
		if active_targets.is_empty() or weight_sum <= 0.0:
			break
		var progressed := 0
		var used_weight := 0.0
		for k in active_targets.size():
			if remaining_mg <= 0:
				break
			var item := active_targets[k]
			var idx: int = item.idx
			var avail := _cell_water_mg[idx] - cell_deltas[idx]
			var w: float = item.weight
			var rem_weight := maxf(1.0e-6, weight_sum - used_weight)
			var share := remaining_mg if k == active_targets.size() - 1 else maxi(1, roundi(float(remaining_mg) * (w / rem_weight)))
			var take := mini(avail, mini(remaining_mg, share))
			if take > 0:
				cell_deltas[idx] += take
				remaining_mg -= take
				progressed += take
			used_weight += w
		if progressed <= 0:
			break

	var total_delta_mg := _sum_array(cell_deltas)
	if total_delta_mg <= 0 and sensible == 0:
		diagnostic.reason = "stock_exhausted"
		return {"status": "stock_capped", "frozen_delta_mg": 0, "spent_micro_J": 0}

	var latent_uJ := total_delta_mg * FUSION_UJ_PER_MG
	var cost_uJ := latent_uJ + absi(sensible)
	if not account.spend(operation, "thermal_J", cost_uJ):
		return {"status": "capacity_exceeded", "frozen_delta_mg": 0, "spent_micro_J": 0}

	if sensible != 0:
		Thermal.add_sensible(thermal, sensible)

	# Commit exact mg to ledger ice_lots and subgrid cells.
	if total_delta_mg > 0:
		var existing_mg := total_ice_mg()
		record.components.porosity_air = Snow.mixed_porosity(existing_mg,
			float(record.components.get("porosity_air", 0.0)), total_delta_mg, porosity_air)
	var to_earmark := total_delta_mg
	var lot_keys: Array = record.content.lot.keys()
	lot_keys.sort()
	var frozen_lots: Dictionary = record.components.water_cell.ice_lots
	var lot_deltas := {}
	for lot: String in lot_keys:
		if to_earmark <= 0:
			break
		var liq := flow.liquid_mg(record, lot)
		var take := mini(to_earmark, liq)
		if take > 0:
			frozen_lots[lot] = int(frozen_lots.get(lot, 0)) + take
			lot_deltas[lot] = take
			to_earmark -= take

	for idx in cell_deltas.size():
		if cell_deltas[idx] > 0:
			_cell_water_mg[idx] -= cell_deltas[idx]
			_cell_ice_mg[idx] += cell_deltas[idx]
			_cell_broken_mask[idx] = 0

	refresh_ice()
	if not is_detached:
		_refresh_wading_exclusions(pre_water_h)
		_refresh_wading_ankle_pins(pre_water_h)
		_sync_ankle_pins(0.0)
	var snap := phase_field_snapshot()
	flow.publish(account_id, record.world_id, "phase_change", "thermal",
		{"region_key": record.world_id, "position": locus_world if locus_world.is_finite() else global_position},
		{"operation": operation, "lots": lot_deltas, "mass_mg": total_delta_mg, "provenance_mode": "in_situ_transform"},
		{"medium_profile": record.components.medium_profile, "ice_delta_mg": total_delta_mg,
			"sensible_micro_J": sensible, "latent_micro_J": -latent_uJ,
			"max_h_ice_m": snap.max_h_ice_m, "mean_h_ice_m": snap.mean_h_ice_m,
			"waterline_y": snap.waterline_y, "capped_cells": snap.capped_cells}, account_id)
	return {
		"status": "committed",
		"frozen_delta_mg": total_delta_mg,
		"spent_micro_J": cost_uJ,
		"stock_capped": total_liquid_mg() == 0,
		"snapshot": snap,
	}


## Source-agnostic warming/melting flux (+DeltaQ -> ice to liquid water, 0 mg error).
func apply_warming_flux(warming_micro_J: int, account_id: String, operation: String,
		locus_world := Vector3.INF, contact_radius_m := INF, diagnostic: Dictionary = {}) -> Dictionary:
	diagnostic.clear()
	if warming_micro_J <= 0 or operation.is_empty():
		return {"status": "invalid_request", "melted_delta_mg": 0, "spent_micro_J": 0}
	if not record or not flow:
		return {"status": "missing_source", "melted_delta_mg": 0, "spent_micro_J": 0}
	var account := flow.ledger.account(account_id)
	if not account or account.unit != "thermal_J":
		return {"status": "missing_source", "melted_delta_mg": 0, "spent_micro_J": 0}
	if not account.transaction(operation).is_empty():
		return {"status": "already_settled", "melted_delta_mg": 0, "spent_micro_J": 0}
	_reconcile_subgrid_totals()
	if total_ice_mg() <= 0:
		return {"status": "no_ice", "melted_delta_mg": 0, "spent_micro_J": 0}
	var budget := mini(warming_micro_J, account.available_micro)
	@warning_ignore("integer_division")
	var max_melt_mg := mini(total_ice_mg(), budget / FUSION_UJ_PER_MG)
	if max_melt_mg <= 0:
		return {"status": "insufficient_flux_for_mg", "melted_delta_mg": 0, "spent_micro_J": 0}
	var localized := locus_world.is_finite() and is_finite(contact_radius_m)
	if locus_world.is_finite():
		_last_flux_locus = locus_world
	var is_detached := bool(record.components.water_cell.get("partitioned_section", false))
	if localized and not is_detached and not is_instance_valid(_cut_shape):
		_subgrid_spatial_mode = true
	var local_locus := to_local(locus_world) if localized else Vector3.ZERO
	var candidates: Array[Dictionary] = []
	var w_sum := 0.0
	var half_c := cell_size_xz() * 0.5
	var locus_xz := Vector2(local_locus.x, local_locus.z)
	for iz in _grid_nz:
		for ix in _grid_nx:
			var idx := iz * _grid_nx + ix
			if _cell_ice_mg[idx] <= 0:
				continue
			var c_pos := cell_center_local(ix, iz)
			var clamped_xz := Vector2(
				clampf(locus_xz.x, c_pos.x - half_c.x, c_pos.x + half_c.x),
				clampf(locus_xz.y, c_pos.y - half_c.y, c_pos.y + half_c.y)
			)
			if localized and clamped_xz.distance_to(locus_xz) > contact_radius_m:
				continue
			var center_dist := c_pos.distance_to(locus_xz)
			var w := 1.0 / ((1.0 + center_dist * 2.5) * (1.0 + center_dist * 2.5)) if localized else 1.0
			candidates.append({"idx": idx, "weight": w})
			w_sum += w
	if candidates.is_empty():
		return {"status": "out_of_reach", "melted_delta_mg": 0, "spent_micro_J": 0}
	var remaining := max_melt_mg
	var cell_deltas := PackedInt64Array()
	cell_deltas.resize(_grid_nx * _grid_nz)
	cell_deltas.fill(0)
	for _pass in 6:
		if remaining <= 0:
			break
		var active_w_sum := 0.0
		for entry: Dictionary in candidates:
			var c_idx := int(entry.idx)
			if _cell_ice_mg[c_idx] - cell_deltas[c_idx] > 0:
				active_w_sum += float(entry.weight)
		if active_w_sum <= 0.0:
			break
		var used_w := 0.0
		var pass_melted := 0
		for k in candidates.size():
			if remaining <= 0:
				break
			var idx: int = candidates[k].idx
			var avail_cell: int = _cell_ice_mg[idx] - cell_deltas[idx]
			if avail_cell <= 0:
				continue
			var w: float = candidates[k].weight
			var denom := maxf(1.0e-6, active_w_sum - used_w)
			var share := remaining if w >= denom - 1e-6 else maxi(1, roundi(float(remaining) * (w / denom)))
			var take := mini(avail_cell, mini(remaining, share))
			cell_deltas[idx] += take
			remaining -= take
			pass_melted += take
			used_w += w
		if pass_melted <= 0:
			break
	var melted_mg := _sum_array(cell_deltas)
	if melted_mg <= 0:
		return {"status": "no_ice", "melted_delta_mg": 0, "spent_micro_J": 0}
	var cost_uJ := melted_mg * FUSION_UJ_PER_MG
	if not account.spend(operation, "thermal_J", cost_uJ):
		return {"status": "capacity_exceeded", "melted_delta_mg": 0, "spent_micro_J": 0}
	var frozen_lots: Dictionary = record.components.water_cell.ice_lots
	var lot_keys := frozen_lots.keys()
	lot_keys.sort()
	var left := melted_mg
	for lot: String in lot_keys:
		if left <= 0:
			break
		var take := mini(left, int(frozen_lots[lot]))
		frozen_lots[lot] = int(frozen_lots[lot]) - take
		if frozen_lots[lot] <= 0:
			frozen_lots.erase(lot)
		left -= take
	for idx in cell_deltas.size():
		if cell_deltas[idx] > 0:
			_cell_ice_mg[idx] -= cell_deltas[idx]
			_cell_water_mg[idx] += cell_deltas[idx]
	refresh_ice()
	var writeback := {}
	if is_detached:
		writeback = _writeback_detached_meltwater()
		if total_ice_mg() > 0:
			freeze = false
	else:
		_sync_ankle_pins(0.0)
	var snap := phase_field_snapshot()
	flow.publish(account_id, record.world_id, "phase_change", "thermal",
		{"region_key": record.world_id, "position": locus_world if localized else global_position},
		{"operation": operation, "mass_mg": melted_mg, "provenance_mode": "in_situ_transform"},
		{"medium_profile": record.components.medium_profile, "ice_delta_mg": -melted_mg,
			"sensible_micro_J": 0, "latent_micro_J": cost_uJ,
			"max_h_ice_m": snap.max_h_ice_m, "mean_h_ice_m": snap.mean_h_ice_m}, account_id)
	return {"status": "committed", "melted_delta_mg": melted_mg, "spent_micro_J": cost_uJ,
		"snapshot": snap, "writeback": writeback}


func _writeback_detached_meltwater() -> Dictionary:
	if not record or not flow:
		return {}
	var liquid_shares := {}
	var liquid_total := 0
	for lot: String in record.content.lot:
		var liq := flow.liquid_mg(record, lot)
		if liq > 0:
			liquid_shares[lot] = liq
			liquid_total += liq
	if liquid_total <= 0:
		return {}
	var target_pool: Node3D = null
	var hit_body: PhysicsBody3D = null
	var hit_pos := global_position
	var here := global_position
	for rec: Ledger.WorldRecord in flow.ledger.bound_worlds():
		var b := rec.engine_binding
		if not is_instance_valid(b) or b == self or not (b.get_script() == get_script()):
			continue
		if bool(rec.components.get("water_cell", {}).get("partitioned_section", false)):
			continue
		var fp: Vector2 = rec.geometry.get("footprint_m", Vector2.ZERO)
		var local_p: Vector3 = b.to_local(here)
		if fp != Vector2.ZERO and absf(local_p.x) <= fp.x * 0.5 and absf(local_p.z) <= fp.y * 0.5:
			target_pool = b
			break
	if not target_pool and is_inside_tree() and get_world_3d() != null:
		var exclude: Array[RID] = [get_rid()]
		var space := get_world_3d().direct_space_state
		for _step in 6:
			var query := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 0.35, here + Vector3.DOWN * 8.0)
			query.exclude = exclude
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			var col := hit.collider as PhysicsBody3D
			if is_instance_valid(col) and col.get_script() == get_script():
				var col_rec := flow.ledger.record_for_body(col)
				if col_rec and bool(col_rec.components.get("water_cell", {}).get("partitioned_section", false)):
					exclude.append(hit.rid)
					continue
				target_pool = col
				hit_pos = hit.position
				break
			if is_instance_valid(col) and col is StaticBody3D:
				hit_body = col
				hit_pos = hit.position
				break
			if is_instance_valid(col):
				exclude.append(hit.rid)
			else:
				break
	var dest_rec: Ledger.WorldRecord = null
	var as_film := false
	if is_instance_valid(target_pool) and target_pool.get("record") != null:
		dest_rec = target_pool.record
	else:
		if is_instance_valid(hit_body):
			dest_rec = flow.ledger.record_for_body(hit_body)
			if not dest_rec:
				var sid := ChannelReceipt.body_id(hit_body)
				if sid.is_empty() or flow.ledger.world(sid) != null:
					sid = "shore_surface/%d" % hit_body.get_instance_id()
				dest_rec = flow.ledger.world(sid)
				if not dest_rec:
					dest_rec = flow.ledger.create_world(sid, "courtyard_floor", hit_body)
			as_film = true
		if not dest_rec:
			var best_d := INF
			for rec: Ledger.WorldRecord in flow.ledger.bound_worlds():
				if rec == record or not is_instance_valid(rec.engine_binding):
					continue
				if rec.components.has("surface") or (rec.engine_binding.get_script() == get_script() and not bool(rec.components.get("water_cell", {}).get("partitioned_section", false))):
					var d := here.distance_to(rec.engine_binding.global_position)
					if d < best_d:
						best_d = d
						dest_rec = rec
						as_film = rec.components.has("surface") and not rec.components.has("water_cell")
	var out := {"dest_id": "", "moved_mg": 0, "as_film": as_film}
	if dest_rec:
		var moved := {}
		var moved_total := 0
		for lot: String in liquid_shares:
			var share_mg := int(liquid_shares[lot])
			if share_mg > 0 and flow.ledger.split_lot(record.world_id, dest_rec.world_id, lot, share_mg):
				moved[lot] = share_mg
				moved_total += share_mg
		out.dest_id = dest_rec.world_id
		out.moved_mg = moved_total
		if moved_total > 0:
			if as_film or not dest_rec.components.has("water_cell"):
				var needed := Flow.wet_mass_mg(dest_rec) + moved_total
				Flow.set_film_capacity(dest_rec, maxi(int(dest_rec.components.get("surface", {}).get("film_capacity_mg", 0)), needed))
				Flow.adjust_film(dest_rec, moved, 1)
				flow.publish(record.world_id, dest_rec.world_id, "melt_wet_film", "material",
					{"position": hit_pos}, {"lots": moved}, {"wet_delta_mg": moved_total})
			else:
				var cell_dict: Dictionary = dest_rec.components.water_cell
				cell_dict.capacity_mg = maxi(int(cell_dict.capacity_mg), Flow.total_mg(dest_rec.content.lot))
				if is_instance_valid(dest_rec.engine_binding) and dest_rec.engine_binding.has_method("on_advected_water_deducted"):
					dest_rec.engine_binding.on_advected_water_deducted(-moved_total)
				flow.publish(record.world_id, dest_rec.world_id, "melt_runoff", "material",
					{"position": hit_pos}, {"lots": moved}, {"transferred_mg": moved_total})
	_reconcile_subgrid_totals()
	if total_ice_mg() == 0 and Flow.total_mg(record.content.lot) == 0:
		var ticket := flow.ledger.control_ticket(record.world_id)
		if not ticket.is_empty():
			flow.ledger.revoke_control(record.world_id, ticket)
		record.engine_binding = null
		remove_from_group("world_body")
		_ice_shape.disabled = true
		collision_layer = 0
		collision_mask = 0
		hide()
		queue_free()
	return out


func _connected_cooling_cells(locus_world: Vector3, contact_radius_m: float, localized: bool,
		pending_deltas := PackedInt64Array(), skin_mg := 1) -> Array[Dictionary]:
	var count := _grid_nx * _grid_nz
	var result: Array[Dictionary] = []
	if not localized:
		for i in count:
			if _cell_dry_mask[i] == 0 and (_cell_water_mg[i] > 0 or _cell_ice_mg[i] > 0):
				result.append({"idx": i, "weight": 1.0, "distance": 0.0})
		return result
	var local := to_local(locus_world)
	var center2 := Vector2(local.x, local.z)
	var step := cell_size_xz()
	var half_diag := step.length() * 0.55
	var seed_r := maxf(contact_radius_m, half_diag)
	var visited := PackedByteArray()
	visited.resize(count)
	visited.fill(0)
	var dist_map := PackedFloat32Array()
	dist_map.resize(count)
	dist_map.fill(INF)
	var queue_idx: Array[int] = []
	for iz in _grid_nz:
		for ix in _grid_nx:
			var idx := iz * _grid_nx + ix
			if _cell_dry_mask[idx] != 0:
				continue
			if _cell_water_mg[idx] <= 0 and _cell_ice_mg[idx] <= 0:
				continue
			var d := cell_center_local(ix, iz).distance_to(center2)
			if d <= seed_r + half_diag * 0.5:
				visited[idx] = 1
				dist_map[idx] = d
				queue_idx.append(idx)
	var head := 0
	while head < queue_idx.size():
		var cur := queue_idx[head]
		head += 1
		var pending := pending_deltas[cur] if cur < pending_deltas.size() else 0
		var ice_here := _cell_ice_mg[cur] + pending
		var cell_total := _cell_water_mg[cur] + _cell_ice_mg[cur]
		# Phase boundary conducts into neighboring wet cells once ice exceeds local conduction skin.
		if ice_here < mini(skin_mg, cell_total) and _cell_water_mg[cur] - pending > 0:
			continue
		@warning_ignore("integer_division")
		var cx := cur % _grid_nx
		@warning_ignore("integer_division")
		var cz := cur / _grid_nx
		for dz: int in [-1, 0, 1]:
			for dx: int in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var nx_i := cx + dx
				var nz_i := cz + dz
				if nx_i < 0 or nx_i >= _grid_nx or nz_i < 0 or nz_i >= _grid_nz:
					continue
				var nb := nz_i * _grid_nx + nx_i
				if visited[nb] != 0 or _cell_dry_mask[nb] != 0:
					continue
				if _cell_water_mg[nb] <= 0 and _cell_ice_mg[nb] <= 0:
					continue
				visited[nb] = 1
				var step_d := Vector2(dx * step.x, dz * step.y).length()
				dist_map[nb] = dist_map[cur] + step_d
				queue_idx.append(nb)
	queue_idx.sort_custom(func(a: int, b: int): return dist_map[a] < dist_map[b] if dist_map[a] != dist_map[b] else a < b)
	for idx in queue_idx:
		var d := dist_map[idx]
		# Strongly favor cold-source core while still feeding the advancing dendrite front.
		var w := 1.0 / (1.0 + pow(d / maxf(0.25, seed_r), 1.65) * 2.4)
		result.append({"idx": idx, "weight": w, "distance": d})
	return result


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
func liquid_conductance_S(conductivity_S_m: float) -> float:
	if not record or not is_finite(conductivity_S_m) or conductivity_S_m <= 0.0:
		return 0.0
	var mg := total_liquid_mg()
	var volume := mg / (998.0 * Flow.MG_PER_KG)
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
		var before_liq := total_liquid_mg()
		var transfers := flow.advance(record)
		if total_liquid_mg() != before_liq:
			_reconcile_subgrid_totals()
			if total_ice_mg() > 0:
				refresh_ice()
		publish_phase_readout()
		_publish_surface_motion(transfers, _delta)
		if not _ankle_pins.is_empty():
			_sync_ankle_pins(_delta)
		if freeze and not _fracture_pending and "brittle_response" in record.natural_capabilities:
			_measure_bearing()


func _refresh_wading_exclusions(pre_water_h: PackedFloat32Array) -> void:
	if not record or not flow:
		return
	for rec: Ledger.WorldRecord in flow.ledger.bound_worlds():
		var binding := rec.engine_binding
		if not is_instance_valid(binding) or not (binding is CharacterBody3D):
			continue
		var actor := binding as CharacterBody3D
		var local_a := to_local(actor.global_position)
		if absf(local_a.x) > _footprint.x * 0.5 or absf(local_a.z) > _footprint.y * 0.5:
			continue
		var cell_ij := world_to_cell(actor.global_position)
		if cell_ij.x < 0 or cell_ij.y < 0:
			continue
		var idx := cell_ij.y * _grid_nx + cell_ij.x
		if _cell_dry_mask[idx] != 0 or _cell_broken_mask[idx] != 0 or _cell_ice_mg[idx] <= 0:
			continue
		var pre_hw := pre_water_h[idx] if idx < pre_water_h.size() else water_depth_m(cell_ij.x, cell_ij.y)
		var y_surf_world := global_position.y + waterline_y_local(cell_ij.x, cell_ij.y)
		if (pre_hw > 0.015 or _ankle_pins.has(rec.world_id)) and actor.global_position.y < y_surf_world - 0.045:
			if not _wading_exemptions.has(rec.world_id):
				actor.add_collision_exception_with(self)
			_wading_exemptions[rec.world_id] = {"idx": idx, "ix": cell_ij.x, "iz": cell_ij.y}


func _refresh_wading_ankle_pins(pre_water_h: PackedFloat32Array) -> void:
	if not record or not flow:
		return
	for rec: Ledger.WorldRecord in flow.ledger.bound_worlds():
		var binding := rec.engine_binding
		if not is_instance_valid(binding) or not (binding is CharacterBody3D):
			continue
		var actor := binding as CharacterBody3D
		var local_a := to_local(actor.global_position)
		if absf(local_a.x) > _footprint.x * 0.5 or absf(local_a.z) > _footprint.y * 0.5:
			continue
		var cell_ij := world_to_cell(actor.global_position)
		if cell_ij.x < 0 or cell_ij.y < 0:
			continue
		var idx := cell_ij.y * _grid_nx + cell_ij.x
		if _cell_dry_mask[idx] != 0 or _cell_broken_mask[idx] != 0:
			continue
		var h_ice := ice_thickness_m(cell_ij.x, cell_ij.y)
		if h_ice < 0.012:
			continue
		var pre_hw := pre_water_h[idx] if idx < pre_water_h.size() else water_depth_m(cell_ij.x, cell_ij.y)
		if pre_hw <= 0.015 and not _ankle_pins.has(rec.world_id):
			continue
		var y_surf_world := global_position.y + waterline_y_local(cell_ij.x, cell_ij.y)
		if actor.global_position.y > y_surf_world - 0.008 and not _ankle_pins.has(rec.world_id):
			continue
		var break_N := maxf(220.0, 2_800_000.0 * h_ice * h_ice)
		var cap_micro := roundi(break_N * 1_000_000.0)
		var rel_id := "%s/ice_ankle_pin/%s" % [record.world_id, rec.world_id]
		var rel := flow.ledger.relation(rel_id)
		if not rel:
			var endpoints: Dictionary[String, String] = {"pool": record.world_id, "actor": rec.world_id}
			rel = flow.ledger.create_relation(rel_id, endpoints, "mechanical", "support_capacity",
				cap_micro, ["ice_ankle_pin"], [record.world_id])
			if rel:
				flow.publish(record.world_id, rec.world_id, "ice_ankle_pin", "mechanical",
					{"position": actor.global_position}, {"h_ice_m": h_ice, "break_N": break_N},
					{"pinned": true, "capacity_micro": cap_micro})
		else:
			rel.capacity_micro = cap_micro
		if rel:
			rel.supplied = true
			_ankle_pins[rec.world_id] = {
				"relation_id": rel_id,
				"idx": idx,
				"ix": cell_ij.x,
				"iz": cell_ij.y,
				"anchor_xz": Vector2(actor.global_position.x, actor.global_position.z),
				"break_N": break_N,
			}
			actor.set_meta("ice_ankle_pin_id", rel_id)


func _clear_ankle_pin(actor_id: String, reason: String) -> void:
	if not _ankle_pins.has(actor_id):
		return
	var pin: Dictionary = _ankle_pins[actor_id]
	var idx := int(pin.get("idx", -1))
	var rel_id: String = String(pin.get("relation_id", ""))
	if flow and flow.ledger and not rel_id.is_empty() and flow.ledger.relation(rel_id) != null:
		flow.ledger.remove_relation(rel_id)
	var rec := flow.ledger.world(actor_id) if flow and flow.ledger else null
	if rec and is_instance_valid(rec.engine_binding):
		if rec.engine_binding.has_meta("ice_ankle_pin_id"):
			rec.engine_binding.remove_meta("ice_ankle_pin_id")
		if rec.engine_binding is PhysicsBody3D and _wading_exemptions.has(actor_id) \
				and (idx < 0 or idx >= _cell_ice_mg.size() or _cell_ice_mg[idx] <= 0):
			(rec.engine_binding as PhysicsBody3D).remove_collision_exception_with(self)
			_wading_exemptions.erase(actor_id)
	_ankle_pins.erase(actor_id)
	if flow and record and rec:
		flow.publish(record.world_id, actor_id, "ice_ankle_pin", "mechanical",
			{"position": rec.engine_binding.global_position if is_instance_valid(rec.engine_binding) else global_position},
			{"reason": reason}, {"pinned": false})


func _sync_ankle_pins(dt := 0.0) -> void:
	if not record or not flow:
		return
	for ex_id: String in _wading_exemptions.keys():
		if _ankle_pins.has(ex_id):
			continue
		var ex: Dictionary = _wading_exemptions[ex_id]
		var ex_idx := int(ex.get("idx", -1))
		var ex_rec := flow.ledger.world(ex_id)
		var ex_actor := ex_rec.engine_binding as CharacterBody3D if ex_rec and is_instance_valid(ex_rec.engine_binding) and ex_rec.engine_binding is CharacterBody3D else null
		if not ex_actor or ex_idx < 0 or ex_idx >= _cell_broken_mask.size() \
				or _cell_broken_mask[ex_idx] != 0 or _cell_ice_mg[ex_idx] <= 0:
			if is_instance_valid(ex_actor):
				ex_actor.remove_collision_exception_with(self)
			_wading_exemptions.erase(ex_id)
	if _ankle_pins.is_empty():
		return
	for actor_id: String in _ankle_pins.keys():
		var pin: Dictionary = _ankle_pins[actor_id]
		var rec := flow.ledger.world(actor_id)
		var actor := rec.engine_binding as CharacterBody3D if rec and is_instance_valid(rec.engine_binding) and rec.engine_binding is CharacterBody3D else null
		var ix := int(pin.get("ix", 0))
		var iz := int(pin.get("iz", 0))
		var idx := int(pin.get("idx", 0))
		var rel_id := String(pin.get("relation_id", ""))
		if not actor or flow.ledger.relation(rel_id) == null or idx < 0 or idx >= _cell_broken_mask.size() \
				or _cell_broken_mask[idx] != 0 or ice_thickness_m(ix, iz) < 0.008:
			_clear_ankle_pin(actor_id, "ice_cleared")
			continue
		if dt > 0.0:
			var kick_val: Variant = actor.get("_kick") if "_kick" in actor else Vector3.ZERO
			var kick_vec: Vector3 = kick_val if kick_val is Vector3 else Vector3.ZERO
			var pull_N := kick_vec.length() * 85.0 * 12.0
			if pull_N > float(pin.get("break_N", 220.0)):
				var y_top := waterline_y_local(ix, iz)
				var c2 := cell_center_local(ix, iz)
				_settle_subgrid_breakthrough({
					"fracture_mode": "puncture",
					"position": to_global(Vector3(c2.x, y_top, c2.y)),
					"normal": Vector3.UP,
					"stress_axis": kick_vec.normalized() if not kick_vec.is_zero_approx() else Vector3.FORWARD,
					"combined_load_N": pull_N,
					"combined_moment_Nm": 0.0,
					"pressure_Pa": pull_N / 0.05,
					"puncture_limit_Pa": Brittle.puncture_limit("ice"),
					"contact_radius_m": 0.22,
					"collider_id": actor_id,
				}, {})
				_clear_ankle_pin(actor_id, "pulled_free")
				continue
			if "_drive" in actor:
				var drive_val: Variant = actor.get("_drive")
				if drive_val is Vector3:
					actor.set("_drive", (drive_val as Vector3) * 0.04)
			actor.velocity.x *= 0.06
			actor.velocity.z *= 0.06
			var axz: Vector2 = pin.get("anchor_xz", Vector2(actor.global_position.x, actor.global_position.z))
			var cur_xz := Vector2(actor.global_position.x, actor.global_position.z)
			if cur_xz.distance_to(axz) > 0.05:
				var clamped_xz := axz + (cur_xz - axz).limit_length(0.05)
				actor.global_position.x = clamped_xz.x
				actor.global_position.z = clamped_xz.y


func _is_uniform_sheet() -> bool:
	if _subgrid_spatial_mode or is_instance_valid(_cut_shape):
		return false
	var count := _grid_nx * _grid_nz
	if count <= 1:
		return true
	var ref_ice := _cell_ice_mg[0]
	for i in range(1, count):
		if _cell_dry_mask[i] != 0 or _cell_broken_mask[i] != 0 or absi(_cell_ice_mg[i] - ref_ice) > 2:
			return false
	return true


## Updates top-down waterline ice colliders, mass, and thickness-coupled failure_load_N.
func refresh_ice() -> void:
	var cell: Dictionary = record.components.water_cell
	var ice_mg := Flow.total_mg(cell.ice_lots)
	_reconcile_subgrid_totals()
	flow.refresh_profile(record)
	if ice_mg == 0:
		_clear_residual_nodes()
		_residual.clear()
		_bearing.clear()
		_pierced.clear()
		_ice_shape.shape = null
		_ice_shape.disabled = true
		for col in _subcell_colliders:
			col.disabled = true
		max_contacts_reported = 0
		freeze = true
		for ability in ["rigid_structure", "rigid_contact", "brittle_response"]:
			record.natural_capabilities.erase(ability)
		record.components.erase("structure")
		return

	var cap_mg := maxi(1, int(cell.capacity_mg))
	if is_instance_valid(_cut_shape) and _residual.is_empty():
		var fraction := pow(float(ice_mg) / float(cap_mg), 1.0 / 3.0)
		var hull: ConvexPolygonShape3D = _cut_shape.duplicate()
		var points := hull.points
		for i in points.size():
			points[i] *= fraction
		hull.points = points
		_ice_shape.disabled = false
		_ice_shape.shape = hull
		_ice_shape.position = Vector3.ZERO
		var eq_h := pow(float(ice_mg) / _ice_density(), 1.0 / 3.0)
		_finalize_ice_capabilities(ice_mg, ICE_FLEXURAL_K_N_M2 * eq_h * eq_h)
		return

	if not _residual.is_empty():
		_ice_shape.disabled = true
		for col in _subcell_colliders:
			col.disabled = true
		_mount_residual(pow(float(ice_mg) / float(maxi(1, _residual_mg)), 1.0 / 3.0))
		var eff_h := float(ice_mg) / (_ice_density() * _footprint.x * _footprint.y)
		var span_scale := clampf(minf(_footprint.x, _footprint.y) / maxf(_footprint.x, _footprint.y) * 1.45, 0.65, 1.35)
		_finalize_ice_capabilities(ice_mg, ICE_FLEXURAL_K_N_M2 * eff_h * eff_h * span_scale)
		return

	if _is_uniform_sheet():
		for col in _subcell_colliders:
			col.disabled = true
		var h_ice := float(ice_mg) / (_ice_density() * _footprint.x * _footprint.y)
		var y_top := waterline_y_local()
		_primary_box.size = Vector3(_footprint.x, maxf(0.0005, h_ice), _footprint.y)
		_ice_shape.shape = _primary_box
		_ice_shape.position = Vector3(0.0, y_top - h_ice * 0.5, 0.0)
		_ice_shape.disabled = false
		var span_scale := clampf(minf(_footprint.x, _footprint.y) / maxf(_footprint.x, _footprint.y) * 1.45, 0.65, 1.35)
		_finalize_ice_capabilities(ice_mg, ICE_FLEXURAL_K_N_M2 * h_ice * h_ice * span_scale)
	else:
		if _subcell_colliders.size() != _grid_nx * _grid_nz:
			_rebuild_subcell_nodes()
			_subgrid_warmed = true
		var eff_h := float(ice_mg) / (_ice_density() * _footprint.x * _footprint.y)
		_primary_box.size = Vector3(_footprint.x, maxf(0.0005, eff_h), _footprint.y)
		_ice_shape.shape = _primary_box
		_ice_shape.position = Vector3(0.0, _reconciled_waterline() - eff_h * 0.5, 0.0)
		_ice_shape.disabled = true
		var step := cell_size_xz()
		var peak_cap := 0.0
		var sum_cap := 0.0
		var frozen_cells := 0
		for iz in _grid_nz:
			for ix in _grid_nx:
				var idx := iz * _grid_nx + ix
				var col := _subcell_colliders[idx]
				if _cell_dry_mask[idx] != 0 or _cell_ice_mg[idx] <= 0:
					if not col.disabled:
						col.disabled = true
					continue
				var h_c := ice_thickness_m(ix, iz)
				var y_top := _reconciled_waterline(ix, iz)
				var center2 := cell_center_local(ix, iz)
				var size3 := Vector3(step.x, maxf(0.0005, h_c), step.y)
				var pos3 := Vector3(center2.x, y_top - h_c * 0.5, center2.y)
				if _subcell_boxes[idx].size != size3:
					_subcell_boxes[idx].size = size3
				if col.position != pos3:
					col.position = pos3
				if col.disabled:
					col.disabled = false
				var c_cap := ICE_FLEXURAL_K_N_M2 * h_c * h_c
				peak_cap = maxf(peak_cap, c_cap)
				sum_cap += c_cap
				frozen_cells += 1
		var mean_cap := sum_cap / float(maxi(1, frozen_cells))
		var span_scale := clampf(minf(_footprint.x, _footprint.y) / maxf(_footprint.x, _footprint.y) * 1.45, 0.65, 1.35)
		_finalize_ice_capabilities(ice_mg, maxf(peak_cap, mean_cap * span_scale))


func _finalize_ice_capabilities(ice_mg: int, span_failure_load_N: float) -> void:
	var cell: Dictionary = record.components.water_cell
	mass = float(ice_mg) / Flow.MG_PER_KG
	if "rigid_structure" not in record.natural_capabilities:
		record.natural_capabilities.append_array(["rigid_structure", "rigid_contact"])
		if not cell.get("partitioned_section", false):
			record.natural_capabilities.append("brittle_response")
	if "brittle_response" in record.natural_capabilities:
		max_contacts_reported = BEARING_CONTACTS
	record.components.structure = {
		"medium_profile": "ice",
		"failure_load_N": span_failure_load_N,
		"max_h_ice_m": phase_field_snapshot().max_h_ice_m,
	}


## A real character floor contact can be supplied by an existing motion adapter.
func character_contact(body: CharacterBody3D, mass_kg: float, point: Vector3, normal: Vector3) -> void:
	if not freeze or not record or not is_finite(mass_kg) or mass_kg <= 0.0:
		return
	var cell_ij := world_to_cell(point)
	if cell_ij.x >= 0 and cell_ij.y >= 0:
		var y_surf_world := global_position.y + waterline_y_local(cell_ij.x, cell_ij.y)
		var h_here := ice_thickness_m(cell_ij.x, cell_ij.y)
		if body.global_position.y < y_surf_world - maxf(0.06, h_here + 0.04):
			return
	if normal.dot(global_basis.y.normalized()) > 0.5:
		_character_loads[body.get_instance_id()] = {"collider_id": ChannelReceipt.body_id(body),
			"body_instance": body.get_instance_id(), "position": point, "normal": normal,
			"stress_axis": -normal, "contact_radius_m": 0.22,
			"load_N": maxf(0.0, -body.get_gravity().dot(normal)) * mass_kg}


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
	var local_thin_break := {}
	for id: int in sites:
		var site: Dictionary = sites[id]
		if _pierced.has(id):
			continue
		if site.contact_radius_m > 0.0 and site.pressure_Pa > pressure_limit:
			if puncture.is_empty() or site.pressure_Pa > puncture.pressure_Pa:
				puncture = site.duplicate()
				puncture.body_instance = id
			continue
		var local_f := local_failure_load_at_world(site.position)
		if local_f > 0.0 and site.load_N > local_f and site.get("contact_radius_m", 0.25) < 0.45:
			if local_thin_break.is_empty() or site.load_N - local_f > local_thin_break.overload_N:
				local_thin_break = site.duplicate()
				local_thin_break.body_instance = id
				local_thin_break.local_capacity_N = local_f
				local_thin_break.overload_N = site.load_N - local_f
		total += site.load_N
		moment += (site.position - global_position).cross(site.stress_axis * site.load_N)
		if peak.is_empty() or site.load_N > peak.load_N:
			peak = site
	for site: Dictionary in _character_loads.values():
		var local_f := local_failure_load_at_world(site.position)
		if local_f > 0.0 and site.load_N > local_f:
			if local_thin_break.is_empty() or site.load_N - local_f > local_thin_break.overload_N:
				local_thin_break = site.duplicate()
				local_thin_break.local_capacity_N = local_f
				local_thin_break.overload_N = site.load_N - local_f
		total += site.load_N
		moment += (site.position - global_position).cross(site.stress_axis * site.load_N)
		if peak.is_empty() or site.load_N > peak.load_N:
			peak = site
	_character_loads.clear()
	var moment_limit := capacity * maxf(_footprint.x, _footprint.y) * 0.5
	if not local_thin_break.is_empty() and ( _subgrid_spatial_mode or total <= capacity * 1.25 ):
		var load := local_thin_break.duplicate()
		load.merge({"fracture_mode": "puncture", "combined_load_N": local_thin_break.load_N,
			"combined_moment_Nm": moment.length(), "puncture_limit_Pa": pressure_limit,
			"local_capacity_N": local_thin_break.local_capacity_N})
		_fracture_pending = true
		_settle_ice.call_deferred(load, {})
	elif not peak.is_empty() and (total > capacity or moment.length() > moment_limit):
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


## Direct external structural load port (e.g. pressure fronts / waves hitting frozen pool).
## Breaks overloaded ice subcells synchronously into dynamic world_body ice shards.
func apply_structural_load(force_vec: Vector3, mode: String, radius: float, _source: String, point: Vector3) -> Dictionary:
	if not freeze or not record or not is_inside_tree() or not force_vec.is_finite():
		return {"broken": false, "shard_ids": []}
	if not "brittle_response" in record.natural_capabilities or total_ice_mg() < 2:
		return {"broken": false, "shard_ids": []}
	var load_N := force_vec.length()
	if load_N <= 0.0:
		return {"broken": false, "shard_ids": []}
	_reconcile_subgrid_totals()
	if not _subgrid_spatial_mode and _grid_nx * _grid_nz > 1:
		_subgrid_spatial_mode = true
		refresh_ice()
	var local_pt := to_local(point)
	var hit_xz := Vector2(local_pt.x, local_pt.z)
	var step := cell_size_xz()
	var search_r := maxf(radius, step.length() * 0.75)
	var stress_dir := force_vec.normalized()
	var candidates: Array[Dictionary] = []
	for iz in _grid_nz:
		for ix in _grid_nx:
			var idx := iz * _grid_nx + ix
			if _cell_dry_mask[idx] != 0 or _cell_ice_mg[idx] < 2:
				continue
			var c2 := cell_center_local(ix, iz)
			var dist := c2.distance_to(hit_xz)
			if dist <= search_r:
				candidates.append({"ix": ix, "iz": iz, "idx": idx, "dist": dist, "c2": c2})
	if candidates.is_empty():
		var best_dist := INF
		var best := {}
		for iz in _grid_nz:
			for ix in _grid_nx:
				var idx := iz * _grid_nx + ix
				if _cell_dry_mask[idx] != 0 or _cell_ice_mg[idx] < 2:
					continue
				var c2 := cell_center_local(ix, iz)
				var d := c2.distance_to(hit_xz)
				if d < best_dist:
					best_dist = d
					best = {"ix": ix, "iz": iz, "idx": idx, "dist": d, "c2": c2}
		if not best.is_empty():
			candidates.append(best)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary): return a.dist < b.dist)
	var shard_ids: Array[String] = []
	var pressure_limit := Brittle.puncture_limit("ice")
	var contact_r := clampf(radius * 0.45, 0.14, 0.45)
	var area_m2 := PI * contact_r * contact_r
	for k in mini(4, candidates.size()):
		var item: Dictionary = candidates[k]
		var ix: int = item.ix
		var iz: int = item.iz
		var local_cap := local_failure_load_N(ix, iz)
		var pressure_Pa := load_N / maxf(1.0e-4, area_m2)
		if load_N <= local_cap and pressure_Pa <= pressure_limit:
			continue
		var c2: Vector2 = item.c2
		var y_top := waterline_y_local(ix, iz)
		var cell_world := to_global(Vector3(c2.x, y_top, c2.y))
		var site := {
			"fracture_mode": "puncture",
			"position": cell_world,
			"normal": Vector3.UP,
			"stress_axis": stress_dir,
			"combined_load_N": load_N,
			"combined_moment_Nm": 0.0,
			"pressure_Pa": pressure_Pa,
			"puncture_limit_Pa": pressure_limit,
			"contact_radius_m": contact_r,
			"collider_id": record.world_id,
		}
		if _settle_subgrid_breakthrough(site, {}):
			for idx_s in _last_spawned_shards.size():
				var piece: RigidBody3D = _last_spawned_shards[idx_s]
				if is_instance_valid(piece):
					shard_ids.append(String(piece.get_meta("world_id", "")))
					var pop_dir := (Vector3(stress_dir.x, 0.0, stress_dir.z) * 0.55 + Vector3.UP * 0.85).normalized()
					var speed := clampf(load_N * 0.004, 1.4, 5.2)
					piece.global_position.y = maxf(piece.global_position.y, cell_world.y + 0.08)
					piece.apply_central_impulse(pop_dir * speed * piece.mass)
	return {"broken": not shard_ids.is_empty(), "shard_ids": shard_ids, "load_N": load_N, "mode": mode}


## Direct callers keep the same total-load gate and may supply an authored material.
func fracture_ice(load_N: float, template: Dictionary = {}) -> bool:
	if not record or not is_inside_tree() or not is_finite(load_N) or not "brittle_response" in record.natural_capabilities or _fracture_pending:
		return false
	if load_N <= float(record.components.structure.failure_load_N):
		return false
	return _settle_ice({"fracture_mode": "collapse", "position": global_position, "normal": global_basis.y.normalized(),
		"stress_axis": -global_basis.y.normalized(), "combined_load_N": load_N, "combined_moment_Nm": 0.0,
		"puncture_limit_Pa": Brittle.puncture_limit("ice")}, template)


func _settle_subgrid_breakthrough(site: Dictionary, template: Dictionary) -> bool:
	var cell_ij := world_to_cell(site.position)
	if cell_ij.x < 0:
		return false
	var idx := cell_ij.y * _grid_nx + cell_ij.x
	var cell_mg := _cell_ice_mg[idx]
	if cell_mg < 2:
		return false
	var h_c := ice_thickness_m(cell_ij.x, cell_ij.y)
	var local_cap := local_failure_load_N(cell_ij.x, cell_ij.y)
	var step := cell_size_xz()
	var y_top := waterline_y_local(cell_ij.x, cell_ij.y)
	var center2 := cell_center_local(cell_ij.x, cell_ij.y)
	var domain_offset := Vector3(center2.x, y_top - h_c * 0.5, center2.y)
	var box := BoxShape3D.new()
	box.size = Vector3(step.x, maxf(0.002, h_c), step.y)
	var seed := hash([record.world_id, _fracture_serial, cell_ij, site.position])
	var local_pt := to_local(site.position) - domain_offset
	var stress: Vector3 = (global_basis.inverse() * site.stress_axis).normalized()
	if stress.is_zero_approx():
		stress = Vector3.DOWN
	var shards := Partitioner.partition_shape(box, cell_mg, local_pt, stress,
		mini(3, cell_mg), seed, "ice")
	if shards.is_empty():
		return false
	for shard in shards:
		shard.offset_local += domain_offset
	var frozen: Dictionary = record.components.water_cell.ice_lots
	var total_frozen := Flow.total_mg(frozen)
	var ids: Array[String] = []
	var masses: Array[int] = []
	var released := 0
	for shard in shards:
		masses.append(shard.mass_mg)
		released += shard.mass_mg
	var remaining_frozen := total_frozen - released
	var lot_masses := masses.duplicate()
	if remaining_frozen > 0:
		lot_masses.append(remaining_frozen)
	var transfers := Partitioner.apportion_lots(frozen, lot_masses, total_frozen)
	_last_spawned_shards.clear()
	for i in shards.size():
		var shard := shards[i]
		var piece = get_script().new()
		var id := "%s/ice/%d_%d" % [record.world_id, _fracture_serial, i]
		while flow.ledger.world(id) or flow.ledger.effect(id):
			id += "/part"
		piece.configure(flow, id, masses[i], Vector2(maxf(0.02, shard.size_m.x), maxf(0.02, shard.size_m.z)), "partition:" + record.world_id)
		piece.remove_meta("mechanical_support")
		piece.contact_monitor = true
		piece.max_contacts_reported = 8
		piece.continuous_cd = true
		piece._cut_shape = shard.shape
		piece.transform = transform.translated_local(shard.offset_local)
		piece.collision_layer = collision_layer
		piece.collision_mask = collision_mask
		get_parent().add_child(piece)
		piece.add_to_group("world_body")
		for lot: String in transfers[i]:
			var share: int = transfers[i][lot]
			flow.ledger.split_lot(record.world_id, id, lot, share)
			piece.record.components.water_cell.ice_lots[lot] = share
			frozen[lot] -= share
			if frozen[lot] <= 0:
				frozen.erase(lot)
		piece.record.geometry.clip_planes = shard.clip_planes
		piece.record.components.water_cell.partitioned_section = true
		piece.record.components.water_cell.outlets = record.components.water_cell.outlets.duplicate(true)
		piece.refresh_ice()
		piece.freeze = false
		piece.linear_velocity = linear_velocity
		piece.angular_velocity = angular_velocity
		_last_spawned_shards.append(piece)
		ids.append(id)
	_cell_ice_mg[idx] = 0
	_cell_broken_mask[idx] = 1
	if site.has("body_instance"):
		_pierced[site.body_instance] = true
	refresh_ice()
	_sync_ankle_pins(0.0)
	_fracture_serial += 1
	var geometry := _fracture_geometry(shards, ids)
	flow.publish(record.world_id, record.world_id, "brittle_response", "structure",
		{"position": site.position, "normal": site.normal, "cell": cell_ij},
		{"load_N": site.combined_load_N, "moment_Nm": site.combined_moment_Nm, "capacity_N": local_cap,
			"local_h_ice_m": h_c, "pressure_Pa": site.get("pressure_Pa", 0.0),
			"puncture_limit_Pa": site.puncture_limit_Pa, "collider_id": site.get("collider_id", record.world_id)},
		{"partitioned": ids, "shard_ids": ids, "seams": template.get("seams", []), "cavity_locus": site.position,
			"stress_axis": stress, "irregular_seed": seed, "medium_profile": "ice",
			"fracture_mode": "puncture", "punctured": true, "support_collapsed": false,
			"released_mass_mg": released, "retained_mass_mg": remaining_frozen, "shard_geometry": geometry})
	_publish_fracture_readout(site, released, remaining_frozen, geometry)
	return true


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
	if partial and _subgrid_spatial_mode and _residual.is_empty():
		return _settle_subgrid_breakthrough(site, template)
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
			var radius_m := float(site.get("contact_radius_m", 0.22))
			var opening := Partitioner.puncture_shape(domain.shape, domain.mass_mg, local_point, stress,
				radius_m, seed, "ice", domain.get("clip_planes", []))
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
	var capacity: float = site.get("local_capacity_N", record.components.structure.failure_load_N)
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
	_last_spawned_shards.clear()
	for i in shards.size():
		var shard := shards[i]
		var piece = get_script().new()
		var id := "%s/ice/%d" % [record.world_id, i]
		while flow.ledger.world(id) or flow.ledger.effect(id):
			id += "/part"
		piece.configure(flow, id, masses[i], Vector2(maxf(0.02, shard.size_m.x), maxf(0.02, shard.size_m.z)), "partition:" + record.world_id)
		piece.remove_meta("mechanical_support")
		piece.contact_monitor = true
		piece.max_contacts_reported = 8
		piece.continuous_cd = true
		piece._cut_shape = shard.shape
		piece.transform = transform.translated_local(shard.offset_local)
		piece.collision_layer = collision_layer
		piece.collision_mask = collision_mask
		get_parent().add_child(piece)
		piece.add_to_group("world_body")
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
		_last_spawned_shards.append(piece)
		ids.append(id)
	_residual = residual
	_residual_mg = remaining
	if partial and site.has("body_instance"):
		_pierced[site.body_instance] = true
	_reconcile_subgrid_totals()
	refresh_ice()
	_sync_ankle_pins(0.0)
	_fracture_serial += 1
	var geometry := _fracture_geometry(shards, ids)
	flow.publish(record.world_id, record.world_id, "brittle_response", "structure",
		{"position": site.position, "normal": site.normal},
		{"load_N": site.combined_load_N, "moment_Nm": site.combined_moment_Nm, "capacity_N": capacity,
			"pressure_Pa": site.get("pressure_Pa", 0.0), "puncture_limit_Pa": site.puncture_limit_Pa,
			"collider_id": site.get("collider_id", record.world_id)},
		{"partitioned": ids, "shard_ids": ids, "seams": template.get("seams", []), "cavity_locus": site.position,
			"stress_axis": site.stress_axis, "irregular_seed": seed, "medium_profile": "ice",
			"fracture_mode": site.fracture_mode, "punctured": partial, "support_collapsed": not partial,
			"released_mass_mg": released, "retained_mass_mg": remaining, "shard_geometry": geometry})
	_publish_fracture_readout(site, released, remaining, geometry)
	return true


func _domains(total: int) -> Array[Dictionary]:
	if _residual.is_empty():
		if _subgrid_spatial_mode and not _subcell_colliders.is_empty():
			var sub_domains: Array[Dictionary] = []
			for i in _subcell_colliders.size():
				if not _subcell_colliders[i].disabled and _cell_ice_mg[i] > 0:
					var dup_box := BoxShape3D.new()
					dup_box.size = _subcell_boxes[i].size
					sub_domains.append({"shape": dup_box, "offset_local": _subcell_colliders[i].position,
						"mass_mg": _cell_ice_mg[i]})
			if not sub_domains.is_empty():
				return sub_domains
		return [{"shape": _ice_shape.shape, "offset_local": _ice_shape.position, "mass_mg": total}]
	var domains: Array[Dictionary] = []
	var factor := pow(float(total) / float(maxi(1, _residual_mg)), 1.0 / 3.0)
	var allocated := 0
	var cumulative := 0
	for i in _residual.size():
		var domain := _residual[i].duplicate()
		cumulative += domain.mass_mg
		var boundary := total if i == _residual.size() - 1 else roundi(float(total) * cumulative / float(maxi(1, _residual_mg)))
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


func _scale_hull(shape: Shape3D, factor: float) -> Shape3D:
	if factor == 1.0:
		return shape
	if shape is BoxShape3D:
		var scaled_box := BoxShape3D.new()
		scaled_box.size = shape.size * factor
		return scaled_box
	var poly := shape as ConvexPolygonShape3D
	var hull := ConvexPolygonShape3D.new()
	var points := poly.points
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
	for domain in _residual:
		var collision := CollisionShape3D.new()
		collision.shape = _scale_hull(domain.shape, fraction)
		collision.position = domain.offset_local
		add_child(collision)
		_residual_nodes.append(collision)
