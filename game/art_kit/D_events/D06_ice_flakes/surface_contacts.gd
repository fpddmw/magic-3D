extends RefCounted
## Read-only D06 sampler. A ticket represents a measured change in the
## surface. Only trailing visual detail is sampled, never real fragments.
var time := 0.
var revision := -1
var generation := -1
var new_source := false
var lot := ""
var material := ""
var gravity := Vector3.DOWN*9.81
var floor_y := 0.
var dt := 0.
var pitch := 0.
var sites := PackedByteArray()
var fronts := PackedInt32Array()
var cumulative := PackedFloat32Array()
var cuts := PackedInt32Array()
var cut_weights := PackedFloat32Array()
var exposed_m2 := 0.
var split_m2 := 0.
var split_site := -1
var impulses: Array[Dictionary] = []
var influx := 0.
var impulse := 0.
var peak := -1
var impact_weights := PackedFloat32Array()
var _envelope := 0.
var attack := 0.


func accept(kind: StringName, packet: Dictionary, subject: String) -> bool:
	if kind!=&"phase_fraction" or packet.get("world_id")!=subject or not packet.has("moving_phase"): return false
	var state: Dictionary = packet.moving_phase
	if not state.has("resolved") or packet.world_generation<generation: return false
	var q: Dictionary = state.resolved
	if not q.has("changes") or q.dt_s<=0.: return false
	if packet.world_generation==generation and (lot!=state.lot or state.revision<=revision): return false
	new_source = packet.world_generation!=generation
	if new_source:
		time = 0.
		_envelope = 0.
	generation = packet.world_generation
	lot = state.lot
	revision = state.revision
	dt = q.dt_s
	time += dt
	material = state.substance
	pitch = q.spacing_m
	gravity = q.gravity
	floor_y = state.bed_y
	sites = q.changes
	fronts.clear()
	cumulative.clear()
	cuts.clear()
	cut_weights.clear()
	exposed_m2 = 0.
	split_m2 = 0.
	split_site = -1
	impulses.clear()
	peak = -1
	impact_weights.clear()
	influx = 0.
	impulse = 0.
	# Stratify large wet fronts. Point order changes at compaction, while
	# the mechanical scar ID stays on both lips of an exposed section.
	var weight := 0.
	var first := 0
	var largest := 0.
	while first<sites.size() and sites.decode_u32(first+44)>0:
		var area := sites.decode_float(first+28)
		split_m2 += absf(area)
		if absf(area)>largest:
			largest = absf(area)
			split_site = first
		if area>0.:
			cuts.append(first)
			exposed_m2 += area
			cut_weights.append(exposed_m2)
		first += 48
	var stride := maxi(1,ceili((sites.size()-first)/(192.*48.)))
	for j in range(first+48*(revision%stride),sites.size(),48*stride):
		var speed := sites.decode_float(j+28)
		var rate := sites.decode_float(j+12)*.000001
		var value := rate*smoothstep(.014,.39,speed)*sqrt(minf(2.9,speed))
		if value<.0000001: continue
		if value>weight:
			weight = value
			peak = j
		influx += value*stride
		fronts.append(j)
		cumulative.append(influx)
	for hit: Dictionary in q.impacts:
		var strength: float = hit.impulse.length()
		if strength<=0.: continue
		impulse += strength
		impulses.append(hit)
		impact_weights.append(impulse)
	# Ignore the steady part of a support constraint even for a heavy body.
	attack = maxf(0.,impulse-_envelope*1.19)
	_envelope = maxf(impulse,_envelope*exp(-dt*4.3))
	return true


## Pick actual sites in proportion to their share of the incident load.
## Taking one sample in each equal interval keeps distant hits visible.
func impact(fraction: float) -> Dictionary:
	var index := impact_weights.bsearch(impulse*fraction)
	return impulses[mini(index,impulses.size()-1)]


func position(j: int) -> Vector3:
	return Vector3(sites.decode_float(j),sites.decode_float(j+4),sites.decode_float(j+8))


func select(x: float) -> int:
	return fronts[mini(fronts.size()-1,cumulative.bsearch(influx*x))]


func exposed_site(x: float) -> int:
	return cuts[mini(cuts.size()-1,cut_weights.bsearch(exposed_m2*x))]


func intensity() -> float:
	return 1.-exp(-influx/(dt*21.))


func shock() -> float:
	return 1.-exp(-attack/74.)
