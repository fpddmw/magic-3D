extends "res://art_lab/old_sea/motion/female_motion.gd"
## The second fitting is an optional room in the existing motion desk.
## Sample only the original gait clock. The camera has no part in the solve.

const Booth := preload("res://art_lab/old_sea/stride/inspection.gd")
const Fitting := preload("res://art_lab/old_sea/stride/rehearsal.gd")
const LOCAL := "../.local/old_sea_characters/dress/stride/motion/"
const VIEWS := [
	["斜后",155.,6.,.895,2.10], ["正面",0.,4.,.895,2.10],
	["持杖侧",260.,4.,.895,2.10], ["空手侧",95.,3.,.895,2.10],
	["低看后跟",196.,-7.,.49,1.30], ["肩肘",45.,6.,1.197,1.20],
	["腰披",225.,8.,.832,1.44],
]
const GROUPS := ["全身", "去发束", "去发袖", "双襟与内裙", "内裙"]
const HIDDEN := ["", "hair", "hair G1 G2", "hair C3 C4 C5 C6 E1 F1 F2 G1 G2 H1",
		"hair C1 C2 C3 C4 C5 C6 E1 F1 F2 G1 G2 H1"]

var ready_to_wear := false
var coloured := false
var grazing := false
var relative_angle := true
var inertia := true
var buttons := {}
var stack_menu: OptionButton
var parts: PopupMenu
var unspent := 0.0


func default_bundle() -> String:
	var edition := "S1" if OS.get_cmdline_user_args().has("--unshaped") else "S3"
	return ProjectSettings.globalize_path("res://").path_join(LOCAL+"live-"+edition).simplify_path()


func mount(folder: String, left := false) -> String:
	if not FileAccess.file_exists(folder.path_join("motion.json")):
		return "缺少试穿副本。请用 stride/View.command 打开。"
	var error := super(folder,left)
	if not error.is_empty(): return error
	var s = stages.back()
	if not s.data.extra.has("dynamics"):
		error=Fitting.attach(s)
	if not error.is_empty(): return error
	s.outfits.erase("attached")
	for k: String in s.pieces:
		if k.begins_with("attached."): s.outfits[k]=[s.pieces[k]]
	return ""


func _ready() -> void:
	super()
	if not loaded: return
	var s = stages[0]
	top.text="旧海    /    "+str(s.data.extra.sample_05.edition)
	get_window().title="旧海之下    ·    "+str(s.data.title)
	theme.default_font_size=19
	var head: HBoxContainer=ui.get_child(0)
	head.custom_minimum_size.y=58
	head.add_theme_constant_override("separation",9)
	shot.clear()
	for view in VIEWS: shot.add_item(view[0])
	var bar := strip(49)
	ui.move_child(bar,1)
	bar.add_theme_constant_override("separation",10)
	stack_menu=menu(bar,GROUPS,stack)
	stack_menu.tooltip_text="拆开衣层观察。下层承托保持不变。"
	for child in head.get_children():
		if child is MenuButton:
			child.reparent(bar)
			child.text="逐件显隐"
			parts=child.get_popup()
			break
	for i in parts.item_count:
		var k: String=parts.get_item_metadata(i)
		if k.contains("."):
			var item=s.pieces[k]
			parts.set_item_text(i,k.get_slice(".",1)+"    "+str(s.data.parts[str(item.name)].source))
		elif k=="rod": parts.set_item_text(i,"月桂杖")
	for scene in stages: scene.source_name=str(scene.data.extra.sample_05.edition)
	parts.id_pressed.connect(func(_id):
		stack_menu.select(-1)
		stack_menu.text="自选")
	for k in [KEY_M,KEY_B,KEY_K,KEY_N,KEY_H,KEY_J]:
		buttons[k]=button(bar,"",switch.bind(k))
	buttons[KEY_J].tooltip_text="仅切换贴身里衫的姿态修形。原人体、外层布摆和接触保持当前状态。"
	space(bar)
	buttons[KEY_Z]=button(bar,"",switch.bind(KEY_Z))
	buttons[KEY_O]=button(bar,"",switch.bind(KEY_O))
	label(bar,"   ",QUIET,16)
	ortho=true
	grid=false
	ready_to_wear=true
	preset(2)
	set_light(4)
	refresh()
	reset_motion()
	update_view()
	# A paused view must place its labels after the containers are laid out.
	row.resized.connect(place_tags,CONNECT_DEFERRED)
	call_deferred("place_tags")


func place_tags() -> void:
	for i in stages.size():
		tags_box[i].position=containers[i].global_position+Vector2(20.,18.)


func reset_motion() -> void:
	unspent=0.
	for s in stages:
		s.wardrobe.advance(s,0.,true)
		if s.hair: s.hair.advance(s,0.,true)


func toggle_drive() -> void:
	super()
	if ready_to_wear: reset_motion()


func stack(at: int) -> void:
	var out: PackedStringArray=HIDDEN[at].split(" ",false)
	for i in parts.item_count:
		var k: String=parts.get_item_metadata(i)
		var enabled := k.get_slice(".",k.count(".")) not in out
		parts.set_item_checked(i,enabled)
		for s in stages: s.part(k,enabled)
	stack_menu.select(at)


func refresh() -> void:
	if not ready_to_wear: return
	var w=stages[0].wardrobe
	var running: bool=w.enabled
	var hair=stages[0].hair
	for spec in [[KEY_M,"M  分色",coloured],[KEY_B,"B  布摆",running],
			[KEY_K,"K  惯性",inertia],[KEY_N,"N  接触",w.contacts],
			[KEY_H,"H  发梢",hair and hair.enabled],
			[KEY_J,"J  里衫修形",w.correctives],[KEY_Z,"Z  随转",relative_angle],[KEY_O,"O  正交",ortho]]:
		var btn: Button=buttons[spec[0]]
		btn.text=spec[1]+("  开" if spec[2] else "  关")
		btn.add_theme_color_override("font_color",WATER if spec[2] else QUIET)
		btn.disabled=spec[0] in [KEY_K,KEY_N] and not running
	grid_btn.text="有尺" if grid else "无尺"
	light_btn.text="掠射光" if grazing else "棚光"


func switch(key: int) -> void:
	match key:
		KEY_M:
			coloured=not coloured
			set_light(4)
		KEY_B,KEY_K,KEY_N:
			if key==KEY_K: inertia=not inertia
			for s in stages:
				var w=s.wardrobe
				if key==KEY_B: w.enabled=not w.enabled
				if key==KEY_N: w.contacts=not w.contacts
				for part in w.surfaces.values(): part.inertia_enabled=inertia
				w.advance(s,0.,true)
		KEY_J:
			for s in stages:
				s.wardrobe.correctives=not s.wardrobe.correctives
				Fitting.lining_pose(s,s.wardrobe.correctives)
		KEY_H:
			for s in stages:
				if s.hair:
					s.hair.enabled=not s.hair.enabled
					s.hair.advance(s,0.,true)
		KEY_Z:
			# Keep the same view while handing the camera over.
			var yaw: float=stages[0].pose("Root").basis.get_euler().y
			orbit+=yaw if relative_angle else -yaw
			relative_angle=not relative_angle
			cameras()
		KEY_O:
			ortho=not ortho
			cameras()
	refresh()


func preset(i: int) -> void:
	if not ready_to_wear:
		super(i)
		return
	var p: Array=VIEWS[maxi(0,i)]
	shot.select(maxi(0,i))
	orbit=deg_to_rad(p[1])
	tilt=deg_to_rad(p[2])
	elevation=p[3]
	distance=5.
	lens=rad_to_deg(2.*atan(p[4]/10.))
	pan=Vector3.ZERO
	if round_view: spin()
	cameras()


func cameras() -> void:
	if not ready_to_wear:
		super()
		return
	for i in stages.size():
		if i and not paired: continue
		var s=stages[i]
		var centre: Vector3=s.pivot+pan+Vector3.UP*elevation
		var yaw: float=s.pose("Root").basis.get_euler().y if relative_angle else 0.
		s.camera_at(centre,orbit+yaw,tilt,distance,lens,ortho)
		var depth := 1.58+pan.length()+absf(elevation-.895)
		s.eye.near=maxf(.012,distance-depth)
		s.eye.far=distance+depth


func set_light(index: int) -> void:
	if not ready_to_wear:
		super(index)
		return
	for s in stages: Booth.put(s,coloured,grid,grazing)
	refresh()


func light() -> void:
	grazing=not grazing
	set_light(4)


func scale_grid() -> void:
	grid=not grid
	set_light(4)


func update_view() -> void:
	super()
	if not ready_to_wear: return
	hint.text=("W 走   Shift 慢跑   Ctrl 快跑   A D 转弯   Q E 回身   S 收步   F 提落杖   V 连看   " if driver_mode
			else "↑↓ 换片   回车试走   V 连看   拖回时间尺将重新落布   ")
	hint.text+="空格暂停   → 前进一帧   左拖旋转   右拖平移   滚轮缩放   Tab 净画面"


func samples_per_frame() -> int:
	return 1


func movement_interval() -> float:
	return 1.0 / (stages[0].fps * samples_per_frame())


func step_forward() -> void:
	var s=stages[0]
	var h: float=movement_interval()
	driver.advance(h)
	s.wardrobe.advance(s,h)
	if s.hair: s.hair.advance(s,h)
	was_driving=true
	last_clock=clock
	last_take=s.current_name


func move(n: int) -> void:
	if not driver_mode or n<=0:
		var before := clock
		super(n)
		if paired and n==1 and clock>before and stages[1].hair:
			stages[1].hair.advance(stages[1],1./stages[1].fps)
		return
	playing=false
	unspent=0.
	for j in n * samples_per_frame(): step_forward()
	update_view()


func _process(delta: float) -> void:
	if not ready_to_wear or not driver_mode:
		# The shared movement desk advances the editable hair. Its
		# comparison room needs the same time step and seek semantics.
		var reference := ready_to_wear and paired and stages[1].hair!=null
		var seek := false
		if reference:
			seek=was_driving or stages[0].current_name!=last_take
			seek=seek or (not playing and not is_equal_approx(clock,last_clock))
		super(delta)
		if reference:
			var second=stages[1]
			if playing or seek or not second.hair.started:
				second.hair.advance(second,minf(delta,.1)*rate if playing else 0.,seek)
		return
	# Playback and stepping share the same subsamples between source frames,
	# including the instant where a support foot or source action changes.
	if playing:
		unspent+=minf(delta,.10)*rate
		var dt: float=movement_interval()
		while unspent+1.e-7>=dt:
			step_forward()
			unspent-=dt
		update_view()
	if round_view:
		orbit+=delta*.43
		cameras()


func _unhandled_input(event: InputEvent) -> void:
	if ready_to_wear and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_Y or (not driver_mode and event.keycode==KEY_D):
			return
		if event.keycode in buttons:
			if not buttons[event.keycode].disabled: switch(event.keycode)
			return
	super(event)
