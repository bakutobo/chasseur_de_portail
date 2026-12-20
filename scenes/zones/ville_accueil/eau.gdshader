// L'eau des fontaines, des abreuvoirs et du puits.
//
// - Deux couches de vaguelettes (la même image de relief, `eau_normal.png`)
//   glissent dans deux sens différents : la surface ne se fige jamais.
// - Là où l'eau tombe (les becs, le rideau de la vasque), des ronds partent
//   et s'effacent en s'éloignant, avec un peu d'écume blanche au centre.
// - On voit le fond à travers (l'image de l'écran, un peu tordue par les
//   vagues), de plus en plus teinté de vert sombre avec la profondeur.
// - Les reflets du ciel viennent tout seuls : la surface est très lisse.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D carte_vagues : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D image_ecran : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D image_profondeur : hint_depth_texture, filter_nearest;
uniform vec3 couleur_profonde : source_color = vec3(0.06, 0.11, 0.10);
uniform vec3 couleur_ecume : source_color = vec3(0.85, 0.9, 0.9);
// La taille des vaguelettes : une image couvre 1 / echelle mètres.
uniform float echelle = 0.9;
uniform vec2 vitesse_1 = vec2(0.045, 0.03);
uniform vec2 vitesse_2 = vec2(-0.035, 0.05);
uniform float force_vagues = 0.55;
// À partir de quelle profondeur (en mètres) on ne voit plus le fond.
uniform float profondeur_trouble = 0.6;
uniform float torsion = 0.025;
// Les chutes : (x, z du monde, rayon de l'anneau (0 = un point), force).
uniform vec4 chutes[8];
uniform int nombre_de_chutes = 0;

varying vec3 position_monde;

void vertex() {
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = position_monde.xz * echelle;
	vec3 n1 = texture(carte_vagues, uv + TIME * vitesse_1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(carte_vagues, uv * 1.7 + TIME * vitesse_2).xyz * 2.0 - 1.0;
	vec2 pente = (n1.xy + n2.xy) * 0.5 * force_vagues;
	float ecume = 0.0;
	for (int i = 0; i < nombre_de_chutes; i++) {
		vec4 c = chutes[i];
		vec2 ecart = position_monde.xz - c.xy;
		float d = length(ecart);
		float r = abs(d - c.z);
		// Des ronds qui partent de la chute, de plus en plus faibles.
		float onde = cos(r * 38.0 - TIME * 9.0) * exp(-r * 4.5) * c.w;
		vec2 sens = d > 0.001 ? ecart / d : vec2(0.0);
		if (c.z > 0.0 && d < c.z) {
			sens = -sens;
		}
		pente += sens * onde * 0.55;
		ecume += smoothstep(0.22, 0.0, r) * c.w * (0.55 + 0.45 * n1.x);
	}
	NORMAL_MAP = normalize(vec3(pente, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	// Le fond, vu à travers l'eau, et sa profondeur.
	vec2 decale = SCREEN_UV + pente * torsion;
	float profondeur_fond = texture(image_profondeur, decale).r;
	vec4 fond_vue = INV_PROJECTION_MATRIX * vec4(decale * 2.0 - 1.0, profondeur_fond, 1.0);
	fond_vue.xyz /= fond_vue.w;
	float epaisseur = clamp((VERTEX.z - fond_vue.z), 0.0, 10.0);
	if (epaisseur <= 0.0) {
		decale = SCREEN_UV;
		epaisseur = 0.3;
	}
	vec3 fond = texture(image_ecran, decale).rgb;
	float trouble = clamp(epaisseur / profondeur_trouble, 0.0, 1.0);
	vec3 couleur = mix(fond * vec3(0.75, 0.88, 0.85), couleur_profonde, trouble * 0.85);
	ecume = clamp(ecume, 0.0, 1.0);
	// L'eau est sombre et c'est le reflet qui l'éclaire : on donne la
	// lumière vue à travers en « émission », et une surface presque noire.
	ALBEDO = mix(vec3(0.02), couleur_ecume, ecume);
	EMISSION = couleur * (1.0 - ecume) * 0.9;
	ROUGHNESS = mix(0.04, 0.5, ecume);
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
