class_name AdvectedGatherStream
extends RefCounted
## Cast-local ledger holder owning all withdrawn lots across 1D axial conservation
## bins (liquid, frazil slush, solid ice), ballistic detached water parcels, and
## momentum-inheriting frozen rigid segments. Exact 0 mg WorldLedger conservation.

const Ledger = preload("res://world_law/world_ledger.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Rigid = preload("res://world_law/proxies/rigid_proxy.gd")
const Hall = preload("res://world_law/hall_world.gd")

const SPEED_M_S := 8.5
const DIRECT_M := 0.35
const WATER_MG_M3 := 998_000_000.0
const SLUSH_MG_M3 := 948_000_000.0
const ICE_MG_M3 := 917_000_000.0
const FUSION_UJ_PER_MG := 334_000
const G_M_S2 := 9.81
const BIN_COUNT := 24
const SPINE_SAMPLES_PER_BIN := 3
const PLUG_BACKPRESSURE_CAP_MG := 6_000_000

static var _active_streams: Array[WeakRef] = []

class FlowHelperProxy extends RefCounted:
	var _owner: WeakRef

	func _init(stream: RefCounted) -> void:
		_owner = weakref(stream)

	# Only the arrived share of the transit holder is liquid to solid establishment.
	func liquid_mg(holder: Ledger.WorldRecord, lot_id: String) -> int:
		var stream = _owner.get_ref()
		if not stream or holder.world_id != stream.transit_id or stream.closed:
			return 0
		return maxi(0, int(holder.content.lot.get(lot_id, 0)) - int(stream._flying_lots.get(lot_id, 0)))

	func commit_advected_gather(_source_ids: Array, target_id: String,
			requested_mg: int, _legacy_flow: Object = null) -> Dictionary:
		var stream = _owner.get_ref()
		if not stream or stream.closed or target_id != stream.target_id:
			return {"transferred_mg": 0, "lots": {}, "per_source_mg": {}, "source_exhausted": requested_mg > 0}
		return stream._book.commit_advected_gather([stream.transit_id], target_id, requested_mg, self)


# Optional imposed current. A zero current holds the mobile column on its
# path. An unset drive retains the legacy free-flight launch and momentum.
var _drive_m_s := -1.0
var source_pool: Pool
var catchment: Pool # Optional finite pool below an open span.
var _fallback_pools: Array[Pool] = []
var source_id := ""
var target_id := ""
var transit_id := ""
var _bin_pi_cool := PackedFloat32Array()
var source_point := Vector3.ZERO
var arch_point := Vector3.ZERO
var target_point := Vector3.ZERO
var path_blocked := false
var in_flight_mg := 0
var arrived_mg := 0
var total_arrived_mg := 0
var total_drawn_mg := 0
var flushed_mg := 0
var closed := false
var flow_helper: FlowHelperProxy
var landing_surface: Ledger.WorldRecord

# Batch 2C: 1D Finite-Volume Axial Conservation Bins & Ballistic Detached Parcels
var liquid_mg := PackedInt64Array()
var slush_mg := PackedInt64Array()
var solid_ice_mg := PackedInt64Array()
var velocity := PackedVector3Array()
var throat_open_ratio := PackedFloat32Array()
var shell_ice_ratio := PackedFloat32Array()
var frazil_slush_ratio := PackedFloat32Array()
var core_lock_ratio := PackedFloat32Array()
var stress_ratio := PackedFloat32Array()
var bin_turbulence := PackedFloat32Array()
var flow_phase := PackedFloat32Array()
var bin_radius_m := PackedFloat32Array()
var bin_alive_mask := PackedFloat32Array()
var ballistic_water_parcels: Array[Dictionary] = []

var plug_blocked := false
var plug_bin_start := -1
var plug_bin_end := -1
var plug_position := Vector3.ZERO
var _plug_deflected_mg := 0
var auto_detach_plug := true
var last_turbulence_mean := 0.0
var last_pi_cool_mean := 0.0
var last_plug_splash_count := 0
var last_detached_drain_mg := 0
var spawned_frozen_rigids: Array[Rigid] = []

var _book: Ledger
var _holder: Ledger.WorldRecord
var _flow: Flow
var _target: Node3D
var _host_node: Node3D
var _excluded: Array[RID] = []
var _parcels: Array[Dictionary] = []
var _solid_lots: Array[Dictionary] = []
var _locked_velocity := PackedVector3Array()
var _bin_confinement := PackedFloat32Array()
var _flying_lots: Dictionary = {}
var _distance_m := 0.0
var _arc_length_m := 0.0
var _rate_mg_s := 0.0
var _landing_area_m2 := 0.0
var _landing_support := RID()
var _deposited_step_mg := 0
var _severed_break_u := -1.0
var _next_drain_chain_id := 1
# With a fixed transverse constraint the shell stays at rest in the
# constraint frame. Each mobile cell is one ordinary lot-bearing parcel.
# The pore retains its geometry even when its last water drains away.
var _section_capacity := PackedInt64Array()
var _section_length := PackedFloat32Array()
var _confined_origin := Vector3.ZERO
var _rise_m := 0.0
var core_radius_m := PackedFloat32Array()
var core_fill := PackedFloat32Array()
var axial_speed_m_s := PackedFloat32Array()
var _active_drain_chain_id := 0
var _splash_seq := 0
var _last_step_dt := 0.0166667
var _pool_impacts: Array[Dictionary] = []
var _pending_plug_splash_events: Array[Dictionary] = []
var _pending_drain_deposits: Array[Dictionary] = []
var _last_aero_ctx: Dictionary = {}
var _last_frozen_porosity := 0.0
var _last_readout_bus: WeakRef
var _last_readout_meta: Dictionary = {}


func _init() -> void:
	_init_bins()


func _init_bins() -> void:
	_bin_pi_cool.resize(BIN_COUNT)
	liquid_mg.resize(BIN_COUNT); liquid_mg.fill(0)
	slush_mg.resize(BIN_COUNT); slush_mg.fill(0)
	solid_ice_mg.resize(BIN_COUNT); solid_ice_mg.fill(0)
	velocity.resize(BIN_COUNT); velocity.fill(Vector3.ZERO)
	_locked_velocity.resize(BIN_COUNT); _locked_velocity.fill(Vector3.ZERO)
	throat_open_ratio.resize(BIN_COUNT); throat_open_ratio.fill(1.0)
	shell_ice_ratio.resize(BIN_COUNT); shell_ice_ratio.fill(0.0)
	frazil_slush_ratio.resize(BIN_COUNT); frazil_slush_ratio.fill(0.0)
	core_lock_ratio.resize(BIN_COUNT); core_lock_ratio.fill(0.0)
	stress_ratio.resize(BIN_COUNT); stress_ratio.fill(0.0)
	bin_turbulence.resize(BIN_COUNT); bin_turbulence.fill(0.08)
	flow_phase.resize(BIN_COUNT); flow_phase.fill(0.0)
	bin_radius_m.resize(BIN_COUNT); bin_radius_m.fill(0.0)
	bin_alive_mask.resize(BIN_COUNT); bin_alive_mask.fill(0.0)
	_bin_confinement.resize(BIN_COUNT); _bin_confinement.fill(0.0)
	_solid_lots.clear()
	for _i in BIN_COUNT:
		_solid_lots.append({})


func configure(pool: Pool, target_world: Vector3, destination: String,
		caster: CollisionObject3D = null, target: Node3D = null,
		landing_support := RID()) -> bool:
	if _holder or not is_instance_valid(pool) or not pool.record or not pool.flow \
			or destination.is_empty() or destination == pool.record.world_id or not target_world.is_finite():
		return false
	_flow = pool.flow
	_book = _flow.ledger
	transit_id = destination + "/water_transit"
	_holder = _book.create_world(transit_id, "advected_gather_stream")
	if not _holder:
		return false
	source_pool = pool
	source_id = pool.record.world_id
	target_id = destination
	_target = target
	_host_node = pool.get_parent() as Node3D
	target_point = target_world
	_landing_support = landing_support
	_excluded.append(pool.get_rid())
	if is_instance_valid(caster):
		_excluded.append(caster.get_rid())
	if is_instance_valid(target) and target is CollisionObject3D:
		_excluded.append((target as CollisionObject3D).get_rid())
	flow_helper = FlowHelperProxy.new(self)
	_update_path()
	_rebuild_bin_aggregates(0.0, false)
	_active_streams.append(weakref(self))
	return true


func _update_path() -> void:
	if is_instance_valid(_target) and _target.is_inside_tree():
		target_point = _target.global_position
	source_point = source_pool.nearest_liquid_surface_point(target_point) if _section_capacity.is_empty() else _confined_origin
	_distance_m = source_point.distance_to(target_point)
	var rise := 0.15 if _distance_m <= DIRECT_M else clampf(0.32 + _distance_m * 0.28, 0.35, 1.15)
	arch_point = source_point.lerp(target_point, 0.45) + Vector3.UP * rise
	if not _section_capacity.is_empty():
		arch_point = source_point.lerp(target_point, 0.5) + Vector3.UP * _rise_m
	_arc_length_m = _compute_arc_length()
	path_blocked = false
	if _distance_m <= DIRECT_M or not source_pool.is_inside_tree():
		return
	var space := source_pool.get_world_3d().direct_space_state
	path_blocked = _static_hit(space, source_point + Vector3.UP * 0.18, arch_point) \
		or _static_hit(space, arch_point, target_point + Vector3.UP * 0.25)


func _static_hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to)
	var excluded := _excluded.duplicate()
	while true:
		ray.exclude = excluded
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return false
		# Only the underside of the receiving slab may be crossed when the
		# intake is below it. Other faces on that body still stop the draw.
		if hit.rid == _landing_support and hit.normal.dot(Vector3.DOWN) > 0.95:
			var forward := from.direction_to(to)
			ray.from = hit.position + forward * 0.0001
			if (to - ray.from).dot(forward) <= 0.0:
				return false
			continue
		var collider: Object = hit.collider
		if collider is StaticBody3D or collider is GridMap or (collider is RigidBody3D and collider.freeze):
			return true
		excluded.append(hit.rid)
	return false


func _bezier_ctrl() -> Vector3:
	return arch_point * 2.0 - (source_point + target_point) * 0.5


func _eval_spine_point(u: float) -> Vector3:
	var t := clampf(u, 0.0, 1.0)
	var omt := 1.0 - t
	return source_point * (omt * omt) + _bezier_ctrl() * (2.0 * omt * t) + target_point * (t * t)


func _eval_spine_tangent(u: float) -> Vector3:
	var t := clampf(u, 0.0, 1.0)
	var ctrl := _bezier_ctrl()
	var deriv := 2.0 * (1.0 - t) * (ctrl - source_point) + 2.0 * t * (target_point - ctrl)
	if deriv.length_squared() < 1.0e-8:
		var chord := target_point - source_point
		return chord.normalized() if chord.length_squared() > 1.0e-8 else Vector3.FORWARD
	return deriv.normalized()


func _compute_arc_length() -> float:
	var prev := _eval_spine_point(0.0)
	var total := 0.0
	for k in range(1, 17):
		var cur := _eval_spine_point(float(k) / 16.0)
		total += prev.distance_to(cur)
		prev = cur
	return maxf(total, _distance_m)


func _u_to_bin(u: float) -> int:
	return clampi(int(floor(clampf(u, 0.0, 0.99999) * float(BIN_COUNT))), 0, BIN_COUNT - 1)


func ready_mg() -> int:
	return Flow.total_mg(_holder.content.lot) - in_flight_mg if _holder and not closed else 0


func set_fallback_pools(pools: Array[Pool]) -> void:
	_fallback_pools.clear()
	for p: Pool in pools:
		if is_instance_valid(p) and p != source_pool and p not in _fallback_pools:
			_fallback_pools.append(p)


func _has_viable_fallback() -> bool:
	for p: Pool in _fallback_pools:
		if is_instance_valid(p) and p.record and p.total_liquid_mg() > 0:
			return true
	return false


func try_advance_fallback_source() -> bool:
	while not _fallback_pools.is_empty():
		var next_pool: Pool = _fallback_pools.pop_front()
		if not is_instance_valid(next_pool) or not next_pool.record or next_pool.total_liquid_mg() <= 0:
			continue
		source_pool = next_pool
		source_id = next_pool.record.world_id
		var rid := next_pool.get_rid()
		if rid.is_valid() and rid not in _excluded:
			_excluded.append(rid)
		_update_path()
		if not path_blocked:
			return true
	return false


func source_exhausted() -> bool:
	var cur_ok := is_instance_valid(source_pool) and source_pool.total_liquid_mg() > 0
	return not cur_ok and not _has_viable_fallback()


static func _split_lots_dict(src_lots: Dictionary, take_mg: int) -> Dictionary:
	var taken := {}
	if take_mg <= 0 or src_lots.is_empty():
		return taken
	var left := take_mg
	var keys: Array = src_lots.keys()
	keys.sort()
	for lot_id: String in keys:
		if left <= 0:
			break
		var avail := int(src_lots[lot_id])
		var take := mini(left, avail)
		if take > 0:
			taken[lot_id] = take
			left -= take
			var rem := avail - take
			if rem <= 0:
				src_lots.erase(lot_id)
			else:
				src_lots[lot_id] = rem
	return taken


static func _merge_lots_dict(dst_lots: Dictionary, add_lots: Dictionary) -> void:
	for lot_id: String in add_lots:
		var amt := int(add_lots[lot_id])
		if amt > 0:
			dst_lots[lot_id] = int(dst_lots.get(lot_id, 0)) + amt


func _sample_hall_aero(pos: Vector3) -> Dictionary:
	var p: Node = _host_node if is_instance_valid(_host_node) else (source_pool.get_parent() if is_instance_valid(source_pool) else null)
	while p != null:
		if p is Hall and (p as Hall).ledger == _book:
			return (p as Hall).sample_aerodynamic_context(pos, 0.45)
		p = p.get_parent()
	return _last_aero_ctx


func constrain_section(origin: Vector3, radius_m: float, rise_m: float) -> bool:
	if not _holder or total_drawn_mg > 0 or not origin.is_finite() or not is_finite(rise_m) \
			or not is_finite(radius_m) or radius_m <= 0 or origin.distance_to(target_point) <= DIRECT_M:
		return false
	_confined_origin = origin
	_rise_m = rise_m
	for field in [_section_capacity, _section_length, core_radius_m, core_fill, axial_speed_m_s]:
		field.resize(BIN_COUNT)
		field.fill(0)
	set_drive_speed(0)
	_update_path()
	for i in BIN_COUNT:
		var ds := _eval_spine_point(float(i) / BIN_COUNT).distance_to(_eval_spine_point(float(i + 1) / BIN_COUNT))
		_section_length[i] = ds
		_section_capacity[i] = maxi(1, roundi(PI * radius_m * radius_m * ds * WATER_MG_M3))
	_rebuild_bin_aggregates(0.0, false)
	return not path_blocked


func _pore_mg(i: int) -> int:
	return maxi(0, _section_capacity[i] - solid_ice_mg[i])


func _rebuild_constrained_sections() -> void:
	var last_seal := -1
	plug_bin_start = -1
	plug_bin_end = -1
	for i in BIN_COUNT:
		var wet := liquid_mg[i]
		var ice := solid_ice_mg[i]
		var pore := _pore_mg(i)
		var area_scale := PI * _section_length[i]
		var inner := sqrt(float(pore) / (area_scale * WATER_MG_M3))
		var outer := sqrt(inner * inner + float(ice) / (area_scale * ICE_MG_M3))
		core_fill[i] = float(wet) / maxi(1, pore)
		core_radius_m[i] = inner
		shell_ice_ratio[i] = 1.0 - inner / maxf(1.0e-8, outer)
		throat_open_ratio[i] = float(pore) / _section_capacity[i]
		bin_alive_mask[i] = 1.0 if wet + ice > 0 else 0.0
		bin_radius_m[i] = outer if ice > 0 else inner * sqrt(core_fill[i])
		core_lock_ratio[i] = 1.0 if pore == 0 else 0.0
		bin_turbulence[i] = 0.08 * minf(1.0, axial_speed_m_s[i])
		# A solid is held in the frame of the constraint, not launched by
		# the moving core. A blocked section cannot conduct upstream flux.
		_locked_velocity[i] = Vector3.ZERO
		if pore == 0:
			if plug_bin_start < 0:
				plug_bin_start = i
				plug_bin_end = i
			elif i == plug_bin_end + 1:
				plug_bin_end = i
			last_seal = i
		if wet == 0:
			axial_speed_m_s[i] = 0.0
	plug_blocked = plug_bin_start >= 0
	if plug_blocked:
		plug_position = _eval_spine_point(float(plug_bin_start) / BIN_COUNT)
	for i in BIN_COUNT:
		if i <= last_seal:
			axial_speed_m_s[i] = 0.0
		velocity[i] = _eval_spine_tangent((float(i) + 0.5) / BIN_COUNT) * axial_speed_m_s[i]


# A piston displacement through the connected wet cells. Inlet head is
# bounded by the narrowest remaining bore. After closure only the open
# tail beyond the LAST plug can empty. No mass crosses a sealed face.
func _advance_constrained(requested_mg: int, dt: float) -> int:
	if dt <= 0.0:
		return 0
	var cells: Array[Dictionary] = []
	cells.resize(BIN_COUNT)
	for p: Dictionary in _parcels:
		cells[_u_to_bin(p.u)] = p
	var start := 0
	var conductance := INF
	for i in BIN_COUNT:
		var pore := _pore_mg(i)
		if pore <= 0:
			start = i + 1
			conductance = INF
		elif (start == 0 and requested_mg > 0) or liquid_mg[i] > 0:
			# Empty pores behind a receding tail carry no flux.
			# For the same applied force per volume, drive scales with
			# bore area and quadratic drag with wetted perimeter. The
			# equilibrium speed cap thus scales as sqrt(inner radius).
			var open_fraction := float(pore) / float(_section_capacity[i])
			var resistance_factor := sqrt(sqrt(open_fraction))
			conductance = minf(conductance, float(pore) * resistance_factor / _section_length[i])
	var limit := maxi(1, roundi(conductance * _transport_speed() * dt)) if is_finite(conductance) and _transport_speed() > 0 else 0
	var incoming := 0
	var lots := {}
	if start == 0 and requested_mg > 0 and not path_blocked and limit > 0:
		var moved := _book.commit_advected_gather([source_id], transit_id, mini(limit, requested_mg), _flow)
		incoming = moved.transferred_mg
		total_drawn_mg += incoming
		in_flight_mg += incoming
		_rate_mg_s = float(incoming) / dt
		lots = moved.lots
		_merge_lots_dict(_flying_lots, lots)
	var draining := incoming == 0
	var previous_phase := flow_phase.duplicate()
	axial_speed_m_s.fill(0)
	for i in range(start, BIN_COUNT):
		if cells[i].is_empty():
			if incoming <= 0:
				continue
			cells[i] = {"u": (float(i) + 0.5) / BIN_COUNT, "liquid_mg": 0, "slush_mg": 0, "lots": {}}
		var cell := cells[i]
		var pore := _pore_mg(i)
		var held := int(cell.liquid_mg)
		var outgoing := maxi(0, held + incoming - pore)
		# In a draining slug the free surface at the back recedes first.
		if draining:
			outgoing = mini(held, limit)
			draining = false
		_merge_lots_dict(cell.lots, lots)
		cell.liquid_mg = held + incoming - outgoing
		axial_speed_m_s[i] = float(maxi(incoming, outgoing)) * _section_length[i] / (pore * dt)
		# Transport a continuous material coordinate, so a tracer keeps
		# its identity across cells with different local speeds.
		var distance := dt * axial_speed_m_s[i]
		if i > start and liquid_mg[i - 1] > 0:
			if held == 0:
				flow_phase[i] = previous_phase[i - 1]
			var dx := 0.5 * (_section_length[i] + _section_length[i - 1])
			flow_phase[i] += (previous_phase[i - 1] - flow_phase[i]) * minf(1., distance / dx)
		flow_phase[i] += distance
		lots = _split_lots_dict(cell.lots, outgoing)
		incoming = outgoing
	_parcels.clear()
	for cell in cells:
		if not cell.is_empty() and cell.liquid_mg > 0:
			_parcels.append(cell)
	if incoming > 0:
		arrived_mg = incoming
		total_arrived_mg += incoming
		in_flight_mg -= incoming
		for lot in lots:
			_flying_lots[lot] -= lots[lot]
			if _flying_lots[lot] <= 0:
				_flying_lots.erase(lot)
	_step_ballistic_parcels(dt)
	_rebuild_bin_aggregates(dt, false)
	return arrived_mg


# Drop unsupported mobile material at its current position. The shell
# alone transfers to rigid custody. Existing ballistic settlement pays
# the catchment, so release never returns water to an upstream reservoir.
func release_constraint(bus: Object, meta: Dictionary) -> void:
	if closed or _section_capacity.is_empty():
		return
	var chain := _next_drain_chain_id
	_next_drain_chain_id += 1
	for p: Dictionary in _parcels:
		var u := float(p.u)
		var i := _u_to_bin(u)
		if solid_ice_mg[i] > 0:
			chain += 1
		_detach_parcel_ballistic(p, _eval_spine_point(u), velocity[i], "downstream_drain", chain, u)
		ballistic_water_parcels[-1].radius_m = core_radius_m[i] * sqrt(core_fill[i])
	_parcels.clear()
	set_drive_speed(0)
	_rebuild_bin_aggregates(0, false)
	_maybe_detach_fully_frozen(bus, meta, _flow.receipts)


func set_drive_speed(m_s: float) -> void:
	if is_finite(m_s):
		_drive_m_s = clampf(m_s, 0.0, SPEED_M_S)


func _transport_speed() -> float:
	return _drive_m_s if _drive_m_s >= 0.0 else SPEED_M_S


func _base_ballistic_speed() -> float:
	if _drive_m_s >= 0.0:
		return _drive_m_s
	var apex_y := maxf(arch_point.y, maxf(source_point.y, target_point.y) + 0.12)
	var t_up := sqrt(2.0 * maxf(0.12, apex_y - source_point.y) / G_M_S2)
	var t_down := sqrt(2.0 * maxf(0.12, apex_y - target_point.y) / G_M_S2)
	var arc := maxf(_arc_length_m, _distance_m)
	return clampf(arc / maxf(0.28, t_up + t_down), 2.8, 5.8)


## Returns only newly arrived milligrams. Unaccepted arrivals stay in the
## transit holder until accepted or flushed on abort.
func advance_step(requested_mg: int, dt: float) -> int:
	arrived_mg = 0
	_rate_mg_s = 0.0
	_deposited_step_mg = 0
	last_plug_splash_count = 0
	last_detached_drain_mg = 0
	if not _holder or closed or not is_finite(dt) or dt < 0.0:
		return 0
	_last_step_dt = dt if dt > 0.0 else (1.0 / float(Engine.physics_ticks_per_second))
	if not _section_capacity.is_empty():
		return _advance_constrained(requested_mg, dt)
	var new_continuous_sub_drawn := 0
	var new_continuous_lots := {}
	if not source_exhausted():
		if (not is_instance_valid(source_pool) or source_pool.total_liquid_mg() <= 0) and _parcels.is_empty():
			try_advance_fallback_source()
		_update_path()
		if path_blocked and _parcels.is_empty():
			try_advance_fallback_source()
	var rem_req := 0 if _drive_m_s == 0.0 else requested_mg
	while rem_req > 0 and not path_blocked and is_instance_valid(source_pool) and source_pool.total_liquid_mg() > 0:
		var moved := _book.commit_advected_gather([source_id], transit_id, rem_req, _flow)
		var drawn: int = moved.transferred_mg
		if drawn <= 0:
			if source_pool.total_liquid_mg() <= 0 and _parcels.is_empty() and try_advance_fallback_source():
				continue
			break
		rem_req -= drawn
		total_drawn_mg += drawn
		in_flight_mg += drawn
		_rate_mg_s += float(drawn) / _last_step_dt
		source_pool.publish_suction(source_point, drawn, _last_step_dt)
		for lot_id in moved.lots:
			_flying_lots[lot_id] = int(_flying_lots.get(lot_id, 0)) + int(moved.lots[lot_id])
		if _distance_m <= DIRECT_M:
			arrived_mg += drawn
			total_arrived_mg += drawn
			in_flight_mg -= drawn
			for lot_id in moved.lots:
				_flying_lots[lot_id] -= int(moved.lots[lot_id])
				if _flying_lots[lot_id] <= 0:
					_flying_lots.erase(lot_id)
			if rem_req > 0 and source_pool.total_liquid_mg() <= 0 and _parcels.is_empty() and try_advance_fallback_source():
				continue
			break
		elif dt > 0.0 and dt <= 0.05:
			new_continuous_sub_drawn += drawn
			_merge_lots_dict(new_continuous_lots, moved.lots)
			break
		else:
			_parcels.append({
				"u": 0.0,
				"liquid_mg": drawn,
				"slush_mg": 0,
				"lots": moved.lots.duplicate(),
			})
			break

	# Advance parcels along 1D spline with slush viscosity & mid-stream plug barriers
	var max_allowed_u := INF
	if plug_blocked and plug_bin_start >= 0:
		max_allowed_u = float(plug_bin_start) / float(BIN_COUNT)
	elif _severed_break_u >= 0.0:
		max_allowed_u = _severed_break_u

	var dist_safe := maxf(_distance_m, 0.001)
	var base_du := (_transport_speed() * dt) / dist_safe
	var blocked_bin_mass := 0
	var plug_u_limit := (float(plug_bin_start) - 0.15) / float(BIN_COUNT) if plug_bin_start >= 0 else 1.0
	if _severed_break_u >= 0.0 and not plug_blocked:
		plug_u_limit = _severed_break_u

	for index in range(_parcels.size() - 1, -1, -1):
		var parcel: Dictionary = _parcels[index]
		var u_cur := float(parcel.u)
		var bin_idx := _u_to_bin(u_cur)
		var slush_r := frazil_slush_ratio[bin_idx]
		var f_visc := pow(1.0 - minf(0.95, slush_r * 0.95), 1.8)
		var throat_f := clampf(throat_open_ratio[bin_idx], 0.0, 1.0)
		var lock_f := clampf(1.0 - core_lock_ratio[bin_idx], 0.0, 1.0)
		var step_du := base_du * f_visc * throat_f * lock_f
		var u_next := u_cur + step_du

		if base_du > 0.0 and u_cur <= max_allowed_u and max_allowed_u < INF and u_next >= plug_u_limit:
			var p_mass := int(parcel.liquid_mg) + int(parcel.slush_mg)
			if _severed_break_u < 0.0 and blocked_bin_mass + p_mass <= PLUG_BACKPRESSURE_CAP_MG:
				parcel.u = maxf(u_cur, clampf(plug_u_limit - 0.01, 0.0, 0.99))
				blocked_bin_mass += p_mass
				continue
			# Plug front is saturated or severed open: deflect incoming parcel radially into splash ballistic parcel!
			_spawn_plug_deflected_parcel(parcel, u_next if _severed_break_u >= 0.0 else plug_u_limit)
			_parcels.remove_at(index)
			continue

		if base_du > 0.0 and u_cur > max_allowed_u and max_allowed_u < INF and plug_bin_end >= 0 and u_cur > float(plug_bin_end + 1) / float(BIN_COUNT):
			# Downstream unsupported parcel detaches cleanly into gravity ballistic parcel sharing one drain tail chain_id
			if _active_drain_chain_id == 0:
				_active_drain_chain_id = _next_drain_chain_id
				_next_drain_chain_id += 1
			_detach_parcel_ballistic(parcel, _eval_spine_point(u_cur), velocity[bin_idx], "downstream_drain", _active_drain_chain_id, u_cur)
			_parcels.remove_at(index)
			continue

		parcel.u = u_next
		if u_next >= 1.0 and max_allowed_u >= 1.0:
			var pm := int(parcel.liquid_mg) + int(parcel.slush_mg)
			arrived_mg += pm
			total_arrived_mg += pm
			in_flight_mg -= pm
			for lot_id in parcel.lots:
				_flying_lots[lot_id] -= int(parcel.lots[lot_id])
				if _flying_lots[lot_id] <= 0:
					_flying_lots.erase(lot_id)
			_parcels.remove_at(index)

	# Subdivide continuous real-time draws evenly across [0, du_entry) so streams have zero gap seams
	if new_continuous_sub_drawn > 0:
		var du_entry := (_transport_speed() * dt) / dist_safe
		var k_sub := clampi(ceili(du_entry * float(BIN_COUNT) * 2.0), 2, 8)
		var rem_sub := new_continuous_sub_drawn
		@warning_ignore("integer_division")
		var base_chunk := new_continuous_sub_drawn / k_sub
		for s_i in k_sub:
			var chunk := rem_sub if s_i == k_sub - 1 else mini(rem_sub, base_chunk)
			if chunk <= 0:
				continue
			rem_sub -= chunk
			var sub_lots := _split_lots_dict(new_continuous_lots, chunk)
			var u_sub := ((float(s_i) + 0.5) / float(k_sub)) * du_entry
			if max_allowed_u < INF:
				u_sub = minf(u_sub, maxf(0.0, plug_u_limit - 0.015))
			_parcels.append({
				"u": clampf(u_sub, 0.0, 0.995),
				"liquid_mg": chunk,
				"slush_mg": 0,
				"lots": sub_lots,
			})

	# Step ballistic water parcels under gravity & settle onto courtyard floor / pools
	_step_ballistic_parcels(dt)

	# Rebuild authoritative 1D axial conservation bins + radius + flow phase
	_rebuild_bin_aggregates(dt, dt > 0.0)

	# Detach plugged span when downstream fluid has drained and either upstream backpressure
	# overflows the plug face (_plug_deflected_mg > 0) or both ends of the fluid column empty.
	if plug_blocked and auto_detach_plug and plug_bin_start >= 0 and _drive_m_s != 0.0:
		var upstream_mobile := 0
		var downstream_mobile := 0
		for b_i in BIN_COUNT:
			var m_mob := int(liquid_mg[b_i]) + int(slush_mg[b_i])
			if b_i < plug_bin_start:
				upstream_mobile += m_mob
			elif b_i > plug_bin_end:
				downstream_mobile += m_mob
		var backpressure_sheared := _plug_deflected_mg > 0 and downstream_mobile == 0
		var isolated_in_air := upstream_mobile == 0 and downstream_mobile == 0
		if backpressure_sheared or isolated_in_air:
			var cached_bus: Object = _last_readout_bus.get_ref() if _last_readout_bus else null
			var span_proxy := detach_frozen_span_to_rigid(_host_node, plug_bin_start, plug_bin_end,
				cached_bus, _last_readout_meta, _flow.receipts if _flow else null)
			if is_instance_valid(span_proxy):
				spawned_frozen_rigids.append(span_proxy)
			_plug_deflected_mg = 0

	if dt > 0.0 and _rate_mg_s == 0.0 and arrived_mg > 0:
		_rate_mg_s = float(arrived_mg) / dt
	if arrived_mg > 0 and _distance_m > DIRECT_M:
		_settle_landing_film()
	return arrived_mg


func _settle_landing_film() -> void:
	if not landing_surface or _book.world(landing_surface.world_id) != landing_surface:
		return
	var surface: Dictionary = landing_surface.components.get("surface", {})
	var area := maxf(0.025, float(surface.get("area_m2", 0.025)))
	var capacity := int(surface.get("film_capacity_mg", 0))
	var film_cap := mini(capacity, roundi(0.0002 * area * WATER_MG_M3))
	@warning_ignore("integer_division")
	var remaining := mini(arrived_mg / 100, film_cap - Flow.wet_mass_mg(landing_surface))
	if remaining <= 0:
		return
	var shares := {}
	var lots: Array = _holder.content.lot.keys()
	lots.sort()
	for lot: String in lots:
		if remaining <= 0:
			break
		var take := mini(remaining, flow_helper.liquid_mg(_holder, lot))
		if take > 0 and _book.split_lot(transit_id, landing_surface.world_id, lot, take):
			shares[lot] = take
			remaining -= take
			_deposited_step_mg += take
	if not shares.is_empty():
		Flow.adjust_film(landing_surface, shares, 1)


func _spawn_plug_deflected_parcel(parcel: Dictionary, hit_u: float) -> void:
	var p_mass := int(parcel.liquid_mg) + int(parcel.slush_mg)
	if p_mass <= 0:
		return
	var u_c := clampf(hit_u, 0.02, 0.96)
	var pos := _eval_spine_point(u_c)
	var tangent := _eval_spine_tangent(u_c)
	var up_ref := Vector3.UP
	var lat := tangent.cross(up_ref)
	if lat.length_squared() < 1.0e-5:
		lat = Vector3.RIGHT
	lat = lat.normalized()
	_splash_seq += 1
	var ang := float(_splash_seq) * 2.399963
	var j_lat := cos(ang)
	var j_up := sin(ang)
	var v_in := _base_ballistic_speed()
	var rad := clampf(pow(float(p_mass) / WATER_MG_M3, 1.0 / 3.0) * 0.55, 0.035, 0.14)
	var deflect_vel := (-tangent * 0.25 + lat * (0.68 * j_lat) + Vector3.UP * (0.32 + 0.22 * j_up)).normalized() * clampf(v_in * 0.50, 1.3, 3.0)
	var kind := "plug_block_splash"
	var vis_rad := clampf(rad * 0.42, 0.015, 0.028)
	if _severed_break_u >= 0.0 and not plug_blocked:
		deflect_vel = (tangent * 0.22 + Vector3.DOWN * 0.88 + lat * (0.36 * j_lat) + Vector3.UP * (0.14 * j_up)).normalized() * clampf(v_in * 0.52, 1.2, 2.7)
		kind = "severed_spray"
		vis_rad = clampf(rad * 0.36, 0.013, 0.024)
	ballistic_water_parcels.append({
		"position": pos,
		"velocity": deflect_vel,
		"mass_mg": p_mass,
		"lots": parcel.lots.duplicate(),
		"radius_m": vis_rad,
		"origin_kind": kind,
	})
	if plug_blocked:
		_plug_deflected_mg += p_mass
	last_plug_splash_count += 1
	_pending_plug_splash_events.append({
		"position": pos,
		"normal": (-tangent).normalized(),
		"impulse_Ns": float(p_mass) / 1_000_000.0 * deflect_vel.length(),
		"mass_mg": p_mass,
	})


func _detach_parcel_ballistic(parcel: Dictionary, pos: Vector3, vel: Vector3, origin_kind: String, chain_id: int = 0, chain_u: float = 0.0) -> void:
	var p_mass := int(parcel.liquid_mg) + int(parcel.slush_mg)
	if p_mass <= 0:
		return
	var v_init := vel if not _section_capacity.is_empty() or vel.length_squared() > 0.04 else _eval_spine_tangent(float(parcel.u)) * (_base_ballistic_speed() * 0.65)
	var rad := clampf(pow(float(p_mass) / WATER_MG_M3, 1.0 / 3.0) * 0.55, 0.035, 0.14)
	ballistic_water_parcels.append({
		"position": pos,
		"velocity": v_init,
		"mass_mg": p_mass,
		"lots": parcel.lots.duplicate(),
		"radius_m": rad,
		"origin_kind": origin_kind,
		"chain_id": chain_id,
		"chain_u": chain_u,
	})
	last_detached_drain_mg += p_mass


func _step_ballistic_parcels(dt: float) -> void:
	if dt <= 0.0 or ballistic_water_parcels.is_empty():
		return
	var space: PhysicsDirectSpaceState3D = source_pool.get_world_3d().direct_space_state if is_instance_valid(source_pool) and source_pool.is_inside_tree() else null
	var floor_y := source_point.y if not is_instance_valid(landing_surface) or not is_instance_valid(landing_surface.engine_binding) else landing_surface.engine_binding.global_position.y
	if is_instance_valid(catchment):
		floor_y = catchment.global_position.y + catchment.waterline_y_local()
	elif is_instance_valid(source_pool):
		floor_y = maxf(0.0, source_pool.global_position.y + source_pool.waterline_y_local())
	for i in range(ballistic_water_parcels.size() - 1, -1, -1):
		var p: Dictionary = ballistic_water_parcels[i]
		var pos: Vector3 = p.position
		var vel: Vector3 = p.velocity
		var next_vel := vel + Vector3(0.0, -G_M_S2, 0.0) * dt
		var next_pos := pos + vel * dt + 0.5 * Vector3(0.0, -G_M_S2, 0.0) * dt * dt
		var hit_pos := Vector3.INF
		var hit_rec: Ledger.WorldRecord = null

		if space != null:
			var q := PhysicsRayQueryParameters3D.create(pos, next_pos)
			q.exclude = _excluded
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and hit.collider is PhysicsBody3D:
				var col := hit.collider as PhysicsBody3D
				if col is StaticBody3D or col is Pool:
					hit_pos = hit.position
					hit_rec = _book.record_for_body(col)
					if hit_rec == null and col is StaticBody3D:
						var sid := ChannelReceipt.body_id(col)
						if sid.is_empty():
							sid = "courtyard_floor/%d" % col.get_instance_id()
						hit_rec = _book.world(sid)
						if hit_rec == null:
							hit_rec = _book.create_world(sid, "courtyard_floor", col)

		if not hit_pos.is_finite() and next_pos.y <= floor_y + 0.02:
			hit_pos = Vector3(next_pos.x, floor_y, next_pos.z)
			hit_rec = catchment.record if is_instance_valid(catchment) else _find_fallback_drain_destination(hit_pos)

		if hit_pos.is_finite() and hit_rec != null:
			var settled := _settle_ballistic_parcel_to_record(p, hit_rec, hit_pos)
			if settled > 0:
				ballistic_water_parcels.remove_at(i)
				continue
		p.position = next_pos
		p.velocity = next_vel


func _find_fallback_drain_destination(pos: Vector3) -> Ledger.WorldRecord:
	if landing_surface != null and _book.world(landing_surface.world_id) == landing_surface:
		return landing_surface
	var best_rec: Ledger.WorldRecord = null
	var best_d := INF
	for rec: Ledger.WorldRecord in _book.bound_worlds():
		var b := rec.engine_binding
		if not is_instance_valid(b):
			continue
		if rec.components.has("surface") or (b is Pool and not bool(rec.components.get("water_cell", {}).get("partitioned_section", false))):
			var d := pos.distance_to(b.global_position)
			if d < best_d:
				best_d = d
				best_rec = rec
	if best_rec == null and is_instance_valid(source_pool):
		return source_pool.record
	return best_rec


func _settle_ballistic_parcel_to_record(parcel: Dictionary, dest_rec: Ledger.WorldRecord, hit_pos: Vector3) -> int:
	var p_lots: Dictionary = parcel.lots
	if p_lots.is_empty():
		return 0
	var moved := {}
	var settled_total := 0
	var keys: Array = p_lots.keys()
	keys.sort()
	for lot_id: String in keys:
		var amt := int(p_lots[lot_id])
		if amt > 0 and _book.split_lot(transit_id, dest_rec.world_id, lot_id, amt):
			moved[lot_id] = amt
			settled_total += amt
			_flying_lots[lot_id] = int(_flying_lots.get(lot_id, 0)) - amt
			if _flying_lots[lot_id] <= 0:
				_flying_lots.erase(lot_id)
	if settled_total <= 0:
		return 0
	in_flight_mg = maxi(0, in_flight_mg - settled_total)
	flushed_mg += settled_total
	if is_instance_valid(dest_rec.engine_binding) and dest_rec.engine_binding is Pool:
		(dest_rec.engine_binding as Pool).on_advected_water_deducted(-settled_total)
		# Pool level already represents the settled mass, never lay a wet
		# ground film over the free surface of the receiving reservoir.
		if dest_rec.engine_binding == catchment:
			_pool_impacts.append({"position": hit_pos, "speed_m_s": (parcel.velocity as Vector3).length(),
					"mass_mg": settled_total})
			return settled_total
	else:
		if not dest_rec.components.has("surface"):
			dest_rec.components["surface"] = {"area_m2": 196.0, "film_capacity_mg": 50_000_000}
		Flow.set_film_capacity(dest_rec, maxi(int(dest_rec.components.surface.get("film_capacity_mg", 0)), Flow.wet_mass_mg(dest_rec) + settled_total))
		Flow.adjust_film(dest_rec, moved, 1)
	var surf_area := maxf(0.25, float(dest_rec.components.get("surface", {}).get("area_m2", 12.0)))
	var wet_now := Flow.wet_mass_mg(dest_rec) if not (dest_rec.engine_binding is Pool) else (dest_rec.engine_binding as Pool).total_liquid_mg()
	_pending_drain_deposits.append({
		"world_id": dest_rec.world_id,
		"position": hit_pos,
		"mass_mg": wet_now,
		"delta_wet_mg": settled_total,
		"area_m2": surf_area,
		"thickness_m": float(wet_now) / (WATER_MG_M3 * surf_area),
		"impulse_Ns": float(settled_total) / 1_000_000.0 * (parcel.velocity as Vector3).length(),
	})
	return settled_total


func _rebuild_bin_aggregates(dt: float, sample_aero: bool) -> void:
	liquid_mg.fill(0)
	slush_mg.fill(0)
	var mobile_lots_mass := 0
	for parcel: Dictionary in _parcels:
		var b := _u_to_bin(float(parcel.u))
		var lm := int(parcel.liquid_mg)
		var sm := int(parcel.slush_mg)
		liquid_mg[b] += lm
		slush_mg[b] += sm
		mobile_lots_mass += lm + sm

	if not _section_capacity.is_empty():
		_rebuild_constrained_sections()
		return
	var v_base := _base_ballistic_speed()
	var ds := maxf(0.02, maxf(_arc_length_m, _distance_m) / float(BIN_COUNT))
	var turb_sum := 0.0
	var active_bins := 0
	var first_plug := -1
	var last_plug := -1

	for i in BIN_COUNT:
		var u_c := (float(i) + 0.5) / float(BIN_COUNT)
		var m_liq := float(liquid_mg[i])
		var m_slu := float(slush_mg[i])
		var m_sol := float(solid_ice_mg[i])
		var m_tot := m_liq + m_slu + m_sol

		if sample_aero and core_lock_ratio[i] < 0.85:
			var bin_pos := _eval_spine_point(u_c)
			var ctx := _sample_hall_aero(bin_pos)
			if not ctx.is_empty():
				_last_aero_ctx = ctx
			var swirl := float(ctx.get("swirl_mps", 0.0))
			var w_spd := (ctx.get("wind_vec", Vector3.ZERO) as Vector3).length()
			var a_turb := float(ctx.get("turbulence", 0.0))
			var t_obj := clampf(0.08 + a_turb * 0.72 + clampf((swirl + w_spd) / 9.5, 0.0, 0.65), 0.05, 0.98)
			bin_turbulence[i] = t_obj if m_tot <= 0.0 else lerpf(bin_turbulence[i], t_obj, clampf(dt * 8.0, 0.15, 1.0))

		if m_tot > 0.0:
			var slush_frac := m_slu / m_tot
			var solid_frac := m_sol / m_tot
			frazil_slush_ratio[i] = clampf(slush_frac * 1.35, 0.0, 1.0)
			if m_sol > 0.0:
				shell_ice_ratio[i] = maxf(shell_ice_ratio[i], clampf(solid_frac / 0.55, 0.0, 1.0))
			else:
				shell_ice_ratio[i] = 0.0
			# Core lock rises monotonically as remaining mobile water drops toward zero
			var lock_from_mass := smoothstep(0.55, 0.97, solid_frac)
			core_lock_ratio[i] = maxf(core_lock_ratio[i], lock_from_mass) if solid_frac > 0.45 else 0.0
			if m_liq + m_slu == 0.0 and m_sol > 0.0:
				core_lock_ratio[i] = 1.0

			var slur_block := smoothstep(0.58, 0.92, frazil_slush_ratio[i])
			var shell_block := smoothstep(0.52, 0.92, shell_ice_ratio[i])
			throat_open_ratio[i] = clampf((1.0 - core_lock_ratio[i]) * (1.0 - 0.85 * shell_block) * (1.0 - 0.92 * slur_block), 0.0, 1.0)
			if core_lock_ratio[i] >= 0.88 or throat_open_ratio[i] <= 0.08:
				throat_open_ratio[i] = 0.0

			var vol_m3 := m_liq / WATER_MG_M3 + m_slu / SLUSH_MG_M3 + m_sol / ICE_MG_M3
			var rho_eff := m_tot / maxf(1.0e-12, vol_m3)
			var lin_density := m_tot / ds
			bin_radius_m[i] = sqrt(maxf(0.0, lin_density / (PI * rho_eff)))
			bin_alive_mask[i] = 1.0

			var f_visc := pow(1.0 - minf(0.95, frazil_slush_ratio[i] * 0.95), 1.8)
			var speed_i := v_base * f_visc * throat_open_ratio[i]
			var tangent_i := _eval_spine_tangent(u_c)
			if core_lock_ratio[i] < 0.88:
				velocity[i] = tangent_i * speed_i
				if _drive_m_s >= 0.0:
					_locked_velocity[i] = velocity[i]
				elif speed_i > 0.05:
					_locked_velocity[i] = tangent_i * maxf(speed_i, 1.8)
			else:
				if _locked_velocity[i].length_squared() < 0.04:
					_locked_velocity[i] = tangent_i * v_base
				velocity[i] = _locked_velocity[i]

			if dt > 0.0 and core_lock_ratio[i] < 1.0:
				flow_phase[i] += speed_i * (1.0 - core_lock_ratio[i]) * dt
			turb_sum += bin_turbulence[i]
			active_bins += 1

			if throat_open_ratio[i] <= 0.08 and (shell_ice_ratio[i] > 0.45 or frazil_slush_ratio[i] > 0.65 or core_lock_ratio[i] >= 0.85):
				if first_plug < 0:
					first_plug = i
				last_plug = i
		else:
			shell_ice_ratio[i] = 0.0
			frazil_slush_ratio[i] = 0.0
			core_lock_ratio[i] = 0.0
			stress_ratio[i] = 0.0
			throat_open_ratio[i] = 1.0
			bin_radius_m[i] = 0.0
			bin_alive_mask[i] = 0.0
			velocity[i] = _eval_spine_tangent(u_c) * v_base

	last_turbulence_mean = (turb_sum / float(active_bins)) if active_bins > 0 else 0.08
	if first_plug >= 0:
		# Expand contiguous blocked span around first_plug
		var end_p := first_plug
		while end_p + 1 < BIN_COUNT and bin_alive_mask[end_p + 1] > 0.5 and throat_open_ratio[end_p + 1] <= 0.08:
			end_p += 1
		plug_blocked = true
		plug_bin_start = first_plug
		plug_bin_end = end_p
		plug_position = _eval_spine_point(float(first_plug) / float(BIN_COUNT))
	else:
		plug_blocked = false
		plug_bin_start = -1
		plug_bin_end = -1
		_plug_deflected_mg = 0
		_active_drain_chain_id = 0


## Apply continuous T x Pi_cool cooling flux across in-flight stream bins.
func apply_cooling_flux(
	host_node: Node3D,
	account: Ledger.AccountRecord,
	operation: String,
	max_cooling_uJ: int,
	dt: float,
	freeze_center: Vector3,
	freeze_radius: float,
	aero_ctx: Dictionary = {},
	readout_bus: Object = null,
	meta: Dictionary = {},
	receipt_queue: ChannelReceipt.TickQueue = null,
	porosity_air: float = -1.0
) -> Dictionary:
	if closed or _holder == null or _book == null or max_cooling_uJ < FUSION_UJ_PER_MG or in_flight_mg <= 0:
		return {"frozen_mg": 0, "slush_added_mg": 0, "solid_added_mg": 0, "spent_uJ": 0}
	if is_instance_valid(readout_bus):
		_last_readout_bus = weakref(readout_bus)
		_last_readout_meta = meta.duplicate(true)
	if is_instance_valid(host_node):
		_host_node = host_node
	if not aero_ctx.is_empty():
		_last_aero_ctx = aero_ctx
	if porosity_air >= 0.0:
		_last_frozen_porosity = clampf(porosity_air, 0.0, 0.90)
	_last_step_dt = dt if dt > 0.0 else _last_step_dt
	_rebuild_bin_aggregates(0.0, true)

	# Compute radial coupling weight per bin
	var weights := PackedFloat32Array()
	weights.resize(BIN_COUNT)
	var total_w := 0.0
	var active_cool_bins := 0
	var max_possible_uJ := max_cooling_uJ
	if account != null:
		max_possible_uJ = mini(max_cooling_uJ, account.available_micro)
	var eff_rad := freeze_radius if is_finite(freeze_radius) and freeze_radius > 0.0 else INF

	for i in BIN_COUNT:
		var m_mob := int(liquid_mg[i]) + int(slush_mg[i])
		if m_mob <= 0:
			weights[i] = 0.0
			continue
		var p_i := _eval_spine_point((float(i) + 0.5) / float(BIN_COUNT))
		var d := p_i.distance_to(freeze_center) if freeze_center.is_finite() else 0.0
		if d > eff_rad:
			weights[i] = 0.0
			continue
		var w := 1.0 if not is_finite(eff_rad) else clampf(1.0 - (d / maxf(0.15, eff_rad)) * 0.65, 0.25, 1.0)
		if not _section_capacity.is_empty():
			# A fixed exterior heat sink. Partition incident power by
			# exposed area, with increasing resistance through the wall.
			var wall := maxf(0.0, bin_radius_m[i] - core_radius_m[i])
			w *= bin_radius_m[i] * _section_length[i]
			total_w += w
			weights[i] = w / (1.0 + wall / 0.115)
		else:
			weights[i] = w
			total_w += w
		active_cool_bins += 1

	if total_w <= 0.0 or max_possible_uJ < FUSION_UJ_PER_MG:
		return {"frozen_mg": 0, "slush_added_mg": 0, "solid_added_mg": 0, "spent_uJ": 0}

	var dt_eff := maxf(dt, 1.0 / 60.0)
	var l_char := maxf(0.08, maxf(_arc_length_m, _distance_m) / float(BIN_COUNT))
	var pi_sum := 0.0
	var pi_count := 0
	var total_slush_added := 0
	var total_solid_added := 0
	var total_spent_uJ := 0
	var bin_new_solid: Array[int] = []
	bin_new_solid.resize(BIN_COUNT)
	bin_new_solid.fill(0)
	var bin_flash_gate: Array[float] = []
	bin_flash_gate.resize(BIN_COUNT)
	bin_flash_gate.fill(0.0)

	# Spend thermal budget bin-by-bin proportionally to radial cooling weight
	var uJ_left := max_possible_uJ
	for i in BIN_COUNT:
		if weights[i] <= 0.0 or uJ_left < FUSION_UJ_PER_MG or int(liquid_mg[i]) + int(slush_mg[i]) <= 0:
			continue
		var allot_uJ := mini(uJ_left, roundi(float(max_possible_uJ) * weights[i] / total_w))
		if allot_uJ < FUSION_UJ_PER_MG and uJ_left >= FUSION_UJ_PER_MG and int(liquid_mg[i]) > 0:
			allot_uJ = FUSION_UJ_PER_MG
		@warning_ignore("integer_division")
		var max_mg := allot_uJ / FUSION_UJ_PER_MG
		var m_liq_i := int(liquid_mg[i])
		var m_slu_i := int(slush_mg[i])
		var speed_i := maxf(0.25, velocity[i].length())
		var t_flow := l_char / speed_i
		var q_dot_uJ_s := float(maxi(allot_uJ, FUSION_UJ_PER_MG)) / dt_eff
		var t_freeze := float(maxi(1, m_liq_i + m_slu_i) * FUSION_UJ_PER_MG) / maxf(1.0, q_dot_uJ_s)
		var pi_cool := t_flow / maxf(1.0e-5, t_freeze)
		pi_sum += pi_cool
		_bin_pi_cool[i] = pi_cool
		pi_count += 1

		var flash_gate := smoothstep(0.95, 2.40, pi_cool)
		bin_flash_gate[i] = flash_gate
		var turb_mix := smoothstep(0.25, 0.68, bin_turbulence[i])
		var f_frazil := turb_mix * (1.0 - flash_gate) if _section_capacity.is_empty() else 0.0

		var dm_freeze := mini(m_liq_i, max_mg)
		var spend_uJ := dm_freeze * FUSION_UJ_PER_MG
		if dm_freeze > 0 and account != null:
			var op_bin := "%s/b%d_%d" % [operation, i, Engine.get_physics_frames()]
			if not account.spend(op_bin, "thermal_J", spend_uJ):
				continue
		uJ_left -= spend_uJ
		total_spent_uJ += spend_uJ

		var dm_slush := roundi(float(dm_freeze) * f_frazil)
		var dm_solid_new := dm_freeze - dm_slush

		# Move liquid -> slush / solid inside parcels residing in bin i
		var slush_rem := dm_slush
		var solid_rem := dm_solid_new
		for p_idx in range(_parcels.size() - 1, -1, -1):
			if _u_to_bin(float(_parcels[p_idx].u)) != i:
				continue
			var p: Dictionary = _parcels[p_idx]
			if slush_rem > 0 and int(p.liquid_mg) > 0:
				var take_s := mini(slush_rem, int(p.liquid_mg))
				p.liquid_mg = int(p.liquid_mg) - take_s
				p.slush_mg = int(p.slush_mg) + take_s
				slush_rem -= take_s
				total_slush_added += take_s
			if solid_rem > 0 and int(p.liquid_mg) > 0:
				var take_sol := mini(solid_rem, int(p.liquid_mg))
				p.liquid_mg = int(p.liquid_mg) - take_sol
				var taken_lots := _split_lots_dict(p.lots, take_sol)
				_merge_lots_dict(_solid_lots[i], taken_lots)
				solid_ice_mg[i] += take_sol
				solid_rem -= take_sol
				bin_new_solid[i] += take_sol
				total_solid_added += take_sol
			# Under flash freeze or dense crystal packing, already-latent-paid slush consolidates to solid ice (0 extra thermal J)
			var consolidate_f := flash_gate if flash_gate > 0.2 else smoothstep(0.62, 0.94, frazil_slush_ratio[i]) * 0.45
			if consolidate_f > 0.05 and int(p.slush_mg) > 0:
				var take_con := mini(int(p.slush_mg), roundi(float(p.slush_mg) * consolidate_f))
				if flash_gate >= 0.92 or (allot_uJ >= (m_liq_i + m_slu_i) * FUSION_UJ_PER_MG):
					take_con = int(p.slush_mg)
				if take_con > 0:
					p.slush_mg = int(p.slush_mg) - take_con
					var con_lots := _split_lots_dict(p.lots, take_con)
					_merge_lots_dict(_solid_lots[i], con_lots)
					solid_ice_mg[i] += take_con
					bin_new_solid[i] += take_con
					total_solid_added += take_con
			if int(p.liquid_mg) + int(p.slush_mg) <= 0:
				_parcels.remove_at(p_idx)

		if flash_gate >= 0.85:
			core_lock_ratio[i] = maxf(core_lock_ratio[i], flash_gate)
			if int(liquid_mg[i]) - dm_freeze <= 0:
				core_lock_ratio[i] = 1.0

	last_pi_cool_mean = (pi_sum / float(pi_count)) if pi_count > 0 else 0.0
	_rebuild_bin_aggregates(0.0, false)

	if not _section_capacity.is_empty():
		# Exterior cooling can expand outward. No fictitious sealed pressure.
		_maybe_detach_fully_frozen(readout_bus, meta, receipt_queue)
		publish_step(readout_bus, meta)
		return {"frozen_mg": total_solid_added, "slush_added_mg": 0, "solid_added_mg": total_solid_added,
				"spent_uJ": total_spent_uJ, "pi_cool_mean": last_pi_cool_mean}

	# Compute hydrostatic axial confinement overpressure stress_ratio[i] (Pascal's law inside sealed shell!)
	for i in BIN_COUNT:
		if bin_alive_mask[i] < 0.5:
			stress_ratio[i] = 0.0
			continue
		var min_left := 1.0
		for jl in range(i - 1, -1, -1):
			if bin_alive_mask[jl] < 0.5:
				break
			min_left = minf(min_left, throat_open_ratio[jl])
			if min_left <= 0.15:
				break
		var min_right := 1.0
		for jr in range(i + 1, BIN_COUNT):
			if bin_alive_mask[jr] < 0.5:
				break
			min_right = minf(min_right, throat_open_ratio[jr])
			if min_right <= 0.15:
				break
		var confined := clampf(1.0 - maxf(min_left, min_right), 0.0, 1.0)
		if shell_ice_ratio[i] > 0.25 and liquid_mg[i] > 0 and confined > 0.25 and bin_flash_gate[i] < 0.85:
			var total_bin := maxf(1.0, float(liquid_mg[i] + slush_mg[i] + solid_ice_mg[i]))
			var d_stress := (float(bin_new_solid[i]) / total_bin) * confined * (1.0 - bin_flash_gate[i]) * 5.2
			stress_ratio[i] = clampf(stress_ratio[i] + d_stress, 0.0, 1.0)
			if stress_ratio[i] > 0.58:
				_bleed_overpressure_weep(i)
		elif bin_flash_gate[i] >= 0.85:
			# Free flash-freeze never manufactures fake cracks
			stress_ratio[i] = 0.0

	# Check whether all active bins (or an entire frozen segment without active upstream/downstream liquid) should detach immediately
	_maybe_detach_fully_frozen(readout_bus, meta, receipt_queue)
	if is_instance_valid(readout_bus):
		publish_step(readout_bus, meta)

	return {
		"frozen_mg": total_slush_added + total_solid_added,
		"slush_added_mg": total_slush_added,
		"solid_added_mg": total_solid_added,
		"spent_uJ": total_spent_uJ,
		"pi_cool_mean": last_pi_cool_mean,
	}


func _bleed_overpressure_weep(bin_idx: int) -> void:
	for p_idx in range(_parcels.size() - 1, -1, -1):
		if _u_to_bin(float(_parcels[p_idx].u)) != bin_idx:
			continue
		var p: Dictionary = _parcels[p_idx]
		var avail := int(p.liquid_mg)
		if avail < 5_000:
			continue
		var bleed_mg := mini(avail, maxi(2_000, roundi(float(avail) * 0.025)))
		p.liquid_mg = avail - bleed_mg
		var bleed_lots := _split_lots_dict(p.lots, bleed_mg)
		var pos := _eval_spine_point(float(p.u))
		var drop_r := pow(0.75 * float(bleed_mg) / (PI * WATER_MG_M3), 1.0 / 3.0)
		# Bleeding relieves pressure in proportion to the escaping volume
		# versus expansion of the frozen fraction. Avoid a leak every tick.
		var expansion := float(solid_ice_mg[bin_idx]) * (WATER_MG_M3 / ICE_MG_M3 - 1.0)
		stress_ratio[bin_idx] = maxf(0.0, stress_ratio[bin_idx] -
				5.2 * float(bleed_mg) / maxf(1.0, expansion))
		ballistic_water_parcels.append({
			"position": pos,
			"velocity": velocity[bin_idx] + Vector3.DOWN * sqrt(2.0 * G_M_S2 * drop_r),
			"mass_mg": bleed_mg,
			"lots": bleed_lots,
			"radius_m": drop_r,
			"origin_kind": "overpressure_weep",
		})
		if int(p.liquid_mg) + int(p.slush_mg) <= 0:
			_parcels.remove_at(p_idx)
		break


func _maybe_detach_fully_frozen(readout_bus: Object, meta: Dictionary, receipt_queue: ChannelReceipt.TickQueue) -> void:
	var live_bins := 0
	var locked_bins := 0
	var first_locked := -1
	var last_locked := -1
	var mobile_rem := 0
	for i in BIN_COUNT:
		if bin_alive_mask[i] > 0.5:
			live_bins += 1
			mobile_rem += int(liquid_mg[i]) + int(slush_mg[i])
			if (not _section_capacity.is_empty() or core_lock_ratio[i] >= 0.85) and solid_ice_mg[i] > 0:
				locked_bins += 1
				if first_locked < 0:
					first_locked = i
				last_locked = i
	# A held column has no upstream shear. Do not transfer an unpaid liquid
	# core to a solid or lose a last, still mobile, end section.
	if _drive_m_s == 0.0 or not _section_capacity.is_empty():
		if mobile_rem > 0:
			return
		# Separate slugs have no shared material, hence no shared collider.
		var end := last_locked
		while end >= first_locked and first_locked >= 0:
			var begin := end
			while begin > first_locked and solid_ice_mg[begin - 1] > 0:
				begin -= 1
			var body := detach_frozen_span_to_rigid(_host_node, begin, end, readout_bus, meta, receipt_queue)
			if is_instance_valid(body):
				spawned_frozen_rigids.append(body)
			end = begin - 1
			while end >= 0 and solid_ice_mg[end] <= 0:
				end -= 1
		return
	if first_locked >= 0 and (mobile_rem == 0 or locked_bins >= maxi(1, live_bins - 1)):
		var proxy := detach_frozen_span_to_rigid(_host_node, first_locked, last_locked, readout_bus, meta, receipt_queue)
		if is_instance_valid(proxy):
			spawned_frozen_rigids.append(proxy)


## Spawn an unanchored dynamic RigidProxy for frozen span [i_a, i_b] inheriting true
## mass-weighted linear and angular momentum (gravity_scale = 1.0, never zeroed!).
func detach_frozen_span_to_rigid(
	host_node: Node3D,
	i_a: int,
	i_b: int,
	readout_bus: Object = null,
	meta: Dictionary = {},
	receipt_queue: ChannelReceipt.TickQueue = null,
	cost_uJ: int = 0
) -> Rigid:
	if _holder == null or _book == null:
		return null
	var ia := clampi(i_a, 0, BIN_COUNT - 1)
	var ib := clampi(i_b, ia, BIN_COUNT - 1)
	var span_lots := {}
	var span_mass := 0
	var bin_masses := []
	var bin_positions: Array[Vector3] = []
	var bin_vels: Array[Vector3] = []
	var apertures := PackedFloat32Array()
	var bin_radii := PackedFloat32Array()
	var bin_stress := PackedFloat32Array()
	var bin_turb := PackedFloat32Array()
	var bin_phase := PackedFloat32Array()

	for i in range(ia, ib + 1):
		var m_s := int(solid_ice_mg[i])
		var m_mob := 0
		# Consolidate any remaining slush/liquid inside locked bins too
		for p_idx in range(_parcels.size() - 1, -1, -1):
			if _u_to_bin(float(_parcels[p_idx].u)) == i:
				var p: Dictionary = _parcels[p_idx]
				var pm := int(p.liquid_mg) + int(p.slush_mg)
				m_mob += pm
				_merge_lots_dict(_solid_lots[i], p.lots)
				_parcels.remove_at(p_idx)
		var m_tot := m_s + m_mob
		if m_tot <= 0:
			continue
		var u_c := (float(i) + 0.5) / float(BIN_COUNT)
		var pos_i := _eval_spine_point(u_c)
		var vel_i := _locked_velocity[i] if _locked_velocity[i].length_squared() > 0.04 else _eval_spine_tangent(u_c) * _base_ballistic_speed()
		if not _section_capacity.is_empty():
			vel_i = Vector3.ZERO
		span_mass += m_tot
		bin_masses.append(float(m_tot))
		bin_positions.append(pos_i)
		bin_vels.append(vel_i)
		if not _section_capacity.is_empty():
			apertures.append(core_radius_m[i])
		bin_radii.append(maxf(0.04, bin_radius_m[i]))
		bin_stress.append(stress_ratio[i])
		bin_turb.append(bin_turbulence[i])
		bin_phase.append(flow_phase[i])
		_merge_lots_dict(span_lots, _solid_lots[i])

	if span_mass < 5 or bin_positions.is_empty():
		return null

	var frozen_id := transit_id + "/frozen_arch"
	var suffix := 1
	while _book.world(frozen_id) != null:
		frozen_id = "%s/frozen_arch_%d" % [transit_id, suffix]
		suffix += 1

	var proxy := Rigid.new()
	if receipt_queue:
		proxy.receipts = receipt_queue
	var holder := _book.create_world(frozen_id, "flash_freeze:" + transit_id, proxy)
	if not holder:
		proxy.queue_free()
		return null

	var moved_total := 0
	var lot_keys: Array = span_lots.keys()
	lot_keys.sort()
	for lot_id: String in lot_keys:
		var take := mini(int(span_lots[lot_id]), int(_holder.content.lot.get(lot_id, 0)))
		if take > 0 and _book.split_lot(transit_id, frozen_id, lot_id, take):
			moved_total += take
			_flying_lots[lot_id] = int(_flying_lots.get(lot_id, 0)) - take
			if _flying_lots[lot_id] <= 0:
				_flying_lots.erase(lot_id)

	if moved_total < 5:
		if moved_total > 0:
			_book.merge_lots(frozen_id, transit_id)
		proxy.queue_free()
		return null

	# Clear moved bins & update accounting
	for i in range(ia, ib + 1):
		solid_ice_mg[i] = 0
		_solid_lots[i].clear()
		core_lock_ratio[i] = 0.0
		shell_ice_ratio[i] = 0.0
		frazil_slush_ratio[i] = 0.0
		stress_ratio[i] = 0.0
		throat_open_ratio[i] = 1.0
		bin_alive_mask[i] = 0.0
	in_flight_mg = maxi(0, in_flight_mg - moved_total)
	flushed_mg += moved_total
	if ia > 0:
		_severed_break_u = maxf(_severed_break_u, float(ia) / float(BIN_COUNT)) if _severed_break_u >= 0.0 else float(ia) / float(BIN_COUNT)

	# Compute exact mass-weighted centroid, linear velocity, and angular velocity
	var centroid := Vector3.ZERO
	var v_com := Vector3.ZERO
	for k in bin_positions.size():
		centroid += bin_positions[k] * float(bin_masses[k])
		v_com += bin_vels[k] * float(bin_masses[k])
	centroid /= float(span_mass)
	v_com /= float(span_mass)

	var ang_mom := Vector3.ZERO
	var inertia_scalar := 0.0
	for k in bin_positions.size():
		var r_v := bin_positions[k] - centroid
		ang_mom += r_v.cross((bin_vels[k] - v_com) * float(bin_masses[k]))
		inertia_scalar += float(bin_masses[k]) * maxf(0.02, r_v.length_squared())
	var omega := (ang_mom / maxf(1.0e-3, inertia_scalar)).limit_length(6.5)


	var parent := host_node if is_instance_valid(host_node) else _host_node
	if not is_instance_valid(parent):
		if is_instance_valid(_target) and _target.get_parent():
			parent = _target.get_parent()
		elif is_instance_valid(source_pool) and source_pool.get_parent():
			parent = source_pool.get_parent()
	if is_instance_valid(parent):
		parent.add_child(proxy)
	proxy.global_position = centroid
	proxy.name = "FrozenCurvedArch_%d" % proxy.get_instance_id()
	var local_pts := PackedVector3Array()
	var cuts: Array[Dictionary] = []
	var stride := maxi(1, ceili(float(bin_positions.size()) / 8.0))
	for k in range(0, bin_positions.size()):
		local_pts.append(bin_positions[k] - centroid)
	var seg_i := 0
	while seg_i < bin_positions.size():
		var seg_end := mini(bin_positions.size() - 1, seg_i + stride)
		var p0 := local_pts[seg_i]
		var p1 := local_pts[seg_end]
		var mid := (p0 + p1) * 0.5
		var seg_vec := p1 - p0
		var seg_len := maxf(0.12, seg_vec.length())
		var seg_r := maxf(0.05, bin_radii[seg_i])
		var seg_basis := Rigid._axis_basis(seg_vec if seg_vec.length_squared() > 1.0e-5 else Vector3.UP)
		var box_sz := Vector3(seg_r * 2.0, seg_len, seg_r * 2.0)
		var cut := Rigid.box_part(box_sz, Transform3D(seg_basis, mid))
		cut.initial_size = box_sz
		cut.axial_samples = Vector2i(seg_i, seg_end)
		cut.weight = maxf(1.0, float(bin_masses[seg_i]))
		cuts.append(cut)
		if seg_end >= bin_positions.size() - 1:
			break
		seg_i = seg_end
	proxy._seams.clear()
	for s in cuts.size() - 1:
		proxy._seams.append(Vector2i(s, s + 1))
	proxy._bind(_book, holder, cuts, moved_total, 1, "ice")
	proxy._init_section_neck_arrays(moved_total)
	holder.components.porosity_air = clampf(_last_frozen_porosity, 0.0, 0.90)
	var tube_dict := {
		"spine_points": local_pts, "bin_core_r_m": apertures,
		"bin_r_m": bin_radii,
		"bin_stress": bin_stress,
		"bin_turbulence": bin_turb,
		"bin_flow_phase": bin_phase,
		"porosity_air": clampf(_last_frozen_porosity, 0.0, 0.90),
	}
	holder.geometry.merge({
		"curved_arch": true,
		"spine_points": local_pts,
		"volumetric_stream_tube": tube_dict,
		"frozen_from_transit": transit_id,
		"size_m": proxy.collider_local_aabb().size,
	}, true)

	proxy.freeze = false
	proxy.gravity_scale = 1.0
	proxy.linear_velocity = v_com
	proxy.angular_velocity = omega
	proxy.failure_threshold = 2.0
	proxy.fracture_capacity_N = 80.0
	proxy.fracture_moment_Nm = 16.0

	_rebuild_bin_aggregates(0.0, false)
	if in_flight_mg <= 0 and ready_mg() <= 0 and ballistic_water_parcels.is_empty():
		_rate_mg_s = 0.0
		if total_drawn_mg > 0 and _parcels.is_empty():
			closed = true

	if receipt_queue:
		receipt_queue.enqueue(ChannelReceipt.committed(frozen_id + "/phase", transit_id, frozen_id,
			"phase_change", "thermal", {"position": centroid}, {"provenance_mode": "flash_freeze_arch"},
			{"medium_profile": "ice", "ice_delta_mg": moved_total, "latent_micro_J": cost_uJ}))
	publish_step(readout_bus, meta)
	_publish(readout_bus, &"body_custody", {
		"world_id": frozen_id, "medium": "ice", "phase": "flash_freeze_arch",
		"body_mount": proxy.get_instance_id(), "locus": centroid, "aim": target_point,
		"bodies": [centroid], "velocities": [v_com],
		"masses_kg": [float(moved_total) / 1_000_000.0],
		"angular_velocity": omega, "freeze_front_progress": 1.0,
		"porosity_air": _last_frozen_porosity,
		"solid_tube": tube_dict,
	}, meta)

	return proxy


# Outer limits in the same cell-centred coordinates as the readout. The
# occupancy mask still decides every interior gap.
func _occupied_extent() -> Vector2:
	var lo := 1.0
	var hi := 0.0
	if not _section_capacity.is_empty():
		# The leading/trailing cells can be partially occupied between
		# physics ticks. Do not advance the tip in whole bin lengths.
		for i in BIN_COUNT:
			if bin_alive_mask[i] < 0.5:
				continue
			var fill := 1.0 if solid_ice_mg[i] > 0 else core_fill[i]
			var from_back := _rate_mg_s <= 0 and i + 1 < BIN_COUNT and bin_alive_mask[i + 1] > 0.0
			lo = minf(lo, (i - 0.5 + (1.0 - fill if from_back else 0.0)) / (BIN_COUNT - 1))
			hi = maxf(hi, (i - 0.5 + (1.0 if from_back else fill)) / (BIN_COUNT - 1))
		return Vector2(lo, hi).clamp(Vector2.ZERO, Vector2.ONE) if lo < hi else Vector2(0, 1)
	for parcel: Dictionary in _parcels:
		var u := float(parcel.u)
		lo = minf(lo, u)
		hi = maxf(hi, u)
	for i in BIN_COUNT:
		if solid_ice_mg[i] > 0:
			lo = minf(lo, float(i) / BIN_COUNT)
			hi = maxf(hi, float(i + 1) / BIN_COUNT)
	if lo >= hi:
		return Vector2(0, 1)
	var ends := (Vector2(lo, hi) * BIN_COUNT - Vector2(0.5, 0.5)) / (BIN_COUNT - 1)
	return ends.clamp(Vector2.ZERO, Vector2.ONE)


func publish_step(readout_bus: Object, meta: Dictionary) -> void:
	if is_instance_valid(readout_bus):
		_last_readout_bus = weakref(readout_bus)
		_last_readout_meta = meta.duplicate(true)
	var active := not closed and (_rate_mg_s > 0.0 or in_flight_mg > 0 or arrived_mg > 0 or not ballistic_water_parcels.is_empty())
	var speed := _transport_speed()
	var area := _rate_mg_s / (WATER_MG_M3 * speed) if speed > 0.0 else 0.0
	var progress := 1.0 if arrived_mg > 0 else 0.0
	if not _parcels.is_empty() and arrived_mg == 0:
		progress = clampf(float(_parcels[0].u), 0.0, 1.0)
	var spine_full: Array = []
	if _drive_m_s >= 0.0:
		# Sample at the mass centres also used at the rigid handoff. Using
		# cell edges here would rescale every material coordinate at release.
		for i in BIN_COUNT:
			spine_full.append(_eval_spine_point((float(i) + 0.5) / float(BIN_COUNT)))
	else:
		spine_full = Array(sample_spine_full(BIN_COUNT))
	var bp_out: Array = []
	for bp: Dictionary in ballistic_water_parcels:
		bp_out.append({
			"position": bp.position,
			"velocity": bp.velocity,
			"mass_mg": int(bp.mass_mg),
			"radius_m": float(bp.get("radius_m", 0.05)),
			"origin_kind": String(bp.get("origin_kind", "")),
			"chain_id": int(bp.get("chain_id", 0)),
			"chain_u": float(bp.get("chain_u", 0.0)),
		})
	_publish(readout_bus, &"flow_transfer", {
		"stream_id": transit_id,
		"medium": "water", "source_id": source_id, "target_id": target_id,
		"target_medium": meta.get("target_medium", ""),
		"source_point": source_point, "arch_point": arch_point, "target_point": target_point,
		"transferred_mg": arrived_mg, "in_flight_mg": in_flight_mg,
		"rate_mg_s": _rate_mg_s, "thickness_m": sqrt(area / PI), "progress": progress,
		"active": active,
		"arc_length_m": maxf(_arc_length_m, _distance_m),
		"turbulence_mean": last_turbulence_mean,
		"pi_cool_mean": last_pi_cool_mean,
		"plug_blocked": plug_blocked,
		"plug_position": plug_position,
		"spine_points": spine_full,
		"bin_r_m": bin_radius_m,
		"bin_shell_ice": shell_ice_ratio,
		"bin_core_r_m": core_radius_m,
		"bin_core_fill": core_fill,
		"bin_speed_m_s": axial_speed_m_s,
		"bin_frazil_slush": frazil_slush_ratio,
		"bin_core_lock": core_lock_ratio,
		"bin_turbulence": bin_turbulence,
		"bin_flow_phase": flow_phase,
		"bin_stress_ratio": stress_ratio,
		"bin_alive_mask": bin_alive_mask,
		"exact_occupancy": _drive_m_s >= 0.0,
		"mobile_extent": _occupied_extent() if _drive_m_s >= 0.0 else Vector2(0, 1),
		"ballistic_parcels": bp_out,
		"surface_impacts": _pool_impacts.duplicate(true),
		"catchment_id": catchment.record.world_id if is_instance_valid(catchment) and catchment.record else "",
		"porosity_air": meta.get("porosity_air", _last_frozen_porosity),
		"latent_flux_w": meta.get("latent_flux_w", 0.0),
	}, meta)
	_pool_impacts.clear()
	if _deposited_step_mg > 0:
		_landing_area_m2 = maxf(0.025, float(landing_surface.components.surface.get("area_m2", 0.025)))
		var wet := Flow.liquid_film_mg(landing_surface)
		_publish_deposit(readout_bus, meta, wet, float(wet) / (WATER_MG_M3 * _landing_area_m2),
			landing_surface.world_id)
	elif arrived_mg > 0 and _distance_m > DIRECT_M and not landing_surface and _section_capacity.is_empty():
		# Transient contact over untracked terrain carries no deposited mass.
		_landing_area_m2 = maxf(_landing_area_m2, 0.025 + area)
		_publish_deposit(readout_bus, meta, 0, minf(0.0015, float(arrived_mg) / (WATER_MG_M3 * _landing_area_m2)))

	for sp_ev: Dictionary in _pending_plug_splash_events:
		_publish(readout_bus, &"contact_settlement", {
			"world_id": transit_id,
			"event": "plug_block_splash",
			"response": "water_splash",
			"medium": "water",
			"position": sp_ev.position,
			"normal": sp_ev.normal,
			"actor_hit": false,
			"impulse_Ns": sp_ev.impulse_Ns,
			"mass_mg": sp_ev.mass_mg,
		}, meta)
	_pending_plug_splash_events.clear()

	for dp: Dictionary in _pending_drain_deposits:
		_publish(readout_bus, &"surface_deposit", {
			"world_id": dp.world_id,
			"source_world_id": transit_id,
			"medium": "water",
			"mode": "stream_drain",
			"position": dp.position,
			"mass_mg": dp.mass_mg,
			"wet_mass_mg": dp.mass_mg,
			"delta_wet_mg": dp.delta_wet_mg,
			"area_m2": dp.area_m2,
			# Wetted footprint of this increment at the same 0.2 mm film
			# depth as landing deposits, bounded by the receiving surface.
			"radius_m": sqrt(minf(dp.area_m2, float(dp.delta_wet_mg) / (0.0002 * WATER_MG_M3)) / PI),
			"thickness_m": dp.thickness_m,
		}, meta)
		_publish(readout_bus, &"contact_settlement", {
			"world_id": transit_id,
			"event": "water_splash",
			"response": "water_splash",
			"medium": "water",
			"position": dp.position,
			"normal": Vector3.UP,
			"actor_hit": false,
			"impulse_Ns": dp.impulse_Ns,
			"mass_mg": dp.delta_wet_mg,
		}, meta)
	_pending_drain_deposits.clear()


func _publish_deposit(bus: Object, meta: Dictionary, mass_mg: int, thickness: float, surface_id := "") -> void:
	_publish(bus, &"surface_deposit", {"world_id": transit_id if surface_id.is_empty() else surface_id, "medium": "water",
		"position": meta.get("landing_point", target_point), "area_m2": _landing_area_m2,
		"mass_mg": mass_mg, "thickness_m": thickness}, meta)


func flush_on_abort(ledger: Ledger, queue: ChannelReceipt.TickQueue, readout_bus: Object, meta: Dictionary) -> int:
	if not _holder or closed or ledger != _book:
		return 0
	var returned := Flow.total_mg(_holder.content.lot)
	if returned > 0:
		var source := ledger.world(source_id)
		if is_instance_valid(source_pool) and source_pool.is_inside_tree() and source_pool.record == source \
				and ledger.merge_lots(transit_id, source_id):
			source_pool.on_advected_water_deducted(0)
			if queue:
				queue.enqueue(ChannelReceipt.committed(transit_id + "/return", transit_id, source_id,
					"material_flow", "material", {"position": source_point},
					{"reason": "advection_closed"}, {"transferred_mg": returned}))
		else:
			# The ledger holder remains as a wet surface if the source is gone.
			Flow.set_film_capacity(_holder, returned)
			Flow.adjust_film(_holder, _holder.content.lot, 1)
			_holder.components.medium_profile = "water"
			_holder.geometry.position = meta.get("landing_point", target_point)
			_landing_area_m2 = maxf(0.025, _landing_area_m2)
			_publish_deposit(readout_bus, meta, returned, float(returned) / (WATER_MG_M3 * _landing_area_m2))
	flushed_mg += in_flight_mg
	in_flight_mg = 0
	arrived_mg = 0
	_deposited_step_mg = 0
	_rate_mg_s = 0.0
	_parcels.clear()
	ballistic_water_parcels.clear()
	_init_bins()
	_flying_lots.clear()
	plug_blocked = false
	plug_bin_start = -1
	plug_bin_end = -1
	_plug_deflected_mg = 0
	closed = true
	publish_step(readout_bus, meta)
	return returned


func overlaps_live_spine(center: Vector3, radius: float) -> bool:
	for i in BIN_COUNT:
		if bin_alive_mask[i] > 0.0:
			var from := _eval_spine_point(float(i) / BIN_COUNT)
			var to := _eval_spine_point(float(i + 1) / BIN_COUNT)
			if Geometry3D.get_closest_point_to_segment(center, from, to).distance_to(center) <= radius + bin_radius_m[i]:
				return true
	return false


static func find_freezable_streams(book: Ledger, center: Vector3, radius: float) -> Array[AdvectedGatherStream]:
	var out: Array[AdvectedGatherStream] = []
	for i in range(_active_streams.size() - 1, -1, -1):
		var s: AdvectedGatherStream = _active_streams[i].get_ref() as AdvectedGatherStream
		if not s or s.closed or s._book != book or not is_instance_valid(s.source_pool):
			if not s or s.closed:
				_active_streams.remove_at(i)
			continue
		if s.in_flight_mg <= 0:
			continue
		if s._min_distance_to_spine(center) <= radius:
			out.append(s)
	return out


func sample_curved_spine(segment_count: int = 5) -> PackedVector3Array:
	var segs := clampi(segment_count, 4, 8)
	var pts := PackedVector3Array()
	pts.resize(segs + 1)
	for i in range(segs + 1):
		var t := clampf(lerpf(0.08, 0.92, float(i) / float(segs)), 0.0, 1.0)
		pts[i] = _eval_spine_point(t)
	return pts


func sample_spine_full(sample_count: int = BIN_COUNT) -> PackedVector3Array:
	var n := maxi(4, sample_count)
	var pts := PackedVector3Array()
	pts.resize(n + 1)
	for i in range(n + 1):
		pts[i] = _eval_spine_point(float(i) / float(n))
	return pts


func _min_distance_to_spine(point: Vector3) -> float:
	if not point.is_finite():
		return 0.0
	var best := INF
	for pt: Vector3 in sample_curved_spine(5):
		best = minf(best, pt.distance_to(point))
	return best


## Flash-freeze in-flight liquid stream mid-air into a curved compound RigidProxy under free gravity
## with real mass-weighted momentum inheritance (0 mg conservation!).
func freeze_in_flight_to_rigid(
	host_node: Node3D,
	account: Ledger.AccountRecord,
	operation: String,
	freeze_center: Vector3,
	freeze_radius: float,
	porosity_air: float = 0.0,
	readout_bus: Object = null,
	meta: Dictionary = {},
	receipt_queue: ChannelReceipt.TickQueue = null
) -> Rigid:
	if closed or _holder == null or _book == null or in_flight_mg < 5:
		return null
	if freeze_center.is_finite() and is_finite(freeze_radius) and _min_distance_to_spine(freeze_center) > freeze_radius:
		return null
	if is_instance_valid(readout_bus):
		_last_readout_bus = weakref(readout_bus)
		_last_readout_meta = meta.duplicate(true)
	if is_instance_valid(host_node):
		_host_node = host_node
	_last_frozen_porosity = clampf(porosity_air, 0.0, 0.90)
	_rebuild_bin_aggregates(0.0, true)

	var freeze_mg := in_flight_mg
	if account != null:
		@warning_ignore("integer_division")
		freeze_mg = mini(in_flight_mg, account.available_micro / FUSION_UJ_PER_MG)
	if freeze_mg < 5:
		return null
	var cost_uJ := freeze_mg * FUSION_UJ_PER_MG
	if account != null and not account.spend(operation, "thermal_J", cost_uJ):
		return null

	# Freeze all mobile parcels inside their instantaneous bins cleanly (stress_ratio == 0.0!)
	var remaining := freeze_mg
	var min_bin := BIN_COUNT
	var max_bin := -1
	for p_idx in range(_parcels.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var p: Dictionary = _parcels[p_idx]
		var b := _u_to_bin(float(p.u))
		var p_avail := int(p.liquid_mg) + int(p.slush_mg)
		var take := mini(remaining, p_avail)
		if take <= 0:
			continue
		var from_liq := mini(take, int(p.liquid_mg))
		p.liquid_mg = int(p.liquid_mg) - from_liq
		p.slush_mg = int(p.slush_mg) - (take - from_liq)
		var taken_lots := _split_lots_dict(p.lots, take)
		_merge_lots_dict(_solid_lots[b], taken_lots)
		solid_ice_mg[b] += take
		remaining -= take
		min_bin = mini(min_bin, b)
		max_bin = maxi(max_bin, b)
		if int(p.liquid_mg) + int(p.slush_mg) <= 0:
			_parcels.remove_at(p_idx)

	for i in BIN_COUNT:
		if solid_ice_mg[i] > 0:
			min_bin = mini(min_bin, i)
			max_bin = maxi(max_bin, i)
			core_lock_ratio[i] = 1.0
			stress_ratio[i] = 0.0
	_rebuild_bin_aggregates(0.0, false)
	for i in range(maxi(0, min_bin), mini(BIN_COUNT, max_bin + 1)):
		if solid_ice_mg[i] > 0:
			core_lock_ratio[i] = 1.0
			stress_ratio[i] = 0.0

	if max_bin < min_bin:
		return null
	return detach_frozen_span_to_rigid(host_node, min_bin, max_bin, readout_bus, meta, receipt_queue, cost_uJ)


static func _publish(bus: Object, kind: StringName, payload: Dictionary, meta: Dictionary) -> void:
	if not is_instance_valid(bus) or not bus.has_method("publish"):
		return
	for key in ["step_id", "process", "cast_id", "phenomenon_id", "phenomenon_generation"]:
		if meta.has(key):
			payload[key] = meta[key]
	bus.publish(kind, payload)
