extends RefCounted
## Conserved snow on physical support. Cells are in the support's local frame.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")

const FUSION_UJ_PER_MG := preload("res://world_law/capabilities/phase_constitution.gd").WATER_FUSION_J_KG
const ICE_DENSITY := 917_000_000.0
const YIELD_POROSITY := 0.60
const CELL_M := 0.16
const CELL_AREA := CELL_M * CELL_M
const MAX_RADIUS_M := 1.60

var patches: Dictionary = {}


static func porosity(raw: Variant) -> float:
	return clampf(float(raw), 0.0, 0.90) if (raw is float or raw is int) and is_finite(float(raw)) else 0.0


static func phase_porosity(op: Dictionary, scope: Dictionary, field_context: Dictionary = {}) -> float:
	var subject: Dictionary = op.get("subject", {})
	var raw: Variant = op.get("freeze_params", subject.get("freeze_params", {}))
	var params: Dictionary = raw if raw is Dictionary else {}
	for source: Dictionary in [params, subject, op, scope]:
		if source.has("porosity_air"):
			return porosity(source.porosity_air)
	# Aeration, mechanical dispersion, AND live spatial wind-shear / vortex / spray dispersion.
	var dispersion := 0.0
	for source: Dictionary in [params, subject, op, scope]:
		var aerated: Variant = source.get("aerated", 0.0)
		if aerated is bool:
			dispersion = maxf(dispersion, 1.0 if aerated else 0.0)
		elif (aerated is float or aerated is int) and is_finite(float(aerated)):
			dispersion = maxf(dispersion, clampf(float(aerated), 0.0, 1.0))
		for key in ["wind_shear", "turbulence"]:
			var strength: Variant = source.get(key, 0.0)
			if (strength is int or strength is float) and is_finite(float(strength)):
				dispersion = maxf(dispersion, clampf(float(strength), 0.0, 1.0))
	if not field_context.is_empty():
		var wind_n := clampf(float(field_context.get("wind_speed_mps", 0.0)) / 9.0, 0.0, 1.0)
		var swirl_n := maxf(
			clampf(float(field_context.get("vortex_intensity", 0.0)), 0.0, 1.0),
			clampf(float(field_context.get("swirl_mps", 0.0)) / 6.5, 0.0, 1.0)
		)
		var spray_n := clampf(float(field_context.get("spray_dispersion", 0.0)), 0.0, 1.0)
		var aero_disp := clampf(maxf(swirl_n, wind_n * 0.72) + spray_n * 0.38, 0.0, 1.0)
		dispersion = maxf(dispersion, aero_disp)
	return porosity(0.90 * dispersion)


static func density(phi: float) -> float:
	return ICE_DENSITY * (1.0 - 0.82 * porosity(phi))


static func mixed_porosity(old_mg: int, old_phi: float, new_mg: int, new_phi: float) -> float:
	var volume := float(old_mg) / density(old_phi) + float(new_mg) / density(new_phi)
	return porosity((1.0 - float(old_mg + new_mg) / (ICE_DENSITY * volume)) / 0.82) if volume > 0.0 else 0.0


func deposit(book: Ledger, body: RigidBody3D, source: Ledger.WorldRecord, point: Vector3,
		radius: float, phi: float) -> Dictionary:
	var mass_mg := Flow.total_mg(source.content.lot)
	if mass_mg <= 0 or phi < YIELD_POROSITY:
		return {}
	var space := body.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(point, point, body.collision_mask, [body.get_rid()])
	var support := _support_at(space, ray, point)
	if support.is_empty():
		return {}
	var anchor := support.collider as PhysicsBody3D
	var origin: Vector3 = support.position
	var footprint := clampf(radius * 1.5, CELL_M, MAX_RADIUS_M)
	var span := ceili(footprint / CELL_M)
	var frame := anchor.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, origin)
	var cells: Array[Dictionary] = []
	for z in range(-span, span + 1):
		for x in range(-span, span + 1):
			var offset := Vector3(x * CELL_M, 0.0, z * CELL_M)
			if offset.length_squared() > footprint * footprint:
				continue
			var at := origin + offset
			var hit := _support_at(space, ray, at)
			if hit.get("rid") != support.rid:
				continue
			# Admit only the inscribed portion of the load-bearing surface.
			var covered := true
			for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
				var edge := _support_at(space, ray, at + corner * (CELL_M * 0.5))
				if edge.get("rid") != support.rid:
					covered = false
					break
			if covered:
				cells.append({"point": hit.position - origin, "mass_mg": 0})
	if cells.is_empty():
		return {}
	var id := source.world_id + "/snow"
	var holder := book.create_world(id, source.origin)
	if not holder or not book.merge_lots(source.world_id, id):
		return {}
	holder.components.medium_profile = "snow"
	holder.components.porosity_air = phi
	holder.geometry.position = origin
	var area := float(cells.size()) * CELL_AREA
	holder.geometry.area_m2 = area
	var w_list := PackedFloat32Array()
	w_list.resize(cells.size())
	var w_sum := 0.0
	for i in cells.size():
		var rn := clampf(Vector2((cells[i].point as Vector3).x, (cells[i].point as Vector3).z).length() / maxf(footprint, CELL_M), 0.0, 1.0)
		var w := maxf(0.08, pow(1.0 - rn, 1.35))
		w_list[i] = w
		w_sum += w
	var allocated := 0
	for i in cells.size():
		var share := mini(mass_mg - allocated, int(floor(float(mass_mg) * (w_list[i] / maxf(w_sum, 1.0e-5)))))
		cells[i].mass_mg = share
		allocated += share
	var rem_list: Array[Dictionary] = []
	for i in cells.size():
		var rn := Vector2((cells[i].point as Vector3).x, (cells[i].point as Vector3).z).length_squared()
		rem_list.append({"idx": i, "d2": rn})
	rem_list.sort_custom(func(a: Dictionary, b: Dictionary): return float(a.d2) < float(b.d2))
	var leftover := mass_mg - allocated
	for k in leftover:
		var idx := int(rem_list[k % rem_list.size()].idx)
		cells[idx].mass_mg = int(cells[idx].mass_mg) + 1
	var patch := {"support": weakref(anchor), "frame": frame, "cells": cells, "density": density(phi), "holder": holder}
	patches[id] = patch
	_publish_patch(book, id, patch)
	return _snapshot(patch, anchor, mass_mg)


## Progressive multi-step porous snow yielding (Law 4 C08):
## Transfers integer step_mg from source -> yielding patch on physical support,
## expanding footprint from inner contact outward as slump_progress -> 1.0,
## before sealing into canonical source.world_id + "/snow" at 0 mg error.
func deposit_yield_step(book: Ledger, body: RigidBody3D, source: Ledger.WorldRecord, point: Vector3,
		base_radius: float, phi: float, step_mg: int, slump_progress: float, is_final: bool,
		fallback_point: Vector3 = Vector3.INF) -> Dictionary:
	var src_rem := Flow.total_mg(source.content.lot)
	if phi < YIELD_POROSITY or not is_instance_valid(body):
		return {}
	var yielding_id := source.world_id + "/snow_yielding"
	var final_id := source.world_id + "/snow"
	var patch: Dictionary = patches.get(yielding_id, {})
	var anchor: PhysicsBody3D
	var space := body.get_world_3d().direct_space_state
	var p_clamp := clampf(slump_progress, 0.05, 1.0)
	var max_fp := clampf(base_radius * 1.65, CELL_M, MAX_RADIUS_M)

	if patch.is_empty():
		var ray := PhysicsRayQueryParameters3D.create(point, point, body.collision_mask, [body.get_rid()])
		var support := _support_at(space, ray, point)
		if support.is_empty() and fallback_point.is_finite():
			support = _support_at(space, ray, fallback_point)
		if support.is_empty():
			support = _support_below(space, ray, point)
		if support.is_empty():
			return {}
		anchor = support.collider as PhysicsBody3D
		var origin: Vector3 = support.position
		var span := ceili(max_fp / CELL_M)
		var frame := anchor.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, origin)
		var cells: Array[Dictionary] = []
		for z in range(-span, span + 1):
			for x in range(-span, span + 1):
				var offset := Vector3(x * CELL_M, 0.0, z * CELL_M)
				if offset.length_squared() > max_fp * max_fp:
					continue
				var at := origin + offset
				var hit := _support_at(space, ray, at)
				if hit.get("rid") != support.rid:
					continue
				var covered := true
				for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
					var edge := _support_at(space, ray, at + corner * (CELL_M * 0.5))
					if edge.get("rid") != support.rid:
						covered = false
						break
				if covered:
					cells.append({"point": hit.position - origin, "mass_mg": 0})
		if cells.is_empty():
			return {}
		var holder := book.create_world(yielding_id, source.origin)
		if not holder:
			return {}
		holder.components.medium_profile = "snow"
		holder.components.porosity_air = phi
		holder.geometry.position = origin
		holder.geometry.area_m2 = float(cells.size()) * CELL_AREA
		patch = {"support": weakref(anchor), "frame": frame, "cells": cells, "density": density(phi), "holder": holder, "max_fp": max_fp}
		patches[yielding_id] = patch
	else:
		anchor = patch.support.get_ref() as PhysicsBody3D
		max_fp = float(patch.get("max_fp", max_fp))

	var holder: Ledger.WorldRecord = patch.holder
	var actual_want := src_rem if is_final else mini(maxi(0, step_mg), src_rem)
	var moved_total := 0
	if actual_want > 0:
		var lot_keys: Array = source.content.lot.keys()
		lot_keys.sort()
		var left := actual_want
		for lot_id: String in lot_keys:
			if left <= 0:
				break
			var avail := int(source.content.lot[lot_id])
			var take := mini(left, avail)
			if take > 0 and book.split_lot(source.world_id, holder.world_id, lot_id, take):
				moved_total += take
				left -= take

	var r_wave := clampf(lerpf(0.24, 1.0, p_clamp) * max_fp, CELL_M * 1.1, max_fp)
	var p_cells: Array = patch.cells
	if moved_total > 0:
		var active_idxs: Array[int] = []
		var w_list: Array[float] = []
		var w_sum := 0.0
		for i in p_cells.size():
			var d := Vector2((p_cells[i].point as Vector3).x, (p_cells[i].point as Vector3).z).length()
			if d <= r_wave or r_wave >= max_fp * 0.99:
				var rn := clampf(d / maxf(r_wave, CELL_M), 0.0, 1.0)
				var w := maxf(0.08, pow(1.0 - rn, 1.35))
				active_idxs.append(i)
				w_list.append(w)
				w_sum += w
		if active_idxs.is_empty():
			for i in p_cells.size():
				active_idxs.append(i)
				w_list.append(1.0)
				w_sum += 1.0
		var allocated := 0
		for k in active_idxs.size():
			var idx := active_idxs[k]
			var share := mini(moved_total - allocated, int(floor(float(moved_total) * (w_list[k] / maxf(w_sum, 1.0e-5)))))
			p_cells[idx].mass_mg = int(p_cells[idx].mass_mg) + share
			allocated += share
		var rem_mg := moved_total - allocated
		active_idxs.sort_custom(func(a: int, b: int):
			var da := Vector2((p_cells[a].point as Vector3).x, (p_cells[a].point as Vector3).z).length_squared()
			var db := Vector2((p_cells[b].point as Vector3).x, (p_cells[b].point as Vector3).z).length_squared()
			return da < db)
		for k in rem_mg:
			var idx := active_idxs[k % active_idxs.size()]
			p_cells[idx].mass_mg = int(p_cells[idx].mass_mg) + 1

	var rem_on_src := Flow.total_mg(source.content.lot)
	if (is_final or rem_on_src == 0) and patches.has(yielding_id):
		if rem_on_src > 0:
			book.merge_lots(source.world_id, yielding_id)
		var final_holder := book.create_world(final_id, source.origin)
		if final_holder and book.merge_lots(yielding_id, final_id):
			final_holder.components = holder.components.duplicate(true)
			final_holder.geometry = holder.geometry.duplicate(true)
			patch.holder = final_holder
			holder = final_holder
			_remove_host_patch(yielding_id, patch)
			patches.erase(yielding_id)
			patches[final_id] = patch

	_publish_patch(book, holder.world_id, patch)
	var snap := _snapshot(patch, anchor, Flow.total_mg(holder.content.lot))
	snap.mode = "yield_slump"
	snap.delta_snow_mg = moved_total
	snap.slump_progress = p_clamp
	snap.radius_m = r_wave
	return snap


## Deposit aerial crystallized snow (from vapor/mist) conservatively onto the physical support beneath.
func deposit_precipitated(book: Ledger, space: PhysicsDirectSpaceState3D, vapor_ids: Array,
		drop_center: Vector3, drop_radius: float, requested_mg: int, phi: float,
		exclude_rids: Array[RID] = [], wind := Vector3.ZERO, spread := 0., empty_support := false) -> Dictionary:
	if requested_mg < 0 or (requested_mg == 0 and not empty_support) or vapor_ids.is_empty() or space == null:
		return {}
	var eff_phi := clampf(phi, YIELD_POROSITY, 0.90)
	var ray := PhysicsRayQueryParameters3D.create(drop_center + Vector3.UP * 1.5, drop_center + Vector3.DOWN * 6.0)
	if not exclude_rids.is_empty():
		ray.exclude = exclude_rids
	var support := _support_below(space, ray, drop_center)
	if support.is_empty():
		return {}
	var anchor := support.collider as PhysicsBody3D
	var origin: Vector3 = support.position
	var footprint := clampf(drop_radius, CELL_M * 1.5, MAX_RADIUS_M)

	# Reuse nearby precipitated snow patch on the same support if one already exists
	var patch_id := ""
	var patch: Dictionary = {}
	for existing_id: String in patches:
		var cand: Dictionary = patches[existing_id]
		var cand_sup := cand.support.get_ref() as PhysicsBody3D
		if cand_sup == anchor and existing_id.begins_with("precip_snow/") \
				and (cand.holder.geometry.get("position", origin) as Vector3).distance_to(origin) <= 0.75:
			patch_id = existing_id
			patch = cand
			break

	var holder: Ledger.WorldRecord
	if patch.is_empty():
		var cells: Array[Dictionary] = []
		var span := ceili(footprint / CELL_M)
		var frame := anchor.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, origin)
		for z in range(-span, span + 1):
			for x in range(-span, span + 1):
				var offset := Vector3(x * CELL_M, 0.0, z * CELL_M)
				if offset.length_squared() > footprint * footprint:
					continue
				var at := origin + offset
				var hit := _support_below(space, ray, at)
				if hit.get("rid") != support.rid:
					continue
				cells.append({"point": hit.position - origin, "mass_mg": 0})
		if cells.is_empty():
			cells.append({"point": Vector3.ZERO, "mass_mg": 0})
		patch_id = "precip_snow/%d" % patches.size()
		while book.world(patch_id) != null:
			patch_id = "precip_snow/%d_%d" % [patches.size(), Engine.get_physics_frames()]
		holder = book.create_world(patch_id, "vapor_precipitation")
		if not holder:
			return {}
		holder.components.medium_profile = "snow"
		holder.components.porosity_air = eff_phi
		holder.geometry.position = origin
		holder.geometry.area_m2 = float(cells.size()) * CELL_AREA
		patch = {"support": weakref(anchor), "frame": frame, "cells": cells, "density": density(eff_phi), "holder": holder}
		patches[patch_id] = patch
	else:
		holder = patch.holder

	if empty_support and requested_mg == 0:
		_publish_patch(book,patch_id,patch)
		return _snapshot(patch,anchor,Flow.total_mg(holder.content.lot))

	# Split conserved mass from vapor holders into this snow patch
	var moved_total := 0
	var rem := requested_mg
	for raw_v in vapor_ids:
		if rem <= 0:
			break
		var v_id := String(raw_v)
		var v_rec := book.world(v_id)
		if not v_rec or v_rec.content.lot.is_empty():
			continue
		var lot_keys: Array = v_rec.content.lot.keys()
		lot_keys.sort()
		for lot_id: String in lot_keys:
			if rem <= 0:
				break
			var avail := int(v_rec.content.lot[lot_id])
			var take := mini(rem, avail)
			if take > 0 and book.split_lot(v_id, holder.world_id, lot_id, take):
				moved_total += take
				rem -= take
	if moved_total <= 0:
		if Flow.total_mg(holder.content.lot) == 0:
			patches.erase(patch_id)
		return {}

	var prev_total := Flow.total_mg(holder.content.lot) - moved_total
	if prev_total > 0:
		var blended_phi := mixed_porosity(prev_total, float(holder.components.get("porosity_air", eff_phi)), moved_total, eff_phi)
		holder.components.porosity_air = blended_phi
		patch.density = density(blended_phi)

	# Weighted radial distribution across patch cells (preserving exact integer mg sum!)
	var p_cells: Array = patch.cells
	var weights: PackedFloat32Array = PackedFloat32Array()
	weights.resize(p_cells.size())
	var w_sum := 0.0
	var tail := wind.slide(Vector3.UP).normalized()
	for i in p_cells.size():
		var offset: Vector3 = p_cells[i].point
		var downwind := maxf(0.0, offset.dot(tail))
		var dist := (offset - tail * downwind * (1.0 - 1.0 / (1.0 + wind.length()))).length()
		var rn := clampf(dist / maxf(footprint, CELL_M), 0.0, 1.0)
		var w := maxf(0.25, 1.0 - 0.55 * rn * rn)
		# A bounded fall footprint can taper to zero before its support
		# ends. Normalisation occurs before assigning integer shares.
		if spread>0.:
			var along := offset.dot(tail)
			var deflection := wind.length()/(1.+wind.length())
			var transverse := offset-along*tail
			var n := (transverse*(1.+deflection*.96)+tail*along*(1.+deflection*(.65 if along<0. else .04))).length()/footprint
			w = pow(maxf(0.,1.-n*n),spread)
		weights[i] = w
		w_sum += w
	var allocated := 0
	for i in p_cells.size():
		var share := int(floor(float(moved_total) * (weights[i] / maxf(w_sum, 1e-4))))
		share = mini(share, moved_total - allocated)
		p_cells[i].mass_mg = int(p_cells[i].mass_mg) + share
		allocated += share
	var rem_mg := moved_total - allocated
	for i in rem_mg:
		p_cells[i % p_cells.size()].mass_mg = int(p_cells[i % p_cells.size()].mass_mg) + 1

	_publish_patch(book, holder.world_id, patch)
	var snap := _snapshot(patch, anchor, Flow.total_mg(holder.content.lot))
	snap.mode = "snowfall"
	snap.delta_snow_mg = moved_total
	snap.radius_m = footprint
	return snap


static func _publish_patch(book: Ledger, id: String, patch: Dictionary) -> void:
	var anchor: Node3D = patch.support.get_ref()
	if not is_instance_valid(anchor):
		return
	var host := book.record_for_body(anchor)
	if not host:
		host = book.create_world(ChannelReceipt.body_id(anchor), "snow_support", anchor)
	if not host or host.components.has("water_cell"):
		return
	# Native supports without prior wetting still get a carrier. Legacy loose
	# snow on such supports keeps its separately addressable meltwater lot.
	if not patch.has("wettable"):
		patch.wettable = host.components.has("surface") and not host.components.surface.get("snow_only", false)
	host.components.get_or_add("surface", {"snow_only": true})
	patch.host_id = host.world_id


static func _remove_host_patch(_id: String, _patch: Dictionary) -> void:
	pass


static func _support_below(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D,
		point: Vector3) -> Dictionary:
	ray.from = point + Vector3.UP * 1.8
	ray.to = point - Vector3.UP * 4.5
	var hit := space.intersect_ray(ray)
	var body: Variant = hit.get("collider")
	if hit.is_empty() or hit.normal.y < 0.55 or not (body is StaticBody3D or (body is RigidBody3D and body.freeze)):
		return {}
	return hit


static func _snapshot(patch: Dictionary, anchor: PhysicsBody3D, mass_mg: int) -> Dictionary:
	var holder: Ledger.WorldRecord = patch.holder
	var area := float(holder.geometry.area_m2)
	var centers: Array[Vector3] = []
	var thickness: Array[float] = []
	if is_instance_valid(anchor):
		var frame: Transform3D = anchor.global_transform * patch.frame
		for cell: Dictionary in patch.cells:
			if cell.mass_mg > 0:
				centers.append(frame * cell.point)
				thickness.append(float(cell.mass_mg) / (CELL_AREA * float(patch.density)))
	return {"world_id": holder.world_id, "medium": "snow", "porosity_air": holder.components.porosity_air,
		"mass_mg": mass_mg, "area_m2": area, "position": holder.geometry.position,
		"support_cells": centers, "h_snow_m": thickness, "thickness_m": float(mass_mg) / (area * float(patch.density))}


static func _support_at(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D,
		point: Vector3) -> Dictionary:
	ray.from = point + Vector3.UP * 0.18
	ray.to = point - Vector3.UP * 0.30
	var hit := space.intersect_ray(ray)
	var body: Variant = hit.get("collider")
	if hit.is_empty() or hit.normal.y < 0.55 or not (body is StaticBody3D or (body is RigidBody3D and body.freeze)):
		return {}
	return hit


func depth_at(point: Vector3, support: PhysicsBody3D = null) -> float:
	var depth := 0.0
	for patch: Dictionary in patches.values():
		var anchor := patch.support.get_ref() as PhysicsBody3D
		if not is_instance_valid(anchor) or (support and anchor != support):
			continue
		var local: Vector3 = patch.frame.affine_inverse() * anchor.to_local(point)
		for cell: Dictionary in patch.cells:
			var diff: Vector3 = local - cell.point
			if absf(diff.x) <= CELL_M * 0.5 and absf(diff.z) <= CELL_M * 0.5 and absf(diff.y) < 0.30:
				# Check at the query itself as well, including holes inside
				# an otherwise supported cell.
				var frame: Transform3D = anchor.global_transform * patch.frame
				var under := frame * Vector3(local.x, cell.point.y, local.z)
				var ray := PhysicsRayQueryParameters3D.create(under, under, anchor.collision_layer)
				var hit := _support_at(anchor.get_world_3d().direct_space_state, ray, under)
				if hit.get("rid") == anchor.get_rid():
					depth += float(cell.mass_mg) / (float(patch.density) * CELL_AREA)
				break
	return depth


func has_snow(center: Vector3, radius: float) -> bool:
	for patch: Dictionary in patches.values():
		var support := patch.support.get_ref() as PhysicsBody3D
		for cell: Dictionary in patch.cells:
			if cell.mass_mg > 0 and _in_reach(patch, support, cell, center, radius):
				return true
	return false


static func _in_reach(patch: Dictionary, support: PhysicsBody3D, cell: Dictionary, center: Vector3, radius: float) -> bool:
	var at: Vector3 = support.to_global(patch.frame * cell.point) if is_instance_valid(support) else patch.holder.geometry.position
	return center.distance_squared_to(at) <= radius * radius


func melt(book: Ledger, account: Ledger.AccountRecord, operation: String, center: Vector3,
		radius: float, budget_uJ: int, fusion_uJ_mg: int) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	if not account or account.unit != "thermal_J":
		return changes
	@warning_ignore("integer_division")
	var remaining := mini(budget_uJ, account.available_micro) / fusion_uJ_mg
	for id: String in patches.keys():
		if remaining <= 0:
			break
		var patch: Dictionary = patches[id]
		var anchor := patch.support.get_ref() as PhysicsBody3D
		var holder: Ledger.WorldRecord = patch.holder
		var total := Flow.total_mg(holder.content.lot)
		var shares := {}
		var melted := 0
		var active_cells: Array[Dictionary] = []
		var avail_total := 0
		var w_sum := 0.0
		for i in patch.cells.size():
			var cell: Dictionary = patch.cells[i]
			if cell.mass_mg <= 0 or not _in_reach(patch, anchor, cell, center, radius):
				continue
			var at: Vector3 = anchor.to_global(patch.frame * cell.point) if is_instance_valid(anchor) else holder.geometry.position
			var dist := center.distance_to(at) if center.is_finite() else 0.0
			var u := clampf(dist / maxf(radius, 0.05), 0.0, 1.0) if (center.is_finite() and is_finite(radius)) else 0.0
			var w_i := float(cell.mass_mg) * (1.0 - 0.45 * u * u)
			active_cells.append({"idx": i, "cap": int(cell.mass_mg), "dist": dist, "w": w_i})
			avail_total += int(cell.mass_mg)
			w_sum += w_i
		var target_melt := mini(avail_total, remaining)
		if target_melt > 0 and not active_cells.is_empty():
			if target_melt == avail_total:
				for item: Dictionary in active_cells:
					shares[int(item.idx)] = int(item.cap)
				melted = avail_total
			else:
				for item: Dictionary in active_cells:
					var idx := int(item.idx)
					var cap := int(item.cap)
					var take := mini(cap, int(floor(float(target_melt) * (float(item.w) / maxf(w_sum, 1.0e-5)))))
					if take > 0:
						shares[idx] = take
						melted += take
				if melted < target_melt:
					active_cells.sort_custom(func(a: Dictionary, b: Dictionary):
						return float(a.dist) < float(b.dist) if float(a.dist) != float(b.dist) else int(a.idx) < int(b.idx))
					while melted < target_melt:
						var progressed := false
						for item: Dictionary in active_cells:
							if melted >= target_melt:
								break
							var idx := int(item.idx)
							var cur := int(shares.get(idx, 0))
							if cur < int(item.cap):
								shares[idx] = cur + 1
								melted += 1
								progressed = true
						if not progressed:
							break
		var settlement := operation + "/" + id
		if melted <= 0 or melted > total or not account.transaction(settlement).is_empty():
			continue
		var wettable := bool(patch.get("wettable", false))
		var water_id := String(patch.host_id) if wettable else id + "/meltwater"
		var water := book.world(water_id)
		if not water:
			water = book.create_world(water_id, holder.origin)
		if not water or not account.spend(settlement, "thermal_J", melted * fusion_uJ_mg):
			continue
		if not wettable:
			water.components.medium_profile = "water"
			water.geometry.position = holder.geometry.position
		var transferred := {}
		var to_transfer := melted
		var lots: Dictionary = holder.content.lot
		for lot: String in lots:
			var take := mini(to_transfer, int(lots[lot]))
			if book.split_lot(id, water_id, lot, take):
				transferred[lot] = take
				to_transfer -= take
			if to_transfer == 0:
				break
		for i: int in shares:
			patch.cells[i].mass_mg -= shares[i]
			if patch.get("open_supply",false):
				patch.cells[i].wet_mg = int(patch.cells[i].get("wet_mg",0)) + int(shares[i])
		_publish_patch(book, id, patch)
		if wettable:
			Flow.set_film_capacity(water, maxi(int(water.components.surface.get("film_capacity_mg", 0)), Flow.wet_mass_mg(water) + melted))
			Flow.adjust_film(water, transferred, 1)
		remaining -= melted
		var left := total - melted
		var sample := _snapshot(patch, anchor, left)
		sample.water_id = water_id
		sample.melted_mg = melted
		sample.spent_micro_J = melted * fusion_uJ_mg
		changes.append(sample)
		if left == 0 and not patch.get("open_supply",false):
			_remove_host_patch(id, patch)
			patches.erase(id)
	return changes
