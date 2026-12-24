extends "res://art_lab/old_sea/refit/refit.gd"
## Sculpt inspection inherits the motion clock and the D7 air bench.
## Changing camera, light, clothing or inlay only changes inspection state.

const FOLIO := "../.local/old_sea_characters/dress/sculpt/actors/S89"
const Finish := preload("res://art_lab/old_sea/sculpt/finish.gd")
const RigLights := preload("res://art_lab/old_sea/motion/finishing/lamps.gd")
const LOOKS := {"lit":"05  整装", "clay":"白泥", "mask":"衣片分区", "base":"固有色"}
const SOFT := {"attached.H1":"日轮扣", "attached.JL":"左耳单珠", "attached.JR":"右耳单珠",
	"attached.A2":"右靴及底", "attached.A3":"左靴及底", "attached.A1":"里衫"}
const FOCUS := [
	["斜前全身",31.,6.,Vector3(0.,.88,0.),2.15,""],
	["正面全身",0.,3.,Vector3(0.,.896,0.),1.94,""],
	["持杖侧",270.,3.,Vector3(0.,.867,0.),2.23,""],
	["正后全身",180.,4.,Vector3(0.,.88,0.),2.13,""],
	["腰与反襟",31.,6.,Vector3(0.,.891,0.),.823,""],
	["低看后跟",142.,-11.,Vector3(0.,.56,0.),1.42,""],
	["日轮与开袖",26.,14.,Vector3(.15,1.344,.033),.266,"LeftShoulder"],
	["侧辫与单珠",71.,5.,Vector3(0.,.045,0.),.401,"Head"],
	["短靴",12.,11.,Vector3(0.,.136,0.),.436,""],
	["肩后松发",148.,6.,Vector3(.022,1.225,-.074),1.145,"Spine2"],
	["斜后全身",151.,5.,Vector3(0.,.87,0.),2.16,""],
	["右鬓与单珠",-69.,5.,Vector3(-.068,.048,.009),.196,"Head"],
	["左耳与单珠",58.,5.,Vector3(.068,.048,.009),.196,"Head"],
	["左靴蹬地",150.,-24.,Vector3.ZERO,.496,"LeftFoot"],
	["肩后低角度",105.,-12.,Vector3(.175,1.286,-.049),.486,"LeftShoulder"],
	["半身与杖",28.,4.,Vector3(0.,1.218,.024),1.118,"Spine2"],
]
const JOINT_OFFSETS := ["Head","LeftFoot"]
var bound := false
var study_mode := "lit"
var bare := false
var bare_button: Button
var opening: Control


func default_bundle() -> String:
	return ProjectSettings.globalize_path("res://").path_join(FOLIO).simplify_path()


func mount(folder:String,left:=false) -> String:
	if left:return "高模检视使用一副可操作的试衣架。并排对照在同版图册里。"
	# Use the inherited unpainted mount. The older single-shoulder atlas
	# does not describe the new sections of the whole garment.
	var issue:=super(folder,true)
	if not issue.is_empty():return issue
	var s=stages[0]
	var vp:SubViewport=s.get_viewport()
	vp.msaa_3d=Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size=0
	vp.scaling_3d_scale=.91
	if not s.data.extra.has("sculpt"):return "这里需要整身雕刻试穿包。"
	sample=Finish.new()
	issue=sample.attach(s,folder)
	if not issue.is_empty():return issue
	var joins:Dictionary=sample.parents()
	s.outfits.erase("inlay")
	for key in joins:
		s.outfits[joins[key].parent].append(s.pieces[key])
	for k in ["attached.A2","attached.A3"]:
		if s.outfits.has(k+"Bed"):
			s.outfits[k].append_array(s.outfits[k+"Bed"])
			s.outfits.erase(k+"Bed")
	return ""


func _ready() -> void:
	super()
	if not mounted:return
	var s=stages[0]
	s.source_name=s.data.extra.sculpt.edition
	get_window().title="旧海之下    ·    女法师    /    4.1    整身雕刻    "+s.source_name
	top.text="旧海   /   高模"
	shot.clear()
	for view in FOCUS:shot.add_item(view[0])
	swatches.clear()
	for title in LOOKS.values():swatches.add_item(title)
	for i in parts.item_count:
		var piece:String=parts.get_item_metadata(i)
		if SOFT.has(piece):parts.set_item_text(i,SOFT[piece])
	var bar:HBoxContainer=ui.get_child(1)
	bar.add_theme_constant_override("separation",3)
	bare_button=button(bar,"",switch.bind(KEY_X))
	bar.move_child(bare_button,3)
	bare_button.tooltip_text="撤下日轮与两颗单珠，同时把布面上的双线压平。保持肩部缝合和全部受力。"
	swatches.tooltip_text="M 白泥    9 分区    0 固有色    再按一次回到 05"
	shot.tooltip_text="1–8 快选。下拉菜单还有肩背、右耳、靴底等机位。双击复位。"
	tags[0].add_theme_color_override("font_color",WATER)
	# Keep a single render target across Tab toggles. Frame the visible
	# rectangle explicitly so the soles stay on screen with the toolbar up.
	opening=Control.new()
	opening.clip_contents=true
	opening.mouse_filter=Control.MOUSE_FILTER_IGNORE
	opening.size_flags_horizontal=SIZE_EXPAND_FILL
	row.add_child(opening)
	containers[0].reparent(opening,false)
	opening.resized.connect(fit_window)
	bound=true
	lamp=0
	preset(0)
	apply_sample()
	update_view()


func fit_window() -> void:
	if not bound or opening.size.y<=0.:return
	var screen:=get_viewport_rect().size
	var panel:SubViewportContainer=containers[0]
	panel.size=screen
	panel.position=((opening.size-screen)*.5).round()
	place_tags()
	cameras()


func place_tags() -> void:
	if not bound:
		super()
		return
	tags_box[0].position=opening.global_position+Vector2(16.,13.)


func sample_at(index:int) -> void:
	if not bound:return
	study_mode=LOOKS.keys()[index]
	apply_sample()


func _reapply_layers(_id:int) -> void:
	apply_sample()


func stack(index:int) -> void:
	if sample:sample.chosen=""
	super(index)
	apply_sample()


func apply_sample() -> void:
	if not bound:return
	var s=stages[0]
	sample.show("05",study_mode,lamp,grid,bare)
	for i in parts.item_count:
		var k:String=parts.get_item_metadata(i)
		var hidden:bool=bare and k in ["attached.H1","attached.JR","attached.JL"]
		s.part(k,parts.is_item_checked(i) and not hidden)
	s.guide.set_shader_parameter("show_scale",grid)
	swatches.select(LOOKS.keys().find(study_mode))
	cameras()
	refresh()


func switch(key:int) -> void:
	if bound and key in [KEY_M,KEY_X,KEY_0,KEY_9]:
		if key==KEY_X:bare=not bare
		else:
			var target:String={KEY_M:"clay",KEY_0:"base",KEY_9:"mask"}[key]
			study_mode="lit" if study_mode==target else target
		apply_sample()
		return
	super(key)


func set_light(index:int) -> void:
	if not bound:
		super(index)
		return
	apply_sample()


func light() -> void:
	if not bound:return
	lamp=(lamp+1)%RigLights.LABELS.size()
	apply_sample()


func refresh() -> void:
	super()
	if not bound:return
	bare_button.text="X  回装" if bare else "X  撤饰"
	bare_button.add_theme_color_override("font_color",GOLD if bare else QUIET)
	light_btn.text="L  "+RigLights.LABELS[lamp]
	light_btn.disabled=study_mode in ["mask","base"]
	buttons[KEY_M].text="M  试色" if study_mode=="clay" else "M  白泥"
	buttons[KEY_M].add_theme_color_override("font_color",WATER if study_mode=="clay" else QUIET)
	buttons[KEY_N].text="N  接触"+("开" if stages[0].wardrobe.contacts else "关")


func update_view() -> void:
	super()
	if not bound:return
	place_tags()
	hint.text=("W 走  Shift 慢跑  Ctrl 快跑  F 提杖  V 连看    " if driver_mode
			else "↑↓ 选片  → 逐帧  回车试走    ")
	hint.text+="空格暂停   左拖旋转   右拖平移   滚轮缩放   Tab 净画面"
	hint.tooltip_text="A D 转弯   Q E 回身   S 收步   T 调速   Shift + J 反向风   1–8 换机位   9 分区   0 固有色"
	if not stages[0].wardrobe.contacts:hint.text="层间接触已关    "+hint.text


func preset(at:int) -> void:
	if not bound:
		super(at)
		return
	focus_index=clampi(at,0,FOCUS.size()-1)
	var p:Array=FOCUS[focus_index]
	shot.select(focus_index)
	orbit=deg_to_rad(p[1])
	tilt=deg_to_rad(p[2])
	distance=5.
	lens=rad_to_deg(2.*atan(p[4]*.1))
	pan=Vector3.ZERO
	if round_view:spin()
	cameras()


func cameras() -> void:
	if not bound:
		super()
		return
	var s=stages[0]
	var yaw:float=s.pose("Root").basis.get_euler().y
	var p:Array=FOCUS[focus_index]
	var target:Vector3=p[3]
	var joint:String=p[5]
	if joint.is_empty():target=s.pivot+Basis(Vector3.UP,yaw)*target
	elif joint in JOINT_OFFSETS:target=s.pose(joint)*target
	else:target=s.pose(joint)*s.wardrobe.fit_joints[joint]*target
	var ratio:float=containers[0].size.y/opening.size.y if opening.size.y>0. else 1.
	var fov:=rad_to_deg(2.*atan(maxf(1.,ratio)*tan(deg_to_rad(lens)*.5)))
	s.camera_at(target+pan,orbit+(yaw if relative_angle else 0.),tilt,distance,fov,ortho)
	s.eye.near=maxf(.01,distance-2.2-pan.length())
	s.eye.far=distance+2.2+pan.length()
	s.get_node("Floor").visible=study_mode not in ["mask","base"] and s.eye.position.y>0.


func _unhandled_input(event:InputEvent) -> void:
	if bound and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_9,KEY_0,KEY_X,KEY_M]:
			switch(event.keycode)
			return
		if event.keycode>=KEY_1 and event.keycode<=KEY_8:
			preset(event.keycode-KEY_1)
			return
		if event.keycode==KEY_L and light_btn.disabled:return
	super(event)
