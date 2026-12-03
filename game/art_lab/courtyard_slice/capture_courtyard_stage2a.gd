extends SceneTree
## Native 1080p Metal. On macOS use --embedded --debug for a drawable without a desktop window.
const Scene = preload("CourtyardSlice.tscn")
const Probe = preload("res://art_lab/spell_bench/hdr_probe.gd")
const OUT = "user://courtyard_build/stage2a/"
const REFS = "res://../docs/art_assets/evidence/courtyard_style_frames/"
const TITLES = {"still":"01_still","f03":"02_f03","t3":"03_t3"}
const REFERENCES = {"still":"style_01_still_b","f03":"style_02_f03_release_a","t3":"style_03_t3_omen_semantic_b"}
var desktop_window := DisplayServer.get_name() != "embedded"
var scene
var metrics := {"perf":{}, "captures":{}, "checks":{}}
var draft := false
var output: String

func _initialize() -> void: run.call_deferred()

func verify(label: String, ok: bool) -> void:
	metrics.checks[label]=ok
	if not ok: push_warning("COURTYARD GATE: "+label)

func ticks(count: int) -> void:
	for i in count: await physics_frame

func draws(count: int) -> void:
	for i in count: await RenderingServer.frame_post_draw

func run() -> void:
	if DisplayServer.get_name() == "headless":
		await _verify_capture_inputs()
		return
	draft="--draft" in OS.get_cmdline_user_args()
	var profile_layers := "--profile-layers" in OS.get_cmdline_user_args()
	output=ProjectSettings.globalize_path(OUT)
	for arg in OS.get_cmdline_user_args():
		var folder: String = arg
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
		elif arg.begins_with("--"):
			continue
		if folder.is_relative_path() and not folder.begins_with("res://"):
			folder = "res://../" + folder
		output = ProjectSettings.globalize_path(folder).simplify_path().trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(output)
	var rid:=root.get_viewport_rid()
	for take in ["still","f03","t3"]:
		scene=Scene.instantiate()
		scene.preview_recipe="f03" if take=="still" else take
		scene.playable_mode = false
		root.add_child(scene)
		await ticks(20)
		verify("production actors "+take,scene.valid_assets)
		if take == "still":
			verify("uncapped native Metal presentation", DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED and Engine.max_fps == 0)
			metrics.room_probe_update_mode = scene.lights.reflection_probe.update_mode
			metrics.moon_shadow_batches = scene.moon_batches.shadows.size()
			metrics.sheltered_receiver_batches = scene.moon_batches.shelter_receivers.size()
		if take=="still":
			var px:float=scene.lens.measure_actor_screen_height_px(scene.get_node("MageSpawn").global_position,1.8)
			metrics.mage_px_height_1080p=px
			verify("mage scale",px>=110 and px<=140)
			var data:LightmapGIData=scene.gi.light_data
			metrics.lightmap_bound_meshes=data.get_user_count()
			metrics.lightmap_source_meshes=data.get_meta("source_mesh_count")
			var sidecar:=ConfigFile.new()
			var exr_path="res://art_lab/courtyard_slice/lightmaps/courtyard_slice.exr"
			sidecar.load(exr_path+".import")
			var atlas:=load(exr_path) as TextureLayered
			metrics.lightmap_import={"native_width":atlas.get_width(),"native_height":atlas.get_height(),"layers":atlas.get_layers(),"mipmaps":atlas.has_mipmaps(),"compress_mode":sidecar.get_value("params","compress/mode"),"importer":sidecar.get_value("remap","importer"),"quality":"Medium","bounces":scene.gi.bounces,"max_atlas_size":scene.gi.max_texture_size}
			verify("compressed EXR array with native mip chain",atlas.has_mipmaps() and metrics.lightmap_import.compress_mode==2 and maxi(atlas.get_width(),atlas.get_height())==2048)
			metrics.buried_floor_triangles_removed=data.get_meta("buried_floor_triangles_removed")
			var probes:Dictionary=data.get("probe_data")
			var points:PackedVector3Array=probes.points
			var bounds:AABB=probes.bounds
			metrics.probe_count=points.size()
			metrics.probe_bounds={"min":vec(bounds.position),"max":vec(bounds.end)}
			var max_grid_error:=0.
			for marker:Node3D in scene.gi.get_children():
				var nearest:=INF
				for point in points: nearest=minf(nearest,marker.position.distance_to(point))
				max_grid_error=maxf(max_grid_error,nearest)
			metrics.max_explicit_probe_error_m=max_grid_error
			verify("native atlas, walk planes and 75 spatial probes",data.get_user_count()>1 and scene.gi.get_child_count()==75 and max_grid_error<.01 and metrics.buried_floor_triangles_removed>0)
			var c:Camera3D=scene.lens.camera
			verify("signed camera and native rendering",is_equal_approx(c.fov,30.) and is_equal_approx(scene.lens._pitch,52.5) and is_equal_approx(scene.lens.distance,18.) and is_equal_approx(scene.lens.yaw_degrees,11.) and is_equal_approx(root.scaling_3d_scale,1.) and RenderingServer.get_current_rendering_method()=="forward_plus" and RenderingServer.get_current_rendering_driver_name()=="metal")
			verify("dynamic moon and medium three-bounce bake",scene.lights.moonlight.light_bake_mode==Light3D.BAKE_DYNAMIC and scene.gi.quality==LightmapGI.BAKE_QUALITY_MEDIUM and scene.gi.bounces==3)
			metrics.still_camera={"fov":c.fov,"pitch":scene.lens._pitch,"distance_m":scene.lens.distance,"yaw":scene.lens.yaw_degrees,"focus":vec(scene.lens.focus_offset)}
			metrics.lightmap_import.directional_direct = "Real-time, dynamic moon. Three-bounce indirect lighting and dynamic probes are stored in the native bake."
			metrics.quality=scene.lights.audit_render_quality(scene)
			verify("full render quality",metrics.quality.ok)
			await draws(12)
		else:
			scene.start_spell()
			for i in 160:
				await physics_frame
				if take=="f03" and scene.stage.readout_presentation().get("visible_segments",0)>0: break
				if take=="t3" and i>=110 and not scene.stage.readout_bus.latest(&"compression_phase").is_empty(): break
			scene.capture_hold=true
			scene.runner.set_physics_process(false)
			scene.mage.set_physics_process(false)
			scene.knight.set_physics_process(false)
			await draws(5)
		# Time the live workload before framebuffer copies or diagnostic geometry toggles.
		if profile_layers:
			metrics.perf[take] = await _profile_layers()
			scene.interrupt_spell()
			scene.queue_free()
			await process_frame
			continue
		if not draft:
			metrics.perf[take]=await performance(rid)
		var pic:=root.get_texture().get_image()
		verify("native 1080p "+take,pic.get_size()==Vector2i(1920,1080))
		var tag:String=TITLES[take]
		pic.save_png(output+tag+".png")
		_board(pic,take)
		if take=="still":
			metrics.still_env_hsv=hsv(pic)
			var before:Dictionary=await hdr()
			var readings := [before]
			for phase in 2:
				await draws(7)
				var later := await hdr()
				readings.append(later)
				if later.peak_rgb>before.peak_rgb:
					before=later
			metrics.still_hdr_phases=readings
			metrics.still_all_sources_linear=before
			# Mask emitters/actors/water only. Keep all four warm lights and moon on the stone.
			var layers:={}
			for branch in [scene.mage,scene.knight,scene.get_node("WaterChannelZone"),scene.get_node("Braziers")]:
				var nodes=branch.find_children("*","GeometryInstance3D",true,false)
				if branch is GeometryInstance3D:nodes.append(branch)
				for geom:GeometryInstance3D in nodes:
					layers[geom]=geom.layers
					geom.layers=0
			await draws(8)
			metrics.non_magic_stone_hdr=await hdr()
			for geom:GeometryInstance3D in layers:geom.layers=layers[geom]
			metrics.non_magic_max_linear_rgb=before.peak_rgb
			verify("whole still below glow",before.peak_rgb<1.35 and before.peak_rgb>0.)
			verify("stone below glow",metrics.non_magic_stone_hdr.peak_rgb>0 and metrics.non_magic_stone_hdr.peak_rgb<1.35)
			verify("still palette",metrics.still_env_hsv.saturation_median<=.25 and metrics.still_env_hsv.value_p95<=.65 and metrics.still_env_hsv.pure_black_pixels==0)
			await draws(8)
		if take=="t3":
			var framing:=_frame_bounds()
			metrics.omen_framing=framing
			metrics.omen_eye_m=vec(scene.lens.camera.global_position)
			metrics.omen_fov_deg=scene.lens.camera.fov
			verify("interior omen eye and indigo sky",absf(scene.lens.camera.global_position.x)<12 and absf(scene.lens.camera.global_position.z)<12 and is_equal_approx(scene.lens._pitch,scene.home_pitch_degrees) and scene.lights.world_environment.environment.background_mode==Environment.BG_SKY)
			verify("full umbra and corona within 8–92 percent",framing.eclipse[0]>=.08 and framing.sigil[0]>=.08 and framing.eclipse[1]<=.92 and framing.sigil[1]<=.92)
			metrics.t3_field=scene.stage.readout_bus.latest(&"compression_phase")
			verify("funded compression with pooled presentation",not metrics.t3_field.is_empty() and scene.stage.runtime_allocations_during_cast==0)
		var lens_stack: Compositor = scene.lens.camera.compositor
		var scene_stack: Compositor = scene.lights.world_environment.compositor
		var active_passes := 0
		for stack in [lens_stack, scene_stack]:
			if stack:
				active_passes += stack.compositor_effects.filter(func(effect): return effect and effect.enabled).size()
		metrics.captures[take]={"pitch":scene.lens._pitch,"focus_rig_m":vec(scene.lens.global_position),
			"window_focused":root.has_focus() if desktop_window else null,"takeover_energy":scene.lights.spell_light.light_energy,
			"mirror_raster_px":[scene.reflection.reflected_view.size.x, scene.reflection.reflected_view.size.y],
			"active_compositor_effects":active_passes,"canonical_dag":scene.runner != null}
		if take=="t3": await sky_aperture_test(pic)
		if take=="f03":
			scene.capture_hold=false
			scene.runner.set_physics_process(true)
			scene.mage.set_physics_process(true)
			scene.knight.set_physics_process(true)
			await ticks(106)
			var contact:Dictionary=scene.props.receipts
			metrics.f03_contact=contact.duplicate(true)
			verify("funded front delivers a contact receipt",contact.get("front_propagation",0)+contact.get("impulse_delivery",0)+contact.get("world_contact",0)>0)
		if take=="still": await doorway_test()
		scene.interrupt_spell()
		scene.queue_free()
		await process_frame
		await process_frame
	if profile_layers:
		var trace := FileAccess.open(output + "layer_timings.json", FileAccess.WRITE)
		trace.store_string(JSON.stringify(metrics.perf, "  ") + "\n")
		quit()
	else:
		_write()


func _profile_layers() -> Dictionary:
	var result := {}
	var env: Environment = scene.lights.world_environment.environment
	var mirror: Node = scene.reflection
	var moon: DirectionalLight3D = scene.lights.moonlight
	var probe: ReflectionProbe = scene.lights.reflection_probe
	var season := ["reference", "render_without_present", "masonry", "unshaded", "reflection_cache",
		"water", "room_probe", "transparent_overlays", "fog", "shadows", "glow",
		"bare_scene", "presentation_only", "reference_repeat"]
	if scene.stage.cast_active:
		season.insert(4, "spell_renderables")
	# Leave all native rendering and animated media running. Freeze the pose
	# while toggling layers so physics cannot rebind/re-enable the mirror.
	var held: bool = scene.capture_hold
	scene.capture_hold = true
	for layer in season:
		var restore: Array[Callable] = []
		if layer in ["reflection_cache", "water", "bare_scene", "presentation_only"]:
			override_for_sample(mirror, &"process_mode", Node.PROCESS_MODE_DISABLED, restore)
			override_for_sample(scene.reflection.reflected_view, &"render_target_update_mode", SubViewport.UPDATE_DISABLED, restore)
		if layer in ["water", "bare_scene"]:
			override_for_sample(scene.water, &"visible", false, restore)
		if layer in ["fog", "bare_scene"]:
			override_for_sample(env, &"volumetric_fog_enabled", false, restore)
		if layer in ["shadows", "bare_scene"]:
			override_for_sample(moon, &"shadow_enabled", false, restore)
		if layer in ["glow", "bare_scene"]:
			override_for_sample(env, &"glow_enabled", false, restore)
		if layer in ["bare_scene", "spell_renderables"]:
			override_for_sample(scene.stage, &"visible", false, restore)
		if layer == "masonry":
			override_for_sample(scene.masonry, &"visible", false, restore)
		if layer == "unshaded":
			override_for_sample(root, &"debug_draw", Viewport.DEBUG_DRAW_UNSHADED, restore)
		if layer == "room_probe":
			override_for_sample(probe, &"visible", false, restore)
		if layer == "transparent_overlays":
			for particle in scene.find_children("*", "GPUParticles3D", true, false):
				override_for_sample(particle, &"visible", false, restore)
			for burner in scene.get_node("Braziers").get_children():
				for tongue in burner.tongues:
					override_for_sample(tongue, &"visible", false, restore)
		if layer == "presentation_only":
			override_for_sample(root, &"disable_3d", true, restore)

		scene.moon_batches.update_receivers(scene.lens.camera, moon)
		await draws(64)
		var samples: Array[float] = []
		var without_present: bool = layer == "render_without_present"
		var focused := 0
		var peak_tris := 0
		if without_present:
			RenderingServer.render_loop_enabled = false
			RenderingServer.force_sync()
			root.get_texture().get_image()
		var last := Time.get_ticks_usec()
		var start := last
		for i in 120:
			if without_present:
				await process_frame
				RenderingServer.force_draw(false, 0.)
			else:
				await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			samples.append((now - last) * .001)
			last = now
			focused += int(root.has_focus())
			peak_tris = maxi(peak_tris, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		if without_present:
			RenderingServer.force_sync()
			# One completed GPU readback drains the batch. Its cost is in the
			# fenced mean only, outside the 120 submission intervals.
			root.get_texture().get_image()
			RenderingServer.render_loop_enabled = true
		var elapsed := (Time.get_ticks_usec() - start) * .001
		samples.sort()
		result[layer] = {"median_ms":(samples[59]+samples[60])*.5, "p95_ms":samples[113],
			"primitives":peak_tris, "focused_frames":focused, "sample_frames":120,
			"mean_ms_including_end_fence":elapsed/120. if without_present else null}
		for undo in restore:
			undo.call()
		scene.moon_batches.update_receivers(scene.lens.camera, moon)
	scene.capture_hold = held
	print("COURTYARD LAYERS ", scene.preview_recipe, " ", JSON.stringify(result))
	return result

func override_for_sample(object: Object, property: StringName, value: Variant, restore: Array[Callable]) -> void:
	restore.append(object.set.bind(property, object.get(property)))
	object.set(property, value)

func vec(p:Vector3)->Array: return [p.x,p.y,p.z]

func _frame_bounds() -> Dictionary:
	var camera:Camera3D=scene.lens.camera
	var screen:=root.get_visible_rect().size
	var intervals:={"eclipse":[INF,-INF],"sigil":[INF,-INF]}
	for i in 128:
		var a:=TAU*i/128.
		var sample={"eclipse":scene.cast_aim + Vector3.UP * 2.15 + (camera.global_basis.x*cos(a)+camera.global_basis.y*sin(a))*1.92,
			"sigil":scene.mage.global_position+Vector3(cos(a),.015,sin(a))*2.25}
		for k in sample:
			var sy:=camera.unproject_position(sample[k]).y/screen.y
			intervals[k][0]=minf(intervals[k][0],sy)
			intervals[k][1]=maxf(intervals[k][1],sy)
	return intervals

# Two native clear colors measure which rays actually escape geometry.
# Measure after timing; use the unmodified take for the arch sky color.
func sky_aperture_test(original: Image) -> void:
	var env: Environment = scene.lights.world_environment.environment
	var previous := env.background_color
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1., .015, .02)
	await draws(12)
	var red := root.get_texture().get_image()
	env.background_color = Color(.015, 1., .02)
	await draws(12)
	var green := root.get_texture().get_image()
	env.background_mode = Environment.BG_SKY
	env.background_color = previous
	var sky := Color(0,0,0)
	var opening := 0
	var corners := 0
	var escapes := 0
	var anchor := (scene.lens.camera as Camera3D).unproject_position(scene.cast_aim + Vector3.UP * 2.15)
	var extent := Vector2(original.get_size())
	for y in range(0, original.get_height(), 3):
		for x in range(0, original.get_width(), 3):
			var a := red.get_pixel(x,y)
			var b := green.get_pixel(x,y)
			var background := a.r-b.r>.28 and b.g-a.g>.28
			var uv := Vector2(x,y)/extent
			if (uv.x<.16 or uv.x>.84) and (uv.y<.22 or uv.y>.78):
				corners += 1
				escapes += int(background)
			if background and absf(x-anchor.x)<.075*extent.x and uv.y<.40:
				opening += 1
				sky += original.get_pixel(x,y)
	if opening:
		sky /= float(opening)
	metrics.omen_sky = {"arch_samples":opening, "mean_arch_srgb":[sky.r,sky.g,sky.b],
		"corner_samples":corners, "exterior_sky_samples_in_corners":escapes, "sample_stride_px":3}
	verify("opaque masonry in all four corners", corners>10000 and escapes==0)
	verify("visible indigo through north arch", opening>100 and sky.b>sky.g and sky.g>sky.r and sky.b>.13)

func _board(pic:Image,take:String) ->void:
	var ref:=Image.load_from_file(ProjectSettings.globalize_path(REFS+REFERENCES[take]+".png"))
	ref.convert(Image.FORMAT_RGB8)
	var right:=pic.duplicate() as Image
	right.convert(Image.FORMAT_RGB8)
	var height:=mini(1080,roundi(ref.get_height()*1920./ref.get_width()))
	var width:=roundi(ref.get_width()*float(height)/ref.get_height())
	ref.resize(width,height,Image.INTERPOLATE_LANCZOS)
	var board:=Image.create(3848,1080,false,Image.FORMAT_RGB8)
	board.fill(Color("#111c20"))
	board.blit_rect(ref,Rect2i(Vector2i.ZERO,ref.get_size()),Vector2i((1920-width)/2,(1080-height)/2))
	board.blit_rect(right,Rect2i(Vector2i.ZERO,right.get_size()),Vector2i(1928,0))
	board.save_jpg(output+"stage2a_gate_"+TITLES[take]+".jpg",.96)

func hsv(img:Image) -> Dictionary:
	var sat:=PackedInt32Array()
	var val:=PackedInt32Array()
	sat.resize(256);val.resize(256)
	var rgb:=img.duplicate() as Image
	rgb.convert(Image.FORMAT_RGB8)
	var raw:=rgb.get_data()
	var black:=0
	for i in range(0,raw.size(),3):
		var hi:=maxi(raw[i],maxi(raw[i+1],raw[i+2]))
		var lo:=mini(raw[i],mini(raw[i+1],raw[i+2]))
		if hi==0:black+=1
		sat[roundi(255.*(hi-lo)/maxi(hi,1))]+=1
		val[hi]+=1
	return {"saturation_median":percentile_hist(sat,.5),"value_median":percentile_hist(val,.5),"value_p95":percentile_hist(val,.95),"pure_black_pixels":black,"pixel_count":raw.size()/3,"domain":"entire native sRGB still, including actors and hot sources"}

func percentile_hist(hist:PackedInt32Array,f:float)->float:
	var total:=0
	for n in hist:total+=n
	var at:=0
	for i in hist.size():
		at+=hist[i]
		if at>=total*f:return i/255.
	return 1.

func hdr() ->Dictionary:
	var probe:=Probe.new()
	var compositor:=Compositor.new()
	compositor.compositor_effects=[probe]
	var result:=[PackedFloat32Array()]
	probe.finished.connect(func(data:PackedFloat32Array,_size:Vector2i):result[0]=data)
	scene.lights.world_environment.compositor=compositor
	for i in 100:
		await RenderingServer.frame_post_draw
		if not result[0].is_empty():break
	scene.lights.world_environment.compositor=null
	var data:PackedFloat32Array=result[0]
	var peak:=0.;var peak_at:=0;var over:=0;var luma:=0.;var lum_over:=0
	for i in range(1,data.size(),4):
		luma=maxf(luma,data[i-1])
		if data[i-1]>=1.35:lum_over+=1
		if data[i]>peak:peak=data[i];peak_at=i/4
		if data[i]>=1.35:over+=1
	verify("native linear readback",data.size()==1920*1080*4)
	return {"peak_luma":luma,"luma_over_threshold":lum_over,"peak_rgb":peak,"peak_xy":[peak_at%1920,peak_at/1920],"pixels_at_or_above_glow":over,"pixels":data.size()/4}

func performance(rid:RID) -> Dictionary:
	await draws(120)
	var frame := []
	var draw_count := 0
	var triangles := 0
	var bytes := 0
	var focused := 0
	var begin_epoch := Time.get_unix_time_from_system()
	var prev := Time.get_ticks_usec()
	for i in 360:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frame.append((now-prev)*.001)
		prev = now
		bytes = maxi(bytes, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		draw_count = maxi(draw_count, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		triangles = maxi(triangles, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		if desktop_window and root.has_focus():
			focused += 1
	var end_epoch := Time.get_unix_time_from_system()
	# Some drivers expose CPU counters but return zero for GPU timestamps.
	# Keep that instrumentation out of the actual presentation benchmark.
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await draws(5)
	var gpu := []
	var cpu := []
	for i in 32:
		await RenderingServer.frame_post_draw
		var measured := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if measured > 0.:
			gpu.append(measured)
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	RenderingServer.viewport_set_measure_render_time(rid, false)
	var chronological := frame.duplicate()
	frame.sort()
	gpu.sort()
	cpu.sort()
	return {
		"median_ms": (frame[179] + frame[180]) * .5, "p95_ms": frame[341],
		"median_within_16_6_ms": (frame[179] + frame[180]) * .5 <= 16.6, "p95_within_16_6_ms": frame[341] <= 16.6,
		"gpu_median_ms": gpu[gpu.size()/2] if not gpu.is_empty() else null,
		"gpu_p95_ms": gpu[ceili(gpu.size()*.95)-1] if not gpu.is_empty() else null,
		"viewport_cpu_median_ms": (cpu[15] + cpu[16]) * .5,
		"timestamp_probe_frames": 32, "nonzero_gpu_timestamp_samples": gpu.size(),
		"window_focused": (focused == 360) if desktop_window else null, "focused_frame_count": focused if desktop_window else null,
		"draw_calls": draw_count, "primitives": triangles, "peak_vram_mib": bytes/1048576.,
		"warmup_frames": 120, "sample_frames": 360,
		"frame_intervals_ms": chronological,
		"start_unix_time": begin_epoch, "end_unix_time": end_epoch, "process_id": OS.get_process_id(),
		"method": "Post-draw wall time. Viewport timestamps collected in a separate 32-frame calibration. Null means the GPU counter returned zero throughout. Spell poses are held at real contact or omen while renderer, lights, particles and reflection continue."
	}

func doorway_test() -> void:
	var door:Node3D=scene.masonry.get_node("arch_doorway_ruined_Nave")
	var eye:Camera3D=scene.lens.camera
	var old:=eye.global_transform
	# Isolate native shadows on the actual modular north flagstones. The altar
	# steps and arch faces must not be counted as jumps on a level receiver.
	var prior:={}
	for module:Node3D in scene.masonry.get_children():
		if module==door:continue
		for part in scene._meshes(module):
			prior[part]=part.visible
			part.visible=String(module.name).begins_with("floor_flagstone") and module.position.z< -3. and module.position.y>-.01
	scene.get_node("Braziers").hide()
	var env:Environment=scene.lights.world_environment.environment
	env.volumetric_fog_enabled=false
	scene.get_node("VaultDust").hide()
	var donors:Array=scene._meshes(door)
	for mesh in donors:mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var target:=Vector3(-1.12,.05,-8.55)
	eye.look_at_from_position(target+Vector3(.65,7.2,3.25),target,Vector3.UP)
	await draws(12)
	var a:=root.get_texture().get_image()
	for mesh in donors:mesh.hide()
	await draws(10)
	var b:=root.get_texture().get_image()
	a.save_png(output+"doorway_on.png");b.save_png(output+"doorway_off.png")
	for mesh in donors:
		mesh.show()
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	eye.global_transform=old
	env.volumetric_fog_enabled=true
	scene.get_node("VaultDust").show()
	scene.get_node("Braziers").show()
	for part in prior:part.visible=prior[part]
	var result:=shadow_widths(a,b)
	metrics.doorway_shadow=result
	metrics.doorway_sawtooth_hard_edges=result.hard_edges
	verify("doorway sampled penumbra",result.transects>=20 and result.hard_edges==0)

func shadow_widths(a:Image,b:Image)->Dictionary:
	a.convert(Image.FORMAT_L8);b.convert(Image.FORMAT_L8)
	var aa:=a.get_data();var bb:=b.get_data();var w:=a.get_width();var h:=a.get_height()
	var field:=PackedFloat32Array();field.resize(aa.size())
	var levels:=PackedInt32Array();levels.resize(256)
	for i in aa.size():
		field[i]=clampf(float(bb[i]-aa[i])/maxi(1,bb[i]),0,1)
		levels[roundi(field[i]*255)]+=1
	var peak:=percentile_hist(levels,.995)
	var widths:=[]
	var hard:=0
	# Locate broad shadow boundaries in a reduced mask. Read every attenuation
	# crossing against the original full-resolution signals, including hard edges.
	var bytes:=PackedByteArray();bytes.resize(aa.size())
	for i in field.size():bytes[i]=roundi(field[i]*255)
	var contour:=Image.create_from_data(w,h,false,Image.FORMAT_L8,bytes)
	contour.resize(w/8,h/8,Image.INTERPOLATE_LANCZOS)
	var grid:=contour.get_data();var grid_w:=contour.get_width()
	if peak>.09:
		for y in range(14,contour.get_height()-14):
			for x in range(14,grid_w-14):
				var i:=y*grid_w+x
				var cut:=peak*.5*255.
				if grid[i]<cut or mini(mini(grid[i+1],grid[i-1]),mini(grid[i+grid_w],grid[i-grid_w]))>=cut:continue
				var n:=Vector2(grid[i+1]-grid[i-1],grid[i+grid_w]-grid[i-grid_w]).normalized()
				if minf(absf(n.x),absf(n.y))<.16:continue
				var p:=8.*(Vector2(x,y)+Vector2.ONE*.5)
				if sample_loss(field,w,p-n*104.)>.16*peak or sample_loss(field,w,p+n*104.)<.82*peak:continue
				var prev:=0.;var left:=-INF;var right:=-INF
				for j in range(-832,833):
					var offset:=j*.125
					var current:=maxf(prev,sample_loss(field,w,p+n*offset)/peak)
					if left==-INF and current>=.2:left=offset-.125+.125*(.2-prev)/maxf(.0001,current-prev)
					if left!=-INF and current>=.8:
						right=offset-.125+.125*(.8-prev)/maxf(.0001,current-prev)
						break
					prev=current
				if right<=left:continue
				widths.append(right-left)
				if right-left<1.25:hard+=1
	widths.sort()
	return {"transects":widths.size(),"hard_edges":hard,"min_20_80_px":widths[0] if widths else null,"median_20_80_px":widths[widths.size()/2] if widths else null,"hard_threshold_px":1.25,"shadow_loss_p995":peak,"method":"Native on/off doorway shadow against its courtyard receivers, isolated from the eaves; oblique edge normals sampled every eighth pixel."}

func sample_loss(field:PackedFloat32Array,w:int,p:Vector2)->float:
	var i:=floori(p.y)*w+floori(p.x)
	var f:=p-p.floor()
	return lerpf(lerpf(field[i],field[i+1],f.x),lerpf(field[i+w],field[i+w+1],f.x),f.y)

func _write()->void:
	
	metrics.adapter=RenderingServer.get_video_adapter_name()
	metrics.driver=RenderingServer.get_current_rendering_driver_name()
	metrics.drawable_px = [root.size.x, root.size.y]
	metrics.viewport_px = [root.get_texture().get_width(), root.get_texture().get_height()]
	metrics.display_driver = DisplayServer.get_name()
	metrics.window_focused=root.has_focus() if desktop_window else null
	if not draft:
		for k in ["draw_calls","primitives","peak_vram_mib"]:
			var maximum:=0.
			for row in metrics.perf.values(): maximum=maxf(maximum,row[k])
			metrics[k]=maximum
		verify("VRAM 480 MiB",metrics.peak_vram_mib<=480.)
		verify("submitted primitives under 380k",metrics.primitives<=380000)
		for k in metrics.perf:
			verify(k+" median within 13.5 ms",metrics.perf[k].median_ms<=13.5)
			verify(k+" median within 14.7 ms",metrics.perf[k].median_ms<=14.7)
			verify(k+" P95 within 16.6 ms",metrics.perf[k].p95_ms<=16.6)
	metrics.inputs_sha256={}
	for src in ["courtyard_shadow_mesh.gd","CourtyardSlice.tscn","CourtyardMasonry.tscn","courtyard_slice_stage.gd","courtyard_baked_masonry.gd","capture_courtyard_stage2a.gd","lightmaps/courtyard_slice.lmbake","lightmaps/courtyard_slice.exr"]:
		metrics.inputs_sha256[src]=FileAccess.get_sha256("res://art_lab/courtyard_slice/"+src)
	metrics.focus_note="The embedded Metal layer has no desktop window. Its focus is recorded as null. Desktop focus is sampled per frame. Unfocused presentation may include WindowServer scheduling; a locked display cannot be inferred from focus alone."
	metrics.lightmap_import.generic_audit_scope = "audit_slice_imports.py enumerates importer=texture only; the native EXR uses 2d_array_texture. Compression and mipmaps were checked directly on this sidecar and loaded TextureLayered."
	var report_path := output + "physics_ports.json"
	if FileAccess.file_exists(report_path):
		var ports = JSON.parse_string(FileAccess.get_file_as_string(report_path))
		if ports is Dictionary and ports.get("masonry_sha256")==metrics.inputs_sha256["CourtyardMasonry.tscn"] and ports.get("stage_sha256")==metrics.inputs_sha256["courtyard_slice_stage.gd"]:
			metrics.independent_headless_physics = ports
			verify("independent B1 and J08 physics",ports.get("passed",false))
	var f:=FileAccess.open(output+("draft_metrics.json" if draft else "stage2a_metrics.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(metrics,"  ")+"\n")
	print("COURTYARD CHECKS ",metrics.checks)
	quit(1 if metrics.checks.values().has(false) else 0)


func _verify_capture_inputs() -> void:
	for take in ["still", "f03", "t3"]:
		scene = Scene.instantiate()
		scene.playable_mode = false
		root.add_child(scene)
		await ticks(15)
		if take == "still":
			verify("still is production stage with no running cast", scene.valid_assets and not scene.runner.running)
		else:
			verify("admitted capture cast " + take, scene.start_spell(StringName(take)))
			await ticks(115)
			var kind := &"compression_phase" if take == "t3" else &"realized_extent"
			verify("provider readout " + take, not scene.stage.readout_bus.latest(kind).is_empty())
		verify("capture pools " + take, scene.stage.runtime_allocations_during_cast == 0)
		scene.interrupt_spell()
		await process_frame
		scene.free()
		await process_frame
	var values: Array = metrics.checks.values()
	print("COURTYARD CAPTURE INPUTS %d/%d passed (headless)" % [values.count(true), values.size()])
	quit(0 if not values.has(false) else 1)
