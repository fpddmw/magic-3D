extends Control
## North-up field sheet. This overlay only reads the survey and the current pose.

const INK := Color("122731eb")
const PAPER := Color("f5f1e5")
const SOFT := Color("c1d4d5")
const OUT := Color("ffd28d")
const BACK := Color("7ce0dc")
const LOW := Color("f1aba0")
const METER := .52
const LABELS := [
	[-94,690,"S   草坡",14,5],[-220,520,"D   旧码头",-133,6],
	[-194,370,"O   断拱",-109,5],[0,0,"A   岸石",-105,-14],
	[60,-380,"B   宽台",16,6],[72,-580,"F   拱脚",-112,-1],
	[231,-552,"H   回望台",18,14],
]

var map_open := false
var _font := SystemFont.new()
var _lines: Dictionary = {}
var _timer := .0
@onready var player := $"../Walker"
@onready var study := get_parent()


func _ready() -> void:
	_font.font_names = PackedStringArray(["PingFang SC","Noto Sans CJK SC","Microsoft YaHei","Heiti SC"])
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art_lab/old_sea/chart.json"))
	for key in points:
		var route := PackedVector2Array()
		for p in points[key]:
			route.append(Vector2(p[0],p[1])*METER)
		_lines[key] = route


func _process(delta: float) -> void:
	if player.stranded:
		visible = true
		map_open = false
	_timer -= delta
	if visible and _timer <= 0.0:
		queue_redraw()
		_timer = .06


func _text(text: String, at: Vector2, px := 22, tone := PAPER) -> void:
	draw_string(_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tone)


func _draw() -> void:
	if player.stranded:
		draw_rect(Rect2(size*.5-Vector2(309,54),Vector2(618,108)),INK)
		_text("已到深水或跌出场地",size*.5+Vector2(-110,-7),24,OUT)
		_text("按退格键重新从草坡出发      Esc 退出",size*.5+Vector2(-170,27),21)
		return
	if map_open:
		_chart()
		return
	var mode := "白模" if study.clay else "参考光"
	var loc: Vector3 = player.global_position
	var heading := wrapf(-rad_to_deg(player.yaw),0.,360.)
	var direction: String = ["北","东北","东","东南","南","西南","西","西北"][roundi(heading/45.0)%8]
	var status := "   ·   持续前行" if player.cruising else ""
	if not $"../Site/Levels".visible:
		status += "   ·   已隐水面"
	draw_rect(Rect2(38,34,285+_font.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x,80),INK)
	draw_line(Vector2(38,34),Vector2(38,114),OUT,4.)
	_text("旧海之下",Vector2(57,68),24)
	_text("W1   /   "+mode+status,Vector2(183,67),20,OUT)
	_text("%s  %03d°       高程  %+.2f m" % [direction,roundi(heading)%360,loc.y],Vector2(58,98),19,SOFT)
	var help := "WASD  移动     Shift  跑     空格  跳     R  持续前行     拖动或方向键  转镜     F  转身     滚轮  远近     L  切光     V  水位     M  地图     H  隐藏"
	var width := _font.get_string_size(help,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x
	draw_rect(Rect2((size.x-width)*.5-22,size.y-86,width+44,50),INK)
	_text(help,Vector2((size.x-width)*.5,size.y-53),20)
	if loc.y < -.45:
		var warning := "离开浅堤  ·  深水不通行，请原路退回"
		draw_rect(Rect2(size.x*.5-207,size.y-161,414,49),INK)
		_text(warning,Vector2(size.x*.5-174,size.y-129),21,OUT)
	elif absf(loc.x)>752 or absf(loc.z)>730:
		draw_rect(Rect2(size.x*.5-181,size.y-161,362,49),INK)
		_text("已接近实地边界，远景无法落脚",Vector2(size.x*.5-144,size.y-129),21,OUT)


func _pin(p: Vector2) -> void:
	draw_circle(p,7.0,INK,true,-1.0,true)
	draw_circle(p,4.4,PAPER,true,-1.0,true)


func _chart() -> void:
	draw_rect(Rect2(0,0,size.x,size.y),Color("0c182c44"))
	var origin := size*.5-Vector2(166,0)
	draw_set_transform(origin)
	draw_rect(Rect2(-437,-434,1218,868),Color("13252dfa"))
	draw_rect(Rect2(-406,-390,812,780),Color("193947"))
	var land: PackedVector2Array = _lines["Y0"].duplicate()
	land.append_array(PackedVector2Array([Vector2(780,750)*METER,Vector2(-780,750)*METER]))
	draw_colored_polygon(land,Color("405047"))
	for i in range(-3,4):
		for direction in [Vector2.RIGHT,Vector2.DOWN]:
			var step: Vector2 = direction*float(i)*200.*METER
			var side: Vector2 = direction.orthogonal()*(390. if direction.x else 406.)
			draw_line(step-side,step+side,Color("ffffff12"),1.)
	for key in ["Y0","Y16","CREEK","WEST","ARC-S","TOP","EAST","ARC-N","DIKE","UNDER"]:
		var color := OUT
		var thickness := 3.3
		match key:
			"Y0":
				color = Color("9db8b7")
				thickness = 1.5
			"Y16":
				color = Color("d4c6a77a")
				thickness = 2.0
			"CREEK":
				color = Color("7397ad")
				thickness = 1.8
			"EAST","ARC-N":
				color = BACK
			"UNDER":
				color = LOW
		draw_polyline(_lines[key],color,thickness,true)
	for loc in LABELS:
		var point := Vector2(loc[0],loc[1])*METER
		_pin(point)
		_text(loc[2],point+Vector2(loc[3],loc[4]),20)
	var pos: Vector3 = player.global_position
	var arrow := Vector2(pos.x,pos.z)*METER
	var forward := Vector2.UP.rotated(-player.yaw)
	draw_circle(arrow,13.,Color("14212b"),true,-1.,true)
	draw_circle(arrow,7.5,Color("f8ae59"),true,-1.,true)
	draw_colored_polygon(PackedVector2Array([arrow+forward*25.,arrow+forward.orthogonal()*7.,arrow-forward.orthogonal()*7.]),PAPER)
	draw_line(Vector2(-362,-306),Vector2(-362,-342),PAPER,1.8)
	draw_line(Vector2(-362,-342),Vector2(-369,-328),PAPER,1.8)
	_text("北",Vector2(-372,-350),20)
	draw_line(Vector2(-366,344),Vector2(-262,344),PAPER,2.)
	_text("200 m",Vector2(-348,371),18)
	draw_line(Vector2(437,-389),Vector2(437,389),Color("607681"))
	_text("旧海之下",Vector2(466,-341),32)
	_text("W1     /     地形与路线",Vector2(467,-299),20,SOFT)
	_text("去程    旧码头向西下坡",Vector2(468,-209),21,OUT)
	_text("穿过旧拱，过堤后右转",Vector2(468,-174),20)
	_text("沿南廊登顶，向南到 H",Vector2(468,-141),20)
	_text("回程    沿北廊下行",Vector2(468,-66),21,BACK)
	_text("原堤回岸，树右边过溪",Vector2(468,-31),20)
	_text("绕行至旧码头，返回草坡",Vector2(468,2),20)
	_text("可选    拱下小路",Vector2(468,77),21,LOW)
	_text("拱脚前向东岔出，再回堤",Vector2(468,112),20)
	_text("浅色曲线为旧岸  +16 m",Vector2(468,188),19,SOFT)
	_text("箭头指镜头朝向",Vector2(468,221),19,SOFT)
	_text("X  %+.1f     Z  %+.1f" % [pos.x,pos.z],Vector2(468,263),20)
	_text("M  收图       Esc  收图",Vector2(468,364),20,OUT)
	draw_set_transform(Vector2.ZERO)
