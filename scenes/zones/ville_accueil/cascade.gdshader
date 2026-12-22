// Une chute d'eau : des filets blancs qui tombent vite, qui s'ouvrent en
// descendant. UV.y : 0 en haut, 1 en bas.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.72, 0.8, 0.82);
uniform float vitesse = 1.9;

void fragment() {
	float chute = TIME * vitesse;
	// L'eau accélère : les motifs s'étirent vers le bas.
	float y = sqrt(UV.y + 0.05);
	float a = texture(bruit, vec2(UV.x * 0.9, y * 0.55 - chute * 0.42)).b;
	float b = texture(bruit, vec2(UV.x * 2.3 + 0.4, y * 0.8 - chute * 0.63)).a;
	float filets = a * 0.6 + b * 0.4;
	float bord = smoothstep(0.0, 0.16, UV.x) * smoothstep(0.0, 0.16, 1.0 - UV.x);
	ALBEDO = couleur * (0.55 + 0.75 * filets);
	ALPHA = clamp(smoothstep(0.25 + 0.2 * UV.y, 0.72, filets * (0.55 + 0.45 * bord) + 0.12) * bord * 0.92, 0.0, 1.0);
	ROUGHNESS = 0.18;
	SPECULAR = 0.6;
	BACKLIGHT = couleur * 0.4;
}
