shader_type spatial;
// Le tourbillon d'un portail : une spirale lumineuse qui tourne dans un disque.
// Ce shader est posé sur un simple carré ; il dessine le disque lui-même.
render_mode unshaded, cull_disabled;

uniform vec4 couleur : source_color = vec4(0.55, 0.32, 1.0, 1.0);
// Tours par seconde, à peu près.
uniform float vitesse = 1.2;
// Nombre de bras de la spirale.
uniform float bras = 3.0;

void fragment() {
	// UV va de 0 à 1 sur le carré. On le recentre : p va de -1 à 1.
	vec2 p = UV * 2.0 - 1.0;
	float rayon = length(p);
	float angle = atan(p.y, p.x);

	// Une spirale : la lumière dépend de l'angle ET de la distance au centre.
	float spirale = sin(angle * bras + rayon * 9.0 - TIME * vitesse * 6.0);
	float lumiere = smoothstep(-0.2, 0.9, spirale) * smoothstep(0.0, 0.8, rayon);

	vec3 fond = couleur.rgb * 0.06;
	vec3 teinte = mix(fond, couleur.rgb * 1.8, lumiere);
	teinte += couleur.rgb * pow(rayon, 5.0) * 2.0;  // Le bord brille plus fort.

	ALBEDO = teinte;
	// Hors du disque, on ne dessine rien.
	ALPHA = 1.0 - smoothstep(0.93, 1.0, rayon);
}
