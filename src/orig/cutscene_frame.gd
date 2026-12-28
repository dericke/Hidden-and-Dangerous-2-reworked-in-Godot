class_name CutsceneFrame
extends CanvasLayer
## Bildausschnitt der Zwischensequenzen wie im Original: 16:9 mit dem Sichtwinkel der Mission (waagerecht), so groß wie
## der Bildschirm es zulässt. Balken nur an zwei Seiten: links/rechts auf breiteren, oben/unten auf schmaleren Schirmen.
## [B] RunCutscene setzt das Seitenverhältnis 16:9 und den Sichtwinkel aus scene2 0x3010 (extra.json scene.camera_fov).

const ASPECT := 16.0 / 9.0
const FALLBACK_FOV := 80.0   ## Grad waagerecht; so steht es in fast allen Originalmissionen

var fov_h := FALLBACK_FOV    ## Sichtwinkel der laufenden Sequenz (CSC_SetCameraFOV ändert ihn)
var mission_fov := FALLBACK_FOV
var _bars: Array[ColorRect] = []


func _init() -> void:
	layer = 29               # über dem 3D-Bild, unter Blende und Untertiteln (30)
	visible = false
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		_bars.append(bar)


## Sichtwinkel der Mission aus extra.json übernehmen (Bogenmaß)
func load_mission(extra: Variant) -> void:
	var scene: Dictionary = extra.get("scene", {}) if extra is Dictionary else {}
	var rad := float(scene.get("camera_fov", 0.0))
	mission_fov = rad_to_deg(rad) if rad > 0.0 else FALLBACK_FOV


## Größtes 16:9-Rechteck in der Mitte eines Bildes der Größe size
static func picture_rect(size: Vector2) -> Rect2:
	var s := Vector2(size.x, size.x / ASPECT)
	if s.y > size.y:
		s = Vector2(size.y * ASPECT, size.y)
	return Rect2((size - s) * 0.5, s)


func start() -> void:
	fov_h = mission_fov


## Kamera und Balken an die aktuelle Fenstergröße anpassen (jedes Bild, das Fenster kann sich ändern)
func fit(cam: Camera3D) -> void:
	var size := cam.get_viewport().get_visible_rect().size
	var pic := picture_rect(size)
	if size.x / size.y > ASPECT:
		# breiter als 16:9: die Höhe füllt den Schirm
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_h) * 0.5) / ASPECT))
		_bars[0].position = Vector2.ZERO
		_bars[0].size = Vector2(pic.position.x, size.y)
		_bars[1].position = Vector2(pic.end.x, 0.0)
		_bars[1].size = Vector2(size.x - pic.end.x, size.y)
	else:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.fov = fov_h
		_bars[0].position = Vector2.ZERO
		_bars[0].size = Vector2(size.x, pic.position.y)
		_bars[1].position = Vector2(0.0, pic.end.y)
		_bars[1].size = Vector2(size.x, size.y - pic.end.y)
	visible = true


## Sequenz vorbei: Balken weg, Kamera wie zuvor (Schein-Zwischensequenzen nutzen dieselbe Kamera)
func stop(cam: Camera3D) -> void:
	visible = false
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.fov = 75.0
