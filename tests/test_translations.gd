extends Node
## Prüft locale/ui_texts.csv / checks the translation table (see locale/TRANSLATING.md).
##   tools\godot.cmd --headless -- --autoplay=test_translations

const CSV := "res://locale/ui_texts.csv"

var passed := 0
var failed := 0


func check(ok: bool, what: String, detail := "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])


## Format placeholders in order, e.g. ["%s", "%d"]; "50 %" in running text does not count.
func placeholders(re: RegEx, text: String) -> Array:
	return re.search_all(text).map(func(m): return m.get_string())


func _ready() -> void:
	var re := RegEx.create_from_string("%(%|[-+0-9.]*[sdf])")
	var f := FileAccess.open(CSV, FileAccess.READ)
	check(f != null, "Tabelle lesbar / table readable")
	if f == null:
		get_tree().quit(1)
		return
	var head := f.get_csv_line()
	var rows := 0
	var short_rows: Array = []
	var no_base: Array = []
	var broken: Array = []
	var untranslated := {}   # language -> first key without a translation
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == 1 and row[0] == "":
			continue
		rows += 1
		if row.size() != head.size():
			short_rows.append(row[0].left(60))
			continue
		var want := placeholders(re, row[0])
		for i in range(1, head.size()):
			var lang := head[i]
			if row[i] == "":
				if lang == "de" or lang == "en":
					no_base.append("%s: %s" % [lang, row[0].left(60)])
				elif not untranslated.has(lang):
					untranslated[lang] = row[0]
			elif placeholders(re, row[i].replace("\\n", "\n")) != want:
				broken.append("%s: %s" % [lang, row[0].left(60)])
	check(rows > 0 and short_rows.is_empty(), "Jede Zeile hat alle Spalten / every row has all columns", str(short_rows))
	check(no_base.is_empty(), "de und en vollständig / de and en complete", str(no_base))
	check(broken.is_empty(), "Platzhalter wie im Schlüssel / placeholders match the key", str(broken))

	# an untranslated line shows the English text
	var before := TranslationServer.get_locale()
	for lang in untranslated:
		var key: String = untranslated[lang]
		TranslationServer.set_locale("en")
		var english := tr(key)
		TranslationServer.set_locale(lang)
		check(tr(key) == english, "%s: fehlt → Englisch / missing → English" % lang, tr(key).left(60))
	TranslationServer.set_locale(before)

	print("\nERGEBNIS: %d bestanden, %d fehlgeschlagen" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
