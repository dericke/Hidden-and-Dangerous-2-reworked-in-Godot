extends "res://tests/test_gameplay.gd"
## Untertitel sind während der Zwischensequenz zu sehen (HUD ausgeblendet). Braucht die Originaldaten.
##   tools\godot.cmd --headless -- --mission=a1_blizzard --autoplay=test_cutscene_subtitles


func _run() -> void:
	var on := Settings.subtitles
	Settings.subtitles = true
	var rt: LsRuntime = null
	for i in 3000:
		if mission() and mission().get("runtime"):
			rt = mission().runtime
			rt.auto_skip = false
			break
		await get_tree().process_frame
	var label: CutsceneSubtitle = rt.find_child("CutsceneSubtitle", true, false) if rt else null
	check(label != null, "Untertitelzeile vorhanden")
	if label == null:
		Settings.subtitles = on
		_finish()
		return
	var t0 := Time.get_ticks_msec()
	while not label.visible and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	check(rt.in_cutscene and not mission().hud.visible, "Zwischensequenz läuft, HUD ausgeblendet")
	check(label.is_visible_in_tree() and label.text != "", "Untertitel aus der Sequenz sichtbar", label.text)
	Settings.subtitles = false
	label.visible = false
	rt.subtitle.emit("aus", 2.0)
	check(not label.visible, "Untertitel abgeschaltet: keine Zeile")
	Settings.subtitles = true
	rt.subtitle.emit("an", 2.0)
	check(label.visible and label.text == "an", "Untertitel an: Zeile")
	rt.end_cutscene()
	await get_tree().process_frame
	await get_tree().process_frame
	check(not label.visible, "nach der Sequenz weg")
	Settings.subtitles = on
	_finish()
