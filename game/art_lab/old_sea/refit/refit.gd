extends "res://art_lab/old_sea/fibula/shoulder.gd"
## An additional fitting in the live motion desk. Inspection switches
## change visibility or boundary conditions only. No pose correction.
const AirBench := preload("res://art_lab/old_sea/motion/dynamics/airbench.gd")
const ROOM_PATH := "../.local/old_sea_characters/dress/refit/"
const EDITION := "Refit21"
var air := AirBench.new()
var active_room := false


func default_bundle() -> String:
	return ProjectSettings.globalize_path("res://").path_join(ROOM_PATH+"actors/"+EDITION).simplify_path()


func mount(folder: String, left := false) -> String:
	var error := super(folder,left)
	if error: return error
	if not stages.back().data.extra.has("dynamics"):
		return "此试衣间需要工作台发布的动态试穿包"
	return ""


func _ready() -> void:
	super()
	if not mounted: return
	active_room=true
	get_window().title="旧海之下    ·    衣发试穿"
	top.text="旧海   /   试穿"
	var bar: HBoxContainer=ui.get_child(1)
	buttons[KEY_Y]=button(bar,"",switch.bind(KEY_Y))
	bar.move_child(buttons[KEY_Y],3)
	buttons[KEY_Y].tooltip_text="均匀气流沿世界 X 轴。依次切换正向、反向、无风。"
	buttons[KEY_J].show()
	buttons[KEY_J].tooltip_text="局部气流扫过当前站位。Shift + J 从另一边吹来。与持续风叠加。"
	buttons[KEY_K].show()
	buttons[KEY_K].tooltip_text="关空气后，运动中也没有风阻。重力、惯性、接触仍在。"
	buttons[KEY_B].tooltip_text="切换动态布面和原始绑定。后台继续求解。逐片显隐请用左上菜单。"
	buttons[KEY_H].tooltip_text="切换动态发束和原始绑定。后台继续求解。"
	theme.default_font_size=16
	for s in stages: air.supply(s.wardrobe)
	preset(1)
	orbit=deg_to_rad(29.0)
	shot.select(-1)
	shot.text="斜前全身"
	refresh()
	update_view()
	if DisplayServer.get_name() != "headless":
		_open_viewports()


func _open_viewports() -> void:
	# Let the temporary GLB and texture upload buffers retire before the
	# first multisampled full-size draw. No motion elapses behind the UI.
	set_process(false)
	for container in containers: container.hide()
	var notice := Label.new()
	notice.text = "正在装配衣料与发束…"
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(notice)
	notice.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for _frame in 2: await RenderingServer.frame_post_draw
	notice.queue_free()
	for container in containers: container.show()
	set_process(true)


func refresh() -> void:
	super()
	if not active_room: return
	var w=stages[0].wardrobe
	var direction: String=("+X" if air.velocity.x>0. else "−X")
	var force: String="静风" if air.velocity.is_zero_approx() else "%s  %.1f m/s" % [direction,air.velocity.length()]
	buttons[KEY_Y].text="Y  "+force
	buttons[KEY_J].text="J  一阵风"
	buttons[KEY_K].text="K  空气"+("开" if air.density>0. else "关")
	buttons[KEY_K].disabled=false
	buttons[KEY_K].add_theme_color_override("font_color",WATER if air.density>0. else QUIET)
	buttons[KEY_B].text="B  动布"+("开" if w.enabled else "关")
	for key in [KEY_J,KEY_Y]:
		buttons[key].disabled=air.density<=0.
		buttons[key].add_theme_color_override("font_color",GOLD)


func update_view() -> void:
	super()
	if not active_room: return
	hint.text=("W 行走  Shift 慢跑  Ctrl 快跑  A D 转弯  F 提杖  V 连看   " if driver_mode
			else "↑↓ 换片   → 逐帧   回车试走   ")
	hint.text+="空格暂停   左拖旋转   滚轮缩放   Tab 净画面"
	hint.tooltip_text="1–8 换机位   Q E 回身   S 收步   右拖平移   T 调速   X 撤饰   M 素面   N 层间接触   Shift + N 重新落布"
	if not stages[0].wardrobe.contacts: hint.text="层间接触已关    "+hint.text


func switch(key: int) -> void:
	if not active_room or key not in [KEY_Y,KEY_J,KEY_K,KEY_N,KEY_B,KEY_H]:
		super(key)
		return
	match key:
		KEY_Y: air.cycle()
		KEY_J: air.gust(stages[0].pivot,Input.is_key_pressed(KEY_SHIFT))
		KEY_K: air.density=0.0 if air.density>0.0 else 1.225
	for s in stages:
		var w=s.wardrobe
		air.supply(w)
		match key:
			KEY_B: w.enabled=not w.enabled
			KEY_H:
				for bundle_view in w.guides: bundle_view.enabled=not bundle_view.enabled
			KEY_N: w.contacts=not w.contacts
		w.advance(s,0.0)
	refresh()
	update_view()


func samples_per_frame() -> int:
	return maxi(1,ceili(60.0/stages[0].fps))


func step_forward() -> void:
	if active_room:
		air.advance(movement_interval())
	super()


func _process(delta: float) -> void:
	if active_room and playing and not driver_mode:
		air.advance(minf(delta,.10)*rate)
	super(delta)


func _unhandled_input(event: InputEvent) -> void:
	if active_room and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_N and event.shift_pressed:
			reset_motion()
			return
		if event.keycode in [KEY_Y,KEY_J,KEY_N]:
			if event.keycode==KEY_N or air.density>0.: switch(event.keycode)
			return
	super(event)
