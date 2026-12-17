extends Node3D
## Mechanical inputs for Atomic Studio. Only the instruments own models.
## The support solver has no knowledge of this node, its cues or its props.
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Support = preload("solids/abutment.glb")
const Weight = preload("solids/pendulum_weight.glb")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const CharacterSupport = preload("res://runtime/character_support.gd")
var supports: Array[CollisionShape3D] = []
var weights: Array[RigidBody3D] = []
var rider: CharacterBody3D
var _actor: PackedScene
var _motion: AnimationLibrary
var _walk := Vector3.ZERO
var _manual := false
var _clay := StandardMaterial3D.new()
var _plain := false
var _tools: Array[MeshInstance3D] = []
var _actions: Array
var _space: RID
var _book
var _contacts: Node
var _running := true
var _keys: Array[DirectionalLight3D] = []


static func point(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])


func bind(w, settings: Dictionary) -> bool:
	_space = get_world_3d().space
	if not w.couple_solids(self): return false
	_contacts = w.solids
	_book = w.flow.ledger
	_clay.albedo_color = Color("#999a9d")
	_clay.roughness = .84
	_clay.metallic = 0.
	_actions = settings.get("inputs",[]).duplicate(true)
	for action: Array in _actions:
		if action[1]=="visit":
			_prepare_actor()
			break
	w.solids.allow_custody = settings.get("delegate",true)
	for fixture: Array in settings.get("supports",[]):
		var size := point(fixture[1])
		var stand := StaticBody3D.new()
		stand.position = point(fixture[0])
		add_child(stand)
		var box := BoxShape3D.new()
		box.size = size
		var shape := CollisionShape3D.new()
		shape.shape = box
		stand.add_child(shape)
		supports.append(shape)
		_tool(stand,Support,size)
		if not w.solids.register_shape(shape,fixture[2] if fixture.size()>2 else 0.): return false
	# These lights belong to the viewing booth and illuminate only its
	# ordinary PBR surfaces. The phase atom keeps its own reference light.
	_lamp(Vector3(-.55,.78,.31),Color("#ffe7ca"),2.14,true)
	_lamp(Vector3(.55,.43,-.71),Color("#9ac2ff"),2.64,false)
	_lamp(Vector3(.14,.44,.75),Color("#ceddff"),.64,false)
	return true


func _lamp(axis: Vector3, tint: Color, energy: float, shadow: bool) -> void:
	var key := DirectionalLight3D.new()
	key.light_color = tint
	key.light_energy = energy
	key.shadow_enabled = shadow
	key.directional_shadow_max_distance = 10.
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.shadow_bias = .035
	key.shadow_normal_bias = .9
	key.light_angular_distance = .64
	key.set_meta("axis",axis)
	_keys.append(key)
	add_child(key)
	key.look_at(-axis)


func turn_light(rotation_frame: Basis) -> void:
	for key in _keys: key.look_at(-(rotation_frame*key.get_meta("axis")))


func running(enabled: bool) -> void:
	if _running==enabled or not _space.is_valid(): return
	PhysicsServer3D.space_set_active(_space,enabled)
	_running = enabled


func _exit_tree() -> void:
	running(true)


func _tool(parent: Node3D, source: PackedScene, size: Vector3) -> void:
	var model := source.instantiate() as Node3D
	parent.add_child(model)
	model.scale = size
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		_tools.append(mesh)
		mesh.material_override = _clay if _plain else null


func white(enabled: bool) -> void:
	_plain = enabled
	for mesh in _tools:
		if is_instance_valid(mesh): mesh.material_override = _clay if enabled else null


func toggle_support(index := -1) -> void:
	if supports.is_empty() or index>=supports.size(): return
	var shape := supports[index]
	shape.disabled = not shape.disabled
	shape.get_parent().visible = not shape.disabled


# Expose only a pending vertical release. Editing its horizontal origin
# never changes the shared JSON, the material inputs or the impact.
func pending_drop(tick: int) -> Array:
	for action: Array in _actions:
		if int(action[0])<tick or action[1]!="drop": continue
		if action.size()>5 and (action[5][0]!=0. or action[5][2]!=0.): continue
		return action
	return []


func aim_drop(tick: int, site: Vector3) -> bool:
	var pending := pending_drop(tick)
	if pending.is_empty() or site.y>pending[2][1]-pending[4]: return false
	pending[2] = [site.x,pending[2][1],site.z]
	return true


func drop(at: Vector3, mass_kg: float, radius_m: float, velocity := Vector3.ZERO, material := {}) -> void:
	var body := RigidBody3D.new()
	body.mass = mass_kg
	body.linear_velocity = velocity
	body.continuous_cd = true
	body.position = at
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius_m
	shape.shape = sphere
	body.add_child(shape)
	_tool(body,Weight,Vector3.ONE*radius_m)
	add_child(body)
	weights.append(body)
	if material:
		var holder = _book.create_world("visitor/%d"%weights.size(),"world",body)
		if not Thermal.configure(holder,material.temperature_k,mass_kg*material.specific_j_kg_k) \
				or not Thermal.contact_conductance(holder,material.conductance_w_m2_k):
			push_error("Invalid thermal participant")
	_contacts.observe_body(body)


# Resolve imported resources when opening a populated booth, outside
# the step that measures the very first foot contact.
func _prepare_actor() -> void:
	if _actor: return
	Rig.register_character_texture_uids()
	_actor = load("res://art_lab/atomic_studio/hydric/BasinGuide.tscn")
	_motion = load(Rig.MOTION_DIR+"mage_motions.tres")


func visit(at: Vector3, mass_kg: float, height_m: float) -> void:
	if is_instance_valid(rider):
		for mesh: MeshInstance3D in rider.find_children("*","MeshInstance3D",true,false): _tools.erase(mesh)
		rider.get_parent().remove_child(rider)
		rider.queue_free()
	_prepare_actor()
	rider = _actor.instantiate()
	rider.get_node("HumanoidRig").motion_library = _motion
	rider.player_controlled = false
	rider.mass = mass_kg
	rider.position = at
	rider.rotation.y = -1.92
	var capsule := rider.get_node("CollisionShape3D") as CollisionShape3D
	var shell := CapsuleShape3D.new()
	shell.radius = height_m*.31/1.8
	shell.height = height_m
	capsule.shape = shell
	capsule.position.y = height_m*.5
	rider.floor_snap_length = height_m*.09
	rider.safe_margin = height_m*.0015
	rider.get_node("HumanoidRig").scale = Vector3.ONE*(height_m/1.8)
	rider.get_node("FollowLight").visible = false
	add_child(rider)
	for mesh: MeshInstance3D in rider.find_children("*","MeshInstance3D",true,false):
		_tools.append(mesh)
		mesh.material_override = _clay if _plain else null
	rider.set_physics_process(false)
	rider.set_process_unhandled_input(false)
	_walk = Vector3.ZERO


func step(tick: int, dt: float, recorded: bool) -> void:
	if recorded:
		for action: Array in _actions:
			if int(action[0])!=tick: continue
			match action[1]:
				"visit": visit(point(action[2]),action[3],action[4])
				"walk": _walk = point(action[2])
				"drop": drop(point(action[2]),action[3],action[4],point(action[5]) if action.size()>5 else Vector3.ZERO,
					action[6] if action.size()>6 else {})
				"toggle": toggle_support(int(action[2]))
	if not is_instance_valid(rider): return
	var axes := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0.,
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if not get_window().has_focus(): axes = Vector3.ZERO
	if axes.length_squared()>0.: _manual = true
	var wanted := axes.normalized()*.66 if _manual or not recorded else _walk
	var horizontal := rider.velocity.slide(Vector3.UP).move_toward(wanted,dt*4.)
	rider.velocity = horizontal+Vector3.UP*rider.velocity.y+rider.get_gravity()*dt
	rider._turn(wanted,dt*13.)
	CharacterSupport.move(rider,rider.mass,dt)
	var clip: StringName = &"move" if rider.is_on_floor() and horizontal.length()>.06 else &"idle"
	if rider.rig.animation_player.current_animation!=clip: rider.rig.play_clip(clip,.09)
	rider.rig.step(dt)

