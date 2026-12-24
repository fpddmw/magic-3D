extends Node3D
## Mechanical inputs for Atomic Studio. Only the instruments own models.
## The support solver has no knowledge of this node, its cues or its props.
const Thermal = preload("res://world_law/capabilities/thermal_exchange.gd")
const Support = preload("solids/abutment.glb")
const Member = preload("res://runtime/material_member.gd")
const Registry = preload("res://world_law/capabilities/medium_physics_registry.gd")
const STONE = preload("res://art_kit/B_media/rock/stone_section.tres")
const FINISH := {"wood":preload("res://art_kit/B_media/thermal/stock_fibre.tres")}
const FIXTURES := {
	"vessel": preload("solids/CastVessel.tscn"),
	"basket": preload("solids/ChasedBasket.tscn"),
	"outlet": preload("solids/FlaredOutlet.tscn")
}
const GROUPS = preload("specimens.json")
const STATIC_SHELL := 1 << 16
const STOCK := {
	"billet": preload("res://art_kit/A_carriers/matter/stock/billet.glb"),
	"stratum": preload("res://art_kit/A_carriers/matter/stock/greywacke.glb"),
	"talus": preload("res://art_kit/architecture/shoreline/kit_geology/rock_talus_boulder_m.glb"),
	"ashlar": preload("res://art_kit/architecture/shoreline/kit_masonry/masonry_ashlar_block.glb"),
	"spalls": preload("res://art_kit/architecture/meshes/balustrade_rubble_kit.glb")
}
var members: Array[Member] = []
var rigid: Array[RigidBody3D] = []
var _hulls: Array = []
var _air: Node3D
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
var _guide := false
var _screen: Node3D
var _clay := StandardMaterial3D.new()
var _plain := false
var _tools: Array[MeshInstance3D] = []
var _rigid_views: Array[Dictionary] = []
var _actions: Array
var _space: RID
var _book
var _world
var _running := true
var _keys: Array[DirectionalLight3D] = []


static func point(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])


func bind(world, settings: Dictionary) -> bool:
	_space = get_world_3d().space
	# No preview step between opening a booth and its first shared tick.
	running(false)
	_world = world
	_book = world.flow.ledger
	for owner in world.members:
		if not owner.couple_solids(self,false): return false
		owner.solids.allow_custody = settings.get("delegate",true)
	if not world.floor_at(self,"ground",world.bed_y): return false
	_clay.albedo_color = Color("#999a9d")
	_clay.roughness = .84
	_clay.metallic = 0.
	_guide = settings.get("follow_focus",false)
	_actions = settings.get("inputs",[]).duplicate(true)
	for action: Array in _actions:
		if action[1]=="visit":
			_prepare_actor()
			break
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
		for owner in world.members:
			if not owner.solids.register_shape(shape,fixture[2] if fixture.size()>2 else 0.): return false
	# Author colliders with the reusable prop. Air, Jolt and each local
	# material see the same open cavity. Contents are separate members.
	for spec: Dictionary in settings.get("fixtures",[]):
		if not FIXTURES.has(spec.asset): return false
		var prop := (FIXTURES[spec.asset] as PackedScene).instantiate() as StaticBody3D
		prop.position = point(spec.at)
		add_child(prop)
		for mesh in prop.find_children("*","MeshInstance3D",true,false): _tools.append(mesh)
		for shape in prop.find_children("*","CollisionShape3D",true,false):
			supports.append(shape)
			for owner in world.members:
				if not owner.solids.register_shape(shape): return false
	# A comparison may reuse an identical initial population. No forces,
	# timing, membership or camera settings are part of a specimen set.
	var population: Variant = settings.get("stock",[])
	if population is String: population = GROUPS.data.get(population)
	if not population is Array: return false
	for spec: Dictionary in population:
		if spec.get("rigid",false):
			if not _ordinary(spec): return false
		elif not _stock(world,spec): return false
	for body in rigid:
		for owner in world.members: owner.solids.observe_body(body)
	# The booth supplies the same incident light to props and moving media.
	_lamp(Vector3(-.55,.78,.31),Color("#ffe7ca"),2.14,true)
	_lamp(Vector3(.55,.43,-.71),Color("#9ac2ff"),2.64,false)
	_lamp(Vector3(.14,.44,.75),Color("#ceddff"),.64,false)
	# Optional neutral receiving surfaces outside the bench, never air
	# barriers. This is the same measuring gallery as the offline studies.
	if settings.get("loggia",false):
		_screen = load("res://art_lab/atomic_studio/hydric/solids/loggia.glb").instantiate()
		add_child(_screen)
		var wall := ShaderMaterial.new()
		wall.shader = preload("loggia.gdshader")
		for mesh: MeshInstance3D in _screen.find_children("*","MeshInstance3D",true,false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.material_override = wall
			mesh.layers |= STATIC_SHELL
		# Only the permanent arcade belongs in the reflection. The instrument
		# floor also draws moving contacts, so don't bake it or the subject.
		var probe := ReflectionProbe.new()
		probe.cull_mask = STATIC_SHELL
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.position = Vector3.UP * 2.2
		probe.size = Vector3(30.,14.,30.)
		probe.intensity = 8.
		add_child(probe)
		for key in _keys:
			key.directional_shadow_max_distance = 32.
			key.light_energy *= .41
	return true


func expose(air) -> bool:
	_air = air
	for surface in supports:
		if not air.register_shape(surface): return false
	for item in _hulls:
		if not air.register_shape(item[0],item[1]): return false
	return true


func specimen(spec: Dictionary) -> MeshInstance3D:
	if not STOCK.has(spec.asset): return null
	var library: Node3D = STOCK[spec.asset].instantiate()
	var options := library.find_children(spec.get("mesh","*"),"MeshInstance3D",true,false)
	if options.size()!=1:
		library.free()
		return null
	var sample := options[0] as MeshInstance3D
	var mesh := MeshInstance3D.new()
	mesh.mesh = sample.mesh
	library.free()
	var size := mesh.mesh.get_aabb()
	var basis := Basis.from_euler(point(spec.get("rotate",[0,0,0]))) * Basis.from_scale(point(spec.size)/size.size)
	mesh.transform = Transform3D(basis,point(spec.at)-basis*size.get_center())
	add_child(mesh)
	return mesh


## An intact rigid participant. Use the same closed specimen and density
## as a material member. It owns no quadrature cells or delegated proxy.
func _ordinary(spec: Dictionary) -> bool:
	var mesh := specimen(spec)
	if not mesh: return false
	var shape := Member.shape(mesh)
	var medium: String = spec.get("medium","rock")
	var law = Registry.solid_law(medium)
	if not law or shape.is_empty(): return false
	var faces: PackedVector3Array = shape.triangles
	var six_volume := 0.
	for i in range(0,faces.size(),3):
		six_volume += faces[i].dot(faces[i+1].cross(faces[i+2]))
	if absf(six_volume)<1.e-8: return false
	var body := RigidBody3D.new()
	body.mass = law.solid_density*absf(six_volume)/6.
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.physics_material_override = Registry.physics_material(medium)
	body.max_contacts_reported = 16
	body.continuous_cd = true
	var hull := ConvexPolygonShape3D.new()
	hull.points = faces
	hull.margin = .001
	var collision := CollisionShape3D.new()
	collision.shape = hull
	body.add_child(collision)
	add_child(body)
	body.global_transform = shape.frame
	mesh.reparent(body,true)
	_bind_view(body,mesh)
	_rigid_views.back().world_id = "rigid/%d"%rigid.size()
	for i in mesh.mesh.get_surface_count(): mesh.set_surface_override_material(i,STONE)
	var centre := mesh.mesh.get_aabb().get_center()
	mesh.set_instance_shader_parameter("source_centre",Vector4(centre.x,centre.y,centre.z,1.))
	_tools.append(mesh)
	body.linear_velocity = point(spec.get("velocity",[0,0,0]))
	body.angular_velocity = point(spec.get("spin",[0,0,0]))
	var record = _book.create_world("rigid/%d"%rigid.size(),"world",body)
	if not record: return false
	record.components.medium_profile = medium
	_hulls.append([collision,faces])
	rigid.append(body)
	return true


func _stock(w, spec: Dictionary) -> bool:
	var mesh := specimen(spec)
	if not mesh: return false
	var member := Member.new()
	add_child(member)
	member.stock.gravity = w.gravity
	member.stock.bed_y = w.bed_y
	var ok := member.take(mesh,w.flow,"solid/%d"%members.size(),spec.get("medium","rock"),
		FINISH.get(spec.get("medium",""),STONE),
		spec.get("temperature_k",288.),point(spec.get("velocity",[0,0,0])),point(spec.get("spin",[0,0,0])))
	mesh.free()
	if not ok: return false
	member.stock.bound_moisture = spec.get("moisture",0.)
	if not w.register(member.stock): return false
	if spec.has("conductance_w_m2_k") and not Thermal.contact_conductance(
			_book.world(member.stock.world_id),spec.conductance_w_m2_k): return false
	members.append(member)
	member.stock.solids.allow_custody = spec.get("delegate",true)
	for fixture in supports:
		if not member.stock.solids.register_shape(fixture): return false
	return true


## Keep the authored local offset. Only the visual follows the completed
## server pose. The node and its collider stay entirely owned by Jolt.
func _bind_view(body: RigidBody3D, model: Node3D) -> void:
	_rigid_views.append({"body":body,"model":model,"local":model.transform})
	model.top_level = true


const Stroke = preload("res://art_kit/A_carriers/optical/Branch.tscn")
const Motion = preload("res://world_law/capabilities/motion_influence.gd")
var _marks := {}


func prepare_tracks() -> void:
	for view in _rigid_views:
		if view.has("world_id"): _stroke(view.world_id)
	for member in members: _stroke(member.stock.world_id)
	if _world.primary: _stroke(_world.primary.world_id)


func _stroke(id: String) -> void:
	if _marks.has(id): return
	var stroke := Stroke.instantiate()
	add_child(stroke)
	stroke.paint.set_shader_parameter("warm",Color(.15,.42,.78))
	stroke.paint.set_shader_parameter("ivory",Color(.85,.97,1.))
	stroke.paint.set_shader_parameter("fringe",Color(.43,.84,1.))
	_marks[id] = stroke


func track_motion(rhythm, water) -> void:
	for key in rhythm.members.keys():
		var s: Dictionary = rhythm.members[key]
		var pin: Dictionary = _book.world_address(key)
		if pin.get("generation")!=s.token.world_generation:
			rhythm.members.erase(key)
			continue
		var at: Vector3 = s.p
		if water and key==water.world_id:
			var sample := Motion.matter_state(water)
			if not sample.get("oriented",false): continue
			at = sample.p
		for view in _rigid_views:
			if view.get("world_id")==key: at = (view.model.global_transform*view.local.affine_inverse()).origin
		for member in members:
			if key==member.stock.world_id and member.skin.get_child_count()==1:
				at = member.skin.get_child(0).global_position
		rhythm.track(key,at)


func show_cadence(rhythm, enabled: bool, clay: bool) -> void:
	for view in _rigid_views:
		if view.has("world_id"):
			view.model.set_instance_shader_parameter("cadence",rhythm.ink(view.world_id) if enabled else Vector4.ZERO)
	for member in members:
		var ink: Vector4 = rhythm.ink(member.stock.world_id) if enabled else Vector4.ZERO
		for mesh in member.skin.get_children(): mesh.set_instance_shader_parameter("cadence",ink)
	for id in _marks:
		var mark = _marks[id]
		mark.hide()
		if not enabled or clay or not rhythm.members.has(id): continue
		var s: Dictionary = rhythm.members[id]
		mark.observe_travel(s)


func show_stock() -> bool:
	for view in _rigid_views:
		if not is_instance_valid(view.body) or not is_instance_valid(view.model): continue
		var state := PhysicsServer3D.body_get_direct_state(view.body.get_rid())
		if not state: return false
		view.model.global_transform = state.transform*view.local
	for member in members:
		if not member.skin.observe(member.stock): return false
	return true


func _lamp(axis: Vector3, tint: Color, energy: float, shadow: bool) -> void:
	var key := DirectionalLight3D.new()
	key.light_color = tint
	key.light_energy = energy
	key.shadow_enabled = shadow
	# Cover the far side of a group even at the wider inspection scale.
	key.directional_shadow_max_distance = 20.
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
	if parent is RigidBody3D: _bind_view(parent,model)
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		_tools.append(mesh)
		mesh.material_override = _clay if _plain else null


func thermal_colour(enabled: bool) -> void:
	for member in members:
		var finish: Material = member.skin.finish
		if finish is ShaderMaterial and finish.get_meta("sample_stock",false):
			finish.set_shader_parameter("show_heat",enabled)


func white(enabled: bool) -> void:
	_plain = enabled
	if _screen: _screen.visible = not enabled
	for member in members: member.skin.inspect(_clay if enabled else null)
	for mesh in _tools:
		if is_instance_valid(mesh): mesh.material_override = _clay if enabled else null


func toggle_support(index := -1) -> void:
	if supports.is_empty() or index>=supports.size(): return
	var shape := supports[index]
	var disable := not shape.disabled
	for member in supports:
		if member.get_parent()==shape.get_parent(): member.disabled=disable
	shape.get_parent().visible = not disable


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
	if is_instance_valid(_air) and not _air.register_shape(shape): push_error("Invalid air boundary")
	if material:
		var holder = _book.create_world("visitor/%d"%weights.size(),"world",body)
		if not Thermal.configure(holder,material.temperature_k,mass_kg*material.specific_j_kg_k) \
				or not Thermal.contact_conductance(holder,material.conductance_w_m2_k):
			push_error("Invalid thermal participant")
	for owner in _world.members: owner.solids.observe_body(body)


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


func step(tick: int, dt: float, recorded: bool, focus := Vector3.INF) -> void:
	if recorded:
		for action: Array in _actions:
			if int(action[0])!=tick: continue
			match action[1]:
				"visit": visit(point(action[2]),action[3],action[4])
				"walk": _walk = point(action[2])
				"drop": drop(point(action[2]),action[3],action[4],point(action[5]) if action.size()>5 else Vector3.ZERO,
					action[6] if action.size()>6 else {})
				"impulse":
					var index := int(action[2])
					if index>=0 and index<weights.size() and is_instance_valid(weights[index]):
						weights[index].apply_central_impulse(point(action[3]))
				"toggle": toggle_support(int(action[2]))
	if not is_instance_valid(rider): return
	var axes := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0.,
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if not get_window().has_focus(): axes = Vector3.ZERO
	if axes.length_squared()>0.: _manual = true
	var wanted := axes.normalized()*.66 if _manual or not recorded else _walk
	move(wanted,focus,dt,tick==0)


## Both recorded studies and third-person input use the same motor,
## support contacts and gravity. Input never writes a support reaction.
func move(wanted: Vector3, focus: Vector3, dt: float, snap := false, acceleration := 4.) -> void:
	var horizontal := rider.velocity.slide(Vector3.UP).move_toward(wanted,dt*acceleration)
	rider.velocity = horizontal+Vector3.UP*rider.velocity.y+rider.get_gravity()*dt
	if _guide and focus.is_finite():
		var target: Vector3 = (focus-rider.global_position).slide(Vector3.UP)
		rider._turn(target,TAU if snap else dt*6.5)
		rider.set_aim_point(focus,true)
	else:
		rider._turn(wanted,dt*13.)
	CharacterSupport.move(rider,rider.mass,dt)


## Read the final published surface, independently of the motor's load.
func present(dt: float, focus := Vector3.INF, channeling := false) -> void:
	if not is_instance_valid(rider): return
	if _guide and focus.is_finite():
		if channeling and rider._action==&"":
			rider.begin_channel(focus,.15)
		elif not channeling and rider._action==&"channel_loop":
			rider.end_channel()
		if rider._action!=&"":
			rider.rig.step(dt)
			return
	var moving := rider.velocity.slide(rider.up_direction).length()>.06
	var clip: StringName = &"move" if rider.is_on_floor() and moving else &"idle"
	if rider.rig.animation_player.current_animation!=clip: rider.rig.play_clip(clip,.09)
	rider.rig.step(dt)

