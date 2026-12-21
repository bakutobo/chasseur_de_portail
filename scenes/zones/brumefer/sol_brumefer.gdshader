// sol_brumefer : le sol des rues. Pavés mouillés au milieu, neige tassée et
// sale sur les bords, neige propre contre les murs, suie devant la forge.
// Couleurs des sommets (voir `masques` dans brumefer.py) : rouge = pavés,
// vert = neige, bleu = suie.
shader_type spatial;

uniform sampler2D pave : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pave_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pave_rugosite : filter_linear_mipmap, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terre_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float taille_pave = 3.0;
uniform float taille_terre = 3.4;
uniform vec3 teinte_pave = vec3(1.35, 1.48, 1.7);
uniform vec3 teinte_terre = vec3(0.42, 0.43, 0.46);
uniform vec3 couleur_neige : source_color = vec3(0.74, 0.78, 0.85);
uniform vec3 couleur_gadoue : source_color = vec3(0.42, 0.43, 0.46);

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 griser(vec3 c, float k) {
	return mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), k);
}

void fragment() {
	vec2 p = p_monde.xz;
	float b1 = texture(bruit, p * 0.11).r;
	float b2 = texture(bruit, p * 0.37 + 0.3).r;
	float b3 = texture(bruit, p * 1.6 + 0.7).r;
	float detail = b1 * 0.45 + b2 * 0.35 + b3 * 0.2 - 0.5;

	vec3 c_pave = griser(texture(pave, p / taille_pave).rgb, 0.75) * teinte_pave;
	vec3 n_pave = texture(pave_relief, p / taille_pave).rgb * 2.0 - 1.0;
	float r_pave = texture(pave_rugosite, p / taille_pave).r;
	vec3 c_terre = griser(texture(terre, p / taille_terre).rgb, 0.7) * teinte_terre;
	vec3 n_terre = texture(terre_relief, p / taille_terre).rgb * 2.0 - 1.0;

	float dalle = smoothstep(0.35, 0.65, COLOR.r + detail * 0.9);
	vec3 couleur = mix(c_terre, c_pave, dalle);
	vec3 t = mix(n_terre, n_pave * vec3(1.2, 1.2, 1.0), dalle);
	// Les joints des pavés sont plus sombres : la neige y reste plus longtemps.
	float clair = dot(texture(pave, p / taille_pave, 1.0).rgb, vec3(0.33));
	float joint = dalle * (1.0 - smoothstep(0.035, 0.085, clair));
	couleur *= (0.75 + 0.5 * b1) * (1.0 - 0.45 * joint);

	// L'humidité : le pavé brille par plaques, là où la neige a fondu.
	float mouille = smoothstep(0.42, 0.68, b1 + (0.5 - COLOR.g) * 0.35);
	couleur *= 1.0 - 0.35 * mouille;
	float r = mix(mix(0.95, r_pave, dalle), 0.24, mouille * 0.75);

	couleur *= 1.0 - 0.62 * COLOR.b * (0.7 + 0.6 * b2);

	// La gadoue borde la neige, puis la neige elle-même.
	float n = (COLOR.g + detail * 1.0 + joint * 0.2) * smoothstep(0.0, 0.15, COLOR.g);
	float gadoue = smoothstep(0.28, 0.46, n);
	float blanc = smoothstep(0.44, 0.7, n);
	couleur = mix(couleur, couleur_gadoue * (0.8 + 0.4 * b3), gadoue * 0.75);
	couleur = mix(couleur, couleur_neige * (0.84 + 0.22 * b2) * (1.0 - 0.4 * COLOR.b), blanc);
	r = mix(r, 0.62, gadoue * 0.7);
	r = mix(r, 0.9, blanc);

	// La neige est bosselée par les pas et le vent.
	float pas = 0.04;
	float hx = texture(bruit, (p + vec2(pas, 0.0)) * 0.35).r - texture(bruit, (p - vec2(pas, 0.0)) * 0.35).r;
	float hz = texture(bruit, (p + vec2(0.0, pas)) * 0.35).r - texture(bruit, (p - vec2(0.0, pas)) * 0.35).r;
	vec3 n_sol = normalize(n_monde);
	vec3 dessous = normalize(n_sol + vec3(t.x, 0.0, -t.y) * (1.0 - blanc * 0.9) * (1.0 - gadoue * 0.45));
	float loin = 1.0 / (1.0 + length(p_monde - CAMERA_POSITION_WORLD) / 9.0);
	vec3 neige_n = normalize(n_sol - vec3(hx, 0.0, hz) * 1.5 * loin);
	ALBEDO = couleur;
	ROUGHNESS = r;
	SPECULAR = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(dessous, neige_n, blanc)), 0.0)).xyz);
}
