extends RefCounted
## Deposition boundary for a controlled lot. The host pays for a mass,
## never a length. Geometry follows the integral of dm/(rho * area).
## A live reference can turn the next increment, never move the deposit.
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Faces = preload("res://world_law/capabilities/facet_growth.gd")
const SECTION_FILL := Faces.FILL
var _grains := {} # lane -> ordered material shares of the same advancing faces
var _tips := {} # lane -> last material serial, not an array index

static func _steer(frame: Basis, aim: Vector3, limit: float) -> Basis:
	if limit <= 0. or aim.length_squared() < .000001: return frame
	var normal := frame.y.cross(aim.normalized())
	if normal.length_squared() < .0000001: return frame
	return frame.rotated(normal.normalized(), minf(limit,frame.y.angle_to(aim))).orthonormalized()


## Seed coordinates are local to the inlet footprint. There is no
## object-space target mesh. Depth distributes a strip into a bed.
static func _seed(lane: int, count: int, spec: Dictionary) -> Vector2:
	var u := 2.*lane/maxi(1,count-1)-1. if count > 1 else 0.
	var v := 0.
	if count > 1 and spec.get("depth_m",0.) > 0.:
		v = 2.*fposmod(.5+(lane-(count-1)*.5)*.61803398875,1.)-1.
	return Vector2(u,v)


static func _seed_plane(w, mouth: Frame) -> Basis:
	var axes := mouth.pose.basis
	var axis := -axes.z
	var plane := Basis(axes.x,axis,axes.y)
	# A port on a support deposits on that support. Its inclination
	# contributes a shear rather than pushing the lower seeds underground.
	if axis.y > .1 and absf(mouth.pose.origin.y-w.bed_y) < .0001:
		var along := axis.slide(Vector3.UP)
		if along.length_squared() < .0001: along = axes.x.slide(Vector3.UP)
		along = along.normalized()
		plane = Basis(along,Vector3.UP,along.cross(Vector3.UP))
	return plane


## Independent face fronts on a bounded seed bed. The incident flux
## narrows away from the axis. Orientations come from stable local seed
## positions and do not depend on time or the number of surviving tips.
func _seeded(w, mouth: Frame, spec: Dictionary, target: Vector3, radius: float,
		due: int, rows: Array, max_speed: float) -> int:
	var plane := _seed_plane(w,mouth)
	var normal := plane.y
	var drive := -mouth.pose.basis.z
	var deflection := drive/normal.dot(drive)-normal
	var extent := Vector2(spec.span_m,spec.get("depth_m",0.))
	var area := Vector2(spec.section_m[0],spec.section_m[1])
	var weights := PackedFloat64Array()
	var start: Array[Vector2] = []
	var pitch := maxf(.000001,extent.x/maxi(1,int(spec.count)-1))
	var depth_gain := smoothstep(0.,pitch,extent.y)
	var aperture := maxf(.001,.5*extent.length())
	var total := 0.
	for lane in int(spec.count):
		var uv := _seed(lane,spec.count,spec)
		var pos := uv*extent*.5
		var exposure := cos(uv.x*spec.spread_rad)
		# Adjacent grains share a finite feeding area. At zero depth
		# this reduces to the same distribution as line deposition.
		var radial := pos.length()/aperture
		# Grains that meet the principal influx head-on consume a
		# larger fraction. Oblique neighbours can still grow laterally.
		var alignment := exposure*maxf(.05,1.-absf(uv.y)*.67)
		var bias := 1.+1.72*deflection.dot(plane.x)*uv.x
		var core := .052+pow(alignment,1.4)*pow(maxf(0.,1.-radial*radial),3.)
		var intensity := lerpf(1.,core*maxf(.15,bias),depth_gain)
		weights.append(exposure*exposure*intensity)
		total += weights[-1]
		start.append(uv)
	var left := due
	var remaining: int = w.MAX_SAMPLES-w.position.size()
	var delivered := 0
	for lane in weights.size():
		var share := mini(left,roundi(left*weights[lane]/total))
		total -= weights[lane]
		left -= share
		if share == 0: continue
		var uv := start[lane]
		var pos := uv*extent*.5
		var offset := plane.x*pos.x+plane.z*pos.y
		var origin := mouth.pose.origin+offset
		var velocity := mouth.velocity_at(offset)
		# A bounded, deterministic orientation at the seed. Independent
		# of sample count, evaluation order and the display clock.
		var twist := sin(PI*(3.*uv.x+uv.y))
		var frame := plane.rotated(normal,twist*minf(.75,2.22*spec.spread_rad))
		var deviation := (plane.x*(uv.x+1.15*twist)+plane.z*uv.y)*tan(spec.spread_rad)
		var tangent := frame.transposed()*(deflection+deviation)
		var slope := Vector2(tangent.x,tangent.z)
		var ids: PackedInt64Array = _grains.get(lane,PackedInt64Array())
		var cells := PackedInt32Array()
		var old := 0
		for serial in ids:
			var k: int = w.serials.find(serial)
			if k < 0 or not w.sections.has(serial) or w.phase.frozen.get(serial,0) != w.sample_mg[k]: break
			var slice: Dictionary = w.sections[serial]
			if slice.get("spent",false): break
			if slice.previous and not w.structure.intact(slice.previous,serial): break
			if cells.is_empty():
				frame = w.structure.orientation(serial)*slice.frame
				slope = slice.slope
				origin = w.position[k]-frame*Faces.offset(.5*slice.length,slope)
				velocity = w.velocity[k]
			cells.append(k)
			old += w.sample_mg[k]
		# No growth across a fracture or past a thawed root.
		if cells.size() != ids.size() or velocity.length() > max_speed: continue
		var capacity: int = (remaining+cells.size())*w.parcel_mg
		share = mini(share,capacity-old)
		if share <= 0: continue
		var cap := clampf(spec.lateral_ratio/(1.+spec.lateral_ratio) *
			(1.-minf(1.,spec.taper_m_inv*sqrt(area.x*area.y))),.012,.95)
		var ridge := Faces.shoulder(slope,cap)
		var advance := frame*Faces.offset(1.,slope)
		var slope_len := advance.length()
		var reach := target-origin
		var projection := reach.dot(advance)/slope_len
		var square := radius*radius-reach.length_squared()+projection*projection
		if square <= 0. or reach.length_squared() > radius*radius: continue
		var max_length := (sqrt(square)+projection)/slope_len
		if advance.y < 0.: max_length = minf(max_length,(origin.y-w.bed_y)/-advance.y)
		var density: float = 1.e6*w.phase.law.solid_density
		var room := floori(area.x*area.y*Faces.area_factor(cap,ridge)*max_length*density)
		share = mini(share,room-old)
		if share <= 0: continue
		var amount := old+share
		var front := Faces.advance(amount/density,area,spec.lateral_ratio,cap,ridge,max_length)
		var end := origin+advance*front.z
		if w._crosses_solid(origin,end): continue
		var from := 0
		var prior := 0
		var index := 0
		var nucleus := 0
		while from < amount:
			var k := cells[index] if index < cells.size() else -1
			var before: int = w.sample_mg[k] if k >= 0 else 0
			var mg := mini(amount-from,w.parcel_mg)
			var serial: int = w.serials[k] if k >= 0 else w.issued+w.MAX_SAMPLES-remaining-w.position.size()+1
			if not index: nucleus = serial
			if k < 0: remaining -= 1
			var a := Faces.level(float(from)/amount,cap,ridge)
			var b := Faces.level(float(from+mg)/amount,cap,ridge)
			var side := Faces.side(a,cap,ridge)
			var size := Vector2(front.x,front.y)*side
			var height := front.z*(b-a)
			var ratio := Faces.side(b,cap,ridge)/side
			var at := origin+advance*(.5*(a+b)*front.z)
			var section := {"previous":prior,"arc":a*front.z,"frame":w.sections[serial].frame if k >= 0 else frame,"length":height,
				"capacity":mg,"linear":mg/height,"width":size.x,"depth":size.y,
				"cap":ratio,"ridge":Faces.section(a,b,ridge,side),"slope":slope,"grain":nucleus}
			rows.append({"mg":mg-before,"at":at,"centroid":at,"velocity":velocity,"carried":velocity,
				"section":section,"serial":serial,"lane":lane,"index":k})
			prior = serial
			index += 1
			from += mg
		delivered += share
	return delivered


func plan(w, mouth: Frame, op: Dictionary, target: Vector3, due: int, rows: Array, max_speed: float) -> int:
	if not w.phase or not w.current() or due <= 0: return 0
	var spec: Dictionary = op.front
	var count := int(spec.count)
	var radius: float = op.subject.spatial.geometry.radius_m
	if spec.get("lateral_ratio",0.) > 0.:
		return _seeded(w,mouth,spec,target,radius,due,rows,max_speed)
	var axes := mouth.pose.basis
	var remaining := due
	var weights := PackedFloat64Array()
	var sum := 0.
	for lane in count:
		var u := 2.*lane/maxi(1,count-1)-1. if count > 1 else 0.
		var incidence := cos(u * spec.spread_rad)
		weights.append(incidence*incidence)
		sum += weights[-1]
	var slots: int = w.MAX_SAMPLES-w.position.size()
	var accepted := 0
	for lane in count:
		var share := mini(remaining, roundi(remaining*weights[lane]/sum))
		sum -= weights[lane]
		remaining -= share
		if share < 1: continue
		var u := 2.*lane/maxi(1,count-1)-1. if count > 1 else 0.
		var uv := _seed(lane,count,spec)
		var offset: Vector3 = axes.x*(u*.5*spec.span_m)+axes.y*(uv.y*.5*spec.get("depth_m",0.))
		var base := mouth.pose.origin + offset
		var v := mouth.velocity_at(offset)
		var frame := Basis(axes.x,-axes.z,axes.y).rotated(axes.y,-u*spec.spread_rad)
		var serial: int = _tips.get(lane,0)
		var partial := -1
		var section := {}
		var arc := 0.
		if serial:
			# A lost or remelted growth surface is not a licence to bridge
			# a gap. A new invocation can start afresh at the mouth.
			var i: int = w.serials.find(serial)
			if i < 0 or not w.sections.has(serial) or w.phase.frozen.get(serial,0) != w.sample_mg[i]: continue
			section = w.sections[serial].duplicate()
			frame = w.structure.orientation(serial) * section.frame
			arc = section.arc + section.length
			base = w.position[i] + frame.y * (.5*section.length)
			v = w.velocity[i]
			if section.capacity > w.sample_mg[i]: partial = i
		if v.length() > max_speed or base.distance_to(target) > radius: continue
		while share > 0 and (slots > 0 or partial >= 0):
			var existing: int = w.sample_mg[partial] if partial >= 0 else 0
			if partial < 0:
				var size := maxf(.22, 1.-spec.taper_m_inv*arc)
				var width: float = spec.section_m[0]*size
				var depth: float = spec.section_m[1]*size
				var linear: float = width * depth * SECTION_FILL * w.phase.law.solid_density * 1.e6
				var stride := minf(w.spacing*1.8, .12/maxf(.001,spec.bend_rad_m))
				var capacity := maxi(1,mini(w.parcel_mg,roundi(linear*stride)))
				if serial:
					frame = _steer(frame,target-base, spec.bend_rad_m * section.length)
				section = {"previous":serial,"arc":arc,"frame":frame,"capacity":capacity,"length":0.,
					"width":width,"depth":depth,"linear":linear}
			var mg := mini(share,section.capacity-existing)
			var length: float = mg/section.linear
			var end := base + frame.y*length
			if end.distance_to(target) > radius or end.y < w.bed_y-.00001 or w._crosses_solid(base,end): break
			section.length += length
			var center: Vector3 = end - frame.y*(.5*section.length)
			if partial < 0:
				serial = w.issued + w.MAX_SAMPLES - slots - w.position.size() + 1
				slots -= 1
			rows.append({"mg":mg,"at":base.lerp(end,.5),"centroid":center,"velocity":v,"carried":v,
				"section":section,"serial":serial,"lane":lane,"index":partial})
			share -= mg
			accepted += mg
			arc += length
			partial = -1
			base = end
	return accepted


func commit(w, source: String, parts: Array, amount: int) -> bool:
	var book = w.flow.ledger
	var dest = book.world(w.world_id)
	if not w.current() or amount <= 0 or w.active_mg()+amount > Flow.cell(dest).capacity_mg \
			or amount > w.flow.mobile_mg(book.world(source),w.lot): return false
	if not book.split_lot(source,w.world_id,w.lot,amount): return false
	var phase = w.phase
	for part: Dictionary in parts:
		var mg: int = part.mg
		var k: int = part.index
		var s: int = part.serial
		if k < 0:
			if part.section.has("grain"):
				if not _grains.has(part.lane): _grains[part.lane] = PackedInt64Array()
				_grains[part.lane].append(s)
			w.add_sample(part.centroid,part.velocity,0,float(mg)/w.nominal_mg)
			w.position[-1] = part.centroid
			w.sample_mg.append(mg)
			w.carried_mg.append(mg)
			w.transferred_count += 1
		else:
			w.structure.extend_rest(s,part.centroid-w.position[k])
			w.position[k] = part.centroid
			w.sample_mg[k] += mg
			w.carried_mg[k] += mg
			w.set_mass_ratio(k,float(w.sample_mg[k])/w.nominal_mg)
		w.sections[s] = part.section
		_tips[part.lane] = s
		phase.frozen[s] = phase.frozen.get(s,0)+mg
		phase.energy[s] = -phase.frozen[s]*phase.law.fusion_j_kg
	w._neighbours.clear()
	w._inlet_revision = w.revision
	phase.inlet_uj -= amount*(phase.law.fusion_j_kg + phase.law.sensible(phase.law.inlet_k))
	w.mass_mg += amount
	phase.solid_mg += amount
	Flow.solids(dest)[w.lot] = phase.solid_mg
	w.flow.refresh_profile(dest)
	return true
