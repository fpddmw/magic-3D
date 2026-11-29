extends MeshInstance3D


func _ready() -> void:
	var tail := create_tween()
	tail.tween_interval(.92)
	tail.tween_property(self, "transparency", 1., 1.25)
	tail.tween_callback(queue_free)
