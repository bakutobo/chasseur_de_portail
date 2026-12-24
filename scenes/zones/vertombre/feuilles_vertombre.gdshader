// Les feuilles de Vertombre : les couronnes des arbres, les fougères, les
// feuilles des ronces et le lierre. Des cartes à trous qui bougent au vent.
//
// Les images (`rameaux.png`, `sousbois.png`) ne portent pas de couleurs mais des
// MASQUES : rouge = l'ombre et la lumière du dessin, vert = la place dans la
// palette, bleu = le bois. Trois teintes de palette suffisent donc à faire
// passer toute la forêt de l'automne au vert (`MatieresVertombre.reverdir`).
// Couleur des sommets : rouge = combien ce point bouge au vent, vert = le rythme
// de la carte, bleu = sa nuance (du cœur sombre au bord clair de la couronne).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D image_feuilles : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_sombre : source_color = vec3(0.36, 0.12, 0.04);
uniform vec3 teinte_moyenne : source_color = vec3(0.72, 0.32, 0.07);
uniform vec3 teinte_claire : source_color = vec3(0.92, 0.64, 0.2);
uniform vec3 teinte_du_bois : source_color = vec3(0.2, 0.15, 0.1);
uniform vec3 transparence : source_color = vec3(0.5, 0.24, 0.06);
// D'un arbre à l'autre, la palette glisse : l'un est rouge, l'autre doré.
uniform float ecart_des_arbres = 0.55;
uniform float seuil : hint_range(0.0, 1.0) = 0.4;
uniform float taille_image = 2048.0;
uniform vec3 sens_du_vent = vec3(0.92, 0.0, -0.4);
uniform float balancement = 0.22;
uniform float frisson = 0.05;

varying float nuance;
varying float arbre;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Les voisins bougent ensemble : une rafale traverse la forêt.
	float rafale = 0.55 + 0.45 * sin(TIME * 0.31 - p.x * 0.045 + p.z * 0.03);
	float balance = sin(TIME * 0.8 + p.x * 0.09 + p.z * 0.07) * 0.7 + sin(TIME * 1.7 + p.z * 0.16) * 0.3;
	float phase = COLOR.g * 6.2832;
	float vite = sin(TIME * 5.3 + phase) * 0.6 + sin(TIME * 8.1 + phase * 1.7) * 0.4;
	VERTEX += (sens_du_vent * balance * balancement + NORMAL * vite * frisson) * COLOR.r * rafale;
	nuance = COLOR.b;
	arbre = textureLod(bruit, floor(p.xz / 13.0) * 0.137 + p.xz * 0.004, 0.0).r;
}

void fragment() {
	vec4 dessin = texture(image_feuilles, UV);
	vec2 pixels = UV * taille_image;
	float lod = 0.5 * log2(max(dot(dFdx(pixels), dFdx(pixels)), dot(dFdy(pixels), dFdy(pixels))));
	// Une carte vue par la tranche montrerait des traits : on l'efface.
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float de_face = smoothstep(0.08, 0.3, abs(dot(face, VIEW)));
	ALPHA = dessin.a * (1.0 + max(lod, 0.0) * 0.3) * de_face;
	ALPHA_SCISSOR_THRESHOLD = seuil;

	float place = clamp(dessin.g + (nuance - 0.5) * 0.45 + (arbre - 0.5) * 2.0 * ecart_des_arbres, 0.0, 1.0);
	vec3 feuille = mix(mix(teinte_sombre, teinte_moyenne, smoothstep(0.0, 0.5, place)), teinte_claire, smoothstep(0.5, 1.0, place));
	vec3 couleur = mix(feuille, teinte_du_bois, dessin.b) * (0.35 + 0.95 * dessin.r) * (0.6 + 0.5 * nuance);
	ALBEDO = couleur;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	BACKLIGHT = transparence * (1.0 - dessin.b) * dessin.r;
}
