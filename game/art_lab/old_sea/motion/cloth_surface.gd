extends RefCounted
## An open, single-surface support in skeleton space. Source joints and
## the fitted sheet stay read-only. No lookup by animation name or frame.
var base := PackedVector3Array()
var points := PackedVector3Array()
var velocity := PackedVector3Array()
var joints := PackedInt32Array()
var local_rest := PackedVector3Array()
var free := PackedFloat32Array()
var links := PackedInt32Array()
var lengths := PackedFloat32Array()
var previous := Transform3D.IDENTITY
var layer: Dictionary
var mesh: MeshInstance3D
var lower: RefCounted
var released := -1
var original := -1
var anchor: int
var hit_count := 0
var initialized := false
var tailored := false
var fit := Transform3D.IDENTITY
var depth := PackedFloat32Array()
var normals := PackedVector3Array()
var centre := Vector3.ZERO
var last_motion := Vector3.ZERO
var shift := PackedVector3Array()
var adjacent := PackedInt32Array()
var overlap: RefCounted
var rest_gap:=PackedFloat32Array()
var below_map := PackedInt32Array()
var delta_field := PackedVector3Array()

func _v(row: Array) -> Vector3:
	return Vector3(row[0],row[1],row[2])

func bind(room, cfg: Dictionary, others: Dictionary) -> String:
	layer = cfg
	if not room.pieces.has(cfg.key) or not room.lookup.has(cfg.anchor):
		return "缺少裁片或固定端 " + cfg.key
	mesh = room.pieces[cfg.key]
	anchor = room.lookup[cfg.anchor]
	original = mesh.find_blend_shape_by_name("Drape")
	released = mesh.find_blend_shape_by_name("Release")
	tailored = cfg.get("kind") == "tailored"
	if tailored:
		if cfg.points.size() != cfg.pins.size() or cfg.depth.size() != cfg.points.size() or cfg.points.is_empty():
			return "错误的支撑数 " + cfg.key
		var rows: Array = room.data.extra.get("fit_pose",[])
		if rows.size() == 3: fit = room.wardrobe._fit_basis(rows)
		for v in cfg.depth: depth.append(v)
		if cfg.has("under"):
			lower=others.get(cfg.under)
			if lower == null or cfg.links.size()!=depth.size(): return "承托次序错误 " + cfg.key
			for row in cfg.links:
				if row.size()!=3: return "层间映射不全 " + cfg.key
				for v in row:
					if v<0 or v>=lower.base.size(): return "层间映射过期 " + cfg.key
					below_map.append(int(v))
		if cfg.has("overlap"):
			overlap=others.get(cfg.overlap)
			if not overlap or cfg.get("adjacent",[]).size()!=depth.size(): return "重叠片不符 " + cfg.key
			for row in cfg.adjacent:
				if row.size()!=3: return "重叠片支撑数不符 " + cfg.key
				for v in row:
					if v< -1 or v>=overlap.base.size(): return "重叠片映射过期 " + cfg.key
					adjacent.append(int(v))
	elif original < 0 or (cfg.has("correct") and released < 0):
		return "裁片缺少修形 " + cfg.key
	for i in cfg.points.size():
		var bone := str(cfg.prefix) + str(i)
		if not room.lookup.has(bone):
			return "缺少布面支撑 " + bone
		var idx: int = room.lookup[bone]
		joints.append(idx)
		local_rest.append(room.bones.get_bone_rest(idx).origin)
		base.append(_v(cfg.points[i]))
		if tailored:
			if room.bones.get_bone_parent(idx)!=anchor: return "挂点错误 " + cfg.key
			var n := Vector3(base[i].x,0,base[i].z)
			normals.append(n.normalized())
			if lower:
				var first:=below_map[3*i]
				var plane:Vector3=(lower.base[first]+lower.base[below_map[3*i+1]]+lower.base[below_map[3*i+2]])/3.
				rest_gap.append(maxf(0.,(base[i]-plane).dot(normals[i])))
		free.append(1.0 - float(cfg.pins[i]))
	points = base.duplicate()
	shift.resize(base.size())
	delta_field.resize(base.size())
	velocity.resize(points.size())
	for e in cfg.edges:
		if e.size()!=2 or minf(e[0],e[1])<0 or maxf(e[0],e[1])>=base.size(): return "支撑边越界 " + cfg.key
		links.append(e[0])
		links.append(e[1])
		lengths.append(base[e[0]].distance_to(base[e[1]]))
	if cfg.dynamic.has("over"):
		lower = others.get("fabric." + str(cfg.dynamic.over))
		if lower == null or not cfg.has("links") or cfg.links.size() != base.size():
			return "支撑层需要固定的跨片对应"
	return ""

func _frame(room, i: int) -> Transform3D:
	return room.bones.get_bone_global_pose(i) * room.bones.get_bone_global_rest(i).affine_inverse()

func _project(room, xf: Transform3D) -> void:
	# Contact against the current segment. No pre-lift of uncontacted cloth.
	for cap in layer.dynamic.get("capsules",[]):
		var driver := _frame(room, room.lookup[cap.bone])
		var a := driver * (Vector3(cap.a[0],cap.a[2],cap.a[1]) * .001)
		var b := driver * (Vector3(cap.b[0],cap.b[2],cap.b[1]) * .001)
		var radius := float(cap.radius) * .001
		var tube: bool = layer.dynamic.has("spine")
		var centre := _v(layer.dynamic.spine)*.001 if tube else Vector3.ZERO
		for i in points.size():
			if free[i] <= 0.: continue
			var c := Geometry3D.get_closest_point_to_segment(points[i],a,b)
			var d := points[i]-c
			if tube:
				# A closed tube surrounds the moving segment. Enforce the
				# outward half-space even when a scrub crosses a free edge.
				var n := base[i] - centre
				n.y = 0.
				n = xf.basis*n.normalized()
				var dy := clampf((points[i].y-a.y)/(b.y-a.y),0.,1.) if absf(b.y-a.y)>.0001 else .5
				var axis := a.lerp(b,dy)
				var end := 1.-smoothstep(.0,radius,absf(points[i].y-axis.y))
				var press := (axis-points[i]).dot(n)+radius
				if press>0. and end>0.:
					points[i]+=n*press*free[i]*end
					hit_count+=1
			elif layer.dynamic.get("tube",false):
				var axis := (b-a).normalized()
				var n := xf.basis*Vector3(base[i].x,0,base[i].z).normalized()
				var depth := d.dot(n)
				var press := radius-depth
				var along := (points[i]-a).dot(axis)
				if press>0. and along>0. and along<a.distance_to(b):
					points[i] += n*press*free[i]
					hit_count+=1
			elif d.length_squared() < radius*radius:
				points[i] = c + d.normalized()*radius
				hit_count += 1
	if not lower: return
	var below: PackedVector3Array = lower.points
	var source: PackedVector3Array = lower.base
	var gap := .001*float(layer.dynamic.gap)
	for i in points.size():
		var k: Array = layer.links[i]
		if layer.dynamic.has("spine"):
			var n := Vector3(base[i].x,0.,base[i].z).normalized()
			var world_n := xf.basis*n
			var support := 0.
			# A local contact only. Do not add a constant gap to the rest cloth.
			for j in k:
				var margin := clampf((base[i]-source[j]).dot(n),0.,gap)
				var lateral := points[i]-below[j]
				var depth := lateral.dot(world_n)
				var side := (lateral-world_n*depth).length()
				support = maxf(support,(margin-depth)*(1.-smoothstep(.035,.124,side)))
			if support>0.:
				points[i] += support*world_n*free[i]
				hit_count+=1
			continue
		var p := (below[k[0]] + below[k[1]] + below[k[2]]) / 3.
		var at := (source[k[0]] + source[k[1]] + source[k[2]]) / 3.
		var normal := (base[i] - at).normalized()
		var clearance := minf(gap, at.distance_to(base[i]))
		normal = xf.basis*normal
		var press := clearance - (points[i]-p).dot(normal)
		if press > 0.0:
			points[i] += press*normal*free[i]
			hit_count += 1

func _stretch() -> void:
	for j in lengths.size():
		var a := links[2*j]
		var b := links[2*j+1]
		var d := points[b]-points[a]
		var n := d.length()
		var w := free[a]+free[b]
		if n<.00001 or w<.00001: continue
		var amount := n-lengths[j]
		# Bending can shorten the chord between samples.
		if amount<0.: amount *= .17
		var shift := d*(.68*amount/(n*w))
		points[a] += free[a]*shift
		points[b] -= free[b]*shift

func advance(room, controls, dt: float, reset: bool) -> void:
	if tailored:
		_tailored(room,controls,dt,reset)
		return
	var xf := _frame(room,anchor)
	var args: Dictionary = layer.dynamic
	hit_count = 0
	var shape := 0.
	if released>=0 and controls.correctives and not controls.raw:
		var c: Dictionary = layer.correct
		var rot := _frame(room,room.lookup[c.bone]).basis.get_rotation_quaternion()
		shape = smoothstep(.06,1.,absf(rad_to_deg(rot.get_angle())/float(c.angle)))
	if released>=0: mesh.set_blend_shape_value(released,shape)
	mesh.set_blend_shape_value(original,1. if controls.raw else 0.)
	var moving: bool = controls.enabled and not controls.raw
	if reset or not initialized or not moving:
		for i in points.size():
			points[i]=xf*base[i]
		velocity.fill(Vector3.ZERO)
		previous=xf
		initialized=true
	if moving:
		var steps := maxi(1,ceili(dt*60.))
		var h := dt/steps
		var drag := exp(-float(args.drag)*h)
		var gain := float(args.gain)
		# Gravity of the resting drape is already in the source. Only
		# account for changing orientation and environmental acceleration.
		var force: Vector3 = controls.wind+(Vector3.DOWN-xf.basis*Vector3.DOWN)*float(args.load)
		for step in steps:
			var pose := previous.interpolate_with(xf,float(step+1)/steps)
			var old := points.duplicate()
			for i in points.size():
				var target := pose*base[i]
				var v := velocity[i]*drag + (force+(target-points[i])*gain)*h
				points[i] = target.lerp(points[i]+v*h,free[i])
			for iteration in 2:
				_stretch()
			if controls.contacts: _project(room,pose)
			if h>.00001:
				for i in points.size():
					velocity[i] = ((points[i]-old[i])/h).limit_length(3.8)
	var inv: Basis = room.bones.get_bone_global_pose(anchor).basis.inverse()
	for i in points.size():
		var displacement := inv*(points[i]-xf*base[i])
		room.bones.set_bone_pose_position(joints[i],local_rest[i]+displacement)
	previous=xf

# The reference is the settled, sewn cloth. Solve displacement relative to
# that surface so a resting garment keeps its hand-sculpted pleats.
func _tailored(room,controls,dt:float,reset:bool) -> void:
	var bind: Transform3D = room.bones.get_bone_global_rest(anchor)
	var parent: Transform3D = room.pose(layer.anchor)
	var full := parent * bind.affine_inverse() * fit.affine_inverse()
	var upright := Basis(Vector3.UP,full.basis.get_euler().y)
	var world := Transform3D(upright,parent.origin-upright*(fit*bind.origin))
	var inv := world.affine_inverse()
	var origin := fit * bind.origin
	var enabled:bool=controls.enabled and not controls.raw
	if not enabled:
		initialized=false
		hit_count=0
		last_motion=Vector3.ZERO
		velocity.fill(Vector3.ZERO)
		delta_field.fill(Vector3.ZERO)
		shift.fill(Vector3.ZERO)
		for i in joints.size():
			room.bones.set_bone_pose_position(joints[i],Vector3.ZERO)
			points[i]=full*base[i]
		return
	var snap:bool=reset or not initialized or dt<=0. or centre.distance_to(parent.origin)>.85
	var dur:=maxf(.0001,dt)
	var v:Vector3=Vector3.ZERO if snap else (parent.origin-centre)/dur
	var accel:=upright.inverse()*((last_motion-v)/dur).limit_length(32.)
	var omega:=0. if snap else wrapf(previous.basis.get_euler().y-world.basis.get_euler().y,-PI,PI)/dur
	centre=parent.origin
	last_motion=v
	previous=world
	initialized=true
	hit_count=0
	var args:Dictionary=layer.dynamic
	var segments:Array[Vector3]=[]
	var outer:Array[Vector3]=[]
	for seg in controls.floor_contacts:
		var pair:Array[Vector3]=outer if seg.outer else segments
		pair.append(inv*seg.a)
		pair.append(inv*seg.b)
		pair.append(Vector3(seg.radius,0.,0.))
	var gain:float=args.gain
	var damp:float=args.drag
	var stiff:float=args.bend
	var drive:Vector3=upright.inverse()*controls.wind+accel*.27
	var goals:=PackedVector3Array()
	var rot:=upright.inverse()*full.basis
	var n:=base.size()
	goals.resize(n)
	var tilt:=PackedVector3Array()
	tilt.resize(n)
	for i in n:
		var t:=depth[i]
		var r:=base[i]-origin
		tilt[i]=(rot*r-r)*(1.-smoothstep(.015,.45,t))
		var a:=base[i]+tilt[i]
		var goal:=Vector3.ZERO
		if enabled:
			# Project onto the outward half-space of a local capsule. A
			# descending cuff also sees the oblique upper part of the boot.
			var dir:=normals[i]
			var side:=Vector3(dir.z,0.,-dir.x)
			var push:=0.
			var lift:=0.
			var sway:=0.
			for j in range(0,segments.size(),3):
				var p:=segments[j]
				var q:=segments[j+1]
				var radius:=segments[j+2].x
				var u:=clampf((a.y+shift[i].y-p.y)/(q.y-p.y),0.,1.) if absf(q.y-p.y)>.001 else .5
				var b:=p.lerp(q,u)
				var dy:=b.y-a.y-shift[i].y
				var rel:=b-a
				var offset:=rel.dot(side)
				var reach:=rel.dot(dir)+radius
				if reach<-.05 or dy<-.15: continue
				var wing:=1.-smoothstep(radius*1.55,radius+.29,absf(offset))
				var along:=1.-smoothstep(.055,.22,absf(dy))
				var depth_scale:=smoothstep(.14,.38,t)
				var pressure:=maxf(0.,reach+.035)*wing*along*depth_scale
				if pressure>push:
					push=pressure
					sway=-offset*wing*along*.16*smoothstep(.0,.17,pressure)
				# The cloth below an active fold is drawn up by the
				# local path length, not by the other leg's highest point.
				if dy>=-.035 and reach>0.:
					var load:=smoothstep(.0,.23,reach)*wing*depth_scale
					lift=maxf(lift,load*(.04+.37*minf(.48,maxf(0.,dy)))*smoothstep(.31,.95,t))
			goal=dir*push+side*sway
			goal.y=maxf(lift,push*push*.53)
			# Loaded boot pulls the nearby train up, while the free sides fall.
			if t>.44:
				for j in range(0,segments.size(),3):
					var end:=segments[j+1]
					if end.y>origin.y-.38: continue
					var reach:=end.dot(dir)
					var lateral:=absf((end-a).dot(side))
					var factor:=smoothstep(.18,.48,reach)*(1.-smoothstep(.09,.35,lateral))
					factor*=smoothstep(.44,1.,t)
					goal.y=maxf(goal.y,factor*clampf(end.y-float(args.get("floor",.1))+.078,0.,.435))
			goal+=dir*.011*smoothstep(.01,.12,t)*(1.-smoothstep(.24,.5,t))
			if push>.0: hit_count+=1
			if lower:
				var under:PackedVector3Array=lower.delta_field
				var carried:Vector3=(under[below_map[3*i]]+under[below_map[3*i+1]]+under[below_map[3*i+2]])/3.
				# Transfer tangential drag only where the two support envelopes
				# touch. A free outer corner retains its own velocity.
				var closing:=rest_gap[i]+(shift[i]-carried).dot(dir)
				var transfer:=1.-smoothstep(.012,.031,closing)
				goal=goal.lerp(carried,.63*transfer)
			for j in range(0,outer.size(),3):
				var b:=Geometry3D.get_closest_point_to_segment(a+goal,outer[j],outer[j+1])
				var diff:=b-a-goal
				var dist:=diff.dot(dir)
				if dist<-.12: continue
				var away:=1.-smoothstep(.027,.14,(diff-dir*dist).length())
				var amount:=minf(maxf(0.,outer[j+2].x+.019-dist),.022+.09*t)
				goal-=dir*amount*away*(.48 if lower else 1.)
			if lower:
				goal+=dir*.009*smoothstep(.025,.13,t)
		goals[i]=goal*free[i]+normals[i]*.011*smoothstep(.008,.065,depth[i])*(1.-smoothstep(.15,.38,depth[i]))
		if snap:
			shift[i]=goals[i]
			velocity[i]=Vector3.ZERO
	# Only change the integration budget at long range. Keep every open panel,
	# its velocities and collisions, including when crossing a distance boundary.
	var far:=smoothstep(8.,14.,room.eye.global_position.distance_to(parent.origin))
	var steps:=maxi(1,ceili(dt*lerpf(75.,46.,far)))
	var h:=dur/steps
	var drag:=exp(-damp*h)
	var mass:float=args.mass
	for step in (0 if snap else steps):
		var old:=shift.duplicate()
		for i in n:
			var t:=depth[i]
			var trail:=Vector3(base[i].z,0.,-base[i].x)*omega*4.
			var force:Vector3=(drive+trail)*t*t*mass
			var dv:Vector3=force+(goals[i]-shift[i])*gain*(1.8-t)
			var next:=shift[i]+(velocity[i]*drag+dv*h)*h
			shift[i]=goals[i].lerp(next,free[i])
		# Elastic connections preserve the changes of curvature in the
		# rest cloth. Resist excessive stretch more than buckling.
		for e in lengths.size():
			var a:=links[2*e]
			var b:=links[2*e+1]
			var rel:=shift[b]-shift[a]
			var chord:=base[b]-base[a]+rel
			var size:=chord.length()
			var corr:=rel*stiff
			if size>lengths[e]*1.13:
				corr+=chord*(.21*(1.-lengths[e]*1.13/size))
			shift[a]+=corr*free[a]
			shift[b]-=corr*free[b]
		for i in n:
			var dir:=normals[i]
			var d:=goals[i]-shift[i]
			var press:=maxf(0.,d.dot(dir))
			shift[i]+=dir*press*.87
			shift[i].y+=maxf(0.,d.y)*.60
			if lower:
				# Preserve a compressible contact margin; tangential motion
				# and motion away from a lower layer are not pinned.
				var under:PackedVector3Array=lower.delta_field
				var separation:=0.
				for j in 3:
					var k:=below_map[3*i+j]
					var gap:=clampf((base[i]-lower.base[k]).dot(dir)-.016,-.009,.12)
					separation=maxf(separation,(under[k]-shift[i]).dot(dir)-gap)
				# Limit tangential shear under load. A normal projection alone can
				# let the inner facing travel across the supporting pleat on a kick.
				var carrier:Vector3=(under[below_map[3*i]]+under[below_map[3*i+1]]+under[below_map[3*i+2]])/3.
				var slip:=carrier-shift[i]
				var pressure:=smoothstep(.0,.09,carrier.dot(dir)-rest_gap[i])
				if pressure>0.:
					shift[i]+=(slip-slip.limit_length(.034))*pressure*free[i]*.79
					separation=minf(separation,maxf(0.,(carrier-shift[i]).dot(dir)+.041))
				if overlap:
					for j in 3:
						var k:=adjacent[3*i+j]
						if k<0: continue
						var gap:=clampf((base[i]-overlap.base[k]).dot(dir)-.022,-.018,.10)
						var under_delta:Vector3=overlap.delta_field[k]
						separation=maxf(separation,(under_delta-shift[i]).dot(dir)-gap)
						var vertical:float=under_delta.y+overlap.base[k].y-base[i].y-shift[i].y
						if vertical>0. and gap<.025:
							shift[i].y+=minf(.015,vertical*.25)*free[i]
				shift[i]+=dir*separation*free[i]
			velocity[i]=((shift[i]-old[i])/h).limit_length(3.5)
	var local:=parent.basis.inverse()*upright
	for i in n:
		# A rod or palm presses several contacting layers in the same
		# direction. Project in the plane perpendicular to its approach,
		# even if the obstacle crossed a fold during a fast step.
		var a:=base[i]+tilt[i]+shift[i]
		for j in range(0,outer.size(),3):
			var bar:=outer[j+1]-outer[j]
			var horizontal:=Vector3(bar.x,0.,bar.z)
			var dir:=Vector3(horizontal.z,0.,-horizontal.x).normalized()
			var middle:Vector3=(outer[j]+outer[j+1])*.5-origin
			if horizontal.length()<.12:
				dir=Vector3(middle.x,0.,middle.z).normalized()
			if middle.dot(dir)<0.: dir=-dir
			var near:=Geometry3D.get_closest_point_to_segment(a,outer[j],outer[j+1])
			var rel:=a-near
			var lateral:=(rel-dir*rel.dot(dir)).length()
			var r:=outer[j+2].x
			var width:=r+(.002 if lower else .066)
			var press:=(rel.dot(dir)+width)*(1.-smoothstep(.038,.138 if lower else .184,lateral))
			var allowance:=smoothstep(.0,.12 if lower else .068,depth[i])
			if press>0. and (a-origin).dot(dir)>.05:
				var amount:=minf(press,.125)*allowance
				shift[i]-=dir*amount
				a-=dir*amount
				hit_count+=1
		delta_field[i]=shift[i]
		var pt:=base[i]+tilt[i]+shift[i]
		points[i]=world*pt
		var diff:=pt-origin-rot*(base[i]-origin)
		room.bones.set_bone_pose_position(joints[i],local*diff)

