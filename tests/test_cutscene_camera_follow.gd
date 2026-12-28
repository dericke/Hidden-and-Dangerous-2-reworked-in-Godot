extends "res://tests/test_gameplay.gd"
## Die Sequenzkamera sitzt auch nach den Spur-Tweens auf ihrem Kameraframe (sonst zittert das Bild).
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_camera_follow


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
		if rt and rt.in_cutscene and rt._cam_frame:
			break
		await get_tree().process_frame
	check(rt != null and rt.in_cutscene, "a1_blizzard: Eröffnungssequenz läuft")
	var worst := 0.0
	var start: Vector3 = rt._cam_frame.global_position
	for i in 120:
		# process_frame kommt zu Beginn des nächsten Bildes, also nach den Tweens des vorigen
		await get_tree().process_frame
		if rt._cam_frame:
			worst = maxf(worst, rt._cut_cam.global_position.distance_to(rt._cam_frame.global_position))
	check(rt._cam_frame.global_position.distance_to(start) > 1.0, "Kameraframe fährt die Spur")
	check(worst < 0.01, "Kamera bleibt auf dem Kameraframe", "größter Abstand %.3f m" % worst)
	_finish()
