extends Node3D
## A finite light budget for an arbitrary moving radiant distribution.
## Weighted clusters retain their identity while sources split or converge.
@export var subject := ""
@export_range(1,4) var budget := 3
@export var separation := .35
@export var shadows := true
@export var intensity := 1.21
@export var reach_m := 11.1
@export var warm := Color("#ff5817")
@export var clear := Color("#ff883b")
var _lamps: Array[OmniLight3D] = []
@export_range(.005,.15) var attack_s := .032
@export_range(.01,.25) var decay_s := .089
var _generation := -1
var _step := 0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	for i in budget:
		var lamp := OmniLight3D.new()
		lamp.light_color = warm
		lamp.omni_attenuation = .88
		# Each lamp samples one part of an extended emitter. Let the
		# separation of the samples provide the spread. Enlarging each
		# sample again leaks a luminous ring through thin surfaces.
		lamp.light_size = 0.
		lamp.shadow_enabled = shadows
		lamp.shadow_bias = .028
		lamp.shadow_normal_bias = .5
		lamp.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
		lamp.light_energy = 0.
		lamp.hide()
		add_child(lamp)
		_lamps.append(lamp)


func _expose(lamp: OmniLight3D, target: float, dt: float) -> void:
	# The envelope is optical only. Radius and intensity are derived
	# from the same history, including the interval after a source stops.
	var time := attack_s if target>lamp.light_energy else decay_s
	var level := lerpf(lamp.light_energy,target,1.-exp(-dt/time))
	if level<.0006 and not target:
		lamp.light_energy = 0.
		lamp.hide()
		return
	lamp.light_energy = level
	lamp.omni_range = .68+reach_m*sqrt(level/maxf(.0001,intensity))
	lamp.show()


func read_gas(kind: StringName,packet: Dictionary) -> void:
	if kind!=&"gas_release" or packet.world_id!=subject or packet.world_generation<_generation: return
	if packet.world_generation==_generation and packet.step<=_step: return
	if packet.world_generation!=_generation or packet.step!=_step+1:
		for lamp in _lamps:
			lamp.light_energy = 0.
			lamp.hide()
	_generation = packet.world_generation
	_step = packet.step
	# Greedy farthest-point seeding keeps a distant low-power fire visible.
	var points: PackedFloat32Array = packet.lights.to_float32_array()
	var centres := PackedVector3Array()
	var weights := PackedFloat32Array()
	var powers := PackedFloat32Array()
	var positions := PackedVector3Array()
	var sum := 0.
	for i in range(0,points.size(),4):
		if points[i+3]<.5: continue
		positions.append(Vector3(points[i],points[i+1],points[i+2]))
		powers.append(points[i+3])
		weights.append(points[i+3])
		sum+=points[i+3]
	var available := _lamps.duplicate()
	for k in budget:
		# A fraction of the *whole* fire per voxel switches off
		# secondary lights on a wide front or at higher resolutions.
		var highest := .0 if not k else .08*sum/maxi(1,weights.size())
		var point := -1
		for i in weights.size():
			if weights[i]>highest:
				highest=weights[i]
				point=i
		if point<0: break
		var p := positions[point]
		centres.append(p)
		for i in weights.size():
			var d := p.distance_squared_to(positions[i])
			var grip := smoothstep(separation*separation*.36,separation*separation,d)
			var score := powers[i]*grip*d/(d+2.)
			weights[i]=minf(weights[i],score)
	var energy := PackedFloat32Array()
	var opacity := PackedFloat32Array()
	var n := Vector3i((packet.bounds.size/packet.pitch).round())
	var field: PackedByteArray = packet.field
	energy.resize(centres.size())
	opacity.resize(centres.size())
	var moments := PackedVector3Array()
	moments.resize(centres.size())
	if centres.size():
		for i in positions.size():
			var index := 0
			var near := INF
			for j in centres.size():
				var dist := positions[i].distance_squared_to(centres[j])
				if dist<near:
					index=j
					near=dist
			moments[index]+=positions[i]*powers[i]
			energy[index]+=powers[i]
			var site := Vector3i((positions[i]-packet.bounds.position)/packet.pitch)
			site=site.clamp(Vector3i.ZERO,n-Vector3i.ONE)
			var offset := (site.x+n.x*(site.y+site.z*n.y))*64
			# Soot density at each luminous sample, independent of the
			# number of lights and whether a smoke layer is being drawn.
			opacity[index]+=powers[i]*smoothstep(4.,84.,field.decode_float(offset+20))
		# Compress total radiance once, before dividing among the finite
		# lamps. A split or a budget change must not create more power.
		var exposure := intensity*pow(sum/165000.,.74)
		for i in energy.size():
			if energy[i]<=0.: continue
			var p := moments[i]/energy[i]
			var closest: OmniLight3D
			var near := INF
			var reach := maxf(separation*2.,packet.pitch*3.)
			for item: OmniLight3D in available:
				var dist := p.distance_squared_to(item.position) if item.visible else reach*reach
				if dist<near:
					closest=item
					near=dist
			if not closest: continue
			# When a cluster crosses a gap do not sweep light across
			# that dark gap or wait for an old lamp to go fully black.
			if near>reach*reach:
				closest.light_energy = 0.
				closest.hide()
			available.erase(closest)
			var follow := 1.-exp(-packet.dt*42.) if closest.visible else 1.
			closest.position = closest.position.lerp(p,follow)
			closest.light_color = closest.light_color.lerp(clear.lerp(warm,opacity[i]/energy[i]),follow)
			_expose(closest,minf(6.*intensity,exposure*energy[i]/sum),packet.dt)
	for item: OmniLight3D in available:
		_expose(item,0.,packet.dt)
