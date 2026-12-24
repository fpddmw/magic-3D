extends Node3D

const Cabinet := preload("res://art_lab/old_sea/motion/finishing/cabinet.gd")
var desk := Cabinet.new()
var lit := 0
var level := 0
var mode := 0
var selected := 0
var yaw := 0.
var pitch := 0.
var span := .1
var zoom := 1.
var delta := Vector2.ZERO
var spin := false
var solo := false
var bc := true
var active := false
@onready var info:Label=$Guide/Card/Info

func _ready() -> void:
	for panel in [$Guide/Card,$Guide/Foot]:
		var card:=StyleBoxFlat.new()
		card.bg_color=Color("162729e6")
		card.set_corner_radius_all(6)
		card.set_content_margin_all(12)
		panel.add_theme_stylebox_override("panel",card)
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		info.text="请从工作台打开一个已发布的工艺样"
		return
	var message := desk.start($Room,args[0])
	if message!="":
		info.text=message
		return
	active=true
	get_viewport().msaa_3d=Viewport.MSAA_4X
	get_viewport().screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	get_viewport().size_changed.connect(frame)
	frame()
	show_look()

func frame() -> void:
	var rect:=get_viewport().get_visible_rect().size
	span=maxf(desk.bound.y,desk.bound.x*rect.y/rect.x)*1.32
	compose()

func compose() -> void:
	desk.orbit(yaw,pitch,span*zoom,delta)

func show_look() -> void:
	var part:Dictionary=desk.source.parts[selected]
	var message:=desk.set_look(desk.LODS[level],mode,part.id if solo else "",bc)
	if message!="":
		info.text=message
		active=false
		return
	desk.light(lit)
	var ink:String=desk.substitutions.get(part.id,part.material)
	info.text="  %s    /    %s    ·    %s    ·    %s    ·    %s  \n  %s    %s   %s"%[
		desk.source.title,desk.LABELS[level],desk.MODES[mode],desk.Lamps.LABELS[lit],
		"BC7" if desk.compressed else "PNG",part.id,desk.source.materials[ink].label,
		"隐藏" if desk.hidden.has(part.id) else ("独看" if solo else "")]

func _unhandled_input(event:InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
		return
	if not active:return
	if event is InputEventMouseMotion:
		if event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			spin=false
			yaw-=event.relative.x*.006
			pitch=clampf(pitch+event.relative.y*.006,-1.38,1.38)
		if event.button_mask&(MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE):
			delta+=Vector2(-event.relative.x,event.relative.y)*span*zoom/get_viewport().get_visible_rect().size.y
		compose()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:zoom=maxf(zoom/1.14,.046)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:zoom=minf(zoom*1.14,5.)
		compose()
	if not event is InputEventKey or not event.pressed or event.echo:return
	var entry:Dictionary=desk.source.parts[selected]
	match event.keycode:
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8:mode=event.keycode-KEY_1
		KEY_L:lit=(lit+1)%desk.Lamps.LABELS.size()
		KEY_Q:level=(level+1)%desk.LODS.size()
		KEY_C:bc=not bc
		KEY_TAB:selected=posmod(selected+(-1 if event.shift_pressed else 1),desk.source.parts.size())
		KEY_M:
			var keys:Array=desk.source.materials.keys()
			var k=desk.substitutions.get(entry.id,entry.material)
			desk.substitutions[entry.id]=keys[(keys.find(k)+1)%keys.size()]
		KEY_X:
			if desk.hidden.has(entry.id):desk.hidden.erase(entry.id)
			else:desk.hidden[entry.id]=true
		KEY_I:
			solo=not solo
			desk.hidden.erase(entry.id)
			mode=0
		KEY_H:$Guide.visible=not $Guide.visible
		KEY_SPACE:spin=not spin
		KEY_R:
			desk.hidden.clear()
			desk.substitutions.clear()
			delta=Vector2.ZERO
			yaw=0.
			pitch=0.
			zoom=1.
			spin=false
			solo=false
			mode=0
			level=0
			lit=0
			bc=true
			selected=0
			compose()
		_:return
	show_look()

func _process(dt:float) -> void:
	if active and spin:
		yaw+=.43*dt
		compose()
