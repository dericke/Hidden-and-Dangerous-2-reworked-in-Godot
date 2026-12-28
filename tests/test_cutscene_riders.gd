extends "res://tests/test_gameplay.gd"
## Absetzsequenz ARCTIC1: Ausbilder und Trupp-Darsteller sind an ihre Plätze im Flugzeug angehängt und fliegen mit.
## Braucht die Originaldaten.
##   tools\godot.cmd --headless -- --mission=a1_blizzard --autoplay=test_cutscene_riders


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
	for i in [1, 2, 3, 4]:
		var man := mission().find_child("CSC__PLAYER_cuts_sasik%d" % i, true, false) as Node3D
		var seat := mission().find_child("dummy_s%d" % i, true, false) as Node3D
		check(man != null and seat != null and man.get_parent() == seat
			and man.global_position.distance_to(seat.global_position) < 0.5, "Trupp-Darsteller %d sitzt auf seinem Platz" % i,
			"%.1f m" % (man.global_position.distance_to(seat.global_position) if man and seat else -1.0))
	var chief := mission().find_child("cut_instruktor_", true, false) as Node3D
	var mark := mission().find_child("CUTstart_instruktor", true, false) as Node3D
	check(chief != null and mark != null and chief.get_parent() == mark, "Ausbilder fliegt mit")
	rt.end_cutscene()
	await get_tree().process_frame
	check(chief != null and chief.get_parent() != mark, "nach der Sequenz wieder an seinem alten Platz im Baum")
	_finish()
