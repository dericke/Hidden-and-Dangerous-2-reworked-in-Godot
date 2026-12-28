extends "res://tests/test_gameplay.gd"
## FRM_FindChildFrame(Ergebnis, „Name“, Eltern): ARCTIC1 hängt damit jedem Absetz-Darsteller den Fallschirm an das
## Gelenk „d“. Braucht die Originaldaten.
##   tools\godot.cmd --headless --path . -- --mission=a1_blizzard --autoplay=test_find_child_frame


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
	await get_tree().create_timer(6.0).timeout
	for i in ["_", "_2", "_3", "_4"]:
		var pack: Node3D = rt.find_frame("d_padak%s.padak" % i)
		var man := mission().find_child("CSC__PLAYER_cuts_sasik%s" % (i.trim_prefix("_") if i != "_" else "1"), true, false) as Node3D
		# wird der Schirm mitgeführt (cutscene-riders), hängt er beim Darsteller und heißt nur noch „padak“
		if pack == null and man:
			pack = man.find_child("padak", true, false) as Node3D
		var d := pack.global_position.distance_to(man.global_position) if pack and man else -1.0
		check(d >= 0.0 and d < 2.5, "Fallschirm d_padak%s.padak beim Darsteller" % i, "%.1f m" % d)
	_finish()
