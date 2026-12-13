extends MultiMeshInstance3D
## Each ovoid represents one airborne ledger lot share, no visual lifetime.
@export var stream_id: String
@export var seed_mesh: PackedScene


func _ready() -> void:
	var source := seed_mesh.instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source.find_children("*", "MeshInstance3D", true, false)[0].mesh
	source.free()
	multimesh.instance_count = 128
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var water := ShaderMaterial.new()
	water.shader = preload("res://art_kit/B_media/water/free_water.gdshader")
	material_override = water


func read_flow(kind: StringName, p: Dictionary) -> void:
	if kind != &"flow_transfer" or p.get("stream_id", "") != stream_id:
		return
	var parts: Array = p.get("ballistic_parcels", [])
	if parts.size() > multimesh.instance_count:
		multimesh.instance_count = ceili(parts.size() / 64.) * 64
	multimesh.visible_instance_count = parts.size()
	for j in parts.size():
		var d: Dictionary = parts[j]
		var v: Vector3 = d.velocity
		var r: float = d.radius_m
		var stretch := 1. + minf(1.76, absf(v.y) * .26)
		var y := v.normalized() if v.length() > .01 else Vector3.UP
		var z := Vector3.RIGHT if absf(y.z) > .91 else Vector3.BACK
		var x := y.cross(z).normalized()
		var tangential := 2.08 * r / sqrt(stretch)
		var basis := Basis(x * tangential, y * (r * 2. * stretch), x.cross(y) * tangential)
		multimesh.set_instance_transform(j, Transform3D(basis, to_local(d.position)))
