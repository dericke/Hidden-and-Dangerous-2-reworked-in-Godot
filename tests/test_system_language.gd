extends Node
## Sprachvorgabe nach Systemsprache / default language from the system locale.
##   tools\godot.cmd --headless -- --autoplay=test_system_language

func _ready() -> void:
	var all := PackedStringArray(["german", "english", "EnglishUS", "french", "italian", "spanish", "czech"])
	var cases := [
		["en_US", all, "EnglishUS"], ["en_GB", all, "english"], ["en_AU", all, "english"],
		["de_DE", all, "german"], ["de_AT", all, "german"], ["fr_CA", all, "french"], ["it_IT", all, "italian"],
		["es_MX", all, "spanish"], ["cs_CZ", all, "czech"], ["pl_PL", all, "english"],
		["en_US", PackedStringArray(["german", "english"]), "english"],
		["fr_FR", PackedStringArray(["german", "EnglishUS"]), "EnglishUS"],
		["en_US", PackedStringArray(["german"]), "german"],
	]
	var failed := 0
	for c in cases:
		var got: String = Settings.system_language(c[0], c[1])
		if got != c[2]:
			failed += 1
		print("%s  %s %s -> %s" % ["PASS" if got == c[2] else "FAIL", c[0], c[1], got])
	if Settings.language != "german":
		failed += 1
		print("FAIL  Testlauf bleibt deutsch: %s" % Settings.language)
	print("\nERGEBNIS: %d bestanden, %d fehlgeschlagen" % [cases.size() + 1 - failed, failed])
	get_tree().quit(1 if failed > 0 else 0)