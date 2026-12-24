// L'écorce de Vertombre : les troncs, les racines, les branches et les ronces.
//
// La photo suit les UV de Blender (`tube` dans vertombre_outils.py), en mètres :
// le fil de l'écorce suit donc chaque racine. Par-dessus :
//   - de grandes taches claires et sombres, pour qu'un tronc de vingt mètres de
//     tour ne montre pas la même image vingt fois ;
//   - la mousse, sur ce qui regarde le ciel et dans les creux. Elle est rousse
//     et maigre en automne, épaisse et verte quand la ville est délivrée.
// Couleur des sommets : rouge = à l'abri, vert = la teinte de ce bois, bleu =
// combien de mousse il porte.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_rugosite : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
// Combien de mètres couvre une image.
uniform float taille = 2.6;
uniform vec3 teinte = vec3(1.0);
uniform float relief = 1.4;
// La clarté moyenne de la photo : ce qui est plus sombre est un creux.
uniform float clarte_moyenne = 0.1;
uniform float mousse : hint_range(0.0, 1.0) = 1.0;
// 0 = l'automne étouffé, 1 = la forêt délivrée (`MatieresVertombre.reverdir`).
uniform float verdure : hint_range(0.0, 1.0) = 0.0;

const vec3 MOUSSE_D_AUTOMNE = vec3(0.105, 0.098, 0.026);
const vec3 MOUSSE_VERTE = vec3(0.075, 0.135, 0.022);
const vec3 LICHEN = vec3(0.30, 0.31, 0.22);

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(n_monde);
	vec2 uv = UV / taille;
	// Deux lectures, à deux tailles, mélangées par plaques : on ne voit plus que
	// la photo se répète. Le fil du bois reste dans le même sens.
	vec2 uv2 = UV / (taille * 2.3) + 0.37;
	vec2 plat = vec2(p_monde.x + 0.7 * p_monde.z, p_monde.y * 0.45 + 0.6 * p_monde.z);
	float autre = smoothstep(0.42, 0.58, texture(bruit, plat * 0.071).a);
	vec3 couleur = mix(texture(image, uv).rgb, texture(image, uv2).rgb, autre);
	float r = texture(image_rugosite, uv).r;
	vec3 t = mix(texture(image_relief, uv).rgb, texture(image_relief, uv2).rgb, autre) * 2.0 - 1.0;
	t.xy *= relief;
	// Le repère de la surface, retrouvé par les dérivées.
	vec3 dpx = dFdx(p_monde);
	vec3 dpy = dFdy(p_monde);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 c1 = cross(dpy, n);
	vec3 c2 = cross(n, dpx);
	vec3 tangente = c1 * dux.x + c2 * duy.x;
	vec3 bitangente = c1 * dux.y + c2 * duy.y;
	float k = inversesqrt(max(max(dot(tangente, tangente), dot(bitangente, bitangente)), 1e-12));
	vec3 n_detail = normalize(tangente * k * t.x - bitangente * k * t.y + n * max(t.z, 0.25));

	float creux = 1.0 - smoothstep(0.35, 1.0, dot(couleur, vec3(0.3, 0.5, 0.2)) / clarte_moyenne);
	couleur *= teinte;

	// Les grandes taches : à l'échelle du tronc, puis à celle de la main.
	vec4 large = texture(bruit, plat * 0.028);
	vec4 fin = texture(bruit, plat * vec2(0.23, 0.19));
	couleur *= 0.62 + 0.76 * (large.r * 0.6 + fin.b * 0.4);
	couleur *= mix(vec3(1.12, 1.0, 0.86), vec3(0.9, 0.98, 1.04), large.b);
	couleur *= 0.85 + 0.3 * COLOR.g;

	// Le lichen gris, par plaques rondes.
	float lichen = smoothstep(0.6, 0.7, fin.a) * smoothstep(0.46, 0.6, large.g) * (1.0 - creux) * (1.0 - COLOR.r) * mousse;
	couleur = mix(couleur, couleur * 0.45 + LICHEN * 0.42, lichen * 0.6);

	// La mousse : un tapis sur le dessus, des traînées dans les creux.
	float dessus = smoothstep(0.05, 0.75, n.y + (n_detail.y - n.y) * 0.6);
	float bas = 1.0 - smoothstep(0.0, 5.0, p_monde.y);
	float plaques = smoothstep(0.36, 0.62, large.g * 0.5 + fin.r * 0.5);
	float ou = dessus * 1.15 + bas * 0.35 * (0.4 + creux) + creux * 0.18;
	float m = clamp(ou * plaques * COLOR.b * mousse * (1.0 - COLOR.r) * mix(1.25, 1.9, verdure), 0.0, 0.94);
	vec3 couleur_mousse = mix(MOUSSE_D_AUTOMNE, MOUSSE_VERTE, verdure) * (0.55 + 0.9 * fin.g) * (1.0 - 0.45 * creux);
	couleur = mix(couleur, couleur_mousse, m);

	ALBEDO = couleur;
	ROUGHNESS = mix(clamp(r, 0.55, 1.0), 0.97, m);
	SPECULAR = 0.3;
	AO = (1.0 - 0.5 * creux) * (1.0 - 0.35 * COLOR.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n_detail, n, m * 0.45)), 0.0)).xyz);
}
