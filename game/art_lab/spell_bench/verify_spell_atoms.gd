extends "readout_verifier.gd"

const Session = preload("res://art_lab/admitted_spell_session.gd")
const DSL = preload("res://art_kit/spells/dsl_spell_adapter.gd")
const Bus = preload("res://art_kit/spells/spell_readout_bus.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var catalog := Session.new()
	var files := DirAccess.get_files_at(Session.DAG_DIR)
	for file in files:
		if file.ends_with(".json"):
			var dag := catalog.document(file.get_basename())
			var plan := DSL.compile_readout_presentation(dag)
			expect(file + " read-only axes", plan and plan.valid() and plan.medium_appearance.is_read_only() \
				and plan.carrier_forms.is_read_only() and plan.lifecycle.is_read_only())
			expect(file + " profile preserved", plan and plan.sustain_mode == dag.cast_profile.sustain_mode \
				and plan.tier == int(dag.cast_profile.tier))
			expect(file + " presentation has no execution properties", plan and "operations" not in plan and "law" not in plan)
	expect("invalid non-DAG format rejected", DSL.compile_presentation({"id":"forged", "operations":[]}) == null)
	expect("retired aliases resolve to canonical IDs", catalog.document("f03").id == "arc_pressure_front" \
		and catalog.document("t3").id == "gravity_horizon_ritual")
	catalog.free()
	var bus := Bus.new()
	var source := {"cast_id":"cast", "process":"front", "position":Vector3.ONE, "distance_m":2.0,
		"pose":Transform3D.IDENTITY, "wind":Vector3.RIGHT, "arc_mix":.6, "field_GM":3.0, "delta_g_m_s2":-9.8}
	expect("extent forwards all optional realized geometry", bus.publish(&"realized_extent", source) \
		and bus.latest(&"realized_extent").wind == Vector3.RIGHT and bus.latest(&"realized_extent").pose == Transform3D.IDENTITY \
		and bus.latest(&"realized_extent").field_GM == 3.0 and bus.latest(&"realized_extent").delta_g_m_s2 == -9.8 \
		and bus.latest(&"realized_extent").arc_mix == .6)
	var receipt := {"cast_id":"cast", "source":"cast/front/provider", "receivers":["knight"],
		"locality":{"position":Vector3.ONE}, "facts":{}, "changes":{"applied_impulse_Ns":Vector3.FORWARD}}
	expect("contact without a normal has a stable fallback", bus.publish(&"contact_settlement", receipt) \
		and bus.latest(&"contact_settlement").normal == Vector3.UP and bus.latest(&"contact_settlement").actor_hit)
	receipt.receivers = ["west_fence"]
	receipt.changes = {"size_m":Vector3.ONE, "tier":"timber_light", "shard_ids":["shard"], "irregular_seed":7}
	expect("structural detach retains shard evidence", bus.publish(&"structural_detach", receipt) \
		and bus.latest(&"structural_detach").world_id == "west_fence" \
		and bus.latest(&"structural_detach").shard_ids == ["shard"] \
		and bus.latest(&"structural_detach").irregular_seed == 7)
	receipt.changes = {"punctured":true}
	receipt.facts = {"contact_radius_m":.06, "load_ratio":1.04, "max_pressure_ratio":1.2}
	expect("puncture retains physical contact pressure", bus.publish(&"support_pressure", receipt) \
		and bus.latest(&"support_pressure").punctured and bus.latest(&"support_pressure").hole_radius_m == .06)
	finish("SPELL ATOMS")
