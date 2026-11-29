extends Node3D
## Curated inspection positions in the same moonlit hall. Arrow keys change lens positions.
const Stage = preload("res://art_lab/scenes/stage.gd")
const Actor = preload("res://art_kit/choreography/ruin_actor.gd")
const ICE = preload("res://art_kit/media/ice/ice_surface.tres")
const CLEAVAGE = preload("res://art_kit/media/ice/ice_fracture.tres")
const WATER = preload("res://art_kit/media/water/water_surface.tres")
const ROCK = preload("res://art_kit/media/rock/rock_surface.tres")
const FILM = preload("res://art_kit/media/water/wet_film.tres")
const SHOTS := ["sphere", "slab", "blade", "fracture", "basin", "reflection", "ribbon", "puddle",
	"horizontal", "inclined", "timber", "steam", "masonry", "plinth", "dry", "wet"]
const PROPS := "res://art_kit/props/"
const STATION := Vector3(3.5, 0., .1)
var stage := Stage.new()
var camera := Camera3D.new()
var table: Node3D
var selected := 0
var capture_dir := ""
var frames := {}
var sites := {}
var notes := {}
var peak_magic_lights := 0
var capture_failed := false
var focuses: Vector3
var steam_position: Vector3
var active_cloud: GPUParticles3D
var sample_mesh: MeshInstance3D
var falling_sheet: MultiMeshInstance3D

func _ready() -> void:
	add_child(stage)
	add_child(camera)
	camera.current = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ld-out="): capture_dir = arg.trim_prefix("--ld-out=")
		if arg.begins_with("--ld-shot="): selected = maxi(0, SHOTS.find(arg.trim_prefix("--ld-shot=")))
	show_shot(selected)
	if not capture_dir.is_empty():
		capture.call_deferred()

func _unhandled_key_input(event: InputEvent) -> void:
	if not capture_dir.is_empty() or not event is InputEventKey or not event.pressed or event.echo: return
	var direction := int(event.keycode == KEY_RIGHT) - int(event.keycode == KEY_LEFT)
	if direction:
		show_shot(posmod(selected + direction, SHOTS.size()))

func model(path: String, at: Vector3) -> Node3D:
	var node: Node3D = load(path).instantiate()
	node.position = at
	table.add_child(node)
	return node

func prop(id: String, at := Vector3.ZERO) -> Node3D:
	return model(PROPS + id + ".tscn", at)

func mesh_instance(mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	table.add_child(node)
	return node

func lens(eye: Vector3, look: Vector3, angle := 36.) -> void:
	focuses = table.to_global(look)
	camera.global_position = table.to_global(eye)
	camera.look_at(focuses)
	camera.fov = angle
	camera.near = .025

func witness(id: String, local: Vector3) -> void:
	var pixel := camera.unproject_position(table.to_global(local))
	sites[id] = [pixel.x, pixel.y]

## Round the test coupon's edges while keeping its face UVs and tangents.
func coupon(size: Vector3, radius: float, mat: Material, at: Vector3) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	box.subdivide_width = 64
	box.subdivide_height = 32
	box.subdivide_depth = 48
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inner := size * .5 - Vector3.ONE * radius
	for i in vertices.size():
		var p := vertices[i].clamp(-inner, inner)
		normals[i] = p.direction_to(vertices[i])
		vertices[i] = p + normals[i] * radius
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var rounded := ArrayMesh.new()
	rounded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh_instance(rounded, mat, at)

func show_shot(index: int) -> void:
	selected = index
	if table: table.free()
	table = Node3D.new()
	table.position = STATION
	add_child(table)
	sites = {}
	notes = {}
	match SHOTS[index]:
		"sphere", "slab", "blade", "fracture": ice_station(SHOTS[index])
		"basin", "reflection", "ribbon", "puddle": water_station(SHOTS[index])
		"horizontal", "inclined", "timber", "steam": heat_station(SHOTS[index])
		_: stone_station(SHOTS[index])

func ice_station(shot: String) -> void:
	prop("plinth")
	var seat := .795
	match shot:
		"sphere":
			var ball := SphereMesh.new()
			ball.radius = .48
			ball.height = .96
			ball.radial_segments = 96
			ball.rings = 48
			sample_mesh = mesh_instance(ball, ICE, Vector3.UP * (seat + .48))
			lens(Vector3(1.42, 1.78, 1.90), Vector3(0, 1.23, 0), 30.)
			witness("ice_center", Vector3(0,1.28,0))
			notes.diameter_m = .96
		"slab":
			var plate := coupon(Vector3(1.42,.64,.32), .052, ICE, Vector3(0,seat+.32,-.18))
			sample_mesh = plate
			plate.rotation.y = -.26
			coupon(Vector3(.98,.075,.44), .024, ICE, Vector3(-.15,seat+.038,.42))
			lens(Vector3(1.06,1.62,1.85), Vector3(0,1.12,0), 31.)
			witness("thick_face", Vector3(0,seat+.32,0))
			notes.coupon_sizes_m = [[1.42,.64,.32],[.98,.075,.44]]
		"blade":
			var source := model("res://art_kit/families/F03_arc_blade/F03_arc_blade.glb", Vector3(0,seat+.44,0))
			source.find_child("narrow_edge", true, false).hide()
			var crescent: MeshInstance3D = source.find_child("wide_crescent", true, false)
			var membrane: ShaderMaterial = ICE.duplicate()
			membrane.set_shader_parameter("slab_thickness_m", .085)
			crescent.material_override = membrane
			crescent.set_blend_shape_value(crescent.find_blend_shape_by_name("arc_open"), .93)
			source.rotation_degrees = Vector3(-142, -9, 4)
			lens(Vector3(.34,2.70,2.22), Vector3(0,1.08,.20), 30.)
			notes.carrier = "F03/wide_crescent"
		"fracture":
			var stock := model("res://art_kit/chunks/H01_block_chunks/H01_block_chunks.glb", Vector3.ZERO)
			for shard: MeshInstance3D in stock.find_children("*","MeshInstance3D",true,false):
				shard.visible = shard.name in ["chunk_00", "chunk_04"]
				if not shard.visible: continue
				shard.set_surface_override_material(0, ICE)
				shard.set_surface_override_material(1, CLEAVAGE)
				shard.rotation_degrees = Vector3(18, -42, -14) if shard.name == "chunk_00" else Vector3(50, 24, -35)
				var bottom := INF
				for surface in shard.mesh.get_surface_count():
					for vertex: Vector3 in shard.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
						bottom = minf(bottom, (shard.basis * vertex).y)
				shard.position = Vector3(-.42 if shard.name == "chunk_00" else .37, seat - bottom, .12 if shard.name == "chunk_00" else -.1)
			lens(Vector3(.61,1.96,2.52), Vector3(0,1.24,0), 31.)
			notes.cut_slots = ["exterior","fracture"]

func plane(size: Vector2, mat: Material, at: Vector3) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = size
	return mesh_instance(mesh, mat, at)

func water_station(shot: String) -> void:
	var basin := prop("cistern")
	var line: Node3D = basin.find_child("Waterline", true, false)
	var level := table.to_local(line.global_position)
	sample_mesh = plane(Vector2(1.65,3.39),WATER,level)
	notes.waterline_m = level.y
	notes.bed_m = table.to_local(basin.find_child("Bed",true,false).global_position).y
	if shot == "puddle":
		plane(Vector2(2.14,1.33), WATER, Vector3(-2.04,.025,.31))
		lens(Vector3(-4.29,1.0,-.19), Vector3(-2.05,.04,.29), 36.)
	elif shot == "ribbon":
		# The original runoff mesh uses particle age to expose a curved, refracting sheet.
		# Overlapping ages here make the inspection stream continuous.
		for row in 3:
			prop("cistern_wall", Vector3(.95,.70*row,-.37))
		coupon(Vector3(.88,.11,1.22), .035, ROCK, Vector3(.90,2.145,-.37))
		var film := MultiMesh.new()
		film.transform_format = MultiMesh.TRANSFORM_3D
		film.use_custom_data = true
		film.mesh = preload("res://art_kit/media/water/runoff_ribbon.tres")
		film.instance_count = 3
		for i in 3:
			film.set_instance_transform(i,Transform3D(Basis(Vector3.UP,-PI/2),Vector3(0,0,(i-1)*.32)))
			film.set_instance_custom_data(i,Color(0,.43,0,.32*i))
		var pour := MultiMeshInstance3D.new()
		pour.multimesh = film
		table.add_child(pour)
		pour.position = Vector3(.46,2.19,-.37)
		pour.rotation.y = PI
		falling_sheet = pour
		for height in [2.16,.63]:
			var foam := model("res://art_kit/media/water/foam_attach.tscn", Vector3(.43 if height>1. else .065,height,-.37))
			foam.rotation.y = PI/2
		model("res://art_kit/media/water/ripple.tscn", Vector3(.065,.572,-.37))
		lens(Vector3(-1.98,1.65,1.48), Vector3(.26,1.34,-.32), 43.)
		witness("fall_mid",Vector3(.18,1.44,-.37))
	elif shot == "reflection":
		lens(Vector3(-.71,.85,-1.26), Vector3(.05,.56,.30), 34.)
		# Sample a shared, strictly interior footprint on the optical surface.
		for corner in [Vector3(-.20,.56,-.18),Vector3(.31,.56,-.18),Vector3(.31,.56,.66),Vector3(-.20,.56,.66)]:
			witness("water_%d" % sites.size(),corner)
	else:
		lens(Vector3(-2.5,2.24,2.38), Vector3(0,.48,-.18), 44.)
		for corner in [Vector3(-.42,.56,-.83),Vector3(.42,.56,-.83),Vector3(.42,.56,.61),Vector3(-.42,.56,.61)]:
			witness("water_%d" % sites.size(),corner)

func timber(at: Vector3, wet: float, charred: float, burn: float) -> void:
	var scene := model("res://art_kit/hosts/H01/models/scarf_beam.glb", Vector3.ZERO)
	var source: MeshInstance3D = scene.find_children("*","MeshInstance3D",true,false)[0]
	var mesh := source.mesh
	scene.free()
	var beam := mesh_instance(mesh, null, at)
	beam.scale = Vector3(1.5,.42,.55) / mesh.get_aabb().size
	beam.position -= mesh.get_aabb().get_center() * beam.scale
	var fx: Node3D = load("res://art_kit/media/thermal/ember_ignite.tscn").instantiate()
	fx.set_wood_state(wet,charred,burn)
	fx.position = at + Vector3.UP * .21
	table.add_child(fx)
	fx.bind_wood(beam)

func heat_station(shot: String) -> void:
	if shot in ["horizontal","inclined"]:
		var base := prop("plinth",Vector3(-.28,0,.05))
		var fire := model("res://art_kit/families/F08_open_veil/F08_open_veil.tscn", Vector3(-.12,.92,-.76))
		fire.configure("P19","FlatVeil")
		fire.set_medium_visual(preload("res://art_kit/media/thermal/fire_veil.tres"))
		fire.enter("F08-04",1.)
		fire.scale = Vector3.ONE * .47
		fire.rotation.x = PI/2 if shot == "horizontal" else .62
		var stone := prop("cistern_wall",Vector3(1.14,0,.46))
		stone.rotation.y = 1.2
		notes.carrier_tilt_deg = rad_to_deg(fire.rotation.x)
		notes.wicks = fire.burning_cut.mesh.surface_get_array_index_len(0) / 6
		lens(Vector3(2.23,1.72,3.77),Vector3(0,1.37,-.05),32.5 if shot == "horizontal" else 39.)
		witness("stone", table.to_local(base.global_position) + Vector3(.20,.795,.23))
	elif shot == "timber":
		for i in 3:
			var at := Vector3(.04*(i-1),.43,(i-1)*.71)
			coupon(Vector3(1.77,.20,.66),.04,ROCK, at - Vector3.UP*.31)
			timber(at, 1. if i==0 else 0., .90 if i==2 else 0., 1. if i==2 else 0.)
		lens(Vector3(2.21,2.21,2.21),Vector3(0,.51,0), 36.)
	else:
		prop("plinth")
		timber(Vector3(-.32,1.005,.03),0.,.9,1.)
		steam_position = Vector3(.30,1.19,-.02)
		lens(Vector3(1.51,1.90,2.17),Vector3(.20,1.59,0), 30.)
		witness("steam_base",steam_position+Vector3.UP*.24)

func spawn_cloud() -> void:
	active_cloud = load("res://art_kit/media/thermal/steam_evaporate.tscn").instantiate()
	active_cloud.position = steam_position
	active_cloud.use_fixed_seed = true
	active_cloud.seed = 28
	active_cloud.get_node("FlashBoil").use_fixed_seed = true
	active_cloud.get_node("FlashBoil").seed = 16
	table.add_child(active_cloud)

func stone_station(shot: String) -> void:
	if shot in ["dry","wet"]:
		var base := prop("j09_bridge_panel")
		var deck: MeshInstance3D = base.find_child("J09BridgePanelStonework",true,false)
		sample_mesh = deck
		var bounds := deck.mesh.get_aabb()
		deck.set_instance_shader_parameter("film_xz_rect", Vector4(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z))
		deck.material_override = ROCK if shot=="dry" else FILM
		lens(Vector3(-1.18,1.48,1.93),Vector3(0,.435,0), 42.)
		witness("stone_surface",Vector3(.06,.436,-.18))
	elif shot == "plinth":
		prop("plinth")
		lens(Vector3(-1.37,1.01,1.49),Vector3(-.15,.46,.20), 33.)
	else:
		prop("j09_bridge_panel",Vector3(-.96,0,.51))
		prop("cistern",Vector3(1.47,0,-.61))
		prop("plinth",Vector3(-1.25,0,-1.52))
		var actor := Actor.new()
		actor.position = Vector3(-.86,.435,.48)
		actor.rotation.y = 2.55
		table.add_child(actor)
		lens(Vector3(-2.85,2.18,4.49),Vector3(.04,1.07,-.09),41.)
		notes.actor = actor.artist.scene_file_path

func lights() -> Dictionary:
	var magic := 0
	for node: OmniLight3D in find_children("*","OmniLight3D",true,false):
		if node.is_visible_in_tree() and node.light_energy > .001 and node not in stage.hall.sconces and node.light_color.r > node.light_color.b:
			magic += 1
	peak_magic_lights = maxi(peak_magic_lights,magic)
	return {"active_magic": magic,"architecture": stage.hall.sconces.size()}

func _process(_dt: float) -> void:
	if is_instance_valid(table):
		lights()
		if capture_dir.is_empty() and SHOTS[selected] == "steam" and not is_instance_valid(active_cloud):
			spawn_cloud()

func settle(n: int) -> void:
	for i in n: await get_tree().process_frame

func photograph(id: String) -> void:
	RenderingServer.force_draw(false,0.)
	RenderingServer.force_sync()
	var im := get_viewport().get_texture().get_image()
	if im.get_size() != Vector2i(1920,1080) or im.save_png(capture_dir.path_join(id+".png")) != OK:
		capture_failed = true
	frames[id] = {"pixels":[im.get_width(),im.get_height()],"fov_deg":camera.fov,"focus_distance_m":camera.position.distance_to(focuses),
		"eye_m":[camera.position.x,camera.position.y,camera.position.z],"target_m":[focuses.x,focuses.y,focuses.z],
		"sites_px":sites.duplicate(),"lighting":lights(),"specimen":notes.duplicate()}

## Use a private shader for matched controls. Preserve every texture and scalar binding.
func shader_control(material: ShaderMaterial, code: String) -> ShaderMaterial:
	var control: ShaderMaterial = material.duplicate()
	var variant := Shader.new()
	variant.code = code
	control.shader = variant
	for uniform in material.shader.get_shader_uniform_list():
		var value: Variant = material.get_shader_parameter(uniform.name)
		if value != null: control.set_shader_parameter(uniform.name, value)
	return control

func capture() -> void:
	get_window().borderless = true
	get_window().size = Vector2i(1920,1080)
	await settle(64)
	for i in SHOTS.size():
		show_shot(i)
		await settle(28)
		var shot: String = SHOTS[i]
		if shot == "steam":
			spawn_cloud()
			await settle(17)
		photograph(shot)
		if shot == "slab":
			photograph("slab_repeat")
			var thin: ShaderMaterial = ICE.duplicate()
			thin.set_shader_parameter("slab_thickness_m", .075)
			sample_mesh.material_override = thin
			photograph("slab_thin_control")
			sample_mesh.material_override = ICE
		if shot == "basin":
			photograph("basin_repeat")
			var without_band: ShaderMaterial = WATER.duplicate()
			without_band.next_pass = null
			sample_mesh.material_override = without_band
			photograph("basin_no_band")
			sample_mesh.material_override = shader_control(WATER, WATER.shader.code.replace("0.24 * focus * focus", "0.0 * focus * focus"))
			photograph("basin_no_caustic")
			sample_mesh.material_override = WATER
		if shot == "ribbon":
			photograph("ribbon_repeat")
			falling_sheet.hide()
			photograph("ribbon_off")
			falling_sheet.show()
		if shot == "wet":
			photograph("wet_repeat")
			sample_mesh.material_override = ROCK
			photograph("wet_dry_control")
			sample_mesh.material_override = FILM
		if shot == "sphere":
			photograph("sphere_repeat")
			# Same-sample ablation of ray displacement only. The shipped resource stays shared and intact.
			var optics := FileAccess.get_file_as_string("res://art_kit/media/ice/ice_optics.gdshaderinc")
			var flat_ray := optics.replace("vec2 crack_uv =", "tangent_ray = vec2(0.0);\n    vec2 crack_uv =")
			sample_mesh.material_override = shader_control(ICE, ICE.shader.code.replace('#include "res://art_kit/media/ice/ice_optics.gdshaderinc"', flat_ray))
			photograph("sphere_flat_ray")
			sample_mesh.material_override = ICE
		if shot in ["sphere","reflection","horizontal","steam"]:
			photograph(shot+"_repeat")
			var toggled := []
			if shot in ["sphere","reflection"]:
				for probe in stage.hall.find_children("*","ReflectionProbe",true,false):
					toggled.append(probe)
			else:
				toggled = get_tree().get_nodes_in_group(&"thermal_main_lights")
			for node in toggled: node.hide()
			photograph(shot+"_off")
			for node in toggled: node.show()
	var probes := []
	for p: ReflectionProbe in stage.hall.find_children("*","ReflectionProbe",true,false):
		probes.append({"name":p.name,"box_projection":p.box_projection,"capture_mask":p.cull_mask,"intensity":p.intensity})
	print("LD_STUDIO ",JSON.stringify({"frames":frames,"probes":probes,"peak_magic_lights":peak_magic_lights,
		"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name()}))
	get_tree().quit(1 if capture_failed else 0)
