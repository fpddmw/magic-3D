extends RefCounted
## Dress existing supports. Only the original world hosts own collision and mass.
const PLINTH := preload("res://art_kit/props/plinth.glb")
const WALL := preload("res://art_kit/props/cistern_wall.glb")
const PIER := preload("res://art_kit/props/j09_bridge_pier.glb")
const PANEL := preload("res://art_kit/props/j09_bridge_panel.glb")
const CISTERN := preload("res://art_kit/props/cistern.glb")

static func fit(host: Node3D, asset: PackedScene, size: Vector3, center := Vector3.ZERO) -> Node3D:
	var art: Node3D = asset.instantiate()
	var skin: MeshInstance3D = art.find_children("*", "MeshInstance3D", true, false)[0]
	var bounds := skin.transform * skin.get_aabb()
	art.scale = size / bounds.size
	art.position = center - bounds.get_center() * art.scale
	host.add_child(art)
	return art

## Unroll the radial stone courses into the fixture's existing straight, independently
## collapsing bays. Transport the photographed material's tangent frame with each vertex.
static func straight_deck(host: Node3D, size: Vector3) -> void:
	var art: Node3D = PANEL.instantiate()
	var skin: MeshInstance3D = art.find_child("J09BridgePanelStonework", true, false)
	var source := skin.mesh
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var a := source.surface_get_arrays(surface)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		for i in v.size():
			var p := v[i]
			var angle := atan2(-p.z, p.x + 5.2)
			var radius := Vector2(p.x + 5.2, p.z).length()
			var along := size.x / (PI / 8.)
			var radial := size.z / 2.4
			v[i] = Vector3(angle * along, (p.y / .435 - .5) * size.y, (radius - 5.2) * radial)
			var jacobian := Basis(Vector3(-sin(angle)*along/radius, 0, cos(angle)*radial),
				Vector3(0, size.y/.435, 0), Vector3(-cos(angle)*along/radius, 0, -sin(angle)*radial))
			n[i] = (jacobian.inverse().transposed() * n[i]).normalized()
			var tangent := (jacobian * Vector3(t[4*i], t[4*i+1], t[4*i+2])).normalized()
			t[4*i] = tangent.x
			t[4*i+1] = tangent.y
			t[4*i+2] = tangent.z
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = t
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	skin.mesh = mesh
	host.add_child(art)
