extends "res://art_lab/wa_b1/check_resources.gd"

func _initialize() -> void:
	for family in ["F01_core", "F08_open_veil", "F11_ice_pillar"]:
		scan("res://art_kit/families/" + family)
	for medium in ["water", "thermal"]:
		scan("res://art_kit/media/" + medium)
	print("WA_RESOURCES ", JSON.stringify({"loaded": loaded, "failed": failed}))
	quit(0 if failed.is_empty() and not loaded.is_empty() else 1)
