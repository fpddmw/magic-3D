extends Node3D

signal observed(kind: String, detail: Dictionary)

const SHADER = preload("res://art_kit/families/F13_branch_net/branch.gdshader")
const LINKS := {"stem":["source","knot"], "upper":["knot","crown"], "middle":["knot","lintel"], "lower":["knot","sill"]}
const APPEARANCE := {
	"P02":[preload("res://art_kit/families/F13_branch_net/P02_color.png"), preload("res://art_kit/families/F13_branch_net/P02_channels.png")],
	"P18":[preload("res://art_kit/families/F13_branch_net/P18_color.png"), preload("res://art_kit/families/F13_branch_net/P18_channels.png")]
}
var edges := {}
var materials := {}
var packets: Array[Dictionary] = []
var packet_serial := 0

func _ready() -> void:
	for id in LINKS:
		var node := $Carrier.get_node(NodePath(id)) as MeshInstance3D
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("metalwork", APPEARANCE.P02[0])
		material.set_shader_parameter("tip_offset",Vector3.ZERO)
		material.set_shader_parameter("root_offset",Vector3.ZERO)
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		materials[id] = material
		edges[id] = {"qualified":false, "supply":false, "suppressed":false, "severed":false,
			"front":0.0, "grow":0.0, "flow_phase":0.0, "fracture":0.5, "retreat":0.0,
			"tail":0.8, "tension":0.0, "target_tension":0.0, "pull_rate":1.0, "feedback":0}
	appearance("P18", "filament")

func appearance(pack: String, shape: String, clay := false) -> void:
	for id in edges:
		var m: ShaderMaterial = materials[id]
		m.set_shader_parameter("swatch", APPEARANCE[pack][0])
		m.set_shader_parameter("channels", APPEARANCE[pack][1])
		m.set_shader_parameter("gilt", pack=="P02")
		m.set_shader_parameter("clay",clay)
		var node := $Carrier.get_node(NodePath(id)) as MeshInstance3D
		node.set_blend_shape_value(node.find_blend_shape_by_name("wide_cord"), float(shape=="cord"))
		node.set_blend_shape_value(node.find_blend_shape_by_name("incised_line"), float(shape=="incision"))

func anchor(key: String) -> Vector3:
	return ($Carrier.get_node(NodePath(key)) as Node3D).global_position

# AnchorPose is a sample from the host. Each live incident edge accepts its own copy.
func track_anchor(key: String, world_position: Vector3) -> void:
	var offset := to_local(world_position) - to_local(anchor(key))
	for id in LINKS:
		if edges[id].severed:
			continue
		if LINKS[id][0]==key:
			materials[id].set_shader_parameter("root_offset",offset)
		if LINKS[id][1]==key:
			materials[id].set_shader_parameter("tip_offset",offset)

func attachment(id: String, index: int) -> Vector3:
	var offset: Vector3 = materials[id].get_shader_parameter("root_offset" if index==0 else "tip_offset")
	return anchor(LINKS[id][index]) + global_basis*offset

func powered(id: String) -> bool:
	var e: Dictionary = edges[id]
	if id != "stem" && !powered("stem"):
		return false
	return e.qualified && e.supply && !e.suppressed && !e.severed

# One-way H06 input. A severed edge is terminal even if an old host replays a grant.
func receive(signal_data: Dictionary) -> void:
	var id := String(signal_data.get("edge",""))
	if !edges.has(id):
		return
	var e: Dictionary = edges[id]
	if e.severed:
		return
	match String(signal_data.kind):
		"H06-01":
			e.qualified = bool(signal_data.qualified)
			e.supply = bool(signal_data.supply)
		"H06-02":
			e.suppressed = bool(signal_data.suppressed)
			e.supply = bool(signal_data.supply)
		"H06-03":
			e.severed = true
			e.fracture = clampf(signal_data.at,0,1)
			e.retreat = clampf(.032/maxf(.001,e.front),.032,.16)
			e.tail = maxf(.01,signal_data.duration)
			e.feedback += 1
			observed.emit("separation",{"edge":id,"at":e.fracture})
	cull_revoked()
	sync_surfaces()

func cull_revoked() -> void:
	for i in range(packets.size()-1,-1,-1):
		var p: Dictionary = packets[i]
		for j in range(p.index,p.route.size()):
			if !powered(p.route[j]):
				observed.emit("cancel",{"id":p.id,"edge":p.route[p.index],"blocked":p.route[j],"u":p.u,"to":p.to,"payload":p.payload})
				packets.remove_at(i)
				break

func draw_edge(id: String, seconds: float) -> void:
	if edges.has(id) && !edges[id].severed:
		edges[id].grow = 1.0 / maxf(seconds,.001)

func pull(id: String, strength: float, seconds: float) -> void:
	var e: Dictionary = edges[id]
	if !e.severed:
		e.target_tension = clampf(strength,0,1)
		e.pull_rate = absf(e.target_tension-e.tension)/maxf(.001,seconds)

# Admission snapshots the ordered route. Later route-selection signals affect new packets only.
func launch(route: Array, speed: float, payload: Dictionary = {}) -> bool:
	if route.is_empty() || packets.size() >= 4 || speed<=0:
		return false
	for j in route.size():
		if !edges.has(route[j]) || !powered(route[j]) || (j==0 && edges[route[j]].front <= 0):
			return false
		if j>0 && LINKS[route[j-1]][1]!=LINKS[route[j]][0]:
			return false
	packet_serial += 1
	var to := String(LINKS[route.back()][1])
	packets.append({"id":packet_serial, "route":route.duplicate(),"index":0,"u":0.0,"speed":speed,"to":to,"payload":payload.duplicate(true)})
	observed.emit("launch",{"id":packet_serial,"route":route.duplicate(),"to":to,"payload":payload.duplicate(true)})
	return true

func advance(delta: float) -> void:
	for id in edges:
		var e: Dictionary = edges[id]
		if e.severed:
			e.retreat = minf(1, e.retreat+delta/e.tail)
		elif powered(id):
			if id=="stem" || edges.stem.front>=1:
				e.front = minf(1, e.front+delta*e.grow)
			e.tension = move_toward(e.tension,e.target_tension,e.pull_rate*delta)
			e.flow_phase = fmod(e.flow_phase+delta*.52,1.0)
	for i in range(packets.size()-1,-1,-1):
		var p: Dictionary = packets[i]
		var travel: float = p.speed*delta
		while travel>0 && p.index<p.route.size():
			var id: String = p.route[p.index]
			var extent: float = edges[id].front
			var used := minf(travel,maxf(0,extent-p.u))
			p.u += used
			travel -= used
			if p.u < 1.0:
				break
			p.index += 1
			p.u = 0.0
		if p.index==p.route.size():
			packets.remove_at(i)
			observed.emit("arrival",{"id":p.id,"to":p.to,"payload":p.payload})
	sync_surfaces()

func sync_surfaces() -> void:
	for id in edges:
		var e: Dictionary = edges[id]
		var m: ShaderMaterial = materials[id]
		var heads := Vector4(-2,-2,-2,-2)
		var slot := 0
		for p in packets:
			if p.route[p.index]==id:
				heads[slot]=p.u
				slot+=1
		for k in ["front","flow_phase","severed","fracture","retreat"]:
			m.set_shader_parameter(k,e[k])
		m.set_shader_parameter("pulses",heads)
		m.set_shader_parameter("energized",float(powered(id)))
		var mesh := $Carrier.get_node(NodePath(id)) as MeshInstance3D
		mesh.set_blend_shape_value(mesh.find_blend_shape_by_name("tension"), e.tension)

func snapshot() -> Dictionary:
	var result := {}
	for id in edges:
		var e: Dictionary = edges[id]
		var heads: Vector4 = materials[id].get_shader_parameter("pulses")
		var tip: Vector3 = materials[id].get_shader_parameter("tip_offset")
		result[id]={"tip_offset":[tip.x,tip.y,tip.z],"front":e.front,"phase":e.flow_phase,"tension":e.tension,"powered":powered(id),
			"suppressed":e.suppressed,"supply":e.supply,"dead":e.severed,"feedback":e.feedback,
			"cut":e.fracture,"left":minf(e.front,e.fracture)*(1-e.retreat),"right":lerpf(e.fracture,maxf(e.front,e.fracture),e.retreat),
			"heads":[heads.x,heads.y,heads.z,heads.w]}
	return {"edges":result,"packets":packets.duplicate(true)}
