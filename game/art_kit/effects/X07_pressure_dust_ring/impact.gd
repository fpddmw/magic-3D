extends Node3D

@export var radius_m := 2.6
@export var hot := false
@export var density := 1.
@export var chip_height_m := 0.
@export var autoplay := true
@export var free_on_finish := false

func _ready() -> void:
	$Chips.position.y = chip_height_m
	for dust: GPUParticles3D in [$Dust,$Chips]:
		dust.amount = maxi(1,roundi(dust.amount*density))
		dust.process_material.set_shader_parameter("reach_m",radius_m if dust == $Dust else radius_m*1.45)
		dust.process_material.set_shader_parameter("hot",hot)
	if free_on_finish: $Dust.finished.connect(queue_free)
	if autoplay: fire()

func fire() -> void:
	$Dust.restart()
	$Chips.restart()
