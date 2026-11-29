extends "res://world_law/proxies/front_form.gd"
## v0.3 replay provider. Each exported chord participates in the first-contact sweep.
const Sweep = preload("res://world_law/proxies/front_sweep.gd")
const SEGMENTS := 96
const SKIN := Sweep.SKIN
var strips: Array[PhysicsShapeQueryParameters3D] = []
var local_frames: Array[Transform3D] = []
var space: PhysicsDirectSpaceState3D


func configure(arena, law: Dictionary, max_distance: float) -> void:
	super.configure(arena, law, max_distance)
	strips.clear()
	local_frames.clear()
	space = arena.get_world_3d().direct_space_state
	for i in SEGMENTS:
		var query := Sweep.strip([arena.player.get_rid()])
		strips.append(query)
		local_frames.append(Sweep.chord(query, arc_point(float(i) / SEGMENTS), arc_point(float(i + 1) / SEGMENTS)))


func advance(dt: float) -> Dictionary:
	var length := minf(speed * dt, limit - distance)
	var motion := heading * length
	var first := 1.
	var result := {}
	for i in strips.size():
		var hit := Sweep.hit(space, strips[i], pose * local_frames[i], motion)
		if not hit.is_empty() and hit.fraction < first:
			first = hit.fraction
			result = {"point": hit.point, "normal": hit.normal,
				"body": instance_from_id(hit.collider_id), "u": (i + .5) / SEGMENTS}
	distance += length * first
	pose.origin += motion * first
	return result
