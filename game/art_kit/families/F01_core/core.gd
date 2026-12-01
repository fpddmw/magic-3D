extends Node3D

const NAMES := ["gather_inward","hover_breathe","compress_saturation","launch_stretch","implode_close","fracture_burst"]
const LAYERS := ["Core","PressureShell","SoftCorona","Lens"]
const PACKS := ["P03","P04","P12","P03+P04","P03+P04/Corona"]
const SKIN = preload("eclipse.gdshader")
const MIST = preload("mist.gdshader")
const BEND = preload("refraction.gdshader")
const FLOW = preload("textures/core_corona_flow.png")
const ASH = preload("textures/core_erosion.png")
const CRACK = preload("textures/fissure_fracture.png")
var pieces: Array[MeshInstance3D] = []
var materials: Array[ShaderMaterial] = []
var clear_core := ShaderMaterial.new()
var limb: MeshInstance3D
var core_surface: ShaderMaterial
var models := []
var source := []
var morph_indices := []
var stage := 1
var phase := 0.
var elapsed := 0.
var duration := 1.0
var pack := 0
var gray := false
var clay := StandardMaterial3D.new()
var optical_gain := 1.0
var absorb_gain := 1.0
var opening_curve: Curve = preload("res://art_kit/curves/C_implosion_snap.tres")
var life := 0.

func _ready() -> void:
	clay.albedo_color = Color(.58,.58,.58)
	clay.roughness = .91
	clay.cull_mode = BaseMaterial3D.CULL_DISABLED
	clear_core.shader = BEND
	clear_core.set_shader_parameter("interior",true)
	for k in LAYERS.size():
		var mesh: MeshInstance3D = $Carrier.find_child(LAYERS[k],true,false)
		assert(mesh and mesh.get_blend_shape_count()==6)
		pieces.append(mesh)
		var indices := PackedInt32Array()
		for key in NAMES:
			var index := mesh.find_blend_shape_by_name(key)
			assert(index>=0)
			indices.append(index)
		morph_indices.append(indices)
		mesh.custom_aabb = AABB(Vector3(-5,-5,-5),Vector3.ONE*10)
		var mat := ShaderMaterial.new()
		mat.shader = [SKIN, SKIN, MIST, BEND][k]
		match k:
			0,1:
				mat.set_shader_parameter("layer",k)
				mat.set_shader_parameter("erosion",ASH)
				mat.set_shader_parameter("fissures",CRACK)
			2:
				mat.set_shader_parameter("fibers",FLOW)
				mat.set_shader_parameter("erosion",ASH)
			3: mat.render_priority = -2
		materials.append(mat)
		models.append(PackedFloat64Array([1,0,0,0,0,0,1,1]))
	set_pack("P03")
	begin(1,.20)

## Optional presentation slot for an external material with retreat, pressure and split inputs.
func set_core_surface(surface: ShaderMaterial) -> void:
	core_surface = surface.duplicate() if surface else null
	if not pieces.is_empty():
		set_pack(PACKS[pack])

func set_pack(id: String) -> void:
	pack = PACKS.find(id)
	assert(pack>=0)
	for k in materials.size():
		if k<3: materials[k].set_shader_parameter("pack",pack)
		var surface := materials[k]
		if k == 0:
			surface = core_surface if core_surface else (clear_core if pack == 1 else surface)
		pieces[k].material_override = clay if gray else surface
		pieces[k].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if k>=2 or surface == clear_core else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	apply_pose()

func set_clay(enabled: bool) -> void:
	gray = enabled
	set_pack(PACKS[pack])


func set_eclipse_presentation(umbra: Color, corona: Color, hdr: float) -> void:
	if not is_instance_valid(limb):
		limb=MeshInstance3D.new()
		var disc:=QuadMesh.new()
		disc.size=Vector2.ONE*3.43
		limb.mesh=disc
		limb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var halo:=ShaderMaterial.new()
		halo.shader=preload("silver_corona.gdshader")
		halo.set_shader_parameter("fibers",FLOW)
		halo.render_priority=-4
		limb.material_override=halo
		add_child(limb)
		var sky_light:=OmniLight3D.new()
		sky_light.light_color=corona
		sky_light.light_energy=1.8
		sky_light.omni_range=4.5
		sky_light.light_volumetric_fog_energy=.18
		limb.add_child(sky_light)
	limb.material_override.set_shader_parameter("silver",corona)
	materials[0].set_shader_parameter("umbra_color", umbra)
	materials[0].set_shader_parameter("corona_color", corona)
	materials[0].set_shader_parameter("corona_hdr", maxf(0.0, hdr))

func begin(next: int, seconds: float) -> void:
	assert(next>=1 and next<=6 and seconds>0)
	stage = next
	duration = seconds
	elapsed = 0.
	source = models.duplicate(true)

func advance(dt: float) -> void:
	if dt <= 0.:
		return
	elapsed = minf(duration,elapsed+dt)
	var t := elapsed/duration
	phase += dt*(1.-.22*models[0][2])
	for k in models.size():
		var target := PackedFloat64Array([0,0,0,0,0,0,0])
		var f := smoothstep(0.,1.,t)
		var opening := opening_curve.sample_baked(t)
		match stage:
			1: f = clampf(opening,0.,1.)
			2:
				target[1] = .47+.40*sin(phase*2.15)
				f = smoothstep(0.,.24,t)
			3:
				target[2] = 1.
				f = smoothstep(.0,.78,t)
			4: target[3] = 1.
			5:
				target[4] = 1.
				f = smoothstep(.19 if k==0 else .0,1. if k==0 else .91,t)
			6:
				target[5] = 1.
				f = smoothstep(.03 if k==1 else .14,.91 if k==1 else 1.,t)
		for j in 6:
			models[k][j] = lerpf(source[k][j],target[j],f)
		var erosion_mix := f
		if stage==1:
			erosion_mix = clampf(f * 7., 0., 1.)
		if stage in [5,6]:
			erosion_mix = smoothstep(.63 if k!=0 else .80,1.,t)
			target[6] = 1.
		models[k][7] = lerpf(source[k][7], 1., f) + (maxf(0.,opening-1.) if stage==1 else 0.)
		models[k][6] = lerpf(source[k][6],target[6],erosion_mix)
	apply_pose()

func apply_pose() -> void:
	if pieces.is_empty():
		return
	for k in pieces.size():
		var mesh := pieces[k]
		var w: PackedFloat64Array = models[k]
		for j in 6:
			mesh.set_blend_shape_value(morph_indices[k][j],w[j])
		mesh.scale = Vector3.ONE*w[7]
		mesh.rotation.y = [.024,.081,.10,0.][k]*phase
		mesh.rotation.z = .038*sin(.62*phase+k)*w[1]
		var enabled: bool = [true, pack==2, pack!=2 and not gray, pack in [1,3,4] and not gray and optical_gain>0.][k]
		mesh.visible = w[6]<.9999 and enabled
		var mat := materials[k]
		mat.set_shader_parameter("retreat",w[6])
		match k:
			0,1:
				mat.set_shader_parameter("pressure",w[2])
				mat.set_shader_parameter("split",w[5])
			2: mat.set_shader_parameter("phase",phase)
			3: mat.set_shader_parameter("distortion",.16*optical_gain)
	if core_surface:
		core_surface.set_shader_parameter("retreat", models[0][6])
		core_surface.set_shader_parameter("pressure", models[0][2])
		core_surface.set_shader_parameter("split", models[0][5])
	clear_core.set_shader_parameter("distortion",-.26*optical_gain)
	clear_core.set_shader_parameter("retreat",models[0][6])
	life = (1.-models[0][6])*(1.-models[0][4])*(1.-models[0][5])
	if is_instance_valid(limb):
		limb.scale=Vector3.ONE*maxf(.001,opening_scale()*(1.-models[0][4]))
		limb.material_override.set_shader_parameter("life",life)
		limb.material_override.set_shader_parameter("clock",phase)
	$Absorption.light_energy = (.74+models[0][2]*.36)*life*absorb_gain if not gray and pack in [0,3,4] else 0.
	$FissureLight.light_energy = (0.55+2.4*models[0][2]+8.*sin(PI*models[0][5]))*life if pack==2 and not gray else 0.

# F01-01 Blender gather_inward contracts the basis radius to 4.5%.
# This readout measures that channel plus the transform overshoot in the opening.
func opening_scale() -> float:
	return (1.-.955*models[0][0])*pieces[0].scale.x
