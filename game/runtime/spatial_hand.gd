extends RefCounted
## A movable Locus in metres, independent of what uses it. +X is the
## intervention axis. A view can contribute an aim, never a body target.
enum Mode { SPACE, FOLLOW, FACING, AIM, ATTACHED }
var mode := Mode.AIM
var pose := Transform3D.IDENTITY
var _offset := Transform3D.IDENTITY
var _pin := {}
var _frame := Basis.IDENTITY


static func basis_for(direction: Vector3) -> Basis:
	var x := direction.normalized()
	var up := Vector3.UP if absf(x.y)<.999 else Vector3.BACK
	var z := x.cross(up).normalized()
	return Basis(x,z.cross(x),z)


func lock_here() -> void:
	_pin = {}
	mode = Mode.SPACE


func carry(origin: Vector3) -> void:
	mode = Mode.FOLLOW
	_frame = pose.basis
	_offset = Transform3D(_frame,pose.origin-origin)


func face(reach: Vector3) -> void:
	mode = Mode.FACING
	_offset = Transform3D(Basis.IDENTITY,reach)


func attach(book, address: Dictionary, hit: Transform3D) -> bool:
	var target := book.live_body(address) as Node3D
	if not target or not target.is_inside_tree(): return false
	_offset = target.global_transform.affine_inverse()*hit
	_pin = address.duplicate()
	pose = hit
	mode = Mode.ATTACHED
	return true


func resolve(book, origin: Vector3, facing: Basis, aim: Transform3D) -> bool:
	match mode:
		Mode.AIM: pose = aim
		Mode.FOLLOW: pose = Transform3D(_frame,origin+_offset.origin)
		Mode.FACING: pose = Transform3D(facing,origin)*_offset
		Mode.ATTACHED:
			var target := book.live_body(_pin) as Node3D
			if not target or not target.is_inside_tree(): return false
			pose = (target.global_transform*_offset).orthonormalized()
	return pose.is_finite()
