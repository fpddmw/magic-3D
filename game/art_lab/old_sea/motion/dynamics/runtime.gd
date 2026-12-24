extends RefCounted
## The movement desk is the only clock. One native session owns all cloth
## and guides in a bundle. A hidden layer is still present in the solver.

const SCHEMA := 4411
const HEADER := 9
const CONFIG := "res://../.local/old_sea_workbench/dynamics/platform/tailoring.gdextension"
var native: RefCounted
var surfaces := {}
var frames: Array[Dictionary] = []
var fit_joints := {}
var supports := PackedInt32Array()
var slots := PackedInt32Array()
var height_slots := PackedInt32Array()
var gates := PackedFloat32Array()
var offsets: Array[Dictionary] = []
var copies: Array[MeshInstance3D] = []
var shapes: Array[Dictionary] = []
var guides: Array = []
var gravity := Vector3(0,-9.81,0)
var wind := Vector3.ZERO
var density := 1.225
var gusts: Array[Dictionary] = []
var floor_plane := Plane(Vector3.UP,0.0)
var contacts := true
var enabled := true
var correctives := true
var raw := false
var previous_time := -1.0
var last_take := ""
var previous_place := false
var started := false
var contact_count := 0
var report := PackedFloat32Array()
var sample_usec := 0
var solve_usec := 0
var display_usec := 0
var control_count := 0
var fault := ""
var field := PackedFloat32Array()

class Accessory:
	var skeleton: Skeleton3D
	var roots: Array[Dictionary] = []
	var links: Array[Dictionary] = []
	var enabled := true
	var started := false
	var air_velocity := Vector3.ZERO

	# Compatibility with the desk's accessory switch. All simulation and
	# posing are done by the same owner as the surface, once per sample.
	func advance(_room, _seconds: float, _seek := false) -> void:
		started = true


static func basis_of(rows: Array) -> Transform3D:
	var mat := Basis(Vector3(rows[0][0],rows[0][1],rows[0][2]),
		Vector3(rows[1][0],rows[1][1],rows[1][2]),Vector3(rows[2][0],rows[2][1],rows[2][2]))
	return Transform3D(mat.transposed(),Vector3(rows[0][3],rows[1][3],rows[2][3]))


func _accessory(room, folder: String, obj: Dictionary) -> String:
	var path := folder.path_join(str(obj.file))
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != obj.sha256:
		return "附件与引导线不配对 " + path
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path,state) != OK: return "无法读取附件 " + path
	var scene := doc.generate_scene(state) as Node3D
	if not scene: return "附件未生成 " + path
	room.actor.add_child(scene)
	var list := scene.find_children("*","Skeleton3D",true,false)
	if list.size()!=1: return "附件需要一副骨架"
	var bundle := Accessory.new()
	var sk: Skeleton3D = list[0]
	bundle.skeleton=sk
	var taken := {}
	for x: Dictionary in obj.roots:
		var id:=sk.find_bone(x.bone)
		if id<0 or taken.has(id) or not room.lookup.has(x.source): return "附件挂点缺失或重复 " + str(x.bone)
		taken[id]=true
		bundle.roots.append({"bone":id,"source":x.source,
			"offset":room.bones.get_bone_global_rest(room.lookup[x.source]).affine_inverse()*sk.get_bone_global_rest(id)})
	for x: Dictionary in obj.links:
		var id:=sk.find_bone(x.bone)
		if id<0 or taken.has(id) or x.slot<0 or x.slot>=control_count: return "引导线缺失或重复 " + str(x.bone)
		taken[id]=true
		bundle.links.append({"bone":id,"slot":int(x.slot),"rest":basis_of(x.bind)})
	var group: String = obj.group
	if not room.outfits.has(group): room.outfits[group]=[]
	for mesh: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		room.outfits[group].append(mesh)
		mesh.extra_cull_margin=12.0
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		room.colors[mesh]=[]
		for j in mesh.mesh.get_surface_count():
			var src:=mesh.mesh.surface_get_material(j) as StandardMaterial3D
			var mat:=src.duplicate() as StandardMaterial3D if src else StandardMaterial3D.new()
			mat.roughness=.68
			mat.metallic_specular=.24
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			mesh.set_surface_override_material(j,mat)
			room.colors[mesh].append(mat)
	guides.append(bundle)
	if not room.hair: room.hair=bundle
	return ""


func attach(room, folder: String) -> String:
	var meta: Dictionary=room.data.extra
	var config: Dictionary=meta.dynamics
	if not int(config.get("schema",0)) in [4403,4404,4405,4406,4407,4408,4409,4410,SCHEMA]: return "请用当前工作台重新发布布面"
	var path:=folder.path_join(str(config.file))
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=config.sha256:
		return "动力学与试穿版本不一致"
	if not ClassDB.class_exists("TailoringDynamics"):
		var file:=ProjectSettings.globalize_path(CONFIG).simplify_path()
		if not FileAccess.file_exists(file): return "请先运行 studio.command dynamics build"
		if GDExtensionManager.load_extension(file)!=GDExtensionManager.LOAD_STATUS_OK:
			return "本机动力学库无法装入，请重新构建"
	native=ClassDB.instantiate("TailoringDynamics") as RefCounted
	if not native: return "未找到动力学类"
	var data:=FileAccess.get_file_as_bytes(path).to_float32_array()
	var result:PackedFloat32Array=native.call("request",data)
	control_count=int(config.controls)
	if result.size()!=HEADER or int(result[7])!=int(config.points) or int(result[8])!=control_count:
		return "挂接数量与导出数据不符"
	for f: Dictionary in config.frames:
		if not room.lookup.has(f.bone) or fit_joints.has(f.bone): return "活动挂点缺失或重复 " + str(f.bone)
		var inv:=basis_of(f.inverse)
		frames.append({"id":room.lookup[f.bone],"inverse":inv})
		fit_joints[f.bone]=inv
	for _pin in config.gates:gates.append(1.)
	for channel in config.get("shape_rest",[]):
		var slot:int=room.shape.find_blend_shape_by_name(str(channel[0]))
		if slot<0:return "接触壳缺少原修形 "+str(channel[0])
		offsets.append({"index":slot,"value":float(channel[1])})
	if int(config.schema)<4411 and not offsets.is_empty():return "请核对挂点的制版通道"
	var missing: Dictionary=meta.required_panels.duplicate()
	var used:={}
	var assigned:={}
	var occupied:={}
	for layer:Dictionary in config.surfaces:
		if not missing.has(layer.key) or layer.targets!=missing[layer.key]:
			return "裁片与对应显示面不一致 " + str(layer.key)
		if not room.lookup.has(layer.anchor):return "父骨缺失 " + str(layer.anchor)
		var total:=0
		for key: String in layer.targets:
			if assigned.has(key) or not room.pieces.has(key):return "裁片重复或缺失 " + key
			var item:Dictionary=meta.wardrobe.items.get(key,{})
			if item.get("panel")!=layer.key or item.has("motion"):return "裁片驱动冲突 " + key
			assigned[key]=true
			var mesh:MeshInstance3D=room.pieces[key]
			total+=mesh.mesh.get_surface_count()
			var raw_id:=mesh.find_blend_shape_by_name("Drape")
			if raw_id>=0:shapes.append({"mesh":mesh,"id":raw_id})
		if total!=int(layer.bindings):return "显示面数改变 " + str(layer.key)
		for j in int(layer.count):
			var name:=str(layer.prefix)+str(j)
			var slot:=int(layer.start)+j
			var id:=room.bones.find_bone(name) as int
			if id<0 or used.has(id) or room.bones.get_bone_parent(id)!=room.lookup[layer.anchor]:
				return "支撑缺失、重复或挂错 " + name
			if slot<0 or slot>=control_count or occupied.has(slot):return "支撑地址重叠 " + name
			occupied[slot]=true
			used[id]=true
			supports.append(id)
			slots.append(HEADER+slot*7)
			height_slots.append(HEADER+control_count*7+slot)
		surfaces[layer.key]={"fit_joints":fit_joints,"layer":layer}
		missing.erase(layer.key)
	if not missing.is_empty():return "缺少独立裁片 " + str(missing.keys())
	for key: String in config.mirrors:
		var item:MeshInstance3D=room.pieces.get(key)
		if not item or item.get_blend_shape_count()!=room.shape.get_blend_shape_count() or assigned.has(key):
			return "贴身层与人体修形不符 " + key
		copies.append(item)
	for item: Dictionary in config.accessories:
		for link:Dictionary in item.links:
			if occupied.has(int(link.slot)):return "重复的引导线"
			occupied[int(link.slot)]=true
		var problem:=_accessory(room,folder,item)
		if problem:return problem
	if occupied.size()!=control_count:return "存在游离支撑"
	return ""


func mirror(room) -> void:
	for item in copies:
		for i in room.shape.get_blend_shape_count():
			item.set_blend_shape_value(i,room.shape.get_blend_shape_value(i) if correctives else 0.)


func _packet(room, seconds:float, reset:bool) -> PackedFloat32Array:
	var v:=wind
	if room.hair: v+=room.hair.air_velocity
	var input:=PackedFloat32Array([1.,2.,0.,0.,0.]) if reset else PackedFloat32Array([2.,2.,seconds])
	input.append_array(PackedFloat32Array([gravity.x,gravity.y,gravity.z,v.x,v.y,v.z,density,
			floor_plane.normal.x,floor_plane.normal.y,floor_plane.normal.z,floor_plane.d,float(contacts)]))
	var sk:Skeleton3D=room.bones
	var model:=sk.global_transform
	for target: Dictionary in frames:
		var f:Transform3D=model*sk.get_bone_global_pose(target.id)*target.inverse
		var r:=f.basis.orthonormalized().get_rotation_quaternion()
		input.append_array(PackedFloat32Array([f.origin.x,f.origin.y,f.origin.z,r.x,r.y,r.z,r.w]))
	input.append_array(gates)
	for shape in offsets:
		var value:float=room.shape.get_blend_shape_value(shape.index) if correctives else 0.0
		input.append(value-float(shape.value))
	input.append(gusts.size())
	for gust:Dictionary in gusts:
		var p:Vector3=gust.position
		var flow:Vector3=gust.velocity
		input.append_array(PackedFloat32Array([p.x,p.y,p.z,flow.x,flow.y,flow.z,gust.radius]))
	return input


func _display(room) -> void:
	var sk:Skeleton3D=room.bones
	var follow:=enabled and not raw
	for shape in shapes:shape.mesh.set_blend_shape_value(shape.id,1.0 if raw else 0.0)
	for i in supports.size():
		var k:=slots[i]
		var bone:=supports[i]
		var p:=Vector3(field[k],field[k+1],field[k+2])
		var q:=Quaternion(field[k+3],field[k+4],field[k+5],field[k+6])
		sk.set_bone_pose_position(bone,p if follow else Vector3.ZERO)
		sk.set_bone_pose_rotation(bone,q if follow else Quaternion.IDENTITY)
		# Native compensation keeps the point on the material triangle.
		# This affects only its fine residual, never the root or skin distance.
		var high := field[height_slots[i]] if follow else 1.0
		sk.set_bone_pose_scale(bone,Vector3.ONE * high)
	for bundle in guides:
		var rig:Skeleton3D=bundle.skeleton
		var local:=rig.global_transform.affine_inverse()
		for a:Dictionary in bundle.roots:
			rig.set_bone_global_pose(a.bone,local*room.pose(a.source)*a.offset)
		for a:Dictionary in bundle.links:
			if not bundle.enabled:
				rig.reset_bone_pose(a.bone)
				continue
			var k:=HEADER+7*int(a.slot)
			var p:=Vector3(field[k],field[k+1],field[k+2])
			var q:=Quaternion(field[k+3],field[k+4],field[k+5],field[k+6])
			rig.set_bone_global_pose(a.bone,local*Transform3D(Basis(q),p)*a.rest)
		bundle.started=true


func advance(room, seconds: float, seek := false) -> void:
	if fault:return
	previous_time=room.sample_time
	last_take=room.current_name
	var t:=Time.get_ticks_usec()
	mirror(room)
	var reset:=seek or not started
	if reset or seconds>0.:
		var packet:=_packet(room,seconds,reset)
		# 2 returns poses, 8 adds the thickness left in compressed folds.
		packet[1]=10.
		var t1:=Time.get_ticks_usec()
		field=native.call("request",packet)
		var t2:=Time.get_ticks_usec()
		if field.size()!=HEADER+8*control_count:
			fault="动力学终止，请重建工作台原生库并核对试穿输入"
			push_error(fault)
			return
		report=field.slice(0,HEADER)
		contact_count=int(report[2]+report[3])
		sample_usec=t1-t
		solve_usec=t2-t1
		started=true
		t=t2
	_display(room)
	display_usec=Time.get_ticks_usec()-t
