extends "res://art_lab/old_sea/motion/cloth_surface.gd"
## 05 sample. Same panel supports and action clock as the workbench.
## Distances in metres in the fitted, upright frame. A clip does not own a fold.

var code := ""
var fit_joints := {}
var hip_fit := Transform3D.IDENTITY
var home := Vector3.ZERO
var local_anchor := PackedVector3Array()
var outward := PackedVector3Array()
var turns := PackedVector3Array()
var moving := PackedVector3Array()
var neutral := PackedVector3Array()
var motion := Vector3.ZERO
var rotation_speed := 0.0
var leg_joints := PackedVector3Array()
var previous_legs := PackedVector3Array()
var reach_ahead := PackedFloat32Array()
var grain := PackedVector3Array()
var momentum := 0.
var inertia_enabled := true
var demands := PackedVector3Array()
var squeeze := PackedFloat32Array()
var dents := PackedFloat32Array()
var release_rate := 0.
var stays := []
var carried := false

const Patch = preload("res://art_lab/old_sea/stride/contact.gd")
var bed := Patch.new()
var touches := []


func sew_order(lineup: Dictionary) -> void:
	var layers := {"C1":["B1"],"C2":["B1","C1"],"C3":["C1"],
			"C4":["C2","C1","C3"],"C5":["C4","C3"],"C6":["C1","C2"],
			"F1":["C2","C4","C6"],"G1":["C3","C6"],"G2":["C4","F1"]}
	for k in layers.get(code,[]):
		var part= lineup.get("fabric."+k)
		if part: touches.append(part.bed)


func meet(p: Vector3, normal: Vector3, load: float) -> Vector3:
	if load<=.001: return p
	var need := .0
	for other: Patch in touches:
		var margin := .010 if other.fluted else (.016 if code=="F1" else .012)
		need=maxf(need,other.clearance(p,normal,margin))
	return p+normal*minf(.038,need)*load



static func attach(room) -> String:
	var kit: Dictionary = room.data.extra
	if not kit.has("sample_05") or not room.wardrobe:
		return "需要 05 裁片和原动作"
	var lineup := {}
	var study = load("res://art_lab/old_sea/stride/rehearsal.gd")
	for record in kit.wardrobe.surfaces:
		var one = study.new()
		var issue: String = one.bind(room,record,lineup)
		if not issue.is_empty():
			return issue
		one.thread(room,kit.sample_05,lineup)
		lineup[record.key] = one
	room.wardrobe.surfaces = lineup
	room.wardrobe.advance(room,0.,true)
	return ""


func thread(room, source: Dictionary, lineup: Dictionary) -> void:
	if lower:
		lining=lineup.get("fabric.B1")
		if layer.has("bearings"):
			for row in layer.bearings:
				for k in row: bearing.append(k)
		else:
			lining=lower
			bearing=below_map
	code = layer.sample
	for record in layer.get("contact_stays",[]):
		for row in record[1]:
			stays.append([lineup[record[0]],int(row[0]),float(row[1]),
					PackedInt32Array(row[2]),PackedFloat32Array(row[3])])
	sew_order(lineup)
	leading={"C1":108.,"C2":88.,"C3":81.,"C4":72.,"C5":113.,"C6":83.,"F1":69.}.get(code,115.)
	facing={"C1":1.,"C2":-1.,"C3":.88,"C4":-.82,"C5":-.37}.get(code,0.)
	load_n.resize(base.size())
	tilted.resize(base.size())
	for key in source.inverse:
		fit_joints[key] = room.bones.get_bone_global_rest(room.lookup[key]).affine_inverse() * room.wardrobe._fit_basis(source.inverse[key])
	hip_fit = fit * room.bones.get_bone_global_rest(anchor)
	home = hip_fit.origin
	for p in base:
		local_anchor.append(hip_fit.affine_inverse()*p)
		var x := home.x*smoothstep(.11,.93,p.y)
		var dir := Vector3(p.x-x,0.,p.z+.037).normalized()
		outward.append(dir)
		turns.append(Vector3(dir.z,0,-dir.x))
	moving.resize(base.size())
	neutral.resize(base.size())
	demands.resize(base.size())
	squeeze.resize(base.size())
	dents.resize(base.size())
	leg_joints.resize(8)
	reach_ahead.resize(8)
	if code=="B1" and layer.has("paper_uv"):
		for row in layer.paper_uv:
			grain.append(Vector3(row[0],0.,row[1]).normalized())
	weave()
	read_route()
	measure_bend()


func legs(room, inv: Transform3D, h: float, reset: bool) -> void:
	previous_legs=leg_joints.duplicate()
	var ix := 0
	for side in ["Left","Right"]:
		for name in ["UpLeg","Leg","Foot","ToeBase"]:
			leg_joints[ix] = inv * room.pose(side+name).origin
			var vel := (leg_joints[ix].z-previous_legs[ix].z)/h
			reach_ahead[ix]=0. if reset else clampf(vel*.014,0.,.047)
			ix += 1


# Local tangent estimates from the panel neighbours. The normal moves with
# the tilted support. Computing these weights once preserves the fitted folds.
var row_start := PackedInt32Array()
var near_id := PackedInt32Array()
var slopes := PackedVector2Array()
var plane := []


func weave() -> void:
	var rows := []
	for i in base.size(): rows.append([])
	for e in lengths.size():
		var a := links[2*e]
		var b := links[2*e+1]
		rows[a].append(b)
		rows[b].append(a)
	for i in base.size():
		var n := outward[i]
		# Estimate the bearing across a fold, not along its alternating lips.
		if base[i].y<1.04:
			var u := 3.*n
			for j in rows[i]: u+=outward[j]
			n=u.normalized()
			outward[i]=n
		var up := Vector3.UP
		if layer.has("cut_normal"):
			n=_v(layer.cut_normal[i]).normalized()
			if absf(n.y)>.94: up=Vector3.FORWARD
		var tangent := up.cross(n).normalized()
		up=n.cross(tangent)
		plane.append(Basis(tangent,up,n))
		row_start.append(near_id.size())
		var row: Array = rows[i]
		var sxx := .00018
		var syy := .00018
		var sxy := 0.
		for j in row:
			var d := base[j]-base[i]
			var x := d.dot(tangent)
			var y := d.dot(up)
			sxx+=x*x
			sxy+=x*y
			syy+=y*y
		var det := sxx*syy-sxy*sxy
		for j in row:
			var d := base[j]-base[i]
			var x := d.dot(tangent)
			var y := d.dot(up)
			near_id.append(j)
			slopes.append(Vector2(syy*x-sxy*y,sxx*y-sxy*x)/det)
	row_start.append(near_id.size())


func tucked_edge(belt: Basis) -> void:
	# A fitted bearing reads the same eight local frames as the underlying
	# mesh. It can press through the small folded seam but cannot drag a
	# separated lip around. Velocity and binding belong to the top piece.
	for stay in stays:
		var under=stay[0]
		var i: int=stay[1]
		var indices: PackedInt32Array=stay[3]
		var shares: PackedFloat32Array=stay[4]
		var p := base[i]
		var flat := home+belt*(p-home)
		var support := Vector3.ZERO
		var dir := Vector3.ZERO
		for j in indices.size():
			var k := indices[j]
			var f: Basis=under.tilted[k]
			support+=(under.moving[k]+f*(p-under.base[k]))*shares[j]
			dir+=(f*outward[i])*shares[j]
		dir=dir.normalized()
		var loading := smoothstep(.001,.035,support.distance_to(flat))
		var crossing: bool=code=="C4" and under.code=="C3"
		var relief := .002 if code=="C3" else (.011 if code=="C5" else (.014 if crossing else .008))
		var cap := smoothstep(1.027,.979,p.y)*smoothstep(.755,.875,p.y)
		var diff := support-moving[i]
		var depth_ := diff.dot(dir)
		var slip := diff-dir*depth_
		var force: float=stay[2]*cap*(1.-smoothstep(.052,.123,slip.length()))
		var touch := clampf(relief*loading+depth_,0.,.037)
		if crossing: touch+=smoothstep(.024,.119,moving[i].distance_to(flat))*.003
		var correction := dir*touch*force
		if code=="C5":
			correction+=slip*force*smoothstep(.763,.931,p.y)*.68
		var load_x := squeeze[i]
		if load_x>.001:
			correction.x*=1.-smoothstep(.01,.49,load_x)
			correction.y*=1.-load_x
			correction.z*=1.-load_x
		moving[i]+=correction


func fit_bones(room, world: Transform3D, local: Basis) -> void:
	# Sewn edges under the sash use the same rigid frame as the sash.
	# Motion leaves the waist along the warp, including the local tangent.
	var at_waist := code=="B1" or code.begins_with("C")
	var belt := local.transposed()*hip_fit.basis.transposed()
	for i in base.size():
		var p := base[i]
		if at_waist and p.y>.930:
			var joint := smoothstep(.930,1.004,p.y)
			moving[i]=moving[i].lerp(home+belt*(p-home),joint)
			squeeze[i]*=1.-joint
	if carried and not stays.is_empty(): tucked_edge(belt)
	for i in base.size(): delta_field[i]=moving[i]-base[i]
	for i in base.size():
		var rest: Basis = plane[i]
		var across := rest.x
		var up := rest.y
		for j in range(row_start[i],row_start[i+1]):
			var diff := delta_field[near_id[j]]-delta_field[i]
			across += diff*slopes[j].x
			up += diff*slopes[j].y
		var n := across.cross(up)
		var turn := Basis.IDENTITY
		if n.length_squared()>.001:
			n=n.normalized()
			up=up.normalized()
			turn=Basis(up.cross(n),up,n)*rest.transposed()
		var depth_scale := 1.-squeeze[i]
		if depth_scale<1.:
			turn=turn.slerp(Basis.IDENTITY,.76*squeeze[i])
		if pinch>0. and contact_mix[i]>0.:
			turn=turn.slerp(flatten,contact_mix[i])
		if at_waist and base[i].y>.924:
			turn=turn.slerp(belt,smoothstep(.947,1.005,base[i].y))
		tilted[i]=turn
		var q := local*turn*hip_fit.basis
		var size := Vector3(depth_scale,1.,1.)
		room.bones.set_bone_pose_scale(joints[i],size)
		points[i]=world*moving[i]
		room.bones.set_bone_pose_position(joints[i],local*(moving[i]-home)-q*(size*local_anchor[i]))
		room.bones.set_bone_pose_rotation(joints[i],q.orthonormalized().get_rotation_quaternion())
	if code.begins_with("C") or code in ["B1","F1"]:
		bed.lay(moving,tilted,outward,code=="B1")


# An obstacle lifts a local run of grain. Measure along it from the waist
# to contact. Beyond the tangent the remaining length drops under gravity.
func arc(length: float, distance: float, rise: float) -> Vector2:
	if distance<=.0: return Vector2.ZERO
	var span := maxf(.15,sqrt(distance*distance+rise*rise))
	var held := minf(length,span)
	var slack := maxf(length-span,0.)
	# Ease the bend and let the free end fall away from the tangent.
	var turn := .07
	var d := absf(span-length)
	if d<turn: held-=(turn-d)*(turn-d)/(.04+4.*turn)
	var s := distance/span
	return Vector2(s*(held-.14*slack*smoothstep(.0,.20,slack)), (1.-rise/span)*held)


func drive_lining(i: int) -> Vector3:
	var p := base[i]
	var y := p.y
	if y>=1.013: return Vector3.ZERO
	var dir := outward[i]
	if grain.size():
		dir=dir.lerp(grain[i],.77*smoothstep(.928,.432,p.y)).normalized()
	var best := 0.
	var back := 0.
	var up := 0.
	var side := 0.
	var soft := smoothstep(.88,.38,y)
	var tow := .0
	for j in [0,4]:
		var hip := leg_joints[j]
		var knee := leg_joints[j+1]
		var ankle := leg_joints[j+2]
		var tip := leg_joints[j+3]
		var local_x := dir.x if j==0 else -dir.x
		var wing := 1.-.92*smoothstep(.22,.98,-local_x)
		var face := smoothstep(-.095,.63,dir.z+.20*local_x)*wing
		var rear := smoothstep(-.14,.58,-dir.z+.19*local_x)*wing
		var arriving := knee.z+reach_ahead[j+1]
		var k := smoothstep(-.026,.113,arriving)
		var toe := smoothstep(.129,.316,tip.z)
		var h := smoothstep(.114,.306,-ankle.z)
		var lead := arc(1.013-y,arriving-.061,.914-knee.y)*k
		lead.x+=k*.018*smoothstep(1.015,.887,y)*(1.-soft)
		var reach := arc(.99-y,maxf(ankle.z-.052,tip.z-.195),.913-ankle.y)*toe
		var heel := arc(maxf(.0,.942-y),maxf(-ankle.z,-tip.z*.97)-.120,.833-ankle.y)*h
		# The hem can ride *over* a swept calf and release the heel.
		# Locate the loaded arc on the cloth by measuring the leg across
		# the back of the actual pattern. The opposite folds hang loose.
		var cloth := clampf((.962-y)/.826,0.,1.)
		var release := smoothstep(.078,.438,-ankle.z)*smoothstep(.076,.207,ankle.y)
		var across := absf((dir.x*.215+.017)-ankle.x)
		var patch := 1.-smoothstep(.081,.254,across)
		var exit := smoothstep(.12,.78,-dir.z)*patch*release
		var heel_on := maxf(.0,maxf(-ankle.z,-tip.z*.97)-.120)
		var depth1 := maxf(-knee.z-.053,heel_on-.177*release)
		var crest := maxf(.0,ankle.y-.101)+.106*release
		var drop := smoothstep(.53,.78,-dir.z)
		var trail_shape := cloth*(.74+.26*cloth)
		heel.x=lerpf(heel.x,depth1*trail_shape,release)
		heel.y=lerpf(heel.y,crest*cloth*(.217+.783*cloth),release)
		# Only the part reaching the heel is carried to its full height.
		# Extra length travels backwards past the heel instead of folding
		# up into the small of the back.
		var loft := clampf(crest/.52,0.,1.)
		var swept := maxf(.0,cloth-.248)
		heel.x+=momentum*swept*(.140+.10*loft)*(.59+.41*release)
		heel.y-=momentum*smoothstep(.757,1.,cloth)*release*maxf(0.,.098*loft)
		var edge_hold := maxf(rear*(1.-.29*release),exit*drop)
		# Load transfers from the raised heel into the hanging length.
		# The top rests on the hip. Light on the waistband must not
		# show another ledge each time the heel lifts.
		var free_back := smoothstep(.946,.618,y)
		var seat := lerpf(1.,.138+.862*free_back,release)
		rear=edge_hold*seat
		var trail := arc(maxf(.0,.966-y),-knee.z-.052,.873-knee.y)*smoothstep(.058,.149,-knee.z)
		var loose := smoothstep(.636,.137,p.y)
		var stream := momentum*loose*loose
		var fwd := maxf(lead.x-.165*stream,reach.x-.158*stream)*face
		var aft := maxf(heel.x,trail.x)*rear
		# A rising knee tensions the lower length before a shoe
		# reaches it. Pull on the leg side and keep the rear free.
		var fasten := smoothstep(-.025,.32,arriving)
		var run := smoothstep(.578,.191,y)*smoothstep(-.18,.51,dir.z)
		var roll := run*smoothstep(-.47,.68,local_x)*fasten
		tow=maxf(tow,roll)
		best=maxf(best,fwd)
		back=maxf(back,aft)
		var rise := maxf(lead.y,reach.y)+stream*(.041+.038*toe+.022*k)
		up=maxf(up,maxf(rise*face,maxf(heel.y,trail.y)*rear))
		side+=soft*wing*.07*((knee.x-hip.x)*k+(ankle.x-hip.x)*h)
	if best+back>.003: hit_count+=1
	var end := smoothstep(.71,.12,p.y)
	var sweep_back := end*end*momentum*maxf(0.,1.-absf(dir.z))
	var waft := end*momentum*smoothstep(.25,.96,absf(dir.x))
	var draft := (.068*sweep_back+.072*waft)*(1.-tow)
	var load := maxf(best,tow*.165*momentum)
	return Vector3(side,up+sweep_back*.055,load-back-draft)


# Swept clearance of the fitted thigh, calf, instep and raised shoe. The
# starting shell was measured on the original 05 body and the two L12 lasts.
# Work on the nearer side. A leg can cross the centre without swapping cloth.
var shoe := PackedVector3Array()
var stick_a := Vector3.ZERO
var stick_b := Vector3.ZERO
var staff_load := 0.
var elbow := Vector3.ZERO
var wrist := Vector3.ZERO
var finger := Vector3.ZERO


func prepare(room, inv: Transform3D) -> void:
	shoe.clear()
	for side in ["Left","Right"]:
		shoe.append(inv*room.landmark(side+".heel"))
		shoe.append(inv*room.landmark(side+".ball"))
		shoe.append(inv*room.landmark(side+".toe"))
	stick_a=inv*room.landmark("rod")
	stick_b=inv*room.landmark("finial")
	staff_load=maxf(smoothstep(.006,.125,stick_a.distance_to(Vector3(-.23446,.00106,.10654))),
			smoothstep(.005,.15,leg_joints[6].distance_to(Vector3(-.0963,.0769,-.015)) ))
	elbow=inv*room.pose("LeftForeArm").origin
	wrist=inv*room.pose("LeftHand").origin
	finger=inv*room.pose("LeftHandMiddle3").origin


func body_press(i: int, p: Vector3) -> Vector3:
	if p.y>1.005: return p
	var normal := outward[i]
	for j in [0,4]:
		var hip := leg_joints[j]
		var knee := leg_joints[j+1]
		var ankle := leg_joints[j+2]
		var sign_x := 1. if j==0 else -1.
		var rest_k := Vector3(.116,.490,-.060) if j==0 else Vector3(-.077,.488,.043)
		var rest_a := Vector3(.098,.077,-.102) if j==0 else Vector3(-.096,.077,-.015)
		var load := smoothstep(.005,.042,maxf(knee.distance_to(rest_k),ankle.distance_to(rest_a)*.61))
		if load<.0001: continue
		var outward_side := sign_x*normal.x
		if normal.z>.004 and p.y<knee.y+.205:
			# Carry the tangent over the kneecap from thigh to shin.
			# The advancing shank is already in reach before it crosses
			# the front seam. The knee can pass the other one freely.
			var fraction := clampf((knee.y-p.y)/maxf(.086,knee.y-ankle.y),0.,1.)
			var above := clampf((p.y-knee.y)/maxf(.13,hip.y-knee.y),0.,1.)
			var front := knee.lerp(ankle,fraction).lerp(hip,above)
			var ahead := lerpf(reach_ahead[j+1],reach_ahead[j+2],fraction)
			var delta := Vector2(p.x-front.x,p.y-front.y).length()
			var cover := smoothstep(.016,.40,normal.z)*smoothstep(.169,.035,delta)
			var extent := smoothstep(knee.y+.205,knee.y+.061,p.y)
			var approach := smoothstep(-.087,.108,front.z+ahead)
			var thickness := lerpf(.092,.059,smoothstep(.04,.48,fraction))
			var face := front.z+thickness+.27*ahead*(1.-smoothstep(.034,.227,front.z))
			p.z+=maxf(0.,face-p.z)*cover*load*extent*approach
			# A taut warp bridges the hollow below the knee. Retain
			# slack proportional to the remaining drop rather than
			# pushing the entire length along with the kneecap.
			var below := knee.y-p.y
			var thick := maxf(0.,.082-absf(knee.x-p.x)*.28)
			var reach := knee.z+thick+.36*reach_ahead[j+1]-.62*absf(below)
			var fall := smoothstep(-.051,.035,below)
			var leg_side := smoothstep(.181,.057,absf(knee.x-p.x))
			var fold := smoothstep(.025,.398,normal.z)
			var arriving := smoothstep(-.081,.135,knee.z+reach_ahead[j+1])
			p.z+=maxf(0.,reach-p.z)*fall*leg_side*fold*load*arriving
		# The foot can pass *outwards* as well as forwards. Keep the grain
		# on the same side of that swept plane even after crossing the fold.
		if outward_side>.23:
			var entry := smoothstep(.954,.535,p.y)
			var end := smoothstep(knee.y+.06,ankle.y,p.y)
			var travel := lerpf(knee.x-rest_k.x,ankle.x-rest_a.x,end)*sign_x
			var bleed := smoothstep(.23,.90,outward_side)*entry
			var wash := 1.-.58*smoothstep(.114,.283,absf(p.z-lerpf(knee.z,ankle.z,end)))
			p.x+=sign_x*maxf(0.,travel+.013*load)*bleed*wash
		var a := Geometry3D.get_closest_point_to_segment(p,hip,knee)
		var t := a.distance_to(hip)/.43
		var r := .105-.032*smoothstep(.26,.94,t)+.012*smoothstep(.74,.96,t)
		a.z+=.019*smoothstep(.03,.36,t)*(1.-smoothstep(.55,1.,t))
		var d := p-a
		# A broad contact kernel anticipates the interpolation across the
		# nearest eight influences. It has no force in the unloaded pose.
		var dist := d.length()
		if dist<r+.031:
			var away := (d.normalized()+normal*.48).normalized()
			var side := maxf(0.,sign_x*normal.x)
			if p.y<.89 and side>.5: away.x+=sign_x*.36
			var amount := maxf(0.,r+.017-dist)
			var weight := smoothstep(.982,.867,p.y)*load
			p+=away.normalized()*amount*weight
		if p.y>knee.y+.14 and p.y>ankle.y+.145: continue
		a=Geometry3D.get_closest_point_to_segment(p,knee,ankle)
		t=clampf(a.distance_to(knee)/.413,0.,1.)
		a.x+=sign_x*.008
		a.z-=.018*smoothstep(0.,.26,t)*(1.-smoothstep(.56,.94,t))
		d=p-a
		r=.081-.024*smoothstep(.46,.92,t)
		dist=d.length()
		if outward_side>.34 and p.y<knee.y+.045 and p.y>ankle.y-.042:
			# The valleys of a deep pleat cross the shin obliquely. A
			# radial correction alone can send them to the back of the
			# leg. Conserve the ordering of the outer face across it.
			var close := smoothstep(.157,.072,Vector2(d.z,d.y).length())
			var lane := smoothstep(.34,.82,outward_side)*smoothstep(.041,.197,knee.z)
			var span := r+.032-.77*minf(.108,d.z*d.z/.151)
			p.x+=sign_x*maxf(0.,span-d.x*sign_x)*lane*close*load
			d=p-a
			dist=d.length()
		if dist<r+.016:
			var way := d.normalized()+normal*.74
			way.x+=sign_x*.52*smoothstep(.28,.92,outward_side)
			p+=way.normalized()*(r+.016-dist)*load
		var s := 0 if j==0 else 3
		if p.y>ankle.y+.18: continue
		var bottom := shoe[s]
		var tip := shoe[s+2]
		var axis := tip-bottom
		var spine := (ankle+bottom)*.5
		var toe := shoe[s+1].lerp(tip,1.3)
		var cap := Geometry3D.get_closest_point_to_segment(p,spine-axis*.12,toe)
		d=p-cap
		dist=d.length()
		if dist<.105:
			# Blend from a downward-facing toe to a swept heel.
			var over := Vector3(normal.x*.48,.65,-.8)
			var near := normal.lerp(over,smoothstep(.142,.342,-ankle.z))
			p+=(d.normalized()+near*1.07).normalized()*(.105-dist)*load
	return p


func palm_press(p: Vector3) -> Vector3:
	if p.x<.117 or p.y<finger.y-.05: return p
	var arm := Geometry3D.get_closest_point_to_segment(p,elbow,wrist)
	var hand := Geometry3D.get_closest_point_to_segment(p,wrist,finger)
	var at := arm.distance_to(wrist)
	var r := lerpf(.023,.040,smoothstep(0.,.156,at))
	var weight := 1.-smoothstep(.017,.070,Vector2(arm.y-p.y,arm.z-p.z).length())
	var press := maxf(0.,r-(arm.x-p.x))*weight
	weight=1.-smoothstep(.020,.057,Vector2(hand.y-p.y,hand.z-p.z).length())
	press=maxf(press,(.025-(hand.x-p.x))*weight)
	var hip := leg_joints[0]
	var across := Vector2((p.y-hip.y)*.57,(p.z-hip.z-.007)*.78)
	var inside := hip.x+sqrt(maxf(0.,.086*.086-across.length_squared()))
	# The palm can catch a fold against the iliac crest. Compress the fold
	# only up to the available span of that particular grip.
	p.x-=minf(maxf(0.,p.x-inside),minf(press,.041))
	return p


# The shin can carry several pleats against the staff at once. Fit
# cross-sections from the outside of R14b rather than giving a circular
# knee capsule the rest clearance of a free hem. Each tuple measures
# distance down the shin, posterior offset and lateral radius (metres).
const CALF := [
	Vector3(.010,.013,.052), Vector3(.047,.019,.056),
	Vector3(.077,.025,.061), Vector3(.105,.030,.063),
	Vector3(.140,.031,.061), Vector3(.180,.027,.056),
	Vector3(.220,.020,.049), Vector3(.270,.013,.040),
	Vector3(.320,.009,.034)
]
var pinch := 0.
var pinch_at := Vector3.ZERO
var compressed_depth := 0.
var press_plane := Vector3.ZERO
var flatten := Basis.IDENTITY
var contact_mix := PackedFloat32Array()


func measure_stack(h: float, snap: bool) -> void:
	# The compressed fold retains curvature while it slides out.
	# Track the free recovery on the shaft so the return lip and
	# lining cannot pop back to their separate targets in one step.
	if snap or not inertia_enabled:
		pinch=0.
	elif pinch>0.:
		pinch*=exp(-h*4.1)
		pinch_at=Geometry3D.get_closest_point_to_segment(pinch_at,stick_a,stick_b)
		var axis := stick_a.direction_to(stick_b)
		var lateral := (Vector3.RIGHT-axis*axis.x).normalized()
		press_plane=press_plane.lerp(lateral,1.-exp(-h*28.)).normalized()
		flatten=Basis(Quaternion(hip_fit.basis.x.normalized(),press_plane))
		compressed_depth=lerpf(compressed_depth,.035,1.-exp(-h*20.))
		if pinch<.01 or pinch_at.distance_to(leg_joints[5])>.48: pinch=0.
	contact_mix.resize(base.size())
	contact_mix.fill(0.)
	var knee := leg_joints[5]
	var down := knee.direction_to(leg_joints[6])
	var back := Vector3.RIGHT.cross(down).normalized()
	# Blend centres to keep the pressure continuous as the shank rolls.
	var centre_sum := Vector3.ZERO
	var normal_sum := Vector3.ZERO
	var density := 0.
	var gap := .05
	for section: Vector3 in CALF:
		var c := knee+down*section.x+back*section.y
		var q := Geometry3D.get_closest_point_to_segment(c,stick_a,stick_b)
		var clearance := c.distance_to(q)-section.z
		if clearance>=.05 or q.x>=c.x: continue
		gap=minf(gap,clearance)
		var w := (.05-clearance)*(.05-clearance)
		centre_sum+=q*w
		normal_sum+=(c-q)*w
		density+=w
	if density<.0000001: return
	var opposed := normal_sum.normalized()
	var load := smoothstep(.050,.039,gap)*smoothstep(.48,.74,opposed.x)
	if load<pinch or load<=0.: return
	pinch=load
	pinch_at=centre_sum/density
	press_plane=opposed
	flatten=Basis(Quaternion(hip_fit.basis.x.normalized(),press_plane))
	# Keep the inner face clear of the skin while the folded layers
	# flatten between shin and staff. Reopen outside the narrow contact.
	compressed_depth=clampf(gap-.004,.018,.030)


func share_space(i: int, p: Vector3) -> Vector3:
	if pinch==0.: return p
	var dist := pinch_at.distance_to(p)
	if dist>.245: return p
	var side := (p-pinch_at).dot(press_plane)
	var t := pinch*smoothstep(.245,.121,dist)*smoothstep(.090,.059,side)
	t*=smoothstep(-.08,-.019,side)
	if t<=0.: return p
	# The two faces approach the same tangent plane. Give each
	# layer a separate coordinate on its normal, then turn the
	# compressed axis of its skin influences towards that normal.
	var depth := 1. if code=="B1" else (.77 if code=="C1" else (.52 if code=="C2" else 0.))
	var inner_x := .013+(compressed_depth-.013)*depth
	p+=press_plane*(inner_x-side)*t
	contact_mix[i]=t
	squeeze[i]=maxf(squeeze[i],.994*t)
	return p


func staff_press(i: int, p: Vector3, allowance: float) -> Vector3:
	var pressed := indent(i,p,allowance)
	# The free corner can be swept aside and only then uncurl. A deep
	# crease close to the lining has less free length to give back.
	var span := .0 if code=="B1" else (.011 if code in ["C1","C2"] else (.013 if code in ["C4","C5"] else .021))
	var old := minf(dents[i]*release_rate,span)
	dents[i]=maxf(0.,pressed.x-p.x)
	if old>dents[i]:
		pressed.x=p.x+old
		dents[i]=old
	return share_space(i,pressed)


func indent(i: int, p: Vector3, allowance: float) -> Vector3:
	var q := Geometry3D.get_closest_point_to_segment(p,stick_a,stick_b)
	var diff := p-q
	var d := Vector2(diff.z,diff.y).length()
	if d>.241 or diff.x>.062 or p.x>home.x: return p
	var loaded := maxf(staff_load,1.-smoothstep(.012,.033,diff.length()))
	if loaded<.00001: return p
	var inner := code=="B1"
	var wrap := code=="C1"
	var mantle := code=="F1" or code=="C5"
	var middle := code=="C2"
	var wing := code=="C4"
	var in_stack := inner or wrap or middle or wing or mantle
	# A rod caught on nested folds makes a broad dent on the inside,
	# narrowing towards the outside. Leave the valley behind either lip
	# free once the rod has passed. Calf and iliac crest limit that dent.
	var apex := .092 if inner else (.085 if middle else (.071 if wing else .060))
	var rim := .188 if inner else (.170 if middle else (.146 if wing else .130))
	# Tension spreads laterally through a long edge before the pole
	# reaches the middle of that fold. Side arcs outside the swept shaft
	# have more cloth to move than crests resting near the body.
	var arc_width := smoothstep(-.003,-.089,diff.x)
	rim+=arc_width*(.089 if mantle else (.084 if wing else .061))
	if wrap:
		apex=.090
		rim=.200+.071*arc_width
	var field := (1.-smoothstep(apex,rim,d))*loaded
	var band := smoothstep(minf(rim-.027,.112),apex-.021,d)*loaded
	var thigh := smoothstep(.683,.834,p.y)
	var depth1 := .030 if inner else (.0235 if middle else (.0181 if wing else .0155))
	if inner: depth1-=.004*thigh
	elif wrap: depth1=.0277-.0035*thigh
	elif middle: depth1-=.0016*thigh
	elif wing: depth1+=.0019*thigh
	var room := 0.
	if p.y<leg_joints[5].y+.136 and d>.019:
		var bone := Geometry3D.get_closest_point_to_segment(p,leg_joints[5],leg_joints[6])
		var bend := smoothstep(.019,.079,d)*smoothstep(leg_joints[5].y+.136,leg_joints[5].y-.03,p.y)
		var span := .093-.031*smoothstep(.2,.40,leg_joints[5].distance_to(bone))
		var dz := Vector2(p.z-bone.z+.016,p.y-bone.y)
		var margin := bone.x-.011-sqrt(maxf(0.,span*span-dz.length_squared()*.68))
		room=clampf(margin-(q.x+.023),-.029,0.)*bend
		room*=smoothstep(.91,.68,p.y)
	if in_stack:
		var ramp := smoothstep(.057,.164,d) if wing else smoothstep(.041,.132,d)
		var retreat := (.009*ramp if wing else (.021*ramp if mantle else 0.))*(1.-.42*arc_width)
		var limit := depth1+room-retreat
		if inner: limit-=.004*smoothstep(.016,.069,d)*smoothstep(.710,.49,p.y)
		if middle: limit-=.006*smoothstep(.021,.087,d)*smoothstep(.710,.49,p.y)
		# Under the curved region of the return the interpolated
		# surface can bow between two supports. Reserve the same
		# bending allowance for the three pressed layers. It fades
		# away at the thigh, the free hem and outside the pressure.
		if inner or wrap or middle:
			var bend := smoothstep(.252,.384,p.y)*smoothstep(.742,.535,p.y)
			limit+=.0026*bend*(1.-smoothstep(.048,.118,d))
		if wing: limit-=.006*smoothstep(.021,.070,d)*(1.-.63*thigh)
		var press := maxf(0.,minf(.12,limit-diff.x))*field
		var touch := smoothstep(.046,.018,diff.x)*smoothstep(-.043,-.093,p.x)
		squeeze[i]=field*touch*(.94 if inner else .90)
		if press>0.:
			hit_count+=1
			p.x+=press
		if not inner: p.x=lerpf(p.x,q.x+limit,band*touch)
		return p
	p.x+=maxf(0.,allowance-diff.x)*field
	return p


func spread(n: int) -> void:
	# Shear is shared along the connected panel. Short folds can open
	# before meeting the stretch limit. Never join opposite hems.
	for i in n: delta_field[i]=moving[i]-neutral[i]
	for e in lengths.size():
		var a := links[2*e]
		var b := links[2*e+1]
		var u := delta_field[b]-delta_field[a]
		var span := neutral[b]-neutral[a]+u
		var stretch := span.length()
		var transfer := u*.048
		if stretch>lengths[e]*1.33:
			transfer+=span*(.126*(1.-lengths[e]*1.33/stretch))
		delta_field[a]+=transfer*free[a]
		delta_field[b]-=transfer*free[b]


# Transport the contact patch of the piece underneath, including its
# current tilt. Keep the free panel's own tangential velocity on release.
var tilted := []
var load_n := PackedVector3Array()
var lining: RefCounted
var bearing := PackedInt32Array()
var leading := 0.
var facing := 0.


var tracks := []
var axis_x := PackedFloat32Array()
var axis_z := PackedFloat32Array()
var aspect := PackedFloat32Array()
var sweep := PackedFloat32Array()
var climb := PackedFloat32Array()
var sliding := 0.
var slip_rate := 0.


func read_route() -> void:
	if not layer.has("travel"): return
	for row in layer.grain:
		axis_x.append(row[0])
		axis_z.append(row[1])
		aspect.append(row[2])
		sweep.append(row[3])
		climb.append(row[4])
	for row in layer.travel:
		var column := PackedInt32Array()
		for set_ in row:
			for id in set_: column.append(id)
		tracks.append(column)


func slide_speed(speed: Vector3, h: float, snap: bool) -> void:
	var side := 1. if facing>=0. else -1.
	var knee := leg_joints[1] if side>0. else leg_joints[5]
	var shin := leg_joints[2] if side>0. else leg_joints[6]
	var ram := maxf(0.,speed.z)
	var lift := smoothstep(.06,.33,maxf(knee.z,shin.z*.8))
	var bend := side*rotation_speed*.054
	var target := clampf(ram*.149+lift*.26+bend,0.,1.)
	if snap:
		sliding=target
		slip_rate=0.
		return
	var k := leading*1.03
	var h0 := h/3.
	for j in 3:
		slip_rate+=((target-sliding)*k-slip_rate*sqrt(k)*1.21)*h0
		sliding=clampf(sliding+slip_rate*h0,0.,1.)


func glide(i: int) -> void:
	var angle := sliding*sweep[i]
	if absf(angle)<.0001:
		link_support(i,lining,bearing,false,base[i])
		return
	var p := base[i]
	var sn := sin(angle)
	var cs := cos(angle)
	var x := p.x-axis_x[i]
	var z := p.z-axis_z[i]
	var anchor_at := Vector3(axis_x[i]+x*cs+z*sn/aspect[i],
			p.y+climb[i]*sliding,axis_z[i]+z*cs-x*sn*aspect[i])
	var t := sliding*(tracks.size()-1)
	var j := mini(tracks.size()-2,floori(t))
	link_support(i,lining,tracks[j],false,anchor_at,angle)
	var push := demands[i]
	var dir := load_n[i]
	link_support(i,lining,tracks[j+1],false,anchor_at,angle)
	demands[i]=push.lerp(demands[i],t-j)
	load_n[i]=dir.lerp(load_n[i],t-j).normalized()


func link_support(i: int, under, ids: PackedInt32Array, seam: bool, p: Vector3, angle:=0.) -> void:
	var ref := outward[i].rotated(Vector3.UP,angle)
	var carry := Vector3.ZERO
	var dir := Vector3.ZERO
	var weight := 0.
	var extent := -1.
	var closest := .5
	for j in 3:
		var k := ids[3*i+j]
		if k<0: continue
		var rel: Vector3 = p-under.base[k]
		var wt := 1./(.0015+rel.length_squared())
		closest=minf(closest,rel.length())
		var r: Basis = under.tilted[k]
		var lift: Vector3 = under.moving[k]-under.base[k]+(r*rel-rel)*.77
		weight+=wt
		carry+=lift*wt
		dir+=(r*ref)*wt
		extent=maxf(extent,lift.dot(ref))
	if weight<=0. or (seam and closest>.098): return
	carry/=weight
	dir=dir.normalized()
	dir=ref.lerp(dir,.50).normalized()
	var tight := maxf(0.,extent-carry.dot(ref))
	var delta := p+carry-neutral[i]
	var relief := smoothstep(.006,.076,delta.length())*smoothstep(1.04,.92,p.y)
	var bump := clampf(tight*.68,.0,.020)
	# A bearing fold is pressed over a patch. Its neighbours can have
	# opposite slopes. Preserve the crest only while the thigh loads it.
	if not seam:
		var crease := clampf(.017-rest_gap[i],.0,.013)
		bump+=relief*crease*.78
		# An edge moving across a sharp fluting needs to bear on its
		# crest until the entire contact patch has cleared it.
		if code in ["C1","C2"] and absf(angle)>.016:
			var drift := smoothstep(.016,.84,absf(angle))*smoothstep(.916,.635,p.y)
			var rolled := absf(dir.x)
			bump+=drift*(.004+.012*rolled)
		if code=="F1":
			var tow := smoothstep(.054,.29,delta.length())*smoothstep(.962,.724,p.y)
			bump+=tow*.006
		if code=="C3": bump+=.005*relief*sliding
	if seam:
		var influence := 1.-smoothstep(.041,.098,closest)
		var press := delta-demands[i]
		var normal := load_n[i]
		var separation := (press-normal*press.dot(normal)).length()
		influence*=1.-smoothstep(.054,.142,separation)
		var bias := minf(.042,maxf(0.,press.dot(normal)+bump*.28))
		var friction := (press-normal*press.dot(normal)).limit_length(.055)
		demands[i]+=(normal*bias+friction*.22)*influence
	else:
		demands[i]=delta+dir*bump
		load_n[i]=dir


func train(h: float, active: bool, snap: bool, contacts: bool,
		pelvis: Transform3D, force: Vector3) -> void:
	var n := base.size()
	var step := maxi(1,ceili(h*70.))
	var sub := h/step
	for i in n:
		var p := base[i]
		var t := depth[i]
		var a := free[i]
		var dir := outward[i]
		var start := p.lerp(pelvis*p,smoothstep(.56,.985,p.y))
		neutral[i]=start
		demands[i]=Vector3.ZERO
		load_n[i]=dir
		if contacts and active and (code!="F1" or p.y<1.045):
			if tracks.is_empty(): link_support(i,lining,bearing,false,base[i])
			else: glide(i)
			if lower!=lining: link_support(i,lower,below_map,true,base[i])
			if overlap: link_support(i,overlap,adjacent,true,base[i])
		demands[i]*=smoothstep(1.025,.966,p.y)
		var carrier := demands[i]
		var normal := load_n[i]
		var lip := smoothstep(.10,.82,dir.z)
		var open := facing*lip*a*smoothstep(.99,.55,p.y)
		# When a knee loads the two free lips, they slip to opposite sides.
		var pull := open*minf(.024,maxf(0.,carrier.z)*.10)
		var draft := (force+rotation_speed*turns[i]*3.1)*t*t*a
		var side_travel := pull*maxf(.15,absf(dir.z))
		var target := carrier+Vector3(side_travel,absf(pull)*.58,0.)
		if code=="F1":
			# The waist catches the mantle. The corner beyond it lies
			# outside the heel arc. It can stream behind and fall lower.
			var tail := smoothstep(1.022,.506,p.y)*smoothstep(-.018,-.184,p.x)
			var stream := momentum*tail
			var at_back := smoothstep(-.084,-.187,p.z)
			# Feed spare length down the back instead of collecting it
			# above the pelvis. A rolling fold can slip down a steeper
			# contact normal while the hem is still travelling out.
			var drape_load := smoothstep(.989,.727,p.y)*at_back
			var overhang := smoothstep(.865,.499,p.y)
			target.z-=.176*stream*overhang+.067*momentum*overhang*at_back
			var over_heel := smoothstep(.036,.166,target.y)*at_back
			target.z-=.025*over_heel*momentum*overhang
			target.y-=minf(.135*tail+.064*drape_load,maxf(.0,target.y)*(.68-.37*over_heel))*momentum
			carrier=target
		var d := shift[i]
		var u := velocity[i]
		if not active:
			d=Vector3.ZERO
			u=Vector3.ZERO
		elif snap:
			d=target
		else:
			var gain := lerpf(355.,leading*1.28,t)
			var drag := sqrt(gain)*1.42
			for j in step:
				u+=((target-d)*gain+draft-u*drag)*sub
				d+=u*sub
			var slip := d-target
			var amount := slip.dot(normal)
			var exit := amount*normal
			var across := (slip-exit).limit_length(.002+.042*t)
			var weight := (1.-smoothstep(.0,.16,a))
			d=target+(across+exit.limit_length(.002+.041*t*t))*(1.-weight)
			if contacts:
				var push := (carrier-d).dot(normal)
				if push>0.:
					d+=normal*push
					u-=normal*minf(0.,u.dot(normal))
					hit_count+=1
				d.y=maxf(d.y,carrier.y-.021*t)
		velocity[i]=u
		shift[i]=d
		moving[i]=start+d
	if not active: return
	spread(n)
	for i in n:
		moving[i]=neutral[i]+delta_field[i]
		if contacts:
			var press := (demands[i]-delta_field[i]).dot(load_n[i])
			if press>0.: moving[i]+=load_n[i]*press
			var ease := smoothstep(1.035,.957,base[i].y)
			ease*=smoothstep(.003,.051,demands[i].length())
			var before := meet(moving[i],load_n[i],ease)
			if code=="F1" and before.z<-.268:
				var support := .0
				for patch: Patch in touches:
					support=maxf(support,patch.beneath(before))
				before.y+=minf(.069,support)*smoothstep(-.268,-.424,before.z)*ease
			var flat := palm_press(before)
			var under := neutral[i].x+demands[i].x
			flat.x=maxf(flat.x,minf(before.x,under-.002))
			moving[i]=flat
	if contacts:
		for i in n: moving[i]=staff_press(i,moving[i],.013+.005*smoothstep(.91,.66,moving[i].y))


# The left catch and the right waist loop are the only fixed ends of the
# long mantle. The short shoulder piece crosses the blades on both sides.
var trunk := Transform3D.IDENTITY
var mid_back := Transform3D.IDENTITY
var collar := Transform3D.IDENTITY
var left_yoke := Transform3D.IDENTITY
var right_yoke := Transform3D.IDENTITY
var left_ball := Vector3.ZERO
var right_ball := Vector3.ZERO
var right_elbow := Vector3.ZERO
var right_wrist := Vector3.ZERO


func yoke(room, inv: Transform3D) -> void:
	trunk=inv*room.pose("Spine")*fit_joints.Spine
	mid_back=inv*room.pose("Spine1")*fit_joints.Spine1
	collar=inv*room.pose("Spine2")*fit_joints.Spine2
	left_yoke=inv*room.pose("LeftShoulder")*fit_joints.LeftShoulder
	right_yoke=inv*room.pose("RightShoulder")*fit_joints.RightShoulder
	left_ball=inv*room.pose("LeftArm").origin
	right_ball=inv*room.pose("RightArm").origin
	right_elbow=inv*room.pose("RightForeArm").origin
	right_wrist=inv*room.pose("RightHand").origin


func bodice(p: Vector3, pelvis: Transform3D) -> Vector3:
	var t := (pelvis*p).lerp(trunk*p,smoothstep(1.013,1.115,p.y))
	t=t.lerp(mid_back*p,smoothstep(1.054,1.159,p.y))
	t=t.lerp(collar*p,smoothstep(1.093,1.264,p.y))
	var b := smoothstep(1.197,1.337,p.y)
	var take_left := smoothstep(.046,.145,p.x)*b
	var take_right := smoothstep(-.005,-.102,p.x)*b
	t=t.lerp(left_yoke*p,take_left)
	if code!="F1": t=t.lerp(right_yoke*p,take_right)
	return t


func drape(h: float, active: bool, snap: bool, contacts: bool,
		pelvis: Transform3D, force: Vector3) -> void:
	var n := base.size()
	var front := code=="E1"
	var mantle := code=="F1"
	if mantle: train(h,active,snap,contacts,pelvis,force)
	var sub := h/3.
	for i in n:
		var p := base[i]
		if mantle and p.y<.924: continue
		var follow := smoothstep(.924,1.045,p.y) if mantle else 1.
		var start := bodice(p,pelvis)
		var f := free[i]*smoothstep(1.371,1.159,p.y)
		var load := (force+rotation_speed*turns[i]*1.82)*f
		var d := shift[i]
		var u := velocity[i]
		if not active or snap:
			d=Vector3.ZERO
			u=Vector3.ZERO
		elif not mantle:
			for j in 3:
				u+=(load-d*215.-u*21.)*sub
				d=(d+u*sub).limit_length(.012*f)
			var sign_z := 1. if front else -1.
			d.z=sign_z*maxf(-.002,sign_z*d.z)
			velocity[i]=u
			shift[i]=d
		else:
			d=d.limit_length(.009*f)
			d.z=minf(.0005,d.z)
		var q := start+d
		if contacts and active:
			var direction := 1. if front else -1.
			for side in 2:
				var ball := left_ball if side==0 else right_ball
				var end := elbow if side==0 else right_elbow
				var arm := Geometry3D.get_closest_point_to_segment(q,ball,end)
				var rel := q-arm
				var width := smoothstep(.10,.035,rel.length())
				var side_x := 1. if side==0 else -1.
				var pressure := maxf(.0,.067-rel.length())*width*f
				q+=Vector3(-.94*side_x,0.,direction*.26)*pressure
		if mantle: moving[i]=moving[i].lerp(q,follow)
		else: moving[i]=q


# When the elbow closes the strip between the top of the sleeve and
# its inner band can buckle inwards. Carry it between two sections of
# the cut and collect the spare length at the outside of the elbow.
var inside_top := PackedVector3Array()
var inside_bottom := PackedVector3Array()
var lip_weight := PackedFloat32Array()
var span_weight := PackedFloat32Array()


func measure_bend() -> void:
	if code!="G1" or not layer.has("cuff"): return
	for i in base.size():
		var u := float(layer.paper_uv[i][0])
		var v := float(layer.paper_uv[i][1])
		span_weight.append(clampf((v-.195)/.803,0.,1.))
		lip_weight.append((1.-smoothstep(.238,.47,u))*smoothstep(.127,.278,v))
		inside_top.append(_v(layer.cuff[i][0]))
		inside_bottom.append(_v(layer.cuff[i][1]))


func crook(i: int, q: Vector3, b: Vector3, b0: Vector3, upper: Basis,
		fore: Basis, outside: Vector3, up: Vector3, direction: Vector3, folded: float) -> Vector3:
	if folded<.00001 or lip_weight.is_empty(): return q
	var wt := folded*lip_weight[i]
	if wt<.00001: return q
	var t := span_weight[i]
	var u := float(layer.paper_uv[i][0])
	var arc := 4.*t*(1.-t)
	var front := outside.cross(up)
	var from := upper*(inside_top[i]-b0)
	var to := fore*(inside_bottom[i]-b0)
	# When the hand is raised, straight interpolation collides with
	# the crook. Collect the spare length in an arc around the elbow.
	var r0 := Vector2(from.dot(up),from.dot(front))
	var angle := up.angle_to(direction)
	var a0 := r0.angle()
	var side := smoothstep(.178,.409,u)
	var a1 := angle-lerpf(.308,-.22,side)
	var width := lerpf(-.078,.136,clampf(u/.443,0.,1.))
	var r1 := lerpf(.191,.066,side)
	var phi := lerpf(a0,maxf(a0+.26,a1),t)
	var radius := lerpf(r0.length(),r1,t)-(.016+.009*side)*arc
	var ridge := (up*cos(phi)+front*sin(phi))*radius
	var crosswise := lerpf(from.dot(outside),lerpf(width,to.dot(outside),.23),t)
	var strip := ridge+outside*(crosswise+.017*arc)
	return q.lerp(b+strip,wt)


# The opening is cut high at the forearm and long behind the elbow. Use
# the grain to distinguish the cuff from the free point even when they
# reach the same height. Retain swing about the arm, omit wrist twist.
var elbow_carrier := Vector3.ZERO
var elbow_velocity := Vector3.ZERO
var elbow_load := Vector3.ZERO
var trail_angle := .0
var trail_spin := .0
var corner_angle := .0
var corner_spin := .0


func sleeve(h: float, active: bool, snap: bool, contacts: bool,
		pelvis: Transform3D, force: Vector3) -> void:
	var left := code=="G1"
	var sign_x := 1. if left else -1.
	var a := left_ball if left else right_ball
	var b := elbow if left else right_elbow
	var c := wrist if left else right_wrist
	var a0 := Vector3(.187,1.3147,-.0516) if left else Vector3(-.1165,1.3335,-.0674)
	var b0 := Vector3(.2352,1.0624,-.0699) if left else Vector3(-.1866,1.0905,-.1162)
	var c0 := Vector3(.2447,.8574,.0406) if left else Vector3(-.235,1.1341,.1076)
	var upper := Basis(Quaternion((b0-a0).normalized(),(b-a).normalized()))
	var lower_arm := Basis(Quaternion((c0-b0).normalized(),(c-b).normalized()))
	var shoulder := left_yoke if left else right_yoke
	var arm_line := (b0-a0).normalized()
	var up := (a-b).normalized()
	var towards := (c-b).normalized()
	var open := up.dot(towards)
	var outside := up.cross(towards).normalized()
	var folded := smoothstep(-.62,-.061,open) if left else 0.
	var swing := (b-elbow_carrier)/h
	if snap:
		elbow_load=Vector3.ZERO
		elbow_velocity=Vector3.ZERO
	else:
		elbow_load=elbow_load.lerp(((elbow_velocity-swing)/h).limit_length(25.),1.-exp(-h*13.))
		elbow_velocity=swing
	elbow_carrier=b
	var n := base.size()
	var sub := h/3.
	var load := (elbow_load*Vector3(.42,.24,.56)+force*1.4).limit_length(16.)
	# The dependent edge swings on an arc about the elbow. Gravity
	# acts on its current angle. A change in elbow velocity can make it
	# swing forward even while the wearer is still travelling forward.
	var push := -load.z*.274+momentum*2.16
	var hang_length := .312 if left else .273
	var down := 9.81-.25*load.y
	if snap or not active:
		trail_angle=0.
		trail_spin=0.
		corner_angle=0.
		corner_spin=0.
	else:
		for j in 3:
			var torque := push*cos(trail_angle)-down*sin(trail_angle)
			trail_spin+=(torque/hang_length-6.72*trail_spin)*sub
			trail_angle+=trail_spin*sub
			var lift := .32*push*cos(corner_angle)-down*sin(corner_angle)
			corner_spin+=(lift/.167+8.*(trail_angle-corner_angle)-corner_spin*5.76)*sub
			corner_angle+=corner_spin*sub
	for i in n:
		var p := base[i]
		var u := float(layer.paper_uv[i][0])
		var v := float(layer.paper_uv[i][1])
		var ax := (p-a0).dot(arm_line)
		var cap := smoothstep(.014,.212,v)*smoothstep(-.053,.041,ax)
		var mouth := 1.-smoothstep(.215,.537,u)
		var hinge := smoothstep(.132,.293,ax)
		if not left: hinge=maxf(hinge,smoothstep(.39,.72,v))
		var cuff := hinge*mouth
		var trailing := smoothstep(.213,.552,u)
		var length := maxf(0.,b0.y-p.y)
		var hem := smoothstep(.0,.441,length)*trailing
		var hang := smoothstep(.0,.192,length)*trailing
		var high := b+upper*(p-b0)
		var middle := b+lower_arm*(p-b0)
		var start := high.lerp(middle,cuff)
		var low := b+(p-b0)
		var toward := low.lerp(high,.19)
		toward.x=lerpf(toward.x,p.x+(a.x-a0.x)*.56,.37*hang)
		# Integrate the two slopes along the hanging length. The
		# corner is free to finish the swing after the elbow stops.
		var bend := .251 if left else .218
		var excess := .5*(length-bend+sqrt((length-bend)*(length-bend)+.0036))
		var slope := Vector3.DOWN*excess
		var air := (toward-b-slope).rotated(Vector3.RIGHT,trail_angle)
		air+=slope.rotated(Vector3.RIGHT,corner_angle)
		start=start.lerp(b+air,hang)
		start=(shoulder*p).lerp(start,cap)
		# Keep the small rear saddle behind the shoulder cape.
		var saddle := smoothstep(.671,.904,u)
		saddle*=smoothstep(.428,.243,v) if left else smoothstep(.638,.40,v)
		var rest := bodice(p,pelvis)
		var move := (start-rest).length()
		var back := (collar.basis*Vector3.FORWARD).normalized()
		var drift := smoothstep(.001,.028,move)
		var pullback := (start-rest).dot(back)
		var offset := maxf(drift*.013,pullback)
		var gather := 1.-smoothstep(-.016,.023,pullback)
		start+=back*(offset-pullback)*saddle
		start=start.lerp(rest+back*offset,saddle*gather)
		start=crook(i,start,b,b0,upper,lower_arm,outside,up,towards,folded)
		neutral[i]=start
		var loose := free[i]*cap*minf(1.,.068+.26*hang+.77*hem)
		var d := shift[i]
		var rate := velocity[i]
		if not active or snap:
			d=Vector3.ZERO
			rate=Vector3.ZERO
		else:
			var k := lerpf(243.,77.,loose)
			var drag := sqrt(k)*1.37
			# Relative yielding within a free strip. The angular swing
			# already transports the tip in the fore-aft direction.
			var tip_force := Vector3(load.x,.40*load.y,load.z*(.44-.26*hem))
			var pull := (tip_force+rotation_speed*Vector3(0.,0.,-sign_x*1.81))*loose
			for j in 3:
				rate+=(pull-k*d-drag*rate)*sub
				d=(d+rate*sub).limit_length(.105*loose)
		velocity[i]=rate
		shift[i]=d
		var q := start+d
		if contacts and active:
			var r := .071-.022*smoothstep(.0,.202,ax)+.012*smoothstep(.20,.27,ax)
			for j in 2:
				var center := Geometry3D.get_closest_point_to_segment(q,a,b) if j==0 else Geometry3D.get_closest_point_to_segment(q,b,c)
				var gap := q-center
				if j:
					r=.058-.017*smoothstep(.0,.18,center.distance_to(b))
				if gap.length()<r:
					q+=gap.normalized()*(r-gap.length())*cap
			var x_dist := (q.x-home.x)*sign_x
			var riding := smoothstep(1.053,.89,q.y)*smoothstep(.006,.109,q.distance_to(p))
			q=meet(q,Vector3(sign_x,0.,-.33).normalized(),riding)
			var hip := smoothstep(1.08,.772,q.y)*smoothstep(.392,.168,absf(q.z+.036))
			q.x+=sign_x*maxf(0.,.224-x_dist)*hip*.82
		moving[i]=q
	if not active: return
	spread(n)
	for i in n:
		moving[i]=neutral[i]+delta_field[i]


# The original action sampler drives both A1 and the body. During
# transitions the pose desk adds the remainder of the outgoing shape
# to the body. Apply that same result to the fitted underlayer only.
static func lining_pose(room, use_shapes: bool) -> void:
	var shirt: MeshInstance3D=room.pieces["attached.A1"]
	var source: MeshInstance3D=room.shape
	for i in source.get_blend_shape_count():
		shirt.set_blend_shape_value(i,source.get_blend_shape_value(i) if use_shapes else 0.)


func _tailored(room, controls, dt: float, reset: bool) -> void:
	if code=="B1": lining_pose(room,controls.correctives)
	var parent: Transform3D = room.pose(layer.anchor)
	var full := parent*hip_fit.affine_inverse()
	var upright := Basis(Vector3.UP,room.pose("Root").basis.get_euler().y)
	var world := Transform3D(upright,parent.origin-upright*home)
	var inv := world.affine_inverse()
	var local := parent.basis.inverse()*upright
	var relative := inv*full
	var active: bool = controls.enabled and not controls.raw
	var snap: bool = reset or not initialized or dt<=0 or centre.distance_to(parent.origin)>.85
	var h := clampf(dt,.0001,.1)
	var v := Vector3.ZERO if snap else (parent.origin-centre)/h
	var accel := Vector3.ZERO if snap else (upright.inverse()*(last_motion-v)/h).limit_length(30.)
	var omega := 0. if snap else wrapf(previous.basis.get_euler().y-upright.get_euler().y,-PI,PI)/h
	centre = parent.origin
	last_motion = v
	previous = world
	initialized = active
	hit_count = 0
	if snap:
		velocity.fill(Vector3.ZERO)
		motion=Vector3.ZERO
		rotation_speed=0.
		momentum=0.
	momentum=lerpf(momentum,smoothstep(.82,4.21,(upright.inverse()*v).z),1.-exp(-h*8.))
	motion=motion.lerp(accel,1.-exp(-h*11.))
	rotation_speed=lerpf(rotation_speed,omega,1.-exp(-h*10.))
	legs(room,inv,h,snap)
	prepare(room,inv)
	if code in ["B1","C1","C2","C4"]:
		measure_stack(h,snap or not active or not controls.contacts)
	var force := (motion*Vector3(.25,.12,.25) - upright.inverse()*v*1.75).limit_length(8.)
	var n := base.size()
	squeeze.fill(0.)
	if not inertia_enabled:
		momentum=smoothstep(.82,4.21,(upright.inverse()*v).z)
		rotation_speed=omega
		snap=true
	carried=active and controls.contacts
	release_rate=0. if snap or not active or not controls.contacts else exp(-h*13.)
	if release_rate==0.: dents.fill(0.)
	if code in ["G1","G2"]:
		yoke(room,inv)
		sleeve(h,active,snap,controls.contacts,relative,force)
		fit_bones(room,world,local)
		return
	if code in ["F1","F2","E1"]:
		yoke(room,inv)
		drape(h,active,snap,controls.contacts,relative,force)
		fit_bones(room,world,local)
		return
	if lower:
		if not tracks.is_empty(): slide_speed(upright.inverse()*v,h,snap)
		train(h,active,snap,controls.contacts,relative,force)
		fit_bones(room,world,local)
		return
	var gain := 269.
	var drag := 24.5
	var step := maxi(1,ceili(h*65.))
	var sub := h/step
	for i in n:
		var p := base[i]
		var held := 1.-smoothstep(.985,.56,p.y)
		var start := p.lerp(relative*p,held)
		neutral[i] = start
		var pressure := drive_lining(i) if controls.contacts else Vector3.ZERO
		var old_load := demands[i]
		demands[i]=pressure
		var bottom := free[i]*depth[i]
		var inertia := (force+rotation_speed*turns[i]*2.1)*bottom
		var trail := momentum*bottom*smoothstep(.043,.59,outward[i].z)
		var displacement := shift[i]
		var rate := velocity[i]
		if not active:
			displacement=Vector3.ZERO
			rate=Vector3.ZERO
		elif snap:
			displacement=pressure
		else:
			# Track a moving load, reserving hard contact for the
			# actual knee, shin, instep and rear of the boot. The sign of
			# travel does not choose which side the fabric is on.
			var tangent := ((pressure-old_load)/h).limit_length(4.6)
			var transport := tangent*Vector3(.30,.42,.65)
			var aft := smoothstep(.0,-.71,outward[i].z)*momentum*bottom
			transport.y*=1.-.71*aft if transport.y<0. else 1.
			var draw := inertia-Vector3.BACK*trail*5.3
			for j in step:
				var target := old_load.lerp(pressure,(j+.5)/step)
				rate+=((target-displacement)*gain+draw+(transport-rate)*drag)*sub
				if rate.y<-1.39: rate.y=lerpf(rate.y,-1.39,aft)
				displacement+=rate*sub
			# Retain the open edge over a curling boot. Only the portion
			# behind that leg reaches this constraint.
			var gate := smoothstep(-.12,-.63,outward[i].z)
			var rise := (pressure.y-displacement.y-.013)
			if rise>0.:
				displacement.y+=maxf(0.,rise-.012*(1.-gate))*gate
				rate.y=maxf(rate.y,0.)
			var lag := displacement.z-pressure.z
			if lag>.022:
				displacement.z-=(lag-.022)*gate
				rate.z=minf(rate.z,0.)
		velocity[i]=rate
		shift[i]=displacement
		moving[i]=start+displacement
		if active and controls.contacts:
			moving[i]=body_press(i,moving[i])
			# Contact changes where the cloth starts to fall. Do not
			# return to an unpressed spring on the next sampling step.
			var seated := moving[i]-start
			var gap := seated.z-displacement.z
			if absf(gap)>.00001:
				shift[i].z=seated.z
				velocity[i].z=lerpf(rate.z,clampf(gap/h,-1.95,1.95),.31)
	if active:
		spread(n)
		for i in n:
			moving[i]=neutral[i]+delta_field[i]
			if controls.contacts:
				var give := smoothstep(.91,.665,moving[i].y)
				moving[i]=staff_press(i,palm_press(moving[i]),.016+.0048*give)
	fit_bones(room,world,local)
