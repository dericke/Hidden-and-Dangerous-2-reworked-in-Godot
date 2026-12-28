extends "res://tests/test_gameplay.gd"
## Das Blickziel (FRM_SetCameraFrame) bleibt beim Kamerawechsel; ARCTIC1 setzt es erst und schaltet dann um.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_target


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

	# Eröffnung bis in die Kabine (nach 37 s: Ziel dummy_trgt, dann Kamera CUTcamera_letadlo1)
	Engine.time_scale = 4.0
	var t := 0.0
	while rt.in_cutscene and t < 41.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	Engine.time_scale = 1.0
	await get_tree().process_frame
	var target: Node3D = rt.find_frame("dummy_trgt")
	check(rt.in_cutscene and target != null, "Kabinenszene läuft")
	var to := (target.global_position - rt._cut_cam.global_position).normalized()
	var off := rad_to_deg((-rt._cut_cam.global_basis.z).angle_to(to))
	check(off < 1.0, "Kamera blickt auf das Ziel des Skripts", "%.1f° daneben" % off)

	var vm := LsVM.new(LsCompiler.new(), null, rt)
	rt.call_api(vm, "FRM_SETCAMERAFRAME", [["num", 0]])
	check(rt._cam_target == null, "FRM_SetCameraFrame(null) löst das Ziel")
	_finish()
