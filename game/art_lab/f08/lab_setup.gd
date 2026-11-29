extends RefCounted

const Stone = preload("res://art_lab/f08/stone.gd")


static func neutral(root: Node3D) -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#303238")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b8bdc2")
	env.ambient_light_energy = .64
	world.environment = env
	root.add_child(world)
	for light in [[Vector3(-45, -32, -8), 1.38], [Vector3(-24, 138, 0), .82]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		root.add_child(sun)


static func box(root: Node3D, pos: Vector3, size: Vector3, tint: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = .91
	mesh.material = mat
	node.mesh = mesh
	node.position = pos
	root.add_child(node)


static func barrier(root: Node3D, cloth: MeshInstance3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	root.add_child(body)
	body.global_transform = cloth.global_transform
	var shape := CollisionShape3D.new()
	shape.shape = cloth.mesh.create_trimesh_shape()
	body.add_child(shape)
	return body


static func launch(root: Node3D, cfg: Dictionary, body: StaticBody3D):
	var stone := Stone.new()
	stone.mass = cfg.mass_kg
	stone.capacity_kg = cfg.capacity_kg
	stone.position = Vector3(cfg.start[0], cfg.start[1], cfg.start[2])
	stone.rotation_degrees = Vector3(-13, 18, -26)
	stone.gravity_scale = cfg.gravity_scale
	stone.constant_force = Vector3(0,0,cfg.force_z)
	stone.collision_layer = 2
	stone.collision_mask = 1 | 4
	stone.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	stone.linear_damp = .02
	stone.barrier = body
	root.add_child(stone)
	stone.linear_velocity = Vector3(0,0,cfg.speed_z)
	return stone
