extends SceneTree
const SCENE=preload("AtomBenchV04.tscn")
const Scales=preload("res://world_law/physics_scales_v0_4.gd")
const S14=preload("res://art_kit/environment/S14.gd")
var bench
var folder:String
var raw:String
var metal:=false
var draft:=false
var checks:={}
var audit:={"phase_states":[],"perf":{},"projection":{},"bills":{}}
var shots:={}
var args:=OS.get_cmdline_user_args()

func _initialize()->void:run.call_deferred()

func check(label:String,value:bool)->void:
	checks[label]=value
	if not value:printerr("ATOM CHECK FAILED ",label)

func capture(label:String)->void:
	if not metal:return
	for i in 4:await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check("native capture "+label,im.get_size()==Vector2i(1920,1080) and im.save_webp(raw.path_join(label+".webp"),false)==OK)
	shots[label]=true

func point(at:Vector3)->Array:
	var p:Vector2=bench.get_node("Camera").unproject_position(at)
	return [p.x,p.y]

func settle_atoms()->void:
	for m in bench.mounts:
		m.lens.clock=.713
		m.lens.sync_camera()
		m.matter.clock=.713
		m.matter._pose()
		m.lens.set_process(false)
		m.matter.set_process(false)
		m.tear.local_cut.set_process(false)
		m.gravel.set_process(false)
		m.release.set_process(false)
		m.release.lens.set_process(false)

func run()->void:
	var base:=ProjectSettings.globalize_path("res://..").simplify_path()
	folder=args[0] if args.size() and not args[0].begins_with("--") else "docs/art_assets/evidence/atom_bench_v0_4"
	if not folder.is_absolute_path():folder=base.path_join(folder)
	raw=folder.path_join(".work/frames")
	DirAccess.make_dir_recursive_absolute(raw)
	metal=DisplayServer.get_name()!="headless"
	draft="--draft" in args
	if metal:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps=0
	bench=SCENE.instantiate()
	root.add_child(bench)
	bench.manual=true
	bench.reset()
	# Benchmark before framebuffer readbacks, lossless compression and writes.
	if metal and not draft:
		await performance()
		bench.reset()
	settle_atoms()
	var lens=bench.mounts[0].lens
	var matter=bench.mounts[0].matter
	var eye:Camera3D=bench.get_node("Camera")
	check("fixed perspective",eye.projection==Camera3D.PROJECTION_PERSPECTIVE and absf(eye.fov-30.)<.001 and absf(rad_to_deg(asin(eye.global_basis.z.y))-52.5)<.001 and absf(eye.position.distance_to(Vector3(0,.50,-.12))-18.)<.001)
	check("optical atom has zero shadow casters",lens.find_children("*","GeometryInstance3D",true,false).is_empty())
	check("both source rigs mount all seven atom roots",bench.mounts[0].root.get_child_count()==7 and bench.mounts[1].root.get_child_count()==7)
	bench.brazier.set_process(false)
	bench.brazier.get_node("ThermalLight").set_process(false)
	bench.brazier.set_combustion_time(.4)
	var aim:Vector3=bench.FOCUS
	var p:=point(aim)
	var edge:=point(aim+eye.global_basis.x)
	audit.projection={"eye_m":[eye.position.x,eye.position.y,eye.position.z],"focus_px":p,"px_per_m":Vector2(p[0],p[1]).distance_to(Vector2(edge[0],edge[1])),"extent_m":2.45,"pitch_deg":52.5,"fov":30,"distance_m":18.}
	if metal:
		for i in 50:await RenderingServer.frame_post_draw
		var reflect_size:Vector2i=bench.reflection.reflected_view.size
		audit["fire_reflection"]={"pixel_width":reflect_size.x,"pixel_height":reflect_size.y,"reprojection_error_px":bench.reflection_crop_error_px}
		check("cropped fire reflection preserves native source projection",bench.reflection_crop_error_px<.25 and reflect_size.x*reflect_size.y<640*360)
	audit["pillar_receiver_px"]=point(bench.pier.global_position+Vector3.UP*.65)
	await capture("reference")
	bench.show_phase(0)
	settle_atoms()
	check("bare well hides body and radiative light",not matter.visible and matter.light.light_energy==0. and lens.gm>0. and lens.horizon==0.)
	await capture("pinhole")
	var retired=lens.effect
	lens.hide()
	lens.sync_camera()
	if metal:check("hidden compositor disabled and detached",retired!=null and not retired.enabled and lens.effect==null)
	await capture("paired_off")
	lens.show()
	lens.set_wave_state(1.,2.45,0.)
	if metal:check("zero pressure impulse takes no compositor slot",lens.effect==null)
	lens.show()
	for i in 5:
		var s:Dictionary=bench.show_phase(i)
		settle_atoms()
		check("contract phase "+str(i),s.phase_index==i)
		var readout:=s.duplicate()
		readout["lamp_energy"]=matter.light.light_energy
		readout["source_field_G"]=bench.TIERS[i] if i else 1.4
		readout["field_GM"]=lens.gm
		readout["body_radius_scale_m"]=matter.body.scale.x
		audit.phase_states.append(readout)
		await capture("phase"+str(i))
		if i==2:
			var watt:float=matter.light.light_energy
			matter.light.light_energy=0.
			await capture("unlit_melt")
			matter.light.light_energy=watt
		if i==4:
			check("horizon extinguishes actual light and solid",matter.light.light_energy==0. and not matter.light.visible and not matter.body.visible and s.radiative_power_W==0.)
	await time_strips()
	check("density shrinks degenerate core",audit.phase_states[3].radius_m/audit.phase_states[2].radius_m<.52)
	bench.reset()
	var lo:=.9
	var hi:=2.
	for i in 27:
		var mid:=(lo+hi)*.5
		if Scales.evaluate_compression_state(5000000000,mid,0.).horizon_ratio<.45:lo=mid
		else:hi=mid
	var sub:=Scales.evaluate_compression_state(5000000000,(lo+hi)*.5,0.)
	bench.phase_state(bench.mounts[0],sub,(lo+hi)*.5*Scales.G0_M_S2*4.)
	settle_atoms()
	check("open pulsar optical ratio 0.45",absf(sub.horizon_ratio-.45)<.00001 and sub.phase_index==3)
	audit["partial_lens_state"]=sub
	await capture("partial")
	bench.reset()
	bench.mounts[1].lens.set_wave_state(.99,2.45,.99)
	settle_atoms()
	await capture("thermal_refraction")
	bench.show_phase(4)
	bench.pier.position=Vector3(-.56,0,1.08)
	settle_atoms()
	await capture("occ_on")
	lens.hide()
	lens.sync_camera()
	await capture("occ_off")
	if metal:
		var prior:Material=bench.pier.material_override
		var marker:=ShaderMaterial.new()
		var id_shader:=Shader.new()
		id_shader.code="shader_type spatial; render_mode unshaded; uniform float lens_depth; uniform float radius; uniform float ppm; uniform vec2 centre; void fragment(){ float b=length(SCREEN_UV*VIEWPORT_SIZE-centre)/ppm; float front=lens_depth-sqrt(max(0.,radius*radius-b*b)); ALBEDO=(-VERTEX.z<front)?vec3(1.,0.,1.):vec3(.15,.21,.02); }"
		marker.shader=id_shader
		marker.set_shader_parameter("lens_depth",-eye.to_local(aim).z)
		marker.set_shader_parameter("radius",lens.horizon)
		marker.set_shader_parameter("centre",Vector2(p[0],p[1]))
		marker.set_shader_parameter("ppm",audit.projection.px_per_m)
		bench.pier.material_override=marker
		await capture("id_off")
		lens.show()
		lens.sync_camera()
		await capture("id_on")
		bench.pier.material_override=prior
	lens.show()
	bench.phase_pair()
	settle_atoms()
	check("two independently burning sources",bench.mounts.all(func(m):return m.matter.melt_nucleation>.75 and m.matter.light.light_energy>0. and m.lens.gm>0.))
	await capture("suns")
	bench.reset()
	await capture("bonded")
	bench.tear_pair(.22)
	settle_atoms()
	audit["stone_socket_px"]=point(Vector3(bench.rest.origin.x,.012,bench.rest.origin.z))
	audit["timber_socket_px"]=point(Vector3(.03,.43,1.56))
	await capture("lift")
	var excavator=bench.mounts[0]
	audit["fracture"]={"native_parent_count":excavator.shards.library.size(),"convex_fragments":excavator.shards.fragments.size(),
		"planes":excavator.shards.cut_planes.size(),"perimeter_points":excavator.tear.ring.size(),"depth_m":excavator.tear.depth_m}
	check("runtime capped cuts and matched cavity wall",excavator.shards.library.size()==16 and excavator.shards.cut_planes.size()==24 and excavator.tear.saved.size()==2 and excavator.tear.depth_m>.3)
	excavator.shards.hide()
	excavator.tear.local_cut.sample(1.95)
	await capture("cavity")
	excavator.shards.show()
	excavator.shards.sample(.46)
	await capture("flakes")
	for m in bench.mounts:m.tear.local_cut.sample(1.95)
	await capture("sockets")
	audit.fracture["specimens"]=bench.specimen_gallery()
	var variants:Dictionary={}
	for piece in audit.fracture.specimens:variants[piece.parent]=true
	check("sixteen individual stone timber and ice cuts shown",variants.size()==16 and "timber" in excavator.shards.lithologies and "ice" in excavator.shards.lithologies)
	for shelf in 4:
		for piece in audit.fracture.specimens:excavator.shards.fragments[piece.instance].visible=piece.shelf==shelf
		await capture("specimens_%d"%shelf)
	await fracture_sequence()
	for ice:bool in [false,true]:
		bench.setup_support(ice)
		settle_atoms()
		if not ice:await capture("supported")
		var name_:= "ice" if ice else "veil"
		bench.puncture(ice)
		bench.mounts[int(ice)].tear.local_cut.sample(.12)
		bench.mounts[int(ice)].tear.local_cut.set_process(false)
		for i in 3:await physics_frame
		await capture(name_+"_fracture")
		for i in 55:await physics_frame
		bench.mounts[int(ice)].tear.local_cut.sample(1.95)
		await capture(name_+"_open")
		check(name_+" receiver cut without full fracture",bench.mounts[int(ice)].tear.local_cut.centres.size()==1 and bench.frame.is_visible_in_tree())
		check(name_+" broad load stays, dense projectile falls",bench.broad.global_position.y>1.25 and bench.dense.global_position.y<.62)
		audit[name_+"_support"]={"broad_y_m":bench.broad.position.y,"dense_y_m":bench.dense.position.y,"hole_m":.63,"pressures":bench.pressure,"centre_px":point(bench.aperture)}
	var sound_checks:={}
	var duck_samples:={}
	var mix_start:=AudioServer.get_bus_volume_db(S14.bus_index())
	for kind:String in ["cold_impact","molten_burst","horizon_collapse"]:
		bench.reset()
		var slot:=1 if kind=="molten_burst" else 0
		var release=bench.mounts[slot].release
		var source:=Vector3(-.73,1.35 if slot or kind=="horizon_collapse" else .44,0.)
		if kind=="horizon_collapse":audit["release_center_px"]=point(source)
		bench.release_at(slot,kind,source)
		var input:Dictionary=bench.bill(kind)
		audit.bills[kind]=input
		for entry in [["draw",release.delay*.67],["hold",.242],["peak",release.delay+.29],["tail",release.delay+1.63]]:
			if entry[0]=="hold" and kind!="horizon_collapse":continue
			var t:=float(entry[1])
			# Show the physical source through contact/quench; the shock owns ejecta thereafter.
			var m:Dictionary=bench.mounts[slot]
			var stage:=1 if kind=="cold_impact" else (2 if kind=="molten_burst" else 4)
			if entry[0]=="draw":
				var state:Dictionary=bench.state_for(stage)
				m.matter.set_compression_state(state)
				m.matter.add_orbit_shards(0,state.temperature_K)
				m.matter.position.y=state.radius_m*.78 if stage==1 else 0.
				if stage==4:m.lens.set_field_state(32.,state.horizon_radius_m*(1.-smoothstep(0.,.22,t)),state.horizon_ratio,1.55)
			else:
				m.matter.position.y=0.
				m.matter.set_compression_state({})
				m.lens.set_field_state(0.,0.,0.,0.)
			release.sample(t)
			if kind=="horizon_collapse":duck_samples[str(t)]=AudioServer.get_bus_volume_db(S14.bus_index())-mix_start
			settle_atoms()
			if entry[0]=="hold":
				check("three-frame silence before release",release.lens.extent==0. and not release.cloud.visible and not release.fired and is_equal_approx(release.duck_db,-18.) and is_equal_approx(duck_samples[str(t)],-18.))
			await capture(kind+"_"+entry[0])
		sound_checks[kind]={"stream":release.sound.stream.resource_path,"burst_triggered":release.fired}
		check(kind+" has audible cue and settled ground witness",release.fired and release.mark.visible and release.sound.stream!=null)
	check("environment mix restored",S14.requests.is_empty())
	audit["audio"]=sound_checks
	audit["environment_bus_relative_dB"]=duck_samples
	bench.reset()
	for i in 2:
		bench.release_at(i,["horizon_collapse","molten_burst"][i],Vector3(-2.+4.*i,1.15,0.))
		bench.mounts[i].release.sample(.61)
	settle_atoms()
	check("two independent release bills in one viewport",bench.mounts[0].release.fired and bench.mounts[1].release.fired and bench.mounts[0].release.mode!=bench.mounts[1].release.mode)
	if metal:
		var front_a=bench.mounts[0].release.lens.effect
		check("overlapping pressure fronts share one native transport",front_a!=null and front_a==bench.mounts[1].release.lens.effect and front_a.enabled)
	await capture("dual_release")
	if not metal:verify_cut_seeds()
	audit.checks=checks
	audit["renderer"]=RenderingServer.get_video_adapter_name()
	audit["driver"]=RenderingServer.get_current_rendering_driver_name()
	audit["window_px"]=[root.size.x,root.size.y]
	var native:=root.get_visible_rect().size
	audit["resolution"]=[native.x,native.y]
	audit["render_scale"]=root.scaling_3d_scale
	audit["source_mounts"]=["TidalGravity","ThermobaricEarth"]
	audit["frames"]=shots.keys()
	var file:=FileAccess.open(folder.path_join("atom_bench_v0_4_audit.json" if metal else ".work/headless.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(audit,"  ")+"\n")
	file.close()
	var status:=int(false in checks.values())
	if metal:
		var output:=[]
		var code:=OS.execute("/usr/bin/python3",[ProjectSettings.globalize_path("res://art_lab/atom_bench_v0_4/assemble_atom_bench_boards.py"),folder],output,true)
		if code:printerr(output)
		status=maxi(status,int(code!=0))
	for player:AudioStreamPlayer3D in bench.find_children("*","AudioStreamPlayer3D",true,false):
		if player.finished.is_connected(player.play):player.finished.disconnect(player.play)
		player.stop()
	if metal:await create_timer(.52).timeout
	bench.free()
	for i in 6:await process_frame
	print("ATOM RESULT ",JSON.stringify(checks))
	quit(status)

func performance()->void:
	check("native 1080p Metal",RenderingServer.get_current_rendering_driver_name()=="metal" and root.get_texture().get_size()==Vector2(1920,1080) and root.get_visible_rect().size==Vector2(1920,1080) and is_equal_approx(root.scaling_3d_scale,1.))
	bench.brazier.set_process(true)
	bench.brazier.get_node("ThermalLight").set_process(true)
	var target:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(target,true)
	for label:String in ["presentation_only","calibration","two_hot_fields","two_releases","infall_and_ionization"]:
		bench.reset()
		var empty:=label=="presentation_only"
		bench.visible=not empty
		bench.reflection.reflected_view.render_target_update_mode=SubViewport.UPDATE_DISABLED if empty else SubViewport.UPDATE_ALWAYS
		bench.get_node("Camera").environment=Environment.new() if empty else null
		if label=="two_hot_fields":bench.phase_pair()
		elif label=="infall_and_ionization":bench.start_transition()
		elif label=="two_releases":
			bench.release_at(0,"horizon_collapse",Vector3(-2.,1.2,0))
			bench.release_at(1,"molten_burst",Vector3(2.,1.2,0))
		for m in bench.mounts:
			m.matter.set_process(true)
			m.lens.set_process(true)
			m.release.set_process(false)
		var times:Array[float]=[]
		var gpu:Array[float]=[]
		var last:=0
		var peak:=0.
		for i in 481:
			if label=="infall_and_ionization":bench.sample_transition(2.25+.15*sin(i*.027),1./60.,i/60.)
			if label=="two_releases":
				for m in bench.mounts:m.release.sample(.49+.17*sin(i*.027))
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if i>120:
				times.append((now-last)*.001)
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(target))
				peak=maxf(peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.)
			last=now
		times.sort()
		gpu.sort()
		var median:=(times[179]+times[180])*.5
		var late:=0
		for wall_ms in times:
			if wall_ms>14.7:late+=1
		var report:={"median_ms":median,"p95_ms":times[341],"max_ms":times[-1],"gpu_median_ms":gpu[180],"peak_vram_mib":peak,
			"over_14_7_ms_frames":late,"all_frames_within_14_7_ms":late==0,"p95_within_14_7_ms":times[341]<=14.7,
			"window_focused":DisplayServer.window_is_focused(),"warmup":120,"samples":360}
		if empty:audit["presentation_only"]=report
		else:
			audit.perf[label]=report
			check(label+" median within 14.7 ms",median<=14.7)

func time_strips()->void:
	bench.start_transition()
	var m:Dictionary=bench.mounts[0]
	var records:Array=[]
	var lamp_curve:Array=[]
	var heartbeat_curve:Array[float]=[]
	var peak_ion:=0.
	var peak_fume:=0.
	var sample_count:int=bench.loading_knots.size()
	for tick in range((sample_count-1)*12+1):
		var t:=tick/60.
		var s:Dictionary=bench.sample_transition(t,1./60.)
		if tick<=60:lamp_curve.append(m.matter.light.light_energy)
		if s.degenerate_crush>.15 and s.degenerate_crush<.85:heartbeat_curve.append(m.matter.heartbeat)
		peak_ion=maxf(peak_ion,m.products.rates.w)
		peak_fume=maxf(peak_fume,m.products.rates.y)
		if tick%12:continue
		var k:=tick/12
		var casting:=0
		for stone in m.matter.draws:
			casting+=int(stone.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if s.radiative_power_W>0. or s.degenerate_crush>.001:check("luminous shell casts no shadow "+str(k),casting==0)
		var reading:=s.duplicate()
		reading.merge({"seconds":t,"tick":tick,"heartbeat":m.matter.heartbeat,"radius_drawn_m":m.matter.body.scale.x,
			"shadow_casters":casting,"lamp":m.matter.light.light_energy,"grain_count":m.gravel.active_count,
			"remaining_shard_kg":bench.fragment_masses.duplicate(),"ablated_kg":bench.ablated_kg,"split":bench.widest_split,
			"products":[m.products.rates.x,m.products.rates.y,m.products.rates.z,m.products.rates.w],
			"bus_dB":AudioServer.get_bus_volume_db(S14.bus_index()),"air_cutoff_hz":m.matter.air_filter.cutoff_hz if m.matter.air_filter else 20000.},true)
		records.append(reading)
		await capture("step_%02d"%k)
	audit["time_strip"]=records
	audit["lamp_curve_60hz"]=lamp_curve
	audit["heartbeat_curve_60hz"]=heartbeat_curve
	var beats:=0
	for i in range(1,heartbeat_curve.size()-1):
		if heartbeat_curve[i]>1. and heartbeat_curve[i-1]<heartbeat_curve[i] and heartbeat_curve[i]>=heartbeat_curve[i+1]:beats+=1
	audit["crush_pulses"]=beats
	check("two to three resolved expansions at 60 Hz",beats in [2,3])
	var biggest_step:=0.
	for tick in range(1,lamp_curve.size()):
		biggest_step=maxf(biggest_step,lamp_curve[tick]-lamp_curve[tick-1])
	check("lamp ramp monotonic and largest 60 Hz increment below 7 percent of full scale",biggest_step<.07*lamp_curve[-1] and lamp_curve==duplicate_sorted(lamp_curve))
	var remaining:=0.
	for kg in bench.fragment_masses:remaining+=kg
	check("Roche fragments erode over multiple frames and preserve measured mass",records[12].ablated_kg>records[8].ablated_kg and records[18].ablated_kg>records[12].ablated_kg and absf(remaining+bench.ablated_kg-12.)<.0001 and bench.widest_split>.9)
	check("only cold opaque rock casts a shadow",records[0].shadow_casters>0 and records[0].lamp==0.)
	check("heartbeat grows after a contraction and recedes again",records[6].radius_drawn_m>records[5].radius_drawn_m*1.18 and records[7].radius_drawn_m<records[6].radius_drawn_m*.90)
	check("nucleation targets at exact 12 physics steps",absf(records[0].melt_nucleation)<.001 and absf(records[1].melt_nucleation-.15)<.001 and absf(records[2].melt_nucleation-.35)<.001 and absf(records[3].melt_nucleation-.55)<.001 and absf(records[4].melt_nucleation-.78)<.001 and records[5].melt_nucleation>.999)
	check("derivative-driven smoke and ion spray",peak_fume>.20 and peak_ion>.20)
	check("closed horizon zero radiance and no opaque draw",records[-1].lamp==0. and records[-1].horizon_closure==1. and not m.matter.body.is_visible_in_tree())
	check("redshift damps high frequencies continuously",records[14].air_cutoff_hz>records[16].air_cutoff_hz and absf(records[-1].air_cutoff_hz-530.)<1.)
	check("ablation from both source lanes uses one grain draw",m.gravel.active_count>=300 and m.gravel.find_children("*","MultiMeshInstance3D",true,false).size()==1)
	var test:Dictionary=bench.state_for(0)
	m.products.reset_state(test)
	for i in 12:
		test=Scales.evaluate_compression_state(roundi((1.+i)*1.e6),.30,0.)
		test["vapor_mass_kg"]=i*.01
		m.products.update_state(test,1./60.)
	check("compaction dust and steam respond to separate inputs",m.products.rates.x>.12 and m.products.rates.z>.12)

func duplicate_sorted(values:Array)->Array:
	var copy:=values.duplicate()
	copy.sort()
	return copy

func cut_digest(atom,seed_value:int,group:String)->String:
	atom.configure(seed_value,1,1.,Vector3.UP,group)
	var hasher:=HashingContext.new()
	hasher.start(HashingContext.HASH_SHA256)
	hasher.update(atom.fragments[0].mesh.get_faces().to_byte_array())
	return hasher.finish().hex_encode()

func verify_cut_seeds()->void:
	var chips=bench.mounts[0].shards
	var seen:Dictionary={}
	var first:=""
	for i in 128:
		var digest:=cut_digest(chips,13713+131*i,["stone","timber","ice"][i%3])
		seen[digest]=true
		if i==0:first=digest
	var repeats:bool=cut_digest(chips,13713,"stone")==first
	audit["cut_seed_sweep"]={"event_count":128,"unique_mesh_sha256":seen.size(),"same_seed_replay":repeats}
	check("128 distinct clipped mesh geometries with deterministic replay",seen.size()==128 and repeats)

func fracture_sequence()->void:
	bench.start_transition()
	var m:Dictionary=bench.mounts[0]
	var mass_mg:=310000000
	var g:float=bench._field_for("temperature_K",2050.,mass_mg)
	var input:=Scales.evaluate_compression_state(mass_mg,g,0.)
	bench.phase_state(m,input,g*Scales.G0_M_S2*4.)
	var readings:=[]
	for tick in 193:
		var t:=tick/60.
		bench._feed(m,input,t,g,1./60.)
		m.matter.clock=t
		m.matter._pose()
		if tick not in [30,87,192]:continue
		readings.append({"seconds":t,"remaining_kg":12.-bench.ablated_kg,"grain_count":m.gravel.active_count,"split":bench.widest_split})
		await capture("roche_"+str(readings.size()))
	audit.fracture["infall"]=readings
	check("same twelve daughters progress from intact pairs to separated eroding masses",readings[0].remaining_kg>11.99 and readings[2].remaining_kg<6. and readings[2].grain_count>=300 and readings[1].split>readings[0].split)
	bench.reset()
