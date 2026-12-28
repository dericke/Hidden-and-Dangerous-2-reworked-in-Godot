extends "res://tests/test_systems.gd"
## Trupp-Regeln des Originals / original squad rules: Befehlsreichweite 40 m, Haltung abschauen nach Sicht.
##   tools\godot.cmd --headless -- --mission=m01_funkfeuer --autoplay=test_squad_rules

var _lead: Soldier
var _sq: SquadManager


## Kamerad d Meter neben den Anführer stellen und einfrieren (Entfernung exakt, gleiche Höhe).
func _put(s: Soldier, d: float) -> void:
	s.set_physics_process(false)
	_sq.brain_of(s).enabled = false
	s.velocity = Vector3.ZERO
	s.global_position = _lead.global_position + Vector3(d, 0, 0)


## n Physik-Updates lang abschauen lassen (ohne Zufallsrest: bei n = 600 praktisch sicher).
func _watch(s: Soldier, start: int, n := 600) -> int:
	var b := _sq.brain_of(s)
	b._kept_stance = start
	for i in n:
		b._copy_stance(_lead, 1.0 / 60.0)
	return b._kept_stance


func _run() -> void:
	for i in 600:
		if mission() and mission().squad and mission().squad.leader():
			break
		await get_tree().process_frame
	var m := mission()
	check(m != null, "Mission geladen")
	for i in 1200:
		if m.nav_ready:
			break
		await frames(1)
	isolate_enemies([])
	var c: PlayerController = m.controller
	var cm: CommandMenu = c.command_menu
	_sq = m.squad
	_lead = _sq.leader()
	c.set_active(_lead)
	place(_lead, -20, 22, 0.0)
	await seconds(1.0)
	var mates: Array[Soldier] = []
	for mm in _sq.members:
		if mm != _lead:
			mates.append(mm)
			_sq.brain_of(mm).set_order(SquadBrain.Order.HOLD)
	check(mates.size() >= 3, "drei Kameraden")
	var near := mates[0]
	var far := mates[1]
	var other := mates[2]
	var i_near := _sq.members.find(near)
	var i_far := _sq.members.find(far)

	# --- Befehlsreichweite ---
	_put(near, 39.0)
	_put(far, 41.0)
	_put(other, 41.0)
	check(_sq.order_recipients() == ([near] as Array[Soldier]), "an alle: 39 m ja, 41 m nein")
	_sq.order_all(SquadBrain.Order.FOLLOW)
	check(_sq.brain_of(near).order == SquadBrain.Order.FOLLOW and _sq.brain_of(far).order == SquadBrain.Order.HOLD,
		"Direkttaste „Folgen“ erreicht nur den nahen")
	check(cm.open_for(i_near), "Einzelbefehl bei 39 m: Menü öffnet")
	cm.close()
	check(not cm.open_for(i_far), "Einzelbefehl bei 41 m: Menü bleibt zu")
	var labels: Array = cm.key_labels()
	check(labels[0][1] and not labels[1][1], "Num-Liste: 41 m ausgegraut", str(labels))
	check(cm.open_for(-1), "an alle: Menü öffnet, wenn einer in Reichweite ist")
	cm.execute(2, false)    # Stehen bleiben
	cm.close()
	check(_sq.brain_of(near).order == SquadBrain.Order.HOLD, "Menübefehl erreicht den nahen")
	check(cm.open_for(i_near), "Menü für den nahen offen")
	_put(near, 41.0)
	check(cm.recipients().is_empty(), "geht er bei offenem Menü auf 41 m: kein Empfänger mehr")
	cm.close()

	var roe := _sq.brain_of(far).roe
	check(not cm.open_for(-1), "niemand in Reichweite: Menü bleibt zu")
	check(_sq.toggle_roe() == -1 and _sq.brain_of(far).roe == roe, "niemand in Reichweite: Feuerregel unverändert")

	_sq.order_one(far, SquadBrain.Order.MOVE, far.global_position)    # Taktik-Plan
	check(_sq.has_plan(far) and _sq.order_recipients() == ([far] as Array[Soldier]), "Taktik-Plan zählt bei 41 m")
	check(cm.open_for(i_far) and cm.recipients() == ([far] as Array[Soldier]), "Einzelbefehl an Mann mit Plan bei 41 m")
	cm.close()
	_sq.brain_of(far).set_order(SquadBrain.Order.HOLD)

	# --- Haltung abschauen ---
	var prone := Soldier.Stance.PRONE
	var stand := Soldier.Stance.STAND
	_put(other, 3.0)
	_put(far, 4.0)
	_lead.stance_request = prone
	await seconds(2.0)
	check(_lead.stance == prone, "Anführer liegt")
	var b := _sq.brain_of(near)
	b.set_order(SquadBrain.Order.FOLLOW)
	b.enabled = false

	_put(near, 10.0)
	check(_watch(near, stand) == prone, "10 m: übernimmt")
	_put(near, 25.0)
	check(_watch(near, stand) == prone, "25 m mit Sicht: übernimmt")
	_put(near, 40.0)
	check(_watch(near, stand) == stand, "40 m: behält seine Haltung")

	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 8.0, 12.0)
	shape.shape = box
	wall.add_child(shape)
	m.add_child(wall)
	wall.global_position = _lead.global_position + Vector3(5.0, 2.0, 0)
	await frames(3)
	_put(near, 25.0)
	check(_watch(near, stand) == stand, "25 m hinter Mauer: behält seine Haltung")
	_put(near, 10.0)
	check(_watch(near, stand) == prone, "10 m hinter Mauer: übernimmt (unter 15 m immer)")
	wall.queue_free()
	await frames(3)

	var hits := 0
	for i in 2000:
		hits += int(_watch(near, stand, 1) == prone)
	check(hits > 40 and hits < 180, "nicht sofort: je Physik-Update rund 5 % (60 Hz)", str(hits))

	b.set_order(SquadBrain.Order.HOLD)
	check(_watch(near, stand) == stand, "wer nicht folgt, schaut nichts ab")

	# Zusammenspiel mit dem Ablauf je Takt
	_put(near, 10.0)
	near.set_physics_process(true)
	b.enabled = true
	b._kept_stance = stand
	b.set_order(SquadBrain.Order.FOLLOW)
	await seconds(4.0)
	check(near.stance == prone, "Folgender legt sich mit hin", str(near.stance))
	b.stance_override = stand
	await seconds(2.0)
	check(near.stance == stand, "Haltungsbefehl hat Vorrang", str(near.stance))
	b.stance_override = -1
	b.set_order(SquadBrain.Order.HOLD)
	_lead.stance_request = stand
	await seconds(2.0)
	_lead.stance_request = prone
	await seconds(3.0)
	check(near.stance == stand, "Haltender bleibt stehen, wenn sich der Anführer hinlegt", str(near.stance))
	b.set_order(SquadBrain.Order.HOLD, Vector3.ZERO, true)
	await seconds(2.0)
	check(near.stance == Soldier.Stance.CROUCH, "leiser Befehl: geduckt", str(near.stance))
	b.set_order(SquadBrain.Order.HOLD)
	await seconds(2.0)
	check(near.stance == stand, "nach dem leisen Befehl wieder wie vorher", str(near.stance))

	var saved := b.serialize()
	b._kept_stance = prone
	b.deserialize(saved)
	check(b._kept_stance == stand, "Spielstand behält die Haltung")

	_put(near, 5.0)
	near.set_physics_process(true)
	var old := _lead
	_sq.set_active(_sq.members.find(near))
	await seconds(2.0)
	check(_sq.brain_of(old)._kept_stance == prone and old.stance == prone, "abgegebener Soldat bleibt liegen", str(old.stance))

	print("\nERGEBNIS: %d bestanden, %d fehlgeschlagen" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
