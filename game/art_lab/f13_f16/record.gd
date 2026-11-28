extends Node

# An always-updating offscreen viewport also records while the macOS window is covered.
# Keep the ordinary hall and its physics clock intact. Movie Maker supplies the audio.
var surface := SubViewport.new()
var frames := ""
var frame := 0

func _ready() -> void:
	var scene := "hall"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): scene="bench"
		if arg.begins_with("--frames="): frames=arg.trim_prefix("--frames=")
	surface.size=Vector2i(1920,1080)
	surface.own_world_3d=true
	surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	surface.audio_listener_enable_3d=true
	surface.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	add_child(surface)
	var packed := load("res://art_lab/f13_f16/"+scene+".tscn") as PackedScene
	surface.add_child(packed.instantiate())
	if !frames.is_empty(): DirAccess.make_dir_recursive_absolute(frames)
	set_process(!frames.is_empty())

func _process(_delta: float) -> void:
	RenderingServer.force_draw(false)
	var pixels := surface.get_texture().get_image()
	var error := pixels.save_jpg(frames.path_join("%04d.jpg"%frame),.97)
	if error!=OK:
		push_error("Cannot save offscreen frame %d"%frame)
		get_tree().quit(1)
	frame+=1
