extends "res://tests/test_gameplay.gd"
## Eine laufende Zwischensequenz darf länger als 90 s dauern (ARCTIC1: rund 104 s); nur eine hängende endet dann.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_length


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(600.0, true, false, true).timeout.connect(func():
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
	check(rt != null and rt.in_cutscene, "a1_blizzard: Eröffnungssequenz läuft")

	# die echte Eröffnung bis zu ihrem eigenen Ende, beschleunigt
	Engine.time_scale = 4.0
	var t := 0.0
	while rt.in_cutscene and t < 200.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	Engine.time_scale = 1.0
	check(not rt.in_cutscene and rt.cutscene_end_reason == "script" and t > 95.0,
		"Eröffnung endet durch ihr Skript", "%.1f s, Grund %s" % [t, rt.cutscene_end_reason])

	# eine Sequenz, deren Skript für immer blockiert, endet weiterhin
	var stuck := LsVM.new(LsCompiler.new(), null, rt)
	stuck.wait_until = func(): return false
	rt.run_cutscene(901, stuck)
	rt._cutscene_auto_end(rt.CUTSCENE_FALLBACK_S - 1.0)
	check(rt.in_cutscene, "blockiertes Skript: vor Ablauf noch offen")
	rt._cutscene_auto_end(2.0)
	check(not rt.in_cutscene and rt.cutscene_end_reason == "fallback", "blockiertes Skript: Rückfall greift")
	_finish()
