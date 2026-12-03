extends Node3D
## The node's origin is a movable guide anchor. Drive a found rigid body by a
## bounded force, including the force required just to hold it against gravity.
const Grant = preload("res://world_law/capabilities/arcane_grant.gd")
var _grant: Grant
var _body: RigidBody3D
var _speed: float
var _response_s: float
var admitted_flight := false


func attach(grant: Grant, max_speed_m_s: float, response_s := .18) -> bool:
	if _grant or not is_inside_tree() or not grant or not grant.is_active() or grant.capability != "guided_motion":
		return false
	if not is_finite(max_speed_m_s) or not is_finite(response_s) or max_speed_m_s <= 0. or response_s <= 0.:
		return false
	var target := grant.holder.engine_binding as RigidBody3D
	if not is_instance_valid(target) or target.freeze or not target.is_inside_tree() or target.get_world_3d() != get_world_3d():
		return false
	if grant.relation.endpoints.get("subject", grant.holder.world_id) != grant.holder.world_id:
		return false
	if not grant.bind_provider(self):
		return false
	_grant = grant
	_body = target
	_speed = max_speed_m_s
	_response_s = response_s
	return true


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_grant) or not _grant.is_active():
		return
	if not is_instance_valid(_body) or not _body.is_inside_tree() or _grant.holder.engine_binding != _body:
		_grant.sever_relation("target_lost")
		return
	if _body.freeze:
		return
	var state := PhysicsServer3D.body_get_direct_state(_body.get_rid())
	if not state:
		return
	var center := state.transform.origin + state.center_of_mass
	var desired := ((global_position - center) / _response_s).limit_length(_speed)
	var acceleration := (desired - state.linear_velocity) / maxf(_response_s, dt)
	var limit_N := _grant.relation.capacity_micro / 1000000.
	var impulse := (_body.mass * (acceleration - state.total_gravity)).limit_length(limit_N) * dt
	if admitted_flight:
		# Steer an already-paid launch without supplying positive kinetic work.
		var axis := (global_position - center).normalized()
		var velocity := state.linear_velocity
		var speed := velocity.length()
		if speed < 0.0001 or velocity.dot(axis) <= 0.0:
			return
		var angle := velocity.angle_to(axis)
		if angle < 0.0001:
			return
		var cap := 2.0 * asin(minf(1.0, limit_N * dt / (2.0 * _body.mass * speed)))
		var ratio := minf(clampf(dt / _response_s, 0.0, 1.0), cap / angle)
		var direction := velocity.normalized().slerp(axis, ratio)
		impulse = (direction * speed - velocity) * _body.mass
	if impulse.is_zero_approx():
		return
	_body.apply_central_impulse(impulse)
	var link := _grant.relation
	var receipt := ChannelReceipt.committed("guide/%d/%d" % [get_instance_id(), Engine.get_physics_frames()],
		link.endpoints.source, _grant.holder.world_id, "guided_motion", "mechanical",
		{"region_key": "body", "position": center, "anchor": global_position},
		{"relation_id": link.relation_id, "capacity_N": limit_N}, {"applied_impulse_Ns": impulse})
	_grant.receipts.enqueue(receipt)
