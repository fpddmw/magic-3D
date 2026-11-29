extends SceneTree

const MEDIA := "res://art_kit/media/thermal/"
const F08 := "res://art_kit/families/F08_open_veil/"
const HOSTS := "res://art_kit/hosts/H01/models/"
const OUTPUT := "res://assets/vfx_source/lookdev_thermal_wood/review/"
var stage: Node3D
var display: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var renderer := false
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func require(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		errors += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func inspect_frame(label: String, n: int = 20) -> void:
	await frames(n)
	if renderer:
		RenderingServer.force_draw(false)
		RenderingServer.force_sync()
		root.get_texture().get_image().save_png(OUTPUT + label + ".png")

func box(at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.69
	mesh.material = mat
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	display.add_child(inst)
	inst.position = at
	return inst

func host(model: String, at: Vector3, size: Vector3) -> MeshInstance3D:
	var scene = load(HOSTS + model + ".glb").instantiate()
	var skin: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_children("*","MeshInstance3D",true,false)[0]
	var inst := MeshInstance3D.new()
	inst.mesh = skin.mesh
	var bounds := inst.mesh.get_aabb()
	inst.scale = size / bounds.size
	inst.position = at - bounds.get_center() * inst.scale
	display.add_child(inst)
	scene.free()
	return inst

func reset() -> void:
	if display:
		display.free()
	display = Node3D.new()
	stage.add_child(display)
	box(Vector3(0, -0.18, 0), Vector3(17, 0.36, 10), Color("#41454b"))

func view(pos: Vector3, look: Vector3) -> void:
	camera.position = pos
	camera.look_at(look)
	camera.fov = 37.0

func run() -> void:
	renderer = DisplayServer.get_name() != "headless"
	if renderer:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#171c26")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#9ab1ce")
	env.ambient_light_energy = 0.48
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.8
	stage = Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	camera = Camera3D.new()
	stage.add_child(camera)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-53, -36, 0)
	sun.light_color = Color("#aabfdb")
	sun.light_energy = 0.7
	stage.add_child(sun)
	reset()
	var veil = load(F08+"F08_open_veil.tscn").instantiate()
	display.add_child(veil)
	veil.configure("P19", "FlatVeil")
	veil.set_medium_visual(load(MEDIA+"fire_veil.tres"), -1.0)
	require(veil.flow_speed > 0.0, "thermal flow rises with reversed carrier speed")
	veil.enter("F08-04", 1.0)
	veil.rotation.x = PI / 2
	veil.position = Vector3(0, 0.43, -1.5)
	view(Vector3(4, 3.5, 7.7), Vector3(0, 0.77, 0))
	require(veil.burning_cut.mesh.get_blend_shape_count() == 5, "all five F08 morphs")
	veil.set_support_state(true, 0.7)
	require(is_equal_approx(veil.burning_cut.get_blend_shape_value(veil.burning_cut.find_blend_shape_by_name("load_bulge")),0.7),"load reaches wick roots")
	await inspect_frame("horizontal")
	veil.configure("P19","ArcVeil")
	veil.rotation.x = 0.56
	veil.position = Vector3(0,0.22,-0.55)
	view(Vector3(2.7, 3.1, 9.1), Vector3(0, 1.74, 0))
	await inspect_frame("tilted")
	veil.set_medium_visual(null)
	require(not veil.wick_carrier.visible and not veil.fire_light.is_in_group(&"thermal_main_lights"),"switching to silk releases thermal visuals and lamp")
	reset()
	var core = load(MEDIA+"thermal_core.tscn").instantiate()
	display.add_child(core)
	core.position = Vector3(0, 1.4, 0)
	core.begin(3, .5)
	core.advance(0.5)
	view(Vector3(2.4, 2.4, 5.7), core.position)
	await inspect_frame("core")
	require(core.pack == 2 and core.get_node("FissureLight").is_in_group(&"thermal_main_lights") and core.get_node("FissureLight").light_color.is_equal_approx(Color("#ff7a2a")), "P12 reuses the F01 lamp")
	core.begin(5, .5)
	core.advance(.5)
	require(not core.get_node("FissureLight").visible, "implosion releases slot")
	reset()
	view(Vector3(0.5, 3.6, 6.6), Vector3(0, 0.65, 0))
	var beam_fx: Array = []
	var wood_meshes: Array[MeshInstance3D] = []
	for i in 3:
		var pos := Vector3((i-1)*2.0, .61, 0)
		host("sill_fragment",pos - Vector3.UP * .4,Vector3(1.92,.35,1.12))
		var beam := host("scarf_beam",pos,Vector3(1.80,.54,.77))
		var fx = load(MEDIA+"ember_ignite.tscn").instantiate()
		fx.position = pos + Vector3.UP * .27
		fx.set_wood_state(1.0 if i==0 else 0.0, 0.89 if i==2 else 0.0, 1.0 if i==2 else 0.0)
		display.add_child(fx)
		fx.bind_wood(beam)
		beam_fx.append(fx)
		wood_meshes.append(beam)
	await inspect_frame("wood",30)
	require(beam_fx[0].amount_ratio == 0.0 and beam_fx[2].amount_ratio == 1.0, "wet and burning envelopes independent")
	var cloud = load(MEDIA+"steam_evaporate.tscn").instantiate()
	cloud.position = Vector3(2.0,1.13,0)
	cloud.use_fixed_seed = true
	cloud.seed = 28
	cloud.get_node("FlashBoil").use_fixed_seed = true
	cloud.get_node("FlashBoil").seed = 16
	display.add_child(cloud)
	view(Vector3(2.1, 2.05, 4.5), Vector3(1.8, 1.55, 0))
	await inspect_frame("steam",20)
	if renderer:
		var heat_lamp: OmniLight3D = beam_fx[2].get_node("ThermalLight")
		heat_lamp.hide()
		RenderingServer.force_draw(false)
		RenderingServer.force_sync()
		root.get_texture().get_image().save_png(OUTPUT + "steam_cool.png")
		heat_lamp.show()
	await frames(88)
	require(not is_instance_valid(cloud),"steam and flash finish")
	beam_fx[0].set_wood_state(.43,.58,.57)
	require(is_equal_approx(beam_fx[0].skin.get_shader_parameter("moisture"),.43) and is_equal_approx(beam_fx[0].amount_ratio,.57*.57), "intermediate moisture, char and flame readouts")
	beam_fx[0].set_wood_state(1,0,0)
	beam_fx[0].rotation.z = .58
	beam_fx[0].force_update_transform()
	var spark_world: Vector3 = beam_fx[0].global_basis * beam_fx[0].get_node("WickEmbers").process_material.direction
	require(spark_world.normalized().dot(Vector3.UP) > .999, "sparks rise on a rotated host")
	var contact = load(MEDIA+"ember_ignite.tscn").instantiate()
	display.add_child(contact)
	require(contact.get_node("ContactCoals").visible, "contact-only spawn projects char and embers")
	contact.bind_wood(wood_meshes[1])
	require(beam_fx[1].beam == null and wood_meshes[1].material_override == contact.skin, "repeat binding transfers the timber finish")
	contact.free()
	require(wood_meshes[1].material_override == null, "last binding restores authored surface")
	var pool: Array = []
	for i in 6:
		var lamp = load(MEDIA+"thermal_light.tscn").instantiate()
		display.add_child(lamp)
		pool.append(lamp)
	await frames(3)
	require(get_nodes_in_group(&"thermal_main_lights").size()==4,"seven candidate lamps limited to four")
	beam_fx[2].set_wood_state(0,1,0)
	await frames(21)
	require(get_nodes_in_group(&"thermal_main_lights").size()==4,"released budget reallocated")
	reset()
	view(Vector3(0, 1.8, 3),Vector3(0,.25,0))
	var lamp = load(MEDIA+"thermal_light.tscn").instantiate()
	lamp.position=Vector3(0,.5,0)
	display.add_child(lamp)
	await inspect_frame("lit",5)
	lamp.set_output(0)
	await inspect_frame("unlit",5)
	var haze := box(Vector3(0,0.5,0),Vector3(.9,.8,.02),Color.WHITE)
	haze.material_override = load(MEDIA+"heat_haze.tres")
	await inspect_frame("haze",3)
	print("CHECKS DONE: ",errors)
	quit(errors)
