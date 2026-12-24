extends Control
## Studio UI only. Each live control is an admitted input on the active
## graph. Shift-drag on a study keeps the recorded gesture running so a
## control can be compared without also stopping the movement of its frame.
const INK := Color("#e9f2f4")
const MUTED := Color("#98b1c6")
const GOLD := Color("#e4c898")
const CYAN := Color("#79e4e4")
const ICE := Color("#89b1ff")
const PIVOT := Color("#b7a7ff")
const SIGNALS := {"reaction":"反应","excess":"余热","rotation":"旋转"}
const SUPPORT_STATES := {"taking":"取得","detached":"离源","miss":"未命中","sustaining":"维持",
	"released":"松手","exhausted":"耗尽","withdrawn":"中止","out_of_reach":"脱离"}
const TRACK := Color("#304354")
const BASE := Color(.039,.074,.118,.94)
const NAMES := {"orient":"定向凝结","intake":"供给上限","boundary":"避让","lift":"抵消自重","guide":"引导",
	"drive":"局部推流","spin":"转向","brake":"减速","gather":"收束","divide":"分向推开","cold":"取热上限","heat":"给热上限"}
const SUPPLY := {"blocked":"入口受阻","closed":"已停供","discontinuous":"入口移动过快","exhausted":"来源耗尽",
	"full":"已达容量","waiting":"等待来料","no_surface":"未接到可用表面","out_of_reach":"超出作用范围"}
const ACTIONS := {"metered_create":"创生","metered_gather":"取入","intercept_flux":"截取","counter_gravity":"承托",
	"approach":"靠近","slide":"滑移","align":"引导","circulate":"环流","entrain":"随动","along":"循迹","swirl":"旋流",
	"normal_boundary":"限界","accelerate":"推动","extract":"取热","supply":"供热","bias_growth":"定向"}
const VIA := {"surface":"自由面","bed":"支撑面","phase":"相界","contact":"接触"}
const STAGES := {"pending":"等候","skipped":"未触发","aborted":"中断","ready":"达成","release":"松手","timeout":"到时"}
const MECHANICS := {"along":"循迹","swirl":"环流","counter_gravity":"托重","accelerate":"推动","impulse":"冲量","brake":"制动","axial":"轴向制动",
	"attitude":"扶正","radial":"距离","tangent":"切向","plane":"平面","inside":"限界","outside":"排斥"}
const ORDER := ["intake","orient","guide","boundary","lift","drive","spin","brake","gather","divide","cold","heat"]
var studio
var font := SystemFont.new()
var bold := SystemFont.new()
var _buttons: Array[Dictionary] = []
var _moving := ""
var _slider := Rect2()
var _scale := 1.
const PAGE_SIZE := 8
const DESKS_PER_PAGE := 14
const READINGS := Rect2(24.,22.,443.,754.)
const CONTROLS_INSET := 421.
const DESKS_INSET := 271.
const SOLO_NAMES := ["综合","冰屑","霜粉","飘雪","积雪","擦痕","砂屑","扬尘"]
var _desk_page := 0
var _page := 0
var _available: Array[String] = []


func _ui_scale() -> float:
	return minf(size.x/1760.,size.y/1050.)


## Keep the central action visible between the same panels used by _draw.
## The offset is in screen heights, independent of the material and desk.
func framing() -> Vector3:
	if not visible: return Vector3(0.,0.,1.)
	if not studio.bench.air or _ui_scale()<=0.: return Vector3(.17,-.078,1.28)
	var extent := size/_ui_scale()
	var safe := Rect2(READINGS.end.x,0.,extent.x-READINGS.end.x-CONTROLS_INSET,extent.y-DESKS_INSET)
	var shift := (extent*.5-safe.get_center())/extent.y
	var zoom := maxf(1.28,maxf(1.45*extent.y/safe.size.x,extent.y/safe.size.y))
	return Vector3(shift.x,-shift.y,zoom)


func follow_active() -> void:
	_desk_page = floori(float(studio.desk_id)/DESKS_PER_PAGE)
	_available.clear()
	_page = 0
	if studio.study or not studio.bench.water: return
	var b = studio.bench
	for key: String in studio.CONTROL_NAMES:
		if b.input_lot(key)==b.water.lot: _available.append(key)
	_page = floori(float(maxi(0,_available.find(b.program)))/PAGE_SIZE)


func next_page() -> void:
	if _available.size()>PAGE_SIZE:
		_page = (_page+1)%ceili(float(_available.size())/PAGE_SIZE)
		queue_redraw()


func turn_desks(direction: int) -> void:
	var pages := ceili(float(studio.Desks.data.size())/DESKS_PER_PAGE)
	_desk_page = posmod(_desk_page+direction,pages)
	queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["PingFang SC","Noto Sans CJK SC","Microsoft YaHei"])
	bold.font_names = font.font_names
	bold.font_weight = 600


func _text(x: float,y: float,label: String,height := 21,color := INK,wide := -1.,weight := false) -> void:
	draw_string(bold if weight else font,Vector2(x,y),label,HORIZONTAL_ALIGNMENT_LEFT,wide,height,color)


func _button(at: Vector2,w: float,h: float,label: String,tag: String,on: bool,value := "") -> void:
	var bounds := Rect2(at,Vector2(w,h))
	var over := bounds.has_point(get_local_mouse_position()/_scale)
	draw_rect(bounds,Color(.12,.31,.36,.85) if on else (Color("#304456") if over else Color("#172838")))
	if on: draw_rect(Rect2(at,Vector2(3.,h)),CYAN)
	var size := 19
	if tag=="choose":
		label = label.replace(" · ","·")
		while size>14 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>w-19.:
			size -= 1
	_text(at.x+13.,at.y+h*.5+size*.37,label,size,CYAN if on else INK,w-17.)
	_buttons.append({"bounds":bounds,"tag":tag,"value":value})


func _knob(x: float,y: float,w: float,key: String) -> void:
	var b = studio.bench
	var t: float = b.controls.get(key,0.)
	var color := ICE if key=="cold" else (GOLD if key=="heat" else CYAN)
	var label: String = NAMES.get(key,key.trim_prefix("/"))
	var value := "%3.0f %%" % (t*100.)
	var rule := key.trim_prefix("/")
	if b.mechanical_inputs.has(rule):
		label = MECHANICS.get(b.mechanical_inputs[rule],"施力")+"  /  "+rule
		if b.recipients.has(rule):
			# Two independently adjustable controls can use the same
			# selection, action and anchor. Keep the occurrence visible.
			label = rule+"  /  "+("在场火" if b.recipients[rule]=="once" else "流入火")+" "+MECHANICS.get(b.mechanical_inputs[rule],"施力")
	if b._thermal.has(rule):
		if b._thermal[rule].get("selection")=="mixture":
			label = ("供热" if b._thermal[rule].direction=="supply" else "取热")+"  /  "+rule
		value = "%.2f MW" % (b._thermal[rule].power_w*t*b.power*.000001) if b.thermal_enabled else "换热已关"
	elif b.dispersions.has(rule):
		var op: Dictionary = b.dispersions[rule]
		label = ("生火" if op.has("power_w") else "供料")+"  /  "+rule
		value = "%.1f kW" % (op.power_w*t*b.power*.001) if op.has("power_w") else "%.1f g/s" % (op.rate_kg_s*t*b.power*1000.)
		if not b.volatile_open: value = "供给已关"
	elif b._intakes.has(rule):
		var rate: float = b.inlet_limit_l_s*t*b.power if b.tap_open else 0.
		if b.growing:
			value = "%.2f kg/s" % (rate*b.water.material.density_kg_m3*.001)
			if not b.creating and not b.thermal_enabled: value = "取热已关"
		else: value = "%.1f L/s" % rate
	elif b._formation.has(rule):
		if not b.formation_enabled: value = "定向已关"
	elif not b.fields_enabled:
		value = "施力已关"
	var info: Dictionary = b.runner.process_status(rule)
	if info:
		var action: String = ACTIONS.get(info.action,"作用")
		label = "%s%s   /   %s" % [VIA.get(info.via,""),action,rule]
		var status: String = info.completion if info.state=="completed" else info.state
		if status=="active":
			value = "中止推进" if info.stopped else ("静候" if info.fraction<=0. else "作用 %d%%" % roundi(100.*info.fraction))
		else: value = STAGES.get(status,status)
		if info.fired: value += "  ×%d" % info.fired
		elif info.received_mg: value += "  %.2f kg" % (1.e-6*info.received_mg)
		color = CYAN if status=="active" else (GOLD if status=="aborted" else MUTED)
	if b.pivot_rules.has(rule):
		label += "  ·  副锚"
		if not info: color = PIVOT
	var share: Dictionary = b.runner.support_status(rule) if studio.study else {}
	if share:
		label = "%s %s" % [SIGNALS.get(share.evidence,share.evidence),rule]
		var unit := "kJ" if share.received_uj>=1000000000 else "J"
		var k := 1.e-9 if unit=="kJ" else 1.e-6
		value = "%s   %.1f / %.1f %s" % [SUPPORT_STATES.get(share.state,share.state),
			share.balance_uj*k,share.received_uj*k,unit]
		color = GOLD if share.balance_uj>0 else MUTED
	var tw := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
	var room := w-tw-12.
	var size_px := 19
	while size_px>15 and font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x>room:
		size_px-=1
	_text(x,y,label,size_px,INK,room)
	_text(x+w-tw,y,value,18,color)
	var track := Rect2(x,y+14.,w,4.)
	draw_rect(track,TRACK)
	draw_rect(Rect2(track.position,Vector2(w*t,4.)),color)
	draw_circle(Vector2(x+w*t,y+16.),6.,color,true,-1.,true)
	_buttons.append({"bounds":Rect2(x-6.,y-4.,w+12.,38.),"tag":"knob","value":key,"track":track})


# Section at the camera focus, so the boundary remains readable when
# the cooling volume extends outside the view or behind the inspector.
func _box_at_focus(point: Node3D, half_m: Array) -> void:
	var inv := point.global_transform.affine_inverse()
	var focus: Vector3 = inv*studio.centre
	var right: Vector3 = inv.basis*studio.camera.global_basis.x
	var up: Vector3 = inv.basis*studio.camera.global_basis.y
	var scale_m: float = size.y/(studio.view_height*_scale)
	var base: Vector2 = studio.camera.unproject_position(studio.centre)/_scale
	var corners := PackedVector2Array([Vector2(-2,-1),Vector2(2,-1),Vector2(2,1),Vector2(-2,1)])
	for axis in 3:
		var d: Vector2 = Vector2(right[axis],-up[axis])*studio.span
		for side in [-1.,1.]:
			var cut := PackedVector2Array()
			for i in corners.size():
				var a := corners[i-1]
				var b := corners[i]
				var before: float = (focus[axis]+d.dot(a))*side-half_m[axis]
				var after: float = (focus[axis]+d.dot(b))*side-half_m[axis]
				if (before>0.)!=(after>0.): cut.append(a.lerp(b,before/(before-after)))
				if after<=0.: cut.append(b)
			corners = cut
	if corners.size()<3: return
	for j in corners.size():
		corners[j] = base+corners[j]*studio.span*scale_m
	draw_colored_polygon(corners,Color(ICE,.045))
	corners.append(corners[0])
	draw_polyline(corners,Color(ICE,.65),1.5,true)


func _mark() -> void:
	# Optional inspection only. Show the occupied site picked by the last
	# intake and the actual integration points. Never query the solver here.
	if studio.study and studio.show_traces:
		for rule in studio.bench.study_rules:
			var share: Dictionary = studio.bench.runner.support_status(rule)
			if not share or not share.balance_uj: continue
			for site in share.points:
				if not studio.camera.is_position_behind(site):
					draw_circle(studio.camera.unproject_position(site)/_scale,3.,GOLD)
			if share.state=="taking" and not studio.camera.is_position_behind(share.witness):
				var mark: Vector2 = studio.camera.unproject_position(share.witness)/_scale
				draw_arc(mark,11.,0.,TAU,28,ICE,2.,true)
	var point: Node3D = studio.target()
	if studio.pin==2:
		for op in studio.bench._thermal.values():
			var geom: Dictionary = op.subject.spatial.geometry
			if op.direction=="extract" and geom.has("half_m"):
				_box_at_focus(point,geom.half_m)
	if studio.camera.is_position_behind(point.global_position): return
	var p: Vector2 = studio.camera.unproject_position(point.global_position)/_scale
	var color: Color = [CYAN,INK,ICE,GOLD,PIVOT][studio.pin]
	var r := 9.
	if studio.pin in [0,1,4]:
		# Local up is the positive cylinder axis. A nozzle instead
		# discharges along its negative Z axis.
		var axis := -point.global_basis.z if studio.pin==1 else point.global_basis.y
		var tip: Vector3 = point.global_position+axis*studio.span*.095
		if not studio.camera.is_position_behind(tip):
			var end: Vector2 = studio.camera.unproject_position(tip)/_scale
			draw_line(p,end,color,1.5,true)
			draw_circle(end,3.,color)
	if studio.pin==3:
		for op in studio.bench._thermal.values():
			if op.direction=="supply" and op.subject.spatial.geometry.has("radius_m"):
				var edge: Vector3 = point.global_position+studio.camera.global_basis.x*op.subject.spatial.geometry.radius_m
				r = maxf(r,p.distance_to(studio.camera.unproject_position(edge)/_scale))
	draw_arc(p,r,0.,TAU,64,Color(color,.68),1.5,true)
	draw_line(p-Vector2(5,0),p+Vector2(5,0),color,1.5,true)
	draw_line(p-Vector2(0,5),p+Vector2(0,5),color,1.5,true)


## The speed ramp saturates in a fast current. In the inspector only,
## show the projected direction of the nearest sampled liquid per bin.
func _liquid_vectors() -> void:
	var pairs: PackedVector3Array = studio.body.liquid_vectors(1536)
	var camera: Camera3D = studio.camera
	var closest := {}
	var axis := camera.global_basis.z
	var area := Rect2(40.,72.,size.x/_scale-484.,size.y/_scale-345.)
	for i in range(0,pairs.size(),2):
		var p := pairs[i]
		if studio.sheet and axis.dot(p-studio.centre)>studio.cut: continue
		if camera.is_position_behind(p): continue
		var screen := camera.unproject_position(p)/_scale
		if not area.has_point(screen): continue
		var tile := Vector2i(screen/44.)
		if not closest.has(tile) or axis.dot(p)>axis.dot(pairs[closest[tile]]):
			closest[tile] = i
	var lines := PackedVector2Array()
	for i: int in closest.values():
		var v := camera.global_basis.transposed()*pairs[i+1]
		var flow := Vector2(v.x,-v.y)
		if flow.length_squared()<.0004: continue
		var u := flow.normalized()
		var base := camera.unproject_position(pairs[i])/_scale-u*8.
		var tip := base+u*(12.+14.*smoothstep(.03,1.5,flow.length()))
		var neck := tip-u*6.
		var wing := u.orthogonal()*4.
		lines.append_array(PackedVector2Array([base,tip,tip,neck+wing,tip,neck-wing]))
	if lines.size():
		draw_multiline(lines,Color(INK,.56),4.,true)
		draw_multiline(lines,Color(INK.darkened(.92),.94),2.,true)


## Sum absolute loads by contribution but count the body and mass only once.
## These measurements are last-step inputs, not the resulting body velocity.
func _motion_readings(b, stocks: Array, mass: float, solid: float) -> void:
	var requests := 0.
	var applied := 0.
	var torque := 0.
	var work := 0.
	var liquid := 0.
	var targets := {}
	var total_mass := 0.
	var eligible := 0
	var retained := 0
	for row in b.runner.motion_readings():
		requests += row.requested_ns
		applied += row.applied_ns
		torque += row.moment.length()
		work += row.work_j
		liquid += row.liquid_ns
		if not targets.has(row.id):
			eligible += row.eligible_mg
			retained += row.retained_mg
			total_mass += row.mass_kg
			targets[row.id] = true
	var leases := 0
	var released := 0
	var hits := 0.
	var support := 0.
	var broken := 0
	var domains: Array = b.world.members
	for domain in domains:
		var m = domain.solids
		if not is_instance_valid(m): continue
		leases += m.delegated_count
		released += m.handed_back
		broken += m.fractures
		hits += m.incident_ns
		support += m.applied_load_n
	var shortfall := maxf(0.,requests-applied)
	_text(49,253,"本步回执    %d 件    %.2f kg" % [targets.size(),total_mass],20,CYAN)
	_text(49,286,"投入 %.2f    未满足 %.2f N·s" % [applied,shortfall],18,GOLD if shortfall>.01 else INK)
	_text(49,319,"角冲量绝对值之和   %.2f N·m·s" % torque,18,ICE)
	_text(49,352,"干预净功   %+.2f J" % work,18,MUTED)
	var state := "作用中" if b.runner.running else "停止投入"
	_text(49,395,b.last_error if b.last_error else "%s    ·    法力支出 %.3f" % [state,b._paid*1.e-6],18,GOLD,402.)
	if b.air:
		var a: Dictionary = b.air.observed
		var m_ns := 0.
		var drops := 0.
		for domain in domains:
			if not domain.quadrature: continue
			var readout: Dictionary = domain.quadrature.air_contact
			m_ns += float(readout.get("through_ns",0.))
			drops += 1.e-3*float(readout.get("airborne_mg",0))
		_text(49,441,"网格 %.2f m   ·   峰速 %.2f m/s" % [b.air.h,a.get("peak_m_s",0.)],19,CYAN)
		_text(49,476,"动能 %.2f J     压缩 %.2f J" % [a.get("kinetic_j",0.),a.get("compression_j",0.)],18,ICE)
		_text(49,511,"本步受风  N·s    刚体 %.3f    物质 %.3f" % [a.get("bodies_ns",0.),m_ns],17,INK)
		var plume = b.water.phase.air if b.water and b.water.phase else null
		if studio.weather:
			var drift = studio.weather.drift
			_text(49,546,"累计卷起 %.2f kg     空中 %.2f kg" % [drift.lifted_mg*1.e-6,drift.incoming.mass_mg*1.e-6],18,ICE)
		elif b.weather:
			_text(49,546,"雨中质量 %.3f kg" % [b.weather.airborne.mass_mg*1.e-6],18,ICE)
		else:
			_text(49,546,"液相 %.2f kg    固相 %.2f kg" % [mass-solid,solid],18,ICE)
		if plume:
			_text(49,579,"离面 %.1f g    蒸汽与雾 %.2f g" % [drops,plume.mg*.001],18,MUTED)
			_text(49,611,"凝雾 %.1f g    累计析水 %.1f g" % [plume.fog_mg*.001,plume.returned_mg*.001],18,MUTED)
		_text(49,655,"F5  示踪   " + ("开" if studio.show_traces else "关") + "      F6  压差   " + ("开" if studio.show_lens else "关"),17,INK)
		_text(49,687,"F7  湿雾   " + ("开" if studio.show_mist else "关") + "      F8  伴随细节   " + ("开" if studio.show_fines else "关"),17,INK)
		if studio.grip.available:
			_grip_help(b)
		else:
			_text(49,726,"U  支座     E  落锤     Enter  松手",17,GOLD)
		return
	_text(49,441,"物质托管 %d 块    ·    回收 %d" % [leases,released],19,CYAN)
	_text(49,476,"物质撞击估计 %.1f N·s    分离 %d" % [hits,broken],18,MUTED)
	if mass>0.:
		_text(49,511,"液相  %.2f kg    固相  %.2f kg" % [mass-solid,solid],18,ICE)
		_text(49,546,"液相分得   %.2f N·s" % liquid,18,CYAN)
	_text(49,575,"外载支撑估计   %.1f N" % support,18,INK)
	if retained:
		_text(49,608,"首路每件计一次    可受力 %.1f / %.1f kg" % [eligible*1.e-6,retained*1.e-6],17,ICE)
	var packet := b.bus.latest(&"surface_motion") as Dictionary
	var impact := 0.
	var slid := 0.
	for site in packet.get("sites",[]):
		impact += site.impact_j
		slid += site.rub_j
	_text(49,640,"接触估算    撞击 %.1f J    滑移 %.1f J" % [impact,slid],17,MUTED)
	_text(49,672,"E  落锤   ⇧ E  角色   U  支座   O  托管   I  连通体",17,INK)
	if studio.grip.available: _grip_help(b)


func _reaction_readings(b, inventory: int, islands: int, mass: float, solid: float) -> void:
	var r: Dictionary = b.air.reaction.observed
	var released := 0
	var drying := 0
	var carbon := 0
	for cell in r.get("materials",{}).values():
		released += cell.released_mg
		drying += cell.drying_mg
		carbon += cell.char_mg
	var kw: float = .001/studio.DT
	_text(49,247,"瞬时功率    /    kW",19,GOLD)
	_text(49,280,"输入  %6.1f       取热  %6.1f" % [kw*r.get("direct_j",0.),kw*r.get("extracted_j",0.)],20,INK)
	_text(49,313,"燃料  %6.1f       炭火  %6.1f" % [kw*r.get("reaction_j",0.),kw*r.get("char_j",0.)],20,INK)
	_text(49,360,"当地空气    /    通风  %.0f %%" % (100.*r.get("ventilation",b.air.reaction.initial)),19,GOLD)
	_text(49,394,"燃气  %.2f g   活火  %.1f kJ" % [r.get("fuel_mg",0.)*.001,r.get("live_j",0.)*.001],19,INK)
	_text(49,427,"烟尘  %.2f g     水汽  %.2f g" % [r.get("soot_mg",0.)*.001,r.get("steam_mg",0.)*.001],19,INK)
	_text(49,460,"峰温  %.0f K    热屑  %.1f mg" % [r.get("peak_k",288.),r.get("ember_mg",0.)],19,INK)
	_text(49,505,"材料    /    %.3f kg     %d 个连通块" % [inventory*1.e-6,islands],19,GOLD)
	_text(49,538,"挥发  %.2f g/s    干燥  %.2f g/s" % [kw*released,kw*drying],19,INK)
	_text(49,571,"剩炭  %.2f g     投料  %.2f g/s" % [carbon*.001,kw*r.get("fed_mg",0.)],19,INK)
	if mass>0.:
		_text(49,613,"液相  %.3f kg    固相  %.3f kg" % [mass-solid,solid],19,CYAN)
		if b.water.phase.air:
			var vapour = b.water.phase.air
			_text(49,646,"已汽化  %.2f g    回落  %.2f g" % [vapour.evaporated_mg*.001,vapour.returned_mg*.001],18,CYAN)
	_text(49,677,"⇧ F5   存量与方向     ⇧ F6   当步释放     ⇧ F7   焰面白模",17,MUTED)
	if studio.grip.available: _grip_help(b)


func _grip_help(b) -> void:
	var target := "空气" if studio.grip.air_only else "物件"
	_text(49,718,"Ctrl / ⌘ + 左拖%s    松手结束" % target,18,GOLD)
	if not studio.automatic and b.study_rules.all(func(k): return b.controls.get("/"+k,1.)<=0.):
		_text(49,749,"当前输入为零，请调高右侧端口",17,GOLD)
	else:
		_text(49,749,"− / =   总强度   %d %%     拖动中滚轮调深度" % roundi(studio.grip.strength*100.),17,CYAN)


func _material_readings(b, stocks: Array, only_stock: bool, inventory: int, islands: int, mass: float) -> void:
	var subject = stocks.front().stock if only_stock else b.water
	var impulse := 0.
	for applied: float in b._flow_readout.values(): impulse += applied
	if only_stock:
		_text(49,253,"质量由实物体积与密度确定",19,CYAN)
	elif studio.monitor==6:
		_text(49,253,"液速  蓝 0   青 0.07   金 ≥0.30 m/s",18,CYAN)
		_liquid_vectors()
	elif studio.monitor==7:
		_text(49,253,"强度比   青 0.4   金 0.85   红 ≥1",18,CYAN)
	elif studio.monitor==8:
		_text(49,253,"位移   青 0.8   金 1.7   红 ≥2 mm",18,CYAN)
	elif studio.monitor==9:
		_text(49,253,"蓝 低于熔点    灰 换相    橙 高于熔点",18,CYAN)
	else:
		_text(49,253,"本步外加冲量   %.2f N·s" % impulse,19,CYAN)
	if only_stock:
		_text(49,286,"首件均温   %.1f K" % b.flow.ledger.world(subject.world_id).components.thermal.temperature_K,19,ICE)
	else:
		_text(49,286,"累计取热   %.2f MJ" % (b.water.phase.extracted_uj*1.e-12),19,ICE)
	var source := "累计创生   %.2f kg" % (b.created_mg*1.e-6) if b.creating else "从存量取入   %.2f kg" % (b.gathered_mg*1.e-6)
	if b.weather: source = "截取   %.2f kg     分散   %.2f kg" % [b.intercepted_mg*1.e-6,b.water.dispersed.mass_mg*1.e-6]
	if b.can_draw() and SUPPLY.has(b.supply_state): source += "    ·    "+SUPPLY[b.supply_state]
	if only_stock: source = "原有实物   %.2f kg" % (inventory*1.e-6)
	elif b.retained_mg and not b.creating: source = "原有存量   %.2f kg" % (b.retained_mg*1.e-6)
	_text(49,319,source,19,MUTED)
	if subject and subject.quadrature:
		var q = subject.quadrature
		if only_stock:
			_text(49,352,"固体连通块   %d   ·   含碎块" % islands,18,MUTED)
		elif q.islands>0:
			_text(49,352,"固体连通块   %d   ·   含碎块" % q.islands,18,MUTED)
			if b.program and not studio.study and b.can_draw():
				_text(49,395,"Shift  左键把出口贴到固体表面",18,GOLD)
		# The gesture only requests a drive. Report phase shares of the
		# actual impulse even when the corresponding material has changed.
		if not stocks.is_empty() and not only_stock:
			var received := 0
			var pressure := 0.
			for edge in q.interfaces:
				received += edge.micro_j if edge.a==b.water.world_id else -edge.micro_j
				pressure += edge.through_ns
			_text(49,705,"外部固体   %.2f kg    ·    %d 块" % [inventory*1.e-6,islands],18,MUTED)
			_text(49,735,"本步传给外部固体   %+.2f kJ" % (received*1.e-9),18,ICE)
			_text(49,765,"接触冲量绝对值之和   %.2f N·s" % pressure,18,CYAN)
		elif not studio.weather and not only_stock:
			_text(49,705,"本步冲量  N·s       液相           固相",18,MUTED)
			for row in 2:
				var split: Vector2 = b.lift_ns if row==0 else b.entrain_ns
				var y := 735+30*row
				_text(49,y,"抵消自重" if row==0 else "随动制动",18,MUTED)
				_text(200,y,"%.3f" % split.x,18,CYAN if split.x>.0005 else MUTED)
				_text(305,y,"%.3f" % split.y,18,ICE if split.y>.0005 else MUTED)
	if not b.program:
		_text(49,395,"未施法    ·    世界自行换热",18,GOLD)
	elif studio.study:
		var note: String = "法力支出   %.3f" % (b._paid*1.e-6)
		if b.last_error: note = b.last_error
		_text(49,395,note,18,GOLD,402.)
	if studio.rig:
		var m = subject.solids
		_text(49,441,"来物支撑力估计   %.0f N" % m.applied_load_n,19,INK)
		_text(49,476,"本步撞击冲量估计   %.1f N·s" % m.incident_ns,19,GOLD if m.incident_ns>0. else MUTED)
		var line := "外载接点 %d    ·    微裂 %d    分离 %d" % [m.touching_count,m.fissures,m.fractures]
		if studio.monitor==7:
			line = "截面强度比峰值  %.2f    ·    损伤 %.0f%%" % [m.max_ratio,m.max_damage*100.]
		elif studio.monitor==8:
			var obs: Dictionary = subject.quadrature.structure_observation()
			line = "峰值 %.3f mm    ·    弹性能 %.3f J" % [obs.get("peak_flex_m",0.)*1000.,obs.get("strain_j",0.)]
		_text(49,511,line,19,MUTED)
		_text(49,546,"Jolt   %d 块   ·   回收 %d" % [m.delegated_count,m.handed_back] if m.allow_custody else "物质域独立积分",19,CYAN)
		for peer: RigidBody3D in studio.rig.weights:
			if not is_instance_valid(peer): continue
			var record = b.flow.ledger.record_for_body(peer)
			if not record or not record.components.has("thermal"): continue
			var state := "接触" if m.interfaces.has(peer.get_instance_id()) else "离开"
			_text(49,575,"物温  %.2f °C    ·    %s" % [record.components.thermal.temperature_K-273.15,state],18,ICE)
			break
		var drop: Array = studio.rig.pending_drop(studio.step_id) if studio.automatic else []
		if drop.is_empty():
			_text(49,600,"E  施力点上方落锤",18,INK)
		else:
			_text(49,600,"Alt 左键   移动 %.0f kg 落锤" % drop[3],18,GOLD)
			var site := Vector3(drop[2][0],drop[2][1],drop[2][2])
			if not studio.camera.is_position_behind(site):
				var start: Vector2 = studio.camera.unproject_position(site)/_scale
				var foot: Vector2 = studio.camera.unproject_position(site-Vector3.UP*float(drop[4]))/_scale
				draw_arc(start,9.,0.,TAU,32,GOLD,2.,true)
				draw_dashed_line(start,foot,GOLD,1.7,5.)
				draw_circle(foot,3.,GOLD)
		_text(49,633,"Shift E  放置角色   WASD  行走",18,INK)
		_text(49,666,"U  支座    O  托管    I  连通体",18,INK)
	if studio.weather and studio.weather.drift.incoming:
		var d = studio.weather.drift
		if d.book and d.book.world(d.bed):
			var ground: float = d.book.world(d.bed).content.lot.get(d.lot,0)*1.e-6
			_text(49,701,"积雪 %.2f kg    悬浮 %.2f kg" % [ground,d.incoming.mass_mg*1.e-6],18,INK)
			_text(49,734,"回融 %.2f kg    \\  局部风 %s" % [studio.weather.melted*1.e-6,"开" if studio.weather.local_enabled else "关"],18,MUTED)


func _draw() -> void:
	if not studio.bench or studio.desk.is_empty(): return
	_buttons.clear()
	_scale = _ui_scale()
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*_scale)
	var w := size.x/_scale
	var h := size.y/_scale
	var b = studio.bench
	var live: bool = studio.error.is_empty() and (not b.water or is_instance_valid(b.water.phase))
	var mass := float(b.water.mass_mg)*.000001 if live and b.water else 0.
	var solid := float(b.water.phase.solid_mg)*.000001 if live and b.water else 0.
	var status := "暂停" if studio.paused else ("跟随输入" if studio.automatic else "手动")
	if studio._ready_at: status = "准备中"
	var title := "固液相界     ·     过程编排" if studio.study else "固液相界     ·     操控与接力"
	var reacting: bool = b.air!=null and b.air.reaction!=null
	var mechanical: bool = reacting or not b.mechanical_inputs.is_empty()
	if mechanical: title = "运动干预     ·     作用与撤力"
	if b.air:
		title = "燃烧    ·    燃料与热" if reacting else "空气     ·     输运与受风"
		# Moving trails and white fog can pass behind all of these labels.
		draw_rect(READINGS,Color(BASE,.83))
	_text(47,55,"ATOMIC STUDIO     /     "+title,19,GOLD)
	_text(45,120,"自由组合" if studio._external else studio.desk.name,48,INK,-1,true)
	_text(49,162,"%s    %5.2f s    × %s" % [status,studio.step_id*studio.DT,studio.RATES[studio.rate]],21,MUTED)
	var view: String = "白模" if studio.clay and not studio.monitor else studio.PROJECTIONS[studio.monitor]
	if studio.luminous and studio.monitor==0 and studio.solo==0:
		if studio.motion_view: view = "活火存量与速度"
		elif studio.release_view: view = "当步释放分布"
		elif studio.front_view: view = "焰面白模"
	_text(49,199,view+("   /   剖面" if studio.sheet else ""),20,MUTED)
	if not live:
		_text(52,260,studio.error,22,GOLD)
		return
	var stocks: Array = studio.rig.members if studio.rig else []
	var only_stock: bool = not stocks.is_empty() and not b.program and mass==0.
	var hydric: bool = b.medium=="water" and not only_stock
	var inventory := 0
	var islands := 0
	for member in stocks:
		inventory += member.stock.mass_mg
		islands += member.stock.quadrature.islands
	if reacting:
		_reaction_readings(b,inventory,islands,mass,solid)
	elif mechanical or b.air:
		_motion_readings(b,stocks,mass,solid)
	else:
		_material_readings(b,stocks,only_stock,inventory,islands,mass)
	var x := w-CONTROLS_INSET
	var y := 36.
	var pad := 24.
	var wide := 354.
	draw_rect(Rect2(x,y,wide+2*pad,973.),BASE)
	x += pad
	if mechanical:
		var participants: int = stocks.size()+int(mass>0.)
		_text(x,y+42,"现场对象",22,INK,-1,true)
		if b.air: _text(x+165,y+42,"局部空气  %.1f m³" % b.air.bounds.get_volume(),18,MUTED)
		_text(x,y+105,"普通刚体  %d    ·    物质域  %d" % [studio.rig.rigid.size(),participants],21,ICE)
	elif only_stock:
		_text(x,y+42,"已有固体",22,INK,-1,true)
		_text(x,y+105,"%.2f kg    ·    %d 个连通块" % [inventory*1.e-6,islands],21,ICE)
	else:
		_text(x,y+42,("水" if hydric else "金属")+("  ·  创生批次" if b.creating else "  ·  现场存量"),22,INK,-1,true)
		_text(x+211,y+42,"%s L  容量" % b.capacity_l,18,MUTED)
		draw_rect(Rect2(x,y+62,wide,7.),TRACK)
		var ratio := wide/maxf(1.,b.capacity_mg/1.e6)
		draw_rect(Rect2(x,y+62,ratio*mass,7.),CYAN)
		draw_rect(Rect2(x,y+62,ratio*solid,7.),ICE)
		_text(x,y+105,"液相  %.2f kg" % (mass-solid),21,CYAN)
		_text(x+186,y+105,"固相  %.2f kg" % solid,21,ICE)
	_text(x,y+156,"接力",21,GOLD,-1,true)
	var hint := "Shift 拖动只改本路上限" if studio.automatic else "控制上限与当前进度"
	var scope := "保留现有物质" if b.water else "现场已有材料"
	_text(x+63,y+156,hint if studio.study else scope,18,MUTED)
	if not studio.study:
		if _available.size()>PAGE_SIZE:
			_button(Vector2(x+211.,y+124.),143.,43.,"F  换页  %d/%d" % [_page+1,ceili(float(_available.size())/PAGE_SIZE)],"next",false)
		for i in mini(PAGE_SIZE,_available.size()-_page*PAGE_SIZE):
			var key := _available[i+_page*PAGE_SIZE]
			_button(Vector2(x+182.*(i%2),y+175.+54.*floorf(i*.5)),172.,46.,studio.CONTROL_NAMES[key],"relay",b.program==key,key)
	else:
		_text(x,y+192,"Enter 松手    B 手动    Delete 中断",18,CYAN)
	var keys: Array = b._commands.keys()
	var row := 0
	for key: String in (b.study_rules if studio.study else ORDER):
		if not keys.has(key): continue
		var offset := 237.+53.*row if studio.study else 428.+56.*row
		_knob(x,y+offset,wide,("/" if studio.study else "")+key)
		row += 1
	if b.program:
		if not mechanical or b.can_draw():
			_button(Vector2(x,y+653.),84.,44.,"V 供给","tap",b.tap_open and b.can_draw())
		if not reacting or b.mechanical_inputs:
			_button(Vector2(x+90.,y+653.),84.,44.,"G 施力","forces",b.fields_enabled)
		if b.dispersions:
			_button(Vector2(x,y+593.),174.,44.,"Shift V  供料","volatile",b.volatile_open)
		if not mechanical or not b._thermal.is_empty():
			_button(Vector2(x+180.,y+653.),84.,44.,"K 换热","thermal",b.thermal_enabled)
		if not mechanical or not b._formation.is_empty():
			_button(Vector2(x+270.,y+653.),84.,44.,"J 定向","formation",b.formation_enabled and not b._formation.is_empty())
	else:
		var note := "石材由世界托管，水路另行供料。" if only_stock else "接力后可调节施法。物体仍会自然换热。"
		_text(x,y+682.,"当前由现场余热与存料自行演化。" if reacting else note,18,MUTED)
	_text(x,y+743.,"移动参照",21,GOLD,-1,true)
	var pitch: float = 360./studio.PINS.size()
	for k in studio.PINS.size():
		_button(Vector2(x+pitch*k,y+763.),pitch-7.,42.,studio.PINS[k],"pin",studio.pin==k,str(k))
	_text(x,y+842.,"右拖位移     Shift  右拖旋转",18,MUTED)
	_text(x,y+877.,"Ctrl  滚轮推拉     P  轮换参照",18,MUTED)
	_button(Vector2(x,y+906.),172.,44.,"B   接管输入","edit",not studio.automatic)
	_button(Vector2(x+182.,y+906.),172.,44.,"R   重放","replay",false)
	_mark()
	_text(49.,h-242.,"检视组",20,GOLD,-1.,true)
	var pages := ceili(float(studio.Desks.data.size())/DESKS_PER_PAGE)
	_button(Vector2(154.,h-DESKS_INSET),130.,40.,"上一页","desks",false,"-1")
	_text(309.,h-243.,"%d / %d" % [_desk_page+1,pages],19,MUTED)
	_button(Vector2(397.,h-DESKS_INSET),130.,40.,"下一页","desks",false,"1")
	if reacting:
		_text(541.,h-242.,"⇧ F1 焰   ⇧ F2 光   ⇧ F3 热屑   ⇧ F4 热色      F6 折射   F7 水雾   F8 烟",18,INK)
	elif mechanical:
		var names := ["痕","屑","尘","声"]
		var shown: Array = studio.show_surface+[studio.show_foley]
		var line: String = "Z"+SOLO_NAMES[studio.solo]
		for i in names.size(): line += "    F%d %s%s"%[i+1,names[i],"开" if shown[i] else "关"]
		_text(541.,h-242.,line+("    M 静音" if studio.muted else "    M 开声"),17,INK)
	elif hydric:
		var toggles := "Z  %s     Q  冰屑%s     ,  霜粉%s     M  %s" % [SOLO_NAMES[studio.solo],
			"开" if studio.show_chips else "关","开" if studio.show_powder else "关","静音" if studio.muted else "开声"]
		if studio.weather: toggles += "     N  雪"+("开" if studio.show_snow else "关")
		if b.air: toggles += "     ⇧ N  落水"+("开" if studio.show_rain else "关")
		_text(571.,h-242.,toggles,18,INK)
	var first := _desk_page*DESKS_PER_PAGE
	for k in range(first,mini(first+DESKS_PER_PAGE,studio.Desks.data.size())):
		var slot := k-first
		_button(Vector2(47.+(slot%7)*178.,h-178.+54.*floorf(slot/7.)),168.,45.,"%d   %s" % [k+1,studio.Desks.data[k].name],"choose",studio.desk_id==k,str(k))
	_text(49.,h-42.,"[  ]  切换     空格  走停     .  单步     T  速度     C  白模     Tab  分相与光程     X  剖面     Y  俯视     H  隐藏",20,INK)


func _drag(x: float) -> void:
	var t := clampf((x-_slider.position.x)/_slider.size.x,0.,1.)
	studio.bench.control(_moving,t)
	if not studio.automatic and studio.bench._intakes.has(_moving.trim_prefix("/")):
		studio.bench.tap_open = true


func interact(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and _moving!="":
		_drag(event.position.x/_scale)
		return true
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT: return false
	if not event.pressed:
		_moving = ""
		return false
	var pos: Vector2 = event.position/_scale
	for button in _buttons:
		if not button.bounds.has_point(pos): continue
		match button.tag:
			"knob":
				if not (event.shift_pressed and studio.study):
					studio.take_control()
				_moving = button.value
				_slider = button.track
				_drag(pos.x)
			"tap":
				if not studio.bench.can_draw(): return true
				studio.take_control()
				studio.bench.tap_open = not studio.bench.tap_open
			"volatile": studio.bench.volatile_open = not studio.bench.volatile_open
			"forces": studio.bench.fields_enabled = not studio.bench.fields_enabled
			"formation": studio.bench.formation_enabled = not studio.bench.formation_enabled
			"thermal": studio.bench.thermal_enabled = not studio.bench.thermal_enabled
			"pin": studio.pin = int(button.value)
			"edit": studio.take_control()
			"replay": studio.replay()
			"choose": studio.open(int(button.value))
			"next": next_page()
			"desks": turn_desks(int(button.value))
			"relay": studio.relay(button.value)
		return true
	return false
