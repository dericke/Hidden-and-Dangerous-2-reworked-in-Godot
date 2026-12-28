extends "res://tests/test_gameplay.gd"
## Absetzsequenz ARCTIC1: Sprecher sind hörbar (Reichweite aus dem Skript), Motorklang fliegt mit dem Flugzeug.
## Braucht die Originaldaten.
##   tools\godot.cmd --headless -- --mission=a1_blizzard --autoplay=test_cutscene_audio


func _run() -> void:
	var rt: LsRuntime = null
	for i in 3000:
		if mission() and mission().get("runtime"):
			rt = mission().runtime
			rt.auto_skip = false
			break
		await get_tree().process_frame
	check(rt != null, "Originalmission geladen")
	if rt == null:
		_finish()
		return
	var engine := rt.actors.get("L_PLN_OUT_") as Node3D
	check(engine != null, "Motorklang vorhanden")
	var start := engine.global_position if engine else Vector3.ZERO
	var voice: AudioStreamPlayer3D = null
	var t0 := Time.get_ticks_msec()
	while voice == null and Time.get_ticks_msec() - t0 < 20000:
		for p in get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
			if p.bus == &"Voice" and p.playing:
				voice = p
		await get_tree().process_frame
	check(voice != null and voice.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED and voice.max_distance == 0.0,
		"Prolog-Sprecher überall hörbar (Skript: 1000 m)")
	await get_tree().create_timer(5.0).timeout
	check(engine != null and engine.global_position.distance_to(start) > 20.0, "Motorklang fliegt mit",
		"%.0f m" % (engine.global_position.distance_to(start) if engine else 0.0))
	rt.end_cutscene()
	_finish()
