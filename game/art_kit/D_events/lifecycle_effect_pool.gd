extends RefCounted
## Lightweight pooled leases exclusively for surviving standalone D_events atoms
## (D03_lit_vapor_mist, D06_ice_flakes, D08_ice_cavity_rim) and radiative lights.
## Zero procedural Box/Sphere/Quad fallbacks, zero legacy X* shaders, zero cross-atom bundling!

const Assets = preload("res://art_kit/stage/spell_atom_assets.gd")

const COUNTS := {
	&"water_spray": 6,
	&"vapor_mist": 4,
	&"ice_flakes": 6,
	&"ice_cavity_rim": 4,
	&"radiation": 4,
}


class Slot:
	var lease_id := 0
	var lease_generation := 1
	var node: Node3D
	var kind: StringName
	var source: StringName
	var key: StringName
	var owner_phenomenon_id: StringName
	var owner_generation := 0
	var age := 0.0
	var duration := 0.0
	var fade := 1.0
	var active := false
	var retiring := false

	func lease_token() -> Dictionary:
		return {
			"pool": &"lifecycle_effect",
			"lease_id": lease_id,
			"lease_generation": lease_generation,
			"kind": kind,
			"key": key,
			"owner_phenomenon_id": owner_phenomenon_id,
			"owner_generation": owner_generation,
		}


var slots: Array[Slot] = []
var allocated_slots := 0
var pool_misses := 0
var dropped_stale_events := 0
var degradation_log: Array[Dictionary] = []
var last_vapor_transmission := 1.0
var _vapor_leases: Dictionary = {}


func warmup(host: Node3D, _units: Dictionary = {}) -> void:
	if not slots.is_empty():
		return
	for kind in COUNTS:
		var count: int = COUNTS[kind]
		if kind == &"radiation":
			for index in count:
				var lamp := OmniLight3D.new()
				lamp.shadow_enabled = false
				lamp.light_energy = 0.0
				_register(host, kind, lamp, index)
			continue
		var scene := Assets.resolve(Assets.SCENES.get(String(kind), ""))
		if scene == null:
			continue
		for index in count:
			var atom := scene.instantiate() as Node3D
			if atom:
				_register(host, kind, atom, index)


func _register(host: Node3D, kind: StringName, node: Node3D, index: int) -> void:
	var slot := Slot.new()
	slot.lease_id = slots.size()
	slot.lease_generation = 1
	slot.kind = kind
	slot.node = node
	node.name = "%s_%d" % [kind, index]
	node.process_mode = Node.PROCESS_MODE_DISABLED
	node.hide()
	host.add_child(node)
	slots.append(slot)
	allocated_slots += 1


func _lease(kind: StringName, at: Vector3, seconds: float, source := StringName(), key := StringName(),
		owner_phenomenon_id := StringName(), owner_generation := 0) -> Slot:
	var available: Slot
	for slot in slots:
		if slot.kind != kind:
			continue
		if slot.active and not slot.retiring and not key.is_empty() and slot.key == key and slot.source == source \
				and slot.owner_phenomenon_id == owner_phenomenon_id \
				and (owner_generation <= 0 or slot.owner_generation == owner_generation):
			slot.node.global_position = at
			if slot.duration != seconds or seconds > 0.0:
				slot.age = 0.0
				slot.duration = seconds
			return slot
		if not slot.active and available == null:
			available = slot
	if available == null:
		pool_misses += 1
		return null
	available.active = true
	available.retiring = false
	available.age = 0.0
	available.duration = seconds
	available.source = source
	available.key = key
	available.owner_phenomenon_id = owner_phenomenon_id
	available.owner_generation = owner_generation
	available.fade = 1.0
	available.node.global_transform = Transform3D(Basis.IDENTITY, at)
	available.node.process_mode = Node.PROCESS_MODE_INHERIT
	available.node.show()
	return available


func begin_cast() -> void:
	pass


func sample_vapor(packet: Dictionary) -> void:
	var id := StringName(String(packet.get("optical_id", packet.get("world_id", "steam"))))
	var tr := float(packet.get("transmission", 1.0))
	var at: Vector3 = packet.get("position", Vector3.ZERO)
	var active := bool(packet.get("active", tr < 0.999))
	last_vapor_transmission = tr
	var existing_tok: Variant = _vapor_leases.get(id)
	if not active:
		if existing_tok is Dictionary:
			var s := _validate_lease(existing_tok)
			if s:
				_release(s)
			_vapor_leases.erase(id)
		return
	var slot := _lease(&"vapor_mist", at, -1.0, id, &"vapor_mist")
	if slot and slot.node.has_method("set_mist_state"):
		slot.node.set_mist_state(3, clampf(1.2 - tr, 0.25, 1.8), clampf(1.0 - tr, 0.15, 0.95), 0.15, true)
		_vapor_leases[id] = slot.lease_token()


func spawn_flakes(at: Vector3, normal := Vector3.UP, porosity := 0.08,
		owner_phenomenon_id := StringName(), owner_generation := 0) -> Dictionary:
	var slot := _lease(&"ice_flakes", at, 1.4, &"", &"", owner_phenomenon_id, owner_generation)
	if slot == null:
		return {}
	if not normal.is_zero_approx() and absf(normal.dot(Vector3.UP)) < 0.99:
		slot.node.look_at(at + normal.normalized(), Vector3.UP)
	if slot.node.has_method("set_flake_state"):
		slot.node.set_flake_state(porosity, 0.0, 1.0)
	return slot.lease_token()


func spawn_water_spray(at: Vector3, mode_idx := 0, level := 1.0,
		tangent_vel := Vector3(1.8, 1.4, 0.0), spread := 24.0,
		owner_phenomenon_id := StringName(), owner_generation := 0) -> Dictionary:
	var slot := _lease(&"water_spray", at, 1.25, &"", &"", owner_phenomenon_id, owner_generation)
	if slot == null:
		return {}
	if slot.node.has_method("set_spray_state"):
		slot.node.set_spray_state(mode_idx, level, tangent_vel, spread, true)
	return slot.lease_token()


func spawn_cavity_rim(at: Vector3, radius := 0.65, porosity := 0.05,
		owner_phenomenon_id := StringName(), owner_generation := 0) -> Dictionary:
	var slot := _lease(&"ice_cavity_rim", at, 1.8, &"", &"", owner_phenomenon_id, owner_generation)
	if slot == null:
		return {}
	if slot.node.has_method("set_rim_state"):
		slot.node.set_rim_state(radius, porosity, 0.0, 1.0)
	return slot.lease_token()


func atom(kind: StringName, at: Vector3, normal: Vector3, medium: Dictionary, _size := 1.0,
		owner_phenomenon_id := StringName(), owner_generation := 0) -> Dictionary:
	if kind == &"ice_flakes":
		return spawn_flakes(at, normal, float(medium.get("porosity_air", 0.08)), owner_phenomenon_id, owner_generation)
	elif kind == &"ice_cavity_rim":
		return spawn_cavity_rim(at, 0.65, float(medium.get("porosity_air", 0.05)), owner_phenomenon_id, owner_generation)
	elif kind == &"water_spray":
		return spawn_water_spray(at, 0, 1.0, (normal if not normal.is_zero_approx() else Vector3.UP) * 2.2, 24.0, owner_phenomenon_id, owner_generation)
	elif kind == &"vapor_mist":
		var slot := _lease(&"vapor_mist", at, 1.4, &"", &"", owner_phenomenon_id, owner_generation)
		if slot and slot.node.has_method("set_mist_state"):
			slot.node.set_mist_state(0, 0.9, 0.7, 0.15, true)
		return slot.lease_token() if slot else {}
	return {}


func radiation(source: StringName, at: Vector3, radius: float, color: Color, energy: float,
		seconds := -1.0, owner_phenomenon_id := StringName(), owner_generation := 0) -> Dictionary:
	var slot := _lease(&"radiation", at, seconds, source, &"light", owner_phenomenon_id, owner_generation)
	if slot == null:
		return {}
	var light := slot.node as OmniLight3D
	light.light_color = color
	light.omni_range = radius
	light.light_energy = energy
	light.visible = energy > 0.0
	slot.fade = energy
	return slot.lease_token()


func retire(source := StringName(), owner_phenomenon_id := StringName(), owner_generation := -1) -> void:
	for slot in slots:
		if not slot.active or slot.retiring:
			continue
		if not owner_phenomenon_id.is_empty() and slot.owner_phenomenon_id != owner_phenomenon_id:
			continue
		if owner_generation >= 0 and slot.owner_generation != owner_generation:
			continue
		if not source.is_empty() and slot.source != source:
			continue
		_release(slot)
	if source.is_empty() and owner_phenomenon_id.is_empty():
		_vapor_leases.clear()


func advance(dt: float) -> void:
	for slot in slots:
		if not slot.active:
			continue
		slot.age += dt
		if slot.duration >= 0.0:
			var remaining := clampf(1.0 - slot.age / maxf(0.001, slot.duration), 0.0, 1.0)
			if slot.kind == &"radiation":
				(slot.node as OmniLight3D).light_energy = slot.fade * remaining
			if slot.age >= slot.duration:
				_release(slot)


func _validate_lease(token: Dictionary) -> Slot:
	var id := int(token.get("lease_id", -1))
	var gen := int(token.get("lease_generation", -1))
	if id < 0 or id >= slots.size():
		dropped_stale_events += 1
		return null
	var slot := slots[id]
	if not slot.active or slot.lease_generation != gen:
		dropped_stale_events += 1
		return null
	return slot


func _release(slot: Slot) -> void:
	slot.active = false
	slot.retiring = false
	slot.source = &""
	slot.key = &""
	slot.owner_phenomenon_id = &""
	slot.owner_generation = 0
	if is_instance_valid(slot.node):
		if slot.kind in [&"vapor_mist", &"water_spray"] and slot.node.has_method("apply_state"):
			slot.node.apply_state(false)
		slot.node.process_mode = Node.PROCESS_MODE_DISABLED
		slot.node.hide()
	slot.lease_generation += 1
