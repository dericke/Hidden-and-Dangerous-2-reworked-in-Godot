extends RefCounted
## Menu switch "remake_lighting" (this fork), when OFF: sky, ambient, sun and fog from the mission's own lights (extra.json).
## Per preload genutzt (kein class_name).
##
## The 2003 renderer multiplied light by texture directly on screen values. Godot lights in linear space, where the
## same numbers come out far brighter. Giving colour × power as the Color (Godot converts that to linear) with energy 1,
## exposure 1 and linear tonemapping gives the original's product again.
## Lamps are not handled here (orig_extras.gd), and there is no baked lighting: rooms use the outdoor ambient.

const KEY := "remake_lighting"


## Original campaign missions only. Multiplayer keeps upstream's light (mp_day_night.gd changes it at run time).
static func wanted(folder: String) -> bool:
	return folder != "" and not Settings.improvement(KEY) and not Net.is_online


static func apply(mission: Node, env: Environment, sun: DirectionalLight3D) -> void:
	var folder = mission.get("orig_mission")
	if folder == null or not wanted(String(folder)):
		return
	var extra = LsRuntime._read_json(OrigLevel.cache_path(String(folder)) + "/extra.json")
	if typeof(extra) != TYPE_DICTIONARY:
		return
	apply_data(extra, env, sun)


static func apply_data(extra: Dictionary, env: Environment, sun: DirectionalLight3D) -> void:
	var ambient := Color(0, 0, 0)
	var direct: Dictionary = {}
	var fog: Dictionary = {}
	var found := false
	for l in extra.get("lights", []):
		# Bit 0x01 = lights objects at run time (the others are for the lightmap bake); 0x4033 = hidden;
		# "sea_…" is switched on only under water.
		if not (int(l.get("flags", 0)) & 0x01) or l.get("has_4033", false) \
				or not (l.get("sectors", []) as Array).has("Primary sector") \
				or String(l.get("name", "")).to_lower().begins_with("sea_"):
			continue
		match String(l.get("type", "")):
			"ambient":
				var c := scaled(l)
				ambient = Color(ambient.r + c.r, ambient.g + c.g, ambient.b + c.b)
				found = true
			"directional":
				if direct.is_empty():
					direct = l
			"fog":
				if fog.is_empty():
					fog = l
	if not found and direct.is_empty():
		return      # no light data: leave the mission's own settings
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.0
	sun.visible = not direct.is_empty()
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY      # no sun disc painted into the sky
	if not direct.is_empty():
		sun.light_color = scaled(direct)
		sun.light_energy = 1.0
		var r: Array = direct["world_rot"]
		sun.quaternion = Quaternion(r[0], r[1], r[2], r[3]).normalized()
	if not fog.is_empty():
		env.fog_light_color = scaled(fog)
	# The procedural sky shows only below the original's painted backdrop, or where a mission has none.
	var bg: Array = extra.get("scene", {}).get("background_color", [])
	var sm := env.sky.sky_material as ProceduralSkyMaterial if env.sky else null
	if sm and bg.size() == 3:
		var bgc := Color(bg[0], bg[1], bg[2])
		sm.sky_top_color = bgc
		sm.sky_horizon_color = bgc
		sm.ground_horizon_color = bgc
		sm.ground_bottom_color = bgc


static func scaled(l: Dictionary) -> Color:
	var c: Array = l["color"]
	var p := float(l.get("power", 1.0))
	return Color(c[0] * p, c[1] * p, c[2] * p)


## Lamps need the same correction as the rest: a light's faint outer reach looks far brighter in linear space, which
## filled in the areas the original leaves in shadow. A steeper falloff brings them back. The value was chosen by eye
## in ARCTIC2; `--lamp_decay=1.0` is the old falloff.
const LAMP_DECAY := 1.6


static func tune_lamps(mission: Node) -> void:
	var folder = mission.get("orig_mission")
	if folder == null or not wanted(String(folder)):
		return
	var decay := float(Game.cli.get("lamp_decay", str(LAMP_DECAY)))
	for l in mission.find_children("*", "OmniLight3D", true, false):
		(l as OmniLight3D).omni_attenuation = decay
	for l in mission.find_children("*", "SpotLight3D", true, false):
		(l as SpotLight3D).spot_attenuation = decay
