extends SceneTree
## Run with --path game --script res://art_lab/f03/check_flight_plane.gd (Forward+).
## Compare the imported, morphed leading edge to the actual Jolt capsule centrelines.
const FRONT = preload("res://world_law/arc_front.gd")
const CARRIER = preload("res://art_kit/families/F03_arc_blade/F03_arc_blade.glb")
const RECIPES = "res://art_kit/families/F03_arc_blade/recipes/"


func _initialize() -> void:
	call_deferred("review")


func review() -> void:
	var hall = preload("res://scenes/main.tscn").instantiate()
	root.add_child(hall)
	var carrier := CARRIER.instantiate()
	hall.add_child(carrier)
	await physics_frame
	print(
		"F03 CARRIER sha256=",
		FileAccess.get_sha256(CARRIER.resource_path),
		" capsules=",
		FRONT.SEGMENTS,
		" physics=",
		ProjectSettings.get_setting("physics/3d/physics_engine")
	)
	var ok := true
	for id in ["v1", "v2", "v3"]:
		var recipe: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string(RECIPES + id + ".json")
		)
		var blade: MeshInstance3D = carrier.get_node(recipe.art.form)
		for span in [45., recipe.front.span_deg, 160.]:
			var law: Dictionary = recipe.front.duplicate()
			law.span_deg = span
			ok = check_front(hall, blade, law, id) and ok
	# At the maximum supported width and a vertical roll, also exercise a legacy pitch input.
	var vertical := {
		"width_m": 7.,
		"span_deg": 160.,
		"speed_m_s": 1.,
		"range_m": 1.,
		"roll_deg": 90.,
		"face_pitch_deg": 23.
	}
	ok = check_front(hall, carrier.get_node("wide_crescent"), vertical, "vertical_roll") and ok
	hall.shutdown_audio()
	print("F03 FLIGHT_PLANE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func check_front(hall, blade: MeshInstance3D, law: Dictionary, label: String) -> bool:
	var front := FRONT.new()
	front.configure(hall, law, law.range_m)
	blade.set_blend_shape_value(blade.find_blend_shape_by_name("arc_open"), front.arc_mix)
	var mesh := blade.bake_mesh_from_current_blend_shape_mix()
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var edge_vertices := 0
	var rim_stations := {}
	var max_plane := 0.
	var max_gap := 0.
	var max_dot := 0.
	var max_axis_error := 0.
	var max_travel_dot := 0.
	var max_travel_error := 0.
	var max_roll_error := 0.
	var max_joint_error := 0.
	hall.yaw = .41
	for pitch in [-35., 0., 35.]:
		hall.pitch = deg_to_rad(pitch)
		hall.player.pose_weapon(1., 0.)
		var socket: Transform3D = hall.player.blade_socket()
		front.attach(socket)
		var normal := front.pose.basis.y
		max_dot = maxf(max_dot, absf(front.heading.dot(normal)))
		max_axis_error = maxf(max_axis_error, front.heading.distance_to(hall.aim()))
		var roll := socket.basis.x.signed_angle_to(front.pose.basis.x, front.heading)
		max_roll_error = maxf(max_roll_error, absf(rad_to_deg(roll) - law.roll_deg))
		for i in points.size():
			if not is_zero_approx(uv[i].y):
				continue
			edge_vertices += 1
			var u := clampf(uv[i].x, 0., 1.)
			rim_stations[roundi(u * front.SEGMENTS)] = true
			var index := mini(floori(u * front.SEGMENTS), front.SEGMENTS - 1)
			var capsule: CapsuleShape3D = front.strips[index].shape
			var segment := front.pose * front.local_frames[index]
			var half_chord := segment.basis.y * (capsule.height * .5 - capsule.radius)
			var a := segment.origin - half_chord
			var b := segment.origin + half_chord
			var p := front.pose * (points[i] * front.half_width)
			var nearest := Geometry3D.get_closest_point_to_segment(p, a, b)
			max_gap = maxf(max_gap, p.distance_to(nearest))
			max_plane = maxf(max_plane, absf((p - front.pose.origin).dot(normal)))
			if is_equal_approx(u * front.SEGMENTS, roundf(u * front.SEGMENTS)):
				max_joint_error = maxf(max_joint_error, minf(p.distance_to(a), p.distance_to(b)))
		# Sweep half a metre in clear space at the same socket orientation.
		front.pose.origin += Vector3.UP * 40.
		var start := front.pose.origin
		front.distance = 0.
		front.advance(.5 / front.speed)
		var travel := front.pose.origin - start
		max_travel_error = maxf(max_travel_error, (travel - .5 * front.heading).length())
		max_travel_dot = maxf(max_travel_dot, absf(travel.normalized().dot(normal)))
	var ok := (
		rim_stations.size() == front.SEGMENTS + 1
		and max_travel_error < .00001
		and max_travel_dot < .00001
		and max_dot < .000001
		and max_axis_error < .00001
		and max_roll_error < .001
		and max_plane < .00001
		and max_joint_error < .0001
		and max_gap < .0001
	)
	print(
		"F03 PLANE ",
		JSON.stringify(
			{
				"case": label,
				"form": blade.name,
				"span_deg": law.span_deg,
				"roll_deg": law.roll_deg,
				"socket_pitch_deg": [-35, 0, 35],
				"rim_samples": edge_vertices,
				"rim_stations": rim_stations.size(),
				"max_abs_heading_dot_normal": max_dot,
				"max_heading_vector_error": max_axis_error,
				"max_travel_error_m": max_travel_error,
				"max_abs_travel_dot_normal": max_travel_dot,
				"max_roll_error_deg": max_roll_error,
				"max_rim_plane_m": max_plane,
				"max_capsule_joint_m": max_joint_error,
				"max_capsule_axis_m": max_gap,
				"capsule_radius_m": FRONT.SKIN,
				"ok": ok
			}
		)
	)
	return ok
