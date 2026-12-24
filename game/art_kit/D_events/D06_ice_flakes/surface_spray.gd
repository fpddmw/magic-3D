extends MultiMeshInstance3D
## One non-colliding optical population per instance. The GPU integrates
## the independent flight from a world-space origin and initial velocity.
const Contacts = preload("surface_contacts.gd")
@export var subject := ""
@export var seed_mesh: PackedScene
@export var surface: ShaderMaterial
@export_range(32,4096) var capacity := 512
@export var diameter_m := .013
@export var ejections_s := 185.
@export var lifetime_s := .82
@export var eject_speed := 1.
@export var response := 1.
@export var surface_release := 1.
@export var impact_release := 1.
var contact := Contacts.new()
var paint: ShaderMaterial
var _cursor := 0
var _spent := 0.
var _last := -10.
var _hit := -10.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var carrier := seed_mesh.instantiate()
	var m: Mesh = carrier.find_children("*","MeshInstance3D",true,false)[0].mesh
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.use_colors = true
	multimesh.mesh = m
	multimesh.instance_count = capacity
	paint = surface.duplicate()
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carrier.free()
	top_level = true
	global_transform = Transform3D.IDENTITY
	extra_cull_margin = 2.
	reset_source()


func reset_source() -> void:
	contact = Contacts.new()
	_clear_flights()


func _clear_flights() -> void:
	_spent = 0.
	_cursor = 0
	_last = -10.
	_hit = -10.
	_rng.seed = hash(seed_mesh.resource_path)
	multimesh.visible_instance_count = 0
	paint.set_shader_parameter("clock_s",0.)
	paint.set_shader_parameter("lifetime_s",lifetime_s)


func _eject(at: Vector3, v: Vector3, width: float, strength: float) -> void:
	var rng := _rng
	var axis := Vector3(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.),rng.randf_range(-1.,1.)).normalized()
	var pose := Basis(axis,rng.randf()*TAU).scaled(Vector3.ONE*width)
	multimesh.set_instance_transform(_cursor,Transform3D(pose,at))
	multimesh.set_instance_custom_data(_cursor,Color(v.x,v.y,v.z,contact.time))
	multimesh.set_instance_color(_cursor,Color(rng.randf(),strength,rng.randf(),rng.randf()))
	multimesh.visible_instance_count = maxi(_cursor+1,multimesh.visible_instance_count)
	_cursor = (_cursor+1)%capacity
	_last = contact.time


func _throw(site: Vector3, axis: Vector3, inherited: Vector3, strength: float, scatter: float) -> void:
	var noise := Vector3(_rng.randf_range(-1.,1.),_rng.randf_range(-1.,1.),_rng.randf_range(-1.,1.))
	var dir := (noise*scatter+axis+Vector3.UP*.36).normalized()
	var at: Vector3 = site+noise*contact.pitch*(.18+.8*_rng.randf())
	var speed := (.27+strength*1.87)*_rng.randf_range(.35,1.28)
	var launch := inherited.limit_length(2.)*.72+dir*eject_speed*speed
	if at.y<contact.floor_y+contact.pitch:
		at.y = maxf(at.y,contact.floor_y+diameter_m*.22)
		launch.y = absf(launch.y)
	var size := (.32+1.22*pow(_rng.randf(),2.1))*diameter_m
	_eject(at,launch,size*(.53+.64*strength),strength)


func read_phase(kind: StringName, packet: Dictionary) -> void:
	if not contact.accept(kind,packet,subject): return
	if contact.new_source: _clear_flights()
	paint.set_shader_parameter("clock_s",contact.time)
	if contact.time-_last>lifetime_s:
		multimesh.visible_instance_count = 0
		_cursor = 0
	if contact.material!="water" or response<=0.: return
	var q: Dictionary = packet.moving_phase.resolved
	custom_aabb = AABB(q.lower,q.upper-q.lower).grow(4.)
	paint.set_shader_parameter("gravity",contact.gravity)
	paint.set_shader_parameter("bed",contact.floor_y)
	var uptake: float = contact.intensity()
	if contact.peak>=0:
		_spent += response*ejections_s*contact.dt*uptake
		var amount := mini(16,floori(_spent))
		_spent = fmod(_spent,1.)
		for i in amount:
			var j: int = contact.select((i+_rng.randf())/amount)
			var v: float = contact.sites.decode_float(j+28)
			_throw(contact.position(j),contact.position(j+16),contact.position(j+32),
				(.38+.6*smoothstep(.01,1.6,v))*sqrt(uptake),1.29)
	else: _spent = 0.
	var shock: float = contact.shock()
	if not contact.cuts.is_empty() and surface_release>0.:
		var edge := 1.-exp(-sqrt(contact.exposed_m2)*3.)
		var impulse := clampf(.22+.56*shock+.6*edge,.0,1.)
		var count := mini(floori(capacity/3.),roundi(response*surface_release*ejections_s*.42*impulse*edge))
		for i in count:
			var at: int = contact.exposed_site((i+_rng.randf())/count)
			_throw(contact.position(at),contact.position(at+16)*.57,contact.position(at+32),impulse,1.4)
	if impact_release>0. and contact.impulse>.45 and contact.time-_hit>.047:
		var spread := roundi(response*impact_release*ejections_s*.18*shock)
		if spread: _hit = contact.time
		for i in spread:
			var hit := contact.impact((i+_rng.randf())/spread)
			var axis: Vector3 = hit.get("normal",-hit.impulse.normalized())
			_throw(hit.position,axis*.64,hit.get("velocity",Vector3.ZERO),shock,.91)

