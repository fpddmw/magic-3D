extends Node
## Runs after player.gd slides and reports contacts. Pose only the imported skeleton.
var walker: CharacterBody3D
var gain := 0.
var catch_pose := 0.

func _ready() -> void:
	walker = get_parent()
	process_physics_priority = 3

func _physics_process(dt: float) -> void:
	var actor = walker.artist
	var stride: Vector3 = walker.get_position_delta()
	var speed := Vector2(stride.x,stride.z).length()/dt if walker.is_on_floor() else 0.
	gain = move_toward(gain, clampf(speed/3.8, 0., 1.), dt*8.)
	var airborne := clampf(-walker.velocity.y/4., 0., 1.)
	catch_pose = move_toward(catch_pose, 1. if walker.gesture_until >= Engine.get_physics_frames() else 0., dt*6.)
	var gesture := maxf(.4*airborne, catch_pose)
	if gesture > 0.:
		actor.pose("B08", .65, gesture)
		if catch_pose > 0.:
			var axis: Vector3 = walker.arena.aim()
			actor.rotation.y = atan2(-axis.x,-axis.z)
	var rig: Skeleton3D = actor.skeleton
	for side in ["L","R"]:
		var swing := sin(walker.stride_phase + (PI if side == "R" else 0.))*gain
		for motion in [["Thigh",.45*swing],["Knee",.50*maxf(-swing,0.)],["Shoulder",-.19*swing]]:
			var bone := rig.find_bone(motion[0]+side)
			rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone)*Quaternion(Vector3.RIGHT,motion[1]))
	rig.force_update_all_bone_transforms()
	var ankle := minf(actor.joint("FootL").y,actor.joint("FootR").y) - walker.global_position.y
	actor.artist.position.y += actor.rest_ankle - ankle - .04
	walker.align_grip(walker.arena.aim())
