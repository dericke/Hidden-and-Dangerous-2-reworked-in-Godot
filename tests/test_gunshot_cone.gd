extends "res://tests/test_gameplay.gd"
## A heard shot gives a cone and not the exact place (src/ai/heard_cone.gd). Needs no original game data:
##   godot --headless --path . -- --mission=m01_funkfeuer --autoplay=test_gunshot_cone
##   the same with --gunshot_cone=0: everything as before

const EXACT := 1.5


func _run() -> void:
	for i in 600:
		if mission() and mission().squad and mission().squad.leader():
			break
		await get_tree().process_frame
	var m := mission()
	check(m != null, "Mission loaded")
	if m == null:
		_finish()
		return
	for i in 1200:
		if m.nav_ready:
			break
		await frames(1)
	var on := HeardCone.switched_on()
	if on:
		_rules()
	await _in_game(m, on)
	_finish()


## The cone alone, with many random errors
func _rules() -> void:
	var from := Vector3(3, 0, -7)
	var at := from + Vector3(0, 0, 40).rotated(Vector3.UP, 2.3)
	var held := true
	var first_least := INF
	var first_most := 0.0
	var fifth_most := 0.0
	var steady := true
	for i in 500:
		var c := HeardCone.new()
		var last := INF
		for shot in 5:
			var g := c.heard(from, at, shot * 1.0)
			held = held and c.holds(at, shot * 1.0)
			var off := g.distance_to(at)
			steady = steady and off < last
			last = off
			if shot == 0:
				first_least = minf(first_least, off)
				first_most = maxf(first_most, off)
		fifth_most = maxf(fifth_most, last)
	check(held, "The cone always holds the real place")
	check(first_least > 4.0 and first_most < 20.0, "One shot at 40 m: some metres off", "%.1f to %.1f m" % [first_least, first_most])
	check(fifth_most < 5.0, "Five shots from one place: close", "at most %.1f m" % fifth_most)
	check(steady, "Each shot brings him nearer, never farther away")

	var c := HeardCone.new()
	var g1 := c.heard(from, at, 0.0)
	for i in 8:
		c.heard(from, at, 0.08 * i)
	check(c.shots == 1 and c.guess == g1, "A burst counts as one shot")
	var a0 := c.angle_at(1.0)
	check(c.angle_at(6.0) > a0 and c.angle_at(600.0) == HeardCone.WORST_ANGLE, "Silence widens the cone, up to a limit")
	var inside := true
	for i in 300:
		inside = inside and c.holds(c.any_place(4.0), 4.0)
	check(inside, "Places to look at are in the cone")
	for i in 6:
		c.heard(from, at, 5.0 + i)
	var narrow := c.angle_at(10.0)
	c.heard(from, at + Vector3(25, 0, 0), 11.0)
	check(narrow < HeardCone.FIRST_ANGLE / 2.0 and c.shots == 1 and is_equal_approx(c.angle_at(11.0), HeardCone.FIRST_ANGLE),
		"A shot from another place starts a new cone")
	c.saw(from, at, 12.0)
	check(c.angle_at(12.0) == HeardCone.BEST_ANGLE and c.guess == at, "Who sees the shooter knows the place")


func _in_game(m: Mission, on: bool) -> void:
	isolate_enemies(["e_gate", "e_cp1"])
	var hale := m.squad.leader()
	var near := enemy("e_gate")                 # within half the range of the noise: also gets last_known
	var far := enemy("e_cp1")
	near.global_position = hale.global_position + Vector3(6, 0.5, -24)
	far.global_position = hale.global_position + Vector3(-10, 0.5, -60)
	for e: Soldier in [near, far]:
		e.look_yaw = 0.0                        # look away from the player
		e.get_node("Perception").sight_range = 0.1
	await frames(20)
	var nb := near.get_node("EnemyBrain") as EnemyBrain
	var fb := far.get_node("EnemyBrain") as EnemyBrain
	check(nb.perception.cones_on == on, "The switch reaches the enemies")
	Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")
	var at := hale.global_position
	var known: Vector3 = nb.perception.last_known.get(hale, Vector3.INF)
	var off := [known.distance_to(at), nb.investigate_pos.distance_to(at), fb.investigate_pos.distance_to(at)]
	var text := "believes %.1f m, near one goes to %.1f m, far one to %.1f m" % off
	if not on:
		check(off.max() < EXACT and nb.perception.cones.is_empty(), "Switched off: the exact place, as before", text)
		_hits(nb, hale)
		return
	check(off.min() > EXACT, "One shot does not give the place away", text)
	check(nb.state != EnemyBrain.State.GUARD and fb.state != EnemyBrain.State.GUARD, "Both go and look all the same")
	check(not nb.perception.heard_at.is_finite(), "The real place is not left behind")

	# Where he looks: in the cone, as far as he can get there
	var good := 0
	var all := 0
	for i in 40:
		var p := nb._search_point()
		if p.is_finite():
			all += 1
			if nb.perception.cone_at(nb.investigate_pos).holds(p, nb.perception.clock + 3.0):
				good += 1
	check(all > 20 and good > all * 0.7, "He searches in the cone", "%d of %d places" % [good, all])

	for i in 5:
		await seconds(1.0)
		Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")
	var after: float = nb.perception.last_known[hale].distance_to(hale.global_position)
	check(after < 4.0 and after < off[0], "More shots bring him near", "%.1f m, from %.1f m" % [after, off[0]])

	# Seen: exact, also while shooting
	nb.perception.sight_range = 60.0
	nb.enabled = false
	near.global_position = hale.global_position + Vector3(0, 0.3, -12)
	near.look_yaw = PI
	await frames(40)
	Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")
	check(nb.perception.visible_now.get(hale, false) and nb.perception.last_known[hale].distance_to(hale.global_position) < 0.2,
		"Who sees you knows where you are")

	# Mission scripts wait for the kind of alarm: it goes by the real distance, however wrong the guess
	fb.enabled = false
	far.global_position = hale.global_position + Vector3(-14, 0.3, 0)
	far.look_yaw = PI / 2.0
	await frames(5)
	var kinds := {}
	for i in 12:
		fb.perception.cones.clear()
		fb.state = EnemyBrain.State.GUARD
		Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")
		kinds[fb._stimulus] = true
	check(kinds.keys() == [EnemyBrain.AL_NEAR_SHOT], "A shot 14 m away stays a near one", str(kinds.keys()))

	# A friend's shot is no enemy's
	var before := nb.perception.cones.size()
	Events.emit_noise(far.global_position, 80.0, far, far.team, &"gunshot")
	check(nb.perception.cones.size() == before, "Shots of his own side give no cone")
	_hits(nb, hale)

	# --- Switched in the menu during the mission ---
	nb.perception.sight_range = 0.1
	near.look_yaw = 0.0
	near.global_position = hale.global_position + Vector3(6, 0.5, -24)
	await frames(10)
	if not Game.cli.has("gunshot_cone"):
		Settings.gunshot_cone = false
		Settings.apply()
		Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")
		check(nb.perception.cones.is_empty() and nb.perception.last_known[hale].distance_to(hale.global_position) < 0.1,
			"Switched off during the mission: the exact place")
		Settings.gunshot_cone = true
		Settings.apply()
		Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")
		check(nb.perception.last_known[hale].distance_to(hale.global_position) > EXACT, "And on again: a cone")


## A hit tells him no more than a shot that misses
func _hits(nb: EnemyBrain, hale: Soldier) -> void:
	var e := nb.soldier
	var on: bool = nb.perception.cones_on
	var hit := func() -> void:
		e.health = e.max_health
		nb.perception.awareness.clear()
		e.apply_hit(5.0, &"torso", hale, Vector3.FORWARD)
	var off := func() -> float:
		return (nb.perception.last_known.get(hale, Vector3.INF) as Vector3).distance_to(hale.global_position)
	nb.perception.cones.clear()
	nb.perception.last_known.clear()
	nb.perception.visible_now.clear()
	hit.call()
	if not on:
		check(off.call() < EXACT, "Switched off: a hit gives the exact place, as before", "%.1f m" % off.call())
		return
	var first: float = off.call()
	check(first > EXACT, "Hit without a sound: only a rough place", "%.1f m off" % first)
	hit.call()
	check(off.call() == first, "More hits tell him no more", "%.1f m off" % off.call())
