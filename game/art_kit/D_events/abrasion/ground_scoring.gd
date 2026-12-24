extends "contact_layer.gd"
## Short, overlapping footprints on a verified continuous bearing.
## No segment connects successive manifold vertices. Edges, other bodies
## and raised ledges never receive an infinite decal.
const Wear = preload("wear.gd")


func expose(packet: Dictionary) -> void:
	for hit in packet.sites:
		if not hit.bed: continue
		var finish: Dictionary = Wear.FINISH.get(hit.material,{})
		if not finish: continue
		var wear: float = Wear.rubbing(hit)*finish.mark*sensitivity
		if wear<.025: continue
		var depth := 1.-exp(-.092*wear)
		var n: Vector3 = hit.normal
		var motion: Vector3 = hit.slip.slide(n)
		if motion.is_zero_approx(): continue
		var tangent := motion.normalized()
		var lateral := n.cross(tangent)
		var size := (.014+.062*sqrt(depth))*random.randf_range(.73,1.27)
		var contact: Vector3 = hit.at
		contact.y = packet.bed_y
		var path: float = minf(.165,motion.length()*packet.dt_s)
		var frame := Basis(tangent*(path+.063),lateral*size,n*size)
		var point := contact+n*(.0011+random.randf()*.00065)
		stamp(Transform3D(frame,point),Color(random.randf(),sqrt(depth),finish.cool,time),
			Color(random.randf(),random.randf(),hit.wet,1.))
