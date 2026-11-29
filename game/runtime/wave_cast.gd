extends "res://runtime/cast.gd"
const MOUNT = preload("res://art_kit/effects/mount.gd")
var trial: Dictionary
var trace := false
var wave
var center: Vector3
var radius := 0.
var remaining_impulse := 0.
var paid_impulse := 0.
var received: Dictionary = {}
var front := preload("res://world_law/proxies/segmented_front.gd").new()
var channel_receipts := ChannelReceipt.TickQueue.new()
var rise: Curve
var apex: Curve


func setup(host, recipe: Dictionary, receipt: Dictionary, id: int) -> bool:
	if host.mana < receipt.upfront_mana:
		return false
	rise = load("res://art_kit/curves/" + trial.art.curve_id + ".tres")
	apex = load("res://art_kit/curves/" + trial.art.hold_curve + ".tres")
	center = host.player.global_position
	var space: PhysicsDirectSpaceState3D = host.get_world_3d().direct_space_state
	var ray = PhysicsRayQueryParameters3D.create(
		center + Vector3.UP * .5, center + Vector3.DOWN * 3.
	)
	ray.exclude = [host.player.get_rid()]
	var floor_hit = space.intersect_ray(ray)
	if floor_hit.is_empty():
		return false
	center = floor_hit.position + floor_hit.normal * .035
	wave = load(trial.art.carrier_scene).instantiate()
	host.add_child(wave)
	wave.global_position = center
	wave.configure(trial.art.palette)
	MOUNT.at_contact(floor_hit.collider, trial.art.support_mark, floor_hit.position, floor_hit.normal)
	MOUNT.at_contact(host, trial.art.birth_atom, floor_hit.position, floor_hit.normal)
	var law: Dictionary = trial.front.duplicate()
	law.layout = "ring"
	front.configure(host, law, recipe.Subjects[0].spatial.geometry.extent_m)
	front.attach(Transform3D(Basis(Quaternion(Vector3.UP, floor_hit.normal)), center))
	front.delivered.connect(_on_delivery)
	process_ended.connect(on_exit)
	host.player.intent = trial.art.pose
	host.director.play_at("low_rise", center, .85)
	return super.setup(host, recipe, receipt, id)


func action(pid: String, op: Dictionary, dt: float) -> bool:
	if op.ability == "impulse":
		paid_impulse = ratio() * quote.total_impulse_budget
		remaining_impulse = paid_impulse
		front.begin("cast/%d/%s" % [serial, pid], paid_impulse, channel_receipts)
		if trace:
			print("A4 COMMIT age=", elapsed, " paid_Ns=", paid_impulse)
		reserve = 0.
		return true
	return super.action(pid, op, dt)


func paid_step(pid: String, dt: float) -> void:
	if pid == trial.binding.prepare:
		var t: float = active[pid].time
		var charge: float = contracts[nodes[pid].contract].reserve.full_charge_s
		var f := rise.sample_baked(clampf(t / charge, 0., 1.))
		var h := apex.sample_baked(clampf((t - charge) / trial.art.hold_s, 0., 1.))
		arena.player.pose_weapon(f, 1.)
		wave.realized(lerpf(.92, .32, f) * lerpf(1., .25, h), .23 * (1. - h), 0.)
		return
	var reason := front.advance_sections(dt)
	radius = front.distance
	remaining_impulse = front.remaining_capacity
	if not wave.front_atom:
		wave.mount_front(trial.art.front_atom)
	var opening := rise.sample_baked(clampf(radius / 1.7, 0., 1.))
	wave.realized(radius, opening, opening)
	if wave.has_method("set_segment_states"):
		wave.set_segment_states(front.segment_states())
	if not reason.is_empty():
		finish(pid, {}, reason)


func _on_delivery(body: RigidBody3D, at: float, impulse_Ns: Vector3) -> void:
	received[body] = at
	if trace:
		print("A4 HIT ", JSON.stringify({"body": body.name, "r": at, "j_Ns": impulse_Ns.length()}))


func on_exit(_pid: String, reason: String, continuing: bool) -> void:
	if continuing:
		arena.player.pose_weapon(1., 0.)
		arena.player.release_weapon()
		arena.director.play_at("air_release", center, 1.)
	else:
		front.release()
		arena.player.release_weapon()
		wave.finish(reason)
		if trace:
			print(
				"A4 EXIT ",
				reason,
				" radius=",
				radius,
				" contacts=",
				received.size(),
				" delivered_Ns=",
				paid_impulse - remaining_impulse
			)
