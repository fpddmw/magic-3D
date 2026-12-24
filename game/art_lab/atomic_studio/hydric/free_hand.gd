extends "phase_front_studio.gd"
## Standalone AtomicStudio entrance. A station supplies matter and equipment,
## never an input track. The same time step, material domains and rendering
## atoms are used by the other phase inspections.
const Stations = preload("hand/stations.json")
const Hand = preload("res://runtime/spatial_hand.gd")
const Boom = preload("hand/shoulder.gd")
const Probe = preload("hand/world_probe.gd")
const Overlay = preload("hand/hand_overlay.gd")
const Stride = preload("hand/stride.gd")
const Arcade = preload("hand/arcade.gd")
const LIFE := 8.5
const ROOMS := [KEY_F1,KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6,KEY_F7]
const INPUTS := {KEY_Q:"Q",KEY_E:"E",KEY_F:"F",KEY_G:"G",KEY_SPACE:"Space",KEY_B:"B",
	KEY_U:"U",KEY_Y:"Y",KEY_L:"L",KEY_N:"N"}
var view := Boom.new()
var source := Hand.new()
var pointer := Hand.new()
var _probe := Probe.new()
var _held := {}
var _buttons := {}
var _keys := {}
var _release_block := {}
var _request_pick := ""
var _input_heading := Basis.IDENTITY
var _aim := Transform3D.IDENTITY
var _observer := false
var _free_cursor := false
var _loading := false
var _panel := Overlay.new()
var axes := {}
var notice := ""
var notice_s := 0.
var intensity := 1.
var supply_left := -1.
var full_sampling := false
var help := false
var active := false
var blocked := {}
var _origin_mode := Hand.Mode.FACING
var _reach: Vector3
var _library := {}
var _bindings: Array = []
var _stride: Stride


func _ready() -> void:
	_free_cursor = OS.get_cmdline_user_args().has("--free-cursor")
	var tools: Array = Stations.data.equipment.duplicate()
	for room in Stations.data.rooms: tools.append_array(room.get("tools",[]))
	for binding in tools:
		if _library.has(binding.graph): continue
		var dag := load("res://data/magic_v0_5/flow/admitted/%s.json"%binding.graph) as JSON
		if not dag or not dag.data is Dictionary:
			_stop("无法载入操纵条款")
			return
		_library[binding.graph] = dag.data
	super._ready()
	hud.visible = false
	_panel.player = self
	hud.get_parent().add_child(_panel)
	_panel.visible = show_controls
	get_window().focus_exited.connect(_rest)


func _exit_tree() -> void:
	if is_instance_valid(bench): bench.release_equipment()
	if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	super._exit_tree()


func _desk_spec(index: int) -> Dictionary:
	var room: Dictionary = Stations.data.rooms[index]
	var spec: Dictionary = Stations.data.gallery.duplicate(true)
	var room_world: Dictionary = spec.world
	spec.merge(room,true)
	room_world.merge(room.get("world",{}),true)
	spec.world = room_world
	_bindings = Stations.data.equipment + room.get("tools",[])
	spec.equipment = _bindings.map(func(card): return _library[card.graph])
	spec.air.tracers = int(room.get("tracers",0))
	return spec


func open(index: int, startup := false) -> void:
	_rest(false)
	index = clampi(index,0,Stations.data.rooms.size()-1)
	_loading = true
	super.open(index,startup)
	_loading = false
	if error: return
	rig.visit(_v(desk.spawn),75.,1.82)
	_stride = Stride.new()
	_stride.bind(rig.rider.rig)
	if rig._screen and not Arcade.arrange(rig._screen,16):
		_stop("廊柱和拱券资产不完整")
		return
	var bounds := bench.air.bounds
	stand.set_shader_parameter("working_xz",Vector2(bounds.size.x,bounds.size.z)*.5)
	view = Boom.new()
	view.yaw = desk.get("yaw",view.yaw)
	view.pitch = desk.get("pitch",view.pitch)
	view.distance = desk.get("distance",view.distance)
	view.depth = desk.get("depth",view.depth)
	_reach = _v(desk.get("reach",[1.36,1.04,.57]))
	source = Hand.new()
	pointer = Hand.new()
	_origin_mode = Hand.Mode.FACING
	source.face(_reach)
	axes = {"focus":source,"pivot":pointer}
	intensity = 1.
	supply_left = -1.
	_quality()
	notice_s = 0.
	notice = ""
	_input_heading = Hand.basis_for(view.horizontal())
	rig.rider.rotation.y = view.yaw
	_camera()
	_point()
	_resolve()


func _quality() -> void:
	if luminous:
		luminous.paint.set_shader_parameter("full_sampling",full_sampling)
		luminous.paint.set_shader_parameter("highlight_compression",.415)


func _camera() -> void:
	if _loading or not rig or not is_instance_valid(rig.rider): return
	camera.near = .045
	view.place(camera,rig.rider,0.)
	body.paint.set_shader_parameter("section_center",Vector3.ZERO)
	stand.set_shader_parameter("scale_m",span)
	body.sync_view()


func _say(words: String) -> void:
	notice = words
	notice_s = 1.75


func _rest(unlock := true) -> void:
	if unlock and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_keys.clear()
	_buttons.clear()
	_held.clear()
	_release_block.clear()
	_request_pick = ""
	_observer = false
	view.observe(camera,Vector3.ZERO,false)
	active = false
	if is_instance_valid(bench):
		for item in bench.live: item.stop()


func _point() -> void:
	# Keep the working ray independent of the observation arm. A camera
	# collision, zoom or orbit must never pull material towards the lens.
	var forward := view.optical()
	_aim = Transform3D(Hand.basis_for(forward),view.shoulder(rig.rider)+forward*view.depth)
	_input_heading = Hand.basis_for(view.horizontal())


func _pick(mode: String) -> void:
	if _observer or view.optical().dot(-camera.global_basis.z)<.999:
		_say("结束环视后再指物")
		return
	var hit := _probe.pick(camera,rig.rider,bench,mode!="sample")
	if not hit or (mode=="attach" and not hit.has("pin")):
		_say("没有可附着的刚体" if mode=="attach" else "指向落空")
		return
	var depth: float = (hit.at-rig.rider.global_position-Vector3.UP*1.58).dot(view.optical())
	if depth<.4 or depth>LIFE:
		_say("超出可及距离")
		return
	view.depth = depth
	_point()
	if mode=="attach":
		if pointer.attach(bench.flow.ledger,hit.pin,Transform3D(_aim.basis,hit.at)): _say("已附着　Tab 解开")
	else:
		pointer.mode = Hand.Mode.AIM
		_say("%s　%.1f m"%[hit.kind,depth])


func _resolve() -> void:
	blocked.clear()
	var owner: Vector3 = rig.rider.global_position
	var eye := owner+Vector3.UP*1.32
	var box: AABB = bench.air.bounds
	for key in axes:
		var anchor: Hand = axes[key]
		if not anchor.resolve(bench.flow.ledger,owner,_input_heading,_aim):
			anchor.lock_here()
			blocked[key] = "附着已失效"
			continue
		# Round-off when projecting an exact surface back onto the ray
		# (notably y=0) must not become an intermittent gameplay boundary.
		if not box.has_point(anchor.pose.origin) and box.grow(.00001).has_point(anchor.pose.origin):
			anchor.pose.origin = anchor.pose.origin.clamp(box.position,box.end-Vector3.ONE*.00001)
		if anchor.pose.origin.distance_to(eye)>LIFE: blocked[key] = "超出可及距离"
		elif not box.has_point(anchor.pose.origin): blocked[key] = "超出试场边界"
		elif Probe.occluded(rig.rider,anchor.pose.origin): blocked[key] = "作用点被遮挡"
		if not blocked.has(key):
			var marker: Node3D = bench.get(key)
			marker.global_transform = anchor.pose

	# A nozzle names two ordinary live loci. No part of the downstream trajectory is prescribed.
	if desk.has("socket"):
		var pins: Dictionary = desk.socket
		var start: Transform3D = axes[pins.from].pose
		var delta: Vector3 = axes[pins.to].pose.origin-start.origin
		if delta.length_squared()<.0001:
			blocked[pins.from] = "出口缺少方向"
		else:
			var basis := Hand.basis_for(delta)
			mouth.global_transform = Transform3D(Basis(basis.z,basis.y,-basis.x),start.origin)


func _valves() -> void:
	for i in bench.live.size():
		var item = bench.live[i]
		var card: Dictionary = _bindings[i]
		var gains := {}
		for port in card.keys:
			if _held.has(card.keys[port]): gains[port] = intensity
		if gains.is_empty():
			_release_block.erase(i)
		elif blocked.has(card.locus) or blocked.has(card.get("requires","")):
			if not _release_block.has(i): _say(blocked.get(card.locus,blocked.get(card.get("requires",""),""))+"　请松手重试")
			_release_block[i] = true
		item.read({} if _release_block.has(i) else gains)


func advance() -> bool:
	if error or not rig: return false
	var turn := Vector2(float(_keys.has(KEY_LEFT))-float(_keys.has(KEY_RIGHT)),
			float(_keys.has(KEY_DOWN))-float(_keys.has(KEY_UP)))
	view.turn(turn*Vector2(1.28,.62)*DT)
	var stick := Vector2(float(_keys.has(KEY_D))-float(_keys.has(KEY_A)),float(_keys.has(KEY_W))-float(_keys.has(KEY_S)))
	var wish := (view.horizontal()*stick.y+view.right()*stick.x).limit_length()
	wish *= 4.15 if _keys.has(KEY_SHIFT) else 2.12
	var rider := rig.rider
	# The edge of the marked floor is a viewing aisle. The player can
	# walk there even when an intervention is outside the available host.
	var offset := Vector3(rider.position.x,0.,rider.position.z)
	if offset.length()>8. and wish.dot(offset)>0.: wish = wish.slide(offset.normalized())
	var aiming := not _held.is_empty()
	var target_position := pointer.pose.origin
	if _held.size()==1 and _held.has("LMB"): target_position = source.pose.origin
	rig.move(wish,target_position if aiming else Vector3.INF,DT,step_id==0,15.)
	view.place(camera,rider,DT)
	body.sync_view()
	if not _observer: _point()
	if _request_pick:
		_pick(_request_pick)
		_request_pick = ""
	_resolve()
	_valves()
	if not bench.step(DT,true):
		_stop("未提交物质步  "+bench.last_error)
		return false
	active = false
	supply_left = -1.
	for i in bench.live.size():
		var item = bench.live[i]
		for port in item.deliveries:
			var meter: Dictionary = item.deliveries[port]
			supply_left = meter.remaining
			if meter.remaining<=0.: _say("本次供给已用完　松手后可再施")
			elif meter.refused: _say("供给范围未能容纳　请调回界内")
		if item.runner.running and item.runner.has_active_interval(): active = true
		if item.reason and not item.opening.is_empty() and not _release_block.has(i):
			_say("范围内没有可用对象" if item.reason=="empty_motion_selection" else "作用已结束　松手重试")
			_release_block[i] = true
	rig.present(DT,target_position,active)
	_stride.step(rider,DT)
	_pending_readout = true
	step_id += 1
	return true


func _process(delta: float) -> void:
	super._process(delta)
	notice_s = maxf(0.,notice_s-delta)
	if _panel.visible: _panel.queue_redraw()


func _axis_mode() -> void:
	match source.mode:
		Hand.Mode.FACING: source.carry(rig.rider.global_position)
		Hand.Mode.FOLLOW: source.mode = Hand.Mode.AIM
		_: source.face(_reach)
	_origin_mode = source.mode


func _inspection(index: int) -> void:
	clay = index==1 and not clay
	motion_view = index==2 and not motion_view
	release_view = index==3 and not release_view
	front_view = index==4 and not front_view
	_refresh()


func _hands() -> void:
	# Separate physical keys let a trackpad user hold both buttons.
	for key in [KEY_I,KEY_O]:
		var action := "LMB" if key==KEY_I else "RMB"
		if _buttons.has(action) or _keys.has(key): _held[action] = true
		else: _held.erase(action)


func _input(event: InputEvent) -> void:
	if _loading or not is_instance_valid(bench): return
	if event is InputEventMouseMotion:
		if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
			view.look(event.screen_relative)
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if not event.pressed: return
				var amount := 1. if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.
				if event.alt_pressed or _keys.has(KEY_ALT):
					view.distance = clampf(view.distance-amount*.42,1.1,6.25)
				else:
					view.depth = clampf(view.depth+amount*.35,.42,LIFE)
					if pointer.mode!=Hand.Mode.AIM: _say("Tab 解开作用点后调距")
			MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
				if event.pressed and not _free_cursor and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				var name_key := "LMB" if event.button_index==MOUSE_BUTTON_LEFT else "RMB"
				if event.pressed: _buttons[name_key] = true
				else: _buttons.erase(name_key)
				_hands()
		return
	if not event is InputEventKey or event.echo: return
	var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if event.pressed: _keys[code] = true
	else: _keys.erase(code)
	if code==KEY_I or code==KEY_O: _hands()
	if INPUTS.has(code):
		if event.pressed: _held[INPUTS[code]] = true
		else: _held.erase(INPUTS[code])
	if code==KEY_ALT:
		_observer = event.pressed
		view.observe(camera,pointer.pose.origin,_observer)
	if not event.pressed: return
	if code in ROOMS:
		open(ROOMS.find(code))
		return
	match code:
		KEY_ESCAPE: _rest()
		KEY_ENTER: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		KEY_R: open(desk_id)
		KEY_H: _panel.visible = not _panel.visible
		KEY_M:
			full_sampling = not full_sampling
			_quality()
			_say("精细采样" if full_sampling else "均衡采样")
		KEY_SLASH: help = not help
		KEY_P:
			paused = not paused
			_ready_at = 0
		KEY_X: _axis_mode()
		KEY_Z:
			if source.mode==Hand.Mode.SPACE: source.mode = _origin_mode
			else: source.lock_here()
		KEY_TAB:
			if pointer.mode==Hand.Mode.AIM: pointer.lock_here()
			else: pointer.mode = Hand.Mode.AIM
			notice_s = 0.
		KEY_T: _request_pick = "attach"
		KEY_V: _request_pick = "surface" if event.shift_pressed else "sample"
		KEY_MINUS: intensity = maxf(.1,intensity-.1)
		KEY_EQUAL: intensity = minf(1.,intensity+.1)
		KEY_C: _inspection(1)
		KEY_1: _inspection(2)
		KEY_2: _inspection(3)
		KEY_3: _inspection(4)
		KEY_4: _inspection(0)
		KEY_J:
			show_traces = not show_traces
			if show_traces: _track()
			_refresh()
