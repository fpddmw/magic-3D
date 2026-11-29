extends "res://runtime/cast.gd"
## A trusted execution proxy owns travel and settlement. It returns an empty reason
## to keep flying, or the actual terminal reason. The cast owns payment and exit.
class FirstContact extends "res://world_law/arc_front.gd":
	func advance_flight(cast, dt: float) -> String:
		var hit := advance(dt)
		if not hit.is_empty():
			cast.settle_first_contact(hit)
			return "contact"
		return "completed" if distance >= limit - .00001 else ""


# Providers install script types here; recipe bytes can only select a registered ID.
# Each type exposes configure/attach, pose, heading, bank, distance, limit,
# half_width, arc_mix and advance_flight(cast, paid_dt).
static var execution_proxies := {"first_contact": FirstContact}

var trial: Dictionary
var front
var channel_receipts := ChannelReceipt.TickQueue.new()
var effect
var in_flight := false
var at_apex := false
var impulse := 0.
var receipts: Array = []
var exit_reason := ""
var trace := false

func record(kind: String, info: Dictionary = {}) -> void:
	if trace:
		info.merge({"event":kind,"cast":serial,"tick":Engine.get_physics_frames(),"age":snappedf(elapsed,.0001)})
		print("F03 ",JSON.stringify(info))

func setup(host, recipe: Dictionary, receipt: Dictionary, id: int) -> bool:
	if host.mana < receipt.upfront_mana:
		return false
	var mode: String = trial.binding.get("execution_mode", "first_contact")
	if not execution_proxies.has(mode):
		exit_reason = "capability_gap"
		return false
	front = execution_proxies[mode].new()
	front.configure(host,trial.front,recipe.Subjects[0].spatial.geometry.extent_m)
	effect = load(trial.art.carrier_scene).instantiate()
	host.add_child(effect)
	effect.configure(trial.art,front.half_width,front.arc_mix)
	host.player.intent=trial.art.get("pose","B07")
	host.player.pose_weapon(0.,trial.art.weight)
	front.attach(host.player.blade_socket())
	effect.global_transform = front.pose
	effect.enter_birth()
	process_ended.connect(on_process_ended)
	var ok := super.setup(host,recipe,receipt,id)
	record("prepare",{"form":trial.art.form,"width_m":trial.front.width_m,"curve":trial.art.curve_id,
		"mana_after_entry":host.mana,"root":str(host.player.blade_root.global_position)})
	return ok

func start(pid: String) -> void:
	super.start(pid)
	if pid == trial.binding.flight and active.has(pid) and not in_flight:
		launch()


func action(pid: String, op: Dictionary, dt: float) -> bool:
	if pid == trial.binding.flight:
		if op.ability == "impulse":
			impulse = ratio()*quote.total_impulse_budget
			reserve = 0.
			return true
		if op.ability == "attenuate":
			# The optical ledger follows the committed front; close() removes its handle.
			arena.world.optical["%d/%s" % [serial,op.target]] = {
				"center":front.pose.origin,"normal":front.pose.basis.y,"radius":front.half_width,
				"transmission":arena.world.units.transmission}
			return true
	return super.action(pid,op,dt)

func camera_load() -> float:
	return effect.camera_weight

func paid_step(pid: String, dt: float) -> void:
	if pid == trial.binding.prepare:
		var t := float(active[pid].time)
		var duration := float(contracts[nodes[pid].contract].max_s)-float(trial.art.hold_s)
		var f := clampf(t/duration,0.,1.)
		var hold := clampf((t-duration)/maxf(.001,trial.art.hold_s),0.,1.)
		arena.player.pose_weapon(f,trial.art.weight)
		front.attach(arena.player.blade_socket())
		effect.global_transform = front.pose
		if trial.art.get("formation","edge_draw") == "edge_draw":
			effect.global_position += front.pose.basis.x*front.half_width*(1.-f)
		var edge_s: float = trial.art.get("edge_open_s", duration)
		effect.prepare(clampf((t - duration + edge_s) / edge_s, 0., 1.), hold)
		if effect.birth:
			effect.birth.sample(f * effect.birth.DURATION)
		if trial.art.hold_s > 0 and not at_apex and t+.00001 >= duration:
			at_apex = true
			record("apex",{"hold_s":trial.art.hold_s})
		return
	if pid != trial.binding.flight:
		return
	var reason: String = front.advance_flight(self, dt)
	effect.global_transform = front.pose
	for op in nodes[pid].active:
		if op.ability == "attenuate":
			arena.world.optical["%d/%s" % [serial,op.target]].center = front.pose.origin
	if trace and (Engine.get_physics_frames() % 6 == 0 or not reason.is_empty()):
		record("front", {"distance_m": front.distance, "position": str(front.pose.origin)})
	if not reason.is_empty():
		finish(pid, {}, reason)


func settle_first_contact(result: Dictionary) -> void:
	if not receipts.is_empty():
		return
	var body: PhysicsBody3D = result.body
	var applied := Vector3.ZERO
	if body is RigidBody3D and impulse > 0.:
		var j: Vector3 = front.heading * impulse
		if arena.world.deliver(body, j, result.point, true):
			applied = j
	impulse = 0.
	var receipt := ChannelReceipt.new()
	receipt.source = "cast/%d" % serial
	receipt.receipt_id = receipt.source + "/first_contact"
	receipt.commit_tick = Engine.get_physics_frames()
	receipt.receivers.append("body/%d" % body.get_instance_id())
	receipt.capability = "front_propagation"
	receipt.channel = "contact"
	receipt.locality = {"point": result.point, "normal": result.normal, "u": result.u}
	receipt.facts = {"contact": true}
	receipt.changes = {"front_stopped": true, "applied_impulse_Ns": applied}
	channel_receipts.enqueue(receipt)
	receipts.append(result)  # v0.3 replay also checks the original collider reference.
	record("contact", {"collider": body.name, "point": str(result.point), "normal": str(result.normal),
		"body_origin": str(body.global_position), "distance_m": front.distance, "u": result.u, "impulse": applied.length()})
	effect.global_transform = front.pose
	var feedback = effect.contact(result.point, result.normal, result.u)
	arena.camera_response.kick(trial.art.get("contact_shake_m", 0.))
	if feedback:
		record("contact_feedback", {"flash_origin": str(feedback.global_position), "scene": feedback.scene_file_path})


func launch() -> void:
	in_flight = true
	arena.player.pose_weapon(1.,0.)
	front.attach(arena.player.blade_socket())
	effect.global_transform = front.pose
	effect.launch()
	record("launch",{"root":str(arena.player.blade_root.global_position),
		"tip":str(arena.player.blade_tip.global_position),"axis":str(front.heading),
		"plane_normal":str(effect.global_basis.y),"roll_deg":rad_to_deg(front.bank),
		"heading_dot_normal":front.heading.dot(effect.global_basis.y),
		"budget":impulse,"distance_limit":front.limit})
	arena.player.release_weapon(trial.art.get("launch_pose",arena.player.intent))

func on_process_ended(pid: String, reason: String, continuing: bool) -> void:
	if continuing:
		return
	exit_reason = reason
	if not in_flight:
		arena.player.release_weapon()
	effect.finish(reason)
	record("exit",{"process":pid,"reason":reason,"distance_m":front.distance,
		"receipts":receipts.size(),"ending":"retract" if reason=="released" else "erosion",
		"mana":arena.mana})
