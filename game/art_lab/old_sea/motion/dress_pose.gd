extends RefCounted
## Applied after the contact-clock transition, before props and cloth. Never feed solved
## limbs back into the next transition. The flat take remains available for comparison.
const Solve := preload("res://art_lab/old_sea/motion/pose_transition.gd")
var solver := Solve.new()
var saved := {}
var section: Array = []
var old_y := 0.0
var initialized := false
var facing := 0.0
var speed := 0.0
var previous := Vector3.ZERO
var look := 0.0
var active := true
var released := false
var free_hand := 0.0
var changing:=false
var height := 0.0
var loaded_path: Node3D

func attach(room, folder: String, info: Dictionary) -> String:
	if not OS.get_cmdline_user_args().has("--paving"):
		return ""
	section=info.path
	var file:=folder.path_join("Paving.glb")
	if not FileAccess.file_exists(file) or FileAccess.get_sha256(file)!=info.stone:
		return "坡阶样段版本不符"
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(file,state)!=OK:
		return "样段无法载入"
	loaded_path=doc.generate_scene(state) as Node3D
	loaded_path.rotation.y=PI # Blender +Y travels toward glTF -Z
	room.add_child(loaded_path)
	room.get_node("Floor").hide()
	return ""

func ground(z:float) -> float:
	for i in range(1,section.size()):
		var a:Array=section[i-1]
		var b:Array=section[i]
		if b[0]>z and b[0]>a[0]:
			return lerpf(a[1],b[1],clampf((z-a[0])/(b[0]-a[0]),0.,1.))
	return 0.

func reset():
	saved.clear()
	initialized=false
	height=0.
	speed=0.
	look=0.

func before(room):
	if saved.is_empty():return
	room.actor.position.y=old_y
	for j in saved:
		room.bones.set_bone_pose_rotation(j,saved[j])
	saved.clear()
	room.pivot=room.landmark("Root")

func adjust(room, dt:float):
	if dt<=0.0:return
	var p:Vector3=room.landmark("Root")
	var yaw:float=room.pose("Root").basis.get_euler().y
	var angle:=wrapf(yaw-facing,-PI,PI)/dt if initialized else 0.
	var travel:=p.distance_to(previous)/dt if initialized else 0.
	speed=lerpf(speed,minf(6.2,travel),1.-exp(-dt*9.))
	look=lerpf(look,clampf(angle*.089,-.30,.30),1.-exp(-dt*10.))
	facing=yaw
	previous=p
	initialized=true
	old_y=room.actor.position.y
	if not active and section.is_empty() and not released and free_hand==0.:return
	for bone in ["LeftUpLeg","LeftLeg","LeftFoot","RightUpLeg","RightLeg","RightFoot",
			"RightArm","RightForeArm","RightHand","LeftHand","Spine2","Neck","Head"]:
		var j:int=room.lookup[bone]
		saved[j]=room.bones.get_bone_pose_rotation(j)
	var hand:Transform3D=room.pose("RightHand")
	var base:Vector3=room.landmark("rod")
	var aim:Basis=room.pose("Root").basis.orthonormalized()
	if not section.is_empty():
		_support(room,p)
	if active:
		# A small lead into the turn and compensation at the neck keep the gaze horizontal.
		var run:=smoothstep(.45,4.5,speed)
		var lean:=.036*run
		var torso:=Basis(aim.y,look*.18)*Basis(aim.z,-look*.12)*Basis(aim.x,lean)
		solver._orient(room,"Spine2",torso*room.pose("Spine2").basis)
		solver._orient(room,"Neck",Basis(aim.y,look*.48)*Basis(aim.x,-lean*.72)*room.pose("Neck").basis)
		solver._orient(room,"Head",Basis(aim.y,look*.32)*room.pose("Head").basis)
		var swing:float=(room.pose("LeftHand").origin-room.pose("Spine2").origin).dot(aim.z)
		solver._orient(room,"LeftHand",Basis(aim.x,-.12*run*smoothstep(.12,.45,swing))*room.pose("LeftHand").basis)
	var lift:=maxf(height,ground(base.z)-base.y+.001) if not section.is_empty() else 0.
	if absf(lift-height)>.00001 or (active and (absf(look)>.0001 or speed>.45)):
		solver._limb(room,"RightArm","RightForeArm","RightHand",hand.origin+Vector3.UP*lift,hand.basis)

	free_hand=move_toward(free_hand,1. if released else 0.,dt*2.5)
	if free_hand>0.0:
		_relax_arm(room,aim)
	if free_hand>0.05:
		room.part("rod",false)
	elif not released and not room.pieces.rod.visible and changing:
		room.part("rod",true)
		changing=false

func set_free(value:bool):
	released=value
	changing=true

func _relax_arm(room,aim:Basis):
	# Ease off the grip before bringing the elbow down. Preserve the palm arch
	# and finger-by-finger curl of the free hand, reflected in local bone axes.
	var rig:Skeleton3D=room.bones
	var mirror:=Basis.from_scale(Vector3(-1,1,1))
	var arm:=smoothstep(.19,1.,free_hand)
	var hand:=smoothstep(.0,.42,free_hand)
	for name:String in room.lookup:
		if not name.begins_with("RightHand") and name!="RightPalmArc":continue
		var other:String="Left"+name.trim_prefix("Right")
		if not room.lookup.has(other):continue
		var id:int=room.lookup[name]
		var rot:=rig.get_bone_pose_rotation(id)
		saved[id]=rot if not saved.has(id) else saved[id]
		var opposite:=mirror*Basis(rig.get_bone_pose_rotation(room.lookup[other]))*mirror
		var amount:=arm if name=="RightHand" else hand
		rig.set_bone_pose_rotation(id,rot.slerp(opposite.get_rotation_quaternion(),amount))
	var rear:float=(room.pose("LeftHand").origin-room.pose("Spine2").origin).dot(aim.z)
	for pair in [["RightArm","LeftArm"],["RightForeArm","LeftForeArm"]]:
		var current:Basis=room.pose(pair[0]).basis
		var other:Basis=aim*mirror*aim.inverse()*room.pose(pair[1]).basis*mirror
		var balance:=smoothstep(.08,1.5,speed)*clampf((rear-.12)*1.9,-.65,.78)
		var tilt:=Basis(aim.x,balance)*Basis(aim.z,-.041)
		var goal:Basis=tilt*other
		solver._orient(room,pair[0],current.orthonormalized().slerp(goal.orthonormalized(),arm))


func _support(room,p:Vector3):
	var targets:={}
	var level:=0.
	for i in range(-4,5):
		level+=ground(p.z+i*.075)/9.
	var give:=0.
	for side in ["Left","Right"]:
		var foot:Transform3D=room.pose(side+"Foot")
		var heel:Vector3=room.landmark(side+".heel")
		var toe:Vector3=room.landmark(side+".toe")
		var a:=ground(heel.z)
		var b:=ground(toe.z)
		var step:=absf(b-a)>.034
		# Boot extends beyond the barefoot marker. If it brushes the next
		# vertical face, settle the sole inside its tread during the swing.
		var retreat:=0.
		var boot_end:=maxf(toe.z,heel.z)+.054
		for i in range(1,section.size()):
			var lip:float=section[i][0]
			if lip!=section[i-1][0]:continue
			if section[i][1]>section[i-1][1] and boot_end>lip and boot_end<lip+.116:
				retreat=(boot_end-lip)*(1.-smoothstep(.068,.116,boot_end-lip))
				if retreat>=boot_end-lip-.001:
					b=a
					step=false

		var across:Vector3=(toe-heel).slide(Vector3.UP)
		var pitch:=atan2(a-b,maxf(.14,across.length()))
		var rotate:=Basis.IDENTITY
		if not step and across.length()>.02:
			rotate=Basis(Vector3.UP.cross(across).normalized(),pitch)
		var raise:=maxf(a,b) if step else a
		# The heel is the pivot. Preserve authored swing and add clearance before a riser.
		var edge:=maxf(ground(toe.z+.09),ground(heel.z-.09))
		raise+=clampf(edge-raise,0.,.06)*smoothstep(.002,.05,minf(heel.y,toe.y))
		var goal:Vector3=heel+Vector3.UP*(raise+.005)+rotate*(foot.origin-heel)-Vector3.BACK*retreat
		targets[side]=[goal,rotate*foot.basis]
		var hip:Vector3=room.pose(side+"UpLeg").origin
		var knee:Vector3=room.pose(side+"Leg").origin
		var reach:=hip.distance_to(knee)+knee.distance_to(foot.origin)-.0001
		var d:=hip+Vector3.UP*level-goal
		give=maxf(give,d.y-sqrt(maxf(0.,reach*reach-d.x*d.x-d.z*d.z)))
	height=level-give
	room.actor.position.y+=height
	room.pivot.y=level
	for side in targets:
		solver._solve(room,side,targets[side][0],targets[side][1])
