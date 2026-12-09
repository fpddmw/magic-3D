extends Node3D
## A grain and its ablating tail share one wedge mesh and one instanced draw.
const STREAM=preload("gravel.gdshader")
const MAX_GRAINS=640
var draw:=MultiMeshInstance3D.new()
var batch:=MultiMesh.new()
var ink:=ShaderMaterial.new()
var clock:=0.
var active_count:=0
var sources:=PackedVector3Array()
const SPOKES:=24
const HISTORY:=14
const INTERVAL:=.16
var anchors:=PackedVector4Array()
var head:=0
var last_stamp:=-INF
var extents:Array[AABB]=[]

func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,tail:float)->void:
	var n:=(c-a).cross(b-a).normalized()
	for p:Vector3 in [a,b,c]:
		st.set_color(Color(tail,0,0))
		st.set_normal(n)
		st.add_vertex(p)

func _ready()->void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown:=Vector3(.22,.76,.17)
	var sole:=Vector3(-.12,-.60,-.23)
	var edge:=[Vector3(.74,-.09,.18),Vector3(-.11,.06,.69),Vector3(-.64,.21,-.24),Vector3(.18,-.13,-.59)]
	for i in 4:
		_triangle(st,edge[i],edge[(i+1)%4],crown,0.)
		_triangle(st,edge[(i+1)%4],edge[i],sole,0.)
		_triangle(st,edge[i]*.28,edge[(i+1)%4]*.28,Vector3(0,0,-3.6),1.)
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=st.commit()
	batch.instance_count=MAX_GRAINS
	var rng:=RandomNumberGenerator.new()
	rng.seed=6044731
	for i in MAX_GRAINS:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	batch.visible_instance_count=0
	draw.multimesh=batch
	draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.shader=STREAM
	draw.material_override=ink
	add_child(draw)

func _point(record:Variant,fallback:Vector3)->Vector3:
	if record is Vector3:return record
	if record is Node3D:return record.global_position
	if record is Dictionary:return record.get("world_pos",record.get("position",fallback))
	return fallback

func update_stream(center:Vector3,core_radius_m:float,shards:Array,ablation_packets:Array,temp_K:float,redshift:float)->void:
	if not is_node_ready():return
	global_position=center
	var positions:=PackedVector3Array()
	for item in shards:positions.append(_point(item,center)-center)
	var grams:=0.
	for packet in ablation_packets:
		positions.append(_point(packet,center)-center)
		grams+=maxf(0.,packet.get("mass_mg",0.)*.001) if packet is Dictionary else 1.
	var count:=mini(MAX_GRAINS,shards.size()*23+ablation_packets.size()*38+ceili(8.*sqrt(grams)))
	if positions.is_empty():count=0
	sources=positions
	if count==0:
		last_stamp=-INF
	elif clock<last_stamp or clock-last_stamp>=INTERVAL:
		# Store world positions at emission. Later movement of a parent or
		# of the core must never teleport particles already in flight.
		var initialize:=not is_finite(last_stamp) or clock<last_stamp or clock-last_stamp>INTERVAL*HISTORY
		anchors.resize(SPOKES*HISTORY)
		head=(head+1)%HISTORY
		var box:=AABB(center,Vector3.ZERO)
		for i in SPOKES:
			var p:=center+positions[i*positions.size()/SPOKES]
			box=box.expand(p)
			var stamp:=Vector4(p.x,p.y,p.z,0.)
			anchors[head*SPOKES+i]=stamp
			if initialize:
				for row in HISTORY:anchors[row*SPOKES+i]=stamp
		if initialize:
			extents.resize(HISTORY)
			extents.fill(box)
		extents[head]=box
		last_stamp=clock
		ink.set_shader_parameter("anchors",anchors)
		ink.set_shader_parameter("latest_row",head)
		ink.set_shader_parameter("stamp_time",last_stamp)
	if count!=active_count:
		active_count=count
		batch.visible_instance_count=count
	var bound:=core_radius_m+1.
	for v in sources:bound=maxf(bound,v.length()+core_radius_m+1.)
	if count>0:
		for box in extents:
			bound=maxf(bound,center.distance_to(box.get_center())+box.size.length()*.5+core_radius_m+1.)
	draw.custom_aabb=AABB(Vector3.ONE*-bound,Vector3.ONE*(2.*bound))
	ink.set_shader_parameter("centre",center)
	ink.set_shader_parameter("radius",maxf(.04,core_radius_m))
	ink.set_shader_parameter("heat",smoothstep(870.,2900.,temp_K))
	ink.set_shader_parameter("redshift",clampf(redshift,0.,1.))
	visible=count>0

func sample(t:float)->void:
	clock=t
	ink.set_shader_parameter("seconds",t)

func _process(dt:float)->void:
	if visible:sample(clock+dt)
