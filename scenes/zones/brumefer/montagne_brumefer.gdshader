// montagne_brumefer : les montagnes enneigées et les sapins autour de la ville.
// Loin, elles prennent la couleur du ciel juste derrière elles, comme au
// château (`ciel_commun.gdshaderinc`, dont on reprend la couleur).
shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

#include "res://scenes/zones/chateau/ciel_commun.gdshaderinc"

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_roche = vec3(1.7, 1.9, 2.3);
uniform vec3 couleur_neige : source_color = vec3(0.68, 0.73, 0.82);
// 1 : un arbre (les branches sont vertes dessous, blanches dessus).
uniform float arbre = 0.0;
uniform vec3 couleur_arbre : source_color = vec3(0.075, 0.1, 0.095);
uniform float brume_max = 0.93;
uniform float demi_distance = 330.0;

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(n_monde);
	if (arbre > 0.5) {
		// Une branche fine : la lumière la traverse, on l'éclaire comme si elle
		// regardait toujours un peu le ciel.
		n = normalize(vec3(n.x, abs(n.y) + 0.4, n.z));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	float loin = length(p_monde - CAMERA_POSITION_WORLD);
	float grand = texture(bruit, p_monde.xz * 0.004 + p_monde.y * 0.003).r;
	float moyen = texture(bruit, p_monde.xz * 0.028 + p_monde.y * 0.006).r;
	float fin = texture(bruit, p_monde.xz * 0.19 + p_monde.y * 0.03).r;
	if (arbre > 0.5) {
		float blanc = smoothstep(0.3, 0.8, abs(n.y) * 0.75 + (fin - 0.5) * 0.9) * (1.0 - COLOR.r);
		ALBEDO = mix(couleur_arbre * (0.6 + 0.9 * COLOR.g), couleur_neige, blanc * 0.62);
	} else {
		float echelle = loin > 220.0 ? 60.0 : 14.0;
		vec3 q = p_monde / echelle;
		vec3 poids = pow(abs(n), vec3(4.0));
		poids /= poids.x + poids.y + poids.z;
		vec3 c = texture(roche, q.zy).rgb * poids.x + texture(roche, q.xz).rgb * poids.y + texture(roche, q.xy).rgb * poids.z;
		c = mix(c, vec3(dot(c, vec3(0.33))), 0.5) * teinte_roche * (0.6 + 0.8 * moyen);
		float blanc = smoothstep(0.5, 0.74, n.y + (moyen - 0.5) * 0.45 + (fin - 0.5) * 0.25 + (grand - 0.5) * 0.3);
		ALBEDO = mix(c, couleur_neige * (0.85 + 0.25 * moyen), blanc);
	}
	ROUGHNESS = 0.95;
	vec3 regard = (p_monde - CAMERA_POSITION_WORLD) / loin;
	vec3 horizon = normalize(vec3(regard.x, clamp(regard.y, 0.02, 0.12), regard.z));
	float brume = brume_max * (1.0 - exp2(-max(loin - 40.0, 0.0) / demi_distance));
	// La moyenne de quelques directions voisines : sans cela, la photo du ciel
	// dessine des rideaux verticaux sur les montagnes.
	vec3 cote = normalize(cross(horizon, vec3(0.0, 1.0, 0.0)));
	vec3 ciel = vec3(0.0);
	for (int i = -3; i <= 3; i++) {
		ciel += couleur_du_ciel(normalize(horizon + cote * float(i) * 0.09));
	}
	FOG = vec4(ciel / 7.0, brume);
}
