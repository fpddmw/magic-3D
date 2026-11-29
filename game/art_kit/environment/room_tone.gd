extends AudioStreamPlayer

func _ready() -> void:
	preload("S14.gd").bus_index()
	bus = &"Environment"
	stream = preload("room_air.wav")
	volume_db = -10.
	if DisplayServer.get_name() != "headless": play()
