extends Node3D

var composition
var actor := preload("res://assets/models/astronomer.glb").instantiate()
var rig: Skeleton3D
var token
var phase := "rest"
var from_grip := 0.0
var grip := 0.0
var offer := 0.0
var from_offer := 0.0
var elapsed := 0.0
var duration := 1.0
var palm_gap := 0.0

func _ready() -> void:
	add_child(actor)
	preload("res://art_kit/choreography/astronomer.gd").dress(actor)
	# The original GLB stores the staff and its fittings in trailing primitives.
	# Identify the shaft by its 2 m bind-pose extent, keeping gloves and jewellery intact.
	var hide_staff := ShaderMaterial.new()
	hide_staff.shader = preload("res://art_lab/f13_f16/empty_palm.gdshader")
	for body in actor.find_children("*","MeshInstance3D",true,false):
		var staff := false
		for s in body.mesh.get_surface_count():
			var bounds := AABB()
			var vertices: PackedVector3Array = body.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			if vertices.is_empty(): continue
			bounds.position=vertices[0]
			for v in vertices: bounds=bounds.expand(v)
			if bounds.size.y>1.95 && bounds.size.x<.09: staff=true
			if staff: body.set_surface_override_material(s,hide_staff)
	rig=actor.find_children("*","Skeleton3D",true,false)[0]
	token = composition.mount("mark", self)
	token.scale=Vector3.ONE*.135
	token.observe("H08-01", token.global_transform)

func gesture(key: String, seconds: float) -> void:
	from_grip=grip
	from_offer=offer
	phase=key
	elapsed=0.0
	duration=maxf(seconds,.001)
	if key=="enter":
		token.enter("F16-01",seconds)
	if key=="release":
		token.enter("F16-04",seconds)

func advance(delta: float) -> void:
	elapsed+=delta
	var u := smoothstep(0,1,elapsed/duration)
	var goal := 1.0 if phase in ["enter","loop","release"] else 0.0
	grip=lerpf(from_grip,goal,u)
	offer=lerpf(from_offer,float(phase=="release"),u)
	var wrists := []
	for side in [-1,1]:
		var suffix := "L" if side<0 else "R"
		var shoulder := rig.find_bone("Shoulder"+suffix)
		var elbow := rig.find_bone("Elbow"+suffix)
		var hand := rig.find_bone("Hand"+suffix)
		var base := rig.get_bone_global_pose(shoulder).origin
		var fore := rig.get_bone_rest(hand).origin
		var arm := rig.get_bone_rest(elbow).origin
		var rest := base+arm+fore
		var dest := rest.lerp(Vector3(side*(.094+offer*.10),1.29+.022*sin(elapsed*2)*float(phase=="loop"),.34+.10*offer),grip)
		var dir := (dest-base).normalized()
		var dist := minf(dest.distance_to(base),arm.length()+fore.length()-.001)
		var length_a := (arm.length_squared()-fore.length_squared()+dist*dist)/(2*dist)
		var pole := Vector3(side,-.72,-.23)
		var bend := (pole-dir*pole.dot(dir)).normalized()
		var joint := dir*length_a+bend*sqrt(maxf(0,arm.length_squared()-length_a*length_a))
		var shoulder_q := Quaternion(arm.normalized(),joint.normalized())
		var elbow_q := Quaternion(fore.normalized(),(shoulder_q.inverse()*(dir*dist-joint)).normalized())
		rig.set_bone_pose_rotation(shoulder,shoulder_q)
		rig.set_bone_pose_rotation(elbow,elbow_q)
		rig.set_bone_pose_rotation(hand,Quaternion(Vector3.FORWARD,side*grip*.40))
		wrists.append(rig.to_global(rig.get_bone_global_pose(hand).origin))
	palm_gap=wrists[0].distance_to(wrists[1])
	var palm_basis := global_basis * Basis.from_euler(Vector3(-.30,-.42,0)).scaled(Vector3.ONE*.135)
	var pose := Transform3D(palm_basis, (wrists[0]+wrists[1])*.5)
	token.visible=phase!="rest" && grip>.06
	token.observe("H08-01", pose)
	token.advance(delta)
