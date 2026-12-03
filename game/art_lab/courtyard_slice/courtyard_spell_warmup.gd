extends RefCounted
## Warm the actual stage in its final viewport after the camera is current.
static func prepare(stage: Node3D, lights: Node3D, lens: Node3D) -> void:
	stage.warmup_pools()
	stage.bind_environment(lights, lens)
