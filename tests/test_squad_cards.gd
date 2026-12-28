extends "res://tests/test_gameplay.gd"
## Truppfelder unten links: Name, Waffe, Sichtweite, Ohr, Schalldämpfer und Sanitäter wie im Original.
## Braucht die Originaldaten.
##   tools\godot.cmd --headless -- --mission=a1_blizzard --autoplay=test_squad_cards


func _run() -> void:
	for i in 1200:
		if mission() and mission().squad and mission().squad.leader():
			break
		await get_tree().process_frame
	var hud: OrigHud = null
	for i in 600:
		var found := get_tree().root.find_children("*", "Control", true, false).filter(func(n): return n is OrigHud)
		if not found.is_empty():
			hud = found[0]
			break
		await get_tree().process_frame
	check(hud != null and hud.member_cards != null, "Original-HUD mit Truppfeldern vorhanden")
	if hud == null or hud.member_cards == null:
		_finish()
		return
	var squad := mission().squad
	var lead: Soldier = squad.leader()
	var mate: Soldier = null
	var slot := -1
	for i in squad.members.size():
		var x: Soldier = squad.members[i]
		x.max_health = 100000.0
		x.health = x.max_health
		if x != lead and mate == null:
			mate = x
			slot = i
	check(mate != null, "Kamerad vorhanden")
	if mate == null:
		_finish()
		return
	await _frames()
	var card: Dictionary = hud.member_cards.labels[slot]
	var name_l: Label = card["name"]
	var hands_l: Label = card["hands"]
	var vis_l: Label = card["visibility"]
	check(name_l.visible and name_l.text == mate.soldier_name, "Name im Feld", name_l.text)
	check(hands_l.visible and hands_l.text == OrigMemberCards.hands_text(mate), "Waffe in der Hand im Feld", hands_l.text)
	var per := mate.get_node("Perception") as Perception
	check(vis_l.visible and vis_l.text == "%.0fm" % per.orig_visibility_distance(mate),
		"Sichtweite = Formel der Gegner-KI", vis_l.text)
	var rect: Rect2 = hud.elements["soldier%02d" % slot]["screen"]
	check(rect.grow(2.0).encloses(name_l.get_rect()) and rect.grow(2.0).encloses(hands_l.get_rect()),
		"Textzeilen liegen im Feld", "%s %s %s" % [rect, name_l.get_rect(), hands_l.get_rect()])

	# Ohr: näher als 40 m am aktiven Soldaten
	var ear: Control = hud.elements["ear%02d" % slot]["node"]
	var at := mate.global_position
	check(ear.visible, "Ohr in Hörweite")
	mate.global_position = lead.global_position + Vector3(60, 0, 0)
	hud.member_cards.update(slot, mate, lead)
	check(not ear.visible, "kein Ohr jenseits von 40 m")
	mate.global_position = at

	# Sanitäter: Fertigkeit über 40
	var medic: Control = hud.elements["medic%02d" % slot]["node"]
	mate.skill_first_aid = 41.0
	await _frames()
	check(medic.visible, "Sanitäterzeichen ab Fertigkeit 41")
	mate.skill_first_aid = 40.0
	await _frames()
	check(not medic.visible, "kein Sanitäterzeichen bei 40")

	# Schalldämpfer zählt auch, wenn die Waffe nicht in der Hand ist
	var silence: Control = hud.elements["silence%02d" % slot]["node"]
	mate.equip(["kar98k", "colt"])
	mate.remove_meta("back_weapon")
	await _frames()
	check(not silence.visible, "kein Zeichen ohne Schalldämpferwaffe")
	mate.equip(["kar98k", "colt"])
	mate.set_meta("back_weapon", Weapon.new(WeaponDB.get_weapon(&"mp40_sd")))
	await _frames()
	check(silence.visible, "Zeichen mit Schalldämpferwaffe auf dem Rücken")

	# Tot: keine Waffe, keine Zeichen, Name bleibt
	mate.die()
	await _frames()
	check(not mate.alive and name_l.visible and not hands_l.visible and not ear.visible and not silence.visible,
		"Gefallener: nur Name und Sichtweite")
	_finish()


func _frames() -> void:
	for i in 5:
		await get_tree().process_frame
