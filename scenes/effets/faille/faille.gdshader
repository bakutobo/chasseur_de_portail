shader_type spatial;
// Une faille dans le sol (le passif du Fruit du Seuil) : une fissure sombre
// aux bords qui brûlent de bleu. Posée à plat sur un carré allongé :
// UV.x traverse la faille, UV.y la parcourt d'un bout à l'autre.
render_mode unshaded, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled;

uniform vec4 couleur : source_color = vec4(0.373, 0.784, 1.0, 1.0);
// 0 = invisible, 1 = bien ouverte.
uniform float ouverture = 1.0;
// La longueur de la faille en mètres (pour que les dents gardent leur taille).
uniform float longueur = 4.0;

float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(c), hasard(c + vec2(1.0, 0.0)), f.x),
			mix(hasard(c + vec2(0.0, 1.0)), hasard(c + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float force = 0.5;
	for (int i = 0; i < 4; i++) {
		total += bruit(p) * force;
		p = p * 2.1 + vec2(3.1, 7.7);
		force *= 0.5;
	}
	return total;
}

void fragment() {
	float y = UV.y * longueur;
	float x = UV.x * 2.0 - 1.0;
	// La ligne de la faille zigzague un peu.
	float centre = (fbm(vec2(y * 1.3, 0.5)) - 0.5) * 0.5;
	// Elle est plus large au milieu, pointue aux deux bouts.
	float bouts = sin(UV.y * PI);
	float largeur = (0.12 + 0.1 * fbm(vec2(y * 4.0, 2.0))) * bouts * ouverture;
	float d = abs(x - centre) - largeur;
	float dedans = 1.0 - smoothstep(-0.02, 0.0, d);
	float T = TIME;
	float scintille = 0.7 + 0.3 * bruit(vec2(y * 6.0 - T * 4.0, T));
	vec3 bord = mix(couleur.rgb, vec3(1.0), 0.45) * exp(-abs(d) * 30.0) * 1.6 * scintille;
	vec3 halo = couleur.rgb * exp(-max(d, 0.0) * 6.0) * 0.25;
	// De petites fissures qui partent sur les côtés.
	float fissure = pow(1.0 - abs(2.0 * fbm(vec2(x * 3.0, y * 2.5)) - 1.0), 18.0)
			* exp(-max(d, 0.0) * 5.0) * bouts;
	vec3 fond = couleur.rgb * 0.08 * (0.5 + fbm(vec2(y * 3.0 - T, x * 3.0)));
	vec3 col = mix(halo + bord + couleur.rgb * fissure * 0.8, fond + bord * 0.6, dedans);
	float fondu_bord = 1.0 - smoothstep(0.7, 1.0, abs(x));
	col *= ouverture * fondu_bord;
	ALBEDO = col;
	ALPHA = dedans * 0.9 * ouverture;
}
