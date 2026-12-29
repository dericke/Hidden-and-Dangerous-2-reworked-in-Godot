extends "res://tests/test_gameplay.gd"
## Menu switch "prone_stays": a prone enemy in the open does not get up on the spot.
##   tools\godot.cmd --headless --path . -- --mission=m01_funkfeuer --autoplay=test_prone_stays

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for i in 1800:
		if mission() and not mission().enemies.is_empty():
			break
		await seconds(0.1)
	await seconds(1.0)
	var keep: bool = Settings.prone_stays
	Settings.prone_stays = true
	var s: Soldier = mission().enemies[0]
	var brain: EnemyBrain
	for c in s.get_children():
		if c is EnemyBrain:
			brain = c
	check(brain != null, "found the enemy's brain")
	brain.enabled = false                 # the test gives the orders itself
	await _ask(s, Soldier.Stance.PRONE, 1.5)
	check(s.stance == Soldier.Stance.PRONE, "lies down")
	brain.target = null
	brain.state = EnemyBrain.State.SEARCH
	s.stay_prone = brain._keep_prone()
	await _ask(s, Soldier.Stance.STAND, 2.0)
	check(s.stance == Soldier.Stance.PRONE, "searching, not going anywhere: stays prone", str(s.stance))
	await _ask(s, Soldier.Stance.CROUCH, 1.0)
	check(s.stance == Soldier.Stance.PRONE, "does not rise to a crouch for no reason", str(s.stance))
	brain.move_to(s.global_position + Vector3(1.5, 0, 0))
	s.stay_prone = brain._keep_prone()
	await _ask(s, Soldier.Stance.STAND, 1.0)
	check(s.stance == Soldier.Stance.PRONE, "a short way: stays down", str(s.stance))
	brain.move_to(s.global_position + Vector3(12, 0, 0))
	s.stay_prone = brain._keep_prone()
	await _ask(s, Soldier.Stance.STAND, 1.5)
	check(s.stance == Soldier.Stance.STAND, "gets up to go somewhere", str(s.stance))
	brain.stop_moving()
	await _ask(s, Soldier.Stance.PRONE, 1.5)
	brain.state = EnemyBrain.State.GUARD
	brain._state_time = 0.5
	check(brain._keep_prone(), "just calm again: stays prone")
	brain._state_time = EnemyBrain.PRONE_CALM_S + 1.0
	check(not brain._keep_prone(), "calm for a while: may get up")
	brain.state = EnemyBrain.State.SEARCH
	Settings.prone_stays = false
	check(not brain._keep_prone(), "switch off: as before")
	Settings.prone_stays = keep
	brain.enabled = true
	_finish()


func _ask(s: Soldier, stance: int, secs: float) -> void:
	for i in int(secs * 60.0):
		s.stance_request = stance
		await get_tree().physics_frame
