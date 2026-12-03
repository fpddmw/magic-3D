extends Node3D
const PUNCTURE=preload("../structural_tear_puncture/StructuralTearPuncture.tscn")
const SECTION=preload("fractured_face.gdshader")
const INCLUDE='#include "res://art_kit/atoms_v0_4/irregular_fracture_cavity/receiver.gdshaderinc"'
const BANK:=&"_v04_cavity_receivers"
@export var emit_tear_debris := true
var ring:=PackedVector2Array()
var sockets:Array[MeshInstance3D]=[]
var saved:Dictionary={}
var wall:=MeshInstance3D.new()
var local_cut
var depth_m:=0.

func _ready()->void:
	add_child(wall)
	local_cut=PUNCTURE.instantiate()
	add_child(local_cut)

func bind_receiver(surface:MeshInstance3D)->void:
	restore()
	if surface:sockets.append(surface)
	local_cut.bind_receiver(surface)

func bind_surfaces(surfaces:Array)->void:
	restore()
	sockets.assign(surfaces)

func restore()->void:
	for mesh in saved:
		if not is_instance_valid(mesh) or not mesh.has_meta(BANK):continue
		var bank:Dictionary=mesh.get_meta(BANK)
		bank.cuts.erase(get_instance_id())
		if bank.cuts.is_empty():
			if mesh.material_override==bank.skin:mesh.material_override=bank.original
			mesh.remove_meta(BANK)
		else:_upload(bank)
	saved.clear()
	sockets.clear()
	if local_cut:local_cut.bind_receiver(null)
	wall.hide()

# Shards and floor sectors often share a shader. Keep per-host cut uniforms
# on separate materials while reusing the same compiled program.
static func receiver_variant(base: Shader) -> Shader:
	const CACHE := &"_v04_fracture_variant"
	var src := base.code
	if base.has_meta(CACHE):
		var prior: Array = base.get_meta(CACHE)
		if prior[0] == src: return prior[1]
	var sign := "void fragment()"
	if not src.contains(sign): return null
	var start := src.find("{", src.find(sign))
	var names: Array[StringName] = []
	for uniform in base.get_shader_uniform_list():
		names.append(uniform.name)
	var variant := Shader.new()
	variant.set_meta(&"_receiver_parameters", names)
	variant.code = src.insert(start + 1, "\nif(in_socket(inverse(MODEL_MATRIX)*INV_VIEW_MATRIX*vec4(VERTEX,1.))){discard;}\n").replace(sign, INCLUDE + "\n" + sign)
	base.set_meta(CACHE, [src, variant])
	return variant


func _open_surface(mesh:MeshInstance3D,radii:Vector2)->void:
	var bank:Dictionary=mesh.get_meta(BANK) if mesh.has_meta(BANK) else {}
	if bank.is_empty():
		var source:=mesh.get_active_material(0) as ShaderMaterial
		if not source:return
		var variant := receiver_variant(source.shader)
		if not variant: return
		# Install the cut shader once. Each receiver retains its live parameter
		# values and independent cut uniforms, including texture overrides.
		var skin := ShaderMaterial.new()
		skin.shader = variant
		skin.render_priority = source.render_priority
		skin.next_pass = source.next_pass
		for parameter: StringName in variant.get_meta(&"_receiver_parameters"):
			var value: Variant = source.get_shader_parameter(parameter)
			if value != null: skin.set_shader_parameter(parameter, value)
		bank={"skin":skin,"original":mesh.material_override,"cuts":{}}
		mesh.set_meta(BANK,bank)
		mesh.material_override=skin
	if bank.cuts.size()>=8:return
	bank.cuts[get_instance_id()]=[global_transform.affine_inverse()*mesh.global_transform,radii,ring.duplicate()]
	saved[mesh]=true
	_upload(bank)

func _upload(bank:Dictionary)->void:
	var rows:=PackedVector4Array()
	var points:=PackedVector2Array()
	var bounds:=PackedVector4Array()
	for cut:Array in bank.cuts.values():
		var local:Transform3D=cut[0]
		var radii:Vector2=cut[1]
		for i in 3:
			rows.append(Vector4(local.basis.x[i],local.basis.y[i],local.basis.z[i],local.origin[i]))
		bounds.append(Vector4(radii.x,radii.y,maxf(radii.x,radii.y)*1.36,0.))
		points.append_array(cut[2])
	rows.resize(24)
	points.resize(256)
	bounds.resize(8)
	bank.skin.set_shader_parameter("socket_count",bank.cuts.size())
	bank.skin.set_shader_parameter("socket_rows",rows)
	bank.skin.set_shader_parameter("socket_bounds",bounds)
	bank.skin.set_shader_parameter("cavity_points",points)

func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	var n:=(c-a).cross(b-a).normalized()
	var tangent:=n.cross(Vector3.UP)
	if tangent.length_squared()<.001:tangent=Vector3.RIGHT
	tangent=tangent.normalized()
	for p:Vector3 in [a,b,c]:
		st.set_normal(n)
		st.set_tangent(Plane(tangent,1.))
		st.set_color(Color(clampf(1.+p.y/depth_m,0.,1.),0,0))
		st.set_uv(Vector2(p.x+.24*p.z,p.z+1.7*p.y))
		st.add_vertex(p)

func _receivers_at(point:Vector3,pad:float)->Array[MeshInstance3D]:
	# Some imported floors keep render meshes beside the collision body.
	# Find the visible material at the strike even without an explicit binding.
	var result:Array[MeshInstance3D]=[]
	for surface:MeshInstance3D in get_viewport().find_children("*","MeshInstance3D",true,false):
		if surface.get_world_3d()!=get_world_3d() or is_ancestor_of(surface) or not surface.is_visible_in_tree() or not surface.mesh:continue
		var bounds:AABB=surface.global_transform*surface.get_aabb()
		if not bounds.grow(pad).has_point(point) or not surface.get_active_material(0) is ShaderMaterial:continue
		var path_str:=String(surface.get_path())
		if path_str.contains("CompressedMatterCore") or path_str.contains("OpticalFieldLens") or path_str.contains("EnergyReleaseShock"):continue
		result.append(surface)
	return result

func trigger_tear(world_pos:Vector3,size_m:Vector3,tier:String,stress_axis:=Vector3.UP,seed:=1)->void:
	var hosts:=sockets.duplicate() if not sockets.is_empty() else _receivers_at(world_pos,.035)
	restore()
	sockets.assign(hosts)
	global_position=world_pos
	var projected:=Vector2(stress_axis.x,stress_axis.z)
	rotation.y=-projected.angle() if projected.length_squared()>.001 else 0.
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed
	var timber:=tier=="timber_light"
	var radii:=Vector2(maxf(.14,size_m.x*.51),maxf(.14,size_m.z*.50))
	depth_m=maxf(.22,minf(.77,size_m.y*.70+radii.y*.23))
	ring.clear()
	var rims:Array[PackedVector3Array]=[]
	for layer in 4:rims.append(PackedVector3Array())
	var seed_angle:=rng.randf()*TAU
	for i in 32:
		var a:=TAU*i/32.
		var rough:=.85+.12*sin(3.*a+seed_angle)+.07*cos(7.*a-seed_angle)+rng.randf_range(-.17,.15)
		var v:=Vector2.from_angle(a)*radii*rough
		ring.append(v)
		var ridge:=rng.randf_range(.005,.048)
		if timber:ridge*=4.8
		rims[0].append(Vector3(v.x*1.035,ridge,v.y*1.035))
		rims[1].append(Vector3(v.x*.98,-depth_m*rng.randf_range(.16,.43),v.y*.98))
		rims[2].append(Vector3(v.x*.75+.024,-depth_m*rng.randf_range(.55,.90),v.y*.78))
		rims[3].append(Vector3(v.x*.65,-depth_m*rng.randf_range(.91,1.02),v.y*.62))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var j:=(i+1)%32
		for k in 3:
			_face(st,rims[k][i],rims[k+1][j],rims[k][j])
			_face(st,rims[k][i],rims[k+1][i],rims[k+1][j])
		if timber and i%2==0:
			var tip:=rims[0][i]+Vector3(.14,rng.randf_range(.07,.29),.01)
			_face(st,rims[0][i],tip,rims[0][j])
	# Triangulate a splintered sediment bed. Interior chips have independent
	# facets and do not converge on a single central vertex.
	var bed:=rims[3].duplicate()
	var shape:=PackedVector2Array()
	for v in bed:shape.append(Vector2(v.x,v.z))
	var contour:=shape.duplicate()
	for i in 44:
		var pt:=Vector2(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))*radii*.73
		if Geometry2D.is_point_in_polygon(pt,contour):
			shape.append(pt)
			bed.append(Vector3(pt.x,-depth_m*rng.randf_range(.79,1.04),pt.y))
	var elements:=Geometry2D.triangulate_delaunay(shape)
	for j in range(0,elements.size(),3):
		var a:=elements[j]
		var b:=elements[j+1]
		var c:=elements[j+2]
		if Geometry2D.is_point_in_polygon((shape[a]+shape[b]+shape[c])/3.,contour):
			_face(st,bed[a],bed[b],bed[c])
	for j in range(32,bed.size()):
		var origin:=bed[j]
		var span:=rng.randf_range(.087,.21)
		var crown:=origin+Vector3(.22,.66,.14)*span
		var left:=origin+Vector3(-.94,0,.2)*span
		var right:=origin+Vector3(.71,-.1,.51)*span
		var back:=origin+Vector3(.14,.09,-.92)*span
		_face(st,crown,left,back)
		_face(st,crown,right,left)
		_face(st,crown,back,right)
	wall.mesh=st.commit()
	var ink:=ShaderMaterial.new()
	ink.shader=SECTION
	ink.set_shader_parameter("paint",preload("res://art_kit/media/rock/textures/slate_brush_stylized.png"))
	ink.set_shader_parameter("relief",preload("res://art_kit/media/rock/textures/slate_relief_stylized.png"))
	ink.set_shader_parameter("timber",float(timber))
	ink.set_shader_parameter("ice",float(tier in ["ice","ice_sheet"]))
	wall.material_override=ink
	wall.show()
	for host in sockets:_open_surface(host,radii)
	if emit_tear_debris:
		local_cut.trigger_tear(world_pos,size_m,tier)
		local_cut.mark.hide()
	show()

func trigger_puncture(hit_pos:Vector3,normal:Vector3,hole_radius_m:float,family_color:Color)->void:
	if not is_instance_valid(local_cut.receiver):
		var candidates:=_receivers_at(hit_pos,.10)
		if not candidates.is_empty():local_cut.bind_receiver(candidates[0])
	local_cut.trigger_puncture(hit_pos,normal,hole_radius_m,family_color)

func _exit_tree()->void:restore()
