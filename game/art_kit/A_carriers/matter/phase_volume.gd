extends "res://art_kit/A_carriers/hydric/part.gd"
## One independent projection of either condensed structure or dispersed
## atmosphere. The imported hull only bounds rays. Geometry lives in the field.
const Sections = preload("res://art_kit/A_carriers/matter/section_projection.gd")
const LIMIT := 128
const Optics = preload("res://art_kit/B_media/matter/phase_optics.gd")
const Scatter = preload("res://art_kit/B_media/matter/support_field.glsl")
@export_enum("solid","aerosol") var channel := "solid"
var size := Vector3i(112,120,80)
var volume := Texture3DRD.new()
var coordinates := Texture3DRD.new()
var lower := Vector3.ZERO
var extent := Vector3.ONE
var occupied := false
var _shader: RID
var _grid: RID
var _chart: RID
var _rows: RID
var _set: RID
var _pipe: RID
var _last_solid := PackedFloat32Array()
var _revision := -1
var _generation := -1
var _lot := ""

func _ready() -> void:
	super()
	top_level = true
	global_transform = Transform3D.IDENTITY
	if channel == "aerosol": size = Vector3i(64,80,48)
	if RenderingServer.get_rendering_device():
		RenderingServer.call_on_render_thread(_allocate)
		paint.set_shader_parameter("occupancy",volume)
		paint.set_shader_parameter("chart",coordinates)

func _allocate() -> void:
	var rd := RenderingServer.get_rendering_device()
	_shader = rd.shader_create_from_spirv(Scatter.get_spirv())
	if not _shader.is_valid(): return
	_pipe = rd.compute_pipeline_create(_shader)
	var desc := RDTextureFormat.new()
	desc.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	desc.width = size.x
	desc.height = size.y
	desc.depth = size.z
	desc.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	desc.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_grid = rd.texture_create(desc,RDTextureView.new())
	_chart = rd.texture_create(desc,RDTextureView.new())
	volume.texture_rd_rid = _grid
	coordinates.texture_rd_rid = _chart
	var capacity := 4096*16 if channel=="aerosol" else LIMIT*(Sections.STRIDE+LIMIT)
	_rows = rd.storage_buffer_create(4*(8+capacity))
	var uniforms: Array[RDUniform] = []
	for rid: RID in [_rows,_grid,_chart]:
		var u := RDUniform.new()
		u.binding = uniforms.size()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if rid == _grid or rid == _chart \
			else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.add_id(rid)
		uniforms.append(u)
	_set = rd.uniform_set_create(uniforms,_shader,0)

func _dispatch(bytes: PackedByteArray, solid: bool) -> void:
	if not _set.is_valid(): return
	var rd := RenderingServer.get_rendering_device()
	rd.buffer_update(_rows,0,bytes.size(),bytes)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list,_pipe)
	rd.compute_list_bind_uniform_set(list,_set,0)
	var props := PackedFloat32Array([0.,0. if solid else 1.,0.,0.])
	rd.compute_list_set_push_constant(list,props.to_byte_array(),16)
	rd.compute_list_dispatch(list,size.x>>3,size.y>>2,size.z>>2)
	rd.compute_list_end()

func _exit_tree() -> void:
	if RenderingServer.get_rendering_device(): RenderingServer.call_on_render_thread(_release)

func _release() -> void:
	volume.texture_rd_rid = RID()
	coordinates.texture_rd_rid = RID()
	var rd := RenderingServer.get_rendering_device()
	for id: RID in [_set,_pipe,_rows,_grid,_chart,_shader]:
		if id.is_valid(): rd.free_rid(id)

func reset_source() -> void:
	_revision = -1
	_generation = -1
	_lot = ""
	_last_solid.clear()
	occupied = false
	hide()

func read_phase(kind: StringName, packet: Dictionary) -> void:
	if kind != &"phase_fraction" or not packet.has("moving_phase") or packet.get("world_id") != subject: return
	var state: Dictionary = packet.moving_phase
	if packet.world_generation < _generation or (packet.world_generation == _generation \
			and (state.lot != _lot or state.revision <= _revision)): return
	_generation = packet.world_generation
	_revision = state.revision
	_lot = state.lot
	var field: Dictionary = state[channel]
	occupied = not field.is_empty() and not field.position.is_empty()
	visible = occupied
	if not occupied: return
	var condensed := channel == "solid"
	if condensed:
		Optics.apply(paint,state.substance)
		paint.set_shader_parameter("melting_k",state.melting_k)
	var points: PackedVector3Array = field.position
	var n := points.size()
	var values := PackedFloat32Array()
	var profile := Sections.new()
	var stride := Sections.STRIDE if condensed else 16
	if condensed: profile.measure(field)
	values.resize(8 + (profile.row_floats() if condensed else stride)*n)
	var lo := points[0]
	var hi := points[0]
	var total := 0.
	var radius_sum := 0.
	for row in n:
		var i: int = profile.order[row] if condensed else row
		var offset := 8 + row*stride
		var p := profile.centre(field,i) if condensed else points[i]
		var r: float = field.radii[i]
		var v: float = float(field.masses_mg[i])*1.e-6 / (field.density_kg_m3 if condensed else .60)
		var support := r*(2.70 if condensed else 1.67)
		var strain: Vector3 = field.stretch[i] if not condensed and field.has("stretch") else Vector3.ZERO
		var aspect := 1.+1.08*smoothstep(.035,1.62,strain.length())
		# A cooling wake scatters over its entrained width when
		# local shear subsides. Renormalise below at the same volume.
		if not condensed and field.has("stretch"):
			var damp := smoothstep(.23,.74,field.wet[i])*(1.-smoothstep(.08,1.1,strain.length()))
			damp *= smoothstep(1.,4.,p.distance_to(field.rest[i])/maxf(.0001,r))
			support += r*damp*1.06
			aspect = lerpf(aspect,.56,damp)
		var anchor: Vector3 = field.rest[i]
		if condensed and field.grain_ids[i]:
			var spin: Vector4 = field.spin[i]
			anchor += Quaternion(spin.x,spin.y,spin.z,spin.w)*(p-points[i])
		total += v
		radius_sum += r*v
		var half := Vector3.ONE*(support*aspect)
		for j in 3:
			values[offset+j] = p[j]
			values[offset+4+j] = anchor[j]
		values[offset+3] = support
		values[offset+7] = 1.56668 * v / (support*support*support)
		values[offset+8] = field.fracture[i] if condensed else field.wet[i]
		values[offset+9] = r
		values[offset+10] = field.piece[i] if condensed else field.velocity[i].y
		values[offset+11] = 0.
		if not condensed and field.has("stretch"):
			var axis := strain.normalized()
			# As the rising wake slows, its broad side opens across the
			# travelled direction. Both shapes meet at unit aspect.
			if aspect<1.:
				axis = (p-anchor).normalized()
				if axis.is_zero_approx(): aspect = 1.
			# Exact axis-aligned extent of the ellipsoid in support_field.
			# The previous bounding sphere left fewer depth samples across
			# a narrow stream when one pocket was heavily stretched.
			for j in 3:
				values[offset+12+j] = axis[j]
				half[j] = support*sqrt(1./aspect+(aspect*aspect-1./aspect)*axis[j]*axis[j])
			values[offset+15] = aspect
			values[offset+3] = support*maxf(aspect,1./sqrt(aspect))
		if condensed:
			for k in 4: values[offset+12+k] = field.spin[i][k]
			half = profile.encode(field,i,values,offset)
		lo = lo.min(p-half)
		hi = hi.max(p+half)
	var mean_radius := maxf(.0001,radius_sum/total)
	lower = lo - Vector3.ONE*.11*mean_radius
	extent = hi - lo + Vector3.ONE*.22*mean_radius
	for j in 3:
		values[j] = lower[j]
		values[4+j] = extent[j]
	values[3] = n
	values[7] = total
	if condensed:
		# Geometry can be at rest while the camera or the thermal
		# account changes. Keep the existing volume in that case.
		if values == _last_solid:
			paint.set_shader_parameter("bed_y",state.bed_y)
			return
		_last_solid = values
		paint.set_shader_parameter("has_facets",not profile.planes.is_empty())
		if not profile.planes.is_empty():
			paint.set_shader_parameter("face_data",profile.planes)
	paint.set_shader_parameter("lower",lower)
	paint.set_shader_parameter("extent",extent)
	paint.set_shader_parameter("pitch",mean_radius)
	paint.set_shader_parameter("bed_y",state.bed_y)
	if RenderingServer.get_rendering_device():
		RenderingServer.call_on_render_thread(_dispatch.bind(values.to_byte_array(),condensed))
