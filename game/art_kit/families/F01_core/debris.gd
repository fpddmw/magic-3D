extends Node3D

const ENTRAIN = preload("entrain.gdshader")
const EJECTA = preload("ejecta.gdshader")
const GRAIN = preload("grains.gdshader")
var streams: Array[GPUParticles3D] = []
var sprite := QuadMesh.new()
var active := false
var seed_index := 514

func _ready() -> void:
	var material := ShaderMaterial.new()
	material.shader = GRAIN
	material.set_shader_parameter("erosion", preload("textures/core_erosion.png"))
	material.render_priority = 3
	sprite.material = material

func emitter(parent: Node3D, shader: Shader, amount: int, life: float, burst: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.amount = amount
	particles.lifetime = life
	particles.fixed_fps = 60
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-12,-8,-12),Vector3(24,20,24))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.draw_pass_1 = sprite
	particles.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var material := ShaderMaterial.new()
	material.shader = shader
	particles.process_material = material
	particles.one_shot = burst
	particles.explosiveness = 1. if burst else 0.
	particles.use_fixed_seed = true
	seed_index += 113
	particles.seed = seed_index
	parent.add_child(particles)
	return particles

func prepare(config: Dictionary, stones: Array[RigidBody3D], anchor: Vector3) -> void:
	if config.is_empty(): return
	var floor_emitter := emitter(self,ENTRAIN,config.floor_amount,1.48,false)
	floor_emitter.position = Vector3(anchor.x,0.,anchor.z)
	floor_emitter.process_material.set_shader_parameter("from_floor",true)
	streams.append(floor_emitter)
	for body in stones:
		var mesh: Mesh = body.get_child(0).mesh
		var vertices := mesh.get_faces()
		# Two opposing exposed triangles from the actual H01 render surface.
		for side in [-1.,1.]:
			var index := 0
			var best := -INF
			for i in range(0,vertices.size(),3):
				var center: Vector3 = (vertices[i]+vertices[i+1]+vertices[i+2])/3.
				var height: float = center.y + side*.44*center.x
				if height>best:
					best = height
					index = i
			var particles := emitter(body,ENTRAIN,maxi(1,int(config.amount_per_stone/2)),1.13,false)
			var mat: ShaderMaterial = particles.process_material
			mat.set_shader_parameter("triangle_a",vertices[index])
			mat.set_shader_parameter("triangle_b",vertices[index+1])
			mat.set_shader_parameter("triangle_c",vertices[index+2])
			streams.append(particles)
	for particles in streams:
		particles.process_material.set_shader_parameter("hot",config.style=="embers")

func draw_streams(t: float, config: Dictionary, anchor: Vector3) -> void:
	if config.is_empty(): return
	var enabled: bool = t>=config.start and t<config.end
	var remaining := 1.-smoothstep(config.end,config.end+.20,t)
	for particles in streams:
		particles.process_material.set_shader_parameter("nucleus",anchor)
		particles.process_material.set_shader_parameter("drain",remaining)
		if enabled!=active: particles.emitting = enabled
	active = enabled

func burst_at(pos: Vector3, reach: float, hot: bool, wave: bool, count: int) -> void:
	var particles := emitter(self,EJECTA,count,1.05 if wave else .83,true)
	particles.position = pos
	particles.process_material.set_shader_parameter("reach_m",reach)
	particles.process_material.set_shader_parameter("hot",hot)
	particles.process_material.set_shader_parameter("wave",wave)
	particles.finished.connect(particles.queue_free)
	particles.emitting = true
