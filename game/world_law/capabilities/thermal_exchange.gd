extends RefCounted
## Sensible energy and surface vaporization are settled in integer microjoules.
## A flame pays the effective interfacial vaporization cost first; fractional
## mg of work remain with the film until an entire ledger mg can evaporate.
const Ledger = preload("res://world_law/world_ledger.gd")
const Flow = preload("res://world_law/capabilities/material_flow.gd")
const VAPORIZATION_UJ_PER_MG := preload("res://world_law/capabilities/phase_constitution.gd").WATER_VAPORIZATION_J_KG
const HEAT_TRACE_TICKS := 30
const MAX_MICRO_J := 0x7fffffffffffffff

var flow: Flow


func _init(material: Flow) -> void:
	flow = material


## Opt in a physical body or a finite local region. Zero ignition temperature
## means that this material accepts heat but has no combustible response.
static func configure(holder: Ledger.WorldRecord, temperature_K: float, heat_capacity_J_per_K: float,
		ignition_K := 0.) -> bool:
	if not holder or holder.components.has("thermal") or not is_finite(ignition_K) or ignition_K < 0.:
		return false
	if not is_finite(temperature_K) or temperature_K < 0. or not is_finite(heat_capacity_J_per_K) or heat_capacity_J_per_K <= 0.:
		return false
	var opening_energy := temperature_K * heat_capacity_J_per_K * 1_000_000.
	if opening_energy >= float(MAX_MICRO_J):
		return false
	holder.components.thermal = {"temperature_K": temperature_K, "heat_capacity_J_per_K": heat_capacity_J_per_K,
		"sensible_micro_J": roundi(opening_energy),
		"film_latent_micro_J": 0, "combustible": ignition_K > 0., "ignition_K": ignition_K,
		"burning": false, "trace_until_tick": -1}
	holder.natural_capabilities.append("thermal_exchange")
	return true


## Independent from the caster. A body must explicitly have a physical
## temperature and a contact coefficient. Zero decouples the interface.
static func contact_conductance(holder: Ledger.WorldRecord, w_m2_k: float) -> bool:
	if not holder or not holder.components.has("thermal") or not is_finite(w_m2_k) or w_m2_k<0.:
		return false
	holder.components.thermal.contact_w_m2_k = w_m2_k
	return true


## Attach a finite combustible fuel stock (m_fuel_mg). Once m_fuel_mg burns to 0 mg char,
## burning extinguishes strictly even inside a permanent heat aura.
static func configure_fuel(holder: Ledger.WorldRecord, fuel_mg: int, burn_mg_per_MJ: int = 50_000) -> bool:
	if not holder or not holder.components.has("thermal") or fuel_mg < 0 or burn_mg_per_MJ <= 0:
		return false
	var thermal: Dictionary = holder.components.thermal
	if not thermal.get("combustible", false):
		return false
	thermal.has_finite_fuel = true
	thermal.fuel_mass_mg = fuel_mg
	thermal.char_mass_mg = 0
	thermal.burn_mg_per_MJ = burn_mg_per_MJ
	if fuel_mg == 0:
		thermal.burning = false
	return true


static func budget_status(account: Ledger.AccountRecord, operation: String, micro_J: int) -> String:
	if not account or account.unit != "thermal_J":
		return "missing_source"
	if operation.is_empty() or micro_J <= 0:
		return "invalid_request"
	if not account.transaction(operation).is_empty():
		return "already_settled"
	if micro_J > account.available_micro:
		return "capacity_exceeded"
	return "committed"


## Positive supplies heat. Negative exports it to a finite sink. A sink account
## represents remaining absorption capacity, so both directions debit a budget.
func exchange(id: String, account_id: String, operation: String, signed_micro_J: int) -> String:
	var holder := flow.ledger.world(id)
	if not holder or not holder.components.has("thermal"):
		return "capability_gap"
	var account := flow.ledger.account(account_id)
	var status := budget_status(account, operation, absi(signed_micro_J))
	if status != "committed":
		return status
	var thermal: Dictionary = holder.components.thermal
	if signed_micro_J < -int(thermal.sensible_micro_J):
		return "capacity_exceeded"
	var wet := Flow.wet_mass_mg(holder)
	var latent := 0
	var evaporated := 0
	var shares := {}
	var vapor: Ledger.WorldRecord
	var credit: int = thermal.film_latent_micro_J
	if wet > 0 and signed_micro_J > 0:
		# Divide before multiplying: a large pool need not fit its entire
		# vaporization cost into a single account.
		@warning_ignore("integer_division")
		var funded_mg := signed_micro_J / VAPORIZATION_UJ_PER_MG
		if signed_micro_J % VAPORIZATION_UJ_PER_MG + credit >= VAPORIZATION_UJ_PER_MG:
			funded_mg += 1
		evaporated = mini(funded_mg, wet)
		latent = signed_micro_J
		if evaporated == wet:
			latent = (wet - 1) * VAPORIZATION_UJ_PER_MG + (VAPORIZATION_UJ_PER_MG - credit)
	var sensible := signed_micro_J - latent
	if sensible > MAX_MICRO_J - int(thermal.sensible_micro_J):
		return "capacity_exceeded"
	if evaporated > 0:
		shares = _film_shares(holder, evaporated)
		if shares.is_empty():
			return "missing_source"
		vapor = _local_vapor(holder)
		if not vapor:
			return "capacity_exceeded"
	if not account.spend(operation, "thermal_J", absi(signed_micro_J)):
		return "capacity_exceeded"
	var locality := {"region_key": id}
	if is_instance_valid(holder.engine_binding) and holder.engine_binding.is_inside_tree():
		locality.position = holder.engine_binding.global_position
		if wet > 0 and holder.components.surface.layers.water.has("contact_local"):
			locality.position = holder.engine_binding.to_global(holder.components.surface.layers.water.contact_local)
	for lot: String in shares:
		flow.ledger.split_lot(id, vapor.world_id, lot, shares[lot])
	if evaporated > 0:
		Flow.adjust_film(holder, shares, -1, flow.ledger, locality.get("position", Vector3.INF), INF, true)
		flow.publish(id, vapor.world_id, "thermal_exchange", "material", locality,
			{"operation": operation}, {"vaporized_mg": evaporated, "lot": shares, "wet_delta_mg": -evaporated}, account_id)

	thermal.film_latent_micro_J = (credit + (latent % VAPORIZATION_UJ_PER_MG)) % VAPORIZATION_UJ_PER_MG
	var previous_K: float = thermal.temperature_K
	add_sensible(thermal, sensible)
	var previously_burning: bool = thermal.burning
	var burned_mg := 0
	if thermal.combustible:
		var dry_ignited: bool = thermal.temperature_K >= thermal.ignition_K and Flow.wet_mass_mg(holder) == 0
		if thermal.get("has_finite_fuel", false):
			var remaining_fuel: int = int(thermal.get("fuel_mass_mg", 0))
			if dry_ignited and remaining_fuel > 0 and sensible > 0:
				var rate: int = int(thermal.get("burn_mg_per_MJ", 50_000))
				@warning_ignore("integer_division")
				var demand := maxi(1, (sensible * rate) / 1_000_000_000_000)
				burned_mg = mini(remaining_fuel, demand)
				remaining_fuel -= burned_mg
				thermal.fuel_mass_mg = remaining_fuel
				thermal.char_mass_mg = int(thermal.get("char_mass_mg", 0)) + burned_mg
			thermal.burning = dry_ignited and int(thermal.get("fuel_mass_mg", 0)) > 0
		else:
			thermal.burning = dry_ignited
	if sensible > 0:
		thermal.trace_until_tick = Engine.get_physics_frames() + HEAT_TRACE_TICKS
	var changes := {"sensible_micro_J": sensible, "latent_micro_J": latent, "temperature_K": thermal.temperature_K,
		"steam_mg": evaporated, "ignited": thermal.burning and not previously_burning, "burning": thermal.burning}
	if thermal.get("has_finite_fuel", false):
		changes.burned_fuel_mg = burned_mg
		changes.remaining_fuel_mg = int(thermal.get("fuel_mass_mg", 0))
		changes.char_mass_mg = int(thermal.get("char_mass_mg", 0))
		changes.fuel_exhausted = int(thermal.get("fuel_mass_mg", 0)) == 0
	flow.publish(account_id, id, "thermal_exchange", "thermal", locality,
		{"operation": operation, "before_K": previous_K, "exchange_micro_J": signed_micro_J}, changes, account_id)
	return "committed"


static func add_sensible(thermal: Dictionary, delta_micro_J: int) -> void:
	thermal.sensible_micro_J += delta_micro_J
	thermal.temperature_K = float(thermal.sensible_micro_J) / (thermal.heat_capacity_J_per_K * 1_000_000.)


static func has_heat_trace(holder: Ledger.WorldRecord) -> bool:
	return holder.components.get("thermal", {}).get("trace_until_tick", -1) > Engine.get_physics_frames()


## Preflight the entire split before debiting or moving the first share.
static func _film_shares(holder: Ledger.WorldRecord, requested_mg: int) -> Dictionary:
	var remaining := requested_mg
	var film := Flow.film_lots(holder)
	var held: Dictionary = holder.content.lot
	var shares := {}
	for lot: String in film:
		var mg := mini(remaining, film[lot])
		if mg > int(held.get(lot, 0)):
			return {}
		shares[lot] = mg
		remaining -= mg
		if remaining == 0:
			return shares
	return {}


func _local_vapor(holder: Ledger.WorldRecord) -> Ledger.WorldRecord:
	var id := holder.world_id + "/water_vapor"
	var vapor := flow.ledger.world(id)
	if vapor:
		if vapor.components.get("medium_profile") != "water_vapor" or vapor.geometry.get("region_key") != holder.world_id:
			return null
	else:
		vapor = flow.ledger.create_world(id, "evaporation")
		if vapor:
			vapor.components.medium_profile = "water_vapor"
			vapor.geometry = {"carrier": "Region", "region_key": holder.world_id}
	return vapor
