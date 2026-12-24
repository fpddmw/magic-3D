extends MultiMeshInstance3D
## A single grain per live material fragment. Position, cooling, flight,
## impact and extinction belong to the shared world, including in clay.
@export var subject := ""
@export var grain: PackedScene
@export var shutter_s := .007
var _unit: Transform3D


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var specimen := grain.instantiate()
	var shape := specimen.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var box := shape.mesh.get_aabb()
	_unit = Transform3D(Basis.from_scale(Vector3.ONE/box.size),Vector3.ZERO).translated_local(-box.get_center())
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = shape.mesh
	specimen.free()
	material_override = material_override.duplicate()


func set_clay(enabled: bool) -> void:
	material_override.set_shader_parameter("pure_clay",enabled)


func read_gas(kind: StringName,packet: Dictionary) -> void:
	if kind!=&"gas_release" or packet.world_id!=subject: return
	var rows: PackedFloat32Array = packet.fragments.to_float32_array()
	var count := rows.size()>>3
	if count>multimesh.instance_count: multimesh.instance_count = maxi(count,32)*2
	multimesh.visible_instance_count = count
	for i in count:
		var offset := i*8
		var p := Vector3(rows[offset],rows[offset+1],rows[offset+2])
		var v := Vector3(rows[offset+3],rows[offset+4],rows[offset+5])
		var mg := rows[offset+7]
		var kelvin := rows[offset+6]
		var d := pow(mg*1.e-6/164.,1./3.)
		var axis := v.normalized() if v.length_squared()>.000001 else Vector3.UP
		var u := axis.cross(Vector3.RIGHT if absf(axis.x)<.86 else Vector3.UP).normalized()
		var streak := v.length()*shutter_s
		var frame := Basis(u*d,axis*(d+streak),u.cross(axis)*d*.65)
		var transform_m := Transform3D(frame,p-axis*(.5*streak))*_unit
		multimesh.set_instance_transform(i,transform_m)
		multimesh.set_instance_custom_data(i,Color(smoothstep(412.,1010.,kelvin),d/(d+streak),0.,1.))
