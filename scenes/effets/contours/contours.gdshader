shader_type spatial;
// Les contours noirs du style dessin animé.
//
// Ce shader est posé sur un carré collé devant la caméra, qui couvre tout
// l'écran. Il ne dessine rien lui-même : pour chaque pixel, il compare ce
// pixel à ses quatre voisins dans l'image déjà calculée. Il trace un trait
// noir à deux endroits :
//   - là où la PROFONDEUR saute (le bord d'un personnage devant un mur) ;
//   - là où la surface CHANGE DE DIRECTION d'un coup (l'arête d'une caisse).
// Partout ailleurs, il reste transparent.
render_mode unshaded, fog_disabled, depth_test_disabled, cull_disabled;

// À quelle distance de la caméra se trouve chaque pixel.
uniform sampler2D image_profondeur : hint_depth_texture, filter_nearest, repeat_disable;
// Vers où regarde la surface de chaque pixel.
uniform sampler2D image_normales : hint_normal_roughness_texture, filter_nearest, repeat_disable;

uniform vec4 couleur : source_color = vec4(0.04, 0.03, 0.08, 1.0);
// L'épaisseur du trait, en pixels sur un écran de 1080 de haut.
uniform float epaisseur : hint_range(0.5, 4.0) = 1.4;
// Plus ces chiffres sont petits, plus il y a de traits.
uniform float seuil_profondeur : hint_range(0.0, 1.0) = 0.12;
uniform float seuil_normales : hint_range(0.0, 2.0) = 0.55;
// Au-delà de cette distance (en mètres), les traits s'effacent peu à peu.
uniform float distance_max = 70.0;

void vertex() {
	// Le carré est plaqué sur tout l'écran, quelle que soit la caméra.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float profondeur(vec2 uv) {
	return texture(image_profondeur, uv).r;
}

vec3 normale(vec2 uv) {
	return texture(image_normales, uv).rgb * 2.0 - 1.0;
}

void fragment() {
	vec2 pas = epaisseur * (VIEWPORT_SIZE.y / 1080.0) / VIEWPORT_SIZE;
	vec2 droite = vec2(pas.x, 0.0);
	vec2 haut = vec2(0.0, pas.y);

	// --- La profondeur. On regarde si le pixel est « dans l'alignement » de
	// ses voisins : sur une surface plate, gauche + droite = 2 × centre.
	// (Un sol vu en biais ne fait donc pas de faux traits.)
	float centre = profondeur(SCREEN_UV);
	float ecart = abs(profondeur(SCREEN_UV + droite) + profondeur(SCREEN_UV - droite) - 2.0 * centre)
			+ abs(profondeur(SCREEN_UV + haut) + profondeur(SCREEN_UV - haut) - 2.0 * centre);
	float trait_profondeur = smoothstep(seuil_profondeur, seuil_profondeur * 2.0,
			ecart / max(centre, 0.00001));

	// --- Les normales : la surface tourne-t-elle d'un coup ?
	vec3 n = normale(SCREEN_UV);
	float virage = distance(n, normale(SCREEN_UV + droite)) + distance(n, normale(SCREEN_UV - droite))
			+ distance(n, normale(SCREEN_UV + haut)) + distance(n, normale(SCREEN_UV - haut));
	float trait_normales = smoothstep(seuil_normales, seuil_normales * 1.6, virage);

	// La vraie distance du pixel, en mètres, pour effacer les traits au loin
	// (et ne rien tracer sur le ciel, où il n'y a aucune surface).
	vec4 point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, centre, 1.0);
	float distance_pixel = -point.z / point.w;
	float visible = (1.0 - smoothstep(distance_max * 0.6, distance_max, distance_pixel))
			* step(0.0000001, centre);

	ALBEDO = couleur.rgb;
	ALPHA = max(trait_profondeur, trait_normales) * visible * couleur.a;
}
