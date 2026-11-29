extends GPUParticles3D


func _ready() -> void:
	# Arm the one-shot completion timer after both serialized emitters exist.
	# A root constructed already emitting can otherwise stop without sending finished.
	$FlashBoil.restart()
	restart()
