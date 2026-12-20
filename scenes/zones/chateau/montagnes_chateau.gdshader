// montagnes_chateau : une rangée de montagnes autour du château.
//
// Chaque rangée est un anneau de relief fabriqué par ciel_chateau.gd. Ici :
//   - la roche (texture Poly Haven « dark_rock », posée en triplanaire) et un
//     peu de neige sur les sommets des rangées lointaines ;
//   - le soleil couchant n'éclaire que le HAUT des pentes tournées vers lui :
//     les crêtes rougissent, le pied reste dans l'ombre bleue ;
//   - la brume (« perspective aérienne ») prend la couleur exacte du ciel
//     derrière la montagne : plus la rangée est loin, plus elle s'y perd.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://scenes/zones/chateau/ciel_commun.gdshaderinc"

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float taille_roche = 18.0;
uniform vec3 teinte_roche : source_color = vec3(0.55, 0.58, 0.66);
uniform float neige = 0.0;
uniform float altitude_neige = 160.0;
uniform vec3 couleur_neige : source_color = vec3(0.62, 0.66, 0.76);
// Les crêtes qui rougissent.
uniform vec3 couleur_crete : source_color = vec3(1.0, 0.46, 0.34);
uniform float debut_crete = 0.4;
uniform float force_crete = 2.2;
// La direction du soleil (vers lui), donnée par ciel_chateau.gd.
uniform vec3 direction_soleil = vec3(-0.49, 0.19, 0.85);
// La brume : le maximum, et à quelle distance (en mètres) on y est à moitié.
uniform float brume_max = 0.6;
uniform float demi_distance = 400.0;
// La brume de vallée, plus épaisse au pied des montagnes.
uniform float hauteur_brume_vallee = 8.0;
uniform float force_brume_vallee = 0.85;
// La brume de vallée est à l'ombre : un peu plus sombre que l'horizon.
uniform float ombre_brume_vallee = 0.85;

varying vec3 position_monde;
varying vec3 normale_monde;
varying float hauteur_relative;


void vertex() {
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	hauteur_relative = UV.x;
}


vec3 triplanaire(sampler2D t, vec3 p, vec3 n) {
	vec3 poids = pow(abs(n), vec3(4.0));
	poids /= (poids.x + poids.y + poids.z);
	return texture(t, p.zy).rgb * poids.x + texture(t, p.xz).rgb * poids.y + texture(t, p.xy).rgb * poids.z;
}


void fragment() {
	vec3 p = position_monde / taille_roche;
	vec3 n = normale_monde;
	vec3 albedo = triplanaire(roche, p, n) * teinte_roche;
	// Une deuxième échelle, plus grande, pour casser la répétition.
	albedo *= 0.75 + 0.5 * triplanaire(roche, p * 0.17 + 0.37, n).r;
	// La neige : sur les replats, au-dessus d'une altitude qui ondule.
	float ondule = triplanaire(roche, p * 0.4, n).r * 40.0;
	float sur_replat = smoothstep(0.55, 0.8, n.y);
	float en_haut = smoothstep(altitude_neige - 20.0, altitude_neige + 20.0, position_monde.y + ondule);
	float blanc = neige * sur_replat * en_haut;
	ALBEDO = mix(albedo, couleur_neige, blanc);
	ROUGHNESS = 0.95;
	// Les creux et les pentes raides reçoivent moins de ciel : du modelé.
	float pente = 1.0 - n.y;
	AO = clamp((0.55 + 0.45 * hauteur_relative) * (1.0 - 0.4 * pente), 0.3, 1.0);
	AO_LIGHT_AFFECT = 0.0;
	ALBEDO *= 0.75 + 0.35 * (1.0 - pente);
	vec3 relief = triplanaire(roche_relief, p, n);
	NORMAL_MAP = mix(relief, vec3(0.5, 0.5, 1.0), blanc * 0.7);
	NORMAL_MAP_DEPTH = 1.2;

	// La brume, de la couleur du ciel juste au-dessus de l'horizon.
	vec3 vers_point = position_monde - CAMERA_POSITION_WORLD;
	float distance_point = length(vers_point);
	vec3 regard = vers_point / distance_point;
	vec3 horizon = normalize(vec3(regard.x, clamp(regard.y, 0.01, 0.06), regard.z));
	float brume = brume_max * (1.0 - exp2(-distance_point / demi_distance));
	float vallee = (1.0 - smoothstep(-40.0, hauteur_brume_vallee, position_monde.y)) * force_brume_vallee;
	brume = clamp(brume + vallee * (1.0 - brume), 0.0, 0.985);
	// Les crêtes tournées vers le soleil couchant rougissent, et percent un peu
	// la brume (la lumière du soir porte loin).
	float face_au_soleil = max(dot(n, normalize(direction_soleil)), 0.0);
	float rougeoie = face_au_soleil * smoothstep(debut_crete, 1.0, hauteur_relative) * (1.0 - blanc * 0.3);
	EMISSION = ALBEDO * couleur_crete * force_crete * rougeoie + couleur_crete * blanc * rougeoie * 0.25;
	vec3 couleur_brume = couleur_du_ciel(horizon) * mix(1.0, ombre_brume_vallee, vallee);
	FOG = vec4(couleur_brume, brume * (1.0 - 0.45 * clamp(rougeoie * 1.5, 0.0, 1.0)));
}


void light() {
	// La lumière directe reste faible : le soleil est presque couché (les
	// crêtes rougies sont dans fragment()).
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float force = LIGHT_IS_DIRECTIONAL ? 0.6 : 1.0;
	DIFFUSE_LIGHT += ATTENUATION * ndl * LIGHT_COLOR * force / 3.14159265;
}
