extends "res://tests/test_gameplay.gd"
## FRM_WatchTrackWithParent: die Spur zählt ab ihrem ersten Punkt im Raum des Elternframes. Braucht die Originaldaten.
##   tools\godot.cmd --headless -- --mission=a1_blizzard --autoplay=test_cutscene_tracks


func _run() -> void:
	var rt: LsRuntime = null
	for i in 3000:
		if mission() and mission().get("runtime"):
			rt = mission().runtime
			break
		await get_tree().process_frame
	check(rt != null and rt.extras != null and rt.extras.tracks.has("CUTKAMERALETADLO"), "Spur vorhanden")
	if rt == null or rt.extras == null:
		_finish()
		return
	var parent := Node3D.new()
	var frame := Node3D.new()
	mission().add_child(parent)
	mission().add_child(frame)
	parent.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(500, 40, -300))
	rt.extras.watch_track(frame, "CUTkameraLETADLO", parent)
	check(frame.global_position.distance_to(parent.global_position) < 0.01, "Start am Elternframe",
		str(frame.global_position))
	parent.global_position += Vector3(100, 0, 0)
	await get_tree().create_timer(0.5).timeout
	check(frame.global_position.distance_to(parent.global_position) < 5.0, "Spur fährt mit dem Elternframe",
		"%.1f m" % frame.global_position.distance_to(parent.global_position))
	_finish()
