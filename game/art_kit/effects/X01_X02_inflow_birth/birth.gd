extends Node3D

const S14 = preload("res://art_kit/environment/S14.gd")
const PRESETS := {
	"implosion_snap": [0, -24., 2.4, 1.15, -2.],
	"condense_lock": [1, -14., 1.2, .62, -5.],
	"gentle_open": [2, -6., .48, .32, -14.]
}
const DURATION := 1.05
const RELEASE := .80
@export_enum("implosion_snap","condense_lock","gentle_open") var preset := "implosion_snap"
@export var autoplay := true
@export var ground_kick: PackedScene
@export var distortion := 1.
var elapsed := -1.
var duck_db := 0.
var front := 0.
var sub_count := 0

func _ready() -> void:
	if autoplay: sample(0.)
	else: visible = false

func _physics_process(dt: float) -> void:
	if autoplay and elapsed < DURATION: sample(minf(DURATION, elapsed+dt))

func sample(t: float) -> void:
	var settings: Array = PRESETS[preset]
	var release := clampf((t-RELEASE)/(DURATION-RELEASE),0.,1.)
	duck_db = float(settings[1])*(1.-smoothstep(0.,1.,release))
	S14.set_duck(get_instance_id(),duck_db)
	$D01.light_energy = float(settings[2])*(.55+.45*smoothstep(.32,.73,t))*(1.-smoothstep(0.,.8,release))
	$Needle.visible = t < RELEASE
	$Needle.scale = Vector3.ONE*(1.-.70*smoothstep(.55,.75,t))
	var gathering := t < (.92 if preset=="condense_lock" else .75)
	$Silt.visible = gathering
	$Silt.emitting = gathering
	$Silt.process_material.set_shader_parameter("time_s",t)
	$Silt.process_material.set_shader_parameter("mode",settings[0])
	$Wave.visible = t >= RELEASE and t < DURATION
	front = lerpf(.03,1.,1.-pow(1.-release,1.8))
	$Wave.material_override.set_shader_parameter("front",front)
	$Wave.material_override.set_shader_parameter("strength",settings[3]*distortion)
	if elapsed < RELEASE and t >= RELEASE:
		$Sub.volume_db = settings[4]
		if DisplayServer.get_name() != "headless": $Sub.play()
		sub_count += 1
		if ground_kick:
			var ray := PhysicsRayQueryParameters3D.create(global_position,global_position+Vector3.DOWN*12.)
			ray.collide_with_bodies = true
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if hit and hit.collider is StaticBody3D:
				var kick = ground_kick.instantiate()
				kick.free_on_finish = true
				kick.radius_m = 1.65
				kick.density = .42
				# The ground tail outlives the birth wave's visibility.
				var receiver := get_parent()
				kick.position = receiver.to_local(hit.position + hit.normal*.045)
				receiver.add_child(kick)
	visible = t < DURATION
	elapsed = t

func _exit_tree() -> void:
	S14.set_duck(get_instance_id(),0.)
