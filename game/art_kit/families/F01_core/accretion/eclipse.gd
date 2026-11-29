extends "res://art_kit/families/F01_core/core.gd"

const VOID = preload("umbra.gdshader")
const INFLOW = preload("inflow.gdshader")
var stream_materials: Array[ShaderMaterial] = []

func _ready() -> void:
    super()
    materials[0].shader = VOID
    materials[0].set_shader_parameter("erosion", ASH)
    for i in 3:
        var mat := ShaderMaterial.new()
        mat.shader = INFLOW
        mat.set_shader_parameter("kind", i)
        mat.set_shader_parameter("fibers", FLOW)
        mat.set_shader_parameter("erosion", ASH)
        mat.render_priority = [0, 2, 1][i]
        stream_materials.append(mat)
    materials[2] = stream_materials[2]
    $Streams/Mantles.material_override = stream_materials[0]
    $Streams/Crossing.material_override = stream_materials[1]
    for mesh in [$Streams/Mantles, $Streams/Crossing]:
        mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    set_pack("P03+P04")

func apply_pose() -> void:
    super()
    if stream_materials.is_empty(): return
    var shape: PackedFloat64Array = models[0]
    var shell: PackedFloat64Array = models[2]
    var growth := 1.-shell[0]
    var fold := shell[4]
    var closing := smoothstep(.03,.98,fold)
    var radius := (.20+.80*growth)*(1.-.105*shape[2])*(1.-.98*closing)
    $Streams.scale = Vector3.ONE*maxf(.002,radius)
    $Streams.rotation.z = .42*closing
    $Streams.visible = (1.-shell[6])>.001
    pieces[2].rotation.y = .055*phase
    materials[0].set_shader_parameter("phase", phase)
    materials[3].set_shader_parameter("distortion", .77*optical_gain*smoothstep(.50,.96,growth))
    for mat in stream_materials:
        mat.set_shader_parameter("phase", phase+1.8*closing)
        mat.set_shader_parameter("develop", smoothstep(.22,.80,growth)*(1.-shell[6]))
    # The original thin filigree settles against the rim after the void has opened.
    stream_materials[2].set_shader_parameter("develop",
        .52*smoothstep(.87,1.,growth)*(1.-closing)*(1.-shell[6]))
