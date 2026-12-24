extends Node3D
## Handoff for a closed piece already present in the world. Supply the
## original mesh, its ledger and any prior collision owner together.
const Stock = preload("res://world_law/capabilities/solid_stock.gd")
const StockSkin = preload("res://art_kit/A_carriers/matter/stock_skin.gd")
var stock := Stock.new()
var skin: StockSkin
var active := false


static func shape(source: MeshInstance3D) -> Dictionary:
	if not is_instance_valid(source) or not source.is_inside_tree() or not source.mesh: return {}
	var transform_in := source.global_transform
	if not transform_in.is_finite() or transform_in.basis.determinant()<=0.: return {}
	var axes := transform_in.basis.orthonormalized()
	var scale_frame := axes.transposed()*transform_in.basis
	var triangles := source.mesh.get_faces()
	var center := source.mesh.get_aabb().get_center()
	for i in triangles.size(): triangles[i] = scale_frame*(triangles[i]-center)
	return {"triangles":triangles,"frame":Transform3D(axes,transform_in*center)}


func take(source: MeshInstance3D, flow, id: String, medium: String, finish: Material,
		temperature_k: float, velocity := Vector3.ZERO, spin := Vector3.ZERO,
		prior: CollisionObject3D = null, inventory := "") -> bool:
	if active or not is_inside_tree() or not finish or not flow: return false
	if not is_instance_valid(source) or source.has_meta("material_claim"): return false
	# A registered or moving body must be transferred together with its
	# geometry. Hiding just its mesh would leave a second collision path.
	var parent := source.get_parent()
	while parent and not parent is CollisionObject3D: parent = parent.get_parent()
	if parent!=prior or (prior and prior.has_meta("material_claim")): return false
	var geometry := shape(source)
	if not geometry: return false
	if source.get_world_3d()!=get_world_3d(): return false
	if prior and (not prior.is_inside_tree() or not prior.is_ancestor_of(source) \
			or prior.is_ancestor_of(self) or prior.get_world_3d()!=get_world_3d()): return false
	if inventory:
		var holder = flow.ledger.world(id)
		if not prior or not holder or holder.engine_binding!=prior: return false
	elif prior and flow.ledger.record_for_body(prior): return false
	if prior is RigidBody3D:
		if not prior.freeze or not inventory: return false
		velocity = prior.linear_velocity
		spin = prior.angular_velocity
	if not stock.bind(flow,id,medium,self,geometry.frame,geometry.triangles,temperature_k,velocity,spin,inventory,prior):
		return false
	# Retire the original collision path only after material admission.
	source.set_meta("material_claim",id)
	if prior:
		prior.set_meta("material_claim",id)
		prior.collision_mask = 0
		prior.collision_layer = 0
		prior.set_physics_process(false)
		if prior.is_in_group("world_body"): prior.remove_from_group("world_body")
		prior.hide()
	source.hide()
	skin = StockSkin.new()
	skin.finish = finish
	add_child(skin)
	active = true
	return skin.observe(stock)


func advance(dt: float) -> bool:
	return active and stock.advance(dt) and skin.observe(stock)
