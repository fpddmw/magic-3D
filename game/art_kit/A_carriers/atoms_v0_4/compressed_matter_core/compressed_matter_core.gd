extends Node3D
const BASALT=preload("basalt.glb")
const ROCK=preload("mineral.gdshader")
const STREAM=preload("stream.gdshader")
const GRAIN=preload("res://art_kit/B_media/rock/textures/slate_brush_stylized.png")
const RELIEF=preload("res://art_kit/B_media/rock/textures/slate_relief_stylized.png")
const ATLAS=preload("res://art_kit/B_media/fluid_textures/fluid_ribbon_8x8.png")
var state: Dictionary={}
const S14=preload("res://art_kit/E_director/environment/S14.gd")
static var muffling:Dictionary={}
static var air_filter:AudioEffectLowPassFilter


static func clear_static_caches() -> void:
	air_filter = null
	muffling.clear()
var compaction_progress:=0.
var melt_nucleation:=0.
var degenerate_crush:=0.
var redshift_quench:=0.
var horizon_closure:=0.
var compression_radius:=0.
var heartbeat:=1.
var shadow_cold:=false
var draws:Array[MeshInstance3D]=[]
var temperature:=293.15
var clock:=0.
var plates: Array[MeshInstance3D]=[]
var rest:=PackedVector3Array()
var chips: Array[MeshInstance3D]=[]
var chip_heat:=0.
var pending_shards:=0
var body:Node3D
var crust:=ShaderMaterial.new()
var inner:=ShaderMaterial.new()
var silk:=ShaderMaterial.new()
@onready var light:OmniLight3D=$Radiation
@onready var flow:MeshInstance3D=$Flows

func _ready()->void:
	body=BASALT.instantiate()
	add_child(body)
	crust.shader=ROCK
	crust.set_shader_parameter("paint",GRAIN)
	crust.set_shader_parameter("relief",RELIEF)
	crust.set_shader_parameter("cleavage_field",preload("cleavage_field.png"))
	inner=crust.duplicate()
	inner.set_shader_parameter("mantle",true)
	for p:MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		var shell:=String(p.name).begins_with("Plate")
		p.material_override=crust if shell else inner
		draws.append(p)
		p.set_instance_shader_parameter("rock_origin",p.position)
		if shell:
			plates.append(p)
			rest.append(p.position)
	silk.shader=STREAM
	silk.set_shader_parameter("atlas",ATLAS)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		for j in 54:
			for corner: Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
				st.set_uv(Vector2((j+corner.x)/54.,corner.y))
				st.set_uv2(Vector2(i,0))
				st.add_vertex(Vector3(j*.01,corner.y,.02*i))
	flow.mesh=st.commit()
	flow.custom_aabb=AABB(Vector3.ONE*-3.,Vector3.ONE*6.)
	flow.material_override=silk
	set_compression_state(state)
	if pending_shards>0:add_orbit_shards(pending_shards,temperature)

func set_compression_state(value:Dictionary)->void:
	state=value.duplicate()
	compaction_progress = clampf(value.get("compaction_progress",0.),0.,1.)
	melt_nucleation = clampf(value.get("melt_nucleation",0.),0.,1.)
	degenerate_crush = clampf(value.get("degenerate_crush",0.),0.,1.)
	redshift_quench = clampf(value.get("redshift_quench",0.),0.,1.)
	horizon_closure = clampf(value.get("horizon_closure",0.),0.,1.)
	temperature = maxf(0.,value.get("temperature_K",293.15))
	compression_radius = maxf(0.,value.get("radius_m",0.))
	if not body:return
	visible = compaction_progress>0. and horizon_closure<1.
	body.visible = visible
	var transmission := (1.-redshift_quench)*(1.-horizon_closure)
	flow.visible = visible and melt_nucleation>.42 and transmission>.001
	var watts:=maxf(0.,value.get("radiative_power_W",0.))
	shadow_cold = visible and watts<=0. and melt_nucleation<.001 and degenerate_crush<=0.
	for part in draws:
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_cold else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m in [crust,inner,silk]:
		for key in ["melt_nucleation","degenerate_crush","redshift_quench","horizon_closure","temperature"]:
			m.set_shader_parameter(key,get(key))
	var ion:=smoothstep(.53,.99,degenerate_crush)
	var hue:=Color("#ff6e38").lerp(Color("#ffd99a"),smoothstep(1250.,3200.,temperature))
	hue=hue.lerp(Color("#8ac9ff"),ion).lerp(Color("#f8eee1"),smoothstep(.0,.36,redshift_quench))
	hue=hue.lerp(Color("#e28a44"),smoothstep(.32,.69,redshift_quench)).lerp(Color("#65203c"),smoothstep(.63,.96,redshift_quench))
	light.light_color=hue
	# Offset the square root at zero so an infinitesimal flux has a finite slope.
	var radiance:=sqrt(watts+225.)-15.
	light.light_energy=15.2*(1.-exp(-radiance/76.))*melt_nucleation*transmission
	light.omni_range=clampf(3.+sqrt(watts)*.037,3.,11.)
	light.visible=light.light_energy>0.
	if is_inside_tree():_environment_quench(redshift_quench*compaction_progress)
	for chip in chips:chip.visible=visible
	_pose()

func add_orbit_shards(bodies_or_count:int,temp_k:float)->void:
	pending_shards=clampi(bodies_or_count,0,42)
	chip_heat=clampf((temp_k-1350.)/4600.,0.,1.)
	if chips.size()==pending_shards:return
	for chip in chips:chip.queue_free()
	chips.clear()
	if plates.is_empty():return
	for i in clampi(bodies_or_count,0,42):
		var chip:=MeshInstance3D.new()
		chip.mesh=plates[i%plates.size()].mesh
		chip.material_override=crust
		chip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chips.append(chip)
		add_child(chip)
		chip.visible=visible
	_pose()

func _process(dt:float)->void:
	if not visible:return
	clock+=dt
	_pose()

func _pose()->void:
	if not body:return
	for m in [crust,inner,silk]:m.set_shader_parameter("seconds",clock)
	var beat_t:=clampf((degenerate_crush-.15)/.70,0.,1.)
	var envelope:=sin(PI*beat_t)
	var wave:=sin(TAU*(1.35*beat_t+1.25*beat_t*beat_t))
	var recoil:=envelope*smoothstep(.10,.96,-wave)
	heartbeat=1.+.215*envelope*wave
	for mat in [crust,inner]:mat.set_shader_parameter("ion_flash",recoil)
	var r:=compression_radius*heartbeat*(1.-.78*redshift_quench)*(1.-horizon_closure)
	body.scale=Vector3.ONE*maxf(.00001,r*pow(compaction_progress,.333))
	body.rotation.y=clock*.16
	flow.scale=Vector3.ONE*maxf(.00001,r)
	for i in plates.size():
		var dissolved:=.25*smoothstep(.69,1.,melt_nucleation)
		var loss:=dissolved+(1.-dissolved)*smoothstep(.29,.99,degenerate_crush)
		var scatter:=.27*loss*(1.-loss)*sin(i*2.1+beat_t*6.)
		plates[i].position=rest[i]*(1.+.052*melt_nucleation+.33*loss+scatter)
		plates[i].scale=Vector3.ONE*(1.-.985*loss)
		plates[i].rotation=Vector3(.37,-.18,.51)*loss*sin(float(i)+.6)
	for i in chips.size():
		var a:=i*2.39996+clock*(.8+.6*chip_heat)
		chips[i].position=Vector3(cos(a),.44*sin(1.7*a+i)+.17*recoil,sin(a))*r*(1.38+.28*sin(i*4.1)+recoil*.83)
		chips[i].scale=Vector3.ONE*r*(.095+.075*absf(sin(i*2.1)))
		chips[i].rotation=Vector3(a*.5,a,.3*i)

func _environment_quench(amount:float)->void:
	var owner_id:=get_instance_id()
	S14.set_duck(owner_id,-11.*amount)
	if amount<=0. and not muffling.has(owner_id):return
	var bus:=S14.bus_index()
	if amount>0.:muffling[owner_id]=amount
	else:muffling.erase(owner_id)
	if muffling.is_empty():
		for slot in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus,slot)==air_filter:
				AudioServer.remove_bus_effect(bus,slot)
				break
		air_filter=null
	else:
		if not air_filter:
			air_filter=AudioEffectLowPassFilter.new()
			AudioServer.add_bus_effect(bus,air_filter)
		var deepest:float=muffling.values().max()
		air_filter.cutoff_hz=20000.*pow(530./20000.,deepest)

func _exit_tree()->void:
	_environment_quench(0.)
