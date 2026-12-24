extends "res://art_kit/A_carriers/hydric/part.gd"
## Optical and displacement history share a fixed, world-space lattice.
## Only a completed air step can append to it. Reading from another camera
## or pausing the application never advances the wake.
const Scatter = preload("res://art_kit/B_media/thermal/luminous_transport.glsl")
const Folds = preload("res://art_kit/B_media/thermal/luminous_folds.glsl")
const Curl = preload("res://art_kit/B_media/thermal/eddy_basis.glsl")
static var _eddy_tile := Texture3DRD.new()
static var _readers := 0
## Reconstruction quality affects the observer only. One host pitch is
## subdivided into `refinement` sites for transport, `sharpness` for light.
@export_range(1,4) var refinement := 4
@export_enum("Cell centroid","Point releases","Moving releases") var reconstruction := 2
@export var advect := true
@export_range(4,12) var sharpness := 9
@export_range(0.,2.) var detail := 1.
@export_range(2.,14.) var wavelength := 7.8
@export_range(.0,2.) var folding := 1.24
@export_range(.0,2.) var contrast := 1.19
@export_range(.2,1.2) var memory_s := .34
var cadence := Vector4.ZERO
var _axis_from := Vector4.ZERO
var _axis_to := Vector3.ZERO


var _last_options := PackedFloat32Array()
var _last_tiles := Vector3i.ZERO
var _fold: RID
var _finish: RID
var _repeat: RID
var _views: Array[RID] = []
var _fine := Texture3DRD.new()
var _density: Vector3i
var _last_light: AABB
var _shader: RID
var _pipe: RID
var _rows: RID
var _emissions: RID
var _capacity := 0
var _sampler: RID
var _volumes: Array[RID] = []
var _textures := [Texture3DRD.new(),Texture3DRD.new()]
var _source := Texture3DRD.new()
var _sets: Array[RID] = []
# Pair each material sample with a 2x2x2 block of optical voxels.
var _traces: Array[RID] = []
var _generation := -1
var _step := 0
var _elapsed := 0.
var _birth := Vector2.ZERO
var _size: Vector3i
var _domain: Vector3i
var _index := 0
var _proxy: MeshInstance3D
var _haze_history := false
var _pristine := true


func _ready() -> void:
	super()
	_proxy = find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	_proxy.hide()
	top_level = true
	global_transform = Transform3D.IDENTITY
	if RenderingServer.get_rendering_device():
		RenderingServer.call_on_render_thread(_prepare)


static func _make_tile(rd: RenderingDevice) -> void:
	var shader := rd.shader_create_from_spirv(Curl.get_spirv())
	var pipeline := rd.compute_pipeline_create(shader)
	var desc := RDTextureFormat.new()
	desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	desc.width = 64
	desc.height = 64
	desc.depth = 64
	desc.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	desc.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	var tile := rd.texture_create(desc,RDTextureView.new())
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = 0
	u.add_id(tile)
	var uniforms := rd.uniform_set_create([u],shader,0)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,pipeline)
	rd.compute_list_bind_uniform_set(list,uniforms,0)
	rd.compute_list_dispatch(list,16,16,16)
	rd.compute_list_end()
	_eddy_tile.texture_rd_rid = tile
	for resource in [uniforms,pipeline,shader]: rd.free_rid(resource)


func _prepare() -> void:
	var rd := RenderingServer.get_rendering_device()
	if not _readers: _make_tile(rd)
	_readers+=1
	_shader = rd.shader_create_from_spirv(Scatter.get_spirv())
	if not _shader.is_valid(): return
	_pipe = rd.compute_pipeline_create(_shader)
	var sampler := RDSamplerState.new()
	sampler.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	sampler.repeat_v = sampler.repeat_u
	sampler.repeat_w = sampler.repeat_u
	_sampler = rd.sampler_create(sampler)
	sampler.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	sampler.repeat_v = sampler.repeat_u
	sampler.repeat_w = sampler.repeat_u
	_repeat = rd.sampler_create(sampler)
	_fold = rd.shader_create_from_spirv(Folds.get_spirv())
	_finish = rd.compute_pipeline_create(_fold)


func _allocate(count: int) -> void:
	if not _pipe.is_valid(): return
	var rd := RenderingServer.get_rendering_device()
	_rows = rd.storage_buffer_create(count)
	var desc := RDTextureFormat.new()
	desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	desc.width = _size.x
	desc.height = _size.y
	desc.depth = _size.z
	desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	desc.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	for i in 2:
		_volumes.append(rd.texture_create(desc,RDTextureView.new()))
		_textures[i].texture_rd_rid = _volumes[i]
	desc.format = RenderingDevice.DATA_FORMAT_R16_SFLOAT
	_volumes.append(rd.texture_create(desc,RDTextureView.new()))
	_source.texture_rd_rid = _volumes[2]
	desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	desc.width = (_size.x+1) >> 1
	desc.height = (_size.y+1) >> 1
	desc.depth = (_size.z+1) >> 1
	for i in 4:
		_traces.append(rd.texture_create(desc,RDTextureView.new()))
	desc.width = _density.x
	desc.height = _density.y
	desc.depth = _density.z
	desc.format = RenderingDevice.DATA_FORMAT_R8_UNORM
	_volumes.append(rd.texture_create(desc,RDTextureView.new()))
	_fine.texture_rd_rid = _volumes[3]
	for i in 2:
		var uniforms: Array[RDUniform] = []
		var ids := [_volumes[i],_traces[i],_traces[i+2],_eddy_tile.texture_rd_rid,_volumes[3],_rows]
		for k in ids.size():
			var u := RDUniform.new()
			u.binding = k
			if k==5: u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			elif k==4: u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			else:
				u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				u.add_id(_repeat if k==3 else _sampler)
			u.add_id(ids[k])
			uniforms.append(u)
		_views.append(rd.uniform_set_create(uniforms,_fold,0))


func _reserve(count: int) -> void:
	if _capacity>=count and _emissions.is_valid(): return
	var rd := RenderingServer.get_rendering_device()
	for resource in _sets+[_emissions]:
		if resource.is_valid(): rd.free_rid(resource)
	_sets.clear()
	_capacity = maxi(65536,nearest_po2(count))
	_emissions = rd.storage_buffer_create(_capacity)
	for i in 2:
		var uniforms: Array[RDUniform] = []
		var ids := [_rows,_volumes[1-i],_volumes[i],_traces[1-i],_traces[i],_traces[3-i],_traces[2+i],
			_emissions,_volumes[2]]
		for k in ids.size():
			var u := RDUniform.new()
			u.binding = k
			if k==0 or k==7: u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			elif k%2:
				u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
				u.add_id(_sampler)
			else: u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			u.add_id(ids[k])
			uniforms.append(u)
		_sets.append(rd.uniform_set_create(uniforms,_shader,0))


# Prefix entries delimit the releases in an x-fast host cell. Find the
# first prefix larger than value, without reading the individual points.
static func _after(spans: PackedByteArray,a: int,b: int,value: int) -> int:
	while a<b:
		var mid := (a+b)>>1
		if spans.decode_u32(mid*4)<=value: a=mid+1
		else: b=mid
	return a


static func _light_box(spans: PackedByteArray,n: Vector3i) -> AABB:
	var lo := n
	var hi := Vector3i.ZERO
	for z in n.z:
		var plane := z*n.y*n.x
		if spans.decode_u32(plane*4)==spans.decode_u32((plane+n.x*n.y)*4): continue
		lo.z=mini(lo.z,z)
		hi.z=z+1
		for y in n.y:
			var row := plane+y*n.x
			var start := spans.decode_u32(row*4)
			var end := spans.decode_u32((row+n.x)*4)
			if start==end: continue
			lo.y=mini(lo.y,y)
			hi.y=maxi(hi.y,y+1)
			if spans.decode_u32((row+lo.x)*4)>start:
				lo.x=_after(spans,row,row+lo.x,start)-row-1
			if spans.decode_u32((row+hi.x)*4)<end:
				hi.x=_after(spans,row+hi.x,row+n.x,end-1)-row
	# One host cell for transport's 3x3x3 stencil, one for filtering.
	# Folds never write light outside this support, even for long rolls.
	return AABB(Vector3(lo),Vector3(hi-lo)).grow(2.).intersection(AABB(Vector3.ZERO,Vector3(n)))


func _update(data: PackedByteArray,releases: PackedByteArray,settings: PackedByteArray,options: PackedByteArray,write: int,tiles: Vector3i) -> void:
	if not _pipe.is_valid(): return
	if not _rows.is_valid(): _allocate(data.size())
	_reserve(releases.size())
	if _sets.size()!=2: return
	var rd := RenderingServer.get_rendering_device()
	rd.buffer_update(_rows,0,data.size(),data)
	if not releases.is_empty(): rd.buffer_update(_emissions,0,releases.size(),releases)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,_pipe)
	rd.compute_list_bind_uniform_set(list,_sets[write],0)
	rd.compute_list_set_push_constant(list,settings,settings.size())
	rd.compute_list_dispatch(list,_domain.x,_domain.y,_domain.z)
	if tiles.x>0:
		rd.compute_list_add_barrier(list)
		_dispatch_folds(rd,list,options,write,tiles)
	rd.compute_list_end()


func _dispatch_folds(rd: RenderingDevice, list: int, options: PackedByteArray, write: int, tiles: Vector3i) -> void:
	rd.compute_list_bind_compute_pipeline(list,_finish)
	rd.compute_list_bind_uniform_set(list,_views[write],0)
	rd.compute_list_set_push_constant(list,options,options.size())
	rd.compute_list_dispatch(list,(tiles.x+7)>>3,(tiles.y+3)>>2,(tiles.z+3)>>2)


func read_gas(kind: StringName,packet: Dictionary) -> void:
	if kind!=&"gas_release" or packet.world_id!=subject or packet.world_generation<_generation: return
	if packet.world_generation==_generation and packet.step<=_step: return
	if not RenderingServer.get_rendering_device(): return
	var box: AABB = packet.bounds
	var n := Vector3i((box.size/packet.pitch).round())
	if packet.world_generation!=_generation:
		if _step and n!=_domain: RenderingServer.call_on_render_thread(_free_field)
		_generation = packet.world_generation
		_step = 0
		_elapsed = 0.
		_birth = Vector2.ZERO
		_domain = n
		_last_light = AABB(Vector3.ZERO,Vector3(n))
		var scale_factor := mini(refinement,floori(pow(2_650_000./(n.x*n.y*n.z),1./3.)))
		_size = n*maxi(1,scale_factor)
		_density = n*mini(sharpness,floori(pow(22_000_000./(n.x*n.y*n.z),1./3.)))
		_proxy.custom_aabb = box.grow(.3)
		_haze_history = false
		_pristine = true
		paint.set_shader_parameter("lower",box.position)
		paint.set_shader_parameter("extent",box.size)
		paint.set_shader_parameter("pitch",packet.pitch)
	if _domain!=n: return
	var dt: float = packet.dt
	_elapsed = fposmod(_elapsed+dt,memory_s)
	var secondary := fposmod(_elapsed+.5*memory_s,memory_s)
	# Re-using identical detail at every chart restart makes a steady
	# fire repeat the same silhouette. Renew the hidden map's coordinates
	# only at handover, independently of draw count and camera.
	if _elapsed<dt: _birth.x=fposmod(_birth.x+.381966,1.)
	if secondary<dt: _birth.y=fposmod(_birth.y+.381966,1.)
	var releases: PackedByteArray = packet.emissions
	var count: int = packet.emission_count
	# No visible volume in a cold, clear host. Keep transporting the
	# displacement charts so an existing air current still shapes ignition.
	# A previous haze can leave an optical wake, even in a now empty cell.
	_haze_history = _haze_history or packet.get("soot_mg",1.)!=0. or packet.get("steam_mg",1.)!=0.
	_proxy.visible = count>0 or not packet.lights.is_empty() or _haze_history or packet.get("thermal_j",1.)!=0.
	# Prime once. Before the very first disturbance both displacement
	# charts are identically zero. Advance their clock without uploading
	# a dark, motionless field over and over. A breeze ends this shortcut.
	_pristine = _pristine and not _proxy.visible and packet.get("peak_m_s",1.)==0.
	if _pristine and _step>0:
		_step = packet.step
		return
	# Clear the previous support as the fire moves. Legacy centroid-only
	# observations lack a prefix table and still get a full-domain pass.
	var light := _light_box(releases,n) if count else AABB(Vector3.ZERO,Vector3(n))
	if not count and packet.lights.is_empty(): light=AABB()
	var work := light
	if _last_light.has_volume(): work=work.merge(_last_light) if light.has_volume() else _last_light
	_last_light=light
	var scale_up := _density.x/n.x
	var first := Vector3i(work.position)*scale_up
	var tiles := Vector3i(work.size)*scale_up
	var options := PackedFloat32Array([box.position.x,box.position.y,box.position.z,packet.pitch,
		box.size.x,box.size.y,box.size.z,detail,_birth.x,_birth.y,.5+.5*cos(TAU*_elapsed/memory_s),0.,
		wavelength,folding,contrast,0.,first.x,first.y,first.z,0.])
	var params := PackedFloat32Array([n.x,n.y,n.z,packet.pitch,dt,count,
		float(advect and _step>0 and packet.step==_step+1),float(packet.ground),
		minf(1.,_elapsed/dt),minf(1.,secondary/dt),float(_elapsed>=dt),float(secondary>=dt),
		reconstruction if count else 0,_size.x/n.x,float(packet.has_cover),float(_haze_history)])
	_last_options = options
	_last_tiles = tiles
	_step=packet.step
	_index=1-_index
	RenderingServer.call_on_render_thread(_update.bind(packet.field,releases,params.to_byte_array(),_modulated(),_index,tiles))
	paint.set_shader_parameter("occupancy",_textures[_index])
	paint.set_shader_parameter("source_field",_source)
	paint.set_shader_parameter("flame_field",_fine)


func shape_folds(s: Dictionary) -> void:
	cadence = Vector4.ZERO
	if not s.has("axis"): return
	var a: Vector3 = s.axis[0]
	_axis_from = Vector4(a.x,a.y,a.z,s.radius)
	_axis_to = s.axis[1]
	cadence = s.ink


func _modulated() -> PackedByteArray:
	var options := _last_options.duplicate()
	options[11] = cadence.w
	options[15] = cadence.z
	options[19] = cadence.y
	options.append_array(PackedFloat32Array([_axis_from.x,_axis_from.y,_axis_from.z,_axis_from.w,
			_axis_to.x,_axis_to.y,_axis_to.z,0.]))
	return options.to_byte_array()


## Re-read the same advected charts when the visual layer changes while
## paused. No transport, simulation, emission upload, or renewal here.
func refold() -> void:
	if _last_tiles.x<=0 or _last_options.is_empty(): return
	RenderingServer.call_on_render_thread(_redraw.bind(_modulated(),_index,_last_tiles))


func _redraw(options: PackedByteArray, write: int, tiles: Vector3i) -> void:
	if not _finish.is_valid() or _views.size()!=2: return
	var rd := RenderingServer.get_rendering_device()
	var list := rd.compute_list_begin()
	_dispatch_folds(rd,list,options,write,tiles)
	rd.compute_list_end()


func _exit_tree() -> void:
	if RenderingServer.get_rendering_device(): RenderingServer.call_on_render_thread(_release)


func _free_field() -> void:
	var rd := RenderingServer.get_rendering_device()
	for t in _textures+[_source,_fine]: t.texture_rd_rid = RID()
	for id in _sets+_views+_volumes+_traces+[_rows,_emissions]:
		if id.is_valid(): rd.free_rid(id)
	_sets.clear()
	_views.clear()
	_volumes.clear()
	_traces.clear()
	_rows = RID()
	_emissions = RID()
	_capacity = 0


func _release() -> void:
	_free_field()
	var rd := RenderingServer.get_rendering_device()
	for id in [_sampler,_repeat,_pipe,_shader,_finish,_fold]:
		if id.is_valid(): rd.free_rid(id)
	_readers-=1
	if not _readers:
		var tile := _eddy_tile.texture_rd_rid
		_eddy_tile.texture_rd_rid = RID()
		if tile.is_valid(): rd.free_rid(tile)
