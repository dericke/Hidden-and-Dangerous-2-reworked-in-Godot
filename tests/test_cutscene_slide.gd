extends "res://tests/test_gameplay.gd"
## FRM_SetCameraFrameSlide schwenkt die Kamera mit dem angegebenen Tempo zum Ziel, ohne sie zu bewegen.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_slide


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
	for v in rt.vms:
		v.paused = true      # die Eröffnung soll nicht dazwischenschalten

	var cam := Node3D.new()
	var target := Node3D.new()
	mission().dynamic_root.add_child(cam)
	mission().dynamic_root.add_child(target)
	cam.global_position = Vector3(0, 500, 0)
	target.global_position = Vector3(10, 500, 0)      # 90° rechts der Blickrichtung
	var vm := LsVM.new(LsCompiler.new(), null, rt)
	vm.vars["cam"] = cam
	vm.vars["target"] = target
	rt.call_api(vm, "FRM_SETCAMERAFRAME", [["num", 0]])
	rt.call_api(vm, "FRM_SETACTIVECAMERA", [["var", "cam"]])
	rt.call_api(vm, "FRM_SETCAMERAFRAMESLIDE", [["var", "target"], ["num", 30]])
	rt.set_process(false)
	for i in 10:
		rt._process(0.1)
	var turned := rad_to_deg((-rt._cut_cam.global_basis.z).angle_to(Vector3.FORWARD))
	check(absf(turned - 30.0) < 0.5, "nach 1 s um 30° geschwenkt", "%.1f°" % turned)
	check(rt._cut_cam.global_position.distance_to(cam.global_position) < 0.01, "die Kamera bleibt an ihrem Platz")
	for i in 30:
		rt._process(0.1)
	var off := rad_to_deg((-rt._cut_cam.global_basis.z).angle_to(Vector3.RIGHT))
	check(off < 0.5, "Ziel erreicht", "%.1f° daneben" % off)
	rt.set_process(true)
	_finish()
