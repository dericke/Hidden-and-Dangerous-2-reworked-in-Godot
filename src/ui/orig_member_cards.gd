class_name OrigMemberCards
extends RefCounted
## Text und Zeichen der Truppfelder unten links (Original C_MemberPanel, Nachbau HD2_SabreSquadron
## src/game/interface_members.cpp): Zeile Rang + Nachname (Stil 0x3A), Waffe in der Hand (0x3B), Sichtweite „%.0fm“
## (0x3C) sowie Ohr, Schalldämpfer- und Sanitäterzeichen. Die Felder selbst zeichnet OrigHud.

const ST_NAME := 0x3A
const ST_HANDS := 0x3B
const ST_VISIBILITY := 0x3C
const EARSHOT := 40.0              ## Ohr: näher als 40 m am aktiven Soldaten (Original EARSHOT_SQ = 1600)
const MEDIC_SKILL := 40.0          ## Sanitäterzeichen: Erste-Hilfe-Fertigkeit über 40

var labels: Array = []             ## je Feld {name, hands, visibility}
var _hud: OrigHud


func _init(hud: OrigHud) -> void:
	_hud = hud
	for i in 6:
		var d := {}
		for key in ["name", "hands", "visibility"]:
			var l := Label.new()
			l.name = "Member%s%d" % [key.capitalize(), i]
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.clip_text = true
			l.visible = false
			l.add_theme_color_override("font_color", Color(0.12, 0.1, 0.07))
			hud.add_child(l)
			d[key] = l
		labels.append(d)


## Lage nach dem Textstil: x/y als Anteil des Feldrechtecks, y = Unterkante der Zeile (wie tabl02); die Sichtweite
## steht rechtsbündig unten im Rechteck „visibility“.
func layout() -> void:
	var vs := _hud.size
	for i in 6:
		var sfx := "%02d" % i
		var panel: Rect2 = _hud.elements.get("soldier" + sfx, {}).get("screen", Rect2())
		var vis: Rect2 = _hud.elements.get("visibility" + sfx, {}).get("screen", Rect2())
		for key in ["name", "hands", "visibility"]:
			var l: Label = labels[i][key]
			var sid: int = {"name": ST_NAME, "hands": ST_HANDS, "visibility": ST_VISIBILITY}[key]
			var st := OrigFonts.style(sid) if OrigFonts.available() else {}
			var px: float
			if not st.is_empty() and OrigFonts.apply(l, sid, vs.y, vs.x):
				px = float(OrigFonts.style_px(sid, vs.y)) * 1.15
			else:
				px = maxf(10.0, panel.size.y * 0.17)
				l.add_theme_font_size_override("font_size", maxi(8, int(px * 0.85)))
			l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			if key == "visibility":
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				l.position = Vector2(vis.position.x, vis.end.y - px)
				l.size = Vector2(vis.size.x, px)
			else:
				var x := panel.size.x * float(st.get("x", 0.05))
				var y := panel.size.y * float(st.get("y", 0.8 if key == "name" else 0.99))
				l.position = Vector2(panel.position.x + x, panel.position.y + y - px)
				l.size = Vector2(panel.size.x - x, px)


## Je Bild: Sichtweite und Ohr ändern sich mit Bewegung und Licht. Label.text/visible lösen nur bei Änderung neu aus.
func update(i: int, m: Soldier, active: Soldier) -> void:
	var sfx := "%02d" % i
	var alive := m != null and m.alive
	_hud._show_el("ear" + sfx, alive and active != null
		and m.global_position.distance_to(active.global_position) < EARSHOT)
	_hud._show_el("silence" + sfx, alive and has_silencer(m))
	_hud._show_el("medic" + sfx, alive and m.skill_first_aid > MEDIC_SKILL)
	var d: Dictionary = labels[i]
	_set_text(d["name"], m.soldier_name if m != null else "")
	_set_text(d["hands"], hands_text(m) if alive else "")
	var v := visibility_of(m, _hud.mission) if m != null else -1.0
	_set_text(d["visibility"], "%.0fm" % v if v >= 0.0 else "")


static func _set_text(l: Label, txt: String) -> void:
	l.text = txt
	l.visible = txt != ""


## Schalldämpferwaffe irgendwo am Mann, auch auf dem Rücken (Original: FindItem, nicht nur in der Hand).
static func has_silencer(m: Soldier) -> bool:
	if CommandMenu.has_silenced(m):
		return true
	var bw := FieldInventory.back_weapon(m)
	return bw != null and bw.data != null and (String(bw.data.sound).begins_with("silenced") or bw.data.noise_radius < 20.0)


## Name dessen, was der Soldat in der Hand hält (Waffe oder Hilfsmittel), sonst leer.
static func hands_text(m: Soldier) -> String:
	var item := -1
	var fallback := ""
	if m.tool != "":
		item = int(OrigHud.TOOL_ITEMS.get(m.tool, -1))
		fallback = m.tool
	else:
		var w := m.current_weapon()
		if w == null:
			return ""
		item = OrigHud.weapon_item(w, m.team)
		fallback = String(TranslationServer.translate(w.data.display_name))
	var label := SAS.item_label(item) if item >= 0 and SAS.available() else ""
	return fallback if label == "" or label.begins_with("#") else label


## Die Weite, aus der Gegner den Soldaten sehen – dieselbe Formel, mit der die Gegner-KI rechnet. Nur dort gültig, wo
## sie damit rechnet (Originalmissionen offline, siehe EnemyBrain._orig_rules); sonst -1.
static func visibility_of(m: Soldier, mission: Node) -> float:
	var p := m.get_node_or_null("Perception") as Perception
	var orig: bool = (mission != null and mission.get("runtime") is LsRuntime and not Net.is_online) \
		or Perception.orig_everywhere()
	if p == null or not orig:
		return -1.0
	p._refresh_light()
	return p.orig_visibility_distance(m)
