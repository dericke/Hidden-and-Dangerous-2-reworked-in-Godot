extends "res://tests/test_gameplay.gd"
## Zwischensequenzen zeigen den 16:9-Ausschnitt des Originals mit dessen Sichtwinkel.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_cutscene_frame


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
	await get_tree().process_frame

	var r := CutsceneFrame.picture_rect(Vector2(3440, 1440))
	check(r.size.is_equal_approx(Vector2(2560, 1440)) and r.position.is_equal_approx(Vector2(440, 0)),
		"21:9: Balken nur links und rechts", str(r))
	r = CutsceneFrame.picture_rect(Vector2(1600, 1200))
	check(r.size.is_equal_approx(Vector2(1600, 900)) and r.position.is_equal_approx(Vector2(0, 150)),
		"4:3: Balken nur oben und unten", str(r))

	check(is_equal_approx(rt.cut_frame.mission_fov, rad_to_deg(1.396263)), "Sichtwinkel aus den Missionsdaten",
		"%.2f" % rt.cut_frame.mission_fov)
	_check_picture(rt, 80.0)
	rt.call_api(LsVM.new(LsCompiler.new(), null, rt), "CSC_SETCAMERAFOV", [["num", 40.0]])
	await get_tree().process_frame
	_check_picture(rt, 40.0)

	rt.end_cutscene()
	await get_tree().process_frame
	check(not rt.cut_frame.visible, "nach der Sequenz keine Balken")
	rt.run_cutscene(901, LsVM.new(LsCompiler.new(), null, rt))
	await get_tree().process_frame
	_check_picture(rt, 80.0)   # der Wert der vorigen Sequenz bleibt nicht hängen
	rt.end_cutscene()
	_finish()


## waagerechter und senkrechter Sichtwinkel des 16:9-Ausschnitts, unabhängig von der Fenstergröße
func _check_picture(rt: LsRuntime, fov_h: float) -> void:
	var size := rt._cut_cam.get_viewport().get_visible_rect().size
	var proj := rt._cut_cam.get_camera_projection()
	var half := size * 0.5
	var pic := CutsceneFrame.picture_rect(size)
	# Projektionsmatrix: x.x / y.y = Kehrwert des Tangens des halben Winkels über den ganzen Schirm
	var h := rad_to_deg(2.0 * atan(pic.size.x * 0.5 / half.x / proj.x.x))
	var v := rad_to_deg(2.0 * atan(pic.size.y * 0.5 / half.y / proj.y.y))
	var want_v := rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_h) * 0.5) * 9.0 / 16.0))
	check(rt.cut_frame.visible and absf(h - fov_h) < 0.5 and absf(v - want_v) < 0.5,
		"Ausschnitt zeigt %d° waagerecht" % int(fov_h), "gemessen %.1f° x %.1f° im Fenster %s" % [h, v, size])
