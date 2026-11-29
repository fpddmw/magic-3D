extends Node3D

const F01 = preload("res://art_kit/families/F01_core/F01_core.tscn")
const PACKS := ["P03+P04","P12","P03+P04/Corona","P03","P04"]
var core
var camera := Camera3D.new()
var pack := 0
var capture_dir := ""
var trace := []
var cam_angle := 0.

func stone(position_m: Vector3, size_m: Vector3, color: Color, textured := false) -> void:
	var unit := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = .84
	if textured:
		mat.albedo_texture = preload("res://art_kit/slate.jpg")
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE*.7
	unit.mesh = mesh
	unit.material_override = mat
	unit.position = position_m
	add_child(unit)

func setup_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#44474a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c8cdd1")
	env.ambient_light_energy = .58
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48,-29,-15)
	key.light_energy = 1.3
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20,151,12)
	fill.light_energy = .58
	add_child(fill)
	stone(Vector3(0,-.14,0),Vector3(38,.28,35),Color("#89898a"),true)
	stone(Vector3(0,4,-2.72),Vector3(25,8,.2),Color("#858687"))
	for i in range(-18,19):
		var h := .28 if i%4==0 else .11
		stone(Vector3(i*.25,.55+h*.5,-2.53),Vector3(.019,h,.04),Color("#292e31"))
	stone(Vector3(0,.55,-2.53),Vector3(10,.023,.04),Color("#35383b"))
	for i in [-3,-1,1,3]:
		var x: float = i*.79
		stone(Vector3(x,2.6,-2.1),Vector3(.45,5.2,.56),Color("#bbb8b2"),true)
		for dx in [-.18,.18]:
			stone(Vector3(x+dx,2.6,-1.79),Vector3(.075,5.2,.09),Color("#c9c5bd"))
		stone(Vector3(x,.21,-2.1),Vector3(.79,.42,.84),Color("#99968f"),true)
	add_child(camera)
	camera.fov = 38.
	camera.position = Vector3(.0,2.88,7.05)
	camera.look_at(Vector3(0,2.28,0))

func _ready() -> void:
	setup_room()
	replace_core()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_dir = arg.trim_prefix("--capture=")
	if not capture_dir.is_empty():
		get_window().content_scale_size = Vector2i(1152,648)
		run_review.call_deferred()

func replace_core() -> void:
	if is_instance_valid(core): core.free()
	core = F01.instantiate()
	add_child(core)
	core.position = Vector3(0,2.28,0)
	core.set_pack(PACKS[pack])
	core.opening_curve = [preload("res://art_kit/curves/C_implosion_snap.tres"),preload("res://art_kit/curves/C_condense_lock.tres"),preload("res://art_kit/curves/C_gentle_open.tres")][mini(pack,2)]

func _process(dt: float) -> void:
	if capture_dir.is_empty():
		core.advance(dt)

func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo): return
	if e.keycode>=KEY_1 and e.keycode<=KEY_6:
		if e.keycode==KEY_1: replace_core()
		core.begin(e.keycode-KEY_1+1,1.5)
	elif e.keycode==KEY_P:
		pack = (pack+1)%PACKS.size()
		core.set_pack(PACKS[pack])
	elif e.keycode==KEY_G:
		core.set_clay(not core.gray)
	elif e.keycode in [KEY_LEFT,KEY_RIGHT]:
		cam_angle += PI/4 if e.keycode==KEY_RIGHT else -PI/4
		core.rotation.y = cam_angle

func advance(seconds: float) -> void:
	for i in 60: core.advance(seconds/60.)

func pose(id: int, fraction: float) -> void:
	replace_core()
	if id!=1:
		advance(1.5)
		core.begin(id,1.)
	else:
		core.begin(1,.20)
	advance(fraction*(.20 if id==1 else 1.))

func photo(key: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	var err := get_viewport().get_texture().get_image().save_png(capture_dir.path_join(key+".png"))
	assert(err==OK)

func sample_state() -> PackedFloat64Array:
	var values := PackedFloat64Array([core.get_node("FissureLight").light_energy,core.phase,core.get_node("Absorption").light_energy])
	for mesh: MeshInstance3D in core.pieces:
		for n in 6: values.append(mesh.get_blend_shape_value(n))
		for axis: Vector3 in [mesh.global_basis.x,mesh.global_basis.y,mesh.global_basis.z,mesh.global_position]:
			values.append_array([axis.x,axis.y,axis.z])
		var mat: ShaderMaterial = mesh.material_override
		values.append(mat.get_shader_parameter("retreat"))
		values.append(float(mesh.visible))
	return values

func run_review() -> void:
	DirAccess.make_dir_recursive_absolute(capture_dir)
	camera.fov = 48.
	for i in 6:
		pose([2,2,2,2,1,6][i],[.55,.55,.55,.55,.43,.53][i])
		core.rotation_degrees.y = [0,90,180,38,-12,-12][i]
		if i in [3,5]: core.set_pack("P12")
		core.set_clay(true)
		await photo("gray_%d"%i)
	camera.fov = 38.
	for k in 4:
		pose(2,.55)
		core.set_clay(true)
		for j in 4: core.pieces[j].visible = j==k
		await photo("layer_%d"%k)
	for i in 3:
		pose(2,.55)
		core.set_pack(PACKS[i])
		await photo("pack_%d"%i)
		if i!=1:
			if i==0: core.absorb_gain = 0.
			if i==2: core.optical_gain = 0.
			core.apply_pose()
			await photo("control_%d"%i)
	for variant in 3:
		pack = variant
		for id in range(1,7):
			for cut in [.25,.55,.85]:
				for dest in [5,6]:
					pose(id,cut)
					var prefix := "v%d_cut_%d_%02d_%d"%[variant+1,id,roundi(cut*100),dest]
					var prev := sample_state()
					await photo(prefix+"_before")
					core.begin(dest,1.)
					core.advance(0.)
					var now := sample_state()
					var jump := 0.
					for n in prev.size(): jump=maxf(jump,absf(now[n]-prev[n]))
					await photo(prefix+"_at")
					advance(.48)
					await photo(prefix+"_after")
					trace.append({"variant":variant+1,"from":id,"fraction":cut,"to":dest,"max_entry_delta":jump,"channels":prev.size()})
	var f := FileAccess.open(capture_dir.path_join("interrupt.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(trace,"  "))
	get_tree().quit()
