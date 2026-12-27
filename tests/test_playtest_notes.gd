extends "res://tests/test_gameplay.gd"
## Playtest recorder (src/debug/playtest_notes.gd). Needs no original game data:
##   godot --headless --path . -- --mission=m01_funkfeuer --autoplay=test_playtest_notes --playtest_notes=1

const DIR := "user://test_playtest_notes"


func press_key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
	await get_tree().process_frame


func has_event(note: Dictionary, who: String, part: String) -> bool:
	for ev in note.get("events", []):
		if ev["who"] == who and part in String(ev["text"]):
			return true
	return false


func _run() -> void:
	for i in 600:
		if mission() and mission().squad and mission().squad.leader():
			break
		await get_tree().process_frame
	var m := mission()
	var notes := get_tree().root.get_node_or_null("PlaytestNotes")
	check(notes != null and notes.enabled, "Recorder is on")
	if m == null or notes == null or not notes.enabled:
		_finish()
		return
	if notes.folder == "":
		notes.folder = DIR.path_join(str(Time.get_ticks_usec()))
	for i in 1200:
		if m.nav_ready:
			break
		await frames(1)
	isolate_enemies(["e_gate"])
	var hale := m.squad.leader()
	var e := enemy("e_gate")
	var b := e.get_node("EnemyBrain") as EnemyBrain
	b.enabled = false                         # the test moves him
	await frames(30)

	# --- Controls: a key pressed during a stance change ---
	await tap("stance_prone")
	await frames(6)
	await tap("stance_crouch")
	await seconds(2.0)

	# --- Knowledge: a shot behind a wall ---
	e.global_position = hale.global_position + Vector3(0, 0.5, -20)
	e.look_yaw = 0.0                          # looks away from the player
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(12, 12, 0.5)
	wall.add_child(shape)
	wall.collision_layer = 1
	m.add_child(wall)
	wall.global_position = hale.global_position + Vector3(0, 0, -10)
	await frames(30)
	var pc := b.perception
	check(not pc.visible_now.get(hale, false), "Enemy does not see the player")
	pc.last_known.erase(hale)
	pc.set("cones_on", false)                 # with HeardCone in the game: as without it, to see that it is noticed
	await frames(10)
	Events.emit_noise(hale.global_position, 150.0, hale, hale.team, &"gunshot")
	await frames(10)
	var knows_exactly: bool = pc.last_known.has(hale) and pc.last_known[hale].distance_to(hale.global_position) < 0.5
	check(knows_exactly, "Game: a near shot gives the exact position away")

	# --- Enemy decisions: two steps within one tick, both kept ---
	b.orig_fsm = OrigCombatFsm.new(b)
	b.orig_fsm._enter(4)
	b.orig_fsm._enter(5)
	b.orig_fight = OrigFight.new(b)
	b.orig_fight._enter(3)
	await frames(6)

	await press_key(KEY_F7)
	check(notes.note_count == 1, "F7 saves a note", str(notes.note_count))
	var json := JSON.new()
	var ok := json.parse(FileAccess.get_file_as_string(notes.folder.path_join("note_001.json"))) == OK
	check(ok and json.data is Dictionary, "note_001.json can be read")
	var n: Dictionary = json.data if ok else {}
	check(n.get("mission") == "m01_funkfeuer" and n.has("you"), "Note has the mission and the player")
	check(has_event(n, "you", "pressed stance_prone"), "Key presses are kept")
	check(has_event(n, "you", "pressed stance_crouch [busy: stance change"), "A press during a stance change says what it waits for")
	check(has_event(n, "you", "crouching (takes"), "Stance changes are kept")
	check(has_event(n, e.name, "heard your gunshot 20 m away, through something solid"), "Heard shot, with the wall")
	check(has_event(n, e.name, "without seeing you after he heard your gunshot, EXACTLY"), "Knowledge without sight is marked")
	check(has_event(n, e.name, "aiming") and has_event(n, e.name, "firing"), "Both steps of one tick are kept")
	check(has_event(n, e.name, "guard: going to cover"), "Steps of the fight are kept")
	var mine := {}
	for d in n.get("enemies", []):
		if d["name"] == e.name:
			mine = d
	check(not mine.is_empty() and mine["solid_between"] and not mine["sees_you"] and mine["off_by"] < 0.5, "Enemy is described", str(mine))
	check(n.get("track", []).size() > 20 and n["track"][-1]["t"] <= 0.0 and n["track"][0]["t"] >= -30.2, "Movement of the last 30 s",
		"%d samples" % n.get("track", []).size())

	# --- Paused: the clock stands still, the key still works ---
	var t0: float = notes._t
	get_tree().paused = true
	for i in 30:
		await get_tree().process_frame
	await press_key(KEY_F7)
	get_tree().paused = false
	check(notes.note_count == 2 and notes._t == t0, "Works while paused, and the clock stands still")

	# --- Nothing is kept while the inventory is open ---
	await tap("inventory")
	await frames(5)
	var open: bool = m.controller.ui_blocking()
	var before: int = notes._events.filter(func(x): return x["kind"] == "input").size()
	await tap("reload")
	var after: int = notes._events.filter(func(x): return x["kind"] == "input").size()
	check(open and before == after, "Keys in menus are not kept")

	# --- With HeardCone in the game: the note tells the guess from the truth ---
	if "cones_on" in pc:
		pc.set("cones_on", true)
		b.orig_fsm = null
		b.orig_fight = null
		await seconds(1.1)
		Events.emit_noise(hale.global_position, 150.0, hale, hale.team, &"gunshot")
		await frames(10)
		notes.save_note()
		var c := {}
		for d in notes.last_note["enemies"]:
			if d["name"] == String(e.name):
				c = d.get("cone", {})
		check(c.get("shots", 0) == 1 and c.get("off_by", 0.0) > 1.5 and c.get("half_angle", 0.0) >= 20.0, "The cone is in the note", str(c))
		check(has_event(notes.last_note, e.name, "heard your gunshot 20 m away, through something solid: guesses a place"),
			"The timeline has the real distance and the error")

	var md := FileAccess.get_file_as_string(notes.folder.path_join("notes.md"))
	check("## Note 1:" in md and "## Note 2:" in md and md.count("**What felt wrong:**") == notes.note_count, "notes.md has both notes")
	print("COST: %d us for one look at %d enemies" % [notes.scan_us, m.enemies.size()])
	print("FOLDER: ", ProjectSettings.globalize_path(notes.folder))
	_finish()
