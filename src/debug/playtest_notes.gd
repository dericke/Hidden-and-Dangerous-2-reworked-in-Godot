extends Node
## Playtest recorder. Press F7 when something feels wrong: it saves what just happened, so the moment can be traced later.
##
## Each note has a screenshot, an entry in notes.md (readable, with a line for your own comment) and a .json file with
## everything. They go to user://playtest_notes/<date>/; the full path is printed when the first note is saved.
##
## It only reads the game's state and never changes it. F7 and not F8, because F8 stops a game started from the Godot editor.
##
## Options (after "--" on the command line):
##   --playtest_notes=0    off
##   --playtest_notes=1    on, also in automated tests (there it is off by default) and without a window
##   --notes_key=F6        another key
##   --notes_dir=<folder>  another folder

const KEEP_S := 30.0            ## how far back the recorder remembers
const SCAN_TICKS := 3           ## enemies are looked at every 3rd physics tick (20 times a second)
const TRACK_TICKS := 6          ## your own movement is sampled 10 times a second
const NEAR_M := 80.0            ## enemies this near are in the note; those who know about you always are
const MD_ENEMIES := 6           ## at most so many in notes.md (the .json has all of them)
const MD_SECONDS := 10.0        ## and so far back
const EXACT_M := 1.5            ## a belief this close to your real position counts as exact

const STATES := ["guard", "patrol", "investigate", "combat", "search"]
const STANCES := ["standing", "crouching", "prone"]
const GAITS := ["walk", "sprint", "sneak", "jog"]
## Kinds of noise that need more than their name; the rest are "a ..." or "your ..."
const NOISES := {"alert": "alarm call", "impact": "bullet hit", "step": "footstep", "generic": "noise"}
## Steps of OrigCombatFsm (searching and moving) and OrigFight (an enemy in view); numbers as in their NAMES
const FSM_STEPS := {0: "opening the fight", 2: "lost the target", 3: "approaching", 4: "aiming", 5: "firing",
	6: "choosing another position", 7: "moving", 8: "reassessing", 9: "pushing up", 10: "has pushed up",
	11: "rushing in", 12: "resting", 13: "returning to post", 14: "reached a search point", 15: "searching"}
const FIGHT_STEPS := {1: "guard: picking a target", 3: "guard: going to cover", 5: "guard: moving and firing",
	6: "guard: moving", 7: "guard: holding", 8: "guard: firing", 0: "attack: picking a target",
	2: "attack: getting into range", 4: "attack: firing", 20: "looking around"}

var enabled := false
var note_count := 0
var folder := ""
var last_note := {}             ## for tests
var scan_us := 0                ## cost of the last look at the enemies, in microseconds

var _key := KEY_F7
var _t := 0.0                   ## seconds of play; stands still while the game is paused
var _tick := 0
var _events: Array = []         ## {t, who, kind, text}
var _track: Array = []          ## samples of your own movement
var _seen := {}                 ## instance id of an enemy -> what he was last like
var _mission: Mission
var _active: Soldier
var _stance := 0
var _wanted := 0
var _jobs: Array[int] = []      ## screenshots still being written


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var want := String(Game.cli.get("playtest_notes", ""))
	enabled = want != "0" and (want == "1" or (DisplayServer.get_name() != "headless" and not Game.cli.has("autoplay")))
	if Game.cli.has("notes_key"):
		var k := OS.find_keycode_from_string(String(Game.cli["notes_key"]))
		if k != KEY_NONE:
			_key = k
		else:
			push_warning("notes_key: unknown key '%s', using F7" % Game.cli["notes_key"])
	set_physics_process(enabled)
	set_process_input(enabled)


func _exit_tree() -> void:
	for j in _jobs:
		WorkerThreadPool.wait_for_task_completion(j)
	_jobs.clear()


# --- Recording -------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var m := Game.current_mission() as Mission
	if m != _mission:
		_start(m)
	if m == null or get_tree().paused:
		return
	_t += delta
	_tick += 1
	_follow_player()
	if _tick % TRACK_TICKS == 0:
		_sample_player()
	if _tick % SCAN_TICKS == 0:
		var t0 := Time.get_ticks_usec()
		for e in m.enemies:
			if is_instance_valid(e):
				_look_at_enemy(e)
		scan_us = Time.get_ticks_usec() - t0
		_forget_old()


func _start(m: Mission) -> void:
	_mission = m
	_events.clear()
	_track.clear()
	_seen.clear()
	_active = null
	_t = 0.0


func _forget_old() -> void:
	while not _events.is_empty() and _events[0]["t"] < _t - KEEP_S:
		_events.pop_front()
	while not _track.is_empty() and _track[0]["t"] < _t - KEEP_S:
		_track.pop_front()


func _add(who: String, kind: String, text: String) -> void:
	_events.append({"t": _t, "who": who, "kind": kind, "text": text})


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event.is_echo():
		return
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == _key:
		if is_instance_valid(_mission):
			save_note()
			get_viewport().set_input_as_handled()
		return
	# Named actions alone, and none while a menu, the inventory, the chat or the tactical map is open: nothing typed is kept
	if not is_instance_valid(_mission) or _mission.controller == null or get_tree().paused \
			or _mission.controller.ui_blocking():
		return
	for a: String in InputSetup.ACTIONS:
		if a.begins_with("tac_") or not InputMap.has_action(a) or not event.is_action(a):
			continue
		if event.is_action_pressed(a):
			_add("you", "input", "pressed " + a + _waiting_for())
		elif event.is_action_released(a):
			_add("you", "input", "released " + a)


## What keeps the soldier from doing at once what is asked: this is where controls feel stuck.
func _waiting_for() -> String:
	if not is_instance_valid(_active):
		return ""
	var why: Array[String] = []
	if _active.stance_transitioning():
		why.append("stance change for %.2f s more" % _active._stance_lock)
	if _active.is_climbing():
		why.append("climbing")
	var w := _active.current_weapon()
	if w and w.is_reloading():
		why.append("reloading for %.1f s more" % w.reload_left)
	if _active.heal_time_left > 0.0:
		why.append("bandaging for %.1f s more" % _active.heal_time_left)
	if _active.work_left > 0.0:
		why.append("%s for %.1f s more" % [_active.work_label, _active.work_left])
	return "" if why.is_empty() else " [busy: %s]" % ", ".join(why)


func _follow_player() -> void:
	var s := _mission.controller.active if _mission.controller else null
	if not is_instance_valid(s):
		_active = null
		return
	if s != _active:
		_active = s
		_stance = s.stance
		_wanted = s.stance_request
		_add("you", "soldier", "now playing " + s.soldier_name)
		if not s.damaged.is_connected(_on_player_hit):
			s.damaged.connect(_on_player_hit.bind(s))
			s.shot_fired.connect(_on_player_shot.bind(s))
	if s.stance_request != _wanted:
		_wanted = s.stance_request
		if _wanted != s.stance:
			_add("you", "stance", "wants to be %s, still %s%s" % [STANCES[_wanted], STANCES[s.stance], _waiting_for()])
	if s.stance != _stance:
		_stance = s.stance
		_add("you", "stance", "%s (takes %.2f s)" % [STANCES[_stance], s._stance_lock])


func _sample_player() -> void:
	if not is_instance_valid(_active):
		return
	var s := _active
	_track.append({"t": _t, "pos": _v(s.global_position), "speed": snappedf(Vector2(s.velocity.x, s.velocity.z).length(), 0.01),
		"push": snappedf(s.move_input.length(), 0.01), "gait": GAITS[s.move_mode], "stance": STANCES[s.stance],
		"stance_wanted": STANCES[s.stance_request], "stance_lock": snappedf(s._stance_lock, 0.01), "aiming": s.aiming,
		"trigger": s.trigger, "health": snappedf(s.health, 0.1), "stamina": snappedf(s.stamina, 0.1),
		"fps": Engine.get_frames_per_second()})


func _on_player_hit(amount: float, zone: StringName, s: Soldier) -> void:
	if s == _active:
		_add("you", "hit", "hit in the %s for %.0f" % [zone, amount])


func _on_player_shot(w: Weapon, s: Soldier) -> void:
	if s == _active:
		_add("you", "shot", "fired " + (w.data.display_name if w and w.data else "a weapon"))


func _look_at_enemy(e: Soldier) -> void:
	var b := e.get_node_or_null("EnemyBrain") as EnemyBrain
	if b == null:
		return
	var id := e.get_instance_id()
	if not _seen.has(id):
		_seen[id] = {"alive": e.alive, "state": b.state, "level": 0, "known": null, "visible": false, "seen_t": -1.0,
			"source": "", "source_t": -100.0, "stuck": false, "aborts": b.progress_aborts, "steps": {}, "heard": {}, "who": null}
		if b.perception and not b.perception.heard.is_connected(_on_enemy_heard):
			b.perception.heard.connect(_on_enemy_heard.bind(e))
			b.perception.corpse_seen.connect(_on_enemy_found_body.bind(e))
	var was: Dictionary = _seen[id]
	if not e.alive:
		if was["alive"]:
			was["alive"] = false
			_add(e.name, "death", "died")
		return
	if b.state != was["state"]:
		_add(e.name, "state", "%s → %s" % [STATES[was["state"]], STATES[b.state]])
		was["state"] = b.state
	_new_steps(e, was, "fsm", b.orig_fsm, FSM_STEPS)
	_new_steps(e, was, "fight", b.orig_fight, FIGHT_STEPS)
	_knowledge(e, b.perception, was)
	# Movement: standing still with somewhere to go
	var stuck := b.has_move_target() and b._stuck_time > 1.0
	if stuck and not was["stuck"]:
		_add(e.name, "path", "stuck, %.1f m from where he wants to go" % e.global_position.distance_to(b._move_target))
	was["stuck"] = stuck
	if b.progress_aborts > was["aborts"]:
		_add(e.name, "path", "gave up on his way")
	was["aborts"] = b.progress_aborts


## Every step since the last look, also those that lasted less than 1/20 s.
func _new_steps(e: Soldier, was: Dictionary, key: String, machine: RefCounted, names: Dictionary) -> void:
	var steps: Dictionary = was["steps"]
	if machine == null:
		steps.erase(key)
		return
	var history: Array = machine.history
	var mine: Dictionary = steps.get(key, {})
	if mine.get("id", 0) != machine.get_instance_id():
		mine = {"id": machine.get_instance_id(), "n": 0, "state": -1}
		steps[key] = mine
	for i in range(int(mine["n"]), history.size()):
		if history[i] != mine["state"]:
			_add(e.name, "step", names.get(history[i], "step %d" % history[i]))
			mine["state"] = history[i]
	mine["n"] = history.size()
	if machine.state != mine["state"]:      # the history takes 400 entries and no more
		mine["state"] = machine.state
		_add(e.name, "step", names.get(machine.state, "step %d" % machine.state))


## What he knows about you: whether he sees you, how sure he is, and where he believes you are.
func _knowledge(e: Soldier, p: Perception, was: Dictionary) -> void:
	if p == null or not is_instance_valid(_active):
		return
	if was["who"] != _active:               # you have switched soldiers
		was["who"] = _active
		was["known"] = p.last_known.get(_active)
		was["level"] = _level(p.awareness.get(_active, 0.0))
		was["visible"] = bool(p.visible_now.get(_active, false))
		was["seen_t"] = _t if was["visible"] else -1.0
	var sees := bool(p.visible_now.get(_active, false))
	if sees != was["visible"]:
		was["visible"] = sees
		_add(e.name, "sight", "sees you, %.0f m away" % e.global_position.distance_to(_active.global_position) if sees
			else "no longer sees you")
	if sees:
		was["seen_t"] = _t
	var level := _level(p.awareness.get(_active, 0.0))
	if level > was["level"]:
		_add(e.name, "aware", ["", "is getting suspicious of you", "is certain about you"][level])
	was["level"] = level
	var known = p.last_known.get(_active)
	if known != null and (was["known"] == null or not (known as Vector3).is_equal_approx(was["known"])):
		if not sees:
			var off: float = (known as Vector3).distance_to(_active.global_position)
			var how := " after he %s" % was["source"] if _t - float(was["source_t"]) < 1.0 else ""
			_add(e.name, "knows", "learned where you are without seeing you%s, %s" % [how, _off(off)])
		was["known"] = known


static func _level(a: float) -> int:
	return 2 if a >= 1.0 else (1 if a > 0.35 else 0)


static func _off(m: float) -> String:
	return "EXACTLY (%.1f m off)" % m if m < EXACT_M else "to within %.0f m" % ceilf(m)


func _on_enemy_heard(pos: Vector3, kind: StringName, source: Node, e: Soldier) -> void:
	if not is_instance_valid(e) or not e.alive or not _seen.has(e.get_instance_id()):
		return
	var was: Dictionary = _seen[e.get_instance_id()]
	var yours: bool = source != null and source == _active
	var noise: String = NOISES.get(String(kind), String(kind))
	var what := "heard %s %s" % ["your" if yours else ("an" if noise[0] in "aeiou" else "a"), noise]
	if yours:
		was["source"] = what
		was["source_t"] = _t
	if _t - float(was["heard"].get(what, -100.0)) < 1.0:
		return                              # steps and bursts: once a second is enough
	was["heard"][what] = _t
	# With HeardCone (another change; the recorder works without it) `pos` is a guess and `heard_at` the real place
	var p := e.get_node_or_null("Perception") as Perception
	var guessed = p.get("heard_at") if p else null
	var at: Vector3 = guessed if guessed is Vector3 and guessed.is_finite() else pos
	_add(e.name, "heard you" if yours else "heard", "%s %.0f m away%s%s" % [what, e.global_position.distance_to(at),
		", through something solid" if _solid_between(e, at) else "",
		": guesses a place %.0f m off" % pos.distance_to(at) if at != pos else ""])


func _on_enemy_found_body(c: Soldier, e: Soldier) -> void:
	if not is_instance_valid(e) or not _seen.has(e.get_instance_id()):
		return
	var was: Dictionary = _seen[e.get_instance_id()]
	was["source"] = "found a body"
	was["source_t"] = _t
	_add(e.name, "body", "found the body of %s" % (String(c.name) if is_instance_valid(c) else "somebody"))


## Where he believes you are from your shots alone (HeardCone); {} without that change or without a shot.
func _cone(p: Perception) -> Dictionary:
	var cones = p.get("cones") if p else null
	var c = cones.get(_active) if cones is Dictionary else null
	if c == null or c.shots == 0 or not (c.guess as Vector3).is_finite():
		return {}
	var now: float = p.get("clock")
	return {"shots": c.shots, "half_angle": roundf(rad_to_deg(c.angle_at(now))), "from": roundf(c.nearest_at(now)),
		"to": roundf(c.farthest_at(now)), "guess": _v(c.guess),
		"off_by": snappedf((c.guess as Vector3).distance_to(_active.global_position), 0.1)}


func _solid_between(e: Soldier, pos: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(e.eye_position(), pos + Vector3.UP * 0.5, 1)
	q.exclude = [e.get_rid()]
	return not e.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# --- Saving ----------------------------------------------------------------------------------------------------------

func save_note() -> void:
	var picture: Image = null
	if DisplayServer.get_name() != "headless":
		picture = get_viewport().get_texture().get_image()      # the frame you were looking at, before any message
	if folder == "":
		folder = String(Game.cli.get("notes_dir", "user://playtest_notes")).path_join(
			Time.get_datetime_string_from_system().replace(":", "-"))
	var err := DirAccess.make_dir_recursive_absolute(folder)
	if err != OK:
		_failed(folder, err)
		return
	var n := note_count + 1
	var note := _collect(n)
	var base := folder.path_join("note_%03d" % n)
	if picture:
		note["picture"] = "note_%03d.jpg" % n
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	if f == null:
		_failed(base + ".json", FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(note, "\t", false))
	f.close()
	var md := folder.path_join("notes.md")
	var is_new := not FileAccess.file_exists(md)
	f = FileAccess.open(md, FileAccess.WRITE if is_new else FileAccess.READ_WRITE)
	if f == null:
		_failed(md, FileAccess.get_open_error())
		return
	f.seek_end()
	if is_new:
		f.store_string("# Playtest notes\n\nGame version %s. Times are seconds before the key was pressed.\n" % note["version"])
	f.store_string(_as_text(note))
	f.close()
	if picture:
		_jobs.append(WorkerThreadPool.add_task(func(): picture.save_jpg(base + ".jpg", 0.88)))
	note_count = n
	last_note = note
	if n == 1:
		print("PLAYTEST NOTES: ", ProjectSettings.globalize_path(folder))
	Events.say("Note %d saved" % n, 1.5)


func _failed(path: String, err: int) -> void:
	push_error("Playtest note not saved: %s (%s)" % [path, error_string(err)])
	Events.say("Note NOT saved: %s" % error_string(err), 4.0)


func _collect(n: int) -> Dictionary:
	var m := _mission
	var note := {"note": n, "version": str(ProjectSettings.get_setting("application/config/version", "")),
		"mission": Game.current_mission_id, "saved": Time.get_datetime_string_from_system(false, true),
		"mission_time": snappedf(m.elapsed, 0.1), "difficulty": Game.difficulty(), "paused": get_tree().paused,
		"alarm_raised": m.alarm_raised, "enemies": [], "squad": [], "events": [], "track": []}
	if is_instance_valid(_active):
		var s := _active
		var w := s.current_weapon()
		note["you"] = {"name": s.soldier_name, "pos": _v(s.global_position), "look_degrees": roundf(rad_to_deg(s.look_yaw)),
			"stance": STANCES[s.stance], "stance_wanted": STANCES[s.stance_request], "gait": GAITS[s.move_mode],
			"speed": snappedf(Vector2(s.velocity.x, s.velocity.z).length(), 0.1), "health": roundf(s.health),
			"stamina": roundf(s.stamina), "aiming": s.aiming, "busy": _waiting_for().trim_prefix(" "),
			"weapon": w.data.display_name if w and w.data else "", "rounds": w.in_mag if w else 0,
			"in_vehicle": s.vehicle != null, "disguised": s.disguised}
	for e in m.enemies:
		if is_instance_valid(e) and e.alive:
			var d := _describe_enemy(e)
			if not d.is_empty():
				note["enemies"].append(d)
	note["enemies"].sort_custom(func(a, b): return a["distance"] < b["distance"])
	if m.squad:
		for s in m.squad.members:
			if is_instance_valid(s) and s != _active:
				note["squad"].append(_describe_mate(s))
	for ev in _events:
		note["events"].append({"t": snappedf(ev["t"] - _t, 0.01), "who": ev["who"], "kind": ev["kind"], "text": ev["text"]})
	for p in _track:
		var c: Dictionary = p.duplicate()
		c["t"] = snappedf(p["t"] - _t, 0.01)
		note["track"].append(c)
	return note


func _describe_enemy(e: Soldier) -> Dictionary:
	var b := e.get_node_or_null("EnemyBrain") as EnemyBrain
	if b == null or not is_instance_valid(_active):
		return {}
	var p := b.perception
	var dist := e.global_position.distance_to(_active.global_position)
	var known = p.last_known.get(_active) if p else null
	var cone := _cone(p)
	if dist > NEAR_M and known == null and cone.is_empty():
		return {}
	var was: Dictionary = _seen.get(e.get_instance_id(), {})
	var step := ""
	if b.orig_fight:
		step = FIGHT_STEPS.get(b.orig_fight.state, "step %d" % b.orig_fight.state)
	elif b.orig_fsm:
		step = FSM_STEPS.get(b.orig_fsm.state, "step %d" % b.orig_fsm.state)
	var d := {"name": String(e.name), "distance": snappedf(dist, 0.1), "pos": _v(e.global_position), "state": STATES[b.state],
		"step": step, "mode": "aggressive" if b.ai_mode == EnemyBrain.Mode.AGGRESSIVE else "defensive",
		"script_control": b.script_control, "suspended": b.suspended, "stance": STANCES[e.stance], "health": roundf(e.health),
		"morale": roundf(b.morale), "sees_you": bool(p.visible_now.get(_active, false)) if p else false,
		"awareness": snappedf(p.awareness.get(_active, 0.0), 0.01) if p else 0.0,
		"solid_between": _solid_between(e, _active.eye_position() - Vector3.UP * 0.5),
		"target": String(b.target.name) if is_instance_valid(b.target) else "", "stuck_for": snappedf(b._stuck_time, 0.1)}
	if known != null:
		d["thinks_you_are"] = _v(known)
		d["off_by"] = snappedf((known as Vector3).distance_to(_active.global_position), 0.1)
	if not cone.is_empty():
		d["cone"] = cone
	var urgency = b.get("urgency")          # hit and in a hurry (another change; the recorder works without it)
	if urgency is float and urgency > 0.0:
		d["urgency"] = snappedf(urgency, 0.01)
	if float(was.get("seen_t", -1.0)) >= 0.0:
		d["last_saw_you"] = snappedf(_t - float(was["seen_t"]), 0.1)
	if b.has_move_target():
		d["going_to"] = _v(b._move_target)
		d["way_left"] = snappedf(e.global_position.distance_to(b._move_target), 0.1)
	return d


func _describe_mate(s: Soldier) -> Dictionary:
	var b := _mission.squad.brain_of(s)
	var d := {"name": s.soldier_name, "alive": s.alive, "pos": _v(s.global_position), "health": roundf(s.health),
		"stance": STANCES[s.stance]}
	if b:
		d["order"] = String(SquadBrain.Order.keys()[b.order]).to_lower()
		d["stuck_for"] = snappedf(b._stuck_time, 0.1)
		if b.has_move_target():
			d["way_left"] = snappedf(s.global_position.distance_to(b._move_target), 0.1)
	return d


func _as_text(note: Dictionary) -> String:
	var o: Array[String] = ["", "## Note %d: %s, %s into the mission" % [note["note"], note["mission"], _clock(note["mission_time"])], "",
		"**What felt wrong:** ", ""]
	if note.has("picture"):
		o.append_array(["![](%s)" % note["picture"], ""])
	if note.has("you"):
		var y: Dictionary = note["you"]
		o.append("**You:** %s, %s, %.1f m/s, health %d, %s (%d rounds)%s, at %s" % [y["name"], y["stance"], y["speed"], y["health"],
			y["weapon"], y["rounds"], " " + y["busy"] if y["busy"] != "" else "", _at(y["pos"])])
	var enemies: Array = note["enemies"]
	o.append_array(["", "**Enemies nearby:** %s" % ("none" if enemies.is_empty() else str(enemies.size())), ""])
	for d: Dictionary in enemies.slice(0, MD_ENEMIES):
		o.append(_enemy_line(d))
	if enemies.size() > MD_ENEMIES:
		o.append("- and %d more in the .json file" % (enemies.size() - MD_ENEMIES))
	# You and the enemies above. What they hear of each other, and every key's release, are in the .json file alone.
	var shown := {"you": true}
	for d: Dictionary in enemies.slice(0, MD_ENEMIES):
		shown[d["name"]] = true
	o.append_array(["", "**The last %d seconds** (everything is in the .json file):" % int(MD_SECONDS), "", "```"])
	for ev: Dictionary in note["events"]:
		if ev["t"] >= -MD_SECONDS and shown.has(ev["who"]) and ev["kind"] != "heard" and not String(ev["text"]).begins_with("released "):
			o.append("%7.2f  %-14s %s" % [ev["t"], ev["who"], ev["text"]])
	o.append_array(["```", ""])
	return "\n".join(o)


func _enemy_line(d: Dictionary) -> String:
	var parts: Array[String] = [d["state"] + (" (%s)" % d["step"] if d["step"] != "" else "")]
	if d["sees_you"]:
		parts.append("sees you")
	elif d.has("cone"):
		var c: Dictionary = d["cone"]
		parts.append("doesn't see you and goes by your shots (%d heard): guesses a place %.0f m off, in a cone ±%d° wide and %d to %d m away" % [
			c["shots"], c["off_by"], c["half_angle"], c["from"], c["to"]])
	elif d.has("off_by"):
		var ago := "hasn't seen you for %.1f s" % d["last_saw_you"] if d.has("last_saw_you") else "hasn't seen you"
		parts.append("%s, but knows where you are %s" % [ago, _off(d["off_by"])] if d["off_by"] < NEAR_M / 4.0
			else "%s, and looks for you %.0f m from where you are" % [ago, d["off_by"]])
	else:
		parts.append("doesn't know where you are")
	if d["stuck_for"] > 1.0 and d.has("way_left"):
		parts.append("STUCK for %.1f s with %.1f m to go" % [d["stuck_for"], d["way_left"]])
	if d.has("urgency"):
		parts.append("was hit, in a hurry (%d %%)" % roundi(d["urgency"] * 100.0))
	if d["script_control"]:
		parts.append("under the mission script's control")
	return "- **%s**, %.0f m away: %s" % [d["name"], d["distance"], "; ".join(parts)]


static func _v(v: Vector3) -> Array:
	if not v.is_finite():
		return []
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func _at(a: Array) -> String:
	return "(%.1f, %.1f, %.1f)" % a if a.size() == 3 else "?"


static func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]
