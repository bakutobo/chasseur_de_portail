shader_type spatial;
// Le tourbillon d'un portail : une matière lumineuse qui tourne et se fait
// aspirer vers un fond noir, avec un bord de flammes qui bouge.
// Ce shader est posé sur un simple carré ; il dessine le disque lui-même.
//
// Tout est fabriqué avec du « bruit » : une fonction qui donne des taches
// floues au hasard, comme des nuages. En le faisant tourner de plus en plus
// vite vers le centre, les nuages s'étirent en filaments de spirale.
render_mode unshaded, cull_disabled;

uniform vec4 couleur : source_color = vec4(0.55, 0.32, 1.0, 1.0);
// Tours par seconde, à peu près.
uniform float vitesse = 1.2;
// À quel point la matière s'enroule en allant vers le centre.
uniform float enroulement = 5.0;
// La taille du fond noir au centre (0 = aucun, 1 = tout le disque).
uniform float trou : hint_range(0.0, 0.8) = 0.2;

// Un nombre au hasard (entre 0 et 1) pour chaque case d'une grille.
float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

// Le bruit : on mélange en douceur les nombres des quatre coins de la case.
float bruit(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(c), hasard(c + vec2(1.0, 0.0)), f.x),
			mix(hasard(c + vec2(0.0, 1.0)), hasard(c + vec2(1.0, 1.0)), f.x), f.y);
}

// Des nuages : quatre bruits de plus en plus fins, ajoutés.
float nuages(vec2 p) {
	float total = 0.0;
	float force = 0.5;
	for (int i = 0; i < 4; i++) {
		total += bruit(p) * force;
		p = p * 2.03 + vec2(7.3, 1.7);
		force *= 0.5;
	}
	return total;
}

// Fait tourner un point autour du centre.
vec2 tourner(vec2 p, float angle) {
	return vec2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle));
}

void fragment() {
	// Le carré est un peu plus grand que le disque (pour laisser dépasser les
	// flammes du bord) : p vaut 1 au bord du disque.
	vec2 p = (UV * 2.0 - 1.0) * 1.25;
	float rayon = length(p);
	float temps = TIME * vitesse;

	// Deux couches de nuages qui tournent, plus vite près du centre.
	float torsion = enroulement * (1.0 - rayon);
	float fond = nuages(tourner(p, torsion + temps * 1.6) * 2.6);
	float filaments = nuages(tourner(p, torsion * 1.5 + temps * 2.6) * 5.0 + 3.0);
	// On ne garde que les crêtes des nuages : cela fait des fils de lumière.
	float fils = pow(smoothstep(0.42, 0.75, filaments), 1.5);

	// La couleur : sombre au fond, la teinte du portail, presque blanc sur les fils.
	vec3 sombre = couleur.rgb * 0.06;
	vec3 claire = mix(couleur.rgb, vec3(1.0), 0.6);
	vec3 teinte = mix(sombre, couleur.rgb * 0.9, smoothstep(0.3, 0.7, fond));
	teinte += claire * fils * 2.2;

	// Le fond noir du centre : tout s'y éteint peu à peu, sauf un liseré.
	float profondeur = smoothstep(trou * 0.5, trou + 0.35, rayon);
	teinte *= profondeur;
	float lisere = exp(-pow((rayon - trou - 0.06) * 14.0, 2.0));
	teinte += claire * lisere * 0.9;

	// Le bord : un anneau de lumière dont la limite ondule comme des flammes.
	float ondule = nuages(vec2(atan(p.y, p.x) * 2.5 + temps * 2.0, temps * 1.2)) - 0.45;
	float limite = 1.0 + ondule * 0.22;
	float anneau = exp(-pow((rayon - 0.95) * 9.0, 2.0));
	teinte += claire * anneau * 2.4;

	ALBEDO = teinte;
	// Hors du disque (et de ses flammes), on ne dessine rien.
	ALPHA = 1.0 - smoothstep(limite - 0.1, limite + 0.03, rayon);
}
