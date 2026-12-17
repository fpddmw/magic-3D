extends "res://art_kit/A_carriers/hydric/part.gd"
## One consumer and one surface for all liquid samples in the lot.
const ProjectionData = preload("res://art_kit/A_carriers/water/liquid_projection.gd")
const ParcelPaint = preload("res://art_kit/C_dynamics/hydric/parcel_paint.gd")
const Optics = preload("res://art_kit/B_media/matter/phase_optics.gd")
const Scatter = preload("res://art_kit/B_media/water/liquid_occupancy.glsl")
const SIZE := Vector3i(160, 96, 72)

# Six candidates per support at most. Once entrained, each pocket lives
# in the velocity field and can outlast the sample that exposed the water.
const AIR_GROUPS := 6
const POCKET_BYTES := 3 * 16
const AIR_SIZE := Vector3i(80, 48, 36)
const ADDRESS_BYTES := AIR_SIZE.x * AIR_SIZE.y * AIR_SIZE.z * 4
var allocation := ProjectionData.new()
var volume := Texture3DRD.new()
var motion := Texture3DRD.new()
var _air := Texture3DRD.new()
var _charts := Texture3DRD.new()
var _chart_texture: RID
var _sections := Texture3DRD.new()
var _lookup: RID
var _pockets: RID
var _sites: RID
var _air_texture: RID
var _ink_volumes := [Texture3DRD.new(), Texture3DRD.new()]
var _read := 0
var _last_box := AABB()
var _motions: RID
var _velocity: RID
var _tracers: Array[RID] = []
var _waves: Array[RID] = []
var _sampler: RID
var _ink := ParcelPaint.new(ProjectionData.MAX_COUNT)
var _count := 0
var _serials := PackedInt64Array()
var _issued := 0
var _in_solid := PackedInt64Array()
var _unit_mg := 0
var _shader: RID
var _storage: RID
var _grid: RID
var _histogram: RID
var _sets: Array[RID] = []
var _pipeline: RID
var _generation := -1
var _revision := -1
var _lot := ""
var _closed := false


func _ready() -> void:
	super()
	if RenderingServer.get_rendering_device():
		RenderingServer.call_on_render_thread(_allocate)
		paint.set_shader_parameter("field", volume)
		paint.set_shader_parameter("velocity_field", motion)
		paint.set_shader_parameter("air_sites", _air)
		paint.set_shader_parameter("chart_mask", _charts)
		paint.set_shader_parameter("interval_map", _sections)


func _allocate() -> void:
	var rd := RenderingServer.get_rendering_device()
	_shader = rd.shader_create_from_spirv(Scatter.get_spirv())
	if not _shader.is_valid():
		return
	_pipeline = rd.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		return
	var desc := RDTextureFormat.new()
	desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	desc.width = SIZE.x
	desc.height = SIZE.y
	desc.depth = SIZE.z
	desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	desc.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_grid = rd.texture_create(desc, RDTextureView.new())
	volume.texture_rd_rid = _grid
	_velocity = rd.texture_create(desc, RDTextureView.new())
	motion.texture_rd_rid = _velocity
	for tex in _ink_volumes:
		var rid := rd.texture_create(desc, RDTextureView.new())
		_tracers.append(rid)
		tex.texture_rd_rid = rid
	_lookup = rd.texture_create(desc, RDTextureView.new())
	_sections.texture_rd_rid = _lookup
	desc.format = RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
	for i in 2:
		_waves.append(rd.texture_create(desc, RDTextureView.new()))
	desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	desc.width = AIR_SIZE.x
	desc.height = AIR_SIZE.y
	desc.depth = AIR_SIZE.z
	_air_texture = rd.texture_create(desc, RDTextureView.new())
	_air.texture_rd_rid = _air_texture
	desc.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	desc.width = SIZE.x / 8
	desc.height = SIZE.y / 4
	desc.depth = 2 * (SIZE.z / 4)
	_chart_texture = rd.texture_create(desc, RDTextureView.new())
	_charts.texture_rd_rid = _chart_texture
	_pockets = rd.storage_buffer_create(POCKET_BYTES * AIR_GROUPS * ProjectionData.MAX_COUNT)
	_sites = rd.storage_buffer_create(ADDRESS_BYTES)
	var linear := RDSamplerState.new()
	linear.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = rd.sampler_create(linear)
	_storage = rd.storage_buffer_create(4 * (8 + ProjectionData.MAX_COUNT * ProjectionData.STRIDE))
	_motions = rd.storage_buffer_create(16 * (2 * ProjectionData.MAX_COUNT + 1 + 2 * ParcelPaint.MAX_BOUNDARIES))
	_histogram = rd.storage_buffer_create(128 * 4)
	for i in 2:
		var bindings := [
			_uniform(0, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _storage),
			_uniform(1, RenderingDevice.UNIFORM_TYPE_IMAGE, _grid),
			_uniform(2, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _histogram),
			_uniform(3, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _motions),
			_uniform(4, RenderingDevice.UNIFORM_TYPE_IMAGE, _velocity),
			_uniform(5, RenderingDevice.UNIFORM_TYPE_IMAGE, _tracers[i]),
			_uniform(6, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, _sampler),
			_uniform(7, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _pockets),
			_uniform(8, RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, _sites),
			_uniform(9, RenderingDevice.UNIFORM_TYPE_IMAGE, _air_texture),
			_uniform(10, RenderingDevice.UNIFORM_TYPE_IMAGE, _waves[i]),
			_uniform(11, RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, _sampler),
			_uniform(12, RenderingDevice.UNIFORM_TYPE_IMAGE, _chart_texture),
			_uniform(13, RenderingDevice.UNIFORM_TYPE_IMAGE, _lookup)]
		bindings[6].add_id(_tracers[1-i])
		bindings[11].add_id(_waves[1-i])
		_sets.append(rd.uniform_set_create(bindings, _shader, 0))


func _uniform(slot: int, kind: RenderingDevice.UniformType, rid: RID) -> RDUniform:
	var binding := RDUniform.new()
	binding.uniform_type = kind
	binding.binding = slot
	binding.add_id(rid)
	return binding


func _dispatch(bytes: PackedByteArray, velocities: PackedByteArray,
		props: PackedFloat32Array, index: int) -> void:
	if _sets.size() != 2 or not _sets[index].is_valid():
		return
	var rd := RenderingServer.get_rendering_device()
	rd.buffer_update(_storage, 0, bytes.size(), bytes)
	rd.buffer_update(_motions, 0, velocities.size(), velocities)
	rd.buffer_clear(_histogram, 0, 128 * 4)
	rd.buffer_clear(_sites, 0, ADDRESS_BYTES)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, _pipeline)
	rd.compute_list_bind_uniform_set(list, _sets[index], 0)
	rd.compute_list_set_push_constant(list, props.to_byte_array(), props.size()*4)
	rd.compute_list_dispatch(list, SIZE.x / 8, SIZE.y / 4, SIZE.z / 4)
	rd.compute_list_add_barrier(list)
	props[0] = 1.
	rd.compute_list_set_push_constant(list, props.to_byte_array(), props.size()*4)
	rd.compute_list_dispatch(list, 1, 1, 1)
	rd.compute_list_add_barrier(list)
	props[0] = 2.
	rd.compute_list_set_push_constant(list, props.to_byte_array(), props.size()*4)
	rd.compute_list_dispatch(list, AIR_GROUPS, 1, 1)
	rd.compute_list_add_barrier(list)
	props[0] = 3.
	rd.compute_list_set_push_constant(list, props.to_byte_array(), props.size()*4)
	rd.compute_list_dispatch(list, AIR_SIZE.x / 8, AIR_SIZE.y / 4, AIR_SIZE.z / 4)
	rd.compute_list_end()


func _exit_tree() -> void:
	if RenderingServer.get_rendering_device():
		RenderingServer.call_on_render_thread(_release)


func _release() -> void:
	volume.texture_rd_rid = RID()
	var rd := RenderingServer.get_rendering_device()
	motion.texture_rd_rid = RID()
	_air.texture_rd_rid = RID()
	_charts.texture_rd_rid = RID()
	_sections.texture_rd_rid = RID()
	for tex in _ink_volumes:
		tex.texture_rd_rid = RID()
	for id: RID in _sets + [_pipeline, _storage, _histogram, _motions, _grid, _velocity, _air_texture, _chart_texture, _lookup, _pockets, _sites, _sampler, _shader] + _tracers + _waves:
		if id.is_valid(): rd.free_rid(id)


# Explicit ownership handoff between disconnected world instances only.
# A vacancy within the same world retains its generation guard.
func reset_source() -> void:
	_generation = -1
	_revision = -1
	_closed = false
	_lot = ""
	_count = 0
	_issued = 0
	_unit_mg = 0
	_serials.clear()
	_in_solid.clear()
	_last_box = AABB()
	allocation.reset()
	allocation.components = 0
	allocation.shares = Vector3.ZERO
	_ink.reset()
	hide()


# Logical sample serials increase. Packed array positions are not identities.
# Old closed-lot packets retain the fixed-index contract.
func _survivors(s: Dictionary, active: bool, new_generation: bool) -> int:
	var keys: PackedInt64Array = s.get("serials", PackedInt64Array())
	var issued: int = s.get("issued", 0)
	var unit_mg: int = s.get("unit_mg", 0)
	var prior := _count
	if new_generation:
		_ink.reset()
		allocation.reset()
		prior = 0
	elif active or s.get("vacant", false):
		if s.revision == _revision or unit_mg != _unit_mg or issued < _issued:
			return -1
		if _unit_mg == 0 and (s.position.size() != _count or keys != _serials or issued != _issued):
			return -1
		if _issued > 0:
			var keep := PackedInt32Array()
			var row := 0
			var thawed := false
			for token in keys:
				if token > _issued:
					break
				while row < _serials.size() and _serials[row] < token:
					row += 1
				if row == _serials.size() or _serials[row] != token:
					# Same material, no valid liquid-frame history across the solid interval.
					if token not in _in_solid: return -1
					thawed = true
					continue
				keep.append(row)
			prior = keep.size()
			if thawed:
				_ink.reset()
				allocation.reset()
				prior = 0
			elif prior != _count:
				_ink.retain(keep)
				allocation.retain(keep)
		elif s.position.size() < _count:
			return -1
	_unit_mg = unit_mg
	_issued = issued
	_serials = keys.duplicate()
	_in_solid = s.get("bound_serials",PackedInt64Array()).duplicate()
	return prior if s.revision == _revision + 1 else 0


func read_flow(kind: StringName, packet: Dictionary) -> void:
	if kind != &"flow_transfer" or not packet.has("liquid_samples") or packet.world_id != subject:
		return
	var s: Dictionary = packet.liquid_samples
	if packet.world_generation < _generation:
		return
	if packet.world_generation == _generation and (_lot != s.lot or s.revision < _revision or _closed):
		return
	var new_generation: bool = packet.world_generation != _generation
	if new_generation: Optics.apply(paint,packet.medium)
	var prior_issued := 0 if new_generation else _issued
	if s.revision > (1 if new_generation else _revision+1):
		# Attaching to an already running lot or missing a step is not
		# evidence that every surviving cell just crossed an inlet.
		prior_issued = s.get("issued", 0)
	var prior_count := _survivors(s, packet.active, new_generation)
	if prior_count < 0:
		return
	_count = s.position.size()
	_generation = packet.world_generation
	_revision = s.revision
	_lot = s.lot
	_closed = not packet.active and not s.get("vacant", false)
	if not packet.active:
		allocation.components = 0
		allocation.shares = Vector3.ZERO
		_last_box = AABB()
		_ink.reset()
		allocation.reset()
		hide()
		return
	if not prior_count:
		allocation.reset()
		_ink.reset()
	allocation.project(s)
	_ink.update(s, allocation.neighbours, allocation.island_ids, allocation.spacing, prior_issued)
	if not RenderingServer.get_rendering_device():
		return
	_ink.bind(paint)
	# Lock fibre spacing to the material scale for the whole lot. Never
	# slide the paint when cells merge, retire or subdivide.
	if new_generation or _last_box == AABB():
		var scale_m := allocation.spacing
		if _unit_mg > 0: scale_m = pow(_unit_mg / (1.e6 * s.get("density_kg_m3", ProjectionData.Stream.WATER_MG_M3 / 1.e6)), 1./3.)
		paint.set_shader_parameter("brush_scale", 1.52 * clampf(pow(.25 / scale_m, .84), .75, 5.))
	paint.set_shader_parameter("resolve_flux", allocation.has_spans)
	if allocation.has_spans:
		paint.set_shader_parameter("flux_a", allocation.span_a)
		paint.set_shader_parameter("flux_b", allocation.span_b)
	paint.set_shader_parameter("ink_islands", allocation.components)
	paint.set_shader_parameter("lower", allocation.lower)
	paint.set_shader_parameter("extent", allocation.extent)
	paint.set_shader_parameter("pitch", allocation.spacing)
	var lo := _last_box.position
	var span := _last_box.size
	var gravity: Vector3 = s.get("gravity_m_s2", Vector3.DOWN*9.81)
	var props := PackedFloat32Array([0., s.get("dt_s", 0.), prior_count, allocation.components,
		lo.x, lo.y, lo.z, 0., span.x, span.y, span.z, 0.,
		gravity.x, gravity.y, gravity.z, int(s.revision) % 16777216])
	_read = 1 - _read
	paint.set_shader_parameter("ink_field", _ink_volumes[_read])
	RenderingServer.call_on_render_thread(_dispatch.bind(allocation.allocation.to_byte_array(),
		_ink.motion_data(), props, _read))
	_last_box = AABB(allocation.lower, allocation.extent)
	show()
