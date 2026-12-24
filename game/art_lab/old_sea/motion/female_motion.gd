extends "res://art_lab/old_sea/motion/desk.gd"
## Uses the same room, camera, timeline and imported takes as the workbench.
const Walker := preload("res://art_lab/old_sea/motion/whitebody_walk.gd")
const Gaits := preload("res://art_lab/old_sea/motion/gait_walk.gd")
const BUNDLE := "res://art_lab/old_sea/motion/gaits"
const M04 := "res://art_lab/old_sea/motion/mage"
var review_button: Button
var pressing := false
var illustrated := false
var last_take := ""
var last_clock := -1.0
var was_driving := false


func default_bundle() -> String:
	return ProjectSettings.globalize_path(M04 if OS.get_cmdline_user_args().has("--m04") else BUNDLE)


func _ready() -> void:
	super()
	if not loaded:
		return
	get_window().title = "旧海之下    /    女法师    ·    人体步态"
	set_light(4)
	var opts := OS.get_cmdline_user_args()
	if not driver or not driver.is_ready:
		message("此入口需要女法师 M04 或完整走跑动作。")
		return
	if driver is Gaits and not comparison.is_empty():
		for s in stages:
			s.source_name = str(s.data.title).trim_prefix("女法师 · ")
		if opts.has("--compare-r08"):
			# Same take for the two bodies. Begin at 05 with both the staff and far arm visible.
			top.text = "女法师 · M10"
			stages[0].source_name = "R09"
			stages[1].source_name = "R08"
			for tag in tags:
				tag.add_theme_font_size_override("font_size", 15)
			choose(Walker.REST - 1)
			preset(1)
			shot.select(-1)
			shot.text = "斜前"
			orbit = deg_to_rad(49.0)
			distance = 6.5
		elif comparison.get_file() == "mage":
			# The original twelve takes stop at A12. Open on a shared walking cycle.
			stages[1].source_name = "M04"
			choose(Walker.WALK - 1)
			paired = true
			preset(2)
	if stages[0].hair:
		top.text = "女法师 · 长发"
		for tag in tags:
			tag.add_theme_font_size_override("font_size", 15)
		choose(Walker.REST - 1)
		if opts.has("--clips"):
			shot.select(-1)
			shot.text = "后发"
			orbit = deg_to_rad(149.0)
			tilt = deg_to_rad(5.0)
			distance = 4.65
			elevation = 1.32
			lens = 12.5
	if stages[0].wardrobe:
		get_window().title = str(stages[0].data.title)
		top.text = "女法师 · 月桂杖" if stages[0].posture else "女法师 · 试衣"
		preset(1 if opts.has("--clips") else 2)
		if stages[0].palette:
			if grid:scale_grid()
			orbit=deg_to_rad(22.0)
			distance=6.28
			elevation=.85
			tilt=deg_to_rad(4.0)
	if not opts.has("--clips") and comparison.is_empty():
		if not driver_mode:
			toggle_drive()
		if not opts.has("--manual"):
			_run_review()
	update_view()


func wake_driver(line: HBoxContainer) -> void:
	driver = Gaits.new(stages[0]) if stages[0].data.clips.size() > 12 else Walker.new(stages[0])
	drive_btn = button(line, "亲手试走", toggle_drive)
	review_button = button(line, "连看一遍", _run_review)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	top.text = str(stages[0].data.title) if driver is Gaits else "女法师  ·  M04"
	illustrated = true


func choose(index: int) -> void:
	# Never keep a walking reference on screen next to an unrelated running clip.
	if stages.size() == 2 and not stages[1].take_map.has(take.get_item_text(index)):
		paired = false
	super(index)


func compare() -> void:
	if stages.size() == 2 and stages[1].take_map.has(stages[0].current_name):
		super()


func _run_review() -> void:
	pressing = false
	if not driver_mode:
		toggle_drive()
	driver.toggle_review()
	playing = true
	update_view()


func toggle_drive() -> void:
	pressing = false
	if driver_mode:
		var s = stages[0]
		var at: float = s.sample_time
		var id: int = s.take_map.keys().find(s.current_name)
		take.select(id)
		super()
		clock = at
		playing = false
	else:
		super()
	update_view()


func update_view() -> void:
	super()
	if not illustrated or not loaded:
		return
	if stages.size() == 2:
		ref_btn.disabled = not stages[1].take_map.has(stages[0].current_name)
	place_btn.visible = not driver_mode
	marks.visible = not driver_mode
	if driver_mode:
		var s = stages[0]
		var running: bool = driver.review != Walker.Review.OFF or driver.pending_review
		review_button.text = "停止连看" if running else "连看一遍"
		take.select(s.take_map.keys().find(s.current_name))
		if driver is Gaits:
			hint.text = "W 走   +Shift 慢跑   +Ctrl 快跑   A D 转弯   Q E 折返   F 提落杖   V 连看   空格暂停   拖动绕看"
		else:
			hint.text = "W 走   Shift+W 左起   A D 转身   Q E 回身   F 提落杖   V 连看   空格暂停   拖动绕看   Tab 净画面"
	else:
		review_button.text = "连看一遍"
		drive_btn.text = "亲手试走"
		hint.text = "↑ ↓ 换片    ← → 逐帧    空格播放    T 调速    回车试走    鼠标拖动绕看    Tab 净画面"
	var hair = stages[0].hair
	if hair:
		var state := "随动开" if hair.enabled else "随动关"
		var air := "关" if hair.air_velocity.is_zero_approx() else "开"
		hint.text = "H 发梢%s   J 侧风%s   " % [state, air]
		if driver_mode:
			hint.text += "W 走  Shift 慢跑  Ctrl 快跑  A D 转弯  Q E 回身  空格暂停  拖动绕看"
		else:
			hint.text += "↑ ↓ 换片   ← → 逐帧   空格播放   回车试走   拖动绕看"
	if stages[0].wardrobe:
		hint.text += "    B 布摆    N 避让    Y 衣风"


func move(n: int) -> void:
	var before := clock
	super(n)
	if not loaded or n != 1 or not stages[0].hair:
		return
	var s = stages[0]
	if driver_mode or clock > before:
		s.hair.advance(s, 1.0 / s.fps)
		last_clock = clock
		last_take = s.current_name
		was_driving = driver_mode


func _process(delta: float) -> void:
	super(delta)
	if not loaded or not stages[0].hair:
		return
	var s = stages[0]
	# Preserve inertia between takes in a continuous walk. A manual seek
	# has no history, so re-fit to the sampled pose instead of simulating a jump.
	var seek: bool = driver_mode != was_driving
	if not driver_mode:
		seek = seek or s.current_name != last_take
		seek = seek or (not playing and not is_equal_approx(clock, last_clock))
	if playing or seek or not s.hair.started:
		s.hair.advance(s, minf(delta, 0.10) * rate if playing else 0.0, seek)
	last_clock = clock
	last_take = s.current_name
	was_driving = driver_mode


func _unhandled_input(event: InputEvent) -> void:
	if loaded and event is InputEventKey and not event.echo:
		if event.pressed and driver_mode and stages[0].posture and event.keycode==KEY_P:
			stages[0].posture.set_free(not stages[0].posture.released)
			playing=true
			return
		if event.pressed and stages[0].palette and event.keycode==KEY_M:
			stages[0].palette.toggle()
			return
		if event.pressed and stages[0].posture and event.keycode==KEY_U:
			stages[0].posture.active = not stages[0].posture.active
			return
		if event.pressed and stages[0].hair and event.keycode in [KEY_H, KEY_J]:
			var hair = stages[0].hair
			if event.keycode == KEY_H:
				hair.enabled = not hair.enabled
				hair.started = false
			else:
				hair.air_velocity = Vector3(3.0, 0, 0) if hair.air_velocity.is_zero_approx() else Vector3.ZERO
			update_view()
			return
		if event.pressed and event.keycode == KEY_V:
			_run_review()
			return
		if driver_mode and driver is Gaits and pressing and event.keycode in [KEY_SHIFT, KEY_CTRL]:
			driver.set_speed(event.pressed if event.keycode == KEY_SHIFT else event.shift_pressed,
					event.pressed if event.keycode == KEY_CTRL else event.ctrl_pressed)
			return
		if driver_mode and event.keycode == KEY_W:
			if not event.pressed and not pressing:
				return
			pressing = event.pressed
			if driver is Gaits:
				driver.set_speed(event.shift_pressed, event.ctrl_pressed)
			driver.walk(pressing, event.alt_pressed if driver is Gaits else event.shift_pressed)
			if pressing:
				playing = true
			update_view()
			return
		if driver_mode and event.pressed and event.keycode in [KEY_A, KEY_D, KEY_Q, KEY_E, KEY_S, KEY_F]:
			if event.keycode in [KEY_S, KEY_F]:
				pressing = false
			playing = true
	super(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and pressing and driver_mode and driver:
		pressing = false
		driver.walk(false)
