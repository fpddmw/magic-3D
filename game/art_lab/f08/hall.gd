extends Node3D

const Stage = preload("res://art_lab/scenes/stage.gd")
const Actor = preload("res://assets/models/astronomer.glb")
const Setup = preload("res://art_lab/f08/lab_setup.gd")

@onready var camera := Camera3D.new()
var body: StaticBody3D
var stone
var veil
@onready var rig := AnimationPlayer.new()
var skeleton: Skeleton3D
var recipe: Dictionary
var recipe_path := "res://art_lab/f08/recipes/v1_load.json"
var output := ""
var tick := 0
var clip_index := -1
var b03_index := 0
var trace: Array = []
var handoffs: Array = []
var mounts: Array = []
var ground_hit := {}
var effects := {}
var load_cracks := 0.0
var flex := 0.0
var dust := false
var peak_load := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--recipe="):
			recipe_path = arg.trim_prefix("--recipe=")
		if arg.begins_with("--observations="):
			output = arg.trim_prefix("--observations=")
	recipe = JSON.parse_string(FileAccess.get_file_as_string(recipe_path))
	var composition: Dictionary = recipe.composition
	add_child(Stage.new())
	var actor: Node3D = Actor.instantiate()
	actor.position = Vector3(-3.37,0,1.42)
	actor.rotation.y = .52
	add_child(actor)
	preload("res://art_kit/choreography/astronomer.gd").dress(actor)
	skeleton = actor.find_children("*", "Skeleton3D", true, false)[0]
	actor.add_child(rig)
	rig.root_node = rig.get_path_to(skeleton)
	rig.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var library := AnimationLibrary.new()
	library.add_animation("B03",load(composition.choreography))
	rig.add_animation_library("",library)
	rig.play("B03")
	veil = load(composition.carrier).instantiate()
	add_child(veil)
	veil.position.y = recipe.anchor_y_m
	veil.set_process(false)
	veil.configure(recipe.pack, recipe.form)
	var birth: Dictionary = recipe.clips[0]
	veil.enter(birth.clip, birth.duration, load(birth.curve), true)
	body = Setup.barrier(self, veil.cloth)
	body.get_child(0).disabled = int(recipe.collision.layer) == 0
	add_child(camera)
	camera.fov = 35
	camera.current = true


func mount_atom(spec: Dictionary, parent: Node3D):
	var atom = load(spec.scene).instantiate()
	for key in spec.parameters:
		atom.set(key, spec.parameters[key])
	parent.add_child(atom)
	effects[spec.scene] = atom
	mounts.append({"tick":tick,"scene":atom.scene_file_path,"host":str(parent.get_path()),
		"mount":spec.mount,"trigger":spec.trigger,"world_xyz":vec3(atom.global_position)})
	return atom


func _physics_process(delta: float) -> void:
	var t := float(tick) / Engine.physics_ticks_per_second
	if tick == 0 and recipe.composition.anchor == "ground":
		var ray := PhysicsRayQueryParameters3D.create(Vector3.UP, Vector3.DOWN, 1)
		ground_hit = get_world_3d().direct_space_state.intersect_ray(ray)
		if ground_hit.is_empty():
			push_error("Missing ground anchor")
			get_tree().quit(1)
			return
		veil.global_position = ground_hit.position + Vector3.UP * float(recipe.anchor_y_m)
		body.global_transform = veil.cloth.global_transform
	if clip_index+1 < recipe.clips.size() and t >= float(recipe.clips[clip_index+1].at):
		clip_index += 1
		var event: Dictionary = recipe.clips[clip_index]
		var curve: Curve = null if event.curve == "" else load(event.curve)
		var previous: Vector4 = veil.pose
		veil.enter(event.clip, event.duration, curve)
		handoffs.append({"t":t,"clip":event.clip,"curve":curve.resource_path if curve else "",
			"entry":pose_array(veil.pose),"jump":previous.distance_to(veil.pose)})
	body.collision_layer = int(recipe.collision.layer) if t >= recipe.collision.active_from and t <= recipe.collision.active_to else 0
	if stone == null and not recipe.stone.is_empty() and t >= recipe.stone.at:
		stone = Setup.launch(self, recipe.stone, body)
	var receipt: Dictionary = stone.receipt_event() if stone else {"load_ratio":0.0}
	apply_effects(receipt, t, delta)
	if b03_index+1 < recipe.b03.size() and t >= recipe.b03[b03_index+1].at:
		b03_index += 1
	var gesture: Dictionary = recipe.b03[b03_index]
	var gesture_phase := smoothstep(0,gesture.duration,t-float(gesture.at))
	rig.seek(lerpf(gesture.from_s, gesture.to_s, gesture_phase), true)
	var angle := lerpf(.19,.71,smoothstep(1.0,3.65,t))
	var frame_center := Vector3(-.52,1.47,0)
	camera.position = frame_center + Vector3(0,.94,8.53).rotated(Vector3.UP,angle)
	camera.look_at(frame_center)
	if clip_index >= 0:
		veil.advance(delta)
	peak_load = maxf(peak_load,receipt.load_ratio)
	if not output.is_empty():
		var row := {"tick":tick,"clip":veil.active_clip,"load_ratio":receipt.load_ratio,
			"load_cracks":load_cracks,"flex":flex,"dust":dust,"mounted_scenes":effects.keys(),
			"gesture":gesture.pose,"collision_layer":body.collision_layer,"pose":pose_array(veil.pose),
			"hand_span_m":skeleton.get_bone_global_pose(skeleton.find_bone("HandL")).origin.distance_to(
				skeleton.get_bone_global_pose(skeleton.find_bone("HandR")).origin)}
		if stone:
			row.merge({"stone_xyz":vec3(stone.position),"velocity":vec3(stone.linear_velocity),"contact_ticks":stone.contact_ticks})
			if receipt.load_ratio > 0:
				row.merge({"contact_xyz":vec3(receipt.contact_point),"normal":vec3(receipt.normal),"impulse":vec3(receipt.impulse)})
		trace.append(row)
	tick += 1
	if t >= recipe.seconds:
		if not output.is_empty():
			var log_file := FileAccess.open(output, FileAccess.WRITE)
			log_file.store_string(JSON.stringify({"recipe":recipe_path,"engine":Engine.get_version_info().string,
				"carrier":veil.scene_file_path,"choreography":rig.get_animation("B03").resource_path,
				"mounts":mounts,"anchor_xyz":vec3(veil.global_position),
				"ground_xyz":vec3(ground_hit.position) if not ground_hit.is_empty() else [],
				"device":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
				"physics":ProjectSettings.get_setting("physics/3d/physics_engine"),"peak_load":peak_load,
				"contact_ticks":stone.contact_ticks if stone else 0,"handoffs":handoffs,"samples":trace},"\t"))
		get_tree().quit()


func apply_effects(receipt: Dictionary, t: float, delta: float) -> void:
	load_cracks = 0.0
	flex = 0.0
	dust = false
	for spec in recipe.composition.effects:
		var atom = effects.get(spec.scene)
		match [spec.trigger, spec.mount]:
			["ReceiptEvent.load_ratio > 0", "carrier_surface"]:
				if receipt.load_ratio > 0.0:
					if atom == null:
						atom = mount_atom(spec, veil.cloth)
						mounts[-1]["contact_xyz"] = vec3(receipt.contact_point)
						mounts[-1]["receipt_load_ratio"] = receipt.load_ratio
					atom.apply_receipt(receipt, delta)
					load_cracks = atom.overlay.get_shader_parameter("load_ratio") if atom.surface.material_overlay == atom.overlay else 0.0
					flex = atom.flex
				elif atom != null:
					atom.release()
					atom.get_parent().remove_child(atom)
					atom.queue_free()
					effects.erase(spec.scene)
			["ground_cue", "ground"]:
				if atom == null and t >= spec.at and not ground_hit.is_empty():
					var anchor := Node3D.new()
					anchor.name = "GroundContact"
					add_child(anchor)
					anchor.global_position = ground_hit.position
					atom = mount_atom(spec, anchor)
				if atom != null:
					dust = atom.get_node("Dust").emitting
			_:
				push_error("Unsupported effect mount: %s" % spec)
				get_tree().quit(1)
				return


func pose_array(v: Vector4) -> Array:
	return [v.x,v.y,v.z,v.w]


func vec3(v: Vector3) -> Array:
	return [v.x,v.y,v.z]
