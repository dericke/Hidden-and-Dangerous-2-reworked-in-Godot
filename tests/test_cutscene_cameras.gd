extends "res://tests/test_gameplay.gd"
## Kameras mit Eltern „Objekt.Frame“ hängen an diesem Objekt, auch wenn es „CUT…“ heißt (ARCTIC1: Kameras in der Kabine
## der Absetzsequenz). Braucht die Originaldaten.
##   tools\godot.cmd --headless -- --mission=a1_blizzard --autoplay=test_cutscene_cameras


func _run() -> void:
	for i in 1200:
		if mission() and mission().squad and mission().squad.leader():
			break
		await get_tree().process_frame
	var m := mission() as OrigMission
	var scene_root: Node = m.find_child("Orig_*", true, false) if m else null
	check(scene_root != null, "Originalmission geladen")
	if scene_root == null:
		_finish()
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"%s/%s/scene.json" % [OrigLevel.cache_root(), String(scene_root.name).substr(5).to_lower()]))
	var total := 0
	var loose: Array = []
	for o in data["objects"]:
		var parent_name := String(o.get("parent", ""))
		if int(o.get("type", -1)) != OrigLevel.OBJ_CAMERA or not parent_name.contains("."):
			continue
		total += 1
		var cam := scene_root.find_child(String(o["name"]).validate_node_name(), true, false)
		var base := parent_name.substr(0, parent_name.rfind(".")).validate_node_name()
		var held := false
		var up: Node = cam.get_parent() if cam else null
		while up != null and up != scene_root:
			if String(up.name) == base:
				held = true
			up = up.get_parent()
		if not held:
			loose.append(String(o["name"]))
	check(total > 0 and loose.is_empty(), "alle %d Kameras hängen an ihrem Träger" % total, str(loose))
	_finish()
