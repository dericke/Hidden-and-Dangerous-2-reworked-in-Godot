extends "res://tests/test_gameplay.gd"
## Schwarzbild vom Missionsstart bis zur Eröffnungssequenz (src/orig/intro_cover.gd).
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_intro_cover


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(400.0, true, false, true).timeout.connect(func():
		check(false, "Zeitüberschreitung des Testlaufs")
		_finish())
	_run.call_deferred()


func _ops(src: String) -> Array:
	return LsCompiler.compile(src, "probe.scr", "").ops


func _run() -> void:
	check(IntroCover.opening_delay_ms(_ops("Delay(1000); CSC_RunCutscene(1);")) == 1000.0, "Delay + Sequenz erkannt")
	check(IntroCover.opening_delay_ms(_ops("CSC_FadeOut(1); CSC_RunCutscene(2);")) == 0.0, "sofortige Sequenz erkannt")
	check(IntroCover.opening_delay_ms(_ops("Delay(6900); CSC_RunCutscene(1);")) < 0.0, "späte Sequenz: keine Eröffnung")
	check(IntroCover.opening_delay_ms(_ops("int a = 1; if(a == 1) { CSC_RunCutscene(1); }")) < 0.0, "bedingte Sequenz: keine Eröffnung")
	var cover: Node = null
	var mm: Mission = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		mm = mission()
		if mm and mm.get("runtime") and mm.runtime:
			cover = mm.runtime.find_child("IntroCover", true, false)
			if cover:
				break
		await get_tree().process_frame
	check(cover != null, "a1_blizzard: Start abgedeckt")
	var rt: LsRuntime = mm.runtime
	check(not rt.in_cutscene, "Abdeckung steht schon vor der Sequenz")
	t0 = Time.get_ticks_msec()
	while is_instance_valid(cover) and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	check(not is_instance_valid(cover), "Abdeckung wieder weg")
	check(rt.in_cutscene and rt._cut_cam.current, "aufgedeckt erst mit der Sequenzkamera", "Sequenz %s" % rt.in_cutscene)
	_finish()
