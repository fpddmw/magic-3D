extends RefCounted
## Secondary motion on a *copy* of the imported Skin. Rest clips retain their
## original joints and indices. Each band adds a common world-space displacement
## to its source joints, blended continuously down the paper panel.
var enabled := true
var correctives := true
var pose_layers: Array[Dictionary] = []
var raw := false
var surfaces := {}
var items_with_sole: Dictionary = {}
var floor_contacts: Array[Dictionary] = []
var contacts := true
var wind := Vector3.ZERO
var groups: Array[Dictionary] = []
var items := {}
var obstacles: Array = []
var previous_time := -1.0
var last_take := ""
var previous_place := false
var contact_count := 0

# An ankle-length panel needs a front and a trailing edge. Parameterize on
# the actual fitting pose rather than the armature's inclined rest axes.
const SECTORS := 12

func _fit_basis(rows: Array) -> Transform3D:
	var mat := Basis(Vector3(rows[0][0],rows[0][1],rows[0][2]),
		Vector3(rows[1][0],rows[1][1],rows[1][2]),Vector3(rows[2][0],rows[2][1],rows[2][2]))
	return Transform3D(mat.transposed(),Vector3(rows[0][3],rows[1][3],rows[2][3]))



# Keep a continuous tunnel for external props outside the leg envelope.
func _outside(x: Vector3, normal: Vector3, a: Vector3,b: Vector3, radius: float) -> Vector3:
	var height := b.y-a.y
	var f := clampf((x.y-a.y)/height,0.,1.) if absf(height)>.02 else .5
	var axis := a.lerp(b,f)
	var near := Geometry3D.get_closest_point_to_segment(x,a,b)
	axis=axis.lerp(near,1.-smoothstep(.04,.26,absf(height)))
	var d := x-axis
	var side := d-normal*d.dot(normal)
	var reach := 1.-smoothstep(.065,.225,side.length())
	var hole := clampf(d.dot(normal)+radius,.0,.154)
	return x-normal*hole*reach

func _hem(room, g: Dictionary, xf: Transform3D, back: Transform3D, dt: float, snap: bool) -> void:
	var fit: Transform3D = g.fit
	var origin: Transform3D = xf * fit.affine_inverse()
	var upright := Basis(Vector3.UP,origin.basis.get_euler().y)
	var pelvis: Vector3 = room.pose(g.anchor).origin
	var ref := origin.affine_inverse() * pelvis
	var feet: Array[Vector3] = []
	var knees: Array[Vector3] = []
	for side in ["Left","Right"]:
		knees.append(upright.inverse()*(room.pose(side+"Leg").origin-pelvis))
		feet.append(upright.inverse()*(room.pose(side+"Foot").origin-pelvis))
	var n: int = g.n
	if not g.has("ease") or snap:
		g.ease = []
		g.ease.resize(n+1)
		g.ease.fill(Vector3.ZERO)
	var range_z: float = g.a.y - g.b.y
	var shell: Array = room.data.extra.get("fit_shell", [])
	var fitted := shell.size() == (n + 1) * SECTORS
	if fitted and not enabled:
		for ring in g.rings:
			room.bones.set_bone_global_pose(ring[1], back * xf)
		return
	var barrier := []
	if contacts:
		if room.data.prop:
			barrier.append([room.landmark("rod"),room.landmark("finial"),.047,true])
		for side in ["Left","Right"]:
			if room.lookup.has(side+"HandMiddle1"):
				var wrist: Vector3=room.pose(side+"Hand").origin
				var knuckle: Vector3=room.pose(side+"HandMiddle1").origin
				barrier.append([wrist,wrist.lerp(knuckle,1.8),.054,false])
	for j in n+1:
		var t := float(j)/n
		var low := smoothstep(.1,.72,t)
		var rotate := origin.basis.orthonormalized().slerp(upright,low)
		var follow: Vector3 = (g.points[j]-g.base[j]).limit_length(.09)*low
		# A knee unloads the corresponding pleat, then the shin carries it.
		# Positive and negative excursions are evaluated independently.
		var fwd := .0
		var aft := .0
		var right := .0
		var left := .0
		var fx := .0
		var bx := .0
		var f_lift := .0
		var b_lift := .0
		for i in 2:
			var knee := knees[i]
			var foot := feet[i]
			# As the heel rises behind a bent knee it meets the train higher up.
			var curl := smoothstep(.06,.32,-foot.z)*(1.-smoothstep(.35,.59,-foot.y))
			var shin := smoothstep(.44-.13*curl,.99-.23*curl,t)
			var k := knee.lerp(foot,shin)
			var pop := smoothstep(.095,.455,t)
			if not contacts: pop=0.
			var x := k.x
			var z := k.z
			var guard := 1.-smoothstep(.67,.925,t)
			var a := maxf(0.,z-.042-.04*t)*pop
			a=maxf(a,maxf(0.,knee.z-.005)*guard*pop)
			var b := maxf(0.,-z-.074-.025*t+.072*curl)*pop
			if a>fwd: fx=x*smoothstep(.065,.235,a)
			if b>aft: bx=x*smoothstep(.065,.29,b)
			fwd = maxf(fwd,a)
			aft = maxf(aft,b)
			right = maxf(right,maxf(0.,-x-.097)*pop)
			left = maxf(left,maxf(0.,x-.097)*pop)
			var raised := maxf(0.,foot.y+range_z*.85)
			var awake := smoothstep(.1,.35,absf(foot.z))
			if foot.z>0:
				f_lift=maxf(f_lift,awake*(.021+raised*.23)+fwd*.23)
			else:
				b_lift=maxf(b_lift,awake*(.031+raised*.685)+aft*.18+curl*.027)
		# The releasing edge settles over several samples. Never delay a new contact.
		var keep: Vector3 = g.ease[j]*exp(-12.*dt)
		fwd=maxf(fwd,keep.x)
		aft=maxf(aft,keep.y)
		b_lift=maxf(b_lift,keep.z)
		g.ease[j]=Vector3(fwd,aft,b_lift)
		for s in SECTORS:
			var a := float(s)*TAU/SECTORS
			var u := sin(a)
			var v := cos(a)
			var reach := fwd if v>=0 else aft
			var extension := (left if u>0 else right)
			var ease := smoothstep(.076,.26,t)*(1.-smoothstep(.335,.60,t))*smoothstep(.016,.111,fwd)
			extension+=ease*.057
			reach+=ease*.058
			var dy := lerpf(b_lift,f_lift,smoothstep(-.86,.78,v))*smoothstep(.29,1.04,t)
			# Lift just the part of the train at risk of falling through the floor.
			dy+=maxf(.0,.90-pelvis.y)*low
			var offset := Vector3(extension*u,dy,reach*v)
			offset.x+=(fx if v>=0 else bx)*v*v*.58
			# Ease over the thigh on either side of the forward fold.
			var stride := smoothstep(.062,.19,fwd)
			var knee_zone := smoothstep(.2,.47,t)*(1.-smoothstep(.68,.91,t))
			var open := stride*knee_zone*smoothstep(-.15,.81,v)
			offset+=Vector3(u*.044,0.,v*.028)*open
			offset.z+=(fwd-aft)*.28*absf(u)
			var centre := pelvis - rotate*ref
			var shift := follow+upright*offset
			var facing := upright*Vector3(u,0,v)
			var ref_point := Vector3(.035*(1.-t)+u*(.16+.091*smoothstep(0.,.37,t)),g.a.y-t*range_z,-.022+v*(.127+.103*smoothstep(0.,.37,t)))
			var free := centre+rotate*ref_point+shift
			var press := free
			for pair in ([] if fitted else barrier):
				var near := Geometry3D.get_closest_point_to_segment(press,pair[0],pair[1])
				if (near-pelvis).dot(facing)>.06:
					var moved:=_outside(press,facing,pair[0],pair[1],pair[2])
					var inset := .003 if pair[2]>.05 else lerpf(.022,.155,smoothstep(.19,.55,t))
					press+=(moved-press).limit_length(inset)
			shift+=(press-free)*smoothstep(.0,.22,t)
			if contacts:
				# Test the inner blue panel, whose trough sits inside the outer shell.
				# A sideways knee needs its own normal, independent of pelvis yaw.
				var inner := centre+rotate*Vector3(ref_point.x-.068*u,ref_point.y,ref_point.z-.084*v)+shift
				for knee in knees:
					var ray := Vector3(knee.x,0,knee.z)
					var planar := ray.length()
					var power := smoothstep(.11,.24,planar)
					if power<=0.:continue
					var normal := upright*(ray/planar)
					var d := inner-(pelvis+upright*knee)
					var side := d-normal*d.dot(normal)
					var coverage := (1.-smoothstep(.055,.235,side.length()))*smoothstep(.16,.74,normal.dot(facing))
					var delta := normal*clampf(.121-d.dot(normal),0.,.153)*coverage*power
					shift+=delta
					inner+=delta
			if fitted and contacts:
				# Evaluate the actual outer cut, after the knee has taken up the slack.
				# All three layers and their inlays share this pressure field.
				var radius := float(shell[j * SECTORS + s]) * .001
				var normal := rotate * Vector3(u, 0, v)
				var surface := centre + rotate * Vector3(0, ref_point.y, 0) + normal * radius + shift
				var compression := 0.
				for pair in barrier:
					var close := Geometry3D.get_closest_point_to_segment(surface, pair[0], pair[1])
					if (close - pelvis).dot(normal) <= .06: continue
					var width := float(pair[2]) + .019 + .023 * smoothstep(.62, .9, t)
					var pushed := _outside(surface, normal, pair[0], pair[1], width)
					var depth := (surface - pushed).dot(normal)
					# The palm rests on the occupied hip. A long rod may take
					# more slack across the diagonal pleat towards the knee.
					var travel := .003 + .035 * smoothstep(.26, .39, t)
					if pair[3]:
						travel = .027 + .11 * smoothstep(.12, .39, t) + .043 * smoothstep(.61, .91, t)
					compression = maxf(compression, minf(depth, travel))
				# The wound waist is backed by the pelvis. Only the loose hem
				# can give up the whole free distance between it and the staff.
				var press_in := normal * compression * smoothstep(.01, .16, t)
				shift -= press_in
				if t >= .625:
					# An oblique shin can cross the lining even if its endpoints
					# are clear. Protect the rolled boot collar along the segment.
					var inside := surface - press_in - .016 * normal
					for i in 2:
						var ankle := pelvis + upright * feet[i]
						var knee_top := pelvis + upright * knees[i]
						var q := Geometry3D.get_closest_point_to_segment(inside, ankle, knee_top)
						var diff := inside - q
						var distance := diff.dot(normal)
						var lateral := (diff - distance * normal).length()
						var calf := smoothstep(.04, .19, ankle.distance_to(q))
						var need := clampf(.085 + .016 * calf - distance, 0., .125)
						var allow := 1. - smoothstep(.065, .205, lateral)
						var out := need * normal * allow * smoothstep(.57, .77, t)
						inside += out
						shift += out
			var adjusted := Transform3D(rotate,centre+shift)*fit
			room.bones.set_bone_global_pose(g.rings[j*SECTORS+s][1],back*adjusted)
		g.support[j]=origin*(g.a.lerp(g.b,t))+follow




func _point(x: Array) -> Vector3:
	return Vector3(x[0], x[1], x[2]) * .001


func attach(room, cfg: Dictionary, state: GLTFState) -> String:
	# Read the original morph arrays before the renderer packs the mesh.
	# The headless storage backend cannot read them back from ArrayMesh.
	var imports := {}
	for document_mesh in state.get_meshes():
		var source: ImporterMesh = document_mesh.mesh
		if source and source.get_blend_shape_count():
			imports[source.get_mesh()] = source
	var required: Dictionary = room.data.extra.get("required_panels", {})
	var missing := required.duplicate()
	for seg in room.data.extra.get("contact_segments", []):
		if seg[1].ends_with("ToeBase"):items_with_sole[seg[1].trim_suffix("ToeBase")]=true
		if not room.lookup.has(seg[0]) or not room.lookup.has(seg[1]):
			return "接触骨已变更 " + str(seg)
	for layer: Dictionary in cfg.get("surfaces", []):
		if layer.get("kind") == "tailored":
			if not missing.has(layer.key) or required[layer.key] != layer.targets:
				return "裁片与目标不符 " + layer.key
			for part in layer.targets:
				var spec: Dictionary = cfg.items.get(part,{})
				if not room.pieces.has(part) or spec.has("motion") or spec.get("panel") != layer.key:
					return "缺片、错接或重复驱动 " + part
			missing.erase(layer.key)
		var sheet = preload("res://art_lab/old_sea/motion/cloth_surface.gd").new()
		var issue: String = sheet.bind(room,layer,surfaces)
		if not issue.is_empty(): return issue
		surfaces[layer.key]=sheet
	if not missing.is_empty():
		return "缺独立支撑 " + str(missing.keys())
	for part in cfg.items:
		var owner: String = cfg.items[part].get("panel","")
		if owner != "" and not surfaces.has(owner): return "缺驱动 " + part
	if not required.is_empty():
		for part in cfg.items:
			if cfg.items[part].get("motion",{}).has("envelope_mm"):
				return "禁止退回共用环 " + part
	var pending: Array = cfg.items.keys()
	var shared_rings: Array = []
	obstacles = cfg.get("obstacles", [])
	while not pending.is_empty():
		var first := pending.size()
		for key in pending.duplicate():
			var m: Dictionary = cfg.items[key].get("motion", {})
			if m.has("over") and not items.has(m.over):
				continue
			pending.erase(key)
			var shapes: Array = cfg.items[key].get("correctives",[])
			for j in shapes.size():
				var config: Dictionary = shapes[j]
				var fabric: MeshInstance3D = room.pieces.get(key)
				if not fabric or not room.lookup.has(config.bone): return "找不到褶层或骨 " + key
				var blend := fabric.find_blend_shape_by_name("Fold"+str(j))
				if blend<0: return "姿态修形在导入时丢失 " + key
				pose_layers.append({"mesh":fabric,"id":blend,"bone":room.lookup[config.bone],"config":config})
			if m.is_empty():
				continue
			if not room.lookup.has(m.anchor) or not room.pieces.has(key):
				return "随动缺少挂点或布面 " + str(key)
			var a := _point(m.start)
			var b := _point(m.end)
			var n := int(m.get("sections", 4))
			if n < 2 or n > 8 or a.distance_to(b) < .01:
				return "无效随动段 " + str(key)
			var axis := _point(m.get("side", [0, 0, -1])).normalized()
			var g := {
				"key": key,
				"anchor": m.anchor,
				"n": n,
				"a": a,
				"b": b,
				"side": axis,
				"over": m.get("over", ""),
				"gap": float(m.get("clearance_mm", 15)) * .001,
				"freq": float(m.get("frequency", 14)),
				"gravity": float(m.get("gravity", .55)),
				"drag": float(m.get("drag", .6)),
				"points": [],
				"vel": [],
				"support": [],
				"base": [],
				"joints": {},
				"capsules": [],
				"wrap": m.get("envelope_mm", []),
				"rings": [],
				"previous": Transform3D.IDENTITY
			}
			for ob in obstacles:
				if key in ob.items:
					g.capsules.append(ob)
			for i in n + 1:
				g.points.append(a.lerp(b, float(i) / n))
				g.vel.append(Vector3.ZERO)
				g.support.append(g.points[i])
				g.base.append(g.points[i])
			# All layers of one long skirt share the same support. Skin bind
			# indices remain local to each piece even when the bones are shared.
			var shared = null
			if not g.wrap.is_empty() and room.data.extra.has("fit_pose"):
				for earlier in shared_rings:
					if earlier.motion == m and earlier.group.capsules == g.capsules:
						shared = earlier.group
						break
				if shared == null:
					shared_rings.append({"motion": m, "group": g})
				else:
					g.shared = shared.rings
			var issue := _bind(room, room.pieces[key], g, imports.get(room.pieces[key].mesh))
			if not issue.is_empty():
				return issue
			if shared == null:
				groups.append(g)
				items[key] = g
			else:
				items[key] = shared
		if first == pending.size():
			return "衣层引用不完整或循环"
	return ""


func _joint(skel: Skeleton3D, skin: Skin, g: Dictionary, band: int, original: int) -> int:
	if band <= 0:
		return original
	var k := Vector2i(band, original)
	if not g.joints.has(k):
		var bone := skin.get_bind_bone(original)
		if bone < 0:
			bone = skel.find_bone(skin.get_bind_name(original))
		var index := skel.add_bone("Cloth_%d_%d_%d" % [groups.size(), band, original])
		skel.set_bone_parent(index, bone)
		skel.set_bone_rest(index, Transform3D.IDENTITY)
		var new_bind := skin.get_bind_count()
		skin.add_bind(index, skin.get_bind_pose(original))
		g.joints[k] = [new_bind, index, bone]
	return g.joints[k][0]


func _bind(room, obj: MeshInstance3D, g: Dictionary, source: ImporterMesh) -> String:
	var mesh := ArrayMesh.new()
	var src := obj.mesh
	if not obj.skin:
		return "需要蒙皮衣片"
	var strengths := PackedFloat32Array()
	if src.get_blend_shape_count():
		if not source or source.get_blend_shape_count() != src.get_blend_shape_count():
			return "无法取回衣片修形源"
		if source.get_surface_count() != src.get_surface_count():
			return "导入后衣片分面对应改变"
		mesh.blend_shape_mode = src.blend_shape_mode
		for i in src.get_blend_shape_count():
			mesh.add_blend_shape(src.get_blend_shape_name(i))
			strengths.append(obj.get_blend_shape_value(i))
	var skin := obj.skin.duplicate() as Skin
	if not g.wrap.is_empty():
		var rows: Array = room.data.extra.get('fit_pose',[])
		if rows.size()==3:
			g.fit=_fit_basis(rows)
		for j in (int(g.n) + 1)*(SECTORS if g.has('fit') else 1):
			var index: int
			if g.has("shared"):
				index = g.shared[j][1]
			else:
				index = room.bones.add_bone("Ring_%d_%d" % [groups.size(), j])
			g.rings.append([skin.get_bind_count(), index])
			skin.add_bind(index, Transform3D.IDENTITY)
	var axis: Vector3 = g.b - g.a
	for surface in src.get_surface_count():
		var arrays := source.get_surface_arrays(surface) if source else src.surface_get_arrays(surface)
		var shapes: Array[Array] = []
		for i in strengths.size():
			shapes.append(source.get_surface_blend_shape_arrays(surface, i))
		var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var width := int(idx.size() / pts.size())
		if width != 4 and width != 8:
			return "每点需要 4 或 8 个骨槽"
		var joints := PackedInt32Array()
		var values := PackedFloat32Array()
		joints.resize(pts.size() * 8)
		values.resize(pts.size() * 8)
		for i in pts.size():
			var pt: Vector3 = g.fit*pts[i] if g.has("fit") else pts[i]
			var t := clampf((pt - g.a).dot(axis) / axis.length_squared(), 0., 1.) * int(g.n)
			var base := floori(t)
			var w := t - base
			if g.has("fit"):
				var phase := fposmod(atan2(pt.x,pt.z)/TAU,1.)*SECTORS
				var ix := floori(phase)
				var f := phase-ix
				for b in 2:
					for q in 2:
						var j := mini(base+b,g.n)*SECTORS+(ix+q)%SECTORS
						joints[8*i+2*b+q]=g.rings[j][0]
						values[8*i+2*b+q]=(w if b else 1.-w)*(f if q else 1.-f)
				continue
			if not g.wrap.is_empty():
				joints[8 * i] = g.rings[base][0]
				joints[8 * i + 1] = g.rings[mini(g.n, base + 1)][0]
				values[8 * i] = 1. - w
				values[8 * i + 1] = w
				continue
			var pairs: Array[Vector2] = []
			for j in width:
				var ix := i * width + j
				var weight := weights[ix]
				if weight <= 0:
					continue
				if w < 1.:
					pairs.append(Vector2(weight * (1. - w), _joint(room.bones, skin, g, base, idx[ix])))
				if w > 0:
					pairs.append(Vector2(weight * w, _joint(room.bones, skin, g, base + 1, idx[ix])))
			if pairs.is_empty():
				return "衣片未绑满"
			if pairs.size() > 8:
				pairs.sort_custom(func(x, y): return x.x > y.x)
				pairs.resize(8)
			var total := 0.
			for pair in pairs:
				total += pair.x
			for j in pairs.size():
				values[8 * i + j] = pairs[j].x / total
				joints[8 * i + j] = int(pairs[j].y)
		arrays[Mesh.ARRAY_BONES] = joints
		arrays[Mesh.ARRAY_WEIGHTS] = values
		mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		)
		if mesh.get_surface_count() <= surface:
			return "衣片网格或修形重建失败"
		mesh.surface_set_material(surface, src.surface_get_material(surface))
	obj.mesh = null
	obj.skin = skin
	obj.mesh = mesh
	for i in strengths.size(): obj.set_blend_shape_value(i,strengths[i])
	return ""


func _project(room, g: Dictionary, x: Vector3, t: float, xf: Transform3D) -> Vector3:
	for cap in g.capsules:
		var a: Vector3 = room.pose(cap["from"]).origin
		var b: Vector3 = room.pose(cap.to).origin
		var c := a if a.is_equal_approx(b) else Geometry3D.get_closest_point_to_segment(x, a, b)
		var d := x - c
		var r := float(cap.radius_mm) * .001
		if d.length() < r:
			x = c + d.normalized() * r
			contact_count += 1
	if g.over != "":
		# A swept line in the support panel, sampled at the closest rest
		# height. Only constrain the layer over its physical overlap.
		var low: Dictionary = items[g.over]
		var axis: Vector3 = low.b - low.a
		var bind: Vector3 = g.a.lerp(g.b, t)
		var at: float = (bind - low.a).dot(axis) / axis.length_squared()
		if at >= -.05 and at <= 1.05:
			var u := clampf(at, 0., 1.) * int(low.n)
			var i := mini(floori(u), low.n - 1)
			var on_layer: Vector3 = low.support[i].lerp(low.support[i + 1], u - i)
			var out: Vector3 = xf.basis * g.side
			var need: float = g.gap - (x - on_layer).dot(out)
			if need > 0:
				x += out * need
				contact_count += 1
	return x


# A continuous enclosing layer is driven by the common sweep of its
# obstacles. Independent leg weights alone twist this layer into two tubes.
func _wrap(room, g: Dictionary, xf: Transform3D, back: Transform3D) -> void:
	var inv := xf.affine_inverse()
	var radii: Vector3 = _point(g.wrap)
	var n: int = g.n
	for j in n + 1:
		var centre: Vector3 = g.base[j]
		var l: Vector3 = inv * centre
		var t := float(j) / n
		var offset: Vector3 = inv.basis * (g.points[j] - centre)
		var half := Vector2(radii.x, radii.z)
		var low := Vector2(-half.x, -half.y) + Vector2(offset.x, offset.z)
		var high := low + half * 2.
		if contacts and enabled:
			for ob in g.capsules:
				var a: Vector3 = inv * room.pose(ob["from"]).origin
				var b: Vector3 = inv * room.pose(ob.to).origin
				var r := float(ob.radius_mm) * .001
				if l.y < minf(a.y, b.y) - r or l.y > maxf(a.y, b.y) + r:
					continue
				# Include a band of the shaft even for nearly horizontal legs.
				var d := b - a
				for y in [l.y - r * .7, l.y, l.y + r * .7]:
					var u := clampf((float(y) - a.y) / d.y, 0., 1.) if absf(d.y) > .001 else float(y > l.y)
					var point := a + u * d - l
					var s := sqrt(maxf(0., r * r - point.y * point.y))
					var p := Vector2(point.x, point.z)
					var allowance := Vector2(s * 1.32, s * 1.58)
					low = low.min(p - allowance)
					high = high.max(p + allowance)
		var mid := (high + low) * .5
		var scale := (high - low) / (2. * half)
		# Budget the available fabric. Lift the hem as stride consumes
		# the vertical fall; a short, closed skirt cannot span a full leap.
		var rise := clampf((scale.y - 1.) * .038, 0., .070) * smoothstep(.20, .9, t)
		scale = scale.min(Vector2(1.44, 2.75))
		var influence := smoothstep(0., .40, t)
		var size := Vector3.ONE.lerp(Vector3(scale.x, 1., scale.y), influence)
		var shift := Vector3(mid.x, offset.y + rise, mid.y) * influence
		var shape := Transform3D(Basis.from_scale(size), l - l * size + shift)
		var local := back * xf * shape
		room.bones.set_bone_global_pose(g.rings[j][1], local)
		g.support[j] = xf * (l + shift)


func advance(room, seconds: float, seek := false) -> void:
	for layer in pose_layers:
		var cfg: Dictionary = layer.config
		var q: Quaternion = room.bones.get_bone_rest(layer.bone).basis.get_rotation_quaternion().inverse() * room.bones.get_bone_pose_rotation(layer.bone)
		var a := wrapf(rad_to_deg(2.*atan2(Vector3(q.x,q.y,q.z)["XYZ".find(cfg.axis)],q.w)),-180.,180.)
		layer.mesh.set_blend_shape_value(layer.id,smoothstep(cfg.start,cfg.end,a) if correctives else 0.)
	var reset := seek or not enabled or seconds > .14 or previous_time < 0.
	if seconds <= 0 and not reset:
		return
	var count := maxi(1, ceili(seconds * 120.))
	var h := maxf(.0001, seconds / count)
	var back: Basis = room.bones.global_transform.basis.inverse()
	contact_count = 0
	floor_contacts.clear()
	if contacts:
		for seg in room.data.extra.get("contact_segments", []):
			floor_contacts.append({"a":room.pose(seg[0]).origin,"b":room.pose(seg[1]).origin,"radius":float(seg[2]),"outer":seg[3]})
		if room.data.extra.has("required_panels"):
			# Contact limits from sole markers extend past the metatarsal joint.
			for foot in ["Left","Right"]:
				var heel:String=foot+".heel"
				var toe:String=foot+".toe"
				if not room.data.probes.has(heel) or not room.data.probes.has(toe):continue
				if not items_with_sole.has(foot):continue
				var pt:Vector3=room.landmark(heel)
				var axis:Vector3=(room.landmark(toe)-pt).normalized()
				floor_contacts.append({"a":pt-axis*.046,"b":room.landmark(toe)+axis*.034,"radius":.085,"outer":false})
		if room.data.extra.has("required_panels") and room.data.prop and room.pieces.rod.visible:
			floor_contacts.append({"a":room.landmark("rod"),"b":room.landmark("finial"),"radius":.032,"outer":true})
	for sheet in surfaces.values():
		sheet.advance(room,self,seconds,reset)
		contact_count += sheet.hit_count
	for g in groups:
		var xf: Transform3D = (
			room.pose(g.anchor) * room.bones.get_bone_global_rest(room.lookup[g.anchor]).affine_inverse()
		)
		var snap: bool = reset or (xf * g.a).distance_to(g.points[0]) > maxf(.22, seconds * 9.)
		var length: float = g.a.distance_to(g.b) / g.n
		for step in count:
			var pose: Transform3D = xf if snap else g.previous.interpolate_with(xf, float(step + 1) / count)
			g.points[0] = pose * g.a
			g.base[0] = g.points[0]
			g.support[0] = g.points[0]
			for j in range(1, g.n + 1):
				var t := float(j) / int(g.n)
				var target: Vector3 = pose * g.a.lerp(g.b, t)
				var last: Vector3 = g.points[j]
				var x := target
				var vel := Vector3.ZERO
				if not snap:
					var carry: Vector3 = (target - g.base[j]) / h
					var freq: float = g.freq * (1.27 - .38 * t)
					var force: Vector3 = Vector3.DOWN * 9.81 * g.gravity + (wind - carry) * g.drag * 3.
					var v: Vector3 = carry.lerp(g.vel[j], exp(-1.52 * freq * h))
					v += ((target - last) * freq * freq + force * t) * h
					x = last + v * h
					var parent: Vector3 = g.points[j - 1]
					for pass_id in 3:
						x = parent + (x - parent).normalized() * length
						if contacts and g.wrap.is_empty():
							x = _project(room, g, x, t, pose)
					x = target + (x - target).limit_length(.115 * t)
					vel = ((x - last) / h).limit_length(12.)
				g.vel[j] = vel
				g.points[j] = x
				g.support[j] = x
				g.base[j] = target
		g.previous = xf
		if g.has("fit"):
			_hem(room, g, xf, room.bones.global_transform.affine_inverse(), seconds, snap)
		elif not g.wrap.is_empty():
			_wrap(room, g, xf, room.bones.global_transform.affine_inverse())
		for k in g.joints:
			var record: Array = g.joints[k]
			var bone: Basis = room.bones.get_bone_global_pose(record[2]).basis
			var delta: Vector3 = g.points[k.x] - g.base[k.x]
			room.bones.set_bone_pose_position(record[1], bone.inverse() * (back * delta))
	previous_time = room.sample_time
	last_take = room.current_name
