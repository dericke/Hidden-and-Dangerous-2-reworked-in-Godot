extends "res://tests/test_gameplay.gd"
## In der Zwischensequenz füllt der Schnee einen Kasten um die Kamera, im Spiel nicht.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_snow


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
		if rt and rt.in_cutscene and rt._snow:
			break
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var m := (rt._snow.draw_pass_1 as QuadMesh).material as ShaderMaterial
	check(m != null and m.get_shader_parameter("wrap") == true, "Zwischensequenz: Schnee um die Kamera")
	check(m.get_shader_parameter("wrap_half") == Vector3(15, 15, 15), "Kasten aus WEATHER_SetSpace",
		str(m.get_shader_parameter("wrap_half")))
	rt.end_cutscene()
	await get_tree().create_timer(0.5).timeout
	check(m.get_shader_parameter("wrap") == false, "im Spiel wie zuvor")
	_finish()
