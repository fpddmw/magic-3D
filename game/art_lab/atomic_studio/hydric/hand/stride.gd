extends RefCounted
## Sample the existing locomotion library by ground travel while the upper
## body is busy. No gesture, foot contact or clip time can move the actor.
var _walk: Animation
var _bones: Array[Vector2i] = []
var _hips: int
var _lift: int
var _phase := 0.
var _blend := 0.
var _turn := 0.
var _back := 1.


func bind(rig) -> void:
	_walk = rig.animation_player.get_animation(&"move")
	if not _walk: return
	_hips = rig.skeleton.find_bone(rig.bone_map.get_skeleton_bone_name(&"Hips"))
	_lift = _walk.find_track(rig.bone_track(&"Hips"),Animation.TYPE_POSITION_3D)
	for side in ["Left","Right"]:
		for part in ["UpperLeg","LowerLeg","Foot","Toes"]:
			var path: NodePath = rig.bone_track(side+part)
			var track := _walk.find_track(path,Animation.TYPE_ROTATION_3D)
			if track>=0: _bones.append(Vector2i(rig.skeleton.find_bone(path.get_subname(0)),track))


func step(actor: CharacterBody3D, dt: float) -> void:
	if not _walk or _bones.is_empty(): return
	var rig = actor.rig
	var skel: Skeleton3D = rig.skeleton
	var local := actor.global_basis.inverse()*actor.get_real_velocity().slide(actor.up_direction)
	var speed := local.length()
	var carrying: bool = actor._action!=&""
	_blend = move_toward(_blend,1. if speed>.09 and actor.is_on_floor() else 0.,dt*7.5)
	if not carrying:
		if rig.animation_player.current_animation==&"move":
			_phase = rig.animation_player.current_animation_position/_walk.length
		return
	if _blend>0.:
		if speed>.05:
			if absf(local.z)>.16*speed: _back = -signf(local.z)
			var desired := atan2(-local.x*_back,-local.z*_back)
			_turn = rotate_toward(_turn,desired,dt*8.)
		var advance := speed/maxf(1.,.995+.23*speed)
		_phase = fposmod(_phase+_back*advance*dt,1.)
		var t := _phase*_walk.length
		if _lift>=0:
			var pos := skel.get_bone_pose_position(_hips)
			var move := _walk.position_track_interpolate(_lift,t)
			skel.set_bone_pose_position(_hips,pos.lerp(move,_blend))
		var hips_basis := (skel.global_basis*skel.get_bone_global_pose(_hips).basis).orthonormalized()
		var swivel := Quaternion(hips_basis.inverse()*actor.up_direction,_turn)
		for pair in _bones:
			var original := skel.get_bone_pose_rotation(pair.x)
			var pose := _walk.rotation_track_interpolate(pair.y,t)
			if skel.get_bone_parent(pair.x)==_hips:
				# Swing about each hip in the direction of travel. Do not
				# rotate the planted sole or twist the torso with the stride.
				var rest := skel.get_bone_rest(pair.x).basis.get_rotation_quaternion()
				pose = swivel*(pose*rest.inverse())*swivel.inverse()*rest
			skel.set_bone_pose_rotation(pair.x,original.slerp(pose.normalized(),_blend))
	if rig._footing: rig._footing.place(actor,dt)
