extends GPUParticles3D
## Mount in the persistent world and bind to the moving subject. The emitter can
## then stop at its last pose while its already emitted crystals finish falling.

var anchor: Node3D


func bind_to(subject: Node3D) -> void:
	$Tail.stop()
	if is_instance_valid(anchor) and anchor.tree_exiting.is_connected(release):
		anchor.tree_exiting.disconnect(release)
	anchor = subject
	anchor.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	global_transform = anchor.global_transform
	emitting = true
	set_process(true)


func _ready() -> void:
	set_process(is_instance_valid(anchor))


func _process(_delta: float) -> void:
	if is_instance_valid(anchor):
		global_transform = anchor.global_transform


func release() -> void:
	if is_instance_valid(anchor) and anchor.tree_exiting.is_connected(release):
		anchor.tree_exiting.disconnect(release)
	anchor = null
	emitting = false
	set_process(false)
	if $Tail.is_inside_tree() and $Tail.is_stopped():
		$Tail.start(lifetime + 0.1)
