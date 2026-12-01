extends SceneTree

const BENCH = preload("res://art_lab/kit_bench/KitBench.tscn")
const PERF = preload("res://art_kit/lighting/perf_benchmark.gd")
const LIGHT = preload("res://art_kit/lighting/style_light_rig.gd")
const NAMES := ["floor_flagstone_cluster_a","floor_flagstone_cluster_b","floor_flagstone_broken_edge",
	"floor_step_threshold","pillar_ruined_tall","pillar_ruined_broken","arch_doorway_ruined",
	"wall_masonry_intact","wall_masonry_breached","roof_breach_beam","balustrade_rubble_kit","stone_plinth_altar"]

# The canonical full-room audit expressly requires enabled fog. The requested subtractive
# pass instead requires BOTH fog modes off and the fire removed. All other shared checks
# and the original pre/post results remain in the record. Timing is always PerfBenchmark.
class StaticPass extends LIGHT:
	var actual
	func audit_render_quality(unit: Node = null) -> Dictionary:
		var native: Dictionary = actual.rig.audit_render_quality(unit)
		var checks: Dictionary = native.checks.duplicate()
		var env: Environment = actual.rig.world_environment.environment
		checks.erase("fog_enabled")
		checks["dry_static_pass"] = not env.fog_enabled and not env.volumetric_fog_enabled and not actual.burner.is_inside_tree()
		checks["baked_scene"] = actual.gi.light_data != null
		return {"ok":not checks.values().has(false),"checks":checks,"original_full_room_audit":native}

# One diagnostic readback before Glow and tone mapping, never installed during timing.
class LinearStoneReadback extends CompositorEffect:
	var path: String
	var written := false
	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		access_resolved_color = true
	func _render_callback(_type: int, frame_data: RenderData) -> void:
		if written: return
		var buffers := frame_data.get_render_scene_buffers() as RenderSceneBuffersRD
		var device := RenderingServer.get_rendering_device()
		var texture := buffers.get_color_layer(0)
		var format := device.texture_get_format(texture)
		if format.format != RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
			return
		var source:=RDShaderSource.new()
		source.source_compute="""#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D hdr;
layout(set=0,binding=1,std430) writeonly buffer Store { uvec2 pixels[]; };
void main(){
 ivec2 p=ivec2(gl_GlobalInvocationID.xy);
 ivec2 size=textureSize(hdr,0);
 if(any(greaterThanEqual(p,size))) return;
 vec4 c=texelFetch(hdr,p,0);
 pixels[p.y*size.x+p.x]=uvec2(packHalf2x16(c.rg),packHalf2x16(c.ba));
}"""
		var shader:=device.shader_create_from_spirv(device.shader_compile_spirv_from_source(source))
		var pipeline:=device.compute_pipeline_create(shader)
		var sampler:=device.sampler_create(RDSamplerState.new())
		var buf:=device.storage_buffer_create(format.width*format.height*8)
		var input:=RDUniform.new()
		input.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		input.binding=0
		input.add_id(sampler)
		input.add_id(texture)
		var output:=RDUniform.new()
		output.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		output.binding=1
		output.add_id(buf)
		var bindings:=device.uniform_set_create([input,output],shader,0)
		var list:=device.compute_list_begin()
		device.compute_list_bind_compute_pipeline(list,pipeline)
		device.compute_list_bind_uniform_set(list,bindings,0)
		device.compute_list_dispatch(list,ceili(format.width/8.),ceili(format.height/8.),1)
		device.compute_list_end()
		var bytes:=device.buffer_get_data(buf)
		var stream := FileAccess.open(path,FileAccess.WRITE)
		stream.store_buffer(bytes)
		for rid in [bindings,buf,sampler,pipeline,shader]: device.free_rid(rid)
		stream.close()
		written = true

var bench
var cam: Camera3D
var out: String
var failures: Array[String] = []
var detail := {}
var performance := {}

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		push_error(what)

func store(file: String, data: Dictionary) -> void:
	var stream := FileAccess.open(out.path_join(file), FileAccess.WRITE)
	stream.store_string(JSON.stringify(data,"  "))

func wait_draw(count: int) -> void:
	for i in count: await RenderingServer.frame_post_draw

func shoot(file: String, settle := 28) -> void:
	await wait_draw(settle)
	var im := root.get_texture().get_image()
	expect(im.get_size()==Vector2i(1920,1080),"native viewport")
	expect(im.save_png(out.path_join(file+".png"))==OK,file)

func aim(target: Vector3, direction: Vector3, distance: float) -> void:
	cam.look_at_from_position(target+direction.normalized()*distance,target,Vector3.UP)

func read_bake() -> Dictionary:
	var data: LightmapGIData = bench.gi.light_data
	if not data:
		expect(false,"missing baked data "+bench.layout)
		return {}
	var all_bound := true
	for i in data.get_user_count():
		var target: Node = bench.gi.get_node_or_null(data.get_user_path(i))
		all_bound = all_bound and target is MeshInstance3D and target.gi_mode==GeometryInstance3D.GI_MODE_STATIC
	var probes: Dictionary = data.get("probe_data")
	var points: PackedVector3Array = probes.get("points",PackedVector3Array())
	var bounds: AABB = probes.get("bounds",AABB())
	var visible_meshes: Array = bench.masonry.find_children("*","MeshInstance3D",true,false).filter(func(n): return n.is_visible_in_tree())
	expect(data.get_user_count()==visible_meshes.size() and all_bound,"all meshes bound "+bench.layout)
	expect((points.size()>0 or DisplayServer.get_name()=="headless") and bounds.size.x>11.8 and bounds.size.z>7.9,"spatial probe coverage "+bench.layout)
	return {"bound_meshes":data.get_user_count(),"baked_sources":data.get_meta("source_mesh_count"),
		"batched_triangles":data.get_meta("submitted_batch_triangles"),
		"buried_floor_triangles_removed":data.get_meta("buried_floor_triangles_removed"),
		"probe_count":points.size(),"probe_bounds_m":[bounds.size.x,bounds.size.y,bounds.size.z],"resource":data.get_meta("bake_source")}

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<2:
		printerr("Pass -- <checks|capture|perf> <output directory>"); quit(1); return
	out=args[1]
	DirAccess.make_dir_recursive_absolute(out)
	var mode:=args[0]
	if mode=="perf":
		# Keep the native Metal window in front during interactive desktop timing.
		# An occluded window can be paced independently of the actual workload.
		root.grab_focus()
	bench=BENCH.instantiate()
	root.add_child(bench)
	cam=bench.camera_rig.camera
	await process_frame
	var original := cam.transform
	for key: String in ["A","B"]:
		bench.show_layout(key)
		await process_frame
		var audit: Dictionary=bench.rig.audit_render_quality(bench)
		expect(audit.ok,"full lighting contract "+key)
		expect(audit.fog_grid_xyz == [157, 96, 64], "1080p froxel grid "+key)
		var thermal: OmniLight3D=bench.burner.get_node("ThermalLight")
		expect(thermal.is_visible_in_tree() and thermal.light_energy>0.0,"visible local fire "+key)
		detail[key]={"lightmap":read_bake(),"full_quality":audit,"warm_energy":thermal.light_energy,
			"warm_range_m":thermal.room_range,"warm_casts_shadows":thermal.shadow_enabled,
			"local_fog_volumes":bench.find_children("*","FogVolume",true,false).size(),
			"rotation_degrees":{},"camera_m":bench.camera_rig.distance,"pitch":bench.camera_rig.pitch_degrees,"fov":cam.fov}
		for unit in bench.masonry.get_children():
			if str(unit.name).begins_with("floor_flagstone"):
				detail[key].rotation_degrees[roundi(fposmod(unit.rotation_degrees.y,360.))%360]=true
		expect(detail[key].rotation_degrees.size()==4,"all four floor orientations "+key)
		if mode=="capture":
			await shoot("layout_"+key,54)
		if mode=="perf":
			detail[key]["window_focused_before_sampling"] = root.has_focus()
			var pass_audit:=StaticPass.new()
			pass_audit.actual=bench
			bench.set_atmosphere(false)
			await process_frame
			var stat := await PERF.measure(root,pass_audit,bench)
			pass_audit.free()
			bench.set_atmosphere(true)
			await process_frame
			var full := await PERF.measure(root,bench.rig,bench)
			performance[key]={"static":stat,"atmosphere_and_brazier":full}
			detail[key]["window_focused_after_sampling"] = root.has_focus()
			expect(stat.get("median_ms",INF)<=6.0,key+" static budget")
			expect(full.get("median_ms",INF)<=10.0,key+" atmosphere budget")
	if mode=="capture":
		bench.show_layout("A")
		await process_frame
		aim(Vector3(-.28,.0,1.24),Vector3(.38,1.1,1.04),4.65)
		await shoot("floor_detail")
		cam.transform=original
		for shape in bench.burner.find_children("*","GeometryInstance3D",true,false): shape.hide()
		await wait_draw(24)
		var effect:=LinearStoneReadback.new()
		effect.path=out.path_join("stone_linear.rgba16f")
		var compositor:=Compositor.new()
		compositor.compositor_effects=[effect]
		cam.compositor=compositor
		await wait_draw(5)
		cam.compositor=null
		expect(effect.written,"linear HDR readback")
		for shape in bench.burner.find_children("*","GeometryInstance3D",true,false): shape.show()
		cam.transform=original
		# Keep the geometry, fire phase and atmosphere fixed while measuring stone response.
		for obj in bench.burner.find_children("*","GeometryInstance3D",true,false): obj.hide()
		await shoot("warm_on",30)
		var practical: OmniLight3D=bench.burner.get_node("ThermalLight")
		practical.hide()
		await shoot("warm_off",30)
		practical.show()
		for obj in bench.burner.find_children("*","GeometryInstance3D",true,false): obj.show()
		var env: Environment = bench.rig.world_environment.environment
		env.volumetric_fog_enabled=false
		await shoot("no_volume",25)
		env.volumetric_fog_enabled=true
		await floor_contract()
		await shadow_test()
		await catalogue()
	if mode=="perf":
		performance["device"]=RenderingServer.get_video_adapter_name()
		performance["viewport"]=[root.get_visible_rect().size.x,root.get_visible_rect().size.y]
		performance["render_scale"]=root.scaling_3d_scale
		performance["renderer"]=RenderingServer.get_current_rendering_method()
		performance["driver"]=RenderingServer.get_current_rendering_driver_name()
		performance["failures"]=failures
		store("performance.json",performance)
	detail["failures"]=failures
	store("engine_"+mode+".json",detail)
	print("KIT ",mode," ", failures)
	quit(0 if failures.is_empty() else 1)

func shadow_test() -> void:
	# Same donor, receiver, transforms and lighting; the second readback removes only
	# the doorway's shadow to reveal its actual filtered boundary on the stone.
	bench.set_atmosphere(false)
	var door: Node3D = bench.masonry.find_child("arch_doorway_ruined_*",false,false)
	var target:=door.position+Vector3(-1.50,-.03,1.81)
	aim(target,Vector3(.14,1.87,1.),5.5)
	await shoot("door_on")
	var donors := door.find_children("*","MeshInstance3D",true,false)
	if door is MeshInstance3D: donors.append(door)
	for item in donors: item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await shoot("door_off")
	for item in donors: item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	bench.masonry.hide()
	bench.gi.visible=false
	# Calibrated flat receiver isolates PCF from chips, albedo and joint relief.
	var swatch:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(22,22)
	var matte:=StandardMaterial3D.new()
	matte.albedo_color=Color("#7f8588")
	matte.roughness=.96
	plane.material=matte
	swatch.mesh=plane
	bench.add_child(swatch)
	var test: Node3D=load("res://art_kit/architecture/meshes/arch_doorway_ruined.glb").instantiate()
	bench.add_child(test)
	var donor_meshes:=test.find_children("*","MeshInstance3D",true,false)
	if test is MeshInstance3D: donor_meshes.append(test)
	for mesh in donor_meshes: mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	aim(Vector3(-1.55,0,3.93),Vector3(.10,2.15,1.0),9.)
	await shoot("shadow_calibration_on")
	for mesh in donor_meshes: mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await shoot("shadow_calibration_off")
	# Photograph the same edge on an actual cluster too, outside other overlapping
	# donors. The full-layout render, physics, moon angle and shadow filter stay native.
	swatch.hide()
	var samples: Array[Node3D]=[]
	for location: Vector3 in [Vector3(-2,0,2),Vector3(2,0,2),Vector3(-2,0,6),Vector3(2,0,6)]:
		var slab: Node3D=load("res://art_kit/architecture/meshes/floor_flagstone_cluster_b.glb").instantiate()
		bench.add_child(slab)
		slab.position=location
		samples.append(slab)
	aim(Vector3(-1.13,0,3.6),Vector3(.14,1.87,1.),6.55)
	for mesh in donor_meshes: mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	await shoot("door_stone_on")
	for mesh in donor_meshes: mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await shoot("door_stone_off")
	for slab in samples: slab.free()
	test.free()
	swatch.free()
	bench.masonry.show()
	bench.gi.visible=true
	bench.set_atmosphere(true)

func catalogue() -> void:
	bench.gi.light_data=null
	bench.masonry.hide()
	bench.set_atmosphere(false)
	var env: Environment=bench.rig.world_environment.environment
	env.background_color=Color("#273237")
	env.ambient_light_color=Color("#9bafb5")
	env.ambient_light_energy=.55
	bench.rig.moonlight.look_at_from_position(Vector3(-3,6,4),Vector3.ZERO,Vector3.UP)
	bench.rig.moonlight.light_energy=3.5
	for idx in NAMES.size():
		var part: Node3D=load("res://art_kit/architecture/meshes/"+NAMES[idx]+".glb").instantiate()
		bench.add_child(part)
		var items:=part.find_children("*","MeshInstance3D",true,false)
		if part is MeshInstance3D: items.append(part)
		var box: AABB=items[0].global_transform*items[0].get_aabb()
		for i in range(1,items.size()):
			box=box.merge(items[i].global_transform*items[i].get_aabb())
		if idx==10:
			var spalls:=part.find_children("Spall_*","MeshInstance3D",true,false)
			expect(spalls.size()==5,"five individually placeable spalls")
			detail["loose_spalls"]=spalls.size()
		var direction:=Vector3(.72,.51,1.4) if idx>=4 else Vector3(.34,1.0,1.04)
		var extent:=maxf(box.size.y*1.05, maxf(box.size.x*.88,box.size.z*.92))
		aim(box.get_center(),direction,extent*2.38)
		await shoot("asset_"+NAMES[idx],5)
		if idx==7 or idx==8:
			# Rotate the specimen under one fixed raking light to compare both courses.
			aim(box.get_center(),Vector3(.21,.20,1.2),extent*2.1)
			await shoot("front_"+NAMES[idx],10)
			part.rotation.y=PI
			await shoot("back_"+NAMES[idx],10)
		part.free()

func floor_contract() -> void:
	var site:=Vector3(2.0,0.0,1.31)
	var space: PhysicsDirectSpaceState3D=bench.get_world_3d().direct_space_state
	await physics_frame
	var max_gap:=0.0
	var hits:=0
	for k in 65:
		var point:=site+Vector3((k-32)*.025,0,0)
		var query:=PhysicsRayQueryParameters3D.create(point+Vector3.UP,point-Vector3.UP)
		var hit:=space.intersect_ray(query)
		if hit.has("position"):
			hits+=1
			max_gap=maxf(max_gap,absf(hit.position.y))
	expect(hits==65 and max_gap<.001,"continuous walkable module join")
	var glyph: Node3D=load("res://art_kit/families/F16_sigil/F16_sigil.tscn").instantiate()
	bench.add_child(glyph)
	glyph.observe("H08-01",Transform3D(Basis.IDENTITY,site+Vector3.UP*.087))
	glyph.reserve(1.0)
	glyph.enter("F16-01",.35)
	glyph.advance(.36)
	expect(glyph.snapshot().sampled and glyph.snapshot().written>.95,"F16 surface pose accepted and inscribed")
	detail["floor_receiver"]={"physics_rays":65,"hits":hits,"max_walk_plane_error_m":max_gap,
		"carrier_surface_lift_m":.087,"F16_observe_sampled":glyph.snapshot().sampled,"F16_written":glyph.snapshot().written}
	glyph.free()
	var ring:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var radial:=Vector2(x-31.5,y-31.5).length()
			ring.set_pixel(x,y,Color(.83,.94,1.0,1.0 if radial>23 and radial<30 else 0.0))
	var mark:=Decal.new()
	mark.texture_albedo=ImageTexture.create_from_image(ring)
	mark.size=Vector3(1.65,.47,1.65)
	bench.add_child(mark)
	mark.position=site
	aim(site,Vector3(.14,1.87,1.),4.1)
	await shoot("decal_on",12)
	mark.hide()
	await shoot("decal_off",12)
	mark.free()
