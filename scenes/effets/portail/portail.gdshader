shader_type spatial;
// Le tourbillon d'un portail : une spirale lumineuse aspirée vers un trou noir.
// Ce shader est posé sur un simple carré ; il dessine le disque lui-même.
//
// Style dessin animé : la lumière n'est pas en dégradé mais en BANDES nettes
// (sombre, moyen, clair), comme peintes à la main.
render_mode unshaded, cull_disabled;

uniform vec4 couleur : source_color = vec4(0.55, 0.32, 1.0, 1.0);
// Tours par seconde, à peu près.
uniform float vitesse = 1.2;
// Nombre de bras de la spirale.
uniform float bras = 3.0;
// À quel point les bras s'enroulent en allant vers le centre.
uniform float enroulement = 9.0;
// La taille du trou noir au centre (0 = aucun, 1 = tout le disque).
uniform float trou : hint_range(0.0, 0.8) = 0.2;

void fragment() {
	// UV va de 0 à 1 sur le carré. On le recentre : p va de -1 à 1.
	vec2 p = UV * 2.0 - 1.0;
	float rayon = length(p);
	float angle = atan(p.y, p.x);
	float temps = TIME * vitesse * 6.0;

	// Deux spirales : une grande, et une plus fine qui tourne un peu moins vite.
	// La lumière dépend de l'angle ET de la distance au centre.
	float grande = sin(angle * bras + rayon * enroulement - temps);
	float fine = sin(angle * bras * 2.0 + rayon * enroulement * 1.7 - temps * 0.6 + 1.3);
	float lumiere = grande * 0.7 + fine * 0.3;  // Entre -1 et 1.

	// Les bandes : on range la lumière dans trois cases au lieu d'un dégradé.
	float moyen = smoothstep(-0.25, -0.2, lumiere);
	float clair = smoothstep(0.45, 0.5, lumiere);
	vec3 teinte = couleur.rgb * 0.10;
	teinte = mix(teinte, couleur.rgb * 0.75, moyen);
	teinte = mix(teinte, mix(couleur.rgb, vec3(1.0), 0.45) * 1.7, clair);

	// Le trou noir du centre, entouré d'un liseré très clair.
	float dans_le_trou = 1.0 - smoothstep(trou, trou + 0.03, rayon);
	float lisere = smoothstep(trou, trou + 0.03, rayon) * (1.0 - smoothstep(trou + 0.05, trou + 0.08, rayon));
	teinte = mix(teinte, mix(couleur.rgb, vec3(1.0), 0.7) * 2.0, lisere);
	teinte = mix(teinte, vec3(0.01, 0.0, 0.03), dans_le_trou);

	// Le bord du disque brille plus fort.
	teinte += couleur.rgb * pow(rayon, 5.0) * 2.0;

	ALBEDO = teinte;
	// Hors du disque, on ne dessine rien.
	ALPHA = 1.0 - smoothstep(0.93, 1.0, rayon);
}
