class_name GravityZoneProxy
extends Node3D
## Axis-aligned world-space box. Native overlap is queried before movement so
## entering shapes receive the next integration step without Area signal lag.
const Ledger = preload("res://world_law/world_ledger.gd")
const Counteract = preload("res://world_law/capabilities/gravity_counteract.gd")
const Gravity = preload("res://world_law/proxies/pure_gravity_well_proxy.gd")

var volume_m3: float:
	get: return _law.volume_m3
var delta_g_vec: Vector3:
	get: return _law.delta_g_vec
var mana_rate_micro_s: int:
	get: return _law.mana_rate_micro_s
var spent_micro: int:
	get: return _law.spent_micro
var funded_steps: int:
	get: return _law.funded_steps
var active: bool:
	get: return _law.active

var _law := Counteract.new()
var _region: Ledger.WorldRecord
var _size_m: Vector3:
	get: return _region.geometry.get("size_m", Vector3.ZERO) if _region else Vector3.ZERO
var _book: Ledger
var _selector: Gravity.TargetSelector
var extra_filter: Callable
var _query := PhysicsShapeQueryParameters3D.new()


func attach(book: Ledger, zone_id: String, center: Vector3, shape_size_m: Vector3,
		delta_g_m_s2: Vector3, mana_account: Ledger.AccountRecord, queue: ChannelReceipt.TickQueue,
		selector: Dictionary = {}, region_geometry: Dictionary = {}) -> bool:
	if _region or not is_inside_tree() or not book or not queue or zone_id.is_empty():
		return false
	if not mana_account or mana_account.unit != "mana" or book.account(mana_account.account_id) != mana_account:
		return false
	if not center.is_finite() or not shape_size_m.is_finite() or shape_size_m[shape_size_m.min_axis_index()] <= 0.:
		return false
	var volume := shape_size_m.x * shape_size_m.y * shape_size_m.z
	var shape: Shape3D
	var region_shape: String = region_geometry.get("shape", "box")
	var radius := shape_size_m.x * 0.5
	match region_shape:
		"sphere":
			var sphere := SphereShape3D.new()
			sphere.radius = radius
			shape = sphere
			volume = 4.0 * PI * radius * radius * radius / 3.0
		"column":
			var cylinder := CylinderShape3D.new()
			cylinder.radius = radius
			cylinder.height = shape_size_m.y
			shape = cylinder
			volume = PI * radius * radius * cylinder.height
		_:
			var box := BoxShape3D.new()
			box.size = shape_size_m
			shape = box
	if not is_finite(volume) or volume <= 0. or not delta_g_m_s2.is_finite() or not is_finite(delta_g_m_s2.length()):
		return false
	var selection := Gravity.TargetSelector.parse(selector)
	if not selection:
		return false
	_region = book.create_world(zone_id, "metered_gravity_region", self)
	if not _region:
		return false
	_region.geometry = {"carrier": "Region", "center": center, "shape": region_shape,
		"size_m": shape_size_m, "volume_m3": volume}
	if not _law.configure(book, _region, volume, delta_g_m_s2, mana_account, queue):
		return false
	_book = book
	_selector = selection
	_query.shape = shape
	_query.collision_mask = 0xffffffff
	global_position = center
	process_physics_priority = -100  # Velocity deltas precede character controllers.
	return true


func _physics_process(dt: float) -> void:
	advance_zone(dt)


func advance_zone(dt: float, admitted_payment_micro := -1) -> void:
	if not active:
		return
	_region.geometry.center = global_position
	if not _law.fund_step(dt, admitted_payment_micro):
		return
	_query.transform = Transform3D(Basis.IDENTITY, global_position)
	for body in Gravity.overlapping_bodies(get_world_3d().direct_space_state, _query):
		if _selector.allows(_book, body) and (not extra_filter.is_valid() or extra_filter.call(body)):
			_law.apply_to(body)


func release() -> void:
	if active:
		_region.geometry.center = global_position
		_law.release()


func _exit_tree() -> void:
	release()
