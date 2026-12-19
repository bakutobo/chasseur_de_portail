shader_type spatial;
// L'éclat d'un coup : une étoile à pointes qui jaillit, puis un anneau qui
// s'écarte. C'est le « PAF ! » des dessins animés.
//
// Ce shader est posé sur un simple carré, toujours tourné vers la caméra.
// Le script `impact.gd` fait avancer `avance` de 0 à 1 : c'est le film de l'éclat.
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 couleur : source_color = vec4(1.0, 0.85, 0.35, 1.0);
// Où on en est : 0 = le coup vient de toucher, 1 = l'éclat a disparu.
uniform float avance : hint_range(0.0, 1.0) = 0.0;
// La largeur de l'éclat, en mètres.
uniform float taille = 1.6;
// Nombre de pointes de l'étoile.
uniform float pointes = 7.0;
// Pour que deux éclats ne se ressemblent pas (un angle, en radians).
uniform float rotation = 0.0;

void vertex() {
	// On garde la position du carré mais on efface sa rotation : il fait
	// toujours face à la caméra.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= taille;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rayon = length(p);
	float angle = atan(p.y, p.x) + rotation;

	// --- L'étoile. Elle grandit très vite puis se creuse par le milieu.
	float grandeur = 1.0 - pow(1.0 - avance, 4.0);
	// Le bord de l'étoile : loin dans l'axe d'une pointe, près entre deux.
	float bord = mix(0.22, 0.95, pow(abs(cos(angle * pointes * 0.5)), 5.0)) * grandeur;
	float creux = smoothstep(0.25, 1.0, avance);
	float etoile = step(rayon, bord) * step(bord * creux, rayon);
	// Le cœur de l'étoile est blanc.
	float coeur = step(rayon, bord * 0.55);

	// --- L'anneau : un cercle fin qui s'écarte et s'amincit.
	float epaisseur = 0.07 * (1.0 - avance);
	float anneau = step(abs(rayon - grandeur * 0.9), epaisseur);

	ALBEDO = mix(couleur.rgb * 1.6, vec3(1.0), coeur * etoile);
	ALPHA = max(etoile, anneau) * step(avance, 0.999);
}
