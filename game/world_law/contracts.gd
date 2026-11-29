extends RefCounted
## Batch 0 definition loader. IDs name existing nature, providers, tariffs and ArtKit
## resources; admitting a definition does not install a provider or debit an account.
const LEDGER = preload("res://world_law/world_ledger.gd")


class MediumProfile:
	var id: String
	var nature: String
	var kind: String
	var state: String
	var density_kg_m3: Variant  # Optional for materials, always null for effects.
	var presentation: String


class FormSpec:
	var id: String
	var carrier: String
	var local_frame: String
	var sections: Array[String]
	var anchors: Array[String]
	var fracture_template: String


class CapabilitySpec:
	var id: String
	var provider: String
	var inputs: Dictionary[String, String]  # Port name -> value type.
	var outputs: Dictionary[String, String]
	var tariff_ref: String
	var account_units: Array[String]
	var receipt_channel: String


class PresentationSpec:
	var id: String
	var scene: String
	var reads: Array[String]


static func _name(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func _names(value: Variant) -> bool:
	if not value is Array:
		return false
	var seen := {}
	for item in value:
		if not _name(item) or seen.has(item):
			return false
		seen[item] = true
	return true


static func _ports(value: Variant) -> bool:
	if not value is Dictionary or value.is_empty():
		return false
	for key in value:
		if not _name(key) or not _name(value[key]):
			return false
	return true


static func _fields(data: Dictionary, required: Array, optional: Array = []) -> bool:
	if not data.has_all(required):
		return false
	for key in data:
		if key not in required and key not in optional:
			return false
	return true


static func load_json(kind: String, path: String) -> RefCounted:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	return load_spec(kind, JSON.parse_string(file.get_as_text()))


static func load_spec(kind: String, data: Variant) -> RefCounted:
	if not data is Dictionary or not _name(data.get("id")):
		return null
	match kind:
		"MediumProfile": return _medium(data)
		"FormSpec": return _form(data)
		"CapabilitySpec": return _capability(data)
		"PresentationSpec": return _presentation(data)
	return null


static func _medium(data: Dictionary) -> MediumProfile:
	if not _fields(data, ["id", "nature", "kind", "presentation"], ["state", "density_kg_m3"]):
		return null
	if not _name(data.nature) or not _name(data.presentation):
		return null
	match data.kind:
		"material":
			if not _name(data.get("state")):
				return null
			if data.has("density_kg_m3"):
				var density = data.density_kg_m3
				if typeof(density) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(density) or density <= 0:
					return null
		"effect":
			if data.has("density_kg_m3") or data.has("state"):
				return null
		_: return null
	var medium := MediumProfile.new()
	medium.id = data.id
	medium.nature = data.nature
	medium.kind = data.kind
	medium.state = data.get("state", "")
	medium.density_kg_m3 = data.get("density_kg_m3")
	medium.presentation = data.presentation
	return medium


static func _form(data: Dictionary) -> FormSpec:
	if not _fields(data, ["id", "carrier", "local_frame", "sections", "anchors"], ["fracture_template"]):
		return null
	if data.carrier not in ["Body", "PathGraph", "SurfacePatch", "Region"] or not _name(data.local_frame):
		return null
	if not _names(data.sections) or not _names(data.anchors):
		return null
	if data.has("fracture_template") and not _name(data.fracture_template):
		return null
	var form := FormSpec.new()
	form.id = data.id
	form.carrier = data.carrier
	form.local_frame = data.local_frame
	form.sections.assign(data.sections)
	form.anchors.assign(data.anchors)
	form.fracture_template = data.get("fracture_template", "")
	return form


static func _capability(data: Dictionary) -> CapabilitySpec:
	if not _fields(data, ["id", "provider", "inputs", "outputs", "tariff_ref", "account_units", "receipt_channel"]):
		return null
	if not _name(data.provider) or not _name(data.tariff_ref) or not _name(data.receipt_channel):
		return null
	if not _ports(data.inputs) or not _ports(data.outputs) or not _names(data.account_units):
		return null
	for unit in data.account_units:
		if unit not in LEDGER.ACCOUNT_UNITS:
			return null
	var capability := CapabilitySpec.new()
	capability.id = data.id
	capability.provider = data.provider
	capability.inputs.assign(data.inputs)
	capability.outputs.assign(data.outputs)
	capability.tariff_ref = data.tariff_ref
	capability.account_units.assign(data.account_units)
	capability.receipt_channel = data.receipt_channel
	return capability


static func _presentation(data: Dictionary) -> PresentationSpec:
	if not _fields(data, ["id", "scene", "reads"]) or not _name(data.scene) or not _names(data.reads):
		return null
	var path: String = data.scene
	if not path.begins_with("res://art_kit/") or path != path.simplify_path() or not ResourceLoader.exists(path, "PackedScene"):
		return null
	var spec := PresentationSpec.new()
	spec.id = data.id
	spec.scene = path
	spec.reads.assign(data.reads)
	return spec
