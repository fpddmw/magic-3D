extends "contact_layer.gd"
## Grains can cling briefly to the moving face that lifted them.
## A contact-frame change, lost owner or expired adhesion releases
## from the last measured point velocity. No synthetic body impulse.
const Wear = preload("wear.gd")
var _held := {}


func reset_source() -> void:
	super.reset_source()
	_held.clear()


func expose(packet: Dictionary) -> void:
	paint.set_shader_parameter("bed",packet.bed_y)
	paint.set_shader_parameter("gravity",packet.gravity)
	for slot: int in _held.keys():
		var tag: Dictionary = _held[slot]
		var support: Dictionary = packet.poses.get(tag.owner,{})
		if not support or time>=tag.until:
			_held.erase(slot)
			continue
		var pose: Transform3D = support.pose*tag.local
		var v: Vector3 = support.linear + support.spin.cross(pose.origin-support.pose.origin)
		# Inelastic adhesion cannot provide arbitrarily large acceleration.
		if v.distance_to(tag.v)>tag.pull*packet.dt_s:
			_held.erase(slot)
			continue
		tag.v = v
		multimesh.set_instance_transform(slot,pose)
		multimesh.set_instance_custom_data(slot,Color(v.x,v.y,v.z,time))
		last = time

	for hit in packet.sites:
		var finish: Dictionary = Wear.FINISH.get(hit.material,{})
		if not finish: continue
		var work: float = Wear.scatter(hit)*finish.grit*sensitivity
		if work<.07: continue
		var strength := 1.-exp(-.18*sqrt(work))
		var count := mini(27,int(random.randf()+1.32*sqrt(work)))
		var normal: Vector3 = hit.normal
		var frame: Dictionary = packet.poses.get(hit.owner,{})
		for k in count:
			var side := Vector3(random.randfn(),random.randfn(),random.randfn()).slide(normal).normalized()
			var point: Vector3 = hit.at+normal*.011+side*random.randf_range(.012,.049)
			var extent := random.randf_range(.008,.041)*(.56+.82*strength)
			var lump := Basis(side,random.randf()*TAU).scaled(Vector3(.84,.88,1.36)*extent)
			var pose := Transform3D(lump,point)
			var cling: bool = frame and random.randf()<.25
			var v: Vector3
			if cling:
				v = frame.linear+frame.spin.cross(point-frame.pose.origin)
			else:
				v = hit.slip.slide(normal).limit_length(7.)*random.randf_range(.09,.67)
				v += (normal*random.randf_range(.13,2.53)+side*random.randf_range(.51,2.96))*(.32+.8*strength)
			var slot := stamp(pose,Color(v.x,v.y,v.z,time),Color(random.randf(),strength,random.randf(),finish.cool))
			_held.erase(slot)
			if cling:
				_held[slot] = {"owner":hit.owner,"local":frame.pose.affine_inverse()*pose,
					"until":time+random.randf_range(.06,.41),"v":v,"pull":random.randf_range(9.,55.)}
