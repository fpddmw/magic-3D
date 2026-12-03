extends SceneTree
## Run with --path game --script <absolute path to this file> -- <scratch> [capture].
const Adapter = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const LightRig = preload("res://art_kit/lighting/StyleLightRig.tscn")
const CameraRig = preload("res://art_kit/lighting/StyleCameraRig.tscn")
const MotionQA = preload("res://art_lab/actor_bench/motion_qa.gd")
const PREFIX := "res://assets/models/characters/"

var stage := Node3D.new()
var scratch: String
var errors: Array[String] = []
var record := {}
var lighting
var camera_rig
var camera: Camera3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		errors.append(label)
		printerr("C3 FAIL ", label)

func xyz(point: Vector3) -> Array:
	return [point.x, point.y, point.z]

func mesh_data(model: Node3D, key: String, expected_influences: int = 4) -> Dictionary:
	var mesh_nodes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		mesh_nodes.append(model)
	var vertices := 0
	var triangles := 0
	var max_weight_error := 0.0
	var max_influences := 0
	var mesh_layers := []
	var bounds := AABB()
	for child: MeshInstance3D in mesh_nodes:
		mesh_layers.append(child.layers)
		check(child.layers == (3 if key.begins_with("mage") else 1), key + " lighting layers")
		for s in child.mesh.get_surface_count():
			var arrays := child.mesh.surface_get_arrays(s)
			var material := child.get_active_material(s) as BaseMaterial3D
			check(material != null, key + " PBR material")
			if material:
				check(material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and not material.emission_enabled,
					key + " per-pixel matte")
				check(material.albedo_texture != null and material.normal_enabled and material.normal_texture != null,
					key + " imported albedo and tangent normal")
				check(material.roughness_texture != null or material is ORMMaterial3D, key + " packed roughness")
			if child.skin:
				var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
				var surface_vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var influences:=int(weights.size()/surface_vertices.size())
				check(influences == expected_influences,key+" imported weight channels")
				for j in surface_vertices.size():
					var total:=0.
					var nonzero:=0
					for k in influences:
						var w:=weights[j*influences+k]
						total+=w
						nonzero+=int(w>0)
					max_influences=maxi(max_influences,nonzero)
					max_weight_error=maxf(max_weight_error,absf(total-1.))
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var at := model.to_local(child.to_global(p))
				if vertices == 0:
					bounds = AABB(at, Vector3.ZERO)
				bounds = bounds.expand(at)
				vertices += 1
			triangles += int(arrays[Mesh.ARRAY_INDEX].size()/3)
	check(max_weight_error<.00012,key+" imported weight normalization")
	return {"max_imported_weight_sum_error":max_weight_error,"max_imported_influences":max_influences,"bounds_min":xyz(bounds.position),"bounds_max":xyz(bounds.end),"height":bounds.size.y,
		"center_x":bounds.get_center().x,"render_vertices":vertices,"triangles":triangles,"layers":mesh_layers}

func rest_point(rig: Adapter, bone: String) -> Vector3:
	return rig.to_local(rig.skeleton.to_global(rig.skeleton.get_bone_global_rest(rig.skeleton.find_bone(bone)).origin))

func mount_bone(node: Node, skeleton: Skeleton3D) -> String:
	while node and node != skeleton:
		if node is BoneAttachment3D:
			return node.bone_name
		node = node.get_parent()
	return ""

func reset_pose(rig: Adapter, clip: String, phase: float) -> void:
	MotionQA.sample_pose(rig, StringName(clip), phase)

func inspect_actor(key: String, height: float, fitting: bool = false) -> Adapter:
	var scene := load(PREFIX+key+".glb") as PackedScene
	var rig := Adapter.new()
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	rig.add_child(player)
	rig.actor_height = height
	rig.stone_armour = key == "stone_knight"
	stage.add_child(rig)
	rig.configure_render_layers(rig,3 if key=="mage" else 1)
	var ok := rig.set_assets(scene,null)
	check(ok == OK and rig.model_scene == scene, key+" set_assets")
	await process_frame
	var info := mesh_data(rig._model,key,8 if key == "mage" and not fitting else 4)
	check(absf(info.height-height)<.0002 and absf(info.bounds_min[1])<.0002,key+" metre bounds")
	var sk := rig.skeleton
	var mapping := {}
	var parentage := {}
	for i in sk.get_bone_count():
		var bone := sk.get_bone_name(i)
		var parent := sk.get_bone_parent(i)
		parentage[bone] = sk.get_bone_name(parent) if parent >= 0 else ""
	for bone in Adapter.BODY_BONES:
		mapping[bone] = rig.bone_map.get_skeleton_bone_name(bone)
		check(mapping[bone]==bone, key+" mapping "+bone)
	var expected_bones := 39 if key == "mage" and not fitting else 23
	check(sk.get_bone_count()==expected_bones and sk.find_bone("Root")>=0,key+" body and secondary bones")
	var toe_vector := Vector3.ZERO
	for side in ["Left","Right"]:
		toe_vector += rest_point(rig,side+"Toes")-rest_point(rig,side+"Foot")
	toe_vector.y = 0
	var up := (rest_point(rig,"Head")-rest_point(rig,"Hips")).normalized()
	check(toe_vector.normalized().dot(Vector3.FORWARD)>.999 and up.dot(Vector3.UP)>.98 and
		rest_point(rig,"RightHand").x>rest_point(rig,"LeftHand").x,key+" -Z/+Y orientation")
	info.merge({"bone_map":mapping,"parents":parentage,"bone_count":sk.get_bone_count(),
		"toes_horizontal_direction":xyz(toe_vector.normalized()),"hips_to_head":xyz(up),"sockets":{},"clips":{}})
	for socket_name: String in Adapter.SOCKET_BONES:
		var socket := rig.socket(socket_name)
		var actual := mount_bone(socket,sk)
		var authored_name := "SwordSocket" if key == "stone_knight" and socket_name == "StaffSocket" else socket_name
		check(socket != null and actual == String(Adapter.SOCKET_BONES[socket_name]),key+" supplied "+socket_name)
		var supplied := scene.instantiate()
		check(supplied.find_child(authored_name,true,false)!=null,key+" authored "+socket_name)
		supplied.free()
		info.sockets[authored_name] = {"bone": actual, "rest_position": xyz(rig.to_local(socket.global_position)),
			"local_grip_axis": xyz(socket.basis.y)}
		if socket_name == "StaffSocket":
			check(not socket.basis.is_equal_approx(Basis.IDENTITY), key + " authored grip rotation")
	check(rig.motion_source == Adapter.UAL_SOURCE, key + " native UAL animation library")
	reset_pose(rig,"idle",0)
	record[key]=info
	return rig

func setup_stage() -> void:
	lighting=LightRig.instantiate()
	stage.add_child(lighting)
	lighting.moonlight.look_at_from_position(Vector3(3.4,4.8,-3.6),Vector3.ZERO)
	camera_rig=CameraRig.instantiate()
	stage.add_child(camera_rig)
	camera=camera_rig.camera
	# Curved neutral studio sweep gives dark cloth a continuous background from every azimuth.
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[Vector2]=[Vector2(.001,-.005),Vector2(5.,-.005)]
	for j in range(1,19):
		var angle:=PI*.5*j/18.
		rings.append(Vector2(5.+3.5*sin(angle),3.5*(1.-cos(angle))-.005))
	rings.append(Vector2(8.5,12.))
	for j in range(rings.size()-1):
		for i in 96:
			for corner: Vector2i in [Vector2i(0,0),Vector2i(1,1),Vector2i(1,0),
					Vector2i(0,0),Vector2i(0,1),Vector2i(1,1)]:
				var theta: float=TAU*(i+corner.x)/96.
				var point:=rings[j+corner.y]
				var radial:=Vector3(cos(theta),0,sin(theta))
				var section:=(rings[mini(j+corner.y+1,rings.size()-1)]-rings[maxi(j+corner.y-1,0)]).normalized()
				surface.set_normal(Vector3.UP*section.x-radial*section.y)
				surface.add_vertex(radial*point.x+Vector3.UP*point.y)
	var matte:=StandardMaterial3D.new()
	matte.albedo_color=Color("#3d494f")
	matte.roughness=.96
	matte.cull_mode=BaseMaterial3D.CULL_DISABLED
	surface.set_material(matte)
	var floor_node:=MeshInstance3D.new()
	floor_node.name="StudioSweep"
	floor_node.mesh=surface.commit()
	floor_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(floor_node)

func store_pose(rig: Adapter, label: String) -> void:
	var matrices := {}
	for i in rig.skeleton.get_bone_count():
		var t := rig.global_transform.affine_inverse() * rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(i)
		matrices[rig.skeleton.get_bone_name(i)] = [xyz(t.basis.x),xyz(t.basis.y),xyz(t.basis.z),xyz(t.origin)]
	var file := FileAccess.open(scratch.path_join(label+"_skeleton.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(matrices))
	file.close()

func framed_bounds() -> Array:
	var bounds := Rect2(Vector2(100000,100000),Vector2.ZERO)
	var points := 0
	for node in stage.get_children():
		var rig := node as Adapter
		if rig == null:
			continue
		for part in rig.find_children("*","MeshInstance3D",true,false):
			var mesh := part as MeshInstance3D
			if not mesh.is_visible_in_tree():
				continue
			var transforms: Array[Transform3D] = []
			if mesh.skin:
				for k in mesh.skin.get_bind_count():
					var i := rig.skeleton.find_bone(mesh.skin.get_bind_name(k))
					transforms.append(rig.skeleton.get_bone_global_pose(i) * mesh.skin.get_bind_pose(k))
			for surface in mesh.mesh.get_surface_count():
				var arrays := mesh.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for k in vertices.size():
					var world := mesh.to_global(vertices[k])
					if mesh.skin:
						var posed := Vector3.ZERO
						for link in 4:
							var w: float = arrays[Mesh.ARRAY_WEIGHTS][k*4+link]
							var bone: int = arrays[Mesh.ARRAY_BONES][k*4+link]
							if w>0:
								posed += transforms[bone]*vertices[k]*w
						world=rig.skeleton.to_global(posed)
					var screen:=camera.unproject_position(world)
					bounds=Rect2(screen,Vector2.ZERO) if points==0 else bounds.expand(screen)
					points+=1
	return [bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y]


func photograph(label: String, center: Vector3, direction: Vector3, distance: float) -> void:
	var flat:=Vector3(direction.x,0,direction.z).normalized()
	var key_position:=flat*3.6+flat.cross(Vector3.UP)*3.4+Vector3.UP*4.8
	lighting.moonlight.look_at_from_position(key_position,Vector3.ZERO)
	camera.look_at_from_position(center+direction.normalized()*distance,center,Vector3.UP)
	for i in 10:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.save_png(scratch.path_join(label+".png"))==OK,label+" screenshot")
	var envelope:=FileAccess.open(scratch.path_join(label+"_framing.json"),FileAccess.WRITE)
	envelope.store_string(JSON.stringify(framed_bounds()))

func run() -> void:
	var args := OS.get_cmdline_user_args()
	scratch=args[0]
	var capture:=args.has("capture")
	var fit_cloth := args.has("fit-cloth")
	root.add_child(stage)
	if capture:
		setup_stage()
	Adapter.register_character_texture_uids()
	for key: String in ["mage","stone_knight"]:
		var height:=1.80 if key=="mage" else 2.20
		var weapon_key: String = "mage_staff" if key=="mage" else "stone_greatsword"
		var rig:=await inspect_actor(key,height,fit_cloth)
		var model: Node3D=rig.attach_prop(load(PREFIX+weapon_key+".glb"))
		var wi:=mesh_data(model,weapon_key)
		check(absf(wi.height-(1.75 if key=="mage" else 1.65))<.0002,weapon_key+" length")
		check(model.transform.is_equal_approx(Transform3D.IDENTITY),weapon_key+" identity mount")
		record[weapon_key]=wi
		if not fit_cloth:
			var qa := MotionQA.audit_actor(rig,key,model)
			check(qa.ok,key+" grip, sole contact and weapon clearance")
			record[key]["motion_qa"] = qa
		if not capture:
			for pose in [["stride","move",0.],["action","cast" if key=="mage" else "heavy_cleave",32./60 if key=="mage" else 54./60]]:
				reset_pose(rig,pose[1],pose[2])
				store_pose(rig,key+"_"+pose[0])
			if key == "mage":
				var cycle := rig.animation_player.get_animation(&"move")
				for frame in ceili(cycle.length * 60.0):
					reset_pose(rig, "move", frame / 60.0)
					store_pose(rig, "mage_walk_%03d" % frame)
		if capture:
			lighting.register_actor(rig if key=="mage" else null)
			reset_pose(rig, "idle", 0.0)
			var center:=Vector3(0,height*.53,0)
			var upper:=Vector3(.25*cos(deg_to_rad(52.5)),sin(deg_to_rad(52.5)),-.9682458*cos(deg_to_rad(52.5)))
			for view in [["front",Vector3(0,.035,-1)],["quarter",Vector3(.57,.13,-.81)],
					["side",Vector3(-1,.035,0)],["back",Vector3(0,.035,1)],["overhead",upper]]:
				await photograph(key+"_"+view[0],center,view[1],height*2.52)
			# Same framing for all three poses. Native motion frames include full wind-up.
			for pose in [["rest","idle",0.],["stride","move",0.],["action",
					"cast" if key=="mage" else "heavy_cleave",32./60 if key=="mage" else 54./60],
					["release","cast" if key=="mage" else "heavy_cleave",55./60 if key=="mage" else 68./60]]:
				reset_pose(rig,pose[1],pose[2])
				store_pose(rig,key+"_"+pose[0])
				var direction:=Vector3(-.81,.17,-.59)
				await photograph(key+"_"+pose[0],Vector3(0,height*.54,0),direction,height*3.30)
			reset_pose(rig,"idle",0.25)
			store_pose(rig,key+"_guard")
			await photograph(key+"_guard",Vector3(0,height*.68,0),Vector3(-.32,.16,-.94),height*3.2)
			reset_pose(rig,"idle",0.)
			stage.get_node("StudioSweep").scale=Vector3(4,1,4)
			var axis:=Basis.from_euler(Vector3(deg_to_rad(-52.5),deg_to_rad(11.),0))
			await photograph(key+"_baseline",Vector3(0,.65,0),axis.z,18.)
			stage.get_node("StudioSweep").scale=Vector3.ONE
			record[key]["baseline_1080px"]=camera_rig.measure_actor_screen_height_px(Vector3.ZERO,height,1080.)
			if key=="mage":
				check(record[key].baseline_1080px>=110 and record[key].baseline_1080px<=140,"1080p hero readability")
			lighting.register_actor(null)
		rig.free()
	if capture:
		record["capture_config"]={"device":RenderingServer.get_video_adapter_name(),
			"driver":RenderingServer.get_current_rendering_driver_name(),
			"renderer":RenderingServer.get_current_rendering_method(),
			"window_size":[root.size.x,root.size.y],"viewport":[root.get_texture().get_width(),root.get_texture().get_height()],"projection":"perspective","fov":camera.fov,
			"gameplay_pitch_degrees":52.5,"gameplay_distance_m":18.0}
		check(record.capture_config.driver=="metal" and record.capture_config.renderer=="forward_plus","Metal Forward+")
	record["errors"]=errors
	var out:=FileAccess.open(scratch.path_join("metal.json" if capture else "headless.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(record,"  "))
	out.close()
	print("C3 verify ",record.keys()," errors=",errors)
	quit(0 if errors.is_empty() else 1)
