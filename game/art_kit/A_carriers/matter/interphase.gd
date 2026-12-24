extends "res://art_kit/A_carriers/hydric/part.gd"
## One projection for a moving phase boundary. No local time, heat,
## capacity, flight curve or rule name. The GLB only bounds the ray domain.
const Optics = preload("res://art_kit/B_media/matter/phase_optics.gd")
const Compute = preload("res://art_kit/B_media/matter/moving_interfaces.glsl")
const TILE := 4
const CAPACITY := 32768
const STRIDE := 64
const BIN := 114
const EXTRA := 262144
const NAMES := [&"occupancy",&"chart",&"liquid_chart",&"current_field",&"front_data",&"air_sites"]
@export var resolution := Vector3i(128,112,112)
var _textures: Array[Texture3DRD] = []
var _objects: Array[RID] = []
var _pipe: RID
var _buffer: RID
var _regions: RID
var _failure: RID
var _measures: RID
var _uptake := Texture3DRD.new()
var _last_survey := PackedByteArray()
var _last_marks := PackedByteArray()
var _last_samples := PackedByteArray()
var _last_regions := PackedByteArray()
var _observation := PackedFloat32Array()
var _section_view := 0
var _entry := MeshInstance3D.new()
var _envelope: MeshInstance3D
var _curves := Texture3DRD.new()
var _planes := Texture2DRD.new()
var _set: RID
var _input_buffers := {}
var _pending_field := false
var _water_fit := 1.
var _water := false
var _ripples := preload("res://art_kit/C_dynamics/hydric/vent_ripples.gd").new()
var _lot := ""
var _revision := -1
var _generation := -1
var _has_curves := false
var _last_boundary := PackedByteArray()
var _last_corners := PackedByteArray()
var _dimensions: Vector3i
var _bins := 0
var lower := Vector3.ZERO
var extent := Vector3.ONE
var pitch := 0.


var populated := false
var _others: Array[Node3D] = []
var _region_min := Vector3.INF
var _region_max := Vector3.INF
var _split := false
const LENS := [&"pure_clay",&"vent_marks",&"section_center",&"section_offset",&"light_direction",&"rim_direction",&"key_shadow",&"water_normals",&"water_paint",&"water_grain"]


func _ready() -> void:
	super()
	_envelope = find_children("*","MeshInstance3D",true,false)[0]
	_entry.name = "Boundary"
	_entry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entry.material_override = paint
	add_child(_entry)
	_entry.set_instance_shader_parameter("planar",true)
	_entry.hide()
	top_level = true
	global_transform = Transform3D.IDENTITY
	_dimensions = resolution.clamp(Vector3i(48,48,48),Vector3i(200,200,200)) / TILE * TILE
	_bins = (_dimensions.x*_dimensions.y*_dimensions.z) >> 6
	if not RenderingServer.get_rendering_device(): return
	paint.set_shader_parameter("curved",_curves)
	paint.set_shader_parameter("planes",_planes)
	paint.set_shader_parameter("uptake",_uptake)
	for id in NAMES:
		var texture := Texture3DRD.new()
		_textures.append(texture)
		paint.set_shader_parameter(id,texture)
	RenderingServer.call_on_render_thread(_allocate)
	RenderingServer.frame_pre_draw.connect(_draw_field)


func _allocate() -> void:
	var rd := RenderingServer.get_rendering_device()
	var shader := rd.shader_create_from_spirv(Compute.get_spirv())
	if not shader.is_valid(): return
	_objects.append(shader)
	_pipe = rd.compute_pipeline_create(shader)
	_objects.append(_pipe)
	var desc := RDTextureFormat.new()
	desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	desc.width = _dimensions.x
	desc.height = _dimensions.y
	desc.depth = _dimensions.z
	desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	desc.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	var uniforms: Array[RDUniform] = []
	for index in NAMES.size()+9:
		var u := RDUniform.new()
		u.binding = index
		var rid: RID
		# All windows read the same immutable packet. Only their bins and
		# images are private. The parent owns the input RIDs and outlives
		# the child uniform sets. This dictionary is render-thread only.
		if _input_buffers.has(index):
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			u.add_id(_input_buffers[index])
			uniforms.append(u)
			continue
		if index==8:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			_regions = rd.storage_buffer_create(512*512)
			rid = _regions
		elif index==9:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
			rid = rd.texture_create(desc,RDTextureView.new())
			_curves.texture_rd_rid = rid
		elif index==10:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			desc.texture_type = RenderingDevice.TEXTURE_TYPE_2D
			desc.width = 91
			desc.height = 512
			desc.depth = 1
			desc.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
			rid = rd.texture_create(desc,RDTextureView.new())
			_planes.texture_rd_rid = rid
		elif index==11:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			_failure = rd.storage_buffer_create(CAPACITY*240)
			rid = _failure
		elif index==12:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			_measures = rd.storage_buffer_create(CAPACITY*32)
			rid = _measures
		elif index==14:
			# A transient cross-section per input, private to these bounds.
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			rid = rd.storage_buffer_create(CAPACITY*16)
		elif index==13:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
			desc.width = _dimensions.x
			desc.height = _dimensions.y
			desc.depth = _dimensions.z
			desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
			rid = rd.texture_create(desc,RDTextureView.new())
			_uptake.texture_rd_rid = rid
		elif index<2:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			rid = rd.storage_buffer_create(CAPACITY*STRIDE if index==0 else 4*(_bins*BIN+1+2*EXTRA))
			if not index: _buffer = rid
		else:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			rid = rd.texture_create(desc,RDTextureView.new())
			_textures[index-2].texture_rd_rid = rid
		if index in [0,8,11,12]: _input_buffers[index] = rid
		u.add_id(rid)
		uniforms.append(u)
		_objects.append(rid)
	_set = rd.uniform_set_create(uniforms,shader,0)
	_objects.append(_set)


## A catch-up step still publishes every event. Only the final display
## snapshot can reach the screen. Parent connects before its windows.
func _draw_field() -> void:
	if not _pending_field or not populated or not is_visible_in_tree(): return
	_pending_field = false
	var fit := _water_fit if _water else 0.
	RenderingServer.call_on_render_thread(_dispatch.bind(_last_samples,_observation,_last_regions,_last_marks,_last_survey,fit))


func _dispatch(source: PackedByteArray, params: PackedFloat32Array, regions: PackedByteArray, marks: PackedByteArray, survey: PackedByteArray, fit: float) -> void:
	if not _set.is_valid(): return
	var rd := RenderingServer.get_rendering_device()
	if _buffer.is_valid():
		rd.buffer_update(_buffer,0,source.size(),source)
		if not regions.is_empty(): rd.buffer_update(_regions,0,regions.size(),regions)
		if not marks.is_empty(): rd.buffer_update(_failure,0,marks.size(),marks)
		if not survey.is_empty(): rd.buffer_update(_measures,0,survey.size(),survey)
	var commands := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(commands,_pipe)
	rd.compute_list_bind_uniform_set(commands,_set,0)
	for phase in [0,1,4,2]:
		if phase==4 and fit<=0.: continue
		params[11] = 2.+fit if phase==2 else float(phase)
		rd.compute_list_set_push_constant(commands,params.to_byte_array(),64)
		if phase==2:
			rd.compute_list_dispatch(commands,_dimensions.x>>2,_dimensions.y>>2,_dimensions.z>>2)
		else:
			var jobs := _bins if phase==0 else int(params[3]+params[12])
			rd.compute_list_dispatch(commands,(jobs+63)>>6,1,1)
			rd.compute_list_add_barrier(commands)
	rd.compute_list_end()


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_draw_field):
		RenderingServer.frame_pre_draw.disconnect(_draw_field)
	if not _textures.is_empty(): RenderingServer.call_on_render_thread(_release)


func _release() -> void:
	var rd := RenderingServer.get_rendering_device()
	for t in _textures: t.texture_rd_rid = RID()
	_curves.texture_rd_rid = RID()
	_uptake.texture_rd_rid = RID()
	_planes.texture_rd_rid = RID()
	_objects.reverse()
	for rid in _objects:
		if rid.is_valid(): rd.free_rid(rid)
	_objects.clear()


var _mobile_rest := {}
var _mobile_phase := {}


## Read-only diagnostic of the packet already presented. Return pairs
## of (position, velocity) without asking the solver for another snapshot.
func liquid_vectors(limit: int) -> PackedVector3Array:
	var pairs := PackedVector3Array()
	if not populated or _last_samples.is_empty() or limit<=0: return pairs
	var stride := STRIDE*ceili(float(_last_samples.size())/(limit*STRIDE))
	for i in range(0,_last_samples.size(),stride):
		if _last_samples.decode_float(i+12)<=0.: continue
		pairs.append(Vector3(_last_samples.decode_float(i),_last_samples.decode_float(i+4),_last_samples.decode_float(i+8)))
		pairs.append(Vector3(_last_samples.decode_float(i+48),_last_samples.decode_float(i+52),_last_samples.decode_float(i+56)))
	return pairs


func reset_source() -> void:
	_ripples.clear()
	_mobile_rest.clear()
	# This may be the read-only bus packet shared by several observers.
	_mobile_phase = {}
	for window in _others:
		window.hide()
		window.queue_free()
	_others.clear()
	_pending_field = false
	_region_min = Vector3.INF
	_region_max = Vector3.INF
	_last_samples.clear()
	_last_regions.clear()
	_observation.clear()
	_last_marks.clear()
	_last_survey.clear()
	_revision = -1
	_generation = -1
	_lot = ""
	_entry.hide()
	_entry.mesh = null
	populated = false
	_last_boundary.clear()
	hide()


## Reproject the last immutable packet while paused. The island view
## borrows the fracture channels and never samples a live physics node.
func set_projection(mode: int) -> void:
	for window in _others: window.set_projection(mode)
	paint.set_shader_parameter("inspect",mode)
	var channel := mode if mode in [5,7,8,9] else 0
	if _section_view==channel: return
	_section_view = channel
	# A window can be dormant during a change of view. Keep its channel
	# current without dispatching until the window is populated again.
	if not _observation.is_empty() and (not _last_marks.is_empty() or not _last_survey.is_empty()):
		_observation[14] = float(_section_view)
		_pending_field = true


## Only the free liquid surface fit changes. The same immutable packet
## drives both comparison views, including a paused or disjoint window.
func set_water_fit(amount: float) -> void:
	amount = clampf(amount,0.,1.)
	if is_equal_approx(_water_fit,amount): return
	_water_fit = amount
	for window in _others: window.set_water_fit(amount)
	if not _observation.is_empty() and _water: _pending_field = true


func set_section(enabled: bool) -> void:
	for window in _others: window.set_section(enabled)
	paint.set_shader_parameter("section",enabled)
	_envelope.visible = _has_curves or enabled


## No surface construction in the adapter. Upload the cut loops already
## triangulated by the physical boundary along with their frozen charts.
func _upload(packet: PackedByteArray, corners: PackedByteArray) -> void:
	var end := 16+512*packet.decode_u32(0)
	var part := packet.decode_u32(4)*12
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = packet.slice(end,end+part).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = packet.slice(end+part,end+2*part).to_vector3_array()
	arrays[Mesh.ARRAY_CUSTOM0] = packet.slice(end+2*part).to_float32_array()
	var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not corners.is_empty():
		arrays[Mesh.ARRAY_CUSTOM1] = corners.to_float32_array()
		flags |= Mesh.ARRAY_CUSTOM_R_FLOAT<<Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var view := ArrayMesh.new()
	view.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},flags)
	_entry.mesh = view


## The largest set keeps the full grid. Other disjoint bounds borrow
## this very same instrument at smaller sampling density, at most twice.
## Input bytes, cell indices and the exact cut mesh are shared unchanged.
func _secondary(i: int) -> Node3D:
	if i==_others.size():
		var window = get_script().new()
		window.carrier = carrier
		window.surface = surface
		window._input_buffers = _input_buffers
		window.resolution = Vector3i(52,52,52)
		add_child(window)
		_others.append(window)
		window.set_water_fit(_water_fit)
		window.set_section(paint.get_shader_parameter("section")==true)
		window.set_projection(int(paint.get_shader_parameter("inspect")))
		sync_view()
	return _others[i]


## Receivers borrow the same occupied bounds. Don't extend the primary
## grid across the gap just to shade an independently falling fragment.
func receiver_windows() -> Array[Node3D]:
	var active: Array[Node3D] = []
	for other in _others:
		if other.visible: active.append(other)
	return active


func sync_view() -> void:
	for window in _others:
		for key in LENS: window.paint.set_shader_parameter(key,paint.get_shader_parameter(key))


## Optional reader for a liquid whose volumes are still coarse. Pack
## the measured samples directly into the same Trace layout as the
## resolved interface. No reconstruction of the solver or synthetic
## bubbles, additional light, interpolation clock or camera transition.
func read_mobile(kind: StringName, packet: Dictionary) -> void:
	if kind!=&"flow_transfer" or packet.get("world_id")!=subject or not packet.has("liquid_samples"): return
	var s: Dictionary = packet.liquid_samples
	if _mobile_phase.is_empty() or s.lot!=_mobile_phase.lot or s.revision!=_mobile_phase.revision: return
	if _mobile_phase.has("resolved") or _mobile_phase.solid_mg or not s.has("spacing_m"): return
	if s.vacant:
		_mobile_rest.clear()
		populated = false
		visible = false
		return
	var traces := PackedFloat32Array()
	var known := {}
	var bounds := AABB(s.position[0],Vector3.ZERO)
	for i in s.position.size():
		var id: int = s.serials[i]
		var p: Vector3 = s.position[i]
		var v: Vector3 = s.velocity[i]
		var rest: Vector3 = _mobile_rest.get(id,_mobile_rest.get(s.parent_serials[i],p))
		known[id] = rest
		traces.append_array(PackedFloat32Array([p.x,p.y,p.z,s.masses_mg[i],
			0.,0.,0.,0.,rest.x,rest.y,rest.z,0.,v.x,v.y,v.z,0.]))
		bounds = bounds.expand(p)
	_mobile_rest = known
	var state := _mobile_phase.duplicate()
	state.resolved = {"samples":traces.to_byte_array(),"count":s.position.size(),"spacing_m":s.spacing_m,
		"density_kg_m3":s.density_kg_m3,"solid_density":s.density_kg_m3,"lower":bounds.position,"upper":bounds.end}
	_project(packet.world_generation,state)


func read_phase(kind: StringName, packet: Dictionary) -> void:
	if kind!=&"phase_fraction" or packet.get("world_id")!=subject or not packet.has("moving_phase"): return
	var state: Dictionary = packet.moving_phase
	if packet.world_generation<_generation: return
	if packet.world_generation!=_generation: _mobile_rest.clear()
	if not state.has("resolved"):
		_mobile_phase = state
		return
	_mobile_phase = {}
	_project(packet.world_generation,state)


func _project(generation: int, state: Dictionary) -> void:
	if generation<_generation: return
	if generation==_generation and (state.lot!=_lot or state.revision<=_revision): return
	if generation!=_generation: _ripples.clear()
	_ripples.advance(state)
	_ripples.bind(paint)
	_generation = generation
	_lot = state.lot
	_revision = state.revision
	var q: Dictionary = state.resolved
	populated = q.count>0 and q.count<=CAPACITY and q.count*STRIDE==q.samples.size()
	visible = populated
	if not populated:
		_last_samples.clear()
		_last_boundary.clear()
		for window in _others: window.hide()
		return
	var ranges: PackedVector3Array = q.get("bounds",PackedVector3Array())
	var separate := not ranges.is_empty() and not _textures.is_empty()
	_present(state,q,ranges[0] if separate else q.lower,ranges[1] if separate else q.upper,separate)
	var active := 0
	if separate:
		for j in range(2,ranges.size(),2):
			var secondary = _secondary(active)
			_ripples.bind(secondary.paint)
			secondary.populated = true
			secondary.visible = true
			secondary._present(state,q,ranges[j],ranges[j+1],true,_entry.mesh)
			active += 1
	for i in range(active,_others.size()):
		_others[i].populated = false
		_others[i].hide()


func _present(state: Dictionary, q: Dictionary, begin: Vector3, end: Vector3, split: bool, shared: Mesh=null) -> void:
	var stream: PackedByteArray = q.get("facets",PackedByteArray())
	var marks: PackedByteArray = q.get("damage_field",PackedByteArray())
	if marks.size()<q.count*48 or marks.size()>CAPACITY*240 or (marks.size()-q.count*48)%32: marks.clear()
	var survey: PackedByteArray = q.get("survey",PackedByteArray())
	if survey.size()!=q.count*32: survey.clear()
	_water = state.substance=="water" and state.liquid_mg>0
	paint.set_shader_parameter("fresh_water",_water)
	Optics.apply(paint,state.substance)
	paint.set_shader_parameter("melting_k",state.melting_k)
	paint.set_shader_parameter("heat_capacity",float(q.get("capacity_j_kg_k",4180.)))
	paint.set_shader_parameter("solid_capacity",float(q.get("solid_capacity_j_kg_k",2050.)))
	paint.set_shader_parameter("fusion",float(q.get("fusion_j_kg",334000.)))
	paint.set_shader_parameter("measured",not survey.is_empty())
	paint.set_shader_parameter("damaged",not marks.is_empty())
	# Stationary boundaries retain their chart and the filtered interior.
	# Any curved or mobile sample requires its own field update.
	var corners: PackedByteArray = q.get("corner_k",PackedByteArray())
	var same := not stream.is_empty() and stream==_last_boundary and corners==_last_corners
	if _region_min==begin and _region_max==end and _split==split and (same or (stream.is_empty() and _last_boundary.is_empty())) and marks==_last_marks and survey==_last_survey and q.samples==_last_samples and pitch==q.spacing_m and state.bed_y==paint.get_shader_parameter("bed_y"):
		return
	_region_min = begin
	_region_max = end
	_split = split
	paint.set_shader_parameter("partitioned",split)
	_last_boundary = stream
	_last_corners = corners
	paint.set_shader_parameter("has_corner_temperature",not corners.is_empty())
	_last_marks = marks
	_last_survey = survey
	pitch = q.spacing_m
	# Quantise the domain to limit shimmer under tiny changes in support.
	var margin := Vector3.ONE*pitch*2.6
	lower = ((begin-margin)/pitch).floor()*pitch
	extent = ((end+margin-lower)/pitch).ceil()*pitch
	_envelope.custom_aabb = AABB(lower,extent).grow(pitch)
	paint.set_shader_parameter("lower",lower)
	paint.set_shader_parameter("extent",extent)
	paint.set_shader_parameter("bed_y",state.bed_y)
	paint.set_shader_parameter("pitch",pitch)
	paint.set_shader_parameter("has_solid",state.solid_mg>0)
	paint.set_shader_parameter("has_liquid",state.liquid_mg>0)
	var regions := PackedByteArray()
	var count := 0
	if not stream.is_empty():
		count = stream.decode_u32(0)
		regions = stream.slice(16,16+count*512)
		if shared:
			if _entry.mesh!=shared: _entry.mesh = shared
		elif not same: _upload(stream,corners)
	_entry.visible = count>0
	_has_curves = q.count>count
	_envelope.visible = _has_curves or paint.get_shader_parameter("section")==true
	paint.set_shader_parameter("faceted",count>0)
	paint.set_shader_parameter("has_curves",q.count>count)
	if not _textures.is_empty():
		var params := PackedFloat32Array([lower.x,lower.y,lower.z,q.count,extent.x,extent.y,extent.z,pitch,
			q.density_kg_m3,q.solid_density,state.bed_y,0,count,int(not marks.is_empty()),_section_view,
			0 if survey.is_empty() else (2 if Optics.RESPONSE.get(state.substance,Vector3.ZERO)!=Vector3.ZERO else 1)])
		_last_samples = q.samples
		_last_regions = regions
		_observation = params
		_pending_field = true
