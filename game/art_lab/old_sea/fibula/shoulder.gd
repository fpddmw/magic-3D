extends "res://art_lab/old_sea/stride/stride.gd"
## The sample inherits S3 motion, layer controls, foot contacts and key bindings.
## The closer views may track the shoulder. They never drive it.

const Atelier := preload("res://art_lab/old_sea/fibula/atelier.gd")
const SHOP := "../.local/old_sea_characters/dress/fibula/"
const FIT := "Fit05"
const GROUND := "Tint06"
# Title, yaw, pitch, 05 target, vertical span, carrier.
const STUDIES := [
	["正面肩袖", 5.,5., Vector3(.0,1.254,.035),1.08,""],
	["正面全身",0.,4.,Vector3(.0,.898,.0),2.08,""],
	["后发与斜披",173.,4.,Vector3(.0,1.13,-.052),1.36,""],
	["左肩扣",16.,18.,Vector3(.144,1.336,.038),.285,"LeftShoulder"],
	["开袖里口",52.,-8.,Vector3(.251,.938,-.028),.634,"LeftForeArm"],
	["相邻发束",282.,5.,Vector3(-.104,1.355,.087),.693,"Spine2"],
	["低看袖角",106.,-10.,Vector3(.0,.961,.05),1.274,""],
	["背面全身",180.,4.,Vector3(.0,.898,.0),2.08,""],
	["持杖侧",270.,4.,Vector3(.0,1.111,0.),1.395,""],
	["左肩后方",139.,13.,Vector3(.035,1.265,-.08),.984,"Spine2"],
	["仰看扣座",66.,-18.,Vector3(.15,1.343,.033),.237,"LeftShoulder"],
	["发杖交叠",314.,5.,Vector3(-.104,1.355,.087),.693,"Spine2"]
]

var sample:RefCounted
var swatches:OptionButton
var lamp:=3
var finish:="all"
var focus_index:=0
var mounted:=false


func default_bundle() -> String:
	return ProjectSettings.globalize_path("res://").path_join(SHOP+"actors/"+FIT).simplify_path()


func mount(folder:String,left:=false) -> String:
	if not FileAccess.file_exists(folder.path_join("motion.json")):
		return "缺少局部看样包，请从 fibula/View.command 打开"
	var problem:=super(folder,left)
	if problem:return problem
	# Keep the parent motion desk unchanged. Both views share the same
	# sampling rate, also when inspecting clips side by side.
	var view:SubViewport=stages.back().get_viewport()
	if not OS.get_cmdline_user_args().has("--msaa4"):
		view.msaa_3d=Viewport.MSAA_2X
	if left:return ""
	var s=stages.front()
	if not s.data.extra.has("fibula"):return "此入口需左肩试穿包"
	var palette:=folder.get_base_dir().get_base_dir().path_join("palettes/"+GROUND)
	var args:=OS.get_cmdline_user_args()
	var at:=args.find("--palette")
	if at>=0 and at+1<args.size():palette=args[at+1]
	sample=Atelier.new()
	return sample.attach(s,palette)


func _ready() -> void:
	super()
	if not loaded:return
	theme.default_font_size=17
	var bar:HBoxContainer=ui.get_child(1)
	var heading:HBoxContainer=ui.get_child(0)
	heading.add_theme_constant_override("separation",7)
	bar.add_theme_constant_override("separation",6)
	top.text="旧海   /   左肩"
	get_window().title="旧海之下     ·     女法师     /     左肩与开袖"
	shot.clear()
	for view in STUDIES:shot.add_item(view[0])
	swatches=menu(bar,Atelier.SAMPLES.values(),sample_at)
	bar.move_child(swatches,1)
	swatches.tooltip_text="M 看素面    X 撤金线与日轮    L 换光"
	for k in [KEY_K,KEY_J,KEY_N]:buttons[k].hide()
	parts.id_pressed.connect(_reapply_layers)
	for i in stages.size():
		stages[i].source_name="肩部看样" if not i else "S3 运动白模"
	mounted=true
	apply_sample()
	preset(0)
	update_view()


func _reapply_layers(_id:int) -> void:
	# A manual visibility change is combined with the current swatch, even
	# after reopening a hidden group. Never hide the collision supports.
	sample.preview=""
	apply_sample()


func update_view() -> void:
	super()
	if not mounted:return
	hint.text=("W 走   Shift 慢跑   Ctrl 快跑   A D 转弯   F 提杖   V 连看   " if driver_mode
			else "↑↓ 换片   → 逐帧   回车试走   ")
	hint.text+="空格暂停   X 撤饰   L 换光   左拖转看   Tab 净画面"
	hint.tooltip_text="右键平移　滚轮缩放　1–8 换机位　Q、E 回身　S 收步　M 素面　T 调速"


func sample_at(index:int) -> void:
	finish=Atelier.SAMPLES.keys()[index]
	apply_sample()


func apply_sample() -> void:
	sample.show_sample(lamp,finish,grid)
	if stages.size()>1:
		Atelier.lamps(stages[1],lamp,finish=="pieces",grid)
	# Local subtraction and the user's garment switches are cumulative.
	for i in parts.item_count:
		var k:String=parts.get_item_metadata(i)
		if not parts.is_item_checked(i):stages[0].part(k,false)
	swatches.select(Atelier.SAMPLES.keys().find(finish))
	refresh()


func stack(at:int) -> void:
	super(at)
	if mounted:
		sample.preview=""
		apply_sample()


func switch(key:int) -> void:
	if mounted and key in [KEY_M,KEY_X]:
		var variant:="clay" if key==KEY_M else "plain"
		finish="all" if finish==variant else variant
		apply_sample()
		return
	super(key)


func refresh() -> void:
	super()
	if not mounted:return
	buttons[KEY_M].text="M  还原" if finish=="clay" else "M  素面"
	light_btn.text="L  "+Atelier.LIGHTS[lamp]


func set_light(index:int) -> void:
	if not mounted:
		super(index)
		return
	apply_sample()


func light() -> void:
	lamp=(lamp+1)%Atelier.LIGHTS.size()
	apply_sample()


func preset(i:int) -> void:
	if not mounted:
		super(i)
		return
	focus_index=clampi(i,0,STUDIES.size()-1)
	var p:Array=STUDIES[focus_index]
	shot.select(focus_index)
	orbit=deg_to_rad(p[1])
	tilt=deg_to_rad(p[2])
	distance=5.
	lens=rad_to_deg(2.*atan(p[4]*.1))
	pan=Vector3.ZERO
	if round_view:spin()
	cameras()


func cameras() -> void:
	if not mounted:
		super()
		return
	var study:Array=STUDIES[focus_index]
	for i in stages.size():
		if i and not paired:continue
		var s=stages[i]
		var yaw:float=s.pose("Root").basis.get_euler().y
		var target:Vector3=study[3]
		var joint:String=study[5]
		if joint.is_empty():
			target=s.pivot+Basis(Vector3.UP,yaw)*target
		else:
			var cloth=s.wardrobe.surfaces["fabric.E1"]
			target=s.pose(joint)*cloth.fit_joints[joint]*target
		s.camera_at(target+pan,orbit+(yaw if relative_angle else 0.),tilt,distance,lens,ortho)
		s.eye.near=maxf(.01,distance-2.2-pan.length())
		s.eye.far=distance+2.2+pan.length()


func _unhandled_input(event:InputEvent) -> void:
	if mounted and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_X:
			switch(KEY_X)
			return
		if event.keycode==KEY_8:
			preset(7)
			return
	super(event)

