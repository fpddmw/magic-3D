extends Node3D

const Stage = preload("res://art_lab/scenes/stage.gd")
const HallWorld = preload("res://world_law/hall_world.gd")
const Field = preload("res://world_law/f01_field.gd")
const Debris = preload("res://art_kit/families/F01_core/debris.gd")
const Masonry = preload("res://art_lab/field_study/masonry.gd")
const Poses = preload("res://art_kit/choreography/poses.gd")
const Core = preload("res://art_kit/families/F01_core/F01_core.tscn")
const GESTURES := {
	"B02":[[0,0,0,0,0,0,0,0],[16,-12,-10,31,-50,19,17,-24],[7,-9,-17,83,-58,14,27,-38]],
	"B08":[[7,-9,-17,83,-58,14,27,-38],[18,12,-12,110,-13,23,48,-78],[9,15,-8,87,-22,16,32,-49]],
	"recover":[[5,4,-8,60,-35,12,22,-28],[2,2,-4,27,-19,7,14,-12],[0,0,0,0,0,0,0,0]]
}
var world = HallWorld.new()
var hall = Stage.new()
var core
var actor: Node3D
var rig: Skeleton3D
var player = null # FiniteField also accepts an arena with a player receiver.
var score: Dictionary
var express: Dictionary
var balance: Dictionary
var stones: Array[RigidBody3D] = []
var initial := []
var samples := []
var events := []
var field_count := 0
var max_accel := 0.
var peak_by_body := {}
var landed_after_release := {}
var max_height := {}
var clock_tick := 0
var phase_cursor := 0
var sound_cursor := 0
var trace_path := ""
var options := {}
var active_beat := -1
var debris := Debris.new()
var camera := Camera3D.new()
var last_vertical := {}
var impact_speeds := {}
var max_spin := {}
var shake := 0.
var shocked := false
var last_contact_sound := -1.
var current_gesture := -1
var gesture_origin := [0.,0.,0.,0.,0.,0.,0.,0.]
var pose := [0.,0.,0.,0.,0.,0.,0.,0.]
var last_funded := 0.

func vec(a: Array) -> Vector3: return Vector3(a[0],a[1],a[2])
func triple(v: Vector3) -> Array: return [snappedf(v.x,.0001),snappedf(v.y,.0001),snappedf(v.z,.0001)]

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=",true,1)
		if kv.size()==2: options[kv[0]]=kv[1]
	var recipe := String(options.get("recipe","v1"))
	assert(recipe.is_valid_identifier())
	score = JSON.parse_string(FileAccess.get_file_as_string("res://art_lab/f01/recipes/%s.json"%recipe))
	express = score.Expression
	balance = score.Contracts.duplicate()
	trace_path = options.get("trace","")
	add_child(hall)
	add_child(world)
	add_child(camera)
	camera.fov = 43.
	camera.position = vec(express.camera)
	camera.look_at(vec(express.look))
	actor = preload("res://assets/models/astronomer.glb").instantiate()
	add_child(actor)
	actor.position = vec(express.actor_xyz)
	actor.rotation.y = PI+atan2(vec(express.anchor_keys[0][1]).x-actor.position.x,actor.position.z-vec(express.anchor_keys[0][1]).z)*-1.
	preload("res://art_kit/choreography/astronomer.gd").dress(actor)
	rig = actor.find_children("*","Skeleton3D",true,false)[0]
	var carrier: PackedScene = load(express.carrier_scene) if express.has("carrier_scene") else Core
	core = carrier.instantiate()
	add_child(core)
	core.set_pack(express.pack)
	core.absorb_gain = float(options.get("absorption","1"))
	core.optical_gain = float(options.get("refraction","1"))
	core.scale = Vector3.ONE*float(express.scale_m)
	core.position = vec(express.anchor_keys[0][1])
	core.visible = false
	setup_stones()
	add_child(debris)
	debris.prepare(express.get("entrainment",{}), stones, core.position)

func setup_stones() -> void:
	var basis_point := Vector3(.66,0.,-2.8)
	var offsets := [Vector2(-2.45,.93),Vector2(-1.22,1.33),Vector2(.55,1.89),Vector2(2.03,1.21),
		Vector2(2.30,-.83),Vector2(.76,-1.50),Vector2(-1.1,-1.74),Vector2(-2.05,-.62)]
	for i in offsets.size():
		var s := .72+.15*(i%4)
		var ext := Vector3(.49+.06*(i%3),.27+.04*(i%2),.35)*s
		var pos := basis_point+Vector3(offsets[i].x,ext.y+.018,offsets[i].y)
		var b: RigidBody3D = world.make_body("Rubble_%02d"%(i+1),pos,1.9+.67*i,ext*2.,hall.hall.mats.stone,{})
		Masonry.skin(b,ext,303+i*31,Color(["#979083","#7e8081","#a29b88"][i%3]))
		b.get_child(0).layers = 2
		b.rotation.y = .74*i
		stones.append(b)
		initial.append(b.position)
		max_height[b.name]=b.position.y
		peak_by_body[b.name]=0.
		b.body_entered.connect(on_contact.bind(b))

func on_contact(other: Node, b: RigidBody3D) -> void:
	var t := clock_tick/60.
	if not (other is StaticBody3D) or t<score.Processes.window_s[1] or peak_by_body[b.name]<=0.: return
	if landed_after_release.has(b.name): return
	# Read the manifold to identify a supporting contact and the actual impact point.
	var state := PhysicsServer3D.body_get_direct_state(b.get_rid())
	for i in state.get_contact_count():
		if state.get_contact_collider_object(i)!=other: continue
		var normal := state.get_contact_local_normal(i)
		var point := state.get_contact_collider_position(i)
		if normal.y<.65 or point.y>.18: continue
		landed_after_release[b.name] = t
		var downward := maxf(0.,-float(last_vertical.get(b.name,0.)))
		impact_speeds[b.name] = downward
		if downward>1.4:
			var weight := clampf(downward*sqrt(b.mass)/18.,.28,1.)
			debris.burst_at(point+Vector3.UP*.05,.9+weight*.83,false,true,62)
			debris.burst_at(point+Vector3.UP*.06,1.8+weight*2.1,false,false,44)
			shake = maxf(shake,.052*weight)
			if t-last_contact_sound>.08:
				sound("stone_contact",-2.-3.*(1.-weight),point,.76)
				sound("stone_contact",-9.,point,.54)
				last_contact_sound=t
		break

func sound(key: String, db: float, pos: Vector3, pitch := 1.) -> void:
	if DisplayServer.get_name()=="headless" or options.has("still"): return
	var a := AudioStreamPlayer3D.new()
	a.stream = load("res://assets/audio/observatory/"+key+".wav")
	a.unit_size = 8.
	a.pitch_scale = pitch
	a.volume_db = db
	add_child(a)
	a.position = pos
	a.finished.connect(a.queue_free)
	a.play()

func anchor_at(t: float) -> Vector3:
	var keys: Array = express.anchor_keys
	for i in range(1,keys.size()):
		if t < keys[i][0]:
			var u := smoothstep(keys[i-1][0],keys[i][0],t)
			return vec(keys[i-1][1]).lerp(vec(keys[i][1]),u)
	return vec(keys.back()[1])

func animate_actor(t: float) -> void:
	var cues: Array = express.body
	if current_gesture+1<cues.size() and t>=cues[current_gesture+1][0]:
		current_gesture+=1
		gesture_origin = pose.duplicate()
		events.append({"t":t,"gesture":cues[current_gesture][1]})
	if current_gesture<0: return
	var cue: Array = cues[current_gesture]
	var keys: Array = GESTURES[cue[1]]
	var u := clampf((t-cue[0])/cue[2],0,1)
	var a: Array = gesture_origin if u<.48 else keys[1]
	var b: Array = keys[1] if u<.48 else keys[2]
	var w := smoothstep(0.,.48,u) if u<.48 else smoothstep(.48,1.,u)
	for j in pose.size(): pose[j]=lerpf(a[j],b[j],w)
	for j in rig.get_bone_count():
		var joint := String(rig.get_bone_name(j))
		var angles := Poses.rotations(joint,pose)
		if joint.begins_with("Shoulder"):
			angles.x += pose[7]
			angles.z *= 1.-.72*clampf(-pose[7]/78.,0,1)
		rig.set_bone_pose_rotation(j,Quaternion.from_euler(angles*PI/180.))

func physics_field(t: float, dt: float, center: Vector3) -> void:
	var beats: Array = score.Relations.beats
	var current := -1
	for i in beats.size():
		if t>=beats[i].start and t<beats[i].end:
			current = i
			break
	if current!=active_beat:
		events.append({"t":t,"field":beats[current].profile if current>=0 else "preserve_world"})
		active_beat = current
	last_funded = 0.
	if current<0: return
	var beat: Dictionary = beats[current]
	var accepted := Field.submit(self,score.Subjects,beat,center,t-beat.start,dt,balance)
	last_funded = accepted.scale
	for r in accepted.receipts:
		var accel: float = r.delivered.length()/(r.mass*dt)
		var key := String(r.key).get_file()
		peak_by_body[key] = maxf(peak_by_body[key],accel)
		max_accel = maxf(max_accel,accel)
	field_count += accepted.receipts.size()

func _physics_process(dt: float) -> void:
	var t := clock_tick/60.
	var anchor := anchor_at(t)
	var center := anchor + vec(score.Relations.field_offset)
	physics_field(t,dt,center)
	animate_actor(t)
	debris.draw_streams(t,express.get("entrainment",{}),anchor)
	if express.has("shock") and not shocked and t>=express.shock.time and last_funded>0.:
		shocked = true
		debris.burst_at(Vector3(anchor.x,.11,anchor.z),express.shock.radius_m,true,true,560)
		debris.burst_at(anchor,11.,true,false,680)
		shake = .065
	camera.h_offset = shake*sin(t*89.)
	camera.v_offset = shake*cos(t*73.)
	shake *= exp(-dt*13.)
	core.position = anchor
	if express.anchor_keys.size()>1:
		var path: Array = express.anchor_keys
		var heading := (vec(path.back()[1])-vec(path[-2][1])).normalized()
		var turn := smoothstep(path[-2][0],path[-2][0]+.58,t)
		core.quaternion = Quaternion.IDENTITY.slerp(Quaternion(Vector3.FORWARD,heading),turn)
	if phase_cursor<express.phases.size() and t>=express.phases[phase_cursor][0]:
		var cue: Array = express.phases[phase_cursor]
		core.visible = true
		core.begin(int(cue[1]),cue[2])
		phase_cursor+=1
		events.append({"t":t,"phase":cue[1]})
	if core.visible: core.advance(dt)
	var reader: Array = score.Processes.readout_s
	var signal_ratio := 0.
	if t>=reader[0] and t<reader[1]:
		signal_ratio = last_funded if not score.Relations.beats.is_empty() else smoothstep(reader[0],reader[0]+.4,t)
	core.field_reading(center,score.Subjects.radius_m,0.,signal_ratio*float(options.get("readout","1")))
	if sound_cursor<express.sounds.size() and t>=express.sounds[sound_cursor][0]:
		var cue: Array=express.sounds[sound_cursor]
		sound(cue[1],cue[2],anchor)
		sound_cursor+=1
	var row := []
	for b in stones:
		last_vertical[b.name] = b.linear_velocity.y
		max_spin[b.name] = maxf(max_spin.get(b.name,0.),b.angular_velocity.length())
		max_height[b.name] = maxf(max_height[b.name],b.position.y)
		if clock_tick%6==0: row.append([triple(b.position),triple(b.linear_velocity)])
	if clock_tick%6==0:
		samples.append({"t":snappedf(t,.001),"anchor_m":triple(anchor),"negative_light":core.get_node("Absorption").light_energy,
			"field_readout":signal_ratio,"stage":core.stage if core.visible else 0,"bodies_x_v":row})
	if options.has("still") and clock_tick==roundi(float(options.get("at","3.8"))*60):
		set_physics_process(false)
		await get_tree().process_frame
		RenderingServer.force_draw(false)
		var err := get_viewport().get_texture().get_image().save_png(options.still)
		assert(err==OK)
		get_tree().quit()
		return
	if t>=score.Processes.end_s:
		finish()
		set_physics_process(false)
		for voice: Node in find_children("*","AudioStreamPlayer3D",true,false):
			voice.stop()
		await get_tree().process_frame
		await get_tree().process_frame
		get_tree().quit()
	clock_tick+=1

func finish() -> void:
	var bodies := []
	for i in stones.size():
		var b := stones[i]
		bodies.append({"id":b.name,"rid":b.get_rid().get_id(),"mass_kg":b.mass,"spawn_m":triple(initial[i]),
			"apex_m":max_height[b.name],"measured_peak_m_s2":peak_by_body[b.name],"floor_contact_s":landed_after_release.get(b.name),
			"pre_contact_down_m_s":impact_speeds.get(b.name),"max_spin_rad_s":max_spin[b.name],
			"final_m":triple(b.position),"final_speed_m_s":b.linear_velocity.length(),"alive":is_instance_valid(b)})
	var record := {"recipe":score.id,"physics":ProjectSettings.get_setting("physics/3d/physics_engine"),"tick_hz":Engine.physics_ticks_per_second,
		"field_beats":score.Relations.beats,"measured_peak_m_s2":max_accel,"delivered_impulses":field_count,"remaining_budget":balance,
		"events":events,"bodies":bodies,"samples":samples}
	if not trace_path.is_empty():
		var f := FileAccess.open(trace_path,FileAccess.WRITE)
		f.store_string(JSON.stringify(record,"",true,5))
	print("F01 ",score.id," receipts=",field_count," peak=",max_accel," contacts=",landed_after_release.size())
