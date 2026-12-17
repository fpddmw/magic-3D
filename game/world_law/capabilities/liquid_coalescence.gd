extends RefCounted
## Local change of representation in a single owner. The footprint must
## contract first; a point of a broad distribution is not a solid droplet.
## Keep the incoming positions separate when shear is resolvable.
const Cloud = preload("res://world_law/capabilities/dispersed_liquid.gd")
const FILL_MIN := .045
const VOLUME_FACTOR := 4. * PI / 3.


static func exchange(water) -> int:
	var air: Cloud = water.dispersed
	if not air.mass_mg: return 0
	var density: float = water.material.density_kg_m3 * 1.e6
	var approach_sq := pow(1.35 * water.material.pressure_speed_m_s, 2.)
	var wet := PackedInt32Array()
	var candidates := PackedInt32Array()
	var radii := PackedFloat32Array()
	radii.resize(air.position.size())
	# Occupied volume in an existing continuous cell also counts towards
	# local fill. This upper bound avoids probing every remote rain packet.
	var max_cell_m3: float = water.parcel_mg / density if not water.position.is_empty() else 0.
	for i in air.position.size():
		var r := air.radii[i]
		var volume := air.masses[i] / density
		var required := FILL_MIN * VOLUME_FACTOR * r*r*r
		if volume >= required:
			wet.append(i)
		elif volume + max_cell_m3 < required: continue
		candidates.append(i)
		radii[i] = pow(volume / VOLUME_FACTOR, 1./3.)
	if candidates.is_empty(): return 0
	var absorbed := 0
	var remove := PackedInt32Array()
	var amounts := PackedInt64Array()
	for i in candidates:
		var p := air.position[i]
		var v := air.velocity[i]
		var amount := mini(air.masses[i], water.parcel_mg)
		if p.y <= water.bed_y + radii[i]: continue
		var r := air.radii[i]
		var need := FILL_MIN * r*r*r - radii[i]*radii[i]*radii[i]
		var contact := false
		var closest := -1
		var best := INF
		for k in water.position.size():
			if water.phase and not water.phase.may_merge(air.serials[i],water.serials[k]): continue
			var d2 := p.distance_squared_to(water.position[k])
			var core: float = .62 * water.spacing * water._diameter[k]
			var reach := 1.18 * (radii[i] + core)
			if d2 > reach * reach or d2 >= best: continue
			if need > 0.:
				# A dilute sample only joins if its centre is submerged.
				# Count an inscribed sphere of the lens of overlap, never
				# the whole neighbouring cell or a remote target volume.
				if d2 > core * core: continue
				var shared := minf(minf(r, core), .5 * (r + core - sqrt(d2)))
				if shared*shared*shared < need: continue
			var dv2 := v.distance_squared_to(water.velocity[k])
			if dv2 > approach_sq or water._crosses_solid(p, water.position[k]): continue
			contact = true
			if water.sample_mg[k] + amount <= water.parcel_mg and water.intervals[k] == 0. \
					and (dv2 < 6.25 or water.position.size() > 14 + water.mass_mg / float(water.nominal_mg)):
				closest = k
				best = d2
		if not contact and need <= 0.:
			# No continuous surface yet. Only two nearby, genuinely
			# concentrated shares can nucleate one. Test their velocity gap.
			for j in wet:
				if i == j: continue
				var reach := 1.2 * (radii[i]+radii[j])
				if p.distance_squared_to(air.position[j]) <= reach * reach \
						and v.distance_squared_to(air.velocity[j]) <= approach_sq \
						and not water._crosses_solid(p, air.position[j]):
					contact = true
					break
		if not contact: continue
		if closest >= 0:
			var total: int = water.sample_mg[closest] + amount
			var fraction := float(amount) / total
			water.position[closest] = water.position[closest].lerp(p, fraction)
			water.velocity[closest] = water.velocity[closest].lerp(v, fraction)
			if water.phase: water.phase.absorb(air.serials[i],water.serials[closest],amount,air.masses[i],water.sample_mg[closest])
			water.sample_mg[closest] = total
			water.carried_mg[closest] += amount
			water.set_mass_ratio(closest, float(total) / water.nominal_mg)
		else:
			if water.position.size() >= water.MAX_SAMPLES: continue
			water.add_sample(p, v, 0, float(amount) / water.nominal_mg)
			if water.phase: water.phase.absorb(air.serials[i],water.serials[-1],amount,air.masses[i],0)
			water.sample_mg.append(amount)
			water.carried_mg.append(amount)
		absorbed += amount
		remove.append(i)
		amounts.append(amount)
	for k in range(remove.size()-1, -1, -1):
		air.remove(remove[k], amounts[k])
	if absorbed:
		water.mass_mg += absorbed
		water._connect()
	return absorbed
