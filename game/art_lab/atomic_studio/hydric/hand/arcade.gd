extends RefCounted
## Assemble the gallery's imported stone spans into a perimeter outside
## the walkable floor. These are only the studio's light receivers.
static func arrange(screen: Node3D, spans: int) -> bool:
	var column := screen.find_child("shaft",true,false) as MeshInstance3D
	var arch := screen.find_child("arch",true,false) as MeshInstance3D
	var steps := screen.find_child("Steps",true,false) as MeshInstance3D
	if not column or not arch or not steps or spans<10: return false
	column.material_override.set_shader_parameter("circular",true)
	var rise := arch.position.y
	var chord := arch.mesh.get_aabb().size.x
	var angle := TAU/spans
	var radius := chord*.5/sin(.5*angle)
	var outer: Array[MeshInstance3D] = []
	var inner: Array[MeshInstance3D] = []
	var arches: Array[MeshInstance3D] = []
	for mesh in screen.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==column.mesh:
			if mesh.position.z<column.position.z-1.: outer.append(mesh)
			else: inner.append(mesh)
		elif mesh.mesh==arch.mesh: arches.append(mesh)
	for row in [inner,outer,arches]:
		if row.is_empty() or row.size()>spans: return false
		while row.size()<spans:
			var replica := row[0].duplicate() as MeshInstance3D
			screen.add_child(replica)
			row.append(replica)
	for i in spans:
		var axes := Basis(Vector3.UP,angle*i)
		var between := Basis(Vector3.UP,angle*(i+.5))
		inner[i].transform = Transform3D(axes,-axes.z*radius)
		outer[i].transform = Transform3D(between,-between.z*(radius+4.8))
		arches[i].transform = Transform3D(between,-between.z*(radius*cos(angle*.5))+Vector3.UP*rise)
	var opposite := steps.duplicate() as MeshInstance3D
	screen.add_child(opposite)
	opposite.rotation.y += PI
	return true
