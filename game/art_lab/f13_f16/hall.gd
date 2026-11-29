extends Node3D

const POST = preload("res://art_lab/f13_f16/gatepost.glb")
const Palm = preload("res://art_lab/f13_f16/palm.gd")
const Masonry = preload("res://art_lab/field_study/masonry.gd")
const SOUNDS := {"burin":preload("res://art_lab/f13_f16/burin.wav"),"thread":preload("res://art_lab/f13_f16/thread.wav"),
	"part":preload("res://art_lab/f13_f16/part.wav"),"receipt":preload("res://art_lab/f13_f16/receipt.wav"),"vault":preload("res://art_lab/f13_f16/vault.wav")}
var composition
var score: Dictionary
var trace_path := ""
var events: Array = []
var samples: Array = []
var queue: Array = []
var net
var seal
var keeper := Palm.new()
var camera := Camera3D.new()
var terminal_marks := {}
var posts := {}
var stone: RigidBody3D
var sensor: Area3D
var sensor_spent := false
var base_route: Array = []
var t := 0.0
var tick := 0
var initialized := false
var camera_from := Vector3.ZERO
var focus_from := Vector3.ZERO
var camera_to := Vector3.ZERO
var focus_to := Vector3.ZERO
var focus := Vector3.ZERO
var dolly_t := 0.0
var dolly_s := 1.0
var caption := Label.new()
var caption_box := PanelContainer.new()

func vec(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])

func coords(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

func _ready() -> void:
	var recipe := "res://art_lab/f13_f16/recipes/v1_guard.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--recipe="): recipe=arg.trim_prefix("--recipe=")
		if arg.begins_with("--trace="): trace_path=arg.trim_prefix("--trace=")
	score=JSON.parse_string(FileAccess.get_file_as_string(recipe))
	composition = preload("composition.gd").new(score.composition)
	queue=score.events.duplicate(true)
	var stage := preload("res://art_lab/scenes/stage.gd").new()
	add_child(stage)
	add_child(camera)
	camera.fov=score.camera.fov
	camera.position=vec(score.camera.eye)
	focus=vec(score.camera.focus)
	camera.look_at(focus)
	camera_from=camera.position
	camera_to=camera.position
	focus_from=focus
	focus_to=focus
	keeper.composition = composition
	add_child(keeper)
	keeper.position=vec(score.keeper.position)
	keeper.rotation.y=deg_to_rad(score.keeper.yaw)
	net = composition.mount("net", self)
	net.appearance(score.pack,score.shape)
	net.observed.connect(net_event)
	net.get_node("PathPulse").observed.connect(net_event)
	seal = composition.mount("mark", self)
	seal.position=vec(score.seal.position)
	seal.rotation_degrees=vec(score.seal.rotation)
	seal.scale=Vector3.ONE*float(score.seal.scale)
	seal.observe(score.seal.observation, seal.global_transform)
	seal.conform(score.seal.get("wrap",0.0))
	net.track_anchor("source",seal.global_position+Vector3.UP*.012)
	if score.seal.get("post",false):
		make_post(seal.position,score.seal.post_height)
	for term in score.terminals:
		var key := String(term.key)
		var pos := vec(term.position)
		var holder=make_post(pos,term.height)
		var socket := Marker3D.new()
		holder.add_child(socket)
		socket.global_position = pos
		socket.scale = Vector3.ONE * minf(.34,term.height*.22)
		posts[key] = socket
		net.track_anchor(key,pos)
		var inset = composition.mount("mark", socket)
		inset.observe(term.observation, socket.global_transform)
		inset.enter("F16-01",.01)
		inset.advance(.02)
		inset.enter("F16-02",1)
		terminal_marks[key]=inset
	light(vec(score.light),Color("#ead2a7"),2.6,5.5)
	light(Vector3(.2,3,-.85),Color("#a6ccd7"),1.28,6.0)
	if score.has("stone"): make_sensor()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(caption_box)
	caption_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	caption_box.offset_left=58
	caption_box.offset_bottom=-42
	caption_box.grow_vertical=Control.GROW_DIRECTION_BEGIN
	var style := StyleBoxFlat.new()
	style.bg_color=Color(.035,.042,.046,.83)
	style.border_width_left=3
	style.border_color=Color("#b19566")
	style.content_margin_left=18
	style.content_margin_right=20
	style.content_margin_top=8
	style.content_margin_bottom=9
	caption_box.add_theme_stylebox_override("panel",style)
	caption_box.add_child(caption)
	var typeset := SystemFont.new()
	typeset.font_names=PackedStringArray(["PingFang SC","Noto Sans CJK SC","Microsoft YaHei"])
	caption.add_theme_font_override("font",typeset)
	caption.add_theme_font_size_override("font_size",26)
	caption.modulate=Color("#e1dfd7")
	sound("vault",camera.position,-9)
	initialized=true

func light(pos: Vector3, hue: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position=pos
	lamp.light_color=hue
	lamp.light_energy=energy
	lamp.omni_range=reach
	add_child(lamp)

func make_post(face: Vector3,height: float) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.position=Vector3(face.x,0,face.z-.288)
	var post=POST.instantiate()
	holder.add_child(post)
	post.scale=Vector3(1,height/1.47,1)
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://art_lab/f13_f16/dressed_stone.gdshader")
	mat.set_shader_parameter("slate",preload("res://art_kit/slate.jpg"))
	mat.set_shader_parameter("etch",preload("res://art_kit/families/F13_branch_net/P02_color.png"))
	for part in post.find_children("*","MeshInstance3D",true,false): part.material_override=mat
	return holder

func sound(key: String, pos: Vector3, gain: float) -> void:
	if DisplayServer.get_name()=="headless": return
	var voice := AudioStreamPlayer3D.new()
	voice.stream=SOUNDS[key]
	voice.unit_size=6
	voice.volume_db=gain
	add_child(voice)
	voice.global_position=pos
	voice.finished.connect(voice.queue_free)
	voice.play()

func make_sensor() -> void:
	sensor=Area3D.new()
	sensor.collision_layer=0
	sensor.collision_mask=4
	add_child(sensor)
	sensor.position=vec(score.stone.sensor)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=vec(score.stone.zone)
	collision.shape=box
	sensor.add_child(collision)
	sensor.body_entered.connect(contact)
	stone=RigidBody3D.new()
	stone.name="WardStone"
	stone.collision_layer=4
	stone.collision_mask=1
	stone.mass=3.2
	stone.freeze=true
	stone.add_child(MeshInstance3D.new())
	stone.add_child(CollisionShape3D.new())
	Masonry.skin(stone,Vector3(.34,.28,.34),1316,Color("#bdb29c"))
	add_child(stone)
	stone.position=vec(score.stone.origin)

func contact(body: Node3D) -> void:
	if body!=stone || sensor_spent || !initialized: return
	sensor_spent=true
	events.append({"t":t,"event":"body_entered","body":body.name,"world":coords(stone.global_position),
		"sensor":coords(sensor.global_position),"velocity":coords(stone.linear_velocity)})
	for command in score.stone.on_enter:
		var event: Dictionary = command.duplicate(true)
		event.t=t+float(event.get("delay",0))
		queue.append(event)
	queue.sort_custom(func(a,b): return a.t<b.t)

func net_event(kind: String,detail: Dictionary) -> void:
	var item := detail.duplicate(true)
	item.event=kind
	item.t=t
	events.append(item)
	if kind=="separation":
		var edge: String=detail.edge
		var a: Vector3=net.attachment(edge,0)
		var b: Vector3=net.attachment(edge,1)
		sound("part",a.lerp(b,detail.at),-3)
	if kind=="arrival" && terminal_marks.has(detail.to):
		var stamp=terminal_marks[detail.to]
		stamp.reserve(stamp.fill_bind+float(detail.payload.get("share",.35)))
		stamp.enter("F16-03",.76)
		sound("receipt",stamp.global_position,-6)
	if kind=="launch": sound("thread",net.anchor("knot"),-8)

func command(c: Dictionary) -> void:
	match String(c.op):
		"label": caption.text=score.id+"   "+c.text
		"camera":
			camera_from=camera.position
			focus_from=focus
			camera_to=vec(c.eye)
			focus_to=vec(c.focus)
			dolly_t=t
			dolly_s=maxf(.001,c.duration)
		"gesture": keeper.gesture(c.phase,c.duration)
		"mark":
			seal.enter(c.clip,c.duration)
			if c.clip=="F16-01": sound("burin",seal.position,-6)
		"reserve": seal.reserve(c.fill_bind)
		"grant","suppress","cut":
			net.receive(c)
		"draw": net.draw_edge(c.edge,c.duration)
		"pull": net.pull(c.edge,c.strength,c.duration)
		"route": base_route=c.path.duplicate()
		"pulse":
			if !net.get_node("PathPulse").launch(c.get("path",base_route),c.speed,c.get("payload",{})):
				events.append({"event":"denied","t":t,"route":c.get("path",base_route)})
		"stone":
			stone.freeze=false
			stone.linear_velocity=vec(score.stone.velocity)
		"displace":
			var key := String(c.key)
			var prior: Vector3=terminal_marks[key].global_position
			posts[key].get_parent().position+=vec(c.delta)
			terminal_marks[key].observe("H08-01", posts[key].global_transform)
			net.track_anchor(key,terminal_marks[key].global_position)
			events.append({"event":"anchor_pose","t":t,"node":key,"before":coords(prior),"after":coords(terminal_marks[key].global_position)})
	events.append({"t":t,"event":"input","data":c.duplicate(true)})

func _physics_process(delta: float) -> void:
	if !initialized: return
	while !queue.is_empty() && queue.front().t<=t+.00001:
		command(queue.pop_front())
	keeper.advance(delta)
	seal.advance(delta)
	net.advance(delta)
	for inset in terminal_marks.values():
		inset.advance(delta)
	var u := smoothstep(0,1,(t-dolly_t)/dolly_s)
	camera.position=camera_from.lerp(camera_to,u)
	focus=focus_from.lerp(focus_to,u)
	camera.look_at(focus)
	if tick%3==0:
		var sample: Dictionary=composition.net_snapshot(net)
		sample.merge({"t":t,"sigil":seal.snapshot(),"B12":keeper.phase,"palm_gap_m":keeper.palm_gap})
		var received := {}
		for key in terminal_marks: received[key]=terminal_marks[key].fill_bind
		sample["receiver_fill"]=received
		if is_instance_valid(stone): sample.stone=coords(stone.global_position)
		samples.append(sample)
	tick+=1
	t=tick*delta
	if t>=float(score.duration):
		if !trace_path.is_empty():
			var log_file := FileAccess.open(trace_path,FileAccess.WRITE)
			log_file.store_string(JSON.stringify({"recipe":score.id,"bindings":live_bindings(),"physics":ProjectSettings.get_setting("physics/3d/physics_engine"),
				"step_s":delta,"events":events,"samples":samples},"",false,5))
			log_file.close()
		initialized=false
		for voice in find_children("*","AudioStreamPlayer3D",false,false):
			voice.stop()
		get_tree().quit()


func live_bindings() -> Array:
	var result := []
	for carrier in [net, seal, keeper.token] + terminal_marks.values():
		result.append({"carrier": carrier.scene_file_path, "node": str(get_path_to(carrier)),
			"effect": carrier.get_node("PathPulse").scene_file_path,
			"birth_curve": carrier.birth_curve.resource_path, "exit_curve": carrier.exit_curve.resource_path})
	return result
