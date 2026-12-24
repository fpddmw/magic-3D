extends "contact_layer.gd"
## A few short-lived clouds from the dissipated work at each contact.
## No emission from power, mass, acceleration or commanded trajectory.
const Wear = preload("wear.gd")
var air_volume: Node3D
var _alive := {}


func reset_source() -> void:
	super()
	_alive.clear()


## These sub-pixel grains are optical witnesses, with no authority
## over the mass, force or trajectory of the worn surface.
func _drift(dt: float, g: Vector3) -> void:
	if _alive.is_empty(): return
	var rows := []
	var sites := PackedVector3Array()
	for i in _alive.keys():
		var grain: Dictionary = _alive[i]
		if grain.until<=time:
			_alive.erase(i)
			continue
		rows.append(i)
		sites.append(grain.pose.origin)
	if rows.is_empty(): return
	var carrier: PackedVector3Array = air_volume.sample(sites)
	var proposed := PackedVector3Array()
	for k in rows.size():
		var grain: Dictionary = _alive[rows[k]]
		var terminal: Vector3 = carrier[k]+g/grain.rate
		var gain := 1.-exp(-dt*float(grain.rate))
		proposed.append(sites[k]+terminal*dt+(grain.v-terminal)*(gain/grain.rate))
		grain.v = grain.v.lerp(terminal,gain)
	var hits: PackedVector4Array = air_volume.transmission(sites,proposed)
	for k in rows.size():
		var grain: Dictionary = _alive[rows[k]]
		var slip: Array = air_volume.retain(sites[k],proposed[k],hits[k],grain.v)
		grain.pose.origin = slip[0]
		grain.v = slip[1]
		multimesh.set_instance_transform(rows[k],grain.pose)
		multimesh.set_instance_custom_data(rows[k],Color(grain.v.x,grain.v.y,grain.v.z,grain.birth))


func expose(packet: Dictionary) -> void:
	paint.set_shader_parameter("bed",packet.bed_y)
	paint.set_shader_parameter("gravity",packet.gravity)
	var coupled := is_instance_valid(air_volume)
	paint.set_shader_parameter("advected",coupled)
	if coupled: _drift(packet.dt_s,packet.gravity)
	for hit in packet.sites:
		var finish: Dictionary = Wear.FINISH.get(hit.material,{})
		if not finish: continue
		var work: float = Wear.scatter(hit)*finish.powder*sensitivity
		if work<.045: continue
		var strength := 1.-exp(-sqrt(work)*.255)
		var number := mini(17,int(random.randf()+.92*sqrt(work)))
		var normal: Vector3 = hit.normal
		var slide: Vector3 = hit.slip.slide(normal).limit_length(6.)
		for k in number:
			var side := Vector3(random.randfn(),random.randfn(),random.randfn()).slide(normal).normalized()
			var offset := side*random.randf_range(.009,.045)
			var start: Vector3 = hit.at+normal*.018+offset
			var tilt := normal*random.randf_range(.38,1.95)+side*random.randf_range(.55,1.97)
			var v := tilt*(.55+.99*strength)+slide*random.randf_range(.12,.48)
			var spread := (.15+.29*strength)*random.randf_range(.49,1.31)
			var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*spread),start)
			var tint := Color(random.randf(),strength,random.randf(),finish.cool)
			var slot := stamp(pose,Color(v.x,v.y,v.z,time),tint)
			if coupled:
				_alive[slot] = {"pose":pose,"v":v,"birth":time,"until":time+(.43+.57*tint.b)*lifetime_s,
						"rate":float(paint.get_shader_parameter("drag"))*(.66+.65*tint.r)}
