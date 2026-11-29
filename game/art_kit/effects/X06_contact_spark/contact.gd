extends GPUParticles3D

@export var density := 1.
@export var flash_energy := 4.5
@export var sound_db := -2.
var age := 0.


func _ready() -> void:
	amount = maxi(1, roundi(amount * density))
	restart()
	$Flash.light_energy = flash_energy
	if sound_db > -60. and DisplayServer.get_name() != "headless":
		$Stone.volume_db = sound_db
		$Stone.play()


func _process(dt: float) -> void:
	age += dt
	$Flash.light_energy = flash_energy * exp(-age * 27.)
	if age >= lifetime + .05 and not $Stone.playing:
		queue_free()


func _exit_tree() -> void:
	$Stone.stop()
	$Stone.stream = null
