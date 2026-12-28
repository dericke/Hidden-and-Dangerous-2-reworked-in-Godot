shader_type spatial;
// Schneeflocke (Bild wie zuvor: StandardMaterial3D mit Partikel-Billboard und weichem Rand). Zusätzlich: führt ein
// Skript die Kamera, werden die Flocken in einen Kasten um sie zurückgefaltet. Das Original füllt diesen Kasten
// ständig neu; hier ließe eine schnell fliegende Kamera die Flocken sonst hinter sich.
render_mode unshaded, blend_mix, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 albedo : source_color = vec4(0.95, 0.97, 1.0, 0.9);
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float proximity_fade_distance = 0.4;
uniform bool wrap = false;
uniform vec3 wrap_half = vec3(30.0, 15.0, 30.0);

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	if (wrap) {
		pos = CAMERA_POSITION_WORLD + mod(pos - CAMERA_POSITION_WORLD + wrap_half, 2.0 * wrap_half) - wrap_half;
	}
	mat4 face = mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(pos, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = albedo.rgb * tex.rgb * COLOR.rgb;
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	ALPHA = albedo.a * tex.a * COLOR.a
		* clamp(1.0 - smoothstep(behind.z + proximity_fade_distance, behind.z, VERTEX.z), 0.0, 1.0);
}
