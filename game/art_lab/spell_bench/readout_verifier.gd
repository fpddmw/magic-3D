extends SceneTree

var checks: Dictionary[String, bool] = {}


func expect(label: String, ok: bool) -> void:
	checks[label] = ok
	if not ok:
		push_error(label)


func ticks(count: int) -> void:
	for tick in count:
		await physics_frame
	await process_frame


func finish(label: String, metrics := {}) -> void:
	var passed := checks.values().count(true)
	print("%s %d/%d passed %s" % [label, passed, checks.size(), JSON.stringify(metrics)])
	quit(0 if passed == checks.size() else 1)


func balanced(world: Node3D) -> bool:
	for lot in world.ledger.lot_balances().values():
		if lot.balance_mg != lot.issued_mg:
			return false
	return true


func pool_intact(stage: Node3D) -> bool:
	return stage.runtime_allocations_during_cast == 0 and stage.form_pool.allocated_slots == 40 \
		and stage.form_pool.pool_misses == 0 and stage.effect_pool.pool_misses == 0
