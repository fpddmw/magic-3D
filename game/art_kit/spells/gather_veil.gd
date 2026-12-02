extends MeshInstance3D
## Open, twisted sheets sampled along the local axis between the ritual and its focus.
const INK = preload("curtain.gdshader")
var chord: Vector3
var transverse: Vector3
var start_phase: float
var reach: float
var hand: float

func spine(t: float) -> Vector3:
	var angle := start_phase + hand*(2.18*t + .37*sin(PI*1.65*t))
	var radius := reach*pow(1.0-t,.84)*(.91+.15*sin(PI*t))
	var bend:=cos(start_phase+.32)*1.39*sin(t*PI)
	return chord*t+transverse*bend + (transverse*cos(angle)+Vector3.UP.cross(transverse)*sin(angle))*radius + Vector3.UP*(.52*sin(t*PI))

func build(span: Vector3, radius: float, angle: float, handedness: float, dye: Color, silver: Color, atlas: Texture2D) -> void:
	chord=span
	var planar_span := chord.slide(Vector3.UP)
	transverse = Vector3.RIGHT if planar_span.length_squared() < 0.000001 \
		else planar_span.cross(Vector3.UP).normalized()
	start_phase=angle
	reach=radius
	hand=handedness
	var strip:=SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS:=48
	const FOLDS:=5
	for i in STEPS+1:
		var t:=float(i)/STEPS
		var tangent:=(spine(minf(1.,t+.008))-spine(maxf(0.,t-.008))).normalized()
		var across:=transverse.slide(tangent)
		if across.length_squared() < 0.000001:
			across = Vector3.UP.cross(transverse).slide(tangent)
		across = across.normalized().rotated(tangent, .45*sin(t*TAU+angle))
		var normal:=tangent.cross(across).normalized()
		var width:=(.08+.87*pow(1.-t,.60))*(.68+.32*sin(t*PI)+.12*sin(t*8.+angle))
		for j in FOLDS+1:
			var v:=float(j)/FOLDS
			strip.set_uv(Vector2(t,v))
			strip.set_normal(normal)
			strip.add_vertex(spine(t)+across*((2.*v-1.)*width)+normal*(sin(v*PI*2.2+t*6.+angle)*width*.23))
		if i==STEPS: continue
		for j in FOLDS:
			var k:=i*(FOLDS+1)+j
			for index in [k,k+1,k+FOLDS+1,k+1,k+FOLDS+2,k+FOLDS+1]: strip.add_index(index)
	mesh=strip.commit()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint:=ShaderMaterial.new()
	paint.shader=INK
	paint.set_shader_parameter("density_atlas",atlas)
	paint.set_shader_parameter("dye",dye)
	paint.set_shader_parameter("selvage",silver)
	paint.set_shader_parameter("phase_offset",angle)
	paint.set_shader_parameter("motion_signature",0)
	material_override=paint
