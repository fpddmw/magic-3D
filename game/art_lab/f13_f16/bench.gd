extends Node3D

var composition = preload("composition.gd").new(JSON.parse_string(
	FileAccess.get_file_as_string("res://art_lab/f13_f16/recipes/v1_guard.json")).composition)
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
	net = composition.mount("net", self)
	mark = composition.mount("mark", self)
	mark.observe("H08-01", mark.global_transform)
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
		net.get_node("PathPulse").launch(["middle"],.85)
		net.pull("middle",1,1)
		net.advance(p-.05)
		net.get_node("PathPulse").launch(["middle"],.85)
		results.append({"percent":percent,"sample":"approach","net":composition.net_snapshot(net)})
		net.advance(.04)
		mark.advance(p)
		await record(percent,"before")
		net.receive({"kind":"H06-03","edge":"middle","at":net.edges.middle.front*.50,"duration":1.0})
		mark.retract(1, mark.front*.5)
		await record(percent,"cut")
		net.advance(.42)
		mark.advance(.42)
		await record(percent,"retreat")
		net.advance(.59)
		mark.advance(.59)
		await record(percent,"end")
	await surface_samples()
	await branch_handoffs()
	check_routes()
	await isolated_carriers()
	await reuse_samples()
	var f := FileAccess.open(shots.path_join("interrupt.trace.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(results,"\t"))
	f.close()
	get_tree().quit()

func record(percent: int, sample_name: String) -> void:
	results.append({"percent":percent,"sample":sample_name,"net":composition.net_snapshot(net),"sigil":mark.snapshot()})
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
			mark.free()
			mark = composition.mount("mark", self)
			mark.position = Vector3(0, 1.03, 0)
			mark.scale = Vector3.ONE * 1.4
			mark.observe("H08-01", mark.global_transform)
			mark.reserve(.55)
			if clip!="F16-01":
				mark.enter("F16-01",.01)
				mark.advance(.02)
			mark.enter(clip,1)
			mark.advance(p)
			if p == .55:
				mark.rotation = Vector3.ZERO
				mark.conform(0)
				camera.position = Vector3(0, 1.05, 6)
				camera.look_at(mark.position)
				camera.size = 2.85
				await shot(clip)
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
				net.get_node("PathPulse").launch([id],1.0)
			if clip=="F13-04": net.pull(id,1.0,1.0)
			var exit_signal := {"kind":"H06-03","edge":id,"at":.50,"duration":1.0}
			if clip=="F13-05": net.receive(exit_signal)
			net.advance(p)
			if p == .55:
				var focus: Vector3 = net.attachment(id, 0).lerp(net.attachment(id, 1), .5)
				camera.position = focus + Vector3(0, .65, 6)
				camera.look_at(focus)
				camera.size = 2.25
				for key in net.edges:
					net.get_node("Carrier/"+key).visible = key == id
				await shot(clip)
				if clip == "F13-03":
					var invisible := ShaderMaterial.new()
					invisible.shader = preload("empty_palm.gdshader")
					net.get_node("Carrier/"+id).material_override = invisible
					await shot("X_path_pulse")
			var before: Dictionary=composition.net_snapshot(net)
			if clip in ["F13-01","F13-02"]: exit_signal.at=before.edges[id].front*.5
			net.receive(exit_signal)
			var handoff: Dictionary=composition.net_snapshot(net)
			net.advance(.12)
			results.append({"branch_clip":clip,"p":p,"edge":id,"before":before,"handoff":handoff,"after":composition.net_snapshot(net)})
		rebuild()
		reveal_all()
		net.get_node("PathPulse").launch(["middle"],1.0)
		net.advance(p)
		net.receive({"kind":"H06-03","edge":"stem","at":.46,"duration":.7})
		results.append({"lost_trunk":p,"after":composition.net_snapshot(net)})


func check_routes() -> void:
	rebuild()
	reveal_all()
	var pulse = net.get_node("PathPulse")
	var discontinuous: bool = pulse.launch(["upper", "middle"], 1)
	var unknown: bool = pulse.launch(["absent"], 1)
	pulse.launch(["stem", "middle"], 1)
	net.advance(.3)
	net.receive({"kind": "H06-02", "edge": "middle", "suppressed": true, "supply": true})
	var after := composition.net_snapshot(net) as Dictionary
	net.receive({"kind": "H06-03", "edge": "middle", "at": .4, "duration": 1.0})
	net.receive({"kind": "H06-01", "edge": "middle", "qualified": true, "supply": true})
	results.append({"route_controls": true, "discontinuous_admitted": discontinuous,
		"unknown_admitted": unknown, "on_future_edge_loss": after,
		"stale_grant_admitted": pulse.launch(["stem", "middle"], 1)})
	rebuild()
	net.draw_edge("stem", 1)
	net.advance(.25)
	net.receive({"kind": "H06-03", "edge": "stem", "at": .9, "duration": 1.0})
	results.append({"cut_beyond_front": composition.net_snapshot(net).edges.stem})

func isolated_carriers() -> void:
	net.free()
	mark.free()
	net = composition.mount("net", self, false)
	mark = composition.mount("mark", self, false)
	mark.hide()
	net.appearance("P18", "cord")
	net.receive({"kind": "H06-01", "edge": "stem", "qualified": true, "supply": true})
	net.draw_edge("stem", 1)
	net.advance(.55)
	var focus: Vector3 = net.attachment("stem", 0).lerp(net.attachment("stem", 1), .5)
	camera.position = focus + Vector3(0, .65, 6)
	camera.look_at(focus)
	camera.size = 2.25
	await shot("solo_F13-01")
	net.hide()
	mark.show()
	mark.position.y = 1.03
	mark.scale = Vector3.ONE * 1.4
	mark.observe("H08-01", mark.global_transform)
	mark.enter("F16-01", 1)
	mark.advance(.55)
	camera.position = Vector3(0, 1.05, 6)
	camera.look_at(mark.position)
	camera.size = 2.85
	await shot("solo_F16-01")
	results.append({"isolated": {"net": net.scene_file_path, "mark": mark.scene_file_path,
		"birth_curve": net.birth_curve.resource_path, "exit_curve": net.exit_curve.resource_path},
		"bare_fronts": [net.edges.stem.front, mark.front],
		"effect_count": int(net.has_node("PathPulse")) + int(mark.has_node("PathPulse")),
		"overlay_count": int(net.path_sample("stem").mesh.material_overlay != null)
			+ int(mark.path_sample("stroke").mesh.material_overlay != null)})

func reuse_samples() -> void:
	net.hide()
	mark.hide()
	get_children().filter(func(n): return n is DirectionalLight3D)[0].shadow_enabled = true
	var hosts = preload("surface_hosts.tscn").instantiate()
	add_child(hosts)
	for key in ["slab", "block", "wall"]:
		hosts.get_node(key).hide()
	for key in ["slab", "block", "wall"]:
		var stone = hosts.get_node(key)
		stone.show()
		var socket: Marker3D = stone.get_node("Sample")
		var stamp = composition.mount("mark", socket)
		var pulse = stamp.get_node("PathPulse")
		camera.size = 3.4
		camera.global_position = stone.get_node("Eye").global_position
		camera.look_at(socket.global_position)
		stamp.enter("F16-01", 1)
		stamp.advance(.6)
		await shot("host_" + key + "_empty")
		var denied: bool = not pulse.launch(["stroke"], 1)
		var unsampled: Dictionary = stamp.snapshot()
		stamp.observe("H08-01", socket.global_transform)
		stamp.enter("F16-01", 1)
		stamp.advance(1)
		stamp.enter("F16-02", 1)
		await shot("host_" + key + "_base")
		var launched: bool = pulse.launch(["stroke"], 1)
		stamp.advance(.55)
		await shot("host_" + key + "_live")
		var heads: Array = pulse.rendered_heads("stroke")
		var last: Vector3 = stamp.global_position
		stone.position += Vector3(4, 0, 0)
		var unsampled_drift: float = stamp.global_position.distance_to(last)
		stamp.observe("H08-02", socket.global_transform, .72, .55)
		var lost_heads: Array = pulse.rendered_heads("stroke")
		stamp.observe("H08-02", socket.global_transform)
		var normal := socket.global_basis.z.normalized()
		results.append({"host": key, "carrier": stamp.scene_file_path, "effect": pulse.scene_file_path,
			"sample_node": str(socket.get_path()), "normal": [normal.x, normal.y, normal.z],
			"unsampled": unsampled, "denied_without_sample": denied, "launched": launched, "heads": heads,
			"lost_heads": lost_heads, "drift_before_loss_m": unsampled_drift, "drift_m": stamp.global_position.distance_to(last),
			"denied_after_loss": not pulse.launch(["stroke"], 1), "in_flight_after_loss": pulse.packets.size()})
		stone.position -= Vector3(4, 0, 0)
		await shot("host_" + key + "_lost")
		stamp.get_node("Carrier/SevenCuts").material_overlay = null
		await shot("host_" + key + "_lost_control")
		stamp.free()
		stone.hide()
	hosts.free()
