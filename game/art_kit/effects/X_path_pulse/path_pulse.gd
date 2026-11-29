extends Node

signal observed(kind: String, detail: Dictionary)

@export var host_path := NodePath("..")
var host
var overlays := {}
var packets: Array[Dictionary] = []
var serial := 0

func _ready() -> void:
	host = get_node_or_null(host_path)
	if host == null or not host.has_method("path_sample") or not host.has_method("path_channels") or not host.has_signal("path_updated"):
		return
	if host.is_node_ready():
		bind_host()
	else:
		host.ready.connect(bind_host, CONNECT_ONE_SHOT)

func bind_host() -> void:
	for id in host.path_channels():
		var sample: Dictionary = host.path_sample(id)
		var overlay := ShaderMaterial.new()
		overlay.shader = preload("path_pulse.gdshader")
		if sample.has("mask"):
			overlay.set_shader_parameter("ordered_mask", true)
			overlay.set_shader_parameter("stroke_mask", sample.mask)
		sample.mesh.material_overlay = overlay
		overlays[id] = overlay
	host.path_updated.connect(advance)
	advance(0.0)

func _exit_tree() -> void:
	if is_instance_valid(host):
		for id in overlays:
			var mesh: MeshInstance3D = host.path_sample(id).mesh
			if mesh.material_overlay == overlays[id]:
				mesh.material_overlay = null

func launch(route: Array, speed: float, payload := {}) -> bool:
	if route.is_empty() or packets.size() >= 4 or speed <= 0.0:
		return false
	var destination := ""
	for i in route.size():
		if not overlays.has(route[i]):
			return false
		var sample: Dictionary = host.path_sample(route[i])
		if not sample.allowed or (i == 0 and sample.front <= 0.0):
			return false
		if i > 0 and destination != sample.from:
			return false
		destination = sample.to
	serial += 1
	var packet := {"id": serial, "route": route.duplicate(), "speed": speed, "payload": payload.duplicate(true),
		"index": 0, "u": 0.0, "to": destination}
	packets.append(packet)
	observed.emit("launch", packet.duplicate(true))
	advance(0.0)
	return true

func advance(delta: float) -> void:
	for i in range(packets.size() - 1, -1, -1):
		var p := packets[i]
		var blocked = null
		for j in range(p.index, p.route.size()):
			if not host.path_sample(p.route[j]).allowed:
				blocked = p.route[j]
				break
		if blocked != null:
			packets.remove_at(i)
			observed.emit("cancel", {"id": p.id, "edge": p.route[p.index], "blocked": blocked,
				"u": p.u, "to": p.to, "payload": p.payload})
			continue
		var travel: float = p.speed * delta
		while travel > 0.0:
			var available: float = host.path_sample(p.route[p.index]).front - p.u
			var used := minf(travel, maxf(available, 0.0))
			p.u += used
			travel -= used
			if p.u < 1.0:
				break
			p.index += 1
			p.u = 0.0
			if p.index == p.route.size():
				packets.remove_at(i)
				observed.emit("arrival", {"id": p.id, "to": p.to, "payload": p.payload})
				break
	for id in overlays:
		update_overlay(id)

func update_overlay(id: String) -> void:
	var s: Dictionary = host.path_sample(id)
	var material: ShaderMaterial = overlays[id]
	var heads := Vector4(-2, -2, -2, -2)
	var gain := Vector4.ONE
	if s.allowed and s.front > 0.0:
		var slot := 0
		for p in packets:
			if p.route[p.index] == id and p.u <= s.front:
				heads[slot] = p.u
				slot += 1
		for tip in s.get("tips", []):
			if slot < 4 and tip.x >= 0.0 and tip.x <= s.front and tip.y > 0.0:
				heads[slot] = tip.x
				gain[slot] = tip.y
				slot += 1
	material.set_shader_parameter("heads", heads)
	material.set_shader_parameter("gain", gain)
	material.set_shader_parameter("front", s.front if s.allowed else 0.0)
	material.set_shader_parameter("root_offset", s.get("root_offset", Vector3.ZERO))
	material.set_shader_parameter("tip_offset", s.get("tip_offset", Vector3.ZERO))

# Read the exact uniforms used for rendering, including the empty slots after revocation.
func rendered_heads(id: String) -> Array:
	var h: Vector4 = overlays[id].get_shader_parameter("heads")
	return [h.x, h.y, h.z, h.w]
