extends "res://tests/test_gameplay.gd"
## Wendungen von KI-Figuren: mit "npc_turn_limit" begrenzt, ohne sofort; die gespielte Figur immer sofort.

func _run() -> void:
	while not (mission() and mission().squad and mission().squad.leader()):
		await get_tree().process_frame
	await seconds(2.0)
	var me: Soldier = mission().squad.leader()
	var s: Soldier = mission().enemies[0]
	var b := s.get_node("EnemyBrain") as EnemyBrain
	b.enabled = false
	Settings.npc_turn_limit = true
	s.look_yaw = 0.0
	s.turn_to(3.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(absf(s.look_yaw) < 0.5, "switch on: no snap", str(s.look_yaw))
	await seconds(0.7)
	check(absf(angle_difference(s.look_yaw, 3.0)) < 0.02, "the turn finishes", str(s.look_yaw))
	s.look_yaw = 0.0
	s.turn_to(3.0)
	b.look_at_point(s.eye_position() + Vector3(0, 0, -5), 0.02)
	check(is_nan(s.turn_goal), "steering elsewhere drops the turn")
	Settings.npc_turn_limit = false
	s.turn_to(2.0)
	check(is_equal_approx(s.look_yaw, 2.0), "switch off: at once")
	Settings.npc_turn_limit = true
	me.turn_to(1.5)
	check(is_equal_approx(me.look_yaw, 1.5), "the player's soldier always at once")
	_finish()
