extends Control
## Index the same frame by an event or by a continuous time fraction.
signal scrub(fraction: float)
var clip := {}
var cursor := 0.0
var tint := Color("edc799")
var mint := Color("95d5c8")


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
	var dragged: bool = (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT)
	if pressed or dragged:
		scrub.emit(clampf((event.position.x - 12) / maxf(1, size.x - 24), 0, 1))
		accept_event()


func _draw() -> void:
	if clip.is_empty():
		return
	var span := size.x - 24
	var per := span / maxf(1, clip.frames - 1)
	var font := get_theme_default_font()
	draw_line(Vector2(12, 34), Vector2(12 + span, 34), Color("697878"), 2)
	var by := maxi(1, ceili(clip.frames / 55.0))
	for i in range(0, int(clip.frames), by):
		var x := 12 + per * i
		draw_line(Vector2(x, 29), Vector2(x, 37), Color("7f9391"))
	for t: Dictionary in clip.contacts:
		var row := 0 if t.part.begins_with("Left") else (2 if t.part == "rod" else 1)
		var y := 43.0 + row * 6.0
		var col := [mint, Color("8eb3dd"), tint][row] as Color
		draw_line(Vector2(12 + (t.start - 1) * per, y), Vector2(12 + (t.end - 1) * per, y), col, 3)
	var end := -1.0
	for e: Dictionary in clip.events:
		var x: float = 12 + (e.frame - 1) * per
		var length := font.get_string_size(e.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var left := clampf(x - length * 0.5, 4, size.x - length - 4)
		if left > end:
			draw_string(font, Vector2(left, 18), e.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("dedacf"))
			end = left + length + 12
		draw_line(Vector2(x, 22), Vector2(x, 39), tint, 2)
	var at := 12 + cursor * span
	draw_line(Vector2(at, 24), Vector2(at, 60), Color.WHITE, 2)
	draw_circle(Vector2(at, 34), 5.5, Color.WHITE)
