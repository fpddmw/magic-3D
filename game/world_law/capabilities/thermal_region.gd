extends RefCounted
## Scope and power are independent properties. A material tag lives on
## the moving samples, never on an index, world point or presentation id.
const Quadrature = preload("res://world_law/capabilities/parcel_quadrature.gd")
var geometry: Dictionary
var pose: Transform3D
var radius := 0.
var half := Vector3.ZERO
var signed_w: float
var attached := false
var phase := ""
var token := 0
var selection_reach := 0.
# Independent of the spatial selector. The footprint is an observation
# from the last committed step, never an authored trajectory.
var via := "volume"
var flux_w_m2 := 0.
var contact := {}


func in_reach(at: Vector3) -> bool:
	return not selection_reach or at.distance_squared_to(pose.origin)<=selection_reach*selection_reach


func configure(op: Dictionary, process := {}) -> void:
	via = process.get("via","volume")
	flux_w_m2 = process.get("flux_w_m2",0.)
	var g: Dictionary = op.subject.spatial.geometry
	geometry = g
	if g.shape in ["sphere","cylinder","path"]:
		radius = g.radius_m
	else:
		half = Vector3(g.half_m[0],g.half_m[1],g.half_m[2])
	signed_w = op.power_w * (-1. if op.direction == "extract" else 1.)
	phase = op.get("phase","")
	attached = op.selection == "material"

## A listening region can also encounter incident drops, pieces or
## contacts outside the refined lot. Batch the unowned positions so the
## native path is prepared once per query, including its closing arc.
func coverage(points: PackedVector3Array) -> PackedByteArray:
	if points.is_empty(): return PackedByteArray()
	if geometry.has("round_m"):
		return Quadrature.region_mask(pose,geometry,points)
	var hits := PackedByteArray()
	hits.resize(points.size())
	for i in points.size(): hits[i] = int(covers(points[i]))
	return hits


func covers(p: Vector3) -> bool:
	var q := pose.basis.transposed() * (p - pose.origin)
	if geometry.shape=="cylinder":
		return absf(q.y)<=geometry.half_length_m and Vector2(q.x,q.z).length_squared()<=radius*radius
	if geometry.shape=="path":
		if geometry.has("round_m"):
			var hit := coverage(PackedVector3Array([p]))
			return hit.size()==1 and hit[0]!=0
		var prev := Vector3.ZERO
		for i in geometry.points_m.size():
			var v: Array = geometry.points_m[i]
			var cur := Vector3(v[0],v[1],v[2])
			if i and q.distance_squared_to(Geometry3D.get_closest_point_to_segment(q,prev,cur))<=radius*radius: return true
			prev = cur
		return false
	if radius > 0.: return q.length_squared() <= radius*radius
	return q.is_equal_approx(q.clamp(-half, half))
