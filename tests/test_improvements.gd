extends "res://tests/test_gameplay.gd"
## Every change to the original game (Settings.IMPROVEMENTS) can be switched in both options menus, is saved, and has its
## texts in all languages. Needs no original game data:
##   godot --headless --path . -- --autoplay=test_improvements --profiles_dir=user://test_improvements --noimport


func _named(root: Node, n: String) -> BaseButton:
	return root.find_child(n, true, false) as BaseButton


func _run() -> void:
	await frames(10)
	var menu := get_tree().current_scene
	menu.options_page = "game"
	menu.show_menu("options")
	await frames(3)
	var open := _named(menu, "bimprovements")
	check(open != null, "GAME page leads to the changes")
	open.pressed.emit()
	await frames(3)
	check(menu.options_page == "improvements", "Page opens")
	var keys: Array = Settings.IMPROVEMENTS.keys()
	check(keys.size() > 0 and Settings.PROFILE_KEYS["improvements"] == keys, "All of them are saved", str(keys))
	for key: String in keys:
		check(typeof(Settings.get(key)) == TYPE_BOOL, "%s: has a setting" % key)
		for on in [false, true]:
			var b := _named(menu, "%s_%s" % [key, "on" if on else "off"])
			check(b != null and not b.disabled, "%s: button %s" % [key, "on" if on else "off"])
			if b == null:
				continue
			b.pressed.emit()
			await frames(3)
			check(Settings.get(key) == on and Settings.improvement(key) == on, "%s: switched %s" % [key, "on" if on else "off"])
		var cfg := ConfigFile.new()
		cfg.set_value("improvements", key, false)
		Settings.load_from_config(cfg)
		check(Settings.get(key) == false, "%s: loaded from the file" % key)
		Settings.set(key, true)
		var d: Dictionary = Settings.IMPROVEMENTS[key]
		for lang in ["de", "en", "fr", "it", "es", "cs"]:
			var t := TranslationServer.get_translation_object(lang)
			check(t != null and t.get_message(d["label"]) != &"" and t.get_message(d["hint"]) != &"", "%s: texts in %s" % [key, lang])
		# One that needs another cannot be on without it
		var needs := String(d.get("needs", ""))
		if needs != "":
			Settings.set(needs, false)
			menu.show_menu("options")
			await frames(3)
			check(not Settings.improvement(key) and _named(menu, key + "_on").disabled, "%s: off and locked without %s" % [key, needs])
			Settings.set(needs, true)

	# The pause menu's options
	var o = load("res://src/ui/options_menu.gd").new()
	get_tree().root.add_child(o)
	await frames(3)
	for key: String in keys:
		var c := _named(o, key) as CheckBox
		check(c != null and c.button_pressed, "Pause menu: %s" % key)
		if c:
			c.button_pressed = false
			check(Settings.get(key) == false, "Pause menu: %s switched off" % key)
			c.button_pressed = true
	o.queue_free()
	_finish()
