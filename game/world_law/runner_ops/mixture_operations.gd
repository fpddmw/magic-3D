extends RefCounted
## Admission has already bounded a spherical or swept region on a live air
## selection. One conserved measure is divided over both space and travel.
## This adapter never chooses a flame, a reaction, a hit, or a trajectory.
const Measure = preload("res://world_law/capabilities/region_measure.gd")
const Frame = preload("res://world_law/capabilities/fluid_frame.gd")
const Admission = preload("res://world_law/runner_ops/flow_admission.gd")


static func _vector(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])


# Integral of the closed share of a smooth valve. A partial first or
# last tick must debit the same quantity as two shorter intervals.
static func _closed(t: float, width: float) -> float:
	if width<=0.: return 0.
	var u := clampf(t/width,0.,1.)
	return width*u*(1.-u*u*(1.-.5*u))


static func prepare(r,node: Dictionary,rule: Dictionary,op: Dictionary,frame: Frame,gain: float,dt: float,
		span: Vector2,start: float) -> float:
	node.feed = {}
	if op.has("rise_s") or op.has("fade_s"):
		var gate: Array = op.get("window_s",[0.,node.duration])
		var since: float = start-gate[0]
		var left: float = gate[1]-start
		var rise: float = op.get("rise_s",0.)
		var fade: float = op.get("fade_s",0.)
		var loss := _closed(since+dt,rise)-_closed(since,rise)+_closed(left,fade)-_closed(left-dt,fade)
		gain *= clampf(1.-loss/dt,0.,1.)
	if gain<=0. or rule.samples.is_empty(): return 0.
	var choice: Dictionary = rule.samples[0]
	var air = choice.air
	var env = air.reaction
	if not env or not env.permitted(r._actor,r._mana_id,choice.ticket):
		node.flow_error = "missing_mixture_grant"
		return 0.
	var channel: String = env.delivery_channel(op)
	var issuing := channel=="volatile"
	if not env.allows(r._actor,channel):
		node.flow_error = "mixture_channel_denied"
		return 0.
	var rate: float = op.rate_kg_s if issuing else op.power_w
	var capacity := roundi(1.e6*(op.total_kg if issuing else op.total_j))
	node.delivery_limit = capacity
	node.delivery_refused = false
	var prior: int = node.get("released",0)
	if prior>=capacity: return 0.
	var opening: float = node.get("meter",0.)
	var quantity: float = minf(capacity-prior,rate*gain*dt*1.e6)
	var due := mini(capacity-prior,roundi(quantity+opening))
	var geometry: Dictionary = op.subject.spatial.geometry
	var measure := Measure.new()
	# Mobile fire is deposited at the aperture itself. It does not
	# occupy the gas lattice until it has moved and released heat.
	var pitch: float = 0. if channel=="flame" else air.h
	measure.sample(geometry,frame,pitch,op.get("line_weights",[]),span)
	var velocity := frame.pose.basis*_vector(op.velocity_m_s) if issuing or channel=="flame" else Vector3.ZERO
	if not env.contains(measure.points,measure.radius,velocity):
		node.delivery_refused = true
		return 0.
	node.meter = opening+quantity-due
	if due>0:
		var sign_value := -1 if channel=="extract" else 1
		node.feed = {"env":env,"ticket":choice.ticket,"measure":measure,
			"channel":channel,
			"v":velocity,"mg":due if issuing else 0,"uj":0 if issuing else due*sign_value}
		if issuing: node.issue_micro = due*int(Admission.TARIFF.data.creation_micro_per_mg)
	return minf(gain,quantity/(rate*dt*1.e6))


static func apply(r,node: Dictionary) -> String:
	var job: Dictionary = node.get("feed",{})
	if job.is_empty(): return ""
	node.feed = {}
	if not job.env.permitted(r._actor,r._mana_id,job.ticket): return "mixture_authority_lost"
	if not job.env.accept(job,r,node): return "mixture_supply_refused"
	node.released = node.get("released",0)+job.mg+absi(job.uj)
	return ""
