extends MultiMeshInstance3D
## One optical mark per launch. The packet still owns all transferable
## water, including the detached shares drawn by DropProjection.
const STRIDE := 64
const LIMIT := 64
@export var subject := ""
@export var carrier: PackedScene
@export var filament := false
@export var membrane := false
var paint: ShaderMaterial
var _generation := -1
var _revision := -1
var _clock := 0.
var _cursor := 0
var _last := -1.
var _lot := ""
var _rng := RandomNumberGenerator.new()
var _issued := 0.


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	paint = material_override.duplicate()
	if not membrane: paint.set_shader_parameter("filament",filament)
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var model := carrier.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.use_colors = true
	multimesh.mesh = model.find_children("*","MeshInstance3D",true,false)[0].mesh
	model.free()
	extra_cull_margin = 4.
	reset_source()


func reset_source() -> void:
	_generation = -1
	_revision = -1
	_clock = 0.
	_cursor = 0
	_last = -1.
	_issued = 0.
	_rng.seed = 89 if membrane else (691 if filament else 257)
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0


func read_phase(kind: StringName, packet: Dictionary) -> void:
	if kind!=&"phase_fraction" or packet.get("world_id")!=subject or not packet.has("moving_phase"): return
	var state: Dictionary = packet.moving_phase
	if not state.has("resolved") or state.substance!="water": return
	if packet.world_generation<_generation: return
	if packet.world_generation==_generation and (_lot!=state.lot or state.revision<=_revision): return
	if packet.world_generation!=_generation:
		reset_source()
		_generation = packet.world_generation
		_lot = state.lot
	_revision = state.revision
	_clock += packet.dt_s
	if _clock-_last>.30:
		multimesh.visible_instance_count = 0
		_cursor = 0
	var q: Dictionary = state.resolved
	var data: PackedByteArray = q.samples
	if data.size()!=q.count*STRIDE: return
	# Air is acquired at deformed, exposed surfaces. Strain decays after
	# separation. Neither mere translation nor a resting film makes spray.
	if state.has("vents") and state.liquid_mg>0:
		_vent(state,packet.dt_s)
	var visits := mini(q.count,40 if filament else 88) if state.liquid_mg>0 and not membrane else 0
	var first := _rng.randi_range(0,maxi(visits-1,0))
	var remaining := ceili(packet.dt_s*(60. if filament else 180.))
	var h := minf(.042,q.spacing_m)
	for i in visits:
		var k := int(((first+i)%visits+_rng.randf()*.999)*q.count/visits)*STRIDE
		var air := data.decode_float(k+44)
		if air<.009 or data.decode_float(k+12)<=0.: continue
		var shear := data.decode_float(k+60)
		var exposure := smoothstep(.009,.117,air)*smoothstep(.013,.179,shear)
		if _rng.randf()>=packet.dt_s*6.7*exposure: continue
		var p := _vec(data,k)
		if p.y<state.bed_y+1.32*h: continue
		var v := _vec(data,k+48)
		var speed := v.length()
		var n := _vec(data,k+16)
		if speed<.28 or n.is_zero_approx(): continue
		var pull := smoothstep(.54,2.65,speed)*smoothstep(.031,.40,shear)
		var outer := smoothstep(-.68,.21,n.dot(v)/speed)
		var chance := pull*outer if filament else (.37+.54*pull)*outer
		if _rng.randf()>=chance: continue
		var span := minf(.063,h*_rng.randf_range(1.14,1.95))
		# Reserve the finest stroke for the most disturbed edges.
		if not filament and pull>.72 and _rng.randf()<.27: span *= .38
		var site := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*span),p+n*(.55*h))
		multimesh.set_instance_transform(_cursor,site)
		multimesh.set_instance_color(_cursor,Color(.5+.5*n.x,.5+.5*n.y,.5+.5*n.z,pull))
		multimesh.set_instance_custom_data(_cursor,Color(v.x,v.y,v.z,_clock))
		_cursor = (_cursor+1)%LIMIT
		_last = _clock
		multimesh.visible_instance_count = mini(LIMIT,multimesh.visible_instance_count+1)
		remaining -= 1
		if remaining<=0: break
	if multimesh.visible_instance_count:
		paint.set_shader_parameter("clock",_clock)
		paint.set_shader_parameter("gravity",q.gravity)
		paint.set_shader_parameter("bed_y",state.bed_y)


# Independent optical samples of the committed outgoing mass. Choose a
# vent in proportion to its flux, never to its position in the packet.
func _vent(state: Dictionary,dt: float) -> void:
	var vents: PackedVector4Array = state.vents
	var total := 0.
	for vent in vents: total+=vent.w
	if total<=0. or dt<=0.: return
	var rate := total/dt
	var activity := 1.-exp(-rate*2.8)
	var density := 320. if membrane else (10. if filament else 31.)
	_issued+=dt*density*activity*(1. if membrane else activity*activity)
	var count := mini(LIMIT,floori(_issued))
	_issued-=count
	var h: float = state.resolved.spacing_m
	for k in count:
		var mass := total*_rng.randf()
		var i := 0
		while i+1<vents.size() and mass>vents[i].w:
			mass-=vents[i].w
			i+=1
		var u := vents[i]
		var p := Vector3(u.x,u.y,u.z)
		var v: Vector3 = state.vent_velocity[i]
		var radius := minf(.058,h*1.5)*sqrt(_rng.randf()) if membrane else 0.
		var angle := _rng.randf_range(0.,TAU)
		p+=Vector3(cos(angle),0.,sin(angle))*radius
		var size: float = (.006+.029*pow(_rng.randf(),2.3))*(.57+.62*activity)
		if not membrane:
			p.y+=minf(.024,.54*h)
			size*=.53 if filament else .39
		var site := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p)
		multimesh.set_instance_transform(_cursor,site)
		var out := Vector3(cos(angle)*.37,1.,sin(angle)*.37).normalized()
		multimesh.set_instance_color(_cursor,Color(.5+.5*out.x,.5+.5*out.y,.5+.5*out.z,activity))
		multimesh.set_instance_custom_data(_cursor,Color(v.x,v.y,v.z,_clock))
		_cursor=(_cursor+1)%LIMIT
		_last=_clock
		multimesh.visible_instance_count=mini(LIMIT,multimesh.visible_instance_count+1)


static func _vec(data: PackedByteArray, offset: int) -> Vector3:
	return Vector3(data.decode_float(offset),data.decode_float(offset+4),data.decode_float(offset+8))
