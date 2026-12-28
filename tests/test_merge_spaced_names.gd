extends "res://tests/test_gameplay.gd"
## B-039 static merge: a frame a script uses stays a node of its own, also with a space in its name.
## ARCTIC2's intro hides the in-game door "dvere hor01" and animates a copy; a merged copy of the door hid that.
##   tools\godot.cmd --headless --path . -- --mission=a2_erkundung --autoplay=test_merge_spaced_names


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for i in 3000:
		if mission() and mission().get("orig") and mission().orig.nodes.has("dvere hor01") \
				and not preload("res://src/mission/static_merge.gd").last.is_empty():
			break
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var door: Node3D = mission().orig.nodes.get("dvere hor01")
	check(door != null, "the door is in the level")
	if door:
		check(not door.has_meta("b039_merged"), "a door named in a script is not merged")
	check(int(preload("res://src/mission/static_merge.gd").last.get("merged", 0)) > 0, "other meshes are still merged")
	_finish()
