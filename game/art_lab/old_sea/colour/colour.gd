extends "res://art_lab/old_sea/refit/refit.gd"
## Look selection is orthogonal to the inherited garment switches, clock and air controls.
const ColourStudy := preload("res://art_lab/old_sea/colour/selection.gd")
const RigLights := preload("res://art_lab/old_sea/motion/finishing/lamps.gd")
const KEYS := { KEY_X:"legacy", KEY_M:"clay", KEY_9:"mask", KEY_0:"base" }
var study := ColourStudy.new()
var ready_to_tint := false
var edition := ""
var view_mode := "lit"
var study_light := 0
var choices := []
var aperture: Control


func mount(folder: String, left := false) -> String:
	if left: return "请直接用 X 在同一帧对照原版。"
	var problem := super(folder, left)
	if not problem.is_empty(): return problem
	return study.attach(stages.front(), folder, sample)


func _ready() -> void:
	super()
	if not mounted: return
	get_window().title = "旧海之下   ·   女法师   /   全身配色   4.1.2"
	top.text = "旧海   /   试色"
	stages[0].source_name = "Refit21"
	edition = study.book.active
	swatches.clear()
	for id: String in study.book.editions:
		choices.append(id)
		swatches.add_item(study.cloth.labels[id])
	for key: String in study.book.views:
		if key == "lit": continue
		choices.append(key)
		swatches.add_item(study.book.views[key])
	swatches.tooltip_text = "[ ] 换色稿    X 原版    M 白模    9 分区    0 无灯    再按一次返回"
	# Keep one multisampled target when the bars hide or return. Only its visible
	# rectangle changes. Reallocating it on Tab kept two buffers alive for a frame.
	aperture = Control.new()
	aperture.clip_contents = true
	aperture.mouse_filter = MOUSE_FILTER_IGNORE
	aperture.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(aperture)
	containers[0].reparent(aperture, false)
	aperture.resized.connect(_place_frame)
	ready_to_tint = true
	preset(1)
	apply_sample()
	update_view()


func sample_at(index: int) -> void:
	if not ready_to_tint:
		super(index)
		return
	var value: String = choices[index]
	if study.book.editions.has(value):
		edition = value
		view_mode = "lit"
	else:
		view_mode = value
	apply_sample()


func apply_sample() -> void:
	if not ready_to_tint:
		super()
		return
	study.chosen = "" # An inherited per-layer switch can change a surface independently.
	study.show(edition, view_mode, study_light, grid)
	for i in parts.item_count:
		if not parts.is_item_checked(i):
			stages[0].part(parts.get_item_metadata(i), false)
	swatches.select(choices.find(edition if view_mode == "lit" else view_mode))
	refresh()


func switch(key: int) -> void:
	if ready_to_tint and KEYS.has(key):
		view_mode = "lit" if view_mode == KEYS[key] else KEYS[key]
		apply_sample()
		return
	super(key)


func light() -> void:
	if not ready_to_tint:
		super()
		return
	study_light = (study_light + 1) % RigLights.LABELS.size()
	apply_sample()


func refresh() -> void:
	super()
	if not ready_to_tint: return
	buttons[KEY_M].text = ("M  色稿 " + edition) if view_mode == "clay" else "M  白模"
	buttons[KEY_M].add_theme_color_override("font_color", WATER if view_mode == "clay" else QUIET)
	light_btn.text = "L  " + RigLights.LABELS[study_light]
	light_btn.disabled = view_mode in ["base","mask"]


func update_view() -> void:
	super()
	if not ready_to_tint: return
	place_tags()
	hint.text = ("W 走  Shift 慢跑  Ctrl 快跑  F 提杖  V 连看    " if driver_mode
			else "↑↓ 换片   → 逐帧   回车试走    ")
	hint.text += "X 原版   9 分区   0 无灯   [ ] 换色   空格暂停   左拖旋转   Tab 净画面"
	hint.tooltip_text = "1–8 机位    A D 转弯    Q E 回身    S 停    右拖平移    滚轮缩放    T 调速    Shift + J 反向风"
	if not stages[0].wardrobe.contacts: hint.text = "层间接触已关    " + hint.text


func _place_frame() -> void:
	if not ready_to_tint or aperture.size.y <= 0: return
	containers[0].size = get_viewport_rect().size
	containers[0].position = ((aperture.size - containers[0].size) * 0.5).round()
	place_tags()
	cameras()


func place_tags() -> void:
	if not ready_to_tint:
		super()
		return
	tags_box[0].position = aperture.global_position + Vector2(20, 18)


func cameras() -> void:
	super()
	if not ready_to_tint or aperture.size.y <= 0: return
	var ratio := containers[0].size.y / aperture.size.y
	var eye: Camera3D = stages[0].eye
	if ortho:
		eye.size *= ratio
	else:
		eye.fov = rad_to_deg(2.0 * atan(ratio * tan(deg_to_rad(eye.fov) * 0.5)))


func _unhandled_input(event: InputEvent) -> void:
	if ready_to_tint and event is InputEventKey and event.pressed and not event.echo:
		if KEYS.has(event.keycode):
			switch(event.keycode)
			return
		if event.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
			var step := 1 if event.keycode == KEY_BRACKETRIGHT else -1
			sample_at(posmod(choices.find(edition) + step, study.book.editions.size()))
			return
		if event.keycode == KEY_L and light_btn.disabled: return
	super(event)
