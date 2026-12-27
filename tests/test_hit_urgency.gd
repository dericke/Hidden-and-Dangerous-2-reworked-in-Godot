extends "res://tests/test_gameplay.gd"
## A hit hurries a soldier, but tells him no more about the shooter than he knew. Needs no original game data:
##   godot --headless --path . -- --mission=m01_funkfeuer --autoplay=test_hit_urgency
##   the same with --hit_urgency=0: as before (a hit gives the exact place away)

var hale: Soldier
var e: Soldier
var b: EnemyBrain


func hit() -> void:
	e.health = e.max_health
	e.apply_hit(5.0, &"torso", hale, Vector3.FORWARD)


func shot() -> void:
	Events.emit_noise(hale.global_position, 80.0, hale, hale.team, &"gunshot")


func off() -> float:
	return (b.perception.last_known.get(hale, Vector3.INF) as Vector3).distance_to(hale.global_position)


## As if nothing had happened
func calm() -> void:
	b.set_state(EnemyBrain.State.GUARD)
	b.target = null
	b.urgency = 0.0
	b.morale = b.morale_initial
	b.perception.cones.clear()
	b.perception.last_known.clear()
	b.perception.awareness.clear()
	b.investigate_pos = Vector3.ZERO
	b._no_los_time = 0.0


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
	isolate_enemies(["e_gate"])
	hale = m.squad.leader()
	e = enemy("e_gate")
	b = e.get_node("EnemyBrain") as EnemyBrain
	b.perception.sight_range = 0.1
	e.global_position = hale.global_position + Vector3(6, 0.5, -30)
	e.look_yaw = 0.0
	await frames(20)
	b.perception.sight_range = 0.1
	if not b.hit_rules():
		hit()
		check(off() < 0.1 and b.urgency == 0.0, "Switched off: a hit gives the exact place, as before", "%.1f m" % off())
		_finish()
		return

	# --- Knows no more than before ---
	b.enabled = false
	shot()
	var before := off()
	var angle: float = b.perception.cones[hale]._angle
	hit()
	check(before > 1.5 and off() == before and b.perception.cones[hale]._angle == angle, "A hit after a shot: the guess stays as wrong as it was",
		"%.1f m" % off())
	for i in 5:
		hit()
	check(off() == before, "Nor do more hits tell him more")
	check(b.urgency == 1.0 and b.state == EnemyBrain.State.COMBAT, "He is in a hurry and fights")
	var least := INF
	for i in 30:
		calm()
		hit()
		least = minf(least, off())
	check(least > 1.5 and b.perception.cones[hale].shots == 1, "Hit without a sound: a wide cone of its own", "at least %.1f m off" % least)

	# --- Cover first, then the search, in the cone ---
	# A hit makes him look farther (sight_range): a screen, so that he does not simply see the shooter
	var screen := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(30, 12, 0.4)
	screen.add_child(shape)
	screen.collision_layer = 1
	m.add_child(screen)
	screen.global_position = hale.global_position + Vector3(0, 0, -3)
	calm()
	shot()
	hit()
	b.enabled = true
	await seconds(1.0)
	var covers: bool = b.state == EnemyBrain.State.COMBAT and b._cover_pos.is_finite()
	check(covers and not b.perception.visible_now.get(hale, false), "Cover first")
	for i in 600:
		if not b.has_move_target():
			break
		await frames(1)
	check(b.state == EnemyBrain.State.COMBAT and e.global_position.distance_to(b._cover_pos) < 2.0, "He gets to his cover")
	b._no_los_time = 13.9
	await seconds(0.5)
	check(b.state == EnemyBrain.State.SEARCH and b.perception.cone_at(b.investigate_pos) != null, "Then he searches in his cone",
		"state %d" % b.state)
	check(b.urgency > 0.9, "Still in a hurry after the time in cover", "%.2f" % b.urgency)
	var top := 0.0
	for i in 240:
		await frames(1)
		top = maxf(top, Vector2(e.velocity.x, e.velocity.z).length())
	check(top > 2.5, "He jogs", "%.1f m/s" % top)
	check(b._search_limit > 55.0, "He searches longer", "%.0f s" % b._search_limit)
	b.urgency = 0.02
	await seconds(1.5)
	check(b.urgency == 0.0, "The hurry fades")
	b.move_to(e.global_position + Vector3(15, 0, 0))
	top = 0.0
	for i in 60:
		await frames(1)
		if i > 40:
			top = maxf(top, Vector2(e.velocity.x, e.velocity.z).length())
	check(b.state == EnemyBrain.State.SEARCH and top < 1.8, "Then he walks again", "%.1f m/s" % top)

	# --- Switched in the menu during the mission ---
	calm()
	b.enabled = false
	hit()
	Settings.hit_urgency = false
	Settings.apply()
	check(b.urgency == 0.0 and b.perception.cones_on, "Switched off during the mission: no more hurry, the cone stays")
	hit()
	check(off() < 0.1 and b.urgency == 0.0, "And a hit gives the exact place, as in the original")
	Settings.hit_urgency = true
	Settings.apply()

	# --- Own side, and a shooter in view ---
	calm()
	b.enabled = false
	var mate := enemy("e_farm1") if enemy("e_farm1") else m.enemies[1]
	e.apply_hit(1.0, &"torso", mate, Vector3.FORWARD)
	check(b.urgency == 0.0 and b.perception.cones.is_empty(), "A hit by his own side changes nothing")
	screen.free()
	b.perception.sight_range = 60.0
	e.global_position = hale.global_position + Vector3(0, 0.3, -12)
	e.look_yaw = PI
	await frames(40)
	hit()
	check(b.perception.visible_now.get(hale, false) and off() < 0.2, "Who sees the shooter knows where he is")
	_finish()
