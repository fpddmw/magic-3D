extends Node3D

const NET = preload("res://art_kit/families/F13_branch_net/F13_branch_net.tscn")
const MARK = preload("res://art_kit/families/F16_sigil/F16_sigil.tscn")
var net
var mark
var camera := Camera3D.new()
var shots := ""
var results := []

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#272e32")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#c8d1d5")
	env.ambient_light_energy=.66
	var world := WorldEnvironment.new()
	world.environment=env
	add_child(world)
	for i in 2:
		var light := DirectionalLight3D.new()
		add_child(light)
		light.rotation_degrees=[Vector3(-35,24,28),Vector3(10,-130,60)][i]
		light.light_energy=[1.6,.78][i]
		light.light_color=[Color("#ffedcf"),Color("#b5d8ea")][i]
	add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=3.65
	camera.position=Vector3(0,1.72,8.6)
	camera.look_at(Vector3(0,1.02,0))
	rebuild()
	if shots.is_empty():
		reveal_all()
	else:
		run.call_deferred()

func rebuild() -> void:
	if is_instance_valid(net): net.free()
	if is_instance_valid(mark): mark.free()
	net=NET.instantiate()
	mark=MARK.instantiate()
	add_child(net)
	add_child(mark)
	mark.hide()
	for id in net.edges:
		net.receive({"kind":"H06-01","edge":id,"qualified":true,"supply":true})

func reveal_all() -> void:
	for id in net.edges: net.draw_edge(id,.05)
	net.advance(.1)

func shot(label: String) -> void:
	await get_tree().process_frame
	RenderingServer.force_draw(false)
	get_viewport().get_texture().get_image().save_png(shots.path_join(label+".png"))

func run() -> void:
	DirAccess.make_dir_recursive_absolute(shots)
	reveal_all()
	for pack in ["clay","P02","P18"]:
		for shape in ["filament","cord","incision"]:
			net.appearance("P18" if pack=="clay" else pack,shape,pack=="clay")
			await shot(pack+"_"+shape)
	net.hide()
	mark.show()
	mark.position.y=1.02
	mark.scale=Vector3.ONE*1.72
	mark.enter("F16-01",1)
	for i in 5:
		mark.advance(.2)
		await shot("stroke_"+str(i+1))
	for percent in [25,55,85]:
		rebuild()
		net.appearance("P18","cord")
		# Frame one growing branch beside the actual seal under interruption.
		net.position=Vector3(-2.37,-.2,0)
		net.draw_edge("stem",.001)
		net.advance(.01)
		net.get_node("Carrier/stem").hide()
		net.draw_edge("middle",1)
		mark.show()
		mark.position=Vector3(1.72,1.03,0)
		mark.scale=Vector3.ONE*1.35
		mark.enter("F16-01",1)
		var p: float = percent/100.0
		net.advance(.01)
		net.launch(["middle"],.85)
		net.pull("middle",1,1)
		net.advance(p-.085)
		net.launch(["middle"],.85)
		results.append({"percent":percent,"sample":"approach","net":net.snapshot()})
		net.advance(.075)
		mark.advance(p)
		await record(percent,"before")
		net.receive({"kind":"H06-03","edge":"middle","at":p*.50,"duration":1.0})
		mark.enter("F16-04",1)
		await record(percent,"cut")
		net.advance(.42)
		mark.advance(.42)
		await record(percent,"retreat")
		net.advance(.59)
		mark.advance(.59)
		await record(percent,"end")
	await surface_samples()
	branch_handoffs()
	var f := FileAccess.open(shots.path_join("interrupt.trace.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(results,"\t"))
	f.close()
	get_tree().quit()

func record(percent: int, sample_name: String) -> void:
	results.append({"percent":percent,"sample":sample_name,"net":net.snapshot(),"sigil":mark.snapshot()})
	await shot("break_%d_%s"%[percent,sample_name])



func surface_samples() -> void:
	net.hide()
	mark.show()
	mark.position=Vector3(0,1.03,0)
	mark.scale=Vector3.ONE*1.58
	mark.enter("F16-01",.01)
	mark.advance(.02)
	for mount in ["slab","wall","relic"]:
		var base := MeshInstance3D.new()
		mark.add_child(base)
		if mount=="relic":
			var drum := CylinderMesh.new()
			drum.top_radius=.96
			drum.bottom_radius=.96
			drum.height=1.70
			drum.radial_segments=96
			base.mesh=drum
			base.position.z=-.963
		else:
			var slab := BoxMesh.new()
			slab.size=Vector3(1.45,1.75,.10)
			base.mesh=slab
			base.position.z=-.053
		var stone := StandardMaterial3D.new()
		stone.albedo_texture=preload("res://art_kit/slate.jpg")
		stone.albedo_color=Color("#a1a7a7")
		base.material_override=stone
		mark.rotation_degrees=Vector3(-90,0,0) if mount=="slab" else Vector3(0,32 if mount=="relic" else 12,0)
		camera.position=Vector3(0,4.9,5.5) if mount=="slab" else Vector3(0,1.72,8.6)
		camera.look_at(Vector3(0,1.03,0))
		mark.conform(1.0 if mount=="relic" else 0.0)
		mark.reserve(.55)
		mark.enter("F16-02",1)
		await shot("mount_"+mount)
		base.free()
	for p in [.25,.55,.85]:
		for clip in ["F16-01","F16-02","F16-03","F16-04"]:
			mark.enter("F16-04",.01)
			mark.advance(.02)
			if clip!="F16-01":
				mark.enter("F16-01",.01)
				mark.advance(.02)
			mark.enter(clip,1)
			mark.advance(p)
			var before: Dictionary=mark.snapshot()
			mark.enter("F16-04",1)
			var handoff: Dictionary=mark.snapshot()
			mark.advance(.125)
			results.append({"clip":clip,"fraction":p,"before":before,"handoff":handoff,"after":mark.snapshot()})

func branch_handoffs() -> void:
	for p in [.25,.55,.85]:
		for clip in ["F13-01","F13-02","F13-03","F13-04","F13-05"]:
			rebuild()
			var id := "stem" if clip=="F13-01" else "middle"
			net.draw_edge("stem",1.0 if clip=="F13-01" else .01)
			if clip!="F13-01": net.advance(.02)
			if id=="middle":
				net.draw_edge(id,1.0 if clip=="F13-02" else .01)
				if clip!="F13-02": net.advance(.02)
			if clip=="F13-03":
				net.launch([id],1.0)
			if clip=="F13-04": net.pull(id,1.0,1.0)
			var exit_signal := {"kind":"H06-03","edge":id,"at":.50,"duration":1.0}
			if clip=="F13-05": net.receive(exit_signal)
			net.advance(p)
			var before: Dictionary=net.snapshot()
			if clip in ["F13-01","F13-02"]: exit_signal.at=before.edges[id].front*.5
			net.receive(exit_signal)
			var handoff: Dictionary=net.snapshot()
			net.advance(.12)
			results.append({"branch_clip":clip,"p":p,"edge":id,"before":before,"handoff":handoff,"after":net.snapshot()})
		rebuild()
		reveal_all()
		net.launch(["middle"],1.0)
		net.advance(p)
		net.receive({"kind":"H06-03","edge":"stem","at":.46,"duration":.7})
		results.append({"lost_trunk":p,"after":net.snapshot()})
