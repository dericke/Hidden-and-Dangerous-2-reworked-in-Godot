class_name CutsceneSubtitle
extends Label
## Untertitel während Zwischensequenzen. Das HUD (das sie sonst zeigt) ist dann ausgeblendet; diese Zeile hängt an der
## Ebene der Sequenz. Lage, Größe und Farbe geschätzt [E].

var _runtime: LsRuntime
var _left := 0.0


func _init(runtime: LsRuntime) -> void:
	_runtime = runtime
	name = "CutsceneSubtitle"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	set_anchors_preset(Control.PRESET_FULL_RECT)
	anchor_left = 0.1
	anchor_right = 0.9
	anchor_bottom = 0.93
	add_theme_color_override("font_color", Color(0.95, 0.95, 0.92))
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	add_theme_constant_override("outline_size", 4)
	visible = false
	runtime.subtitle.connect(_on_subtitle)


func _ready() -> void:
	var view := get_viewport_rect().size
	var font := OrigFonts.font("SMALL", view.x) if OrigFonts.available() else null
	if font:
		add_theme_font_override("font", font)
		add_theme_font_size_override("font_size", OrigFonts.style_px(0x2E, view.y, 14))
	else:
		add_theme_font_size_override("font_size", maxi(14, int(view.y * 0.025)))


func _on_subtitle(line: String, seconds: float) -> void:
	if not Settings.subtitles or not _runtime.script_camera_active():
		return
	text = line
	_left = seconds
	visible = line != ""


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0 or not _runtime.script_camera_active():
		visible = false
