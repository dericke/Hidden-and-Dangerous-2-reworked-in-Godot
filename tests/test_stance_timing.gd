extends "res://tests/test_gameplay.gd"
## Haltungswechsel: Original-Clipzeiten, mit "quick_stance" schneller und umkehrbar für die gespielte Figur.

func _run() -> void:
	while not (mission() and mission().squad and mission().squad.leader()):
		await get_tree().process_frame
	await seconds(2.0)
	var s: Soldier = mission().squad.leader()
	Settings.quick_stance = true
	await _change(s, Soldier.Stance.STAND, 3.0)
	s.stance_request = Soldier.Stance.PRONE
	await seconds(0.8)
	check(s.stance_transitioning(), "going prone takes about 1 s")
	await seconds(0.4)
	check(not s.stance_transitioning(), "then it is done")
	s.stance_request = Soldier.Stance.STAND
	await seconds(0.3)
	s.move_input = Vector3.FORWARD
	check(s.stance_transitioning(), "getting up takes time")
	s.stance_request = Soldier.Stance.PRONE
	await seconds(0.05)
	check(s.stance == Soldier.Stance.PRONE, "a new press turns him around", str(s.stance))
	await seconds(0.45)
	check(not s.stance_transitioning(), "only the covered part is taken back")
	s.move_input = Vector3.ZERO

	Settings.quick_stance = false
	await _change(s, Soldier.Stance.PRONE, 3.0)
	s.stance_request = Soldier.Stance.STAND
	await seconds(2.0)
	check(s.stance_transitioning(), "switch off: rising from prone takes the original 2.28 s")
	s.stance_request = Soldier.Stance.PRONE
	await seconds(0.05)
	check(s.stance == Soldier.Stance.STAND, "switch off: no reversing", str(s.stance))
	Settings.quick_stance = true
	await _change(s, Soldier.Stance.STAND, 3.0)
	s.is_player_controlled = false
	check(is_equal_approx(s.stance_time(2, 0), 2.28), "NPCs keep the original time with the switch on")
	s.is_player_controlled = true
	_finish()

func _change(s: Soldier, st: int, wait: float) -> void:
	s.stance_request = st
	await seconds(wait)
