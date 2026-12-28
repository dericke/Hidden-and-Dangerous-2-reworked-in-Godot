extends "res://tests/test_gameplay.gd"
## Die vom Skript geschalteten Kabinenlampen der ARCTIC1-Eröffnung gibt es, sie hängen am Flugzeug und gehen an und aus.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_lights


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(400.0, true, false, true).timeout.connect(func():
		check(false, "Zeitüberschreitung des Testlaufs")
		_finish())
	_run.call_deferred()


func _run() -> void:
	var rt: LsRuntime = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		var mm := mission()
		rt = mm.runtime if mm and mm.get("runtime") else null
		if rt and rt.in_cutscene:
			break
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var red := rt.find_frame("CUTlightletadlo_red") as OmniLight3D
	var green := rt.find_frame("CUTlightletadlo_green") as OmniLight3D
	check(red != null and green != null, "rote und grüne Kabinenlampe vorhanden")
	if red == null or green == null:
		_finish()
		return
	check(red.visible and not green.visible, "zuerst rot")
	var from := red.global_position
	await get_tree().create_timer(5.0).timeout
	check(red.global_position.distance_to(from) > 1.0, "die Lampe fährt mit dem Flugzeug",
		"%.1f m in 5 s" % red.global_position.distance_to(from))
	Engine.time_scale = 4.0
	var t := 0.0
	while rt.in_cutscene and not green.visible and t < 150.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	Engine.time_scale = 1.0
	check(green.visible and not red.visible, "vor dem Absprung grün")
	_finish()
