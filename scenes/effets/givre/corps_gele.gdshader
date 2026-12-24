shader_type spatial;
// Le givre qui prend sur un corps, posé par-dessus son modèle. Il monte des
// pieds (`prise` : 0 rien, 0,4 blanchi par le froid, 1 pris dans la glace).
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D dessin : repeat_enable, filter_linear_mipmap;
uniform float prise = 0.0;
uniform float eclat = 0.0;
uniform float hauteur_du_corps = 1.9;
uniform vec3 pieds = vec3(0.0);
uniform vec3 teinte : source_color = vec3(0.45, 0.78, 0.90);
uniform vec3 blanc : source_color = vec3(0.86, 0.95, 1.0);

varying vec3 monde;
varying vec3 sens;

void vertex() {
	VERTEX += NORMAL * 0.012;
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - pieds;
	sens = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 lire(vec3 p) {
	vec3 poids = pow(abs(sens), vec3(4.0));
	poids /= poids.x + poids.y + poids.z;
	return texture(dessin, p.zy).rgb * poids.x + texture(dessin, p.xz).rgb * poids.y + texture(dessin, p.xy).rgb * poids.z;
}

void fragment() {
	vec3 gros = lire(monde * 0.55);
	vec3 fin = lire(monde * 1.3 + 0.4);
	float ou = monde.y / hauteur_du_corps + (gros.b - 0.5) * 0.7;
	float pris = 1.0 - smoothstep(prise * 1.9 - 0.45, prise * 1.9, ou);
	float glace = smoothstep(0.55, 1.0, prise);
	float bord = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float givre = clamp(fin.r * 0.8 + bord * 0.5 + smoothstep(0.4, 0.8, gros.b) * 0.3, 0.0, 1.0);
	float cassure = max(gros.g, fin.g * 0.6);
	ALBEDO = mix(teinte * 0.40, blanc * 0.8, clamp(givre * givre + cassure, 0.0, 1.0));
	EMISSION = teinte * (0.05 * glace * (0.4 + bord * 2.0)) + blanc * eclat * (0.4 + bord);
	ROUGHNESS = mix(0.7, 0.10, glace * (1.0 - givre * 0.6));
	SPECULAR = 0.7;
	ALPHA = pris * clamp(mix(givre * 0.85, 0.52 + 0.4 * givre + 0.4 * cassure, glace), 0.0, 0.94);
}
