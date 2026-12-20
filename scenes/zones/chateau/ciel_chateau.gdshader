// ciel_chateau : le ciel du crépuscule au-dessus du château abandonné.
//
// Trois couches, de la plus lointaine à la plus proche :
//   1. la photo d'un vrai ciel de crépuscule (HDRI de Poly Haven, CC0),
//      tournée pour que la lueur du couchant soit du côté du soleil ;
//   2. quelques étoiles pâles en haut, et la lune, ronde et froide ;
//   3. des nuages de bruit qui défilent lentement, rosis par en dessous du
//      côté du soleil couchant, bleu ardoise de l'autre côté.
// Le soleil est la lumière LIGHT0 (le DirectionalLight3D « Soleil »).
shader_type sky;
// La brume du décor ne voile pas le ciel : les montagnes ont déjà la couleur
// exacte du ciel derrière elles.
render_mode disable_fog;

#include "res://scenes/zones/chateau/ciel_commun.gdshaderinc"

// Les nuages.
uniform sampler2D bruit_nuages : filter_linear_mipmap, repeat_enable;
uniform float echelle_nuages = 0.16;
uniform vec2 vent = vec2(0.0045, 0.0018);
uniform float couverture = 0.5;
uniform float douceur = 0.2;
uniform float opacite_nuages = 0.9;
uniform vec3 ombre_nuages : source_color = vec3(0.09, 0.1, 0.15);
uniform vec3 bord_couchant : source_color = vec3(1.0, 0.68, 0.58);
uniform float force_couchant = 0.36;
// La lune.
uniform vec3 direction_lune = vec3(0.25, 0.42, -0.87);
uniform float taille_lune = 0.026;
uniform vec3 couleur_lune : source_color = vec3(0.86, 0.9, 1.0);
uniform float force_lune = 3.0;
// Les étoiles.
uniform float force_etoiles = 0.5;
// Sous l'horizon (caché presque partout par les montagnes et la brume).
uniform vec3 couleur_sous_horizon : source_color = vec3(0.1, 0.11, 0.16);
// Pour la lumière ambiante et les reflets (le calcul dans le « cubemap ») :
// on garde des salles aussi sombres qu'avant.
uniform float force_ambiance = 0.45;


float densite(vec2 p, float t) {
	vec2 v = vent * t;
	float a = texture(bruit_nuages, p + v).r;
	float b = texture(bruit_nuages, p * 2.7 - v * 1.6 + vec2(a * 0.12)).r;
	float c = texture(bruit_nuages, p * 6.3 + v * 2.4).r;
	return a * 0.58 + b * 0.29 + c * 0.13;
}


float hasard(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}


void sky() {
	vec3 dir = EYEDIR;
	vec3 c = couleur_du_ciel(dir);
	float hauteur = dir.y;

	if (!AT_CUBEMAP_PASS) {
		// Les étoiles : très pâles, seulement là où le ciel est sombre.
		vec3 q = dir * 260.0;
		vec3 case_etoile = floor(q);
		float h = hasard(case_etoile);
		float dans_la_case = length(fract(q) - 0.5);
		float etoile = step(0.9965, h) * smoothstep(0.32, 0.0, dans_la_case);
		etoile *= smoothstep(0.25, 0.75, hauteur) * (0.5 + 0.5 * sin(TIME * (1.0 + h * 3.0) + h * 40.0));
		c += vec3(0.8, 0.86, 1.0) * etoile * force_etoiles * fract(h * 97.0);

		// La lune et son halo.
		vec3 m = normalize(direction_lune);
		float angle = acos(clamp(dot(dir, m), -1.0, 1.0));
		float disque = 1.0 - smoothstep(taille_lune * 0.9, taille_lune, angle);
		vec3 locale = (dir - m) / taille_lune;
		float mers = texture(bruit_nuages, locale.xy * 0.18 + vec2(0.3, 0.7)).r;
		vec3 lune = couleur_lune * force_lune * (0.78 + 0.32 * mers);
		c = mix(c, lune, disque);
		c += couleur_lune * (exp(-angle * 9.0) * 0.12 + exp(-angle * 45.0) * 0.25) * force_lune * 0.25;
	}

	// Les nuages, projetés sur un plafond plat.
	if (hauteur > 0.0) {
		vec2 p = dir.xz / (hauteur + 0.1) * echelle_nuages;
		// Étirés dans le sens du vent : des bancs longs, pas des boules de coton.
		p *= vec2(0.5, 1.1);
		float d = densite(p, TIME);
		float nuage = smoothstep(couverture, couverture + douceur, d);
		nuage *= smoothstep(0.015, 0.2, hauteur) * opacite_nuages;
		if (nuage > 0.001) {
			vec3 soleil = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
			vec2 vers_soleil = normalize(soleil.xz + vec2(0.0001));
			float d2 = densite(p + vers_soleil * 0.035, TIME);
			float eclaire = clamp(1.0 - (d2 - d) * 7.0, 0.0, 1.0);
			float proche = max(dot(dir, soleil), 0.0);
			float vers_le_couchant = pow(proche, 5.0);
			// Le bord des nuages (fin) laisse passer la lumière : un liseré net.
			float bord = smoothstep(0.0, 0.35, nuage) * (1.0 - smoothstep(0.35, 0.9, nuage));
			// Le côté à l'ombre prend la couleur du ciel ; le soleil bas rosit le
			// dessous des nuages, très fort près du couchant.
			vec3 fond = mix(c * 1.1, ombre_nuages, 0.45);
			float lumiere = eclaire * (0.03 + 0.45 * bord) + 2.4 * vers_le_couchant * (0.3 + bord);
			vec3 couleur_nuage = fond + bord_couchant * force_couchant * lumiere;
			// La lune éclaire un peu les nuages qui passent devant elle.
			float vers_lune = max(dot(dir, normalize(direction_lune)), 0.0);
			couleur_nuage += couleur_lune * pow(vers_lune, 60.0) * 0.6 * (0.3 + bord);
			c = mix(c, couleur_nuage, nuage);
		}
	}

	// Sous l'horizon : une brume unie.
	c = mix(c, couleur_sous_horizon, smoothstep(0.0, -0.1, hauteur));

	if (AT_CUBEMAP_PASS) {
		c *= force_ambiance;
	}
	COLOR = c;
}
