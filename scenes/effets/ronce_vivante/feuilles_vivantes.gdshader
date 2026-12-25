shader_type spatial;
// Les feuilles de l'arbre du Fruit de Ronce : elles s'ouvrent quand leur
// branche est là, frémissent, puis sèchent et tombent (`fletri`). Le dessin est
// celui de Vertombre : rouge = l'ombre, vert = la palette, bleu = le bois.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D dessin : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 sombre : source_color = vec3(0.20, 0.018, 0.035);
uniform vec3 moyenne : source_color = vec3(0.47, 0.045, 0.06);
uniform vec3 claire : source_color = vec3(0.75, 0.17, 0.10);
uniform vec3 seche : source_color = vec3(0.24, 0.17, 0.12);
uniform vec3 bois : source_color = vec3(0.13, 0.09, 0.08);
uniform float camera_pres = 1.0;
uniform float camera_loin = 2.6;

instance uniform float pousse : instance_index(0) = 1.0;
instance uniform float fletri : instance_index(1) = 0.0;

varying float nuance;
varying float carte;

void vertex() {
	float age = pousse * (1.0 + UV2.y + 0.02) - UV2.x;
	float k = smoothstep(0.0, 1.0, clamp(age / UV2.y, 0.0, 1.0));
	vec3 pied = CUSTOM0.xyz;
	float phase = COLOR.g * 6.2832;
	vec3 vent = vec3(sin(TIME * 1.9 + phase), 0.5 * sin(TIME * 2.7 + phase * 2.0), cos(TIME * 1.6 + phase));
	float secousse = 0.05 + 0.22 * (1.0 - smoothstep(0.1, 0.9, age)) + fletri * 0.15;
	VERTEX = pied + (VERTEX - pied) * k * (1.0 - 0.4 * fletri) + vent * secousse * COLOR.r * k;
	VERTEX.y -= fletri * fletri * (0.8 + 1.8 * COLOR.g);
	nuance = COLOR.b;
	carte = COLOR.g;
}

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(camera_pres, camera_loin, -VERTEX.z) < grain) {
		discard;
	}
	vec4 image = texture(dessin, UV);
	// Elles partent une par une : les plus claires d'abord.
	float tombee = smoothstep(0.0, 0.12, fletri * 1.15 - fract(image.g * 3.7 + carte));
	ALPHA = image.a * (1.0 - tombee);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	float place = clamp(image.g + (nuance - 0.5) * 0.5, 0.0, 1.0);
	vec3 feuille = mix(mix(sombre, moyenne, smoothstep(0.0, 0.5, place)), claire, smoothstep(0.55, 1.0, place));
	feuille = mix(feuille, seche * (0.6 + 0.8 * place), smoothstep(0.0, 0.5, fletri));
	ALBEDO = mix(feuille, bois, image.b) * (0.35 + 0.9 * image.r) * (0.65 + 0.5 * nuance);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.7;
	BACKLIGHT = feuille * 0.5 * (1.0 - image.b) * image.r;
}
