shader_type spatial;
// Un vrai feu, joué image par image : la planche contient 64 images d'un feu
// calculé en 3D (voir `assets/textures/feu/sources/`). Une particule = un petit film.
//   rouge : la lumière du feu   vert : la fumée (ce qui cache)   bleu : la chaleur
// La couleur vient de la chaleur (rouge sombre, orange, jaune pâle) et la
// fumée cache le décor : le feu a du relief au lieu d'être une tache orange.
render_mode unshaded, blend_premul_alpha, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D planche : repeat_disable, filter_linear_mipmap;
uniform sampler2D profondeur : hint_depth_texture, repeat_disable, filter_nearest;
// Vrai : le film tourne en boucle (un feu qui brûle). Faux : il se joue une
// fois pendant la vie de la particule (une explosion).
uniform bool en_boucle = true;
// Vrai : la flamme reste debout. Faux : l'image fait face à la caméra.
uniform bool debout = true;
uniform float images_par_seconde = 30.0;
uniform float premiere_image = 0.0;
uniform float derniere_image = 63.0;
uniform float force = 1.6;
uniform float fumee = 1.0;
// Une flamme qui ne sort pas du sol (sur une lame, sur un corps) : son pied
// s'efface en douceur au lieu d'être coupé à plat (part de sa hauteur).
uniform float pied_efface = 0.0;
// Pour la brume : le bord de l'image s'efface en rond (0 : non, 1 : tout à fait).
uniform float rond = 0.0;
uniform vec3 couleur_fumee : source_color = vec3(0.075, 0.062, 0.055);
// Le feu s'efface là où il touche le sol ou un corps (en mètres)...
uniform float fondu = 0.3;
// ... et tout près de la caméra : il ne bouche jamais l'écran.
uniform float camera_pres = 0.3;
uniform float camera_loin = 1.0;

varying float age;
varying float graine;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	graine = fract(float(INSTANCE_ID) * 0.6180339 + 0.13);
	vec3 taille = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 droite = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 haut = normalize(INV_VIEW_MATRIX[1].xyz);
	if (debout) {
		haut = normalize(mix(vec3(0.0, 1.0, 0.0), haut, 0.25));
	}
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	// Une flamme sur deux est vue dans un miroir : on ne reconnaît pas le film.
	float miroir = graine > 0.5 ? -1.0 : 1.0;
	vec3 x = (droite * c + haut * s) * taille.x * miroir;
	vec3 y = (haut * c - droite * s) * taille.y;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x, 0.0), vec4(y, 0.0),
			vec4(normalize(INV_VIEW_MATRIX[2].xyz) * taille.z, 0.0), MODEL_MATRIX[3]);
}

vec3 lire_image(vec2 uv, float numero) {
	vec2 place = vec2(mod(numero, 8.0), floor(numero / 8.0));
	return texture(planche, (place + clamp(uv, 0.01, 0.99)) / 8.0).rgb;
}

void fragment() {
	float n;
	float suivante;
	if (en_boucle) {
		n = mod(TIME * images_par_seconde + graine * 64.0, 64.0);
		suivante = mod(floor(n) + 1.0, 64.0);
	} else {
		n = mix(premiere_image, derniere_image, age);
		suivante = min(floor(n) + 1.0, 63.0);
	}
	vec3 lu = mix(lire_image(UV, floor(n)), lire_image(UV, suivante), fract(n));

	float lumiere = 1.0 - exp(log(max(1.0 - lu.r * lu.r, 0.012)) * 0.75);
	float pied = smoothstep(0.0, max(pied_efface, 0.001), 0.97 - UV.y);
	lumiere *= pied;
	// En vieillissant, les parties faibles s'éteignent d'abord : le feu se
	// déchire, il ne devient pas transparent d'un bloc.
	float vie = COLOR.a;
	lumiere = max(lumiere - (1.0 - vie) * 0.8, 0.0) * smoothstep(0.0, 0.25, vie);
	float chaud = clamp(lumiere * 0.75 + (lu.b - 0.45) * 0.55, 0.0, 1.0);
	vec3 teinte = mix(vec3(0.45, 0.02, 0.002), vec3(1.0, 0.13, 0.008), smoothstep(0.05, 0.4, chaud));
	teinte = mix(teinte, vec3(1.0, 0.30, 0.035), smoothstep(0.35, 0.7, chaud));
	teinte = mix(teinte, vec3(1.0, 0.52, 0.13), smoothstep(0.7, 1.0, chaud));

	float z = texture(profondeur, SCREEN_UV).r;
	vec4 derriere = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float doux = clamp((VERTEX.z - derriere.z / derriere.w) / fondu, 0.0, 1.0);
	doux *= smoothstep(camera_pres, camera_loin, -VERTEX.z);

	float centre = 1.0 - smoothstep(0.18, 0.5, distance(UV, vec2(0.5)));
	float cache = lu.g * mix(1.0, centre, rond) * fumee * pied * doux * smoothstep(0.0, 0.5, vie);
	ALBEDO = teinte * lumiere * force * doux + couleur_fumee * cache;
	ALPHA = clamp(cache + lumiere * 0.35 * doux, 0.0, 1.0);
}
