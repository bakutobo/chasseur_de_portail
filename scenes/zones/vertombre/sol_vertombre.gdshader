// Le sol de Vertombre : de la terre battue sur les chemins, de l'humus, et un
// tapis de feuilles mortes par-dessus. Quand la ville est délivrée (`verdure`),
// les feuilles laissent la place à une herbe rase.
// Couleurs des sommets (voir `masques` dans vertombre.py) : rouge = le chemin,
// vert = le tapis de feuilles, bleu = l'humidité et la mousse.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D chemin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D chemin_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D humus : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D humus_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D feuilles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D feuilles_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_chemin = vec3(0.30, 0.31, 0.31);
uniform vec3 teinte_humus = vec3(1.7, 1.6, 1.5);
uniform vec3 teinte_feuilles = vec3(1.05, 0.88, 0.70);
uniform vec3 teinte_herbe = vec3(0.42, 0.62, 0.20);
uniform vec3 couleur_mousse = vec3(0.07, 0.095, 0.02);
uniform float verdure : hint_range(0.0, 1.0) = 0.0;

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// Deux lectures de la photo, à deux tailles : on ne voit plus qu'elle se répète.
vec3 lire(sampler2D image, vec2 p, float melange) {
	return mix(texture(image, p).rgb, texture(image, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.37 + 0.31).rgb, melange);
}

float clarte(vec3 c) {
	return dot(c, vec3(0.3, 0.5, 0.2));
}

void fragment() {
	vec2 p = p_monde.xz;
	vec4 large = texture(bruit, p * 0.017);
	vec4 moyen = texture(bruit, p * 0.083);
	vec4 fin = texture(bruit, p * 0.61);
	float melange = smoothstep(0.4, 0.6, moyen.g) * 0.6;

	vec3 c_chemin = lire(chemin, p / 3.4, melange) * teinte_chemin;
	vec3 c_humus = lire(humus, p / 2.6, melange) * teinte_humus;
	vec3 c_feuilles = lire(feuilles, p / 2.8, melange);
	vec3 c_herbe = lire(herbe, p / 2.4, melange);

	// Du plus bas au plus haut : l'humus, le chemin, l'herbe, puis les feuilles.
	float sur_chemin = smoothstep(0.32, 0.68, COLOR.r + (moyen.r - 0.5) * 0.7 + (fin.r - 0.5) * 0.35);
	vec3 couleur = mix(c_humus, c_chemin, sur_chemin);
	vec3 t = mix(texture(humus_relief, p / 2.6).rgb, texture(chemin_relief, p / 3.4).rgb, sur_chemin) * 2.0 - 1.0;

	float touffu = clarte(c_herbe) * 2.2;
	float herbeux = smoothstep(0.42, 0.62, (1.0 - COLOR.r) * mix(0.42, 0.95, verdure) + (moyen.b - 0.5) * 0.8 + (touffu - 0.5) * 0.3);
	vec3 vert = c_herbe * mix(vec3(0.44, 0.42, 0.22), teinte_herbe, verdure) * (0.75 + 0.6 * large.g);
	couleur = mix(couleur, vert, herbeux);
	t = mix(t, texture(herbe_relief, p / 2.4).rgb * 2.0 - 1.0, herbeux);

	// Les feuilles s'entassent par plaques ; sur le chemin il n'en reste que
	// quelques-unes, une par une.
	float tas = COLOR.g * mix(1.0, 0.45, verdure) - 0.32 * sur_chemin + (moyen.a - 0.5) * 0.9 + (clarte(c_feuilles) - 0.16) * 1.6;
	float feuillu = smoothstep(0.38, 0.56, tas);
	vec3 rousseur = mix(vec3(0.95, 0.66, 0.46), vec3(1.05, 0.95, 0.68), large.b) * teinte_feuilles;
	couleur = mix(couleur, c_feuilles * mix(rousseur, vec3(0.8, 0.72, 0.6), verdure * 0.7), feuillu);
	t = mix(t, (texture(feuilles_relief, p / 2.8).rgb * 2.0 - 1.0) * vec3(1.3, 1.3, 1.0), feuillu);

	// L'humidité : plus sombre, plus lisse, et de la mousse là où rien ne passe.
	float humide = smoothstep(0.35, 0.8, COLOR.b + (moyen.r - 0.5) * 0.7);
	float moussu = smoothstep(0.55, 0.8, COLOR.b + (moyen.b - 0.5) * 0.9) * (1.0 - feuillu * 0.75) * (1.0 - sur_chemin);
	couleur = mix(couleur, couleur_mousse * mix(vec3(1.0), vec3(0.95, 1.4, 1.0), verdure) * (0.6 + 0.9 * fin.g), moussu * 0.8);
	couleur *= (0.72 + 0.56 * large.r) * (1.0 - 0.3 * humide);

	vec3 n = normalize(n_monde);
	ALBEDO = couleur;
	ROUGHNESS = mix(0.94, 0.66, humide * (1.0 - moussu));
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(t.x, 0.0, -t.y) * 1.1), 0.0)).xyz);
}
