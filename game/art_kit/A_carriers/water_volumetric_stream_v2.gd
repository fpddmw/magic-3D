class_name WaterVolumetricStreamV2
extends Node3D
## True 3D closed Bishop Rotation Minimizing Frame (RMF) tube mesh builder + live
## ballistic parcel sub-surfaces + solid tube mesh builder for GS1 Ice v2.6.
## Strictly read-only presentation consumer driven by WorldLaw 1D axial state textures.

const STREAM_SHADER := preload("res://art_kit/B_media/ice/water_ice_stream_phase_v2.gdshader")
const WAVE_TEX := preload("res://art_kit/B_media/water/textures/wave_normal.png")
const FROST_TEX := preload("res://art_kit/B_media/ice/textures/ice_v2_frost_fissure_packed.png")
const FACET_TEX := preload("res://art_kit/B_media/ice/textures/ice_v2_facet_normal.png")
const CRACKS_TEX := preload("res://art_kit/B_media/ice/textures/ice_interior_cracks_v2_3.png")
const GRAIN_TEX := preload("res://art_kit/B_media/ice/textures/ice_snow_rime_grain_v2_5.png")

const STATE_BINS := 64
const TUBE_AXIAL_SEGMENTS := 88
const TUBE_RADIAL_SEGMENTS := 20
const CAP_RINGS := 3

var stream_id := ""
var mesh_inst: MeshInstance3D
var shader_mat: ShaderMaterial
var _mesh: ArrayMesh
var _state_img_a: Image
var _state_tex_a: ImageTexture
var _state_img_b: Image
var _state_tex_b: ImageTexture
var _section_img: Image
var _section_tex: ImageTexture
var _active := false
var _preview_cfg := {}


func _ready() -> void:
	warmup()


func warmup() -> void:
	_ensure_resources()


func _ensure_resources() -> void:
	if is_instance_valid(mesh_inst):
		return
	_mesh = ArrayMesh.new()
	_state_img_a = Image.create(STATE_BINS, 1, false, Image.FORMAT_RGBAF)
	_state_img_b = Image.create(STATE_BINS, 1, false, Image.FORMAT_RGBAF)
	_state_img_a.fill(Color(0.05, 0.0, 0.0, 0.0))
	_state_img_b.fill(Color(0.1, 0.0, 0.0, 0.0))
	_state_tex_a = ImageTexture.create_from_image(_state_img_a)
	_state_tex_b = ImageTexture.create_from_image(_state_img_b)

	shader_mat = _create_stream_material(_state_tex_a, _state_tex_b)
	mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "VolumetricStreamMeshV2"
	mesh_inst.mesh = _mesh
	mesh_inst.material_override = shader_mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mesh_inst.visible = false
	add_child(mesh_inst)


static func _create_stream_material(tex_a: Texture2D, tex_b: Texture2D) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = STREAM_SHADER
	sm.set_shader_parameter("state_tex_a", tex_a)
	sm.set_shader_parameter("state_tex_b", tex_b)
	sm.set_shader_parameter("water_wave_tex", WAVE_TEX)
	sm.set_shader_parameter("frost_fissure_tex", FROST_TEX)
	sm.set_shader_parameter("facet_normal_tex", FACET_TEX)
	sm.set_shader_parameter("interior_cracks_tex", CRACKS_TEX)
	sm.set_shader_parameter("snow_rime_grain_tex", GRAIN_TEX)
	return sm


func clear_stream() -> void:
	_active = false
	stream_id = ""
	if is_instance_valid(mesh_inst):
		mesh_inst.visible = false


## Standalone preview helper for AtomicStudio inspection (liquid -> slush -> solid bridge).
func set_stream_preview(p0: Vector3, arch: Vector3, p1: Vector3, radius_m := 0.11,
		shell_ice := 0.0, frazil_slush := 0.0, core_lock := 0.0, turbulence := 0.55,
		flow_phase := 0.35, porosity_air := 0.10) -> void:
	_preview_cfg = {
		"p0": p0, "arch": arch, "p1": p1, "radius_m": radius_m,
		"shell_ice": shell_ice, "frazil_slush": frazil_slush, "core_lock": core_lock,
		"turbulence": turbulence, "flow_phase": flow_phase, "porosity_air": porosity_air,
	}
	var n := 32
	var r_arr := PackedFloat32Array(); r_arr.resize(n)
	var sh_arr := PackedFloat32Array(); sh_arr.resize(n)
	var sl_arr := PackedFloat32Array(); sl_arr.resize(n)
	var lk_arr := PackedFloat32Array(); lk_arr.resize(n)
	var tb_arr := PackedFloat32Array(); tb_arr.resize(n)
	var ph_arr := PackedFloat32Array(); ph_arr.resize(n)
	var st_arr := PackedFloat32Array(); st_arr.resize(n)
	var al_arr := PackedFloat32Array(); al_arr.resize(n)
	var base_r := maxf(0.06, radius_m)
	for i in n:
		var u := float(i) / float(n - 1)
		var profile := sin(PI * clampf(0.15 + u * 0.70, 0.05, 0.95))
		r_arr[i] = base_r * lerpf(0.84, 1.14, profile)
		sh_arr[i] = clampf(shell_ice, 0.0, 1.0)
		sl_arr[i] = clampf(frazil_slush, 0.0, 1.0)
		lk_arr[i] = clampf(core_lock, 0.0, 1.0)
		tb_arr[i] = clampf(turbulence, 0.0, 1.0)
		ph_arr[i] = flow_phase + u * 3.2
		st_arr[i] = 0.0
		al_arr[i] = 1.0

	var parcels: Array = []
	if core_lock < 0.35 and turbulence > 0.15:
		var ctrl := arch * 2.0 - (p0 + p1) * 0.5
		var chord := (p1 - p0)
		var side_n := Vector3(-chord.z, 0.0, chord.x).normalized()
		if side_n.length_squared() < 1.0e-5:
			side_n = Vector3.FORWARD
		for di in 10:
			var t_emit := clampf(0.24 + float(di) * 0.058, 0.18, 0.84)
			var omt := 1.0 - t_emit
			var emit_p := p0 * (omt * omt) + ctrl * (2.0 * omt * t_emit) + p1 * (t_emit * t_emit)
			var emit_tan := (2.0 * omt * (ctrl - p0) + 2.0 * t_emit * (p1 - ctrl)).normalized()
			var age := fposmod(flow_phase * 0.48 + float(di) * 0.17, 1.0)
			var sgn := -1.0 if (di % 2 == 0) else 1.0
			var fling_v := emit_tan * (2.2 + 0.9 * turbulence) + side_n * (sgn * (0.45 + 0.35 * turbulence)) + Vector3.UP * (0.55 + 0.30 * float(di % 3))
			var flight_t := age * 0.36
			var cur_p := emit_p + fling_v * flight_t + Vector3(0.0, -4.9 * flight_t * flight_t, 0.0)
			var cur_v := fling_v + Vector3(0.0, -9.8 * flight_t, 0.0)
			var r_drop := lerpf(0.011, 0.020, float((di * 3) % 5) / 4.0) * (1.0 - 0.38 * age)
			parcels.append({
				"origin_kind": "crest_shed",
				"chain_id": 0,
				"position": cur_p,
				"velocity": cur_v,
				"radius_m": r_drop,
			})

	apply_flow_packet({
		"active": true,
		"source_point": p0,
		"arch_point": arch,
		"target_point": p1,
		"bin_r_m": r_arr,
		"bin_shell_ice": sh_arr,
		"bin_frazil_slush": sl_arr,
		"bin_core_lock": lk_arr,
		"bin_turbulence": tb_arr,
		"bin_flow_phase": ph_arr,
		"bin_stress_ratio": st_arr,
		"bin_alive_mask": al_arr,
		"ballistic_parcels": parcels,
		"modulation": {
			"porosity_air": clampf(porosity_air, 0.0, 1.0),
			"freeze_front_progress": clampf(maxf(shell_ice, core_lock), 0.0, 1.0),
		},
	})


func advance_preview_phase(delta_phase: float, turb_override := -1.0) -> void:
	if _preview_cfg.is_empty():
		return
	var next_phase := float(_preview_cfg.flow_phase) + delta_phase
	var turb_val := turb_override if turb_override >= 0.0 else float(_preview_cfg.turbulence)
	set_stream_preview(
		_preview_cfg.p0, _preview_cfg.arch, _preview_cfg.p1,
		float(_preview_cfg.radius_m), float(_preview_cfg.shell_ice),
		float(_preview_cfg.frazil_slush), float(_preview_cfg.core_lock),
		turb_val, next_phase, float(_preview_cfg.porosity_air)
	)


static func _sample_section(img: Image, tex: ImageTexture, data: Dictionary) -> void:
	var bore: PackedFloat32Array = data.bin_core_r_m
	var fill: PackedFloat32Array = data.get("bin_core_fill", PackedFloat32Array())
	var speed: PackedFloat32Array = data.get("bin_speed_m_s", PackedFloat32Array())
	for i in STATE_BINS:
		var u := float(i) / (STATE_BINS - 1)
		img.set_pixel(i, 0, Color(_sample_bin_f(bore, u, 0), _sample_bin_f(fill, u, 0),
				_sample_bin_f(speed, u, 0), 1.0))
	tex.update(img)


func apply_flow_packet(packet: Dictionary) -> void:
	_ensure_resources()
	var is_active := bool(packet.get("active", false))
	var spine_raw: Variant = packet.get("spine_points", [])
	var r_arr: PackedFloat32Array = packet.get("bin_r_m", PackedFloat32Array())
	var shell_arr: PackedFloat32Array = packet.get("bin_shell_ice", PackedFloat32Array())
	var slush_arr: PackedFloat32Array = packet.get("bin_frazil_slush", PackedFloat32Array())
	var lock_arr: PackedFloat32Array = packet.get("bin_core_lock", PackedFloat32Array())
	var turb_arr: PackedFloat32Array = packet.get("bin_turbulence", PackedFloat32Array())
	var phase_arr: PackedFloat32Array = packet.get("bin_flow_phase", PackedFloat32Array())
	var stress_arr: PackedFloat32Array = packet.get("bin_stress_ratio", PackedFloat32Array())
	var alive_arr: PackedFloat32Array = packet.get("bin_alive_mask", PackedFloat32Array())
	var parcels: Array = packet.get("ballistic_parcels", [])

	if not is_active and parcels.is_empty():
		_active = false
		mesh_inst.visible = false
		return

	var spine := PackedVector3Array()
	if spine_raw is PackedVector3Array:
		spine = spine_raw
	elif spine_raw is Array:
		for pt in spine_raw:
			if pt is Vector3:
				spine.append(pt)
	if spine.size() < 2:
		if packet.has("source_point") and packet.has("arch_point") and packet.has("target_point"):
			spine = _eval_quad_spine(packet.source_point, packet.arch_point, packet.target_point, 24)
		else:
			mesh_inst.visible = false
			return

	var bridged := _bridge_transient_gaps(
		r_arr, shell_arr, slush_arr, lock_arr, turb_arr, phase_arr, stress_arr, alive_arr,
		0 if packet.get("exact_occupancy", false) else (1 if packet.get("plug_blocked", false) else 6)
	)
	r_arr = bridged.r
	shell_arr = bridged.shell
	slush_arr = bridged.slush
	lock_arr = bridged.lock
	turb_arr = bridged.turb
	phase_arr = bridged.phase
	stress_arr = bridged.stress
	alive_arr = bridged.alive

	_upload_state_textures(_state_img_a, _state_tex_a, _state_img_b, _state_tex_b,
		r_arr, shell_arr, slush_arr, lock_arr, turb_arr, phase_arr, stress_arr, alive_arr)

	var radial := not (packet.get("bin_core_r_m", PackedFloat32Array()) as PackedFloat32Array).is_empty()
	shader_mat.set_shader_parameter("section_resolved", radial)
	if radial:
		if not _section_img:
			_section_img = Image.create(STATE_BINS, 1, false, Image.FORMAT_RGBAF)
			_section_tex = ImageTexture.create_from_image(_section_img)
			shader_mat.set_shader_parameter("section_tex", _section_tex)
		_sample_section(_section_img, _section_tex, packet)

	var arc_len := float(packet.get("arc_length_m", _polyline_length(spine)))
	shader_mat.set_shader_parameter("total_arc_length_m", maxf(0.25, arc_len))
	var mod: Dictionary = packet.get("modulation", {})
	if not mod.is_empty():
		for k in ["sigma_mass", "sigma_flux", "sigma_impulse", "porosity_air", "freeze_front_progress"]:
			if mod.has(k):
				shader_mat.set_shader_parameter(k, float(mod[k]))

	_rebuild_mesh(_mesh, spine, r_arr, alive_arr, parcels,
		PackedFloat32Array(), PackedFloat32Array(), TUBE_AXIAL_SEGMENTS, TUBE_RADIAL_SEGMENTS,
		shell_arr, slush_arr, lock_arr, false, turb_arr, phase_arr, packet.get("mobile_extent", Vector2(0, 1)), radial)
	_active = _mesh.get_surface_count() > 0
	mesh_inst.visible = _active


static func build_solid_rmf_tube_visual(proxy: Node3D, tube_dict: Dictionary,
		neck_ratios: PackedFloat32Array = PackedFloat32Array(),
		wet_sheen: PackedFloat32Array = PackedFloat32Array()) -> MeshInstance3D:
	if not is_instance_valid(proxy):
		return null
	var spine_local := PackedVector3Array()
	if tube_dict.has("spine_points_local"):
		var raw_l: Variant = tube_dict.spine_points_local
		if raw_l is PackedVector3Array:
			spine_local = raw_l
		elif raw_l is Array:
			for pt in raw_l:
				if pt is Vector3:
					spine_local.append(pt)
	elif tube_dict.has("spine_points"):
		var raw_w: Variant = tube_dict.spine_points
		if raw_w is PackedVector3Array:
			spine_local = raw_w
		elif raw_w is Array:
			for pt in raw_w:
				if pt is Vector3:
					spine_local.append(pt)
	if spine_local.size() < 2:
		return null

	var radii: PackedFloat32Array = tube_dict.get("radii_m", tube_dict.get("bin_r_m", PackedFloat32Array()))
	var shell: PackedFloat32Array = tube_dict.get("shell_ice", tube_dict.get("bin_shell_ice", PackedFloat32Array()))
	var slush: PackedFloat32Array = tube_dict.get("frazil_slush", tube_dict.get("bin_frazil_slush", PackedFloat32Array()))
	var lock: PackedFloat32Array = tube_dict.get("core_lock", tube_dict.get("bin_core_lock", PackedFloat32Array()))
	var turb: PackedFloat32Array = tube_dict.get("turbulence", tube_dict.get("bin_turbulence", PackedFloat32Array()))
	var phase: PackedFloat32Array = tube_dict.get("flow_phase", tube_dict.get("bin_flow_phase", PackedFloat32Array()))
	var stress: PackedFloat32Array = tube_dict.get("stress_ratio", tube_dict.get("bin_stress", PackedFloat32Array()))

	if lock.is_empty():
		lock = PackedFloat32Array([1.0, 1.0])
	if shell.is_empty():
		shell = PackedFloat32Array([1.0, 1.0])
	if slush.is_empty():
		slush = PackedFloat32Array([0.0, 0.0])
	if turb.is_empty():
		turb = PackedFloat32Array([0.08, 0.08])
	if phase.is_empty():
		phase = PackedFloat32Array([0.0, 0.0])
	if stress.is_empty():
		stress = PackedFloat32Array([0.0, 0.0])
	var alive: PackedFloat32Array = tube_dict.get("bin_alive_mask", PackedFloat32Array([1.0, 1.0]))

	var img_a := Image.create(STATE_BINS, 1, false, Image.FORMAT_RGBAF)
	var img_b := Image.create(STATE_BINS, 1, false, Image.FORMAT_RGBAF)
	var tex_a := ImageTexture.create_from_image(img_a)
	var tex_b := ImageTexture.create_from_image(img_b)
	_upload_state_textures(img_a, tex_a, img_b, tex_b, radii, shell, slush, lock, turb, phase, stress, alive)

	var mat := _create_stream_material(tex_a, tex_b)
	var bore: PackedFloat32Array = tube_dict.get("bin_core_r_m", PackedFloat32Array())
	if not bore.is_empty():
		var img := Image.create(STATE_BINS, 1, false, Image.FORMAT_RGBAF)
		var tex := ImageTexture.create_from_image(img)
		_sample_section(img, tex, tube_dict)
		mat.set_shader_parameter("section_tex", tex)
		mat.set_shader_parameter("section_resolved", true)
	mat.set_shader_parameter("total_arc_length_m", maxf(0.25, _polyline_length(spine_local)))
	mat.set_shader_parameter("porosity_air", float(tube_dict.get("porosity_air", 0.0)))

	var arr_mesh := ArrayMesh.new()
	_rebuild_mesh(arr_mesh, spine_local, radii, alive, [], neck_ratios, wet_sheen, TUBE_AXIAL_SEGMENTS, TUBE_RADIAL_SEGMENTS, shell, slush, lock, true, turb, phase)

	var existing := proxy.get_node_or_null("VolumetricTubeVisualV2") as MeshInstance3D
	if is_instance_valid(existing):
		existing.mesh = arr_mesh
		existing.material_override = mat
		existing.set_meta("tube_dict", tube_dict)
		existing.set_meta("base_spine_local", spine_local)
		existing.set_meta("state_img_a", img_a)
		existing.set_meta("state_tex_a", tex_a)
		existing.set_meta("state_img_b", img_b)
		existing.set_meta("state_tex_b", tex_b)
		return existing

	var mi := MeshInstance3D.new()
	mi.name = "VolumetricTubeVisualV2"
	mi.mesh = arr_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.set_meta("tube_dict", tube_dict)
	mi.set_meta("base_spine_local", spine_local)
	mi.set_meta("state_img_a", img_a)
	mi.set_meta("state_tex_a", tex_a)
	mi.set_meta("state_img_b", img_b)
	mi.set_meta("state_tex_b", tex_b)
	proxy.add_child(mi)
	return mi


static func update_segmented_neck_visual(proxy: Node3D, neck_ratios: PackedFloat32Array, wet_sheen: PackedFloat32Array) -> bool:
	if not is_instance_valid(proxy):
		return false
	var mi := proxy.get_node_or_null("VolumetricTubeVisualV2") as MeshInstance3D
	if not is_instance_valid(mi) or not mi.has_meta("base_spine_local"):
		return false
	var tube_dict: Dictionary = mi.get_meta("tube_dict", {})
	var spine_local: PackedVector3Array = mi.get_meta("base_spine_local")
	var radii: PackedFloat32Array = tube_dict.get("radii_m", tube_dict.get("bin_r_m", PackedFloat32Array()))
	var shell: PackedFloat32Array = tube_dict.get("shell_ice", PackedFloat32Array([1.0, 1.0]))
	var slush: PackedFloat32Array = tube_dict.get("frazil_slush", PackedFloat32Array([0.0, 0.0]))
	var lock: PackedFloat32Array = tube_dict.get("core_lock", PackedFloat32Array([1.0, 1.0]))
	var alive: PackedFloat32Array = tube_dict.get("bin_alive_mask", PackedFloat32Array([1.0, 1.0]))
	var arr_mesh := mi.mesh as ArrayMesh
	if arr_mesh == null:
		arr_mesh = ArrayMesh.new()
		mi.mesh = arr_mesh
	_rebuild_mesh(arr_mesh, spine_local, radii, alive, [], neck_ratios, wet_sheen, TUBE_AXIAL_SEGMENTS, TUBE_RADIAL_SEGMENTS, shell, slush, lock, true)
	return arr_mesh.get_surface_count() > 0


static func _bridge_transient_gaps(
	r_arr: PackedFloat32Array, shell_arr: PackedFloat32Array, slush_arr: PackedFloat32Array,
	lock_arr: PackedFloat32Array, turb_arr: PackedFloat32Array, phase_arr: PackedFloat32Array,
	stress_arr: PackedFloat32Array, alive_arr: PackedFloat32Array, max_gap_bins: int
) -> Dictionary:
	var r_out := r_arr.duplicate()
	var sh_out := shell_arr.duplicate()
	var sl_out := slush_arr.duplicate()
	var lk_out := lock_arr.duplicate()
	var tb_out := turb_arr.duplicate()
	var ph_out := phase_arr.duplicate()
	var st_out := stress_arr.duplicate()
	var al_out := alive_arr.duplicate()
	var n := al_out.size()
	if n < 3 or max_gap_bins <= 0:
		return {"r": r_out, "shell": sh_out, "slush": sl_out, "lock": lk_out, "turb": tb_out, "phase": ph_out, "stress": st_out, "alive": al_out}

	var i := 0
	while i < n:
		if al_out[i] < 0.5:
			var left_b := i - 1
			var j := i
			while j < n and al_out[j] < 0.5:
				j += 1
			var right_b := j
			var gap_len := right_b - i
			if left_b >= 0 and right_b < n and gap_len <= max_gap_bins:
				for k in range(i, right_b):
					var t := float(k - left_b) / float(right_b - left_b)
					al_out[k] = 1.0
					if k < r_out.size() and left_b < r_out.size() and right_b < r_out.size():
						r_out[k] = lerpf(r_out[left_b], r_out[right_b], t)
					if k < sh_out.size() and left_b < sh_out.size() and right_b < sh_out.size():
						sh_out[k] = lerpf(sh_out[left_b], sh_out[right_b], t)
					if k < sl_out.size() and left_b < sl_out.size() and right_b < sl_out.size():
						sl_out[k] = lerpf(sl_out[left_b], sl_out[right_b], t)
					if k < lk_out.size() and left_b < lk_out.size() and right_b < lk_out.size():
						lk_out[k] = lerpf(lk_out[left_b], lk_out[right_b], t)
					if k < tb_out.size() and left_b < tb_out.size() and right_b < tb_out.size():
						tb_out[k] = lerpf(tb_out[left_b], tb_out[right_b], t)
					if k < ph_out.size() and left_b < ph_out.size() and right_b < ph_out.size():
						ph_out[k] = lerpf(ph_out[left_b], ph_out[right_b], t)
					if k < st_out.size() and left_b < st_out.size() and right_b < st_out.size():
						st_out[k] = lerpf(st_out[left_b], st_out[right_b], t)
			i = right_b
		else:
			i += 1
	return {"r": r_out, "shell": sh_out, "slush": sl_out, "lock": lk_out, "turb": tb_out, "phase": ph_out, "stress": st_out, "alive": al_out}


static func _sample_bin_f(arr: PackedFloat32Array, u: float, default_v: float) -> float:
	if arr.is_empty():
		return default_v
	if arr.size() == 1:
		return arr[0]
	var x := clampf(u, 0.0, 1.0) * float(arr.size() - 1)
	var i0 := clampi(int(floor(x)), 0, arr.size() - 1)
	var i1 := mini(i0 + 1, arr.size() - 1)
	return lerpf(arr[i0], arr[i1], x - float(i0))


static func _upload_state_textures(
	img_a: Image, tex_a: ImageTexture,
	img_b: Image, tex_b: ImageTexture,
	r_arr: PackedFloat32Array, shell_arr: PackedFloat32Array, slush_arr: PackedFloat32Array,
	lock_arr: PackedFloat32Array, turb_arr: PackedFloat32Array, phase_arr: PackedFloat32Array,
	stress_arr: PackedFloat32Array, alive_arr: PackedFloat32Array
) -> void:
	for px in STATE_BINS:
		var u := float(px) / float(STATE_BINS - 1)
		var rm := _sample_bin_f(r_arr, u, 0.05)
		var sh := _sample_bin_f(shell_arr, u, 0.0)
		var sl := _sample_bin_f(slush_arr, u, 0.0)
		var lk := _sample_bin_f(lock_arr, u, 0.0)
		var tb := _sample_bin_f(turb_arr, u, 0.08)
		var ph := _sample_bin_f(phase_arr, u, 0.0)
		var st := _sample_bin_f(stress_arr, u, 0.0)
		var al := _sample_bin_f(alive_arr, u, 1.0)
		var al_out := 1.0 if al >= 0.25 else 0.0
		img_a.set_pixel(px, 0, Color(rm, sh, sl, lk))
		img_b.set_pixel(px, 0, Color(tb, ph, st, al_out))
	tex_a.update(img_a)
	tex_b.update(img_b)


static func _eval_quad_spine(p0: Vector3, arch: Vector3, p1: Vector3, segs: int) -> PackedVector3Array:
	var ctrl := arch * 2.0 - (p0 + p1) * 0.5
	var pts := PackedVector3Array()
	pts.resize(segs + 1)
	for i in segs + 1:
		var t := float(i) / float(segs)
		var omt := 1.0 - t
		pts[i] = p0 * (omt * omt) + ctrl * (2.0 * omt * t) + p1 * (t * t)
	return pts


static func _polyline_length(pts: PackedVector3Array) -> float:
	var s := 0.0
	for i in pts.size() - 1:
		s += pts[i].distance_to(pts[i + 1])
	return s


static func _sample_polyline_point(pts: PackedVector3Array, u: float) -> Vector3:
	if pts.is_empty():
		return Vector3.ZERO
	if pts.size() == 1:
		return pts[0]
	var x := clampf(u, 0.0, 1.0) * float(pts.size() - 1)
	var i0 := clampi(int(floor(x)), 0, pts.size() - 1)
	var i1 := mini(i0 + 1, pts.size() - 1)
	return pts[i0].lerp(pts[i1], x - float(i0))


static func _rebuild_mesh(
	out_mesh: ArrayMesh,
	spine: PackedVector3Array,
	radii: PackedFloat32Array,
	alive: PackedFloat32Array,
	parcels: Array,
	neck_ratios: PackedFloat32Array = PackedFloat32Array(),
	wet_sheen: PackedFloat32Array = PackedFloat32Array(),
	n_axial: int = TUBE_AXIAL_SEGMENTS,
	n_radial: int = TUBE_RADIAL_SEGMENTS,
	shell: PackedFloat32Array = PackedFloat32Array(),
	slush: PackedFloat32Array = PackedFloat32Array(),
	lock: PackedFloat32Array = PackedFloat32Array(),
	is_solid_body: bool = false,
	turb_arr: PackedFloat32Array = PackedFloat32Array(),
	phase_arr: PackedFloat32Array = PackedFloat32Array(),
	extent := Vector2(0, 1),
	radial := false
) -> void:
	out_mesh.clear_surfaces()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var custom0 := PackedFloat32Array()
	var indices := PackedInt32Array()

	var total_len := maxf(0.1, _polyline_length(spine))

	var stations: Array[Dictionary] = []
	var count := maxi(2, ceili(float(n_axial) * (extent.y - extent.x)))
	for k in count + 1:
		var u := lerpf(extent.x, extent.y, float(k) / float(count))
		var p := _sample_polyline_point(spine, u)
		var du := 1.0 / float(n_axial)
		var p_prev := _sample_polyline_point(spine, maxf(0.0, u - du * 0.5))
		var p_next := _sample_polyline_point(spine, minf(1.0, u + du * 0.5))
		var tang := (p_next - p_prev)
		if tang.length_squared() < 1.0e-8:
			tang = (spine[-1] - spine[0]).normalized()
		else:
			tang = tang.normalized()
		var al := _sample_bin_f(alive, u, 1.0)
		var base_r := maxf(0.015, _sample_bin_f(radii, u, 0.08))
		var neck := _sample_bin_f(neck_ratios, u, 1.0)
		var sheen := _sample_bin_f(wet_sheen, u, 0.0)
		var sh := _sample_bin_f(shell, u, 0.0)
		var sl := _sample_bin_f(slush, u, 0.0)
		var lk := _sample_bin_f(lock, u, 0.0)
		var tb := _sample_bin_f(turb_arr, u, 0.35)
		var ph := _sample_bin_f(phase_arr, u, 0.0)
		var solid_w := clampf(1.0 - sl * 0.55, 0.45, 1.0) if is_solid_body else clampf(maxf(lk, sh * 0.65) * (1.0 - sl * 0.65), 0.0, 1.0)
		if radial:
			# A stationary wall restrains the outer surface even while
			# the mobile phase advects through its bore.
			solid_w = smoothstep(0.0, 0.10, sh)
			if sh > 0.0:
				ph = 0.0
		var whip_lat := Vector3.UP.cross(tang)
		if whip_lat.length_squared() < 1.0e-5:
			whip_lat = Vector3.RIGHT.cross(tang)
		whip_lat = whip_lat.normalized()
		var liquid_whip := (1.0 - solid_w) * (0.30 + 0.70 * tb) * sin(clampf(u, 0.0, 1.0) * PI)
		p += whip_lat * (0.14 * base_r * sin(u * 9.5 - ph * 1.45) * liquid_whip)
		p += Vector3.UP * (0.08 * base_r * cos(u * 7.2 - ph * 1.95) * liquid_whip)
		var r_eff := maxf(0.008, base_r * maxf(0.06, neck))
		stations.append({
			"u": u, "s_m": u * total_len, "p": p, "t": tang, "r": r_eff,
			"alive": al >= 0.45 and base_r > 0.004, "sheen": sheen, "solid_w": solid_w,
			"turb": tb, "flow_p": ph, "radial": radial,
		})

	var intervals: Array[Array] = []
	var cur_int: Array = []
	for st: Dictionary in stations:
		if bool(st.alive):
			cur_int.append(st)
		elif not cur_int.is_empty():
			if cur_int.size() >= 2:
				intervals.append(cur_int)
			cur_int = []
	if cur_int.size() >= 2:
		intervals.append(cur_int)

	for span: Array in intervals:
		if neck_ratios.is_empty() and span.size() >= 3:
			var sm_r := PackedFloat32Array()
			sm_r.resize(span.size())
			for idx_s in span.size():
				var r0 := float(span[maxi(0, idx_s - 1)].r)
				var r1 := float(span[idx_s].r)
				var r2 := float(span[mini(span.size() - 1, idx_s + 1)].r)
				sm_r[idx_s] = 0.25 * r0 + 0.50 * r1 + 0.25 * r2
			for idx_s in span.size():
				span[idx_s].r = sm_r[idx_s]
		_append_rmf_tube_interval(span, n_radial, verts, norms, uvs, cols, custom0, indices, false, is_solid_body)
		var mean_solid := 0.0
		var peak_turbulence := 0.0
		for st_s: Dictionary in span:
			mean_solid += float(st_s.get("solid_w", 0.0))
			peak_turbulence = maxf(peak_turbulence, float(st_s.turb))
		mean_solid /= float(maxi(span.size(), 1))
		if not is_solid_body and span.size() >= 6 and mean_solid < 0.82 and peak_turbulence > 0.18:
			_append_braided_strand(span, 0, verts, norms, uvs, cols, custom0, indices)
			_append_braided_strand(span, 1, verts, norms, uvs, cols, custom0, indices)

	var chains := {}
	var spray_parcels: Array = []
	for bp in parcels:
		if not (bp is Dictionary):
			continue
		var kind := String(bp.get("origin_kind", ""))
		var cid := int(bp.get("chain_id", 0))
		if kind == "downstream_drain" and cid > 0:
			if not chains.has(cid):
				chains[cid] = []
			(chains[cid] as Array).append(bp)
		else:
			spray_parcels.append(bp)

	for cid_key in chains:
		var chain_arr: Array = chains[cid_key]
		chain_arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("chain_u", 0.0)) < float(b.get("chain_u", 0.0))
		)
		var sub_runs: Array[Array] = []
		var cur_run: Array = []
		for bp: Dictionary in chain_arr:
			if cur_run.is_empty():
				cur_run.append(bp)
			else:
				var prev_p: Vector3 = (cur_run[-1] as Dictionary).get("position", Vector3.ZERO)
				var cur_p: Vector3 = bp.get("position", Vector3.ZERO)
				if prev_p.distance_to(cur_p) <= 0.65:
					cur_run.append(bp)
				else:
					sub_runs.append(cur_run)
					cur_run = [bp]
		if not cur_run.is_empty():
			sub_runs.append(cur_run)

		for run: Array in sub_runs:
			if run.size() >= 2:
				var raw_pts := PackedVector3Array()
				var raw_r := PackedFloat32Array()
				for bp: Dictionary in run:
					raw_pts.append(bp.get("position", Vector3.ZERO))
					raw_r.append(clampf(float(bp.get("radius_m", 0.045)), 0.025, 0.45 if radial else 0.085))
				var n_tail := clampi(run.size() * 2, 6, 18)
				var tail_len := maxf(0.1, _polyline_length(raw_pts))
				var tail_span: Array = []
				for ti in n_tail + 1:
					var tf := float(ti) / float(n_tail)
					var pt := _sample_polyline_point(raw_pts, tf) + Vector3.DOWN * (sin(tf * PI) * 0.035)
					var dt_f := 1.0 / float(n_tail)
					var p0 := _sample_polyline_point(raw_pts, maxf(0.0, tf - dt_f * 0.5))
					var p1 := _sample_polyline_point(raw_pts, minf(1.0, tf + dt_f * 0.5))
					var tg := (p1 - p0).normalized() if (p1 - p0).length_squared() > 1.0e-7 else Vector3.DOWN
					var taper_rear := lerpf(0.34, 0.96, smoothstep(0.0, 0.28, tf))
					var taper_lead := lerpf(1.0, 0.52, smoothstep(0.68, 1.0, tf))
					var r_t := _sample_bin_f(raw_r, tf, 0.045) * taper_rear * taper_lead
					tail_span.append({
						"u": tf, "s_m": tf * tail_len, "p": pt, "t": tg, "r": maxf(0.012, r_t),
						"alive": true, "sheen": 0.0, "solid_w": 0.0,
					})
				_append_rmf_tube_interval(tail_span, 10, verts, norms, uvs, cols, custom0, indices, true)
				var lead_bp: Dictionary = run[-1]
				var lead_p: Vector3 = lead_bp.get("position", Vector3.ZERO)
				var lead_v: Vector3 = lead_bp.get("velocity", Vector3.DOWN)
				var lead_dir := lead_v.normalized() if lead_v.length_squared() > 1.0e-4 else Vector3.DOWN
				_append_ballistic_droplet(lead_p + lead_dir * 0.09, lead_v, 0.018, verts, norms, uvs, cols, custom0, indices)
				_append_ballistic_droplet(lead_p + lead_dir * 0.16 + Vector3(0.025, -0.02, 0.0), lead_v, 0.013, verts, norms, uvs, cols, custom0, indices)
			else:
				spray_parcels.append(run[0])

	for bp in spray_parcels:
		if bp is Dictionary:
			var bp_pos: Vector3 = bp.get("position", Vector3.ZERO)
			var bp_vel: Vector3 = bp.get("velocity", Vector3.DOWN)
			var bp_r := clampf(float(bp.get("radius_m", 0.022)), 0.012, 0.032)
			_append_ballistic_droplet(bp_pos, bp_vel, bp_r, verts, norms, uvs, cols, custom0, indices)

	if verts.is_empty() or indices.is_empty():
		return

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_CUSTOM0] = custom0
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)


static func _compute_rmf_frames(span: Array) -> Array[Dictionary]:
	var n_st := span.size()
	var tang0: Vector3 = span[0].t
	var ref_up := Vector3.UP if absf(tang0.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var r_vec := ref_up.cross(tang0).normalized()
	var s_vec := tang0.cross(r_vec).normalized()

	var frames: Array[Dictionary] = [{"r": r_vec, "s": s_vec}]
	for i in range(n_st - 1):
		var x0: Vector3 = span[i].p
		var x1: Vector3 = span[i + 1].p
		var t0: Vector3 = span[i].t
		var t1: Vector3 = span[i + 1].t
		var v1 := x1 - x0
		var c1 := v1.length_squared()
		if c1 < 1.0e-9:
			frames.append(frames[i])
			continue
		var r_prev: Vector3 = frames[i].r
		var rL := r_prev - v1 * (2.0 / c1) * v1.dot(r_prev)
		var tL := t0 - v1 * (2.0 / c1) * v1.dot(t0)
		var v2 := t1 - tL
		var c2 := v2.length_squared()
		var r_next := rL if c2 < 1.0e-9 else (rL - v2 * (2.0 / c2) * v2.dot(rL))
		r_next = (r_next - t1 * t1.dot(r_next)).normalized()
		var s_next := t1.cross(r_next).normalized()
		frames.append({"r": r_next, "s": s_next})
	return frames


static func _eval_section_sample(st: Dictionary, fr: Dictionary, ang: float,
		is_solid_body: bool, scale_mul := 1.0) -> Dictionary:
	var u := float(st.u)
	var rad := float(st.r)
	var s_m := float(st.s_m)
	var sheen := float(st.sheen)
	var turb := float(st.get("turb", 0.35))
	var flow_p := float(st.get("flow_p", 0.0))
	var solid_w := float(st.get("solid_w", 0.0))
	var ribbon_w := float(st.get("ribbon_w", 0.0))
	var liquid_w := 1.0 - solid_w
	var facet_w := solid_w * (1.0 - clampf(sheen * 1.15, 0.0, 0.92))

	var rv: Vector3 = fr.r
	var sv: Vector3 = fr.s
	# Quiescent flow has a cohesive, near-circular section. Only shear
	# stretches it into fins. Keep the material frame stable across phase change.
	var shear := smoothstep(0.12, 0.67, turb)
	var twist_ang := lerpf(s_m * 0.24, (s_m * 2.15 - flow_p * 0.65) *
			lerpf(0.35, 1.0, liquid_w), shear)
	if ribbon_w > 0.5:
		twist_ang = s_m * 3.80 - flow_p * 0.95
	var ct := cos(twist_ang)
	var st_a := sin(twist_ang)
	var r_tw := (rv * ct + sv * st_a).normalized()
	var s_tw := (-rv * st_a + sv * ct).normalized()

	var intake := 1.0
	var tip := 1.0
	if not is_solid_body and ribbon_w < 0.5:
		if u < 0.14:
			intake = 1.0 + 0.85 * pow(1.0 - u / 0.14, 2.0) * liquid_w
		if u > 0.82:
			tip = lerpf(1.0, 0.14, pow((u - 0.82) / 0.18, 1.45) * liquid_w)
	var surge_wave := 0.19 * sin(s_m * 2.2 - flow_p * 1.45) \
		+ 0.09 * sin(s_m * 4.3 - flow_p * 2.30 + 0.9)
	var surge := 1.0 + surge_wave * liquid_w * (0.45 + 0.55 * turb)
	var calm := 1.0 + liquid_w * (0.042 * sin(s_m * 2.1 - flow_p * 2.1)
			+ 0.019 * sin(s_m * 5.2 - flow_p * 4.8))
	var r_env := rad * scale_mul * lerpf(calm, intake * tip * surge, shear)

	var rx := lerpf(1.065, 1.42, shear) * liquid_w + solid_w
	var ry := lerpf(1.0 / 1.065, 0.56, shear) * liquid_w + solid_w
	if ribbon_w > 0.5:
		rx = lerpf(1.95, 1.25, solid_w)
		ry = lerpf(0.36, 0.72, solid_w)
	var ca := cos(ang)
	var sa := sin(ang)
	var fin_w := pow(absf(ca), 5.0) if ribbon_w < 0.5 else 1.0
	var crest_pulse := maxf(0.0, sin(s_m * 3.2 - flow_p * 1.65)) * sin(clampf(u, 0.0, 1.0) * PI)
	var fin_push := 1.0 + ((0.76 + 0.52 * crest_pulse) * fin_w * (0.65 + 0.45 * turb) * liquid_w * shear if ribbon_w < 0.5 else 0.0)
	var crystal_sculpt := 1.0
	var dorsal_w := 0.0
	if facet_w > 0.005:
		var dorsal := maxf(0.0, sin(ang - 0.45)) * (0.46 + 0.46 * absf(sin(s_m * 4.2 + 0.7)))
		dorsal_w = clampf(dorsal, 0.0, 1.0)
		crystal_sculpt = 1.0 + facet_w * (
			0.18 * cos(5.0 * ang + s_m * 0.95)
			+ 0.10 * cos(7.0 * ang - s_m * 1.15)
			+ dorsal * 0.45
		)
	# The crystal silhouette must stay close to the radius used by physics.
		crystal_sculpt = lerpf(1.0, crystal_sculpt, lerpf(0.38, 1.0, shear))
	var off := r_tw * (ca * r_env * rx * fin_push * crystal_sculpt) + s_tw * (sa * r_env * ry * crystal_sculpt)
	var rad_dir := off.normalized() if off.length_squared() > 1.0e-10 else r_tw
	var thinness := 1.0 if ribbon_w > 0.5 else clampf(fin_w * 0.85 * liquid_w * shear + dorsal_w * 0.65 * facet_w, 0.0, 0.88)
	return {"off": off, "rad_dir": rad_dir, "thinness": thinness}


static func _append_rmf_tube_interval(
	span: Array, n_radial: int,
	verts: PackedVector3Array, norms: PackedVector3Array,
	uvs: PackedVector2Array, cols: PackedColorArray,
	custom0: PackedFloat32Array, indices: PackedInt32Array,
	force_liquid_col: bool = false, is_solid_body: bool = false
) -> void:
	var n_st := span.size()
	var frames := _compute_rmf_frames(span)

	var ring_stride := n_radial + 1
	var ring_pts: Array[PackedVector3Array] = []
	var ring_rad_dirs: Array[PackedVector3Array] = []
	var ring_thins: Array[PackedFloat32Array] = []
	var ring_nrm_acc: Array[PackedVector3Array] = []
	for i in n_st:
		var st: Dictionary = span[i]
		var fr: Dictionary = frames[i]
		var center: Vector3 = st.p
		var row_p := PackedVector3Array(); row_p.resize(ring_stride)
		var row_r := PackedVector3Array(); row_r.resize(ring_stride)
		var row_th := PackedFloat32Array(); row_th.resize(ring_stride)
		var row_n := PackedVector3Array(); row_n.resize(ring_stride); row_n.fill(Vector3.ZERO)
		for j in ring_stride:
			var v_frac := float(j) / float(n_radial)
			var ang := v_frac * TAU
			var smp := _eval_section_sample(st, fr, ang, is_solid_body, 1.0)
			row_p[j] = center + (smp.off as Vector3)
			row_r[j] = smp.rad_dir
			row_th[j] = float(smp.thinness)
		ring_pts.append(row_p)
		ring_rad_dirs.append(row_r)
		ring_thins.append(row_th)
		ring_nrm_acc.append(row_n)

	for i in n_st - 1:
		for j in n_radial:
			var pa: Vector3 = ring_pts[i][j]
			var pb: Vector3 = ring_pts[i][j + 1]
			var pc: Vector3 = ring_pts[i + 1][j]
			var pd: Vector3 = ring_pts[i + 1][j + 1]
			var fn1 := (pb - pa).cross(pc - pa)
			var fn2 := (pd - pb).cross(pc - pb)
			if fn1.length_squared() > 1.0e-12:
				fn1 = fn1.normalized()
				ring_nrm_acc[i][j] += fn1
				ring_nrm_acc[i][j + 1] += fn1
				ring_nrm_acc[i + 1][j] += fn1
			if fn2.length_squared() > 1.0e-12:
				fn2 = fn2.normalized()
				ring_nrm_acc[i][j + 1] += fn2
				ring_nrm_acc[i + 1][j + 1] += fn2
				ring_nrm_acc[i + 1][j] += fn2

	for i in n_st:
		var seam_n := ring_nrm_acc[i][0] + ring_nrm_acc[i][n_radial]
		ring_nrm_acc[i][0] = seam_n
		ring_nrm_acc[i][n_radial] = seam_n

	var base_v := verts.size()
	for i in n_st:
		var st: Dictionary = span[i]
		var tang: Vector3 = st.t
		var rad := float(st.r)
		var u_tex := float(st.u)
		var s_m := float(st.s_m)
		var sheen := float(st.sheen)
		var solid_w := float(st.get("solid_w", 0.0))
		var smooth_bias := clampf(1.0 - solid_w * 0.15, 0.20, 0.85)
		for j in ring_stride:
			var v_frac := float(j) / float(n_radial)
			var radial_dir: Vector3 = ring_rad_dirs[i][j]
			var f_acc: Vector3 = ring_nrm_acc[i][j]
			var n_facet := f_acc.normalized() if f_acc.length_squared() > 1.0e-10 else radial_dir
			var n_out := radial_dir.lerp(n_facet, smooth_bias).normalized()
			verts.append(ring_pts[i][j])
			norms.append(radial_dir if st.get("radial", false) else n_out)
			uvs.append(Vector2(u_tex, v_frac))
			if force_liquid_col:
				cols.append(Color(0.0, clampf(rad, 0.025, 0.25), 0.0, 1.0))
			else:
				cols.append(Color(sheen, ring_thins[i][j], 1.0, 1.0))
			custom0.append(tang.x); custom0.append(tang.y); custom0.append(tang.z); custom0.append(s_m)

	for i in n_st - 1:
		var row0 := base_v + i * ring_stride
		var row1 := base_v + (i + 1) * ring_stride
		for j in n_radial:
			var a := row0 + j
			var b := row0 + j + 1
			var c := row1 + j
			var d := row1 + j + 1
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(b); indices.append(c); indices.append(d)

	_append_hemisphere_cap(span[0], frames[0], -1.0, n_radial, verts, norms, uvs, cols, custom0, indices, force_liquid_col, is_solid_body)
	_append_hemisphere_cap(span[-1], frames[-1], 1.0, n_radial, verts, norms, uvs, cols, custom0, indices, force_liquid_col, is_solid_body)


static func _append_braided_strand(
	span: Array, strand_k: int,
	verts: PackedVector3Array, norms: PackedVector3Array,
	uvs: PackedVector2Array, cols: PackedColorArray,
	custom0: PackedFloat32Array, indices: PackedInt32Array
) -> void:
	var n_st := span.size()
	var frames := _compute_rmf_frames(span)
	var pts := PackedVector3Array(); pts.resize(n_st)
	for i in n_st:
		var st: Dictionary = span[i]
		var fr: Dictionary = frames[i]
		var u := float(st.u)
		var s_m := float(st.s_m)
		var rad := float(st.r)
		var turb := float(st.get("turb", 0.35))
		var flow_p := float(st.get("flow_p", 0.0))
		var liquid_w := 1.0 - float(st.get("solid_w", 0.0))
		var env := pow(sin(clampf(u, 0.0, 1.0) * PI), 0.55) * clampf(liquid_w * 1.15, 0.0, 1.0)
		var sp_ang := s_m * 3.10 - flow_p * 1.85 + float(strand_k) * PI + float(strand_k) * 0.65
		var fling := 0.55 * sin(u * PI) * (0.4 + 0.6 * turb) * maxf(0.2, 0.5 + 0.5 * sin(s_m * 2.8 - flow_p * 1.6 + float(strand_k) * 1.7))
		var orbit_r := smoothstep(0.18, 0.62, turb) * rad * (1.08 + 0.62 * sin(u * PI) + fling + 0.28 * turb * sin(s_m * 2.4 - flow_p * 1.2 + float(strand_k) * 2.1)) * env
		pts[i] = (st.p as Vector3) + (fr.r * cos(sp_ang) + fr.s * sin(sp_ang)) * orbit_r

	var strand_span: Array = []
	for i in n_st:
		var st: Dictionary = span[i]
		var p_prev := pts[maxi(0, i - 1)]
		var p_next := pts[mini(n_st - 1, i + 1)]
		var tg := (p_next - p_prev).normalized() if (p_next - p_prev).length_squared() > 1.0e-8 else (st.t as Vector3)
		var u := float(st.u)
		var s_m := float(st.s_m)
		var liquid_w := 1.0 - float(st.get("solid_w", 0.0))
		var env := pow(sin(clampf(u, 0.0, 1.0) * PI), 0.55) * clampf(liquid_w * 1.15, 0.0, 1.0)
		var turb := float(st.get("turb", 0.35))
		var flow_p := float(st.get("flow_p", 0.0))
		var pulse_r := 0.72 + 0.52 * maxf(0.0, sin(s_m * 3.5 - flow_p * 2.1 + float(strand_k) * 2.3))
		var r_k := maxf(0.004, smoothstep(0.18, 0.62, turb) * float(st.r) * (0.24 + 0.14 * turb) * pulse_r * lerpf(0.20, 1.0, env))
		strand_span.append({
			"u": u, "s_m": float(st.s_m), "p": pts[i], "t": tg, "r": r_k,
			"alive": true, "sheen": float(st.sheen), "solid_w": float(st.get("solid_w", 0.0)),
			"turb": turb, "flow_p": float(st.get("flow_p", 0.0)), "ribbon_w": 1.0,
		})
	_append_rmf_tube_interval(strand_span, 8, verts, norms, uvs, cols, custom0, indices, false, false)


static func _append_hemisphere_cap(
	st: Dictionary, fr: Dictionary, dir_sign: float, n_radial: int,
	verts: PackedVector3Array, norms: PackedVector3Array,
	uvs: PackedVector2Array, cols: PackedColorArray,
	custom0: PackedFloat32Array, indices: PackedInt32Array,
	force_liquid_col: bool = false, is_solid_body: bool = false
) -> void:
	var center: Vector3 = st.p
	var tang: Vector3 = (st.t as Vector3) * dir_sign
	var rad := float(st.r)
	var u_tex := float(st.u)
	var s_m := float(st.s_m)
	var sheen := float(st.sheen)
	var solid_w := float(st.get("solid_w", 0.0))
	var facet_w := solid_w * (1.0 - clampf(sheen * 1.15, 0.0, 0.92))
	var ring_stride := n_radial + 1
	var base_v := verts.size()
	for r_i in CAP_RINGS + 1:
		var frac_r := float(r_i) / float(CAP_RINGS)
		var phi := frac_r * (PI * 0.5)
		var scale_m := cos(phi)
		var ax_off := sin(phi) * rad * 0.72
		if facet_w > 0.35:
			if dir_sign > 0.0:
				scale_m = 1.0 - frac_r
				ax_off = sin(phi) * rad * 1.55
			else:
				ax_off = sin(phi) * rad * 0.25
		var taper_a := 1.0 - frac_r
		for j in ring_stride:
			var v_frac := float(j) / float(n_radial)
			var ang := v_frac * TAU
			var smp := _eval_section_sample(st, fr, ang, is_solid_body, scale_m)
			var radial_dir: Vector3 = smp.rad_dir
			var bevel_off := 0.0
			if facet_w > 0.35 and dir_sign > 0.0:
				bevel_off = frac_r * rad * 0.32 * cos(ang)
			var n_cap := (radial_dir * cos(phi) + tang * sin(phi)).normalized()
			verts.append(center + (smp.off as Vector3) + tang * maxf(0.0, ax_off + bevel_off))
			norms.append(n_cap)
			uvs.append(Vector2(u_tex, v_frac))
			if force_liquid_col:
				cols.append(Color(0.0, clampf(rad, 0.025, 0.25), 0.0, taper_a * 0.4))
			else:
				cols.append(Color(sheen, float(smp.thinness), 1.0, taper_a * 0.4))
			custom0.append(tang.x); custom0.append(tang.y); custom0.append(tang.z); custom0.append(s_m)

	for r_i in CAP_RINGS:
		var row0 := base_v + r_i * ring_stride
		var row1 := base_v + (r_i + 1) * ring_stride
		for j in n_radial:
			var a := row0 + j
			var b := row0 + j + 1
			var c := row1 + j
			var d := row1 + j + 1
			if dir_sign > 0.0:
				indices.append(a); indices.append(c); indices.append(b)
				indices.append(b); indices.append(c); indices.append(d)
			else:
				indices.append(a); indices.append(b); indices.append(c)
				indices.append(b); indices.append(d); indices.append(c)


static func _append_ballistic_droplet(
	pos: Vector3, vel: Vector3, radius_m: float,
	verts: PackedVector3Array, norms: PackedVector3Array,
	uvs: PackedVector2Array, cols: PackedColorArray,
	custom0: PackedFloat32Array, indices: PackedInt32Array
) -> void:
	var dir := vel.normalized() if vel.length_squared() > 1.0e-5 else Vector3.DOWN
	var ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var rx := ref.cross(dir).normalized()
	var rz := dir.cross(rx).normalized()
	var rings := 5
	var segs := 8
	var stride := segs + 1
	var base_v := verts.size()
	var stretch := clampf(1.0 + vel.length() * 0.14, 1.0, 1.75)
	for ri in rings + 1:
		var phi := -PI * 0.5 + float(ri) / float(rings) * PI
		var cphi := cos(phi)
		var sphi := sin(phi)
		for si in stride:
			var v_f := float(si) / float(segs)
			var theta := v_f * TAU
			var local_d := (rx * (cphi * cos(theta)) + rz * (cphi * sin(theta)) + dir * (sphi * stretch))
			var pt := pos + local_d * radius_m
			verts.append(pt)
			norms.append(local_d.normalized())
			uvs.append(Vector2(0.5, v_f))
			cols.append(Color(0.0, clampf(radius_m, 0.025, 0.25), 0.0, 0.25))
			custom0.append(dir.x); custom0.append(dir.y); custom0.append(dir.z); custom0.append(0.5)
	for ri in rings:
		var r0 := base_v + ri * stride
		var r1 := base_v + (ri + 1) * stride
		for si in segs:
			var a := r0 + si
			var b := r0 + si + 1
			var c := r1 + si
			var d := r1 + si + 1
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(b); indices.append(c); indices.append(d)
