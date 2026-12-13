extends Control
## Optional instrument for inspecting one physical section in the side view.
## No interpolation from the rendered texture. All measurements come from the bus.
@export var eye: Camera3D
var _flow: Dictionary = {}
var _pointer := NAN
var _handed_off := false


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind == &"flow_transfer" and packet.has("bin_core_r_m") and not packet.bin_core_r_m.is_empty():
		_flow = packet
		if visible:
			queue_redraw()
	elif kind == &"body_custody" and packet.has("solid_tube"):
		_handed_off = true
		queue_redraw()


func point_at(x: float) -> void:
	_pointer = x
	queue_redraw()


func _text(x: float, y: float, content: String, size_px: int, ink: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x,y), content, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, ink)


func _draw() -> void:
	var pale := Color("e8f6f8")
	var gold := Color("f3d29c")
	var centre := Vector2(85, 85)
	draw_rect(Rect2(0, 0, 416, 170), Color(.024, .064, .103, .89))
	draw_rect(Rect2(0, 0, 416, 170), Color(.84,.73,.53,.54), false, 1.4)
	draw_arc(centre, 65, 0, TAU, 96, gold, 1.2, true)
	if _handed_off or _flow.is_empty() or not _flow.active:
		_text(169, 78, "已交给重力" if _handed_off else "尚无悬水", 24, gold)
		_text(169, 114, "当前没有受约束的水柱", 18, pale)
		return
	var points: Array = _flow.spine_points
	var index := floori(points.size() * .5)
	if is_finite(_pointer):
		var closest := INF
		for j in points.size():
			var distance := absf(eye.unproject_position(points[j]).x - _pointer)
			if distance < closest:
				index = j
				closest = distance
	var here := eye.unproject_position(points[index]) - global_position
	draw_arc(here, 8, 0, TAU, 24, gold, 2.5, true)
	draw_line(here - Vector2(0,13), here - Vector2(0,61), gold, 1.6, true)
	var outer := float(_flow.bin_r_m[index])
	var inner := minf(outer, float(_flow.bin_core_r_m[index]))
	var fill := float(_flow.bin_core_fill[index])
	var speed := float(_flow.bin_speed_m_s[index])
	_text(169, 39, "第 %02d 截面    /    共 %d 段" % [index+1, points.size()], 19, gold)
	if outer <= 0:
		_text(169, 96, "此处没有水或冰", 21, pale)
		return
	var scale_px := minf(60./outer, 178.0)
	draw_circle(centre, outer*scale_px, Color("cfefff"), true, -1, true)
	if inner > 0:
		draw_circle(centre, inner*scale_px, Color("081424").lerp(Color("16789d"),fill), true, -1, true)
		draw_arc(centre, inner*scale_px, 0, TAU, 96, Color("69c8e6"), 1.5, true)
	_text(169, 78, "冰厚       %5.1f cm" % ((outer-inner)*100), 21, pale)
	_text(169, 111, "孔内充水   %3d %%" % roundi(fill*100), 21, pale)
	_text(169, 144, "流速       %5.2f m/s" % speed, 21, pale)
