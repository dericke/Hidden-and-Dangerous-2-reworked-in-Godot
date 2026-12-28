extends "res://tests/test_gameplay.gd"
## Menu switch "darker_lamps": on = the dimmer lamp light (same as --lamp_boost=0), off = upstream's bright lamps.
## Needs no original game data:
##   godot --headless --path . -- --mission=m01_funkfeuer --autoplay=test_darker_lamps


func _run() -> void:
	await frames(10)
	var keep: bool = Settings.darker_lamps
	Settings.darker_lamps = true
	check(not OrigExtras.lamp_boost_on(), "On: no lamp boost")
	check(is_equal_approx(OrigExtras.lamp_energy(1.0), OrigExtras.POINT_ENERGY), "On: energy follows the original power")
	Settings.darker_lamps = false
	check(OrigExtras.lamp_boost_on(), "Off: lamp boost as upstream")
	check(OrigExtras.lamp_energy(1.0) > OrigExtras.POINT_ENERGY, "Off: brighter lamps")
	Settings.darker_lamps = keep
	_finish()
