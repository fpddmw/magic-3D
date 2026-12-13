extends Node3D
## Ledger, source and readout context for testing the existing world laws.
## The fixture knows only physical inputs and readouts. No mesh, camera or FX.
const Hall = preload("res://world_law/hall_world.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const Ledger = preload("res://world_law/world_ledger.gd")
const Pool = preload("res://world_law/proxies/water_pool_proxy.gd")
const Stream = preload("res://world_law/capabilities/advected_gather_stream.gd")

var hall := Hall.new()
var flow := Flow.new(hall.ledger)
var source := Pool.new()
var center: Vector3
var _bus: Object
var _meta: Dictionary
