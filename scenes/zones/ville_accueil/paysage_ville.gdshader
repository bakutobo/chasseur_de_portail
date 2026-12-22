// Le pays autour du village : les prés, la route, les bois, puis la roche des
// montagnes. La brume est celle de l'environnement (la tempête la change).
//
// Couleurs des sommets (`le_paysage` dans `ville_accueil.py`) : rouge = la
// route, vert = les bois, bleu = la nuance des champs.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform sampler2D herbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_herbe = vec3(0.62, 0.66, 0.4);
uniform vec3 couleur_des_bois : source_color = vec3(0.16, 0.2, 0.11);
uniform vec3 couleur_de_la_route : source_color = vec3(0.5, 0.42, 0.32);
uniform vec3 teinte_roche = vec3(0.62, 0.64, 0.68);
uniform vec3 couleur_neige : source_color = vec3(0.86, 0.87, 0.9);
uniform float hauteur_neige = 205.0;

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(n_monde);
	vec2 p = p_monde.xz;
	float loin = length(p_monde - CAMERA_POSITION_WORLD);
	vec4 grand = texture(bruit, p * 0.0031);
	vec4 moyen = texture(bruit, p * 0.019);
	vec4 fin = texture(bruit, p * 0.13);

	vec3 pre = texture(herbe, p / 3.0).rgb * teinte_herbe;
	pre = mix(pre, texture(herbe, p / 23.0).rgb * teinte_herbe, 0.5);
	pre *= 0.75 + 0.5 * moyen.r;
	pre = mix(pre, pre * vec3(1.65, 1.25, 0.65), smoothstep(0.52, 0.74, COLOR.b + (moyen.b - 0.5) * 0.3));
	vec3 couleur = mix(pre, couleur_de_la_route * (0.7 + 0.6 * fin.b), smoothstep(0.35, 0.65, COLOR.r + (fin.b - 0.5) * 0.4) * step(loin, 400.0));

	// Les bois : des houppes sombres et claires, serrées.
	float bois = smoothstep(0.35, 0.65, COLOR.g + (moyen.g - 0.5) * 0.9);
	vec3 arbres = couleur_des_bois * (0.45 + 1.1 * texture(bruit, p * 0.052).b) * (0.7 + 0.6 * fin.a);
	couleur = mix(couleur, arbres, bois);

	// La roche, là où c'est raide ou haut.
	float e = loin > 500.0 ? 90.0 : 26.0;
	vec3 q = p_monde / e;
	vec3 poids = pow(abs(n), vec3(4.0));
	poids /= poids.x + poids.y + poids.z;
	vec3 c = texture(roche, q.zy).rgb * poids.x + texture(roche, q.xz).rgb * poids.y + texture(roche, q.xy).rgb * poids.z;
	c = mix(c, vec3(dot(c, vec3(0.33))), 0.55) * teinte_roche * (0.6 + 0.8 * moyen.r);
	float raide = 1.0 - smoothstep(0.66, 0.84, n.y + (moyen.b - 0.5) * 0.25);
	raide = max(raide, smoothstep(75.0, 130.0, p_monde.y + (grand.r - 0.5) * 60.0));
	couleur = mix(couleur, c, raide);
	float blanc = smoothstep(0.0, 45.0, p_monde.y - hauteur_neige + (moyen.g - 0.5) * 70.0) * smoothstep(0.42, 0.66, n.y + (moyen.b - 0.5) * 0.3);
	couleur = mix(couleur, couleur_neige * (0.85 + 0.25 * moyen.r), blanc);

	ALBEDO = couleur;
	ROUGHNESS = 0.95;
}
