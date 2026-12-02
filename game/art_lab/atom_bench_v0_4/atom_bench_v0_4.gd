extends Node3D
const Scales=preload("res://world_law/physics_scales_v0_4.gd")
const Lens=preload("res://art_kit/atoms_v0_4/optical_field_lens/OpticalFieldLens.tscn")
const Matter=preload("res://art_kit/atoms_v0_4/compressed_matter_core/CompressedMatterCore.tscn")
const Tear=preload("res://art_kit/atoms_v0_4/irregular_fracture_cavity/IrregularFractureCavity.tscn")
const Debris=preload("res://art_kit/atoms_v0_4/procedural_clipped_shards/ProceduralClippedShards.tscn")
const Gravel=preload("res://art_kit/atoms_v0_4/comminution_gravel_stream/ComminutionGravelStream.tscn")
const Products=preload("res://art_kit/atoms_v0_4/interphase_byproducts/InterphaseByproducts.tscn")
var cuttable:Array[MeshInstance3D]=[]
var loading_knots:=PackedFloat32Array()
var fragment_masses:=PackedFloat64Array()
var ablated_kg:=0.
var widest_split:=0.
var playing_transition:=false
const Release=preload("res://art_kit/atoms_v0_4/energy_release_shock/EnergyReleaseShock.tscn")
const FLOOR=preload("res://art_kit/architecture/meshes/floor_flagstone_cluster_a.glb")
const FLOOR_B=preload("res://art_kit/architecture/meshes/floor_flagstone_cluster_b.glb")
const FLAG=preload("res://art_kit/architecture/flagstone.tres")
const TRIM=preload("res://art_kit/architecture/trim.tres")
const PIER=preload("res://art_kit/architecture/meshes/pillar_ruined_tall.glb")
const OAK=preload("res://art_kit/hosts/H01/models/tenon_rail.glb")
const WOOD=preload("res://art_kit/media/thermal/burning_wood.tres")
const SILK=preload("res://art_kit/families/F08_open_veil/F08_open_veil.tscn")
const X13=preload("res://art_kit/effects/X13_load_cracks/X13_load_cracks.tscn")
const SILVER=Color("#c7c6ec")
const FOCUS=Vector3(-.06,1.72,-.16)
const PIER_HOME=Vector3(-3.15,0,-2.65)
const TIERS=[.0,.18,.39,.88,4.2]
var mounts:Array[Dictionary]=[]
var pier:MeshInstance3D
var water:MeshInstance3D
var reflection:Node
var reflection_crop_error_px:=0.
var brazier:Node3D
var slab:Node3D
var rest:Transform3D
var frame:Node3D
var veil:Node3D
var support:StaticBody3D
var broad:RigidBody3D
var dense:RigidBody3D
var pressure:Dictionary
var aperture:Vector3
var loaded=false
var manual:=false
var play_time:=0.
var index:=0
var shutter:=false

func _ready()->void:
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	var e:=env.environment
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("#13222b")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("#9eb4c3")
	e.ambient_light_energy=.31
	e.tonemap_mode=Environment.TONE_MAPPER_AGX
	e.glow_enabled=true
	e.glow_hdr_threshold=1.35
	e.glow_intensity=.58
	add_child(env)
	var eye:Camera3D=$Camera
	var target:=Vector3(0,.50,-.12)
	var a:=deg_to_rad(52.5)
	var yaw:=deg_to_rad(7.)
	eye.position=target+18.*Vector3(sin(yaw)*cos(a),sin(a),cos(yaw)*cos(a))
	eye.look_at(target)
	var sun:=DirectionalLight3D.new()
	sun.name="Raking moonlight"
	sun.rotation_degrees=Vector3(-47.,-48.,0.)
	sun.light_color=Color("#bed8e6")
	sun.light_energy=1.18
	sun.shadow_enabled=true
	sun.shadow_blur=1.4
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance=32.
	add_child(sun)
	RenderingServer.directional_shadow_atlas_set_size(2048,true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	_build_deck()
	pier=draw(PIER,TRIM,$Deck)
	pier.position=PIER_HOME
	pier.scale=Vector3.ONE*.77
	brazier=preload("res://art_kit/media/thermal/ThermalBrazier.tscn").instantiate()
	brazier.position=Vector3(2.95,0,-1.70)
	$Deck.add_child(brazier)
	brazier.set_intensity(.86)
	var band_batch:=SurfaceTool.new()
	band_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bands:Array[MeshInstance3D]=[]
	for item in brazier.get_children():
		if item is MeshInstance3D and item.material_override is StandardMaterial3D:
			var finish:StandardMaterial3D=item.material_override
			if is_equal_approx(finish.roughness,.43):bands.append(item)
	if bands.size()>1:
		for band in bands:band_batch.append_from(band.mesh,0,band.transform)
		bands[0].mesh=band_batch.commit()
		for i in range(1,bands.size()):bands[i].free()
	reflection=preload("res://art_kit/media/water/water_emitter_reflection.gd").new()
	add_child(reflection)
	var flames:Array[MeshInstance3D]=[brazier.fuel]
	flames.append_array(brazier.tongues)
	reflection.bind([water],eye,flames)
	reflection.set_process(false)
	_crop_reflection()
	get_viewport().size_changed.connect(_crop_reflection,CONNECT_DEFERRED)
	var fire:=AudioStreamPlayer3D.new()
	fire.stream=preload("res://art_kit/media/thermal/audio/fire.wav")
	preload("res://art_kit/environment/S14.gd").bus_index()
	fire.bus=&"Environment"
	fire.volume_db=-20.
	brazier.add_child(fire)
	if DisplayServer.get_name()!="headless":
		fire.finished.connect(fire.play)
		fire.play()
	for label in ["TidalGravity","ThermobaricEarth"]:
		var root:=Node3D.new()
		root.name=label
		$Sources.add_child(root)
		var m:={"root":root,"lens":Lens.instantiate(),"matter":Matter.instantiate(),"tear":Tear.instantiate(),"release":Release.instantiate(),"shards":Debris.instantiate(),"gravel":Gravel.instantiate(),"products":Products.instantiate()}
		for key in ["lens","matter","tear","release","shards","gravel","products"]:root.add_child(m[key])
		mounts.append(m)
	reset()
	phase_pair()

func _mesh(scene:PackedScene)->Mesh:
	var obj:=scene.instantiate()
	var nodes:=obj.find_children("*","MeshInstance3D",true,false)
	var result:Mesh=obj.mesh if obj is MeshInstance3D else nodes[0].mesh
	obj.free()
	return result

func _crop_reflection()->void:
	# The camera, water and hearth are fixed calibration fixtures. Preserve
	# the original ray and texel density for every reflected ember, while
	# avoiding a full mirrored viewport of transparent black.
	var eye:Camera3D=reflection.reflected_eye
	var vp:SubViewport=reflection.reflected_view
	eye.projection=Camera3D.PROJECTION_PERSPECTIVE
	reflection.sync_camera()
	var full:=Vector2(vp.size)
	var points:Array[Vector3]=[]
	var original:=PackedVector2Array()
	var bounds:=Rect2()
	var flames:=AABB(Vector3(-1.25,-.06,-1.25),Vector3(2.5,2.54,2.5))
	for i in 8:
		var p:Vector3=brazier.to_global(flames.get_endpoint(i))
		points.append(p)
		original.append(eye.unproject_position(p))
		bounds=Rect2(original[i],Vector2.ZERO) if i==0 else bounds.expand(original[i])
	var top_left:=bounds.position.floor()-Vector2(3,3)
	var dims:=(bounds.end.ceil()+Vector2(3,3)-top_left).max(Vector2(8,8))
	var middle:=(top_left+dims*.5)/full
	var plane_h:=2.*eye.near*tan(deg_to_rad(eye.fov)*.5)
	var offset:=Vector2((middle.x-.5)*full.x/full.y,.5-middle.y)*plane_h
	vp.size=Vector2i(dims)
	eye.set_frustum(plane_h*dims.y/full.y,offset,eye.near,eye.far)
	reflection_crop_error_px=0.
	for i in points.size():
		reflection_crop_error_px=maxf(reflection_crop_error_px,eye.unproject_position(points[i]).distance_to(original[i]-top_left))
	var window:=Vector4(top_left.x/full.x,top_left.y/full.y,dims.x/full.x,dims.y/full.y)
	if reflection_crop_error_px>.25:
		eye.projection=Camera3D.PROJECTION_PERSPECTIVE
		reflection.sync_camera()
		window=Vector4(0,0,1,1)
	reflection.shared.set_shader_parameter("radiance_window",window)

func draw(scene:PackedScene,mat:Material,parent:Node)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=_mesh(scene)
	node.material_override=mat
	parent.add_child(node)
	return node

func _build_deck()->void:
	var mesh_a:=_mesh(FLOOR)
	var mesh_b:=_mesh(FLOOR_B)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bed:=SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A short hydraulic specimen leaves masonry on all four sides. Only the
	# recessed footprint runs the refractive pool and projected meniscus pass.
	for z in range(-2,3):
		for col in range(-3,3):
			var x:=2.32+4.*col
			if col>0:x-=1.95
			var basis:=Basis(Vector3.UP,posmod(z+col,4)*PI*.5)
			if col==0:
				x=1.345
				basis=basis.scaled(Vector3(.5125,1,1))
			var mesh:=mesh_a if (z+col)%2==0 else mesh_b
			var origin:=Vector3(x,0,z*4.)
			if z==0 and col==-1:
				_split_slab(mesh_a,origin)
			elif col==0 and z in [-1,0]:
				origin.y=-.41
				bed.append_from(mesh,0,Transform3D(basis,origin))
			else:st.append_from(mesh,0,Transform3D(basis,origin))
	var deck:=MeshInstance3D.new()
	deck.mesh=st.commit()
	deck.material_override=FLAG
	deck.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$Deck.add_child(deck)
	var bottom:=MeshInstance3D.new()
	bottom.mesh=bed.commit()
	var silt:=StandardMaterial3D.new()
	silt.albedo_color=Color("#687b85")
	silt.albedo_texture=preload("res://art_kit/media/rock/textures/slate_brush_stylized.png")
	silt.roughness=.95
	bottom.material_override=silt
	bottom.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$Deck.add_child(bottom)
	water=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(2.03,7.98)
	water.mesh=plane
	var pool:ShaderMaterial=preload("res://art_kit/media/water/water_surface_stylized.tres").duplicate()
	# This pool samples background exclusively at LOD 0. Avoid generating
	# an unused full-screen mip pyramid; retain the original optical shader.
	var optics:=Shader.new()
	optics.code=pool.shader.code.replace("background : hint_screen_texture, repeat_disable, filter_linear_mipmap;", "background : hint_screen_texture, repeat_disable, filter_linear;")
	optics.code=optics.code.replace("uniform sampler2D emitter_radiance;", "uniform sampler2D emitter_radiance;\nuniform vec4 radiance_window=vec4(0.,0.,1.,1.);")
	optics.code=optics.code.replace("vec4 emitted = texture(emitter_radiance, clamp(perturbed, vec2(0.001), vec2(0.999)));","vec2 sub_uv=(perturbed-radiance_window.xy)/radiance_window.zw;\n        vec4 emitted=texture(emitter_radiance,clamp(sub_uv,vec2(0.),vec2(1.)))*float(all(greaterThanEqual(sub_uv,vec2(0.))) && all(lessThanEqual(sub_uv,vec2(1.))));")
	pool.shader=optics
	pool.set_shader_parameter("pool_absorption",3.95)
	pool.set_shader_parameter("pool_tint",Color("#0a2831"))
	water.material_override=pool
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position=Vector3(1.345,-.045,-2.)
	$Deck.add_child(water)
	var ground:=StaticBody3D.new()
	add_child(ground)
	_box_shape(ground,Vector3(0,-.12,0),Vector3(24,.22,24))

func _parent_id(ids:PackedInt32Array,k:int)->int:
	while ids[k]!=k:k=ids[k]
	return k

func _split_slab(mesh:Mesh,origin:Vector3)->void:
	# Split one authored, mortared cluster along connected closed stone islands.
	# Both the lifted stone and the exposed bedding are from the original kit.
	var arrays:=mesh.surface_get_arrays(0)
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var ids:=PackedInt32Array()
	var lookup:={}
	for i in verts.size():
		var key:=Vector3i((verts[i]*1000.).round())
		if not lookup.has(key):lookup[key]=i
		ids.append(lookup[key])
	for j in range(0,indices.size(),3):
		var k:=_parent_id(ids,indices[j])
		for v in [indices[j+1],indices[j+2]]:ids[_parent_id(ids,v)]=k
	var boxes:={}
	for i in verts.size():
		var k:=_parent_id(ids,i)
		boxes[k]=boxes[k].expand(verts[i]) if boxes.has(k) else AABB(verts[i],Vector3.ZERO)
	var winner:=-1
	var best:=-INF
	for k in boxes:
		var b:AABB=boxes[k]
		if b.size.x>3.9 or b.size.z>3.9 or b.end.y<-.02:continue
		var score:=b.size.x*b.size.z-.43*b.get_center().distance_to(Vector3(.6,0,.45))
		if score>best:
			best=score
			winner=k
	assert(winner>=0)
	var sets:=[PackedInt32Array(),PackedInt32Array()]
	for j in range(0,indices.size(),3):
		var group:=int(_parent_id(ids,indices[j])==winner)
		for i in 3:sets[group].append(indices[j+i])
	for k in 2:
		arrays[Mesh.ARRAY_INDEX]=sets[k]
		var part:=MeshInstance3D.new()
		var batch:=ArrayMesh.new()
		batch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		part.mesh=batch
		cuttable.append(part)
		part.material_override=FLAG
		if k==0:
			$Deck.add_child(part)
			part.position=origin
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			var box:AABB=boxes[winner]
			slab=Node3D.new()
			$Deck.add_child(slab)
			slab.position=origin+box.get_center()
			slab.add_child(part)
			part.position=-box.get_center()
			slab.set_meta("size_m",box.size)
			rest=slab.transform

func _box_shape(parent:CollisionObject3D,centre:Vector3,size:Vector3)->void:
	var col:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	col.shape=box
	col.position=centre
	parent.add_child(col)

func reset()->void:
	playing_transition=false
	for m in mounts:
		m.lens.set_field_state(0.,0.,0.,0.)
		m.matter.set_compression_state({})
		m.tear.restore()
		m.tear.hide()
		m.tear.local_cut.mark.hide()
		m.tear.local_cut.cloud.hide()
		m.tear.local_cut.sound.stop()
		m.tear.local_cut.set_process(false)
		m.shards.hide()
		m.gravel.update_stream(FOCUS,.1,[],[],293.,0.)
		m.products.reset_state()
		m.matter.position=Vector3.ZERO
		m.release.hide()
		m.release.set_process(false)
		m.release.lens.set_field_state(0.,0.,0.,0.)
		m.release.sound.stop()
		preload("res://art_kit/environment/S14.gd").set_duck(m.release.get_instance_id(),0.)
		m.root.position=FOCUS
	for node in $Witnesses.get_children():node.free()
	slab.transform=rest
	pier.position=PIER_HOME
	loaded=false

func state_for(p:int,other:=false)->Dictionary:
	var m:=3200. if other else 5000.
	var g:float=TIERS[p]
	var work:=0.
	if other and p==2:
		g=.16
		work=495000.
	return Scales.evaluate_compression_state(roundi((.35 if p==0 else m)*1.e6),g if p>0 else 1.4,work)

func phase_state(m:Dictionary,s:Dictionary,field_gm:float)->void:
	m.matter.set_compression_state(s)
	m.matter.add_orbit_shards(roundi(9.*s.compaction_progress*(1.-s.horizon_closure)),s.temperature_K)
	m.lens.set_field_state(field_gm,s.horizon_radius_m,s.horizon_ratio,2.45,SILVER)

func phase_pair()->void:
	reset()
	mounts[0].root.position=FOCUS+Vector3(-1.63,0,0)
	mounts[1].root.position=FOCUS+Vector3(1.63,0,0)
	phase_state(mounts[0],state_for(2),.39*Scales.G0_M_S2*4.)
	phase_state(mounts[1],state_for(2,true),.16*Scales.G0_M_S2*4.)

func show_phase(p:int)->Dictionary:
	reset()
	var s:=state_for(p)
	phase_state(mounts[0],s,(1.4 if p==0 else float(TIERS[p]))*Scales.G0_M_S2*4.)
	return s

func tear_pair(t:float)->void:
	reset()
	var oak:=draw(OAK,WOOD,$Witnesses)
	oak.scale=Vector3(1.48,.84,.88)
	var socket:=Vector3(.03,.43,1.56)
	var sill:=draw(OAK,WOOD,$Witnesses)
	sill.scale=Vector3(1.55,1.40,1.60)
	sill.position=socket-Vector3.UP*.22
	oak.position=socket+Vector3(.55,.67,-.27)
	oak.rotation=Vector3(.17,.36,-.39)
	var fibre=mounts[1].tear
	fibre.show()
	fibre.bind_receiver(sill)
	fibre.trigger_tear(socket,Vector3(1.28,.15,.39),"timber_light",Vector3.RIGHT,23)
	fibre.local_cut.sample(t)
	var gap:=Vector3(rest.origin.x,.010,rest.origin.z)
	var stone=mounts[0].tear
	stone.bind_surfaces(cuttable)
	stone.trigger_tear(gap,Vector3(2.25,.56,1.53),"mortared_stone",Vector3(-.6,1.,.25),711)
	stone.local_cut.sample(t)
	var chips=mounts[0].shards
	chips.global_position=gap
	chips.configure(711,12,1.22,Vector3(.75,1.1,-.36))
	chips.sample(t)
	chips.set_process(not manual)

func _field_for(key:String,readout:float,mass_mg:=5000000000)->float:
	var low:=0.
	var high:=5.
	for iteration in 26:
		var f:=(low+high)*.5
		if float(Scales.evaluate_compression_state(mass_mg,f,0.)[key])<readout:low=f
		else:high=f
	return (low+high)*.5

func start_transition()->void:
	reset()
	play_time=0.
	if loading_knots.is_empty():
		loading_knots.append(_field_for("temperature_K",820.))
		for target:float in [.15,.35,.55,.78]:
			loading_knots.append(_field_for("melt_nucleation",target))
		loading_knots.append(_field_for("temperature_K",1952.))
		for target:float in [.58,.71,.81,.91,.995]:
			loading_knots.append(_field_for("degenerate_crush",target))
		for target:float in [4650.,7400.]:
			loading_knots.append(_field_for("temperature_K",target))
		for target:float in [.69,.78,.86,.925,.962,1.045,5.4]:
			loading_knots.append(_field_for("horizon_ratio",target))
	playing_transition=true
	var chips=mounts[0].shards
	chips.global_position=FOCUS
	chips.configure(21879,12,1.12,Vector3.UP,"stone",true)
	chips.set_process(false)
	fragment_masses.resize(12)
	fragment_masses.fill(1.)
	ablated_kg=0.
	widest_split=0.
	sample_transition(0.,1./60.)

func _feed(m:Dictionary,s:Dictionary,t:float,field_g:float,dt:float,stream_clock:=-1.)->void:
	var r:float=maxf(s.radius_m,s.horizon_radius_m)
	var centre:Vector3=m.root.global_position
	var sources:Array=[]
	var packets:Array=[]
	var roche:=Scales.roche_limit_m(field_g,s.mass_kg,"mortared_stone")
	var tensile:float=Scales.structural_tier("mortared_stone").tensile_limit_N*Scales.thermal_weakening_factor(s.temperature_K,0.)
	for i in m.shards.fragments.size():
		var pair:=floori(i*.5)
		var distance:=.52+(3.2+.47*pair)*exp(-(.75+.095*pair)*t)
		var stress:=Scales.tidal_stress_ratio(distance,.65,field_g,s.mass_kg,tensile)
		var split:=smoothstep(.95,.59,distance/roche)*smoothstep(.9,1.55,stress)
		var side:float=-1. if i%2 else 1.
		var a:=TAU*pair/6.+(t if stream_clock<0. else stream_clock)*(.82+.14*pair)+side*.27*split
		var elevation:=.11+.38*distance+.17*sin(a*1.3+pair)+side*.14*split
		# Inelastic encounters damp the vertical component inside the Roche
		# region. Late fragments approach the core along an equatorial disc.
		elevation*=1.-.94*smoothstep(.40,1.,s.degenerate_crush)*split
		var p:=Vector3(cos(a)*distance,elevation,sin(a)*distance)
		var rate:=Scales.ablation_rate_fraction_s(p.length(),s.radius_m,roche,field_g)
		var lose:=fragment_masses[i]*(1.-exp(-rate*dt))
		fragment_masses[i]-=lose
		ablated_kg+=lose
		var chip:MeshInstance3D=m.shards.fragments[i]
		chip.global_position=centre+p
		chip.rotation=Vector3(.32*pair+.28*t,a+.34*side*split,.27*pair+side*.53*split)
		var exterior:=lerpf(1.,smoothstep(r,r*1.85,p.length()),s.horizon_closure)
		m.shards.set_ablation(i,fragment_masses[i],s.temperature_K,s.redshift_quench)
		chip.scale*=maxf(.0001,exterior)
		sources.append(chip)
		if lose>0.:packets.append({"world_pos":chip.global_position,"mass_mg":lose*1.e6})
		widest_split=maxf(widest_split,split)
	m.gravel.sample(t if stream_clock<0. else stream_clock)
	m.gravel.update_stream(centre,r,sources if ablated_kg>0. else [],packets,s.temperature_K,s.redshift_quench)
	m.gravel.ink.set_shader_parameter("flow_visibility",smoothstep(0.,.35,ablated_kg))

func sample_transition(t:float,dt:float,stream_clock:=-1.)->Dictionary:
	play_time=t
	var cursor:=clampf(t/.20,0.,loading_knots.size()-1.)
	var i:=floori(cursor)
	var g:=lerpf(loading_knots[i],loading_knots[mini(i+1,loading_knots.size()-1)],cursor-i)
	var s:=Scales.evaluate_compression_state(5000000000,g,0.)
	var m:=mounts[0]
	m.matter.clock=t
	phase_state(m,s,g*Scales.G0_M_S2*4.)
	m.lens.clock=t
	m.lens.sync_camera()
	m.products.update_state(s,dt)
	_feed(m,s,t,g,dt,stream_clock)
	return s

func specimen_gallery()->Array:
	reset()
	var chips=mounts[0].shards
	chips.configure(81441,16,1.,Vector3.UP,"all")
	chips.set_process(false)
	var order:Array=range(16)
	order.sort_custom(func(a:int,b:int):return chips.lithologies[chips.parents_used[a]]>chips.lithologies[chips.parents_used[b]])
	var right:Vector3=$Camera.global_basis.x
	var centres:=[]
	for k in 16:
		var chip:MeshInstance3D=chips.fragments[order[k]]
		var centre:=Vector3(-2.54,.81,1.10)+right*(k%4-1.5)*1.44
		chip.rotation=Vector3(.2+.12*(k%3),.6*sin(k*1.7),.12*sin(k))
		var bounds:=chip.mesh.get_aabb()
		chip.scale=Vector3.ONE*1.10/maxf(.05,bounds.get_longest_axis_size())
		chip.global_position=centre-chip.global_basis*bounds.get_center()
		chip.visible=false
		var px:Vector2=$Camera.unproject_position(centre)
		centres.append({"x":px.x,"y":px.y,"shelf":k/4,"instance":order[k],"parent":chips.parents_used[order[k]],"kind":chips.lithologies[chips.parents_used[order[k]]]})
	return centres

func _process(dt:float)->void:
	if reflection:
		for tongue in brazier.tongues:
			reflection.drawings[tongue].set_instance_shader_parameter("frame",tongue.get_instance_shader_parameter("frame"))
	if playing_transition and not manual:sample_transition(minf(play_time+dt,.20*(loading_knots.size()-1)),dt)

func _body(label:String,art:MeshInstance3D,mass_kg:float,at:Vector3,size:Vector3)->RigidBody3D:
	var actor:=RigidBody3D.new()
	actor.name=label
	actor.mass=mass_kg
	actor.position=at
	actor.freeze=true
	actor.continuous_cd=true
	$Witnesses.add_child(actor)
	art.reparent(actor,false)
	var bounds:=art.mesh.get_aabb()
	art.scale=size/bounds.size
	art.position=-bounds.get_center()*art.scale
	_box_shape(actor,Vector3.ZERO,size)
	return actor

func setup_support(ice:=false)->void:
	reset()
	var centre:=Vector3(-.45,1.35,-.12)
	aperture=centre+Vector3(.84,0,.44)
	if ice:
		frame=MeshInstance3D.new()
		var sheet:=BoxMesh.new()
		sheet.size=Vector3(4.6,.18,3.35)
		frame.set("mesh",sheet)
		frame.set("material_override",preload("res://art_kit/media/ice/ice_surface_stylized.tres").duplicate())
		$Witnesses.add_child(frame)
		frame.position=centre
	else:
		veil=SILK.instantiate()
		$Witnesses.add_child(veil)
		veil.rotation.x=-PI*.5
		veil.scale=Vector3(.78,1.02,.78)
		veil.position=centre+Vector3(0,-.08,1.65)
		veil.configure("P19","FlatVeil")
		veil.enter("F08-01",.2)
		veil.advance(.4)
		veil.set_support_state(true,.26)
		veil.silk_material.set_shader_parameter("silk_dye",Color("#697d94"))
		veil.silk_material.set_shader_parameter("selvage",Color("#b6cad9"))
		frame=veil.cloth
	var atom=mounts[int(ice)].tear
	atom.show()
	atom.bind_receiver(frame)
	var cracks:=X13.instantiate()
	cracks.name="ContactStress"
	frame.add_child(cracks)
	cracks.diameter_m=1.94
	cracks.apply_receipt({"load_ratio":.78,"contact_point":aperture,"normal":Vector3.UP},.12)
	broad=_body("Wide load",draw(preload("res://art_kit/hosts/H01/models/sill_fragment.glb"),TRIM,$Witnesses),300.,centre+Vector3(-1.13,.20,0),Vector3(1.70,.34,.94))
	dense=_body("Concentrated load",draw(preload("res://art_kit/hosts/H01/models/veined_flint.glb"),TRIM,$Witnesses),180.,aperture+Vector3.UP*.56,Vector3(.54,.59,.51))
	support=StaticBody3D.new()
	$Witnesses.add_child(support)
	support.position=centre
	_box_shape(support,Vector3.ZERO,Vector3(4.6,.10,3.35))
	pressure={"broad_Pa":Scales.contact_pressure_Pa(broad.mass*Scales.G0_M_S2,.46),
		"core_Pa":Scales.contact_pressure_Pa(dense.mass*Scales.G0_M_S2,.045),"limit_Pa":Scales.structural_tier("mortared_stone").puncture_limit_Pa}
	loaded=true

func puncture(ice:=false)->void:
	if not loaded or pressure.core_Pa<=pressure.limit_Pa:return
	frame.get_node("ContactStress").release()
	mounts[int(ice)].tear.trigger_puncture(aperture,Vector3.UP,.63,Color("#a6dfff") if ice else Color("#d7c6aa"))
	# Synthetic support fixture retains the same rectangle outside the opening.
	support.get_child(0).free()
	for i in 32:
		var points:=PackedVector3Array()
		for j in [i,i+1]:
			var n:=Vector2.from_angle(j*TAU/32.)
			var dx:=((2.30-.84) if n.x>0 else (-2.30-.84))/n.x if absf(n.x)>.001 else INF
			var dz:=((1.675-.44) if n.y>0 else (1.675+.44))/maxf(.0001,absf(n.y))
			var opening:float=mounts[int(ice)].tear.local_cut.opening_radius(0,-j*TAU/32.)
			for r in [opening,minf(dx,dz)]:
				for y in [-.08,.04]:points.append(Vector3(.84+n.x*r,y,.44+n.y*r))
		var shape:=ConvexPolygonShape3D.new()
		shape.points=points
		var coll:=CollisionShape3D.new()
		coll.shape=shape
		support.add_child(coll)
	broad.freeze=false
	dense.freeze=false
	dense.linear_velocity=Vector3.DOWN*2.1

func bill(kind:String)->Dictionary:
	return {"mode":kind,"thermal_J":420000. if kind=="molten_burst" else 0.,
		"kinetic_J":218000. if kind=="cold_impact" else 32000.,
		"curvature_J":550000. if kind=="horizon_collapse" else 0.,
		"radius_m":3.45,"ground_y":.0}

func release_at(which:int,kind:String,at:Vector3)->void:
	mounts[which].root.position=at
	mounts[which].release.trigger_release(bill(kind))

func demo(which:int)->void:
	index=posmod(which,10)
	reset()
	if index<=4:show_phase(index)
	elif index==5:phase_pair()
	elif index==6:tear_pair(.11)
	elif index==7:
		setup_support()
		puncture()
	elif index==9:start_transition()
	else:
		release_at(0,"horizon_collapse",FOCUS)
		release_at(1,"molten_burst",FOCUS+Vector3(-3.4,-1.1,1.2))

func _unhandled_key_input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_SPACE]:
		demo(index+(-1 if event.keycode==KEY_LEFT else 1))
