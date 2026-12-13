extends Node3D
## Optional shoulder inspection of the same laboratory. This camera and
## character may read the current focus, but never author a liquid step.
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
@export var environment: Environment
@export var distant: Material
@export var receiver: ShaderMaterial
var mage: CharacterBody3D
var radiance := preload("res://art_kit/B_media/water/liquid_radiance.gd").new()
var distance := 1.39
var yaw := 0.
var pitch := .30
var _bearing := .36
var look_height := 1.23


func _ready() -> void:
	for mesh: MeshInstance3D in $Walkway.find_children("*","MeshInstance3D",true,false):
		mesh.material_overlay = receiver
	for mesh: MeshInstance3D in $Vista.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = distant
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for light in find_children("*", "OmniLight3D", true, false):
		radiance.sources.append(light)


## Only the shoulder inspection needs a rig. An experiment anchored to a
## spatial reference should incur no character, attachments or follow light.
func set_guide(enabled: bool) -> void:
	if enabled == is_instance_valid(mage): return
	if not enabled:
		radiance.sources.erase(mage.follow_light)
		mage.free()
		mage = null
		return
	Rig.register_character_texture_uids()
	mage = load("res://art_lab/atomic_studio/hydric/BasinGuide.tscn").instantiate()
	add_child(mage)
	radiance.sources.push_front(mage.follow_light)
	mage.set_process_unhandled_input(false)
	mage.follow_light.light_energy = .19
	mage.follow_light.omni_range = 2.7
	mage.follow_light.light_volumetric_fog_energy = .0


func bind_film(atom: Node) -> void:
	# Retain each imported stone finish. Local copies share one film texture.
	var surfaces := {}
	for mesh: MeshInstance3D in $Walkway.find_children("*","MeshInstance3D",true,false):
		for index in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(index) as ShaderMaterial
			if not source: continue
			if not surfaces.has(source):
				surfaces[source] = source.duplicate()
				atom.bind(surfaces[source])
			mesh.set_surface_override_material(index, surfaces[source])


func activate(enabled: bool) -> void:
	visible = enabled
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED


func aim(point: Vector3, channeling: bool, interrupted := false) -> void:
	mage.set_aim_point(point, true)
	if channeling and mage._action == &"":
		mage.begin_channel(point, .24)
	elif not channeling and mage._action == &"channel_loop":
		if interrupted: mage.interrupt_channel()
		else: mage.end_channel()


func track(points: PackedVector3Array, focus: Vector3, supplying: bool, dt: float) -> void:
	# Follow the measured centre of the fluid as it falls. Give a sparse
	# incoming stream the framing of its destination until it has volume.
	# Once the last parcel is caught, keep the last framing of the receiver.
	if points.is_empty() and not supplying:
		return
	var h := 0.
	for pt in points:
		h += pt.y
	var weight := smoothstep(1., 20., points.size()) if supplying else 1.
	var y := lerpf(focus.y, h / maxf(1., points.size()), weight)
	var framing := lerpf(.91, .82, smoothstep(.55, 1.39, distance))
	look_height = lerpf(look_height, maxf(.24, y*framing), 1.-exp(-dt*7.2))


func place(camera: Camera3D, point: Vector3) -> void:
	var gap: Vector3 = (mage.global_position - point).slide(Vector3.UP)
	if gap.length_squared() > .24:
		_bearing = atan2(gap.x, gap.z)
	var right := Vector3.RIGHT.rotated(Vector3.UP, _bearing)
	var back := Vector3.BACK.rotated(Vector3.UP, _bearing + yaw)
	var head: Vector3 = mage.global_position + 1.55*Vector3.UP
	# As the point of interest drops below the shoulder, look farther
	# past the arm so a low impact is visible even from a short distance.
	var low := 1. - smoothstep(.24, 1.16, look_height)
	var shoulder := .82 + .45*low + .14*(1. - smoothstep(.55, 1.34, distance))
	var eye := head + distance * (back*cos(pitch) + Vector3.UP*sin(pitch)) - right*shoulder
	var query := PhysicsRayQueryParameters3D.create(head, eye, 1, [mage.get_rid()])
	var obstruction := get_world_3d().direct_space_state.intersect_ray(query)
	if obstruction:
		eye = obstruction.position + .11*obstruction.normal
	var focus := point - (.29 - .32*low)*right
	focus.y = look_height
	camera.look_at_from_position(eye, focus)
