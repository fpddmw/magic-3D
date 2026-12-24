extends RefCounted
## One accessory rig, fitting the two anchors to the *resolved* body pose.
## A moving frame transports each chain. The longitudinal spring may bend
## under acceleration but the rest length of every segment stays constant.

var skeleton: Skeleton3D
var links: Array[Dictionary] = []
var previous := Transform3D.IDENTITY
var started := false
var enabled := true
var air_velocity := Vector3.ZERO
var previous_chest := Vector3.ZERO
var previous_head := Vector3.ZERO
var head: int
var chest: int

const CHAINS := {
	"WakeR": [4, 16.0], "WakeM": [4, 14.5], "WakeL": [4, 15.7],
	"LiftR": [4, 12.7], "LiftL": [4, 13.3], "Fall": [3, 19.2], "Edge": [3, 17.0]
}


func attach(room, file: String) -> String:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(file, state) != OK:
		return "找不到配套长发   " + file
	var locks := doc.generate_scene(state) as Node3D
	if not locks:
		return "发束绑定无法读取"
	room.actor.add_child(locks)
	var sk := locks.find_children("*", "Skeleton3D", true, false)
	if sk.size() != 1:
		return "长发需要单独一副辅助骨"
	skeleton = sk[0]
	head = skeleton.find_bone("OnHead")
	chest = skeleton.find_bone("OnSpine2")
	if head < 0 or chest < 0:
		return "头部或上胸挂点缺失"
	for key: String in CHAINS:
		var front := key == "Fall" or key == "Edge"
		var count := int(CHAINS[key][0])
		var chain: Array[Dictionary] = []
		for j in count:
			var i := skeleton.find_bone(key + str(j))
			if i < 0:
				return "发束断开   " + key
			var bind := skeleton.get_bone_global_rest(i)
			var tip: Vector3
			if j == count - 1:
				var last: Vector3 = bind.origin - chain.back().bind.origin
				tip = bind.origin + bind.basis.y.normalized() * last.length()
			else:
				var next := skeleton.find_bone(key + str(j + 1))
				if next < 0: return "发梢缺失   " + key
				tip = skeleton.get_bone_global_rest(next).origin
			chain.append({"id":i, "bind":bind, "tip":tip, "length":tip.distance_to(bind.origin),
					"point":Vector3.ZERO, "speed":Vector3.ZERO})
		links.append({"segments":chain, "front":front, "frequency":float(CHAINS[key][1])})
	room.outfits.hair = []
	for ob: MeshInstance3D in locks.find_children("*", "MeshInstance3D", true, false):
		room.outfits.hair.append(ob)
		ob.extra_cull_margin = 12.0
		ob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		room.colors[ob] = []
		for i in ob.mesh.get_surface_count():
			var src := ob.mesh.surface_get_material(i) as StandardMaterial3D
			var clay := src.duplicate() as StandardMaterial3D if src else StandardMaterial3D.new()
			clay.roughness = 0.68
			clay.metallic_specular = 0.24
			clay.cull_mode = BaseMaterial3D.CULL_DISABLED
			ob.set_surface_override_material(i, clay)
			room.colors[ob].append(clay)
	return ""


func _anchor(room, key: String, i: int) -> Transform3D:
	var driver: Transform3D = room.pose(key) * room.bones.get_bone_global_rest(room.lookup[key]).affine_inverse()
	var local := skeleton.global_transform.affine_inverse() * driver
	skeleton.set_bone_global_pose(i, local * skeleton.get_bone_global_rest(i))
	return driver.orthonormalized()


func advance(room, seconds: float, seek := false) -> void:
	var skull := _anchor(room, "Head", head)
	var torso := _anchor(room, "Spine2", chest)
	var origin := torso * Vector3(0, 1.36, 0)
	var top := skull * Vector3(0, 1.57, 0)
	var reset := seek or not started or not enabled or seconds > 0.15
	reset = reset or origin.distance_to(previous_chest) > maxf(0.20, seconds * 8.0)
	if not reset and seconds <= 0:
		return
	var dt := clampf(seconds, 0.001, 0.1)
	var count := ceili(dt * 120.0)
	var h := dt / count
	var to_rig := skeleton.global_transform.affine_inverse()
	var lead := Vector3.ZERO if reset else ((top - previous_head) - (origin - previous_chest)) / dt
	for step in count:
		var a := float(step) / count
		var b := float(step + 1) / count
		var start := torso if reset else previous.interpolate_with(torso, a)
		var end := torso if reset else previous.interpolate_with(torso, b)
		for chain in links:
			_step(chain, start, end, lead, h, reset, to_rig, step == count - 1)
	started = true
	previous = torso
	previous_head = top
	previous_chest = origin


func _step(chain: Dictionary, start: Transform3D, end: Transform3D, lead: Vector3,
		h: float, reset: bool, to_rig: Transform3D, last: bool) -> void:
	var front: bool = chain.front
	var segs: Array = chain.segments
	var root: Vector3 = end * segs[0].bind.origin
	var parent := root
	for j in segs.size():
		var s: Dictionary = segs[j]
		var rest: Transform3D = end * s.bind
		var target: Vector3 = end * s.tip
		var along := target - rest.origin
		var part := float(j + 1) / segs.size()
		var next := target
		var velocity: Vector3 = (target - start * s.tip) / h
		if not reset:
			var freq: float = chain.frequency * (1.38 - 0.5 * part)
			var damp := exp(-1.35 * freq * h)
			var wind := air_velocity - velocity - lead * 0.45
			var drag := wind * (0.004 + 0.014 * part) * (0.36 if front else 1.0)
			var goal := target.lerp(parent + along, 0.48) + drag.limit_length(0.090)
			var speed: Vector3 = velocity.lerp(s.speed, damp) + (goal - s.point) * freq * freq * h
			var candidate: Vector3 = s.point + speed * h
			# A fitted resting envelope along the chest and scapulae avoids
			# folding loose locks back through the torso on a sudden stop.
			var offset := end.basis.transposed() * (candidate - target)
			var width := (0.027 if front else 0.099) * part
			offset.x = clampf(offset.x, -width, width)
			offset.z = clampf(offset.z, -0.002 * part, 0.055 * part) if front else clampf(offset.z, -0.135 * part, 0.010 * part)
			offset.y = clampf(offset.y, -0.018 * part, 0.052 * part)
			var goal_dir := target + end.basis * offset - parent
			var bend := along.normalized()
			if goal_dir.length_squared() > 0.000001:
				var turn := bend.angle_to(goal_dir)
				var limit := (0.17 if front else 0.32) * (0.65 + part)
				bend = bend.slerp(goal_dir.normalized(), minf(1.0, limit / maxf(0.00001, turn)))
			next = parent + bend * float(s.length)
			velocity = ((next - Vector3(s.point)) / h).limit_length(8.0)
		s.point = next
		s.speed = velocity
		if last:
			var rot := Quaternion(along.normalized(), (next - parent).normalized())
			var pose := Transform3D(Basis(rot) * rest.basis, parent)
			skeleton.set_bone_global_pose(s.id, to_rig * pose)
		parent = next
