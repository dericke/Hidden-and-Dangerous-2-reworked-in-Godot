extends "res://tests/test_gameplay.gd"
## Menu switch "remake_lighting": off = ambient, sun and sky come from the mission's lights; on = upstream's tuning.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_original_lighting --remake_lighting=0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for i in 3000:
		if mission() and mission().env and mission().sky_fx:
			break
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var m := mission()
	var e: Environment = m.env
	var original := not Settings.improvement("remake_lighting")
	if original:
		# ARCTIC1: AMBIENT-PRIMAR (0.184, 0.2, 0.325) × 0.5, DIRECT-PRIMAR (0.561, 0.631, 0.804) × 0.3
		check(e.ambient_light_color.is_equal_approx(Color(0.092, 0.1, 0.1625)), "ambient from the original",
			str(e.ambient_light_color))
		check(is_equal_approx(e.tonemap_exposure, 1.0), "no extra exposure")
		check(absf(m.sun.light_color.b - 0.2412) < 0.001 and is_equal_approx(m.sun.light_energy, 1.0), "moon from the original",
			str(m.sun.light_color))
		check(e.sky.sky_material is ProceduralSkyMaterial, "no photo sky")
		var lamps := m.find_children("*", "OmniLight3D", true, false)
		check(not lamps.is_empty() and lamps.all(func(l): return is_equal_approx(l.omni_attenuation, 1.6)),
			"lamps fall off steeply", str(lamps.size()))
	else:
		check(is_equal_approx(e.tonemap_exposure, 1.4), "switch on: upstream's exposure", str(e.tonemap_exposure))
		check(is_equal_approx(m.sun.light_energy, 0.35), "switch on: upstream's moon")
	_finish()
