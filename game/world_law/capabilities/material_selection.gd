extends RefCounted
## A borrowed view of part of one live lot. The runner keeps this object
## until its last consumer leaves. A serial or a bit alone grants no right.
const Region = preload("res://world_law/capabilities/thermal_region.gd")
var token := 0
var _endpoint: WeakRef
var _generation := 0
var _lot := ""
var _marked := false


func bind(w) -> bool:
	if _endpoint or not w.current() or (not w.phase and not w.has_method("register_selection")): return false
	_endpoint = weakref(w)
	_generation = w.generation
	_lot = w.lot
	token = (w.phase if w.phase else w).register_selection(self)
	return true


## A charge holds its owner alive until the single shared commit, even
## when the last DAG node finishes between the quote and integration.
static func within(w, ceiling: int, claim: Dictionary) -> bool:
	if claim.is_empty(): return w.active_mg()<=ceiling
	return claim.owner.valid(w) and claim.revision==w.revision and claim.mg>0 and claim.mg<=ceiling


func valid(w) -> bool:
	if not _endpoint or _endpoint.get_ref()!=w or w.generation!=_generation or w.lot!=_lot: return false
	var registry = w.phase if w.phase else w
	return registry._owners.has(token) and registry._owners[token].get_ref()==self


## Called only after an accepted inlet transfer. Native births already
## carry the bit in their pending interval. Dispersed packets use serials.
func accept(w, previous: int) -> void:
	if not w.quadrature:
		for s in range(previous+1,w.issued+1): w.phase._mark(s,token)


## Snapshot only the material already present. A later inlet, including
## one welded to these grains, receives its own provenance.
func retain(w, component: int) -> Dictionary:
	if _marked or not w.quadrature or not valid(w): return {}
	var result: Dictionary = w.quadrature.measure(w,Transform3D.IDENTITY,{},token,true,true,component)
	if result.get("mg",0)<=0: return {}
	_marked = true
	return result


func survey(w, pose: Transform3D, geometry: Dictionary, capture: String) -> Dictionary:
	if not valid(w): return {}
	var mark := capture=="entering" or (capture=="once" and not _marked)
	var result := measure(w,pose,geometry,token,mark,not _marked)
	if not result.is_empty(): _marked = true
	return result


static func measure(w, pose: Transform3D, geometry: Dictionary, id := 0, mark := false, clear := false) -> Dictionary:
	var result := {"mg":0,"solid_mg":0,"inside_mg":0,"inside":Vector3.ZERO,"position":Vector3.ZERO,"velocity":Vector3.ZERO,"bit":0}
	if w.quadrature:
		result = w.quadrature.measure(w,pose,geometry,id,mark,clear)
		if result.is_empty(): return {}
	var region := Region.new()
	region.configure({"subject":{"spatial":{"geometry":geometry}},"power_w":0.,"direction":"extract","selection":"region"})
	region.pose = pose
	var local: Vector3 = result.inside*result.inside_mg
	var p: Vector3 = result.position*result.mg
	var v: Vector3 = result.velocity*result.mg
	for group in [w.dispersed] if w.quadrature else [w,w.dispersed]:
		var hits := region.coverage(group.position)
		if hits.size()!=group.serials.size(): return {}
		for i in group.serials.size():
			var serial: int = group.serials[i]
			var inside := hits[i]!=0
			if id:
				if id not in w.phase.tags.get(serial,[]):
					if not (mark and inside): continue
					w.phase._mark(serial,id)
			elif not inside: continue
			var mg: int = w.sample_mg[i] if group==w else group.masses[i]
			result.mg += mg
			if w.phase: result.solid_mg += int(w.phase.frozen.get(serial,0))
			if inside:
				result.inside_mg += mg
				local += group.position[i]*mg
			p += group.position[i]*mg
			v += group.velocity[i]*mg
	if result.inside_mg>0: result.inside = local/result.inside_mg
	if result.mg>0:
		result.position = p/float(result.mg)
		result.velocity = v/float(result.mg)
	return result
