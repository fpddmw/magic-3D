extends Node3D
## Geometry and input for the isolated integration fixture.

const Stage = preload("res://art_kit/spells/spell_stage.gd")
const Spec = preload("res://art_kit/spells/spell_presentation_spec.gd")
const Law = preload("spell_bench_law.gd")
const World = preload("res://world_law/hall_world.gd")
const Support = preload("res://runtime/character_support.gd")
const Rig = preload("res://runtime/courtyard_actors/humanoid_rig_adapter.gd")
const MageScene = preload("res://runtime/courtyard_actors/CourtyardMage.tscn")
const KnightScene = preload("res://runtime/courtyard_actors/StoneKnight.tscn")
const WaterSurface = preload("res://art_kit/media/water/water_surface.tres")
const RECIPES := ["f03", "b1", "j08", "t3"]
const MAGE_START := Vector3(-2.70, .006, 1.45)
const KNIGHT_START := Vector3(3.10, .006, -1.15)
const COLUMN_CENTER := Vector3(1.11, 1.25, 2.75)
const WATER_BED := Vector3(0, -0.40, -2.62)
const POOL_DIMENSIONS := Vector3(3.80, 0.40, 1.68)
const CAMERA_HOME := Vector3(-.20, 0, -.35)

@onready var lights = $StyleLightRig
@onready var lens = $StyleCameraRig
var mage
var knight
var world: World
var stage: Stage
var law: Law
var recipe: Spec
var column: StaticBody3D
var rocks: Array[RigidBody3D] = []
var water: MeshInstance3D
var valid_assets := false
var heading := Vector3.RIGHT
var eclipse_origin := Vector3(0.30, 3.05, -5.32)
var beats: Array[String] = []
var cues: Array[String] = []
var automatic_cross := false
var autowalk := false
var _fixture: Node3D
var _floor_material: Material
var _trim: StandardMaterial3D
var _current := 0


var player: CharacterBody3D:
	get:
		# Use frozen field's world_body port for these stones. Its older player
		# port belongs to the main controller's public velocity interface.
		return mage if recipe and recipe.operation != Spec.Operation.FIELD else null


func _ready() -> void:
	Rig.register_character_texture_uids()
	var slate:=ShaderMaterial.new()
	slate.shader=preload("witness_stone.gdshader")
	slate.set_shader_parameter("pigment",preload("res://art_kit/media/rock/textures/slate_brush_stylized.png"))
	slate.set_shader_parameter("chisel",preload("res://art_kit/media/rock/textures/slate_relief_stylized.png"))
	_floor_material=slate
	_trim = _pbr(Color("#626b72"), .77)
	_build_deck()
	_build_gallery()
	load_sample(0)


func load_sample(index: int) -> void:
	_current = index
	if _fixture:
		lights.register_actor(null)
		lights.end_takeover()
		lens.set_omen_active(false, 0.0)
		lens.camera.v_offset = 0.0
		_fixture.free()
	beats.clear()
	cues.clear()
	rocks.clear()
	recipe = ResourceLoader.load("res://art_kit/spells/recipes/" + RECIPES[index] + ".tres") as Spec
	assert(recipe and recipe.valid(), "SpellBench configured an incomplete presentation recipe")
	_fixture = Node3D.new()
	_fixture.name = "Specimen"
	add_child(_fixture)
	world = World.new()
	_fixture.add_child(world)
	column = _build_column(_fixture, COLUMN_CENTER)
	world.ledger.create_world("column", "lab", column)
	water = _build_water(_fixture)
	var phase := recipe.operation == Spec.Operation.PHASE_CHANGE
	var field := recipe.operation == Spec.Operation.FIELD
	lens.position = CAMERA_HOME
	if field:
		lens.position += Vector3(0.0, .53, -.30)
	mage = MageScene.instantiate()
	mage.position = Vector3(-2.65,.006,WATER_BED.z) if phase else MAGE_START
	mage.player_controlled = false
	_fixture.add_child(mage)
	knight = KnightScene.instantiate()
	knight.position = KNIGHT_START
	_fixture.add_child(knight)
	mage.set_meta("world_id", "caster")
	knight.set_meta("world_id", "knight")
	world.ledger.create_world("caster", "lab", mage)
	world.ledger.create_world("knight", "lab", knight)
	valid_assets = _mount(mage, "mage", "mage_staff", &"StaffSocket") and _mount(knight, "stone_knight", "stone_greatsword", &"SwordSocket")
	if not valid_assets:
		push_error("SpellBench requires the production GLB actors and UAL1 libraries.")
	mage.follow_light.hide()
	lights.register_actor(mage)
	heading = Vector3(1.0, 0.0, -0.13).normalized()
	if field:
		heading = Vector3(eclipse_origin.x - mage.position.x, 0.0, eclipse_origin.z - mage.position.z).normalized()
	var aim: Vector3 = mage.global_position + heading * 6.0
	mage.set_aim_point(aim)
	mage.look_at(aim)
	knight.look_at_from_position(knight.global_position, Vector3(mage.position.x, knight.position.y, mage.position.z))
	if recipe.operation in [Spec.Operation.GUIDED_MOTION, Spec.Operation.FIELD]:
		_add_rocks()
	stage = Stage.new()
	for child in ["Ground", "Shapes", "Volume", "Fragments"]:
		var layer := Node3D.new()
		layer.name = child
		stage.add_child(layer)
	_fixture.add_child(stage)
	stage.bind_clock(mage.rig, lights, lens)
	stage.stone_sources.assign(rocks)
	stage.beat_observed.connect(func(beat: StringName): beats.append(String(beat)))
	stage.audio_cue.connect(func(cue: StringName, _family: StringName, _position: Vector3): cues.append(String(cue)))
	law = Law.new()
	_fixture.add_child(law)
	law.bind(self)
	autowalk = false


func start_spell() -> void:
	var origin: Vector3 = mage.global_position
	var locus := origin + heading * 3.1
	if recipe.operation == Spec.Operation.PHASE_CHANGE:
		locus = WATER_BED + Vector3.UP * POOL_DIMENSIONS.y
	elif recipe.tier == 3:
		locus = eclipse_origin
	if stage.begin(recipe, Vector3(origin.x, 0.0, origin.z), heading, locus):
		mage.begin_cast(origin + heading * 6.0)


func _mount(body, model: String, weapon: String, socket: StringName) -> bool:
	var scene := load(Rig.CHARACTER_DIR + model + ".glb") as PackedScene
	var tool := load(Rig.CHARACTER_DIR + weapon + ".glb") as PackedScene
	return (scene != null and tool != null and body.rig.set_assets(scene, null) == OK
		and body.rig.motion_source == Rig.UAL_SOURCE and body.attach_prop(tool, socket) != null)


func _physics_process(dt: float) -> void:
	if not law:
		return
	law.advance(dt)
	stage.advance(dt)
	if automatic_cross and recipe.operation == Spec.Operation.PHASE_CHANGE and law.audit.ice_frozen_mg == law.ground_mg:
		if not autowalk:
			autowalk = true
			mage.set_physics_process(false)
			mage.clear_aim_point()
			mage.look_at(mage.global_position + Vector3.RIGHT)
			mage.rig.play_clip(&"move")
		if mage.position.x < 2.80:
			mage.velocity = Vector3(2.25, mage.velocity.y, 0) + mage.get_gravity()*dt
			mage.move_and_slide()
			Support.after_slide(mage, mage.mass)
			mage.rig.step(dt)
		elif mage.rig.animation_player.current_animation != &"idle":
			mage.rig.play_clip(&"idle")
	elif recipe.operation == Spec.Operation.PHASE_CHANGE and law.audit.ice_frozen_mg == law.ground_mg:
		mage.player_controlled = true
		mage.clear_aim_point()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_4:
		load_sample(event.keycode - KEY_1)
		start_spell()
	elif event.keycode == KEY_ESCAPE:
		stage.interrupt()
	elif event.keycode == KEY_R:
		load_sample(_current)


func _pbr(color: Color, rough: float, use_vertex := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = rough
	paint.vertex_color_use_as_albedo = use_vertex
	return paint


func _solid(parent: Node3D, title: String, p: Vector3, size: Vector3, mat: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	body.position = p
	var bound := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	bound.shape = shape
	body.add_child(bound)
	parent.add_child(body)
	if mat:
		_box_visual(body, Vector3.ZERO, size, mat)
	return body


func _box_visual(parent: Node3D, p: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var cube := BoxMesh.new()
	cube.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = cube
	mesh.material_override = mat
	mesh.position = p
	parent.add_child(mesh)
	return mesh


func _build_deck() -> void:
	var pit_lo := WATER_BED.z - POOL_DIMENSIONS.z * .5
	var pit_hi := WATER_BED.z + POOL_DIMENSIONS.z * .5
	var edge := POOL_DIMENSIONS.x * .5
	var zones := [Rect2(-12,-12,24,pit_lo+12), Rect2(-12,pit_hi,24,11-pit_hi),
		Rect2(-12,pit_lo,12-edge,pit_hi-pit_lo), Rect2(edge,pit_lo,12-edge,pit_hi-pit_lo)]
	var seed := RandomNumberGenerator.new()
	seed.seed = 4132
	var depth := 0.29
	for zone: Rect2 in zones:
		var c := zone.get_center()
		var base := _solid(self, "Deck", Vector3(c.x, -.19, c.y), Vector3(zone.size.x,.38,zone.size.y))
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		var slab := BoxMesh.new()
		slab.size = Vector3(1,depth,1)
		mesh.mesh = slab
		var rows := maxi(1, roundi(zone.size.y/1.74))
		var cols := maxi(1, roundi(zone.size.x/1.92))
		var a := zone.size / Vector2(cols, rows)
		mesh.instance_count = rows * cols
		for j in rows:
			for i in cols:
				var position := zone.position + a*Vector2(i+.5,j+.5)
				var basis := Basis.IDENTITY.scaled(Vector3(a.x-.028,1.0,a.y-.028))
				mesh.set_instance_transform(j*cols+i, Transform3D(basis, Vector3(position.x-c.x,.045,position.y-c.y)))
				var tint := seed.randf_range(.74, 1.19)
				mesh.set_instance_color(j*cols+i, Color(tint,tint,tint))
		var paving := MultiMeshInstance3D.new()
		paving.multimesh = mesh
		paving.material_override = _floor_material
		base.add_child(paving)
	_solid(self, "BasinBed", WATER_BED - Vector3.UP * .13,
		Vector3(POOL_DIMENSIONS.x, .22, POOL_DIMENSIONS.z), _pbr(Color("#353d43"), .86))
	for z in [pit_lo-.10, pit_hi+.10]:
		_box_visual(self, Vector3(0, .025, z), Vector3(4.26, .14, .19), _trim)


func _build_gallery() -> void:
	var gallery := _pbr(Color("#353e46"), .88)
	var edge := _pbr(Color("#485258"), .76)
	# Two slabs frame a neutral opening and leave a real light path.
	for sign_x in [-1.0, 1.0]:
		var x: float = sign_x * 4.2
		_solid(self, "GalleryPiers", Vector3(x,1.62,-6.10), Vector3(3.65,3.24,.71), gallery)
		_box_visual(self, Vector3(x,3.31,-6.12), Vector3(3.90,.27,.88), edge)
		_box_visual(self, Vector3(sign_x*2.61,1.80,-5.75), Vector3(.49,3.62,.55), _trim)
		_box_visual(self, Vector3(x,1.06,-5.70), Vector3(3.75,.15,.18), edge)
		_box_visual(self, Vector3(x,.21,-5.57), Vector3(3.86,.42,.52), edge)
		_box_visual(self, Vector3(sign_x*4.10,4.08,-5.89), Vector3(3.58,.27,1.25), gallery)


func _build_column(parent: Node3D, p: Vector3) -> StaticBody3D:
	var stem := _solid(parent, "InterceptionPier", p, Vector3(.76,2.52,.76))
	stem.set_meta("world_id", "column")
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 8
	mesh.top_radius = .43
	mesh.bottom_radius = .49
	mesh.height = 2.38
	var skin := MeshInstance3D.new()
	skin.mesh = mesh
	skin.material_override = _trim
	stem.add_child(skin)
	for row in [Vector2(-1.10,.78), Vector2(-.97,.89), Vector2(1.18,.91), Vector2(1.32,.80)]:
		_box_visual(stem, Vector3(0,row.x,0), Vector3(row.y,.14,row.y), _floor_material)
	return stem


func _build_water(parent: Node3D) -> MeshInstance3D:
	var fill := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(POOL_DIMENSIONS.x-.02, POOL_DIMENSIONS.z-.02)
	fill.mesh = surface
	fill.material_override = WaterSurface
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.position = WATER_BED + Vector3.UP * .34
	parent.add_child(fill)
	return fill


func _add_rocks() -> void:
	const Sizes := [Vector3(.46,.37,.41), Vector3(.35,.31,.44), Vector3(.29,.28,.30), Vector3(.34,.32,.38)]
	const Points := [Vector3(-1.23,.32,2.58), Vector3(-.98,.27,.29), Vector3(-2.19,.26,.24), Vector3(-.51,.25,1.04)]
	const FieldPoints := [Vector3(-2.35,.32,-2.0), Vector3(1.03,.27,-.80), Vector3(-1.71,.26,-.92), Vector3(2.04,.25,-1.55)]
	var material: Material = recipe.material if recipe.material else preload("res://art_kit/media/rock/rock_stylized.tres")
	for i in Points.size():
		var id := "stone/%d" % i
		var p: Vector3 = FieldPoints[i] if recipe.operation == Spec.Operation.FIELD else Points[i]
		var body := world.make_body("Rubble%d" % i, p, 16.0+i*2.5, Sizes[i], material, {"world_id": id})
		var mesh: MeshInstance3D = body.get_child(0)
		var path: String = "res://art_kit/hosts/H01/models/" + (["granite_erratic","limestone_spall","shale_fan","veined_flint"][i]) + ".glb"
		var baked := (load(path) as PackedScene).instantiate()
		var prototype := baked.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var bounds := prototype.mesh.get_aabb()
		var axis: Vector3 = Sizes[i] * Vector3(1.55,1.20,1.43) / bounds.size
		var fit := Transform3D(Basis.IDENTITY.scaled(axis), -bounds.get_center()*axis)
		mesh.mesh = prototype.mesh
		mesh.transform = fit
		var hull := mesh.mesh.create_convex_shape()
		var vertices := hull.points
		for point in vertices.size():
			vertices[point] = fit * vertices[point]
		hull.points = vertices
		(body.get_child(1) as CollisionShape3D).shape = hull
		baked.free()
		body.angular_damp = 1.6
		body.linear_damp = .24
		var record := world.ledger.create_world(id, "lab", body)
		record.components.medium_profile = "rock"
		world.ledger.issue_lot(id, id+"/lot", "rock", roundi(body.mass*1e6))
		rocks.append(body)
