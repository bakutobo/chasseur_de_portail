// Le sol du village : la terre des rues, le sable entre les pavés, l'herbe.
//
// Couleurs des sommets (voir `masques` dans `ville_accueil.py`) :
// rouge = pavé, vert = herbe, bleu = terre humide. Les pavés eux-mêmes sont de
// vrais objets, posés dessus ; ici on ne voit que ce qu'il y a entre eux.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terre_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_terre = vec3(0.36, 0.42, 0.52);
uniform vec3 teinte_herbe = vec3(0.62, 0.58, 0.46);

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 p = p_monde.xz;
	vec4 grand = texture(bruit, p * 0.045);
	vec4 moyen = texture(bruit, p * 0.21);
	vec4 fin = texture(bruit, p * 0.83);

	// Deux tailles de la même photo : on ne la voit plus se répéter.
	vec3 c1 = texture(terre, p / 3.3).rgb;
	vec3 c2 = texture(terre, p.yx / 7.9 + 0.37).rgb;
	vec3 couleur = mix(c1, c2, smoothstep(0.35, 0.65, grand.g)) * teinte_terre;
	vec2 relief = texture(terre_relief, p / 3.3).xy * 2.0 - 1.0;
	couleur *= 0.72 + 0.56 * moyen.r;
	float r = 0.95;

	// Entre les pavés : un sable gris, tassé, plus sombre.
	float joint = smoothstep(0.3, 0.6, COLOR.r);
	couleur = mix(couleur, couleur * vec3(0.62, 0.6, 0.58), joint);

	// L'humidité, près de l'eau.
	float mouille = smoothstep(0.25, 0.7, COLOR.b + (moyen.b - 0.5) * 0.5);
	couleur *= 1.0 - 0.45 * mouille;
	r = mix(r, 0.42, mouille);

	// L'herbe : rase au bord des chemins, drue contre les murs ; un peu de
	// mousse entre les pavés que personne n'use.
	float pousse = COLOR.g + (moyen.b - 0.5) * 0.7 + (fin.a - 0.5) * 0.35;
	float h = smoothstep(0.42, 0.66, pousse);
	h = max(h, joint * smoothstep(0.55, 0.72, grand.r * 0.5 + moyen.b * 0.5) * 0.7);
	vec3 brins = texture(herbe, p / 1.7).rgb * teinte_herbe * (0.7 + 0.6 * grand.r);
	brins = mix(brins, brins * vec3(1.35, 1.1, 0.7), smoothstep(0.45, 0.75, moyen.g));      // Des plages plus sèches.
	couleur = mix(couleur, brins, h);
	relief = mix(relief, texture(herbe_relief, p / 1.7).xy * 2.0 - 1.0, h);
	r = mix(r, 0.95, h);

	ALBEDO = couleur;
	ROUGHNESS = r;
	SPECULAR = 0.35;
	vec3 n = normalize(normalize(n_monde) + vec3(relief.x, 0.0, -relief.y) * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
