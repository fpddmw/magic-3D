extends GPUParticles3D


func _ready() -> void:
	# MOUNT has placed the emitter in the contact frame before the world-space burst.
	restart()
	if DisplayServer.get_name() != "headless":
		$VentingAir.play()
	var tail := create_tween()
	tail.tween_interval(maxf(lifetime, $VentingAir.stream.get_length()) + .05)
	tail.tween_callback(queue_free)
