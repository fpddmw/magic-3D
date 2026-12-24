extends Control
## Optional inspection overlay. No scene writes, no selection or targeting.
const PEARL := Color("#faf0d9")
const COPPER := Color("#ecc183")
const WATER := Color("#abe1e4")
const PALE := Color("#b6c4cf")
const DARK := Color(.026,.034,.048,.78)
const MODE := ["定点","随身","随朝向","瞄准","附着"]
const NOTES := [
	"移动与视角", "WASD 走动   Shift 跑   回车捕获鼠标   Esc 释放并撤手", "鼠标或方向键转向   Alt 只看   Alt 滚轮调镜距   滚轮调作用距离",
	"两个参照", "Z 固定或解开供给   X 随朝向 / 随身 / 瞄准   Tab 固定或解开作用点", "V 取可见存量深度   Shift V 取表面   T 附着普通刚体   − / + 调开度",
	"按住施力，松开撤手", "左键或 I 出流   右键或 O 牵引火流   E 上方折返   Q 只取已有的火", "F 推风   G 旋风   空格托引物质   B 让物质回旋   J 风示踪",
	"工坊", "F1 长廊   F2 炭火   F3 浅水   F4 凝冰   F5 散岩   F6 横风   F7 涌流   M 采样",
	"1 运动   2 放热   3 焰面   4 实色   C 白模   H 隐藏界面   P 暂停   R 复位"
]
var player: Node
var _font := SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font.font_names = PackedStringArray(["PingFang SC","Noto Sans CJK SC","Microsoft YaHei"])
	_font.font_weight = 520


func _label(x: float, y: float, text: String, pt := 21, color := PEARL, align := false) -> void:
	var uv := Vector2(x,y)
	if align: uv.x -= _font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	draw_string_outline(_font,uv,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,5,Color(.02,.021,.035,.77))
	draw_string(_font,uv,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,color)


func _mark(key: String, scale_ui: float, tone: Color, radius: float) -> void:
	var cam: Camera3D = player.camera
	var point: Vector3 = player.axes[key].pose.origin
	if cam.is_position_behind(point): return
	var pos := cam.unproject_position(point)/scale_ui
	if player.blocked.has(key): tone = Color("#ec8b7c")
	for i in 4:
		var a := i*PI*.5+.18
		var b := (i+1)*PI*.5-.18
		draw_arc(pos,radius,a,b,10,Color(.03,.04,.05,.7),4.,true)
		draw_arc(pos,radius,a,b,10,tone,1.5,true)
	if key=="pivot":
		draw_circle(pos,2.8,DARK)
		draw_circle(pos,1.6,tone)


func _draw() -> void:
	if not player or not player.desk: return
	var scale_ui := minf(size.x/1920.,size.y/1080.)
	if scale_ui<=0.: return
	var extent := size/scale_ui
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*scale_ui)
	var y := extent.y-46.
	var x := extent.x-50.
	if player.error:
		_label(48.,92.,player.error,25,COPPER)
		return
	var desk: Dictionary = player.desk
	_label(50.,62.,"0%d    /    %s"%[player.desk_id+1,desk.name],29,PEARL)
	_label(50.,100.,desk.hint,21,PALE)
	_label(x,60.,"F1 – F7   换场     R   复位     /   按键",21,PALE,true)
	var view := "暂停" if player.paused else ""
	if player.clay: view = "白模"
	if player.front_view: view = "焰面"
	if player.release_view: view = "放热"
	if player.motion_view: view = "运动"
	if view: _label(x,98.,view,22,WATER,true)
	if help_open():
		var top := (extent.y-634.)*.5
		var left := (extent.x-864.)*.5
		draw_rect(Rect2(left,top,864.,634.),Color(.03,.04,.054,.95))
		for i in NOTES.size():
			_label(left+44.,top+56.+i*47.,NOTES[i],24 if i%3==0 else 22,COPPER if i%3==0 else PEARL)
		return
	_mark("focus",scale_ui,COPPER,6.)
	_mark("pivot",scale_ui,WATER,11.)
	_label(50.,y-38.,"供给  %s       作用点  %s    %.1f m       开度  %.0f%%"%
		[MODE[player.source.mode],MODE[player.pointer.mode],player.view.depth,player.intensity*100.],21)
	if player.supply_left>=0.:
		_label(700.,y-38.,"余量  %.0f%%"%(player.supply_left*100.),21,COPPER)
	var key_x := 50.
	var actions := [["LMB","左  供火"],["RMB","右  牵引"],["E","E  折返"],["Q","Q  取火"],["Space","空格  托引"],["B","B  回旋"],["F","F  推风"],["G","G  旋风"]]
	var labels := {"U":"出流","Y":"引导","L":"承托","N":"旋卷"}
	for tool in desk.get("tools",[]):
		for key in tool["keys"].values():
			if labels.has(key): actions.append([key,key+"  "+labels[key]])
	for pair in actions:
		var lit: bool = player._held.has(pair[0])
		_label(key_x,y,pair[1],21,COPPER if lit else PALE)
		if lit: draw_line(Vector2(key_x,y+10.),Vector2(key_x+66.,y+10.),COPPER,2.)
		key_x += 125. if pair[0]=="Space" else 106.
	_label(x,y-38.,"Z  固定供给      Tab  固定作用点      滚轮  远近",20,PALE,true)
	_label(x,y,"Alt  环视      WASD  移动      Esc  释放鼠标" if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED
		else "回车  捕获鼠标      中键拖动  转向      H  隐藏界面",20,PALE,true)
	if player.notice_s>0. or player.blocked:
		var words: String = player.notice if player.notice_s>0. else player.blocked.values()[0]
		var width := _font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		_label((extent.x-width)*.5,y-120.,words,22,COPPER)


func help_open() -> bool:
	return player.help
