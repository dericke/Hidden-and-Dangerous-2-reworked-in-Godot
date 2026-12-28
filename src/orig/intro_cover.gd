class_name IntroCover
extends ColorRect
## Schwarzbild vom Missionsstart bis zur Eröffnungssequenz. Skripte wie ARCTIC1 r_arc1a_cutscene.scr warten erst
## (Delay(1000)) und starten dann CSC_RunCutscene; ohne Abdeckung sieht man so lange den Trupp am Boden. Andere
## Missionen blenden dafür selbst ab (CSC_FadeOut(1)). Erkannt wird nur der unbedingte Ablauf am Skriptanfang.

const MAX_DELAY_MS := 2000.0   ## spätere Sequenzen sind keine Eröffnung
const GRACE_S := 0.5           ## Zugabe nach dem Delay, danach wird in jedem Fall aufgedeckt

var _rt: LsRuntime
var _left := 0.0


## Summe der Delays (ms) bis CSC_RunCutscene im geradlinigen Skriptanfang, -1 = beginnt nicht mit einer Sequenz.
static func opening_delay_ms(ops: Array) -> float:
	var total := 0.0
	for op in ops:
		match op[0]:
			"atomic", "decl", "assign":
				pass
			"call":
				if op[1] == "CSC_RUNCUTSCENE":
					return total if total <= MAX_DELAY_MS else -1.0
				if op[1] == "DELAY" and not op[2].is_empty():
					if op[2][0][0] != "num":
						return -1.0
					total += float(op[2][0][1])
				elif op[1] == "ENDSCRIPT":
					return -1.0
			_:
				return -1.0
	return -1.0


## Nach dem Skriptstart aufrufen; deckt ab, wenn ein Skript mit einer Sequenz beginnt.
static func attach_if_needed(rt: LsRuntime) -> IntroCover:
	if Net.is_online or rt.mission == null:
		return null
	var delay := -1.0
	for vm in rt.vms:
		delay = maxf(delay, opening_delay_ms(vm.code.ops))
	if delay < 0.0:
		return null
	var c := IntroCover.new()
	c.name = "IntroCover"
	c._rt = rt
	c._left = delay / 1000.0 + GRACE_S
	rt._fade.get_parent().add_child(c)
	return c


func _ready() -> void:
	color = Color.BLACK
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _physics_process(delta: float) -> void:
	_left -= delta
	# aufdecken, sobald die Sequenzkamera steht (nicht schon beim Start: sonst ein Bild Spielkamera)
	if (_rt.in_cutscene and _rt._cut_cam.current) or _left <= 0.0:
		queue_free()
