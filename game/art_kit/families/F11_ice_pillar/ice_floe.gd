extends RefCounted
## Connected waterline silhouette with closed, interlocking plates and frosted bevels.
const REFERENCE_EXTENT := Vector3(3.0, 0.40, 10.0)
static var _unit: ArrayMesh
static var bake_count := 0


static func warmup() -> ArrayMesh:
	if _unit == null:
		_unit = _bake()
		bake_count += 1
	return _unit


static func _bake() -> ArrayMesh:
	var extent := REFERENCE_EXTENT
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new()
	rng.seed=30841
	const COLS:=5
	const ROWS:=3
	var nodes:=PackedVector2Array()
	for j in ROWS+1:
		for i in COLS+1:
			var dx:=rng.randf_range(-.24,.24) if i>0 and i<COLS else 0.
			var dz:=rng.randf_range(-.24,.24) if j>0 and j<ROWS else 0.
			nodes.append(Vector2(((i+dx)/COLS-.5)*extent.x, ((j+dz)/ROWS-.5)*extent.z))
	for j in ROWS:
		for i in COLS:
			var n:=j*(COLS+1)+i
			var corners:=[nodes[n],nodes[n+1],nodes[n+COLS+2],nodes[n+COLS+1]]
			var c:Vector2=(corners[0]+corners[1]+corners[2]+corners[3])*.25
			var rings:=[PackedVector3Array(),PackedVector3Array(),PackedVector3Array()]
			var z:=rng.randf_range(-.008,.015)
			for k in 4:
				var corner:Vector2=corners[k]
				for neighbor: int in [(k+3)%4,(k+1)%4]:
					var p:=corner.lerp(corners[neighbor],rng.randf_range(.033,.085))
					for layer in 3:
						var point:=p.lerp(c,[.048,.003,.055][layer])
						var height:float=[-extent.y,.003,.042+z][layer]
						rings[layer].append(Vector3(point.x,height,point.y))
			var crown:=Vector3(c.x,z+.049,c.y)
			# Small shore crystals cleave along the face of the ice, below the ankle.
			if (j==0 or j==ROWS-1) and (i+j)%3==0:
				var origin:Vector3=rings[2][2].lerp(crown,.41)
				for q in 3:
					var axis:=Vector3(cos(i*1.3+q*.55),0.,sin(i*1.3+q*.55))
					var cross_axis:=axis.cross(Vector3.UP)
					var heel:=origin+axis*(q*.053)
					var tip:=heel+axis*(.17+.04*q)+Vector3.UP*(.056+.012*q)
					var ridge:=heel+Vector3.UP*.04
					for sign_w:float in [-1.,1.]:
						var lip:=heel+cross_axis*.044*sign_w
						if sign_w<0: _face(st,lip,ridge,tip,.88)
						else: _face(st,tip,ridge,lip,.73)
			for k in 8:
				var h:=(k+1)%8
				_face(st,crown,rings[2][k],rings[2][h],.12)
				_face(st,Vector3(c.x,-extent.y,c.y),rings[0][h],rings[0][k],.05)
				for m in 2:
					_face(st,rings[m][k],rings[m][h],rings[m+1][k],.38+.56*m)
					_face(st,rings[m][h],rings[m+1][h],rings[m+1][k],.38+.56*m)
	st.generate_tangents()
	st.index()
	var base:=st.commit_to_arrays()
	# The fracture lattice stays fixed in the pool. Its perimeter is cut by
	# successive paid extents. Interior facets keep their original dimensions.
	var result:=ArrayMesh.new()
	result.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var stages:Array[Array]=[]
	var positions:PackedVector3Array=base[Mesh.ARRAY_VERTEX]
	for k in 8:
		var f:=k/8.
		result.add_blend_shape("waterline_%d"%k)
		var cut:=positions.duplicate()
		for n in positions.size():
			var p := positions[n] * extent
			var half_size:=Vector2(extent.x,extent.z)*maxf(.0001,f)*.5
			var dx:=minf(half_size.x*.27,(1.-f)*.13*(1.+sin(p.z*6.5+p.x*.57)))
			var dz:=minf(half_size.y*.27,(1.-f)*.074*(1.+sin(p.x*5.3-p.z*.81)))
			var x:=clampf(p.x,-half_size.x+dx,half_size.x-dx)
			var z:=clampf(p.z,-half_size.y+dz,half_size.y-dz)
			var clipped:=Vector2(x-p.x,z-p.z).length()
			cut[n] = Vector3(x, p.y * f * (1.0 - smoothstep(.01, .13, clipped)), z) / extent
		var shape:=[]
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX]=cut
		shape[Mesh.ARRAY_NORMAL]=base[Mesh.ARRAY_NORMAL]
		shape[Mesh.ARRAY_TANGENT]=base[Mesh.ARRAY_TANGENT]
		stages.append(shape)
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base,stages)
	return result

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,frost:float)->void:
	var normal := ((c-a) / REFERENCE_EXTENT).cross((b-a) / REFERENCE_EXTENT).normalized()
	for p:Vector3 in [a,b,c]:
		st.set_color(Color(frost,0.,0.))
		st.set_normal(normal)
		st.set_uv(Vector2(p.x+.3*p.y,p.z+.52*p.y))
		st.add_vertex(p / REFERENCE_EXTENT)
