extends Node3D

@export var active := true
@export var shell_radius := 1.
@export var ground_y := 0.
@export var warm := false
var emitters: Array[GPUParticles3D] = []

func _ready() -> void:
	emitters.append($FloorDust)
	$FloorDust.top_level = true
	$ShellHaze.scale = Vector3.ONE * shell_radius
	set_active(active)
	update_sources()

# Optional read-only surface sockets. The effect owns its emitters, even on teardown.
func attach_sources(bodies: Array[RigidBody3D]) -> void:
	for body in bodies:
		var surface := body.get_child(0) as MeshInstance3D
		var faces := surface.mesh.get_faces()
		var high := -INF
		var face := 0
		for i in range(0,faces.size(),3):
			var y := (faces[i].y+faces[i+1].y+faces[i+2].y)/3.
			if y > high:
				high = y
				face = i
		var dust: GPUParticles3D = $FloorDust.duplicate()
		dust.emitting = false
		dust.amount = 36
		dust.seed += 31*emitters.size()
		dust.process_material = $FloorDust.process_material.duplicate()
		dust.process_material.set_shader_parameter("from_floor",false)
		for j in 3:
			dust.process_material.set_shader_parameter(["triangle_a","triangle_b","triangle_c"][j],faces[face+j])
		dust.set_meta("source",weakref(surface))
		add_child(dust)
		dust.global_transform = surface.global_transform
		emitters.append(dust)
		dust.emitting = active

func set_active(enabled: bool) -> void:
	active = enabled
	for dust in emitters:
		dust.process_material.set_shader_parameter("hot",warm)
		dust.emitting = enabled
		dust.visible = enabled
	$ShellHaze.visible = enabled

func update_sources() -> void:
	$FloorDust.global_position = Vector3(global_position.x,ground_y,global_position.z)
	for dust in emitters:
		if dust.has_meta("source"):
			var source = dust.get_meta("source").get_ref()
			if not is_instance_valid(source):
				dust.emitting = false
				continue
			dust.global_transform = source.global_transform
		dust.process_material.set_shader_parameter("nucleus",global_position)

func _physics_process(_dt: float) -> void:
	if active: update_sources()
