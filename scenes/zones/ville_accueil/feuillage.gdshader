// Le feuillage des arbres : des cartes à trous qui bougent au vent.
//
// Chaque carte (voir `arbres.py`) montre un rameau de `feuilles.png`. Godot
// la dessine des deux côtés et ne garde que les pixels des feuilles.
// La couleur des sommets règle le vent : rouge = combien ce point bouge
// (0 au cœur de l'arbre, 1 au bout des rameaux), vert = un décalage propre à
// chaque carte, bleu = la nuance de la masse de feuillage.
//
// Le vent fait deux choses : toute la couronne se balance lentement (plus
// fort en haut), et chaque carte frémit vite, de quelques centimètres.
// Les normales viennent de Blender (du cœur de la couronne vers l'extérieur) :
// sur l'envers des cartes, Godot les retourne tout seul, et on les remet à
// l'endroit, pour que la couronne soit éclairée comme un seul volume.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D image_feuilles : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 teinte_claire : source_color = vec3(1.04, 1.03, 0.9);
uniform vec3 teinte_sombre : source_color = vec3(0.8, 0.86, 0.78);
uniform float seuil : hint_range(0.0, 1.0) = 0.42;
uniform float taille_image = 1024.0;
// Le vent : son sens (comme les tissus et la fumée), sa force, sa vitesse.
uniform vec3 sens_du_vent = vec3(0.92, 0.0, -0.4);
uniform float balancement = 0.07;
uniform float frisson = 0.035;
uniform float vitesse_du_vent = 1.0;
// La lumière qui passe à travers les feuilles (vues à contre-jour).
uniform vec3 transparence : source_color = vec3(0.15, 0.19, 0.05);

varying float nuance;

void vertex() {
	// Le pied de l'arbre (dans une forêt « MultiMesh », chaque arbre a le sien).
	vec3 pied = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * vitesse_du_vent;
	// Chaque arbre a son rythme (d'après sa place dans la ville).
	float arbre = dot(pied.xz, vec2(0.37, 0.61));
	float hauteur = max(VERTEX.y, 0.0) / 7.0;
	float rafale = 0.6 + 0.4 * sin(t * 0.37 + arbre);
	float balance = (sin(t * 0.9 + arbre) * 0.7 + sin(t * 1.7 + arbre * 1.3) * 0.3) * rafale;
	vec3 vent = normalize((inverse(MODEL_MATRIX) * vec4(sens_du_vent, 0.0)).xyz);
	VERTEX += vent * balance * balancement * hauteur * hauteur * 7.0 * COLOR.r;
	// Le frisson des feuilles : vite, chaque carte à son rythme.
	float phase = COLOR.g * 6.2832;
	float frisson_ici = sin(t * 7.0 + phase + VERTEX.x * 2.0) * 0.6 + sin(t * 11.0 + phase * 1.7) * 0.4;
	VERTEX += NORMAL * frisson_ici * frisson * COLOR.r * rafale;
	nuance = COLOR.b;
}

void fragment() {
	vec4 feuille = texture(image_feuilles, UV);
	vec2 pixels = UV * taille_image;
	float lod = 0.5 * log2(max(dot(dFdx(pixels), dFdx(pixels)), dot(dFdy(pixels), dFdy(pixels))));
	// Une carte vue par la tranche montrerait des feuilles étirées en traits :
	// on l'efface doucement (la vraie face de la carte, pas la normale imposée).
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float de_face = smoothstep(0.12, 0.35, abs(dot(face, VIEW)));
	ALPHA = feuille.a * (1.0 + max(lod, 0.0) * 0.35) * de_face;
	ALPHA_SCISSOR_THRESHOLD = seuil;
	ALBEDO = feuille.rgb * mix(teinte_sombre, teinte_claire, nuance);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	BACKLIGHT = transparence;
}
