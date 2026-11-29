extends Node3D

@export var radius_m := 2.6
@export var hot := false
@export var density := 1.
@export var chip_height_m := 0.
# A paid, continuously advancing front supplies its measured radius. The
# default impact still plays the original free ballistic one-shot.
@export var follow_front := false
@export var autoplay := true
@export var free_on_finish := false

func _ready() -> void:
	$Chips.position.y = chip_height_m
	for dust: GPUParticles3D in [$Dust,$Chips]:
		dust.amount = maxi(1,roundi(dust.amount*density))
		dust.process_material.set_shader_parameter("reach_m",radius_m if dust == $Dust else radius_m*1.45)
		dust.process_material.set_shader_parameter("hot",hot)
	if follow_front:
		assert(not free_on_finish)
		for emitter: GPUParticles3D in [$Dust, $Chips]:
			emitter.local_coords = true
			emitter.one_shot = false
			emitter.explosiveness = .12
			emitter.process_material.set_shader_parameter("follow_front", true)
	if free_on_finish: $Dust.finished.connect(queue_free)
	if autoplay: fire()

func fire() -> void:
	$Dust.restart()
	$Chips.restart()


func segment_materials() -> Array[ShaderMaterial]:
	return [$Dust.process_material, $Chips.process_material]


func realized(radius: float, strength: float) -> void:
	for emitter: GPUParticles3D in [$Dust, $Chips]:
		emitter.process_material.set_shader_parameter("front_m", radius)
		emitter.process_material.set_shader_parameter("strength", strength)
