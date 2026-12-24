extends Node3D
## Read a workbench bundle directly, keeping glTF rest, skin, morph and animation together.
## Scene placement stays separate from the Root already inside the skeleton.

const FORMAT := "old-sea/movement-1"
const RAMP := preload("res://art_lab/old_sea/motion/inspection_color.gdshader")
var data: Dictionary
var lod_levels := 0
var palette: RefCounted
var posture: RefCounted
var require_panels := false
var actor: Node3D
var bones: Skeleton3D
var player: AnimationPlayer
var outfits := {}
var pieces := {}
var colors := {}
var current := {}
var sample_time := 0.0
var current_name := ""
var warning := ""
var frame := 1
var fps := 30.0
var source_name := ""
var shape: MeshInstance3D
var lookup := {}
var guide: ShaderMaterial
var pivot := Vector3.ZERO
var take_map := {}
var relief: Environment
var hair: RefCounted
var wardrobe: RefCounted

@onready var eye: Camera3D = $Camera


func load_bundle(folder: String) -> String:
	var file := folder.path_join("motion.json")
	if not FileAccess.file_exists(file):
		return "未找到动作清单   " + file
	var study: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not study is Dictionary or study.get("format") != FORMAT:
		return "动作清单版本不符"
	data = study
	var meta: Dictionary = data.get("extra", {})
	if require_panels and meta.get("required_panels", {}).is_empty():
		return "此入口需要逐片支撑，旧版请从历史试衣入口打开"
	if meta.has("required_panels") and not meta.has("wardrobe"):
		return "动作包缺少制衣数据"
	source_name = folder.get_file()
	var path := folder.path_join(String(data.file))
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != data.sha256:
		return "模型与动作清单校验不一致"
	var reader := GLTFDocument.new()
	var state := GLTFState.new()
	var result := reader.append_from_file(path, state)
	if result != OK:
		return "glTF 读取失败 %d" % result
	if meta.has("finish"):
		# Preserve the corrective deltas and eyelid silhouettes at every range.
		for item in state.get_meshes():
			var mesh:ImporterMesh=item.mesh
			if not mesh or mesh.get_blend_shape_count()>0: continue
			if mesh.get_surface_count()<2 or mesh.get_surface_arrays(0)[Mesh.ARRAY_VERTEX].size()<450:continue
			mesh.generate_lods(25.,55.,[])
			for i in mesh.get_surface_count():lod_levels+=mesh.get_surface_lod_count(i)
	fps = data.fps
	actor = reader.generate_scene(state, fps, false, false) as Node3D
	if not actor:
		return "无法生成动作场景"
	add_child(actor)
	var sk := actor.find_children("*", "Skeleton3D", true, false)
	var ap := actor.find_children("*", "AnimationPlayer", true, false)
	if sk.size() != 1 or ap.size() != 1:
		return "需要同一副骨架和一个动画库"
	bones = sk[0]
	player = ap[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for bone: String in data.bones:
		var i := bones.find_bone(bone)
		if i < 0:
			return "缺少骨  " + bone
		lookup[bone] = i
	for item: Dictionary in data.clips:
		if not player.has_animation(item.track):
			return "缺少片段  " + item.name
		take_map[item.name] = item
	for obj: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
		if not data.parts.has(str(obj.name)):
			continue
		var rec: Dictionary = data.parts[str(obj.name)]
		var category := str(rec.key).get_slice(".", 0)
		pieces[rec.key] = obj
		if category == "skin":
			shape = obj
		if category in ["fabric","support"]:
			category = str(rec.key)
		if not outfits.has(category):
			outfits[category] = []
		outfits[category].append(obj)
		# Some stationary bounds stay at the bind origin for long, advancing clips.
		obj.extra_cull_margin = 12.0
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		var inspection: ShaderMaterial
		if rec.get("color") is Dictionary and rec.color.get("uv", -1) == 1:
			var stops := PackedVector4Array()
			for item: Array in rec.color.stops:
				stops.push_back(Vector4(item[0], item[1], item[2], item[3]))
			if stops.size() < 2 or stops.size() > 16:
				return "检视色带格式不符"
			inspection = ShaderMaterial.new()
			inspection.shader = RAMP
			inspection.set_shader_parameter("count", stops.size())
			stops.resize(16)
			inspection.set_shader_parameter("stops", stops)
		var mats: Array[Material] = []
		for i in obj.mesh.get_surface_count():
			if inspection:
				mats.append(inspection)
				obj.set_surface_override_material(i, inspection)
				continue
			var raw := obj.mesh.surface_get_material(i) as StandardMaterial3D
			var mat := raw.duplicate() as StandardMaterial3D if raw else StandardMaterial3D.new()
			mat.roughness = maxf(0.58, mat.roughness)
			mat.metallic = 0.0
			mat.metallic_specular = 0.25
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mats.append(mat)
			obj.set_surface_override_material(i, mat)
		colors[obj] = mats
	if not shape:
		return "缺少蒙皮主体"
	if shape.get_blend_shape_count() != data.correctives.size():
		return "关节修形通道不全"
	guide = $Floor.mesh.material
	eye.environment = $Studio.environment
	var accessory := str(data.get("extra", {}).get("hair", ""))
	if meta.has("dynamics"):
		wardrobe=preload("res://art_lab/old_sea/motion/dynamics/runtime.gd").new()
		var problem:String=wardrobe.attach(self,folder)
		if problem:return problem
	elif accessory == "locks.glb":
		hair = preload("res://art_lab/old_sea/motion/locks.gd").new()
		var issue: String = hair.attach(self, folder.path_join(accessory))
		if not issue.is_empty(): return issue
	if not wardrobe and data.get("extra",{}).has("wardrobe"):
		wardrobe = preload("res://art_lab/old_sea/motion/wardrobe.gd").new()
		var reason: String = wardrobe.attach(self, data.extra.wardrobe, state)
		if not reason.is_empty(): return reason
	if meta.has("finish"):
		palette=preload("res://art_lab/old_sea/motion/old_sea_palette.gd").new()
		var issue:String=palette.attach(self, folder, meta.finish)
		if not issue.is_empty(): return issue
	if meta.has("dress_rig"):
		posture=preload("res://art_lab/old_sea/motion/dress_pose.gd").new()
		var error:String=posture.attach(self,folder,meta.dress_rig)
		if error!="":return error
	show_take(data.active)
	if wardrobe: wardrobe.advance(self, 0., true)
	if hair: hair.advance(self, 0.0, true)
	return ""


func show_take(key: String) -> void:
	if not take_map.has(key):
		return
	current = take_map[key]
	current_name = key
	player.play(current.track)
	player.advance(0.0)
	observe(0.0)


func duration() -> float:
	return (float(current.frames) - 1.0) / fps


func event_time(tag: String) -> float:
	for e: Dictionary in current.events:
		if e.name == tag:
			return (float(e.frame) - 1.0) / fps
	return -1.0


func pose(bone: String) -> Transform3D:
	return bones.global_transform * bones.get_bone_global_pose(lookup[bone])


func landmark(key: String) -> Vector3:
	if key == "rod" or key == "finial":
		if not data.prop:
			return pose("RightHand").origin
		var v: Array = data.prop.base if key == "rod" else data.prop.top
		return pose("StaffSocket") * Vector3(v[0], v[1], v[2])
	if data.probes.has(key):
		var label: Dictionary = data.probes[key]
		var local: Array = label.local
		return pose(label.bone) * Vector3(local[0], local[1], local[2])
	return pose(key).origin


func observe(seconds: float, in_place := false) -> void:
	sample_time = clampf(seconds, 0, duration())
	frame = roundi(sample_time * fps) + 1
	actor.transform = Transform3D.IDENTITY
	player.seek(sample_time, true)
	pivot = landmark("Root")
	pivot.y = 0
	if in_place:
		actor.position = -pivot
		pivot = Vector3.ZERO


func part(key: String, enabled: bool) -> void:
	for obj: MeshInstance3D in outfits.get(key, []):
		obj.visible = enabled


func lighting(mode: int, scale_lines: bool) -> void:
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color("cecac2")
	clay.roughness = 0.84
	clay.metallic_specular = 0.21
	var silhouette := StandardMaterial3D.new()
	silhouette.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	silhouette.albedo_color = Color("193039")
	for obj: MeshInstance3D in colors:
		obj.material_override = silhouette if mode == 2 else (clay if mode == 1 else null)
	guide.set_shader_parameter("show_scale", scale_lines)
	# The inspection booth has a neutral reference and a fixed two-sided setup
	# to reveal the turn of the limbs from both sides during a live reversal.
	var sculpt := mode == 4
	if sculpt and not relief:
		relief = $Studio.environment.duplicate()
		relief.background_color = Color("d1cec5")
		relief.ambient_light_color = Color("cedbe8")
		relief.ambient_light_energy = 0.31
		relief.tonemap_exposure = 1.08
		relief.ssao_radius = 0.075
		relief.ssao_intensity = 2.4
		relief.ssao_light_affect = 0.7
		relief.ssao_power = 1.7
	eye.environment = relief if sculpt else $Studio.environment
	guide.set_shader_parameter("seamless", sculpt)
	guide.set_shader_parameter("horizon", relief.background_color if sculpt else null)
	guide.set_shader_parameter("marble", Color("c0bdb7") if sculpt else null)
	guide.set_shader_parameter("far_tone", Color("a9aaa3") if sculpt else null)
	$Key.rotation_degrees = Vector3(-35, -41, 0) if sculpt else Vector3(-47, 37, 0)
	$Key.light_color = Color("ffebd9") if sculpt else Color(1, 0.909, 0.775)
	$Key.light_energy = 2.3 if sculpt else 1.16
	$Key.shadow_blur = 2.3 if sculpt else 1.6
	$Key.shadow_opacity = 0.65 if sculpt else 0.86
	$Key.directional_shadow_max_distance = 15.0 if sculpt else 17.0
	$Rim.rotation_degrees = Vector3(-29, 130, 0) if sculpt else Vector3(-29, -142, 0)
	$Rim.light_color = Color("fff0dd") if sculpt else Color(0.851, 0.923, 1)
	$Rim.light_energy = 1.48 if sculpt else 0.52
	$Rim.shadow_enabled = sculpt
	$Fill.light_color = Color("dbe7ff") if sculpt else Color(0.911, 0.942, 1)
	$Fill.rotation_degrees = Vector3(-30, -156, 0) if sculpt else Vector3(-6, -47, 0)
	$Fill.light_energy = 0.38 if sculpt else 0.21
	if mode == 3:
		$Key.rotation_degrees = Vector3(-27, 70, 0)
		$Key.light_energy = 1.42
		$Fill.light_energy = 0.10
	if palette: palette.light(self,mode)


func camera_at(centre: Vector3, angle: float, pitch: float, distance: float, fov: float, ortho := false) -> void:
	var v := Vector3(sin(angle) * cos(pitch), sin(pitch), cos(angle) * cos(pitch))
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho else Camera3D.PROJECTION_PERSPECTIVE
	eye.fov = fov
	# Cut the overhead view just above the ankles. Hair and torso otherwise hide both feet.
	eye.near = maxf(0.012, distance + (centre.y - 0.29) / sin(pitch)) if pitch > deg_to_rad(83.0) else 0.012
	eye.size = 2.0 * distance * tan(deg_to_rad(fov) * 0.5)
	eye.position = centre + v * distance
	eye.look_at(centre, Vector3.UP)
	guide.set_shader_parameter("centre", pivot)
	$Floor.position = Vector3(roundf(pivot.x), 0, roundf(pivot.z))
