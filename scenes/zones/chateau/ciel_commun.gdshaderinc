// ciel_commun : la couleur du ciel photographié (le HDRI de Poly Haven),
// tournée et teintée comme dans le ciel du château. Partagé par le ciel
// (ciel_chateau.gdshader) et les montagnes (montagnes_chateau.gdshader) :
// la brume des montagnes prend exactement la couleur du ciel derrière elles.

uniform sampler2D ciel_hdr : filter_linear, repeat_enable, hint_default_black;
// Tourne la photo autour de l'axe vertical (en radians) : c'est ciel_chateau.gd
// qui la règle pour que la lueur du couchant soit du côté du soleil.
uniform float rotation_ciel = 0.0;
// La photo est un ciel de fin de jour assez clair : on l'assombrit et on la
// refroidit pour un crépuscule froid.
uniform float exposition = 0.2;
uniform vec3 teinte = vec3(0.8, 0.88, 1.1);
uniform float desaturation = 0.12;
// Le haut du ciel plus sombre (le bleu profond de l'heure bleue).
uniform float zenith_sombre = 0.32;

vec3 couleur_du_ciel(vec3 dir) {
	float azimut = atan(dir.x, -dir.z) + rotation_ciel;
	vec2 uv = vec2(fract(azimut / 6.2831853 + 0.5), acos(clamp(dir.y, -1.0, 1.0)) / 3.14159265);
	vec3 c = textureLod(ciel_hdr, uv, 0.0).rgb * exposition;
	float gris = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(gris), desaturation) * teinte;
	c *= mix(1.0, zenith_sombre, smoothstep(0.05, 0.9, dir.y));
	return c;
}
