extends Node3D
## Each plane trims and caps the actual convex mesh, including the bevel faces.
const PARENTS=preload("cleavage_library.glb")
const ROCK=preload("fracture_material.gdshader")
var library:Array[Mesh]=[]
var lithologies:Array[String]=[]
var parents_used:=PackedInt32Array()
var fragments:Array[MeshInstance3D]=[]
var velocities:=PackedVector3Array()
var origins:=PackedVector3Array()
var spins:=PackedVector3Array()
var original_scales:=PackedVector3Array()
var cut_planes:Array[Plane]=[]
var clock:=0.
var polished:=ShaderMaterial.new()

func _ready()->void:
	var archive:=PARENTS.instantiate()
	for parent:MeshInstance3D in archive.find_children("*","MeshInstance3D",true,false):
		library.append(parent.mesh)
		lithologies.append(String(parent.name).get_slice("_",0).to_lower())
	archive.free()
	polished.shader=ROCK
	polished.set_shader_parameter("paint",preload("res://art_kit/B_media/rock/textures/slate_brush_stylized.png"))
	polished.set_shader_parameter("relief",preload("res://art_kit/B_media/rock/textures/slate_relief_stylized.png"))
	set_process(false)

func _cut(faces:Array, plane:Plane)->Array:
	var result:=[]
	var boundary:=PackedVector3Array()
	var unique:={}
	for patch:Dictionary in faces:
		var face:PackedVector3Array=patch.points
		var polygon:=PackedVector3Array()
		var a:=face[-1]
		var da:=plane.distance_to(a)
		for b in face:
			var db:=plane.distance_to(b)
			if (da>0.)!=(db>0.):
				var vertex:=a.lerp(b,da/(da-db))
				polygon.append(vertex)
				var key:=Vector3i((vertex*10000.).round())
				if not unique.has(key):
					boundary.append(vertex)
					unique[key]=true
			if db<=0.:polygon.append(b)
			a=b
			da=db
		if polygon.size()>=3:result.append({"points":polygon,"basis":patch.basis})
	if boundary.size()>2:
		var centre:=Vector3.ZERO
		for v in boundary:centre+=v
		centre/=boundary.size()
		var u:=plane.normal.cross(Vector3.UP)
		if u.length_squared()<.001:u=plane.normal.cross(Vector3.RIGHT)
		u=u.normalized()
		var v:=plane.normal.cross(u)
		var cap:=Array(boundary)
		cap.sort_custom(func(a:Vector3,b:Vector3):return atan2(v.dot(a-centre),u.dot(a-centre))>atan2(v.dot(b-centre),u.dot(b-centre)))
		result.append({"points":PackedVector3Array(cap),"basis":[]})
	return result

func configure(event_seed:int,count:int,span_m:float,stress_axis:=Vector3.UP,material_group:="stone",paired:=false)->void:
	if not is_node_ready():return
	for chip in fragments:chip.free()
	fragments.clear()
	cut_planes.clear()
	parents_used.clear()
	origins.clear()
	velocities.clear()
	spins.clear()
	original_scales.clear()
	var rng:=RandomNumberGenerator.new()
	rng.seed=event_seed
	var available:Array[int]=[]
	for i in library.size():
		if material_group=="all" or lithologies[i]==material_group:available.append(i)
	if available.is_empty():return
	var bag:Array[int]=[]
	var parent_id:=0
	var cleavage:=Plane()
	for i in clampi(count,0,48):
		if not paired or i%2==0:
			if bag.is_empty():bag.assign(available)
			parent_id=bag.pop_at(rng.randi_range(0,bag.size()-1))
		parents_used.append(parent_id)
		var mesh:=library[parent_id]
		var triangles:=mesh.get_faces()
		var faces:=[]
		var arrays:=mesh.surface_get_arrays(0)
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var uvs:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		for j in range(0,triangles.size(),3):
			var triangle:=triangles.slice(j,j+3)
			var atlas:=PackedVector2Array()
			var wear:=PackedColorArray()
			for corner in 3:
				var k:=indices[j+corner] if not indices.is_empty() else j+corner
				atlas.append(uvs[k])
				wear.append(colors[k])
			faces.append({"points":triangle,"basis":[triangle,atlas,wear]})
		for cut in 2:
			var n:=Vector3(rng.randf_range(-1,1),rng.randf_range(-.8,.8),rng.randf_range(-1,1)).normalized()
			var bound:=0.
			for p in triangles:bound=maxf(bound,n.dot(p))
			var plane:=Plane(n,bound*rng.randf_range(.28,.65))
			if paired and cut==0:
				if i%2==0:cleavage=Plane(n,bound*rng.randf_range(-.10,.10))
				plane=cleavage if i%2==0 else Plane(-cleavage.normal,-cleavage.d)
			cut_planes.append(plane)
			faces=_cut(faces,plane)
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for patch:Dictionary in faces:
			var poly:PackedVector3Array=patch.points
			for j in range(1,poly.size()-1):
				var n:=(poly[j+1]-poly[0]).cross(poly[j]-poly[0])
				if n.length_squared()<1.e-12:continue
				for p:Vector3 in [poly[0],poly[j],poly[j+1]]:
					var uv:=Vector2(p.x+.3*p.z,p.z+.71*p.y)
					var col:=Color(.08,.45,.62)
					if not patch.basis.is_empty():
						var base:PackedVector3Array=patch.basis[0]
						var w:=Geometry3D.get_triangle_barycentric_coords(p,base[0],base[1],base[2])
						var tex:PackedVector2Array=patch.basis[1]
						var ink:PackedColorArray=patch.basis[2]
						uv=tex[0]*w.x+tex[1]*w.y+tex[2]*w.z
						col=ink[0]*w.x+ink[1]*w.y+ink[2]*w.z
					surface.set_uv(uv)
					surface.set_color(col)
					surface.set_normal(n.normalized())
					surface.add_vertex(p)
		var chip:=MeshInstance3D.new()
		chip.mesh=surface.commit()
		chip.material_override=polished
		chip.set_instance_shader_parameter("lithology",["stone","timber","ice"].find(lithologies[parent_id]))
		for k in 2:
			var plane:=cut_planes[cut_planes.size()-2+k]
			chip.set_instance_shader_parameter("clip_a" if k==0 else "clip_b",Vector4(plane.normal.x,plane.normal.y,plane.normal.z,plane.d))
		add_child(chip)
		fragments.append(chip)
		var a:=TAU*(float(i)+rng.randf()*.6)/maxi(count,1)
		var ray:=Vector3(cos(a),0,sin(a))
		origins.append(ray*span_m*rng.randf_range(.06,.43))
		velocities.append(ray*rng.randf_range(.7,2.4)+Vector3.UP*rng.randf_range(1.25,3.1)+stress_axis.normalized()*.95)
		spins.append(Vector3(rng.randf_range(-2.,2.),rng.randf_range(-3.,3.),rng.randf_range(-2.,2.)))
		chip.scale=Vector3.ONE*span_m*rng.randf_range(.14,.42)
		if paired and i%2==1:chip.scale=original_scales[-1]
		original_scales.append(chip.scale)
	clock=0.
	show()
	set_process(true)
	sample(0.)

func sample(t:float)->void:
	clock=t
	for i in fragments.size():
		var fragment:=fragments[i]
		var p:=origins[i]+velocities[i]*t+Vector3.DOWN*2.9*t*t
		p.y=maxf(fragment.scale.y*.30,p.y)
		fragment.position=p
		fragment.rotation=spins[i]*(.21+minf(t,1.3))

func set_ablation(index:int,remaining_mass_ratio:float,temp_k:float,redshift:float)->void:
	if index<0 or index>=fragments.size():return
	var remaining:=clampf(remaining_mass_ratio,0.,1.)
	var chip:=fragments[index]
	chip.scale=original_scales[index]*maxf(.0001,pow(remaining,1./3.))
	var heat:=smoothstep(870.,2900.,temp_k)*smoothstep(0.,.70,1.-remaining)
	chip.set_instance_shader_parameter("edge_heat",heat*(1.-clampf(redshift,0.,1.)))
	chip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if heat>.0001 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _process(dt:float)->void:
	if is_visible_in_tree() and clock<1.9:sample(clock+dt)
