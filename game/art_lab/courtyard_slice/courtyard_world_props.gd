extends Node3D
## Registers ordinary courtyard bodies and observes committed world changes.
const Hall = preload("res://world_law/hall_world.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Piece = preload("res://world_law/proxies/detachable_piece_proxy.gd")
const Screen = preload("res://world_law/capabilities/contact_puncture_support.gd")
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Finish = preload("courtyard_surface_finish.gd")
const Registry = preload("res://world_law/capabilities/medium_physics_registry.gd")
const MANA_ID := "courtyard/caster/mana"
const MANA_MICRO := 64_000_000_000

var queue := ChannelReceipt.TickQueue.new()
var world: Hall
var pool: Pool
var wet_bank: StaticBody3D
var dry_bank: StaticBody3D
var stock: RigidBody3D
var screen: Screen
var screen_enabled := false
var structures := {}
var thermal_records := []
var receipts := {}
var knight_contacts := 0
var dressed_shards := 0
var supply_mg := 0
var _water: MeshInstance3D
var _knight: CharacterBody3D


func configure(hall: Hall, water: MeshInstance3D, dimensions: Vector3, knight: CharacterBody3D) -> void:
	Registry.warmup_materials()
	world = hall
	_water = water
	_knight = knight
	world.shard_surface_hook = _finish_shard
	queue.committed_receipt.connect(_observe)
	world.ledger.open_account(MANA_ID, "mana", MANA_MICRO)
	pool = add_pool(world, queue, water.get_parent_node_3d().global_position, dimensions, Vector2i(8, 28))
	supply_mg = pool.record.components.water_cell.capacity_mg
	wet_bank = _install_surface_slab("courtyard_wet_stone", Vector3(-3.0, -0.03, 7.5), Vector3(1.4, 0.06, 1.4), true)
	dry_bank = _install_surface_slab("courtyard_dry_stone", Vector3(-5.0, -0.03, -6.5), Vector3(1.4, 0.06, 1.4), false)
	var paving := Finish.template(Finish.PAVING)
	screen = Screen.new()
	add_child(screen)
	screen.global_position = Vector3(-2.47, 1.12, -3.05)
	var holder := world.ledger.create_world("courtyard_puncture_screen", "courtyard", screen)
	var size := Vector3(.77,.085,1.05)
	if screen.configure(world.ledger, holder.world_id, size, 2200., 48_000., queue):
		holder.engine_binding = screen.surface
		Finish.mounted(paving, Finish.FLAGSTONE, size, Vector3.DOWN * size.y * .5, screen.surface)
		set_screen_enabled(false)
	# The three loose western-edge spalls fit within the admitted volley radius.
	world.ledger.bind_knot("rubble", {"xyz":Vector3(-6.40, .45, -.35)})


func bind_spell_stage(stage_node: Node3D) -> void:
	world.readout_bus = stage_node.readout_bus
	pool.publish_phase_readout()
	_water.hide()


static func add_pool(hall: Hall, events: ChannelReceipt.TickQueue, bed: Vector3, size: Vector3,
		subgrid := Vector2i.ZERO, pool_id := "pool") -> Pool:
	var cell := Pool.new()
	hall.add_child(cell)
	cell.global_position = bed
	var mass_mg := roundi(size.x * size.y * size.z * Pool.ICE_DENSITY_MG_M3)
	cell.configure(Flow.new(hall.ledger, events), pool_id, mass_mg, Vector2(size.x, size.z))
	hall.ledger.issue_lot(pool_id, pool_id + "/spring_water" if pool_id != "pool" else "spring_water", "water", mass_mg)
	if subgrid.x > 0 and subgrid.y > 0:
		cell.configure_subgrid(subgrid.x, subgrid.y)
		cell.warmup_subgrid()
	return cell


func _install_surface_slab(id: String, at: Vector3, size: Vector3, wet: bool) -> StaticBody3D:
	var slab := StaticBody3D.new()
	slab.name = id.capitalize().replace("_", "")
	slab.set_meta("world_id", id)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	slab.add_child(col)
	add_child(slab)
	slab.global_position = at
	var rec := world.ledger.create_world(id, "courtyard", slab)
	if rec:
		var area := size.x * size.z
		world.configure_surface(rec)
		rec.components.surface.area_m2 = area
		var film_cap := roundi(0.002 * area * 998.0 * Flow.MG_PER_KG)
		Flow.set_film_capacity(rec, film_cap)
		if wet:
			var lot_id := id + "/water"
			world.ledger.issue_lot(id, lot_id, "water", film_cap)
			Flow.adjust_film(rec, {lot_id: film_cap}, 1, world.ledger)
	return slab


func _install_piece(id: String, tier: String, at: Vector3, size: Vector3, mg: int, medium: String, mesh: Mesh) -> void:
	var piece := Piece.new()
	if not piece.configure(world.ledger, queue, id, tier, size, mg, medium):
		piece.free()
		return
	add_child(piece)
	piece.global_position = at
	for view: MeshInstance3D in piece.static_body.find_children("*", "MeshInstance3D", true, false):
		view.mesh = Finish.fence(mesh, size) if medium == "wood" else mesh
		if medium != "wood":
			view.transform = Finish.fit(mesh, size, Vector3.ZERO)
		Finish.apply(view, Finish.WALNUT if medium == "wood" else Finish.FLAGSTONE)
	structures[id] = piece
	Thermal.configure(piece.record, 288., mg / 1.e6 * (1600. if medium == "wood" else 760.))
	thermal_records.append(piece.record)


func _load(id: String, at: Vector3, size: Vector3, kg: float, medium: String) -> RigidBody3D:
	var body := world.make_body(id, world.to_local(at), kg, size, Finish.STONE, {"world_id":id})
	var profile := Registry.profile(medium)
	body.physics_material_override = Registry.physics_material(medium)
	body.linear_damp = profile.linear_damp
	body.angular_damp = profile.angular_damp
	body.continuous_cd = true
	var record := world.ledger.create_world(id, "courtyard", body)
	record.geometry.comminution_span_m = size[size.max_axis_index()]
	record.components.medium_profile = medium
	world.ledger.issue_lot(id, id + "/lot", medium, roundi(kg * 1.e6))
	return body


func set_screen_enabled(enabled: bool) -> bool:
	if not is_instance_valid(screen.surface) or screen.collapsed:
		return false
	screen_enabled = enabled
	screen.surface.collision_layer = 1 if enabled else 0
	screen.surface.collision_mask = 1 if enabled else 0
	screen.surface.visible = enabled
	screen.set_physics_process(enabled)
	return true


func push_ballast(toward: Vector3) -> bool:
	if not toward.is_finite() or not is_instance_valid(stock) or stock.freeze:
		return false
	var direction := (toward - stock.global_position).slide(Vector3.UP).normalized()
	if direction.is_zero_approx():
		return false
	stock.apply_central_impulse(direction * 55.0)
	return true


func ice_mass_mg() -> int:
	return Flow.total_mg(pool.record.components.water_cell.ice_lots)


func _observe(receipt: ChannelReceipt) -> void:
	receipts[receipt.capability] = int(receipts.get(receipt.capability, 0)) + 1
	if not is_instance_valid(world.readout_bus) and "pool" in receipt.receivers and receipt.capability == "phase_change":
		_water.visible = ice_mass_mg() < supply_mg
	if "knight" in receipt.receivers and receipt.channel == "mechanical":
		_observe_knight(receipt)


func _observe_knight(receipt: ChannelReceipt) -> void:
	var changes := receipt.changes
	var settled: Variant = changes.get("contact_impulse_Ns")
	# A WorldLaw contact that used the actor's port has already applied poise.
	if settled is Vector3 and not settled.is_zero_approx():
		knight_contacts += 1
		return
	if changes.get("port_settled", false):
		return
	var point: Vector3 = receipt.locality.get("position", _knight.global_position)
	var impulse: Variant = changes.get("applied_impulse_Ns")
	if not impulse is Vector3 and changes.get("local_block", false):
		var normal: Vector3 = receipt.locality.get("normal", Vector3.ZERO)
		impulse = -normal * float(changes.get("dissipated_Ns", 0.0))
	if impulse is Vector3 and not impulse.is_zero_approx():
		knight_contacts += 1
		_knight.apply_world_impulse(impulse, point, impulse.length())


func _finish_shard(body: RigidBody3D) -> void:
	var record := world.ledger.world(ChannelReceipt.body_id(body))
	if not record:
		return
	var medium: String = record.components.get("medium_profile", "")
	if medium == "ice" or (medium == "rock" and record.geometry.has("fracture_geometry")):
		return
	var finish := Finish.STONE
	if record.components.get("medium_profile") == "wood":
		finish = Finish.WALNUT
	elif structures.has(record.geometry.get("source_body", "")):
		finish = Finish.FLAGSTONE
	var collider := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if record.components.get("structural_relay_shard", false) or record.components.get("structure", {}).get("retained_mass_mg", 0) > 0:
			# The partition already carries cut-surface attributes. Reuse the warmed finish.
			view.material_override = finish
		else:
			Finish.cut_surface(view, finish, collider)
		dressed_shards += 1


func _physics_process(_dt: float) -> void:
	queue.drain()
	if screen_enabled and screen.collapsed:
		screen_enabled = false
		screen.surface.hide()


func _exit_tree() -> void:
	if is_instance_valid(world):
		world.shard_surface_hook = Callable()
	if queue.committed_receipt.is_connected(_observe):
		queue.committed_receipt.disconnect(_observe)
