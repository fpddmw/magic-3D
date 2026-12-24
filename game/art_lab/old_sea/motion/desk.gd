extends Control
## Independent comparison room. No input maps, game entry points or combat clocks changed.
const ROOM := preload("res://art_lab/old_sea/motion/MotionStage.tscn")
const RULER := preload("res://art_lab/old_sea/motion/ruler.gd")
const SLATE := Color("142429")
const INK := Color("e5e7df")
const GOLD := Color("ebce98")
const WATER := Color("9ddbd0")
const QUIET := Color("acbdbd")
const MODES := ["参考光", "白泥", "剪影", "侧光", "雕塑光"]
const SHOTS := ["背面 7m", "正面", "侧面", "右后", "近脚", "俯足", "远景"]
const PRESETS := [
	[180.0, 6.0, 7.0, 0.86, 18.5],
	[0.0, 2.0, 7.0, 0.86, 18.5],
	[-90.0, 3.0, 7.0, 0.86, 18.5],
	[-142.0, 9.0, 5.9, 0.86, 21.0],
	[-75.0, 11.0, 2.5, 0.205, 18.5],
	[180.0, 88.0, 4.0, 0.2, 20.0],
	[150.0, 12.0, 13.0, 0.88, 24.0],
]
var stages: Array = []
var containers: Array[SubViewportContainer] = []
var ui: VBoxContainer
var hud: Control
var row: HBoxContainer
var take: OptionButton
var shot: OptionButton
var marks: OptionButton
var ruler: Control
var play_btn: Button
var rate_btn: Button
var grid_btn: Button
var place_btn: Button
var ref_btn: Button
var light_btn: Button
var look_btn: Button
var top: Label
var meter: Label
var hint: Label
var tags: Array[Label] = []
var tags_box: Array[PanelContainer] = []
var loaded := false
var playing := true
var hidden_hud := false
var frame_step := false
var round_view := false
var grid := true
var ortho := false
var in_place := false
var paired := false
var clock := 0.0
var rate := 1.0
var mode := 0
var sync_at := ""
var orbit := PI
var tilt := 0.0
var distance := 7.0
var lens := 18.5
var elevation := 0.86
var pan := Vector3.ZERO
var bundle := ""
var comparison := ""
var caption := ""
var driver
var driver_mode := false
var drive_btn: Button
var full_view := false


func _ready() -> void:
	var cfg := Theme.new()
	var typeface := SystemFont.new()
	typeface.font_names = PackedStringArray(["PingFang SC", "Source Han Sans SC", "Microsoft YaHei", "Noto Sans CJK SC"])
	cfg.default_font = typeface
	cfg.default_font_size = 20
	theme = cfg
	get_window().title = "旧海之下   ·   动作检视"
	var opts := OS.get_cmdline_user_args()
	for i in range(opts.size() - 1):
		match opts[i]:
			"--bundle": bundle = opts[i + 1]
			"--compare": comparison = opts[i + 1]
	if bundle.is_empty():
		bundle = default_bundle()
	var bg := ColorRect.new()
	bg.color = SLATE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ui = VBoxContainer.new()
	add_child(ui)
	ui.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ui.add_theme_constant_override("separation", 0)
	var head := strip(72)
	top = label(head, "旧海   /   动作", GOLD, 22)
	take = menu(head, [], choose)
	play_btn = button(head, "暂停", pause)
	rate_btn = button(head, "1×", cycle_rate)
	marks = menu(head, [], align_event)
	ref_btn = button(head, "对照", compare)
	space(head)
	shot = menu(head, SHOTS, preset)
	light_btn = button(head, "参考光", light)
	grid_btn = button(head, "地尺", scale_grid)
	look_btn = button(head, "环绕", spin)
	row = HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 2)
	ui.add_child(row)
	var foot := strip(73)
	place_btn = button(foot, "前进", toggle_place)
	button(foot, "前帧", move.bind(-1))
	button(foot, "后帧", move.bind(1))
	ruler = RULER.new()
	ruler.size_flags_horizontal = SIZE_EXPAND_FILL
	ruler.size_flags_vertical = SIZE_SHRINK_CENTER
	ruler.custom_minimum_size = Vector2(100, 62)
	ruler.scrub.connect(scrub)
	foot.add_child(ruler)
	meter = label(foot, "", WATER, 18)
	var help := strip(42)
	hint = label(help, "左拖旋转    右拖平移    滚轮缩放    空格播放    方向键逐帧    Tab 隐藏", QUIET, 17)
	space(help)
	label(help, "左足", WATER, 16)
	label(help, "右足", Color("8eb3dd"), 16)
	label(help, "杖尾", GOLD, 16)
	hud = Control.new()
	hud.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(hud)
	hud.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var error := mount(bundle)
	if not error.is_empty():
		message(error)
		return
	if not comparison.is_empty():
		# Keep the reference on the left and the editable result on the right.
		error = mount(comparison, true)
		if not error.is_empty():
			message(error)
			return
		paired = true
	ref_btn.visible = stages.size() > 1
	var cur = stages[0]
	for name: String in cur.take_map:
		take.add_item(name)
	if not cur.data.extra.get("title","").is_empty():
		top.text = str(cur.data.extra.title)
	var wardrobe := MenuButton.new()
	wardrobe.text = "分层"
	wardrobe.flat = true
	wardrobe.focus_mode = FOCUS_NONE
	head.add_child(wardrobe)
	var list := wardrobe.get_popup()
	for part_name: String in cur.outfits:
		var localized := {"rod":"试杆", "eye":"眉眼", "hair":"发组", "skin":"人体", "attached":"附件"}
		if cur.posture:localized["rod"]="月桂杖"
		if cur.data.extra.has("focus"): localized["skin"] = "底座"
		list.add_check_item(str(localized.get(part_name, part_name.trim_prefix("fabric.").trim_prefix("support."))))
		list.set_item_checked(list.item_count - 1, true)
		list.set_item_metadata(list.item_count - 1, part_name)
	list.hide_on_checkable_item_selection = false
	list.id_pressed.connect(func(id: int):
		var val := not list.is_item_checked(id)
		list.set_item_checked(id, val)
		for s in stages: s.part(list.get_item_metadata(id), val))
	loaded = true
	preset(1 if cur.data.extra.has("focus") else 0)
	choose(cur.take_map.keys().find(cur.data.active))
	update_view()
	wake_driver(head)
	if cur.wardrobe:
		top.text = "制衣 · 试穿"
		if not cur.wardrobe.surfaces.is_empty() and not cur.data.extra.has("required_panels"):
			top.text = "制衣 · 试架"
			place_btn.hide()
			for item in help.get_children().slice(2):
				item.hide()
			if stages.size()==2 and bundle==comparison:
				stages[1].wardrobe.raw=true
				stages[1].wardrobe.advance(stages[1],0.,true)
				stages[1].source_name="原解投影"
				cur.source_name="成形"
		_cloth_hint()
	if opts.has("--drive") and driver:
		toggle_drive()


func default_bundle() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../docs/art_assets/evidence/old_sea/world/workbench/motion/examples/planted").simplify_path()


func wake_driver(_line: HBoxContainer) -> void:
	pass


func message(error: String) -> void:
	var note := label(hud, error, GOLD, 23)
	note.set_anchors_and_offsets_preset(PRESET_CENTER)
	push_error(error)


func strip(height: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 13)
	line.custom_minimum_size.y = height
	ui.add_child(line)
	var pad := Control.new()
	pad.custom_minimum_size.x = 12
	line.add_child(pad)
	return line


func label(parent: Node, text: String, color: Color, px: int) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


func space(parent: Node) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(gap)


func button(parent: Node, text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.flat = true
	btn.focus_mode = FOCUS_NONE
	btn.add_theme_color_override("font_color", INK)
	btn.add_theme_color_override("font_hover_color", GOLD)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func menu(parent: Node, entries: Array, callback: Callable) -> OptionButton:
	var list := OptionButton.new()
	list.focus_mode = FOCUS_NONE
	for title: String in entries:
		list.add_item(title)
	list.item_selected.connect(callback)
	list.flat = true
	parent.add_child(list)
	return list


func mount(folder: String, left := false) -> String:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = MOUSE_FILTER_IGNORE
	container.size_flags_horizontal = SIZE_EXPAND_FILL
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.positional_shadow_atlas_size = 1024
	vp.handle_input_locally = false
	container.add_child(vp)
	row.add_child(container)
	if left:
		row.move_child(container, 0)
	var s := ROOM.instantiate()
	vp.add_child(s)
	s.require_panels = OS.get_cmdline_user_args().has("--require-panels")
	var error: String = s.load_bundle(folder)
	if not error.is_empty():
		return error
	stages.append(s)
	containers.append(container)
	var tagbox := PanelContainer.new()
	tagbox.mouse_filter = MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.058, 0.122, 0.142, 0.83)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.set_corner_radius_all(5)
	tagbox.add_theme_stylebox_override("panel", style)
	hud.add_child(tagbox)
	var caption_tag := label(tagbox, "", GOLD if left else WATER, 18)
	tags.append(caption_tag)
	tags_box.append(tagbox)
	return ""


func choose(index: int) -> void:
	if not loaded: return
	if driver_mode: toggle_drive()
	var key := take.get_item_text(index)
	take.select(index)
	for s in stages:
		s.show_take(key)
	clock = 0
	sync_at = ""
	marks.clear()
	marks.add_item("按时长")
	for e: Dictionary in stages[0].current.events:
		if stages.size() < 2 or stages[1].event_time(e.name) >= 0:
			marks.add_item(e.name)
	marks.select(0)
	pan = Vector3.ZERO
	update_view()


func align_event(i: int) -> void:
	if driver_mode: toggle_drive()
	marks.select(i)
	sync_at = marks.get_item_text(i) if i else ""
	if i:
		clock = stages[0].event_time(sync_at)
		playing = false
	update_view()


func pause() -> void:
	if not driver_mode and not playing and clock >= stages[0].duration(): clock = 0
	playing = not playing
	update_view()


func move(n: int) -> void:
	if not loaded: return
	playing = false
	var s = stages[0]
	if driver_mode and n > 0:
		driver.advance(1.0 / s.fps)
	else:
		if driver_mode: toggle_drive()
		clock = clampf((roundf(clock * s.fps) + n) / s.fps, 0, s.duration())
	update_view()


func scrub(at: float) -> void:
	if driver_mode: toggle_drive()
	playing = false
	clock = roundf(at * (stages[0].current.frames - 1)) / stages[0].fps
	update_view()


func cycle_rate() -> void:
	rate = 0.5 if rate == 1 else (0.25 if rate == 0.5 else 1.0)
	rate_btn.text = str(rate).trim_suffix(".0") + "×"


func toggle_place() -> void:
	if driver_mode: toggle_drive()
	in_place = not in_place
	place_btn.text = "原地" if in_place else "前进"
	update_view()


func compare() -> void:
	if stages.size() < 2: return
	if driver_mode: toggle_drive()
	paired = not paired
	update_view()


func spin() -> void:
	round_view = not round_view
	look_btn.text = "固定" if round_view else "环绕"


func light() -> void:
	set_light((mode + 1) % MODES.size())


func set_light(index: int) -> void:
	mode = index
	light_btn.text = MODES[mode]
	for s in stages: s.lighting(mode, grid)


func scale_grid() -> void:
	grid = not grid
	grid_btn.text = "地尺" if grid else "无尺"
	for s in stages: s.lighting(mode, grid)


func preset(i: int) -> void:
	var p: Array = PRESETS[i]
	shot.select(i)
	orbit = deg_to_rad(p[0])
	tilt = deg_to_rad(p[1])
	distance = p[2]
	elevation = p[3]
	lens = p[4]
	if i in [0,1,2,3] and stages[0].data.extra.has("focus"):
		var extra: Dictionary = stages[0].data.extra
		elevation = extra.focus[2]*.001
		distance = float(extra.size)*.0005/tan(deg_to_rad(lens)*.5)
	pan = Vector3.ZERO
	cameras()


func cameras() -> void:
	if not loaded: return
	for i in stages.size():
		if i and not paired: continue
		var s = stages[i]
		var centre: Vector3 = s.pivot + pan + Vector3.UP * elevation
		if s.data.extra.has("focus"):
			var f: Array = s.data.extra.focus
			centre += Vector3(f[0],0,f[1])*.001
		s.camera_at(centre, orbit, tilt, distance, lens, ortho)


func toggle_drive() -> void:
	if not driver: return
	driver_mode = not driver_mode
	if driver_mode:
		paired = false
		driver.start()
		playing = true
		drive_btn.text = "返回分片"
	else:
		driver.stop()
		drive_btn.text = "亲手试走"
		var selected := take.selected
		choose(selected)
	update_view()


func update_view() -> void:
	if not loaded: return
	var primary = stages[0]
	if stages.size() > 1:
		containers[1].visible = paired
		ref_btn.text = "单看" if paired else "对照"
	if not driver_mode:
		primary.observe(clock, in_place)
		if paired:
			var base = stages[1]
			var offset := 0.0
			if sync_at.is_empty():
				offset = clock * base.duration() / maxf(0.0001, primary.duration())
			else:
				offset = clock - primary.event_time(sync_at) + base.event_time(sync_at)
			base.observe(offset, in_place)
	cameras()
	for i in stages.size():
		tags_box[i].visible = (not i or paired) and not hidden_hud
		if not tags_box[i].visible: continue
		var s = stages[i]
		var prefix := ""
		if paired: prefix = ("父版   " if i else "现版   ") + s.source_name + "    /    "
		var extra := ""
		for item: Dictionary in s.current.contacts:
			if s.frame >= item.start and s.frame <= item.end:
				extra += "    " + code(item.part)
		if i and s.current_name != primary.current_name:
			extra = "    缺此片，同步无效"
		if driver_mode:
			extra = "    " + driver.status()
		tags[i].text = "%s%s    %03d%s" % [prefix, s.current_name, s.frame, extra]
		tags_box[i].position = containers[i].global_position + Vector2(20, 18)
		tags_box[i].reset_size()
	var n: int = primary.current.frames
	var k: int = clampi(primary.frame - 1, 0, n - 1)
	if driver_mode:
		ruler.clip = primary.current
		drive_btn.text = "返回分片"
		meter.text = "%d / %d    " % [k + 1, n]
	else:
		ruler.clip = primary.current
		meter.text = "%03d / %03d    %.2f m    " % [k + 1, n, primary.current.distance[k]]
	ruler.cursor = float(k) / maxi(1, n - 1)
	ruler.queue_redraw()
	play_btn.text = "暂停" if playing else "播放"


func code(key: String) -> String:
	return {"Left.heel":"左跟","Left.ball":"左前掌","Left.toe":"左趾",
			"Right.heel":"右跟","Right.ball":"右前掌","Right.toe":"右趾","rod":"杖尾"}.get(key, key)


func show_ui(yes: bool) -> void:
	hidden_hud = not yes
	for c in ui.get_children():
		if c != row: c.visible = yes
	hud.visible = yes
	update_view()


func _cloth_hint() -> void:
	if stages[0].data.get("extra",{}).has("dynamics"):
		var loom=stages[0].wardrobe
		var release: String="  P 松开一端" if not loom.gates.is_empty() else ""
		hint.text="B 布面%s  N 层间%s  K 空气%s  Y 换风向  %.1f m/s%s   空格暂停" % [
				"开" if loom.enabled else "关","开" if loom.contacts else "关",
				"开" if loom.density>0 else "关",loom.wind.x,release]
		return
	var w = stages[0].wardrobe
	if not w.surfaces.is_empty():
		hint.text = "D 原解%s   J 修形%s   B 随动%s   N 接触%s   Y 风%s   空格暂停  拖动旋转" % [
			"开" if w.raw else "关","开" if w.correctives and not w.raw else "关",
			"开" if w.enabled and not w.raw else "关","开" if w.contacts else "关","关" if w.wind.is_zero_approx() else "开"]
		return
	hint.text = "B 衣片%s   N 避让%s   Y 侧风%s   方向键换片与逐帧   空格暂停   拖动绕看" % [
			"随动" if w.enabled else "固定","开" if w.contacts else "关","关" if w.wind.is_zero_approx() else "开"]


func _process(delta: float) -> void:
	if not loaded: return
	if playing:
		if driver_mode:
			driver.advance(minf(delta, 0.1) * rate)
		else:
			var t: float = stages[0].duration()
			clock += minf(delta, 0.1) * rate
			if clock > t:
				if stages[0].current.loop:
					clock = fmod(clock, maxf(t, 0.0001))
				else:
					clock = t
					playing = false
		update_view()
	for i in stages.size():
		var s = stages[i]
		var w = s.wardrobe
		if not w or (i and not paired):continue
		var jump: bool = w.previous_place != in_place
		if not driver_mode:
			jump = jump or w.last_take != s.current_name or s.sample_time < w.previous_time
			jump = jump or absf(s.sample_time - w.previous_time) > .115
		var seconds: float = minf(delta,.1)*rate if playing else maxf(0.,s.sample_time-w.previous_time)
		w.advance(s,seconds,jump)
		w.previous_place = in_place
	if round_view:
		orbit += delta * 0.43
		cameras()


func _unhandled_input(event: InputEvent) -> void:
	if not loaded: return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if round_view: spin()
			orbit -= event.relative.x * 0.006
			tilt = clampf(tilt + event.relative.y * 0.005, -1.53, 1.56)
			cameras()
		elif event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			var axes: Basis = stages[0].eye.global_basis
			pan += (axes.y * event.relative.y - axes.x * event.relative.x) * distance * 0.00043
			cameras()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance *= 0.89
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance /= 0.89
		elif event.double_click: preset(shot.selected)
		distance = clampf(distance, 0.35, 32.0)
		cameras()
	elif event is InputEventKey and event.pressed and not event.echo:
		if stages[0].data.get("extra",{}).has("dynamics") and event.keycode in [KEY_Y,KEY_P,KEY_K]:
			for s in stages:
				if not s.data.get("extra",{}).has("dynamics"): continue
				var active=s.wardrobe
				match event.keycode:
					KEY_Y:
						active.wind=Vector3(4,0,0) if active.wind.is_zero_approx() else (Vector3(-4,0,0) if active.wind.x>0 else Vector3.ZERO)
					KEY_K: active.density=0.0 if active.density>0 else 1.225
					KEY_P:
						if event.shift_pressed:
							active.gates.fill(1.)
							active.advance(s,0.,true)
						else:
							var gate:int=active.gates.find(1.)
							if gate>=0:active.gates[gate]=0.
			_cloth_hint()
			return
		if stages[0].wardrobe and event.keycode in [KEY_B,KEY_N,KEY_Y,KEY_J,KEY_D] and not (driver_mode and event.keycode==KEY_D):
			for s in stages:
				var w = s.wardrobe
				if not w or (s != stages[0] and bundle==comparison):continue
				match event.keycode:
					KEY_J: w.correctives = not w.correctives
					KEY_D: w.raw = not w.raw
					KEY_B: w.enabled = not w.enabled
					KEY_N: w.contacts = not w.contacts
					KEY_Y: w.wind = Vector3(4,0,0) if w.wind.is_zero_approx() else Vector3.ZERO
				w.advance(s,0.,not s.data.get("extra",{}).has("dynamics"))
			_cloth_hint()
			return
		if driver_mode and driver.command(event.keycode):
			update_view()
			return
		match event.keycode:
			KEY_SPACE:
				if not driver_mode and not playing and clock >= stages[0].duration(): clock = 0
				pause()
			KEY_LEFT: move(-1)
			KEY_RIGHT: move(1)
			KEY_UP: choose(posmod(take.selected - 1, take.item_count))
			KEY_DOWN: choose(posmod(take.selected + 1, take.item_count))
			KEY_R: spin()
			KEY_G: scale_grid()
			KEY_T: cycle_rate()
			KEY_C: compare()
			KEY_I: toggle_place()
			KEY_L: light()
			KEY_TAB: show_ui(hidden_hud)
			KEY_O:
				ortho = not ortho
				cameras()
			KEY_ENTER: toggle_drive()
			KEY_HOME: preset(0)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7: preset(event.keycode - KEY_1)
			KEY_ESCAPE: get_tree().quit()
