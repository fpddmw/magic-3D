extends Node3D

const FIXTURES = {
	"walk": preload("water_crossing.gd"), "ice": preload("water_crossing.gd"),
	"fire": preload("heat_court.gd"), "core": preload("heat_court.gd"),
	"rescue": preload("fall_court.gd"), "stone": preload("fall_court.gd"),
}

func _ready() -> void:
	var take := "walk"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--take="):
			take = arg.trim_prefix("--take=")
	if not FIXTURES.has(take):
		get_tree().quit(2)
		return
	var fixture = FIXTURES[take].new()
	fixture.take = take
	add_child(fixture)
