extends RefCounted

const CONTRACT := "res://assets/animations/motion_clearance_contract.json"
const PROFILES := {
	"mage": ["idle", "move", "cast", "dodge", "channel_loop", "channel_release", "channel_interrupted", "cast_t1_quick", "cast_t3_ritual"],
	"stone_knight": ["idle", "move", "heavy_cleave", "stagger", "poise_break"],
}
const FOOT_MIN := -0.04
const FOOT_MAX := 0.06
const GRIP_LIMIT := 0.015


static func sample_pose(rig, clip: StringName, seconds: float) -> void:
	var player: AnimationPlayer = rig.animation_player
	player.stop()
	rig.skeleton.reset_bone_poses()
	rig.play_clip(clip)
	player.seek(seconds, true, true)
	rig.skeleton.force_update_all_bone_transforms()
	# A manual seek doesn't reach the normal deferred skeleton update before the
	# next sample. Update the authored attachments from this same pose.
	for attachment in rig.skeleton.find_children("*", "BoneAttachment3D", false, false):
		(attachment as BoneAttachment3D).on_skeleton_update()


static func _skin_probes(rig, height_limit: float) -> Array:
	var sk: Skeleton3D = rig.skeleton
	var samples: Array = []
	for child in rig.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if not mesh.skin:
			continue
		var binds: Array[Transform3D] = []
		var bones: Array[int] = []
		for index in mesh.skin.get_bind_count():
			var named := mesh.skin.get_bind_name(index)
			bones.append(sk.find_bone(named) if named != &"" else mesh.skin.get_bind_bone(index))
			binds.append(mesh.skin.get_bind_pose(index))
		for surface in mesh.mesh.get_surface_count():
			var values := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = values[Mesh.ARRAY_VERTEX]
			var weights: PackedFloat32Array = values[Mesh.ARRAY_WEIGHTS]
			var indices: PackedInt32Array = values[Mesh.ARRAY_BONES]
			var stride := roundi(float(weights.size()) / vertices.size())
			for index in vertices.size():
				if vertices[index].y >= height_limit:
					continue
				var influences: Array = []
				for slot in stride:
					var i := index * stride + slot
					if weights[i] > 0.00001:
						var link := indices[i]
						if bones[link] >= 0:
							influences.append([bones[link], (binds[link] * vertices[index]) * weights[i], weights[i]])
				if not influences.is_empty():
					samples.append(influences)
	return samples


static func _lowest_point_y(probes: Array, sk: Skeleton3D, poses: Array[Transform3D]) -> float:
	var lowest := INF
	for vertex in probes:
		var skinned := Vector3.ZERO
		for influence in vertex:
			var pose := poses[influence[0]]
			skinned += pose.basis * influence[1] + pose.origin * influence[2]
		lowest = minf(lowest, sk.to_global(skinned).y)
	return lowest


static func _time_samples(clip: Animation) -> Array[float]:
	var result: Array[float] = []
	# Measure subframes between authored keys as well as the exact battle markers.
	for index in ceili(clip.length * 240.0) + 1:
		result.append(minf(index / 240.0, clip.length))
	for label in clip.get_marker_names():
		var time := clip.get_marker_time(label)
		var existing := result.find_custom(func(at: float): return is_equal_approx(at, time))
		if existing < 0:
			result.append(time)
		else:
			result[existing] = time
	result.sort()
	return result


static func audit_actor(rig, key: String, prop: Node3D) -> Dictionary:
	var file := FileAccess.open(CONTRACT, FileAccess.READ)
	var contract: Variant = JSON.parse_string(file.get_as_text()) if file else null
	if not contract is Dictionary or not contract.has(key) or not prop:
		return {"ok": false, "reason": "missing measured hull or mounted weapon"}
	var socket: Node3D = rig.socket(&"SwordSocket" if key == "stone_knight" else &"StaffSocket")
	var grip := prop.find_child("Grip", true, false) as Node3D
	if not socket or not grip or rig.motion_source != "cc0_retargeted_ual1":
		return {"ok": false, "reason": "missing authored grip / socket or native motion library"}
	var sk: Skeleton3D = rig.skeleton
	var probes := _skin_probes(rig, 0.195 if key == "stone_knight" else 0.152)
	if probes.is_empty():
		return {"ok": false, "reason": "no skinned sole vertices"}
	var whole_skin := _skin_probes(rig, INF)

	var hull_points := PackedVector3Array()
	var prop_meshes := prop.find_children("*","MeshInstance3D",true,false)
	if prop is MeshInstance3D:
		prop_meshes.append(prop)
	for item in prop_meshes:
		var part := item as MeshInstance3D
		var hull := part.mesh.create_convex_shape(true,false)
		var to_prop := prop.global_transform.affine_inverse()*part.global_transform
		for point in hull.points:
			hull_points.append(to_prop*point)
	if hull_points.is_empty():
		return {"ok":false,"reason":"missing equipped mesh vertices"}
	var profile: Dictionary = contract[key]
	var volumes: Array = []
	for line in profile.capsules:
		volumes.append([line[0], sk.find_bone(line[0]), sk.find_bone(line[1]), line[2], line[3], line[4]])
	var ends: Array = profile.weapon_axis_ends_m
	var result := {"ok": true, "clips": {}, "sole_probe_vertices": probes.size(), "capsules": profile.capsules}
	for name in PROFILES[key]:
		var clock: AnimationPlayer = rig.animation_player
		var anim := clock.get_animation(name)
		if not anim:
			result.ok = false
			continue
		var times := _time_samples(anim)
		var min_foot := INF
		var max_foot := -INF
		var min_support := INF
		var max_support := -INF
		var landing_ok := true
		var error := 0.0
		var clearance := INF
		var penetrations := 0
		var lowest_weapon := INF
		var knee_min := INF
		var lowest_complete_prop := INF
		var max_wrist_step := 0.0
		var last_wrist := Quaternion.IDENTITY
		var has_previous := false
		var axis_at_beat := {}
		var wrist_translations := 0
		for track in anim.get_track_count():
			if anim.track_get_type(track) == Animation.TYPE_POSITION_3D and str(anim.track_get_path(track)).ends_with(":RightHand"):
				wrist_translations += 1
		var low_clear_pose := 0.0
		var closest := ""
		var sample_events: Array = []
		for at in times:
			sample_pose(rig, StringName(name), at)
			var mp: Array[Transform3D] = []
			for bone in sk.get_bone_count():
				mp.append(sk.get_bone_global_pose(bone))
			var foot := _lowest_point_y(probes, sk, mp)
			min_foot = minf(min_foot, foot)
			max_foot = maxf(max_foot, foot)
			var support := foot
			if name in ["dodge", "poise_break"]:
				support = _lowest_point_y(whole_skin, sk, mp)
				knee_min = minf(knee_min, sk.to_global(mp[sk.find_bone("RightLowerLeg")].origin).y)
				if is_zero_approx(at) or is_equal_approx(at, anim.length):
					landing_ok = landing_ok and foot >= FOOT_MIN and foot <= FOOT_MAX
			min_support = minf(min_support, support)
			max_support = maxf(max_support, support)
			error = maxf(error, grip.global_position.distance_to(socket.global_position))
			var axis := grip.global_basis.y.normalized()
			var wrist := sk.get_bone_pose_rotation(sk.find_bone(&"RightHand")).normalized()
			if has_previous:
				max_wrist_step = maxf(max_wrist_step, rad_to_deg(wrist.angle_to(last_wrist)))
			last_wrist = wrist
			has_previous = true
			for marker in anim.get_marker_names():
				if is_equal_approx(at, anim.get_marker_time(marker)):
					var local_axis := (rig.global_basis.inverse() as Basis) * axis
					axis_at_beat[String(marker)] = [local_axis.x, local_axis.y, local_axis.z]
			var bearing := prop.global_basis
			var vertical := Vector3(bearing.x.y,bearing.y.y,bearing.z.y)
			var origin_y: float = prop.global_position.y-rig.global_position.y
			for point in hull_points:
				lowest_complete_prop=minf(lowest_complete_prop,origin_y+vertical.dot(point))
			var minimum := INF
			for section in [[ends[0], -0.09], [0.09, ends[1]]]:
				var a := grip.global_position + axis * float(section[0])
				var b := grip.global_position + axis * float(section[1])
				lowest_weapon = minf(lowest_weapon, minf(a.y, b.y) - rig.global_position.y)
				for v in volumes:
					var tail: Transform3D = mp[v[1]]
					var start := sk.to_global(tail.origin)
					var to: Vector3 = tail.origin.lerp(mp[v[2]].origin, v[4]) + tail.basis.y * float(v[5])
					var pair := Geometry3D.get_closest_points_between_segments(a, b, start, sk.to_global(to))
					var gap := pair[0].distance_to(pair[1]) - float(v[3])
					if gap < clearance:
						clearance = gap
						low_clear_pose = at
						closest = v[0]
					minimum = minf(minimum, gap)
			if minimum < 0.0:
				penetrations += 1
				if sample_events.size() < 12:
					sample_events.append([at, minimum])
		var ground_ok: bool = min_support >= FOOT_MIN and max_support <= FOOT_MAX and landing_ok
		if name == "poise_break":
			ground_ok = ground_ok and min_support >= -0.002 and knee_min < 0.15
		var markers := {}
		for beat in anim.get_marker_names():
			markers[String(beat)] = anim.get_marker_time(beat)
		var beats_ok: bool = true
		var expected: Array = rig.TIMINGS.get(StringName(name), [])
		if not expected.is_empty():
			var labels := ["windup_start","omen_peak","commit_release","recovery_start","recovery_end"]
			beats_ok = markers.size() == labels.size()
			for i in labels.size():
				beats_ok = beats_ok and is_equal_approx(markers.get(labels[i], -1.), expected[i] / 60.)
		var trajectory_ok := lowest_weapon >= -0.006 and lowest_complete_prop >= -.002 and wrist_translations == 0 and max_wrist_step < 8.
		if name == "cast" and axis_at_beat.has("recovery_start"):
			var direction: Array = axis_at_beat.recovery_start
			trajectory_ok = trajectory_ok and direction[1] > .15 and direction[2] < -.72
		if name == "heavy_cleave" and axis_at_beat.has("omen_peak"):
			var drawn: Array = axis_at_beat.omen_peak
			trajectory_ok = trajectory_ok and drawn[1] > .65 and drawn[2] > .2
		var all_ok: bool = ground_ok and beats_ok and trajectory_ok and error <= GRIP_LIMIT and penetrations == 0 and times.size() >= 8
		result.ok = result.ok and all_ok
		result.clips[name] = {
			"ok": all_ok, "samples": times.size(), "length_s": anim.length,
			"beat_samples_s": markers, "weapon_axis_at_beats_actor_local": axis_at_beat,
			"minimum_shaft_endpoint_y_relative_to_floor_m": lowest_weapon,
			"minimum_complete_prop_y_relative_to_floor_m": lowest_complete_prop,
			"largest_local_wrist_step_240hz_deg": max_wrist_step,
			"wrist_translation_tracks": wrist_translations, "trajectory_ok": trajectory_ok,
			"min_sole_y_m": min_foot, "max_sole_y_m": max_foot, "grounded_gate": ground_ok,
			"right_knee_min_m": knee_min if name == "poise_break" else null,
			"support_geometry": "whole skin" if name in ["dodge","poise_break"] else "sole vertices",
			"min_support_y_m": min_support, "max_support_y_m": max_support, "landing_ok": landing_ok,
			"max_grip_error_m": error, "penetration_frames": penetrations,
			"minimum_capsule_clearance_m": clearance, "worst_time_s": low_clear_pose,
			"closest_capsule": closest, "failed_examples": sample_events,
		}
	sample_pose(rig, &"idle", 0.0)
	return result
