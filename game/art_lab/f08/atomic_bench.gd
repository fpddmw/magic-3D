extends Node3D

const Setup = preload("res://art_lab/f08/lab_setup.gd")
@onready var atoms := [$NeutralSurface/X13, $Pair/F08/X13, $Pair/H02/X13]
var probes := []
var camera := Camera3D.new()
var output := ""
var samples := []
var failed := false


func _ready() -> void:
	Setup.neutral(self)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	frame(Vector3(-.45, 1.4, 0), 6.0, 8)
	$Pair/F08.set_process(false)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			output = arg.trim_prefix("--shots=")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		call_deferred("review")


func frame(center: Vector3, size_m: float, angle: float) -> void:
	camera.size = size_m
	camera.position = center + Vector3(0,.5,8).rotated(Vector3.UP, deg_to_rad(angle))
	camera.look_at(center)


func shot(label: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	if picture.save_png(output.path_join(label+".png")) != OK:
		failed = true


func _physics_process(delta: float) -> void:
	for i in probes.size():
		atoms[i].apply_receipt(probes[i].receipt_event(), delta)


func snapshot(phase: String) -> void:
	var rows := []
	for i in atoms.size():
		var x = atoms[i]
		var probe = probes[i]
		rows.append({"host":str(x.get_parent().name),"surface":str(x.surface.get_path()),
			"scene":x.scene_file_path,"collider":probe.barrier.get_class(),
			"shape":probe.barrier.get_child(0).shape.get_class(),"surface_mesh":x.surface.mesh.resource_path,
			"point":[probe.last_point.x,probe.last_point.y,probe.last_point.z],"contact_ticks":probe.contact_ticks,
			"load_ratio":probe.measured,"load_cracks":x.load_ratio,"flex":x.flex,
			"travel_m":x.travel_m * x.flex,
			"overlay_bound":x.surface.material_overlay == x.overlay})
	samples.append({"phase":phase,"hosts":rows})


func review() -> void:
	var starts := [Vector3(10,1.2,1.55),Vector3(-3.15,1.23,1.55),Vector3(2.7,1.23,1.55)]
	for i in atoms.size():
		var surface: MeshInstance3D = atoms[i].surface
		var body := Setup.barrier(self, surface)
		body.collision_layer = 4
		var start: Vector3 = starts[i]
		var cfg := {"mass_kg":7,"capacity_kg":10,"start":[start.x,start.y,start.z],"gravity_scale":0,
			"force_z":-12,"speed_z":-2.8}
		var probe = Setup.launch(self,cfg,body)
		probe.axis_lock_linear_x = true
		probe.axis_lock_linear_y = true
		probe.lock_rotation = true
		probe.visible = false
		probes.append(probe)
	get_tree().paused = true
	snapshot("before")
	frame($NeutralSurface.position, 2.12, 27)
	await shot("solo_before")
	frame(Vector3(-.65, 1.40, 0), 6.75, 7)
	await shot("pair_before")
	get_tree().paused = false
	for i in 180:
		await get_tree().physics_frame
		if atoms.all(func(x): return x.load_ratio > 0.0):
			break
	get_tree().paused = true
	snapshot("simultaneous_contact")
	frame($NeutralSurface.position, 2.12, 27)
	await shot("solo_contact")
	frame(Vector3(-.65, 1.40, 0), 6.75, 7)
	await shot("pair_contact")
	for i in [1,2]:
		frame(probes[i].last_point, 1.65, 12)
		await shot("detail_"+str(atoms[i].get_parent().name))
	get_tree().paused = false
	for i in 12:
		await get_tree().physics_frame
	get_tree().paused = true
	snapshot("rebound")
	frame($NeutralSurface.position, 2.12, 27)
	await shot("solo_rebound")
	for probe in probes:
		probe.constant_force = Vector3.ZERO
		probe.linear_velocity = Vector3.BACK * 4.0
	get_tree().paused = false
	for i in 90:
		await get_tree().physics_frame
		if atoms.all(func(x): return x.load_ratio == 0.0):
			break
	get_tree().paused = true
	snapshot("separation")
	await shot("solo_release")
	var out := FileAccess.open(output.path_join("atoms.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify({"engine":Engine.get_version_info().string,
		"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name(),
		"physics":ProjectSettings.get_setting("physics/3d/physics_engine"),"samples":samples},"\t"))
	out.close()
	get_tree().paused = false
	get_tree().quit(1 if failed else 0)
