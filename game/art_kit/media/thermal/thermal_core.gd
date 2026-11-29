extends "res://art_kit/families/F01_core/core.gd"

const BASALT := preload("res://art_kit/media/thermal/ember_core.tres")


func _ready() -> void:
	super()
	# The articulated shell obscures most of the interior on P12.
	materials[1] = BASALT.duplicate()
	materials[1].set_shader_parameter("shell_plates", true)
	set_core_surface(BASALT)
	set_pack("P12")


func apply_pose() -> void:
	super()
	# The original F01 choreography owns this envelope, including its final blackout.
	$FissureLight.set_output($FissureLight.light_energy)
