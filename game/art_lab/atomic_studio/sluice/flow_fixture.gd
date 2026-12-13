extends "res://art_lab/atomic_studio/sluice/water_fixture.gd"

@export_range(0.04, 0.45, 0.01, "suffix:m") var bore_radius := 0.30
@export_range(0.1, 8.5, 0.1, "suffix:m/s") var current := 2.4
@export_range(1.0, 500.0, 1.0, "suffix:MW") var extraction := 200.0
@export_range(1.0, 30.0, 0.5, "suffix:m³") var volume := 12.0
@export_range(0.0, 0.9) var porosity := 0.24

var stream := Stream.new()
var sink: Ledger.AccountRecord
var feed := false
var drive := false
var cool := false
var focus: Vector3
var reach: float
var full_radius: float


func connect_ports(inlet: Vector3, outlet: Vector3, bus: Object, context: Dictionary) -> bool:
	add_child(hall)
	add_child(source) # Enclosed reservoir, no exposed canal surface.
	_bus = bus
	hall.readout_bus = bus
	_meta = context
	# A buried reservoir. Its surface drops as lots leave the inlet.
	var footprint := Vector2(6.0, 6.0)
	var stock := roundi(volume * Stream.WATER_MG_M3)
	if not source.configure(flow, "cistern", stock, footprint):
		return false
	if not hall.ledger.issue_lot("cistern", "spring", "water", stock):
		return false
	source.global_position = inlet - Vector3(signf(outlet.x - inlet.x) * footprint.x / 2.0,
			source.waterline_y_local(), 0)
	hall.ledger.create_world("receiver", "world")
	sink = hall.ledger.open_account("heat_sink", "thermal_J", 1_600_000_000_000_000)
	aim(inlet, outlet)
	var drain := Pool.new()
	add_child(drain)
	drain.global_position = Vector3(focus.x, minf(inlet.y, outlet.y) - 6.0, focus.z)
	if not drain.configure(flow, "tailwater", stock, Vector2(24, 6)):
		return false
	stream.catchment = drain
	return stream.configure(source, outlet, "receiver")


func aim(inlet: Vector3, outlet: Vector3) -> void:
	if stream.total_drawn_mg > 0:
		return
	stream.target_point = outlet
	center = inlet.lerp(outlet, 0.5) + Vector3.UP
	full_radius = inlet.distance_to(outlet) * 0.72 + 0.5
	focus = center
	reach = full_radius


func step(dt: float) -> void:
	if stream.closed or (not feed and stream.total_drawn_mg == 0):
		return
	stream.set_drive_speed(current if drive else 0.0)
	var request := roundi(PI * bore_radius * bore_radius * current * Stream.WATER_MG_M3 * dt)
	stream.advance_step(request if feed and drive else 0, dt)
	if stream.arrived_mg > 0:
		stream.flow_helper.commit_advected_gather([], stream.target_id, stream.arrived_mg)
	if cool and stream.in_flight_mg > 0 and sink.available_micro >= Stream.FUSION_UJ_PER_MG:
		var result := stream.apply_cooling_flux(hall, sink, "extract",
				roundi(extraction * 1.0e12 * dt), dt, focus, reach, {}, _bus, _meta,
				flow.receipts, porosity)
		if result.has("pi_cool_mean"):
			return # The capability already published this step.
	stream.publish_step(_bus, _meta)
