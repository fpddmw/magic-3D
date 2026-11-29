extends "res://art_lab/f01/bench.gd"

const BIRTH = preload("res://art_kit/effects/X01_X02_inflow_birth/X01_X02_inflow_birth.tscn")
const INFALL = preload("res://art_kit/effects/X_infall_stream/X_infall_stream.tscn")
const IMPACT = preload("res://art_kit/effects/X07_pressure_dust_ring/X07_pressure_dust_ring.tscn")
const PAIR = preload("res://art_lab/f01/reuse_pair.tscn")
const BIRTH_PRESETS := ["implosion_snap","condense_lock","gentle_open"]
const MODES := ["birth","infall","impact","stages","reuse"]
const TITLES := ["X01 + X02    /    Inflow birth","X    /    Sustained infall","X07    /    Pressure dust","F01    /    Carrier stages","X01 + X02    /    Shared birth"]
const END := [1.65,3.75,1.95,10.8,1.85]
const LEAD := .35
var mode := 0
var tick := 0
var specimen: Node3D
var opens: Array = []
var clip := -1
var forced_stage := 0
var cut_started := false
var recording := false
var log_path := ""
var observations := []
var bend := 1.
var birth_preset := "implosion_snap"
var heading := Label.new()
var caption := Label.new()
var footer := Label.new()

func _ready() -> void:
	setup_room()
	for i in [-5,-3,-1,1,3,5]:
		stone(Vector3(i*.75,2.4,-2.28),Vector3(.12,4.8,.13),Color("#585553"),true)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	for label: Label in [heading,caption,footer]:
		canvas.add_child(label)
		label.add_theme_constant_override("outline_size",5)
		label.add_theme_color_override("font_outline_color",Color(.04,.05,.06,.85))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.position = Vector2(48,36)
	heading.add_theme_font_size_override("font_size",35)
	caption.position = Vector2(50,91)
	caption.add_theme_font_size_override("font_size",25)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left = 50
	footer.offset_top = -67
	footer.add_theme_font_size_override("font_size",25)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--atom="):
			mode = MODES.find(arg.trim_prefix("--atom="))
			assert(mode>=0)
			recording = true
		if arg.begins_with("--preset="): birth_preset = arg.trim_prefix("--preset=")
		if arg.begins_with("--bend="): bend = float(arg.trim_prefix("--bend="))
		if arg.begins_with("--trace="): log_path = arg.trim_prefix("--trace=")
	restart()

func restart() -> void:
	if is_instance_valid(specimen): specimen.free()
	opens.clear()
	observations.clear()
	tick = 0
	clip = -1
	core = null
	specimen = Node3D.new()
	add_child(specimen)
	heading.text = TITLES[mode]
	footer.text = "" if recording else "1–5   Select atom      R   Replay      F1–F6   Solo stage      G   Clay      P   Birth preset"
	camera.position = Vector3(0,2.25,10.7 if mode==4 else 7.7)
	camera.look_at(Vector3(0,1.45 if mode==4 else (0.55 if mode==2 else 1.60),0))
	match mode:
		0:
			var birth = BIRTH.instantiate()
			birth.preset = birth_preset
			birth.autoplay = false
			birth.distortion = bend
			specimen.add_child(birth)
			birth.position.y = 1.60
			opens.append(birth)
		1:
			var stream = INFALL.instantiate()
			stream.active = false
			specimen.add_child(stream)
			stream.position.y = 1.80
		2:
			var impact = IMPACT.instantiate()
			impact.autoplay = false
			impact.position.y = .045
			specimen.add_child(impact)
		4:
			var pair = PAIR.instantiate()
			specimen.add_child(pair)
			core = pair.get_node("F01")
			core.set_pack("P03+P04")
			opens.assign([pair.get_node("F01/Birth"),pair.get_node("H07/Birth")])
			footer.text = "F01   /   Massive core                                       H07   /   Empty ground anchor"

func stage_frame(t: float, dt: float) -> void:
	var index := clampi(floori(t/1.15),0,8)
	var local := t - index*1.15
	var id: int = forced_stage if forced_stage else (index+1 if index<6 else [3,4,2][index-6])
	if index!=clip:
		if is_instance_valid(core): core.free()
		core = F01.instantiate()
		specimen.add_child(core)
		core.position.y = 1.62
		core.set_pack("P12" if id in [3,6] or index==7 else "P03+P04")
		if id!=1: core.advance(.20)
		core.begin(id,.20 if id==1 else 1.)
		clip = index
		cut_started = false
	caption.text = "F01-0%d    %s" % [id, F01_LABELS[id-1]]
	if index>=6 and not forced_stage:
		var cut: float = [.25,.55,.85][index-6]
		var dest := 6 if index==7 else 5
		if local>=cut and not cut_started:
			core.begin(dest,.28)
			cut_started = true
		caption.text = "F01-0%d    /    %d%% interrupt    →    F01-0%d" % [id,roundi(100*cut),dest]
	core.advance(dt)

const F01_LABELS := ["Snap open","Suspended breath","Compression","Stretch","Implosive close","Shell fracture"]

func _physics_process(dt: float) -> void:
	var t := (tick-roundi(LEAD*60))/60.
	var at_start := tick==roundi(LEAD*60)
	if mode in [0,4]:
		var beat := "Room tone"
		if t>=0.:
			beat = "Vacuum" if t<.55 else ("Contraction" if t<.75 else ("Hold" if t<.80 else ("Refraction" if t<1.05 else "Released")))
			for birth in opens:
				birth.sample(minf(t,1.05))
			if core and t>=.8:
				if tick==roundi((LEAD+.8)*60): core.begin(1,.2)
				core.advance(dt)
			if tick%3==0 or is_equal_approx(t,.8):
				var row := []
				for birth in opens:
					row.append({"host":str(birth.get_parent().name),"scene":birth.scene_file_path,
						"preset":birth.preset,"visible":birth.visible,"duck_db":birth.duck_db,
						"bus_db":AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Environment")),
						"negative_light":birth.get_node("D01").light_energy,"sub_events":birth.sub_count,"wave":birth.get_node("Wave").visible})
				observations.append({"time_s":t,"mounts":row})
		caption.text = "%+.2f s    /    %s    /    %s"%[t,beat,opens[0].preset]
	elif mode==3 and t>=0.:
		stage_frame(t,dt)
	elif mode==1:
		if at_start: specimen.get_child(0).set_active(true)
		caption.text = "Ground ash, chips and fine silt    /    %.2f s"%maxf(0.,t)
	elif mode==2:
		if at_start: specimen.get_child(0).fire()
		caption.text = "Ground contact    /    %.2f s"%maxf(0.,t)
	tick += 1
	if t>=END[mode]:
		if recording:
			if not log_path.is_empty():
				var f := FileAccess.open(log_path,FileAccess.WRITE)
				f.store_string(JSON.stringify(observations,"",true,5))
			set_physics_process(false)
			$RoomTone.stop()
			for birth in opens: birth.get_node("Sub").stop()
			await get_tree().process_frame
			await get_tree().process_frame
			get_tree().quit()
		else: restart()

func _process(_dt: float) -> void:
	pass

func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo): return
	if e.keycode>=KEY_1 and e.keycode<=KEY_5:
		mode = e.keycode-KEY_1
		forced_stage = 0
	elif e.keycode>=KEY_F1 and e.keycode<=KEY_F6:
		mode = 3
		forced_stage = e.keycode-KEY_F1+1
	elif e.keycode==KEY_P and mode==0:
		var presets := BIRTH_PRESETS
		birth_preset = presets[(presets.find(birth_preset)+1)%presets.size()]
	elif e.keycode==KEY_G and core:
		core.set_clay(not core.gray)
		return
	elif e.keycode!=KEY_R: return
	restart()
