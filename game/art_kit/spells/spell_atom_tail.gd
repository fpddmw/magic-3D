extends Node3D
## Retired presentations continue on the scene clock while a new cast is active.
func keep(body: Node3D, duration: float, animate := Callable()) -> void:
	body.reparent(self, true)
	var tween := body.create_tween()
	if animate.is_valid():
		tween.tween_method(animate, 0.0, duration, duration)
	else:
		tween.tween_interval(duration)
	tween.tween_callback(body.queue_free)
