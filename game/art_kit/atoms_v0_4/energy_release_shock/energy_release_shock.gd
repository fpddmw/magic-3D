extends Node3D
const Cloud=preload("ejecta.gd")
const Mark=preload("mark.gd")
const Lens=preload("../optical_field_lens/OpticalFieldLens.tscn")
const S14=preload("res://art_kit/environment/S14.gd")
const SOUNDS=[preload("res://art_kit/media/rock/audio/rock_impact.wav"),preload("res://art_kit/media/pressure/pressure_release.wav"),preload("res://art_kit/effects/X01_X02_inflow_birth/sub.wav")]
var mode:=-1
var energy:=0.
var radius:=0.
var age:=-1.
var delay:=0.
var duck_db:=0.
var ground_y:=0.
var fired:=false
var cloud:=Cloud.new()
var mark:=Mark.new()
var lens=Lens.instantiate()
var lamp:=OmniLight3D.new()
var sound:=AudioStreamPlayer3D.new()

func _ready()->void:
	for n in [cloud,mark,lens,lamp,sound]:add_child(n)
	lamp.shadow_enabled=false
	lamp.light_energy=0.
	cloud.hide()
	mark.hide()
	sound.max_distance=32.
	set_process(false)

func trigger_release(bill:Dictionary)->void:
	if not is_node_ready():
		ready.connect(trigger_release.bind(bill.duplicate()),CONNECT_ONE_SHOT)
		return
	mode=["cold_impact","molten_burst","horizon_collapse"].find(String(bill.get("mode","")))
	S14.set_duck(get_instance_id(),0.)
	sound.stop()
	if mode<0:
		hide()
		set_process(false)
		return
	show()
	var work:=maxf(0.,bill.get(["kinetic_J","thermal_J","curvature_J"][mode],0.))
	energy=clampf(log(1.+work/1200.)/5.3,0.,1.65)
	radius=maxf(0.,bill.get("radius_m",0.))
	ground_y=float(bill.get("ground_y",global_position.y))
	var ground:=Vector3(global_position.x,ground_y,global_position.z)
	cloud.global_position=ground
	cloud.grain_scale=Vector3(2.1,1.4,1.8) if mode==0 else Vector3.ONE
	cloud.configure(mode,radius,energy,maxf(0.,global_position.y-ground_y),Color("#aaa1cb") if mode==2 else Color("#ff9849"))
	mark.global_position=ground+Vector3.UP*.014
	mark.configure(Vector2.ONE*radius*(1.19 if mode==1 else .88),1 if mode==1 else 3)
	sound.stream=SOUNDS[mode]
	sound.volume_db=linear_to_db(clampf(energy*.73,.001,1.))
	delay=[.115,.16,.27][mode]
	lamp.omni_range=maxf(1.,radius*2.)
	lamp.light_color=Color("#ffc57c") if mode==1 else Color("#b4b0d8")
	fired=false
	age=0.
	set_process(true)
	sample(0.)

func sample(t:float)->void:
	if mode<0:return
	age=maxf(0.,t)
	var s:=age-delay
	duck_db=-18.*minf(1.,energy)*(1.-smoothstep(.27,.67,age)) if mode==2 else 0.
	S14.set_duck(get_instance_id(),duck_db)
	lamp.light_negative=false
	if mode==2:
		lamp.light_energy=0.
	elif mode==1:
		lamp.light_energy=energy*(6.*smoothstep(0.,delay,age)+14.*exp(-7.*maxf(0.,s))*(1. if s>=0. else 0.))*(1.-smoothstep(.11,1.08,s))
	else:lamp.light_energy=0.
	if mode==2 and age<.22:
		lens.set_wave_state(radius*.55*(1.-smoothstep(0.,.22,age)),radius*.83,-1.1*energy,1.35*energy*smoothstep(0.,.15,age))
	elif mode!=0 and s>=0. and s<1.12:
		lens.set_wave_state(radius*(1.-exp(-3.6*s)),radius*1.18,energy*(1.-smoothstep(.64,1.12,s)))
	else:lens.set_field_state(0.,0.,0.,0.)
	cloud.sample(s)
	mark.visible=s>=.0 and energy>0.
	if mark.material_override:mark.material_override.set_shader_parameter("opacity",smoothstep(0.,.18,s)*minf(1.,energy))
	if s>=0. and not fired:
		fired=true
		if energy>.0 and DisplayServer.get_name()!="headless":sound.play()
	if s>=1.9:set_process(false)

func _process(dt:float)->void:sample(age+dt)

func _exit_tree()->void:S14.set_duck(get_instance_id(),0.)
