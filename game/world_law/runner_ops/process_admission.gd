extends RefCounted
## Reconstruct the process bounds from the decoded six faces. Dependencies
## below carry ordering and typed, read-only subsets, never new authority.
const SPEC = preload("res://data/magic_v0_5/flow/process_contract.json")
const SUPPLY := ["metered_create", "metered_gather", "intercept_flux"]


static func _positive(x: Variant, high: float) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(x) and x>0 and x<=high


static func _fact(f: Variant, duration: float, listen: bool, supply: bool) -> bool:
	if not f is Dictionary or not f.get("fact") is String: return false
	var name: String = f.fact
	var size := 1
	if SPEC.data.measures.has(name):
		if not _positive(f.get("at"), SPEC.data.measures[name]): return false
		size += 1
	elif not name in SPEC.data.signals: return false
	if name in ["received_kg","exhausted"] and not supply: return false
	if listen:
		size += 1
		match f.get("mode"):
			"first","each":
				if not _positive(f.get("hold_s"),duration): return false
				size += 1
				if f.mode=="each":
					if not _positive(f.get("times"),SPEC.data.max_events) or int(f.times)!=f.times \
							or not _positive(f.get("gap_s"),duration) or f.gap_s<SPEC.data.min_interval_s: return false
					size += 2
			"while": pass
			_: return false
	return size==f.size()


static func _valid(node: Dictionary, nodes: Dictionary) -> bool:
	var span: float = node.duration
	var p: Dictionary = node.contract.process
	var op: Dictionary = node.operations.active[0]
	if not p.keys().all(func(k): return k in SPEC.data.fields): return false
	for k in ["delay_s","rise_s","fade_s","period_s","on_s"]:
		if p.has(k) and not _positive(p[k],span): return false
	if not _positive(p.get("gain",1.),1.) or p.get("delay_s",0.)>=span or p.has("period_s")!=p.has("on_s"): return false
	if p.has("period_s") and (p.period_s<SPEC.data.min_interval_s or p.on_s>p.period_s or span>p.period_s*SPEC.data.max_events):
		return false
	var supply: bool = op.ability in SUPPLY
	for k in ["until","when"]:
		if p.has(k) and not _fact(p[k],span,k=="when",supply): return false
	if p.has("incident") and (op.ability!="intercept_flux" or p.incident!="present"): return false
	if p.has("select") or p.has("selected_by"):
		if op.ability=="bias_growth" or op.get("selection")=="material": return false
		if p.has("select"):
			if p.has("selected_by") or not p.select in SPEC.data.selection or (p.select=="delivered")!=supply: return false
			if supply and (op.get("entry_phase")=="solid" or op.has("front")): return false
		elif not p.selected_by is String or supply or not node.parents.any(func(e): return e.from==p.selected_by) \
				or not nodes[p.selected_by].contract.process.has("select"): return false
	if p.has("direction") and (not p.direction in SPEC.data.directions or op.ability!="bias_growth"): return false
	var frame: Variant = p.get("frame")
	var space: Dictionary = op.subject.spatial
	if p.has("frame") and (not frame in SPEC.data.frames or supply or space.reference.has("track")): return false
	if (frame in ["origin","last","velocity","trace","span"])!=p.has("frame_from"): return false
	if p.has("frame_from"):
		if not p.frame_from is String or p.frame_from==node.id or not nodes.has(p.frame_from): return false
		if frame!="span" and not node.parents.any(func(e): return e.from==p.frame_from): return false
	if (frame=="front")!=p.has("speed_m_s"): return false
	if frame=="front" and (space.geometry.shape!="sphere" or not _positive(p.speed_m_s,SPEC.data.max_speed_m_s)): return false
	if frame in ["span","trail","trace"] and space.geometry.shape!="path": return false
	if frame=="impact" and p.get("when",{}).get("fact") not in ["contact","separate","enter","exit","fracture"]: return false
	if p.has("via") or p.has("flux_w_m2"):
		var via: Variant = p.get("via")
		if op.ability!="exchange_heat" or via not in SPEC.data.interfaces: return false
		if via=="volume":
			if p.has("flux_w_m2"): return false
		elif not _positive(p.get("flux_w_m2"),SPEC.data.max_flux_w_m2): return false
		if via=="contact" and (frame!="impact" or space.geometry.shape!="sphere" \
				or p.when.fact!="contact" or p.when.mode!="while"): return false
	var events := ["timeout","release"]
	if p.has("until"): events.append("ready")
	var edges := {}
	for e: Dictionary in node.routes:
		if e.event not in events or e.when!="always" or not e.handoff.is_empty(): return false
		if not edges.has(e.event): edges[e.event] = []
		var destinations: Array = edges[e.event]
		if (e.to==null and not destinations.is_empty()) or null in destinations: return false
		destinations.append(e.to)
	return edges.size()==events.size()


## At most eight nodes. Check every possible antichain, not just root count.
static func validate(rules: Dictionary, nodes: Dictionary, order: Array, limits: Dictionary, horizon: float, totals: Dictionary) -> bool:
	var domain := []
	var ancestry := {}
	var ends := {}
	var longest := 0.
	for i in order.size():
		var n: Dictionary = nodes[order[i]]
		if not _valid(n,nodes): return false
		var r: Dictionary = rules[n.rule]
		var input: Dictionary = r.targets[r.input]
		var pin: Dictionary = r.bindings[r.input]
		pin = pin.get("pin",pin)
		if pin.get("kind")!="flow": return false
		var here := [pin.key,pin.generation,input.lot,input.medium]
		if domain.is_empty(): domain = here
		if domain!=here: return false
		var prior := 0.
		var mask := 0
		for edge: Dictionary in n.parents:
			var bit := 1<<order.find(edge.from)
			if n.parents.filter(func(e): return e.from==edge.from).size()!=1: return false
			mask |= bit | int(ancestry[edge.from])
			prior = maxf(prior,ends[edge.from])
		ancestry[n.id] = mask
		ends[n.id] = prior + n.duration
		longest = maxf(longest,ends[n.id])
	for key in order:
		var spec: Dictionary = nodes[key].contract.process
		if spec.get("frame")=="span" and ((int(ancestry[key]) & (1<<order.find(spec.frame_from))) \
				or (int(ancestry[spec.frame_from]) & (1<<order.find(key)))): return false
	if longest>limits.duration_s or absf(longest-horizon)>.00000051: return false
	var peak: Array[float] = [0.,0.,0.]
	for subset in range(1,1<<order.size()):
		var count := 0
		var concurrent := true
		var force := 0.
		var acceleration := 0.
		var heat := 0.
		for i in order.size():
			if not (subset & (1<<i)): continue
			if subset & int(ancestry[order[i]]):
				concurrent = false
				break
			count += 1
			var op: Dictionary = nodes[order[i]].operations.active[0]
			force += float(op.get("max_force_n",0.))
			acceleration += float(op.get("max_accel_m_s2",0.))
			heat += float(op.get("power_w",0.))
		if not concurrent: continue
		if count>limits.entry: return false
		peak[0] = maxf(peak[0],force)
		peak[1] = maxf(peak[1],acceleration)
		peak[2] = maxf(peak[2],heat)
	totals.sustained_force_ceiling_n = peak[0]
	totals.acceleration_ceiling_m_s2 = peak[1]
	if totals.has("heat_w"): totals.heat_w = peak[2]
	return true
