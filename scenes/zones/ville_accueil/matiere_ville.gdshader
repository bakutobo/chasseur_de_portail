// La matière du village : pierre, enduit, bois, tuiles, ardoise, fer (voir
// `matieres_ville.gd`).
//
// La photo se pose de deux façons :
//   - par le monde (« triplanaire ») pour la pierre et l'enduit : la même
//     taille partout, sans déplier les modèles ;
//   - par les UV de Blender (`suit_les_uv`) pour le bois et les tuiles : le
//     fil du bois suit chaque poutre.
//
// Par-dessus, ce qui fait qu'un village a l'air vécu :
//   - chaque pièce a sa teinte (le vert du sommet, choisi dans Blender) ;
//   - de grandes taches, et une teinte qui glisse d'une maison à l'autre ;
//   - la saleté qui remonte au pied des murs, les traînées de pluie ;
//   - la mousse sur ce qui regarde le ciel et dans les creux humides, jamais
//     sous un toit (le rouge du sommet : 1 = à l'abri).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_rugosite : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform bool suit_les_uv = false;
// Combien de mètres couvre une image.
uniform float taille = 2.0;
uniform vec3 teinte = vec3(1.0);
uniform float relief = 1.0;
uniform float rugosite = 1.0;
uniform float metal : hint_range(0.0, 1.0) = 0.0;
// De combien deux pièces voisines peuvent différer.
uniform float ecart_des_pieces : hint_range(0.0, 1.0) = 0.25;
uniform float taches : hint_range(0.0, 1.0) = 0.3;
uniform float variation : hint_range(0.0, 1.0) = 0.0;
uniform float salete : hint_range(0.0, 1.0) = 0.4;
uniform float hauteur_salete = 1.2;
uniform float coulures : hint_range(0.0, 1.0) = 0.0;
uniform float mousse : hint_range(0.0, 1.0) = 0.3;
// La clarté moyenne de la photo : ce qui est plus sombre est un creux.
uniform float clarte_moyenne = 0.4;

const vec3 COULEUR_MOUSSE = vec3(0.085, 0.105, 0.032);
const vec3 COULEUR_LICHEN = vec3(0.34, 0.33, 0.22);
const vec3 COULEUR_SALETE = vec3(0.46, 0.39, 0.31);
// La ville haute : le sol y est à trois mètres.
const float BORD_DE_LA_TERRASSE = -25.1;
const float HAUTEUR_DE_LA_TERRASSE = 3.0;

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 deplier(vec3 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

void fragment() {
	vec3 n = normalize(n_monde);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 couleur = vec3(0.0);
	float r = 0.0;
	vec3 n_detail = vec3(0.0);
	if (suit_les_uv) {
		vec2 uv = UV / taille;
		couleur = texture(image, uv).rgb;
		r = texture(image_rugosite, uv).r;
		vec3 t = deplier(texture(image_relief, uv).rgb);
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
		n_detail = normalize(tangente * k * t.x - bitangente * k * t.y + n * max(t.z, 0.2));
	} else {
		vec3 q = p_monde / taille;
		vec3 qx = dFdx(q);
		vec3 qy = dFdy(q);
		vec3 poids = pow(abs(n), vec3(5.0));
		poids /= poids.x + poids.y + poids.z;
		poids *= step(vec3(0.04), poids);
		poids /= poids.x + poids.y + poids.z;
		// On ne lit que les directions qui comptent : un mur droit n'en a qu'une.
		// Sur les murs, l'image est à l'endroit (son haut vers le ciel).
		if (poids.x > 0.0) {
			vec2 sens = vec2(1.0, -1.0);
			couleur += textureGrad(image, q.zy * sens, qx.zy * sens, qy.zy * sens).rgb * poids.x;
			r += textureGrad(image_rugosite, q.zy * sens, qx.zy * sens, qy.zy * sens).r * poids.x;
			vec3 t = deplier(textureGrad(image_relief, q.zy * sens, qx.zy * sens, qy.zy * sens).rgb) * relief;
			n_detail += vec3(0.0, t.y, t.x) * poids.x;
		}
		if (poids.y > 0.0) {
			couleur += textureGrad(image, q.xz, qx.xz, qy.xz).rgb * poids.y;
			r += textureGrad(image_rugosite, q.xz, qx.xz, qy.xz).r * poids.y;
			vec3 t = deplier(textureGrad(image_relief, q.xz, qx.xz, qy.xz).rgb) * relief;
			n_detail += vec3(t.x, 0.0, -t.y) * poids.y;
		}
		if (poids.z > 0.0) {
			vec2 sens = vec2(1.0, -1.0);
			couleur += textureGrad(image, q.xy * sens, qx.xy * sens, qy.xy * sens).rgb * poids.z;
			r += textureGrad(image_rugosite, q.xy * sens, qx.xy * sens, qy.xy * sens).r * poids.z;
			vec3 t = deplier(textureGrad(image_relief, q.xy * sens, qx.xy * sens, qy.xy * sens).rgb) * relief;
			n_detail += vec3(t.x, t.y, 0.0) * poids.z;
		}
		n_detail = normalize(n + n_detail);
	}

	float clarte = dot(couleur, vec3(0.3, 0.5, 0.2));
	float creux = 1.0 - smoothstep(0.45, 0.95, clarte / clarte_moyenne);
	couleur *= teinte;

	// Chaque pièce sa teinte : plus claire ou plus sombre, plus chaude ou plus grise.
	float piece = (COLOR.g - 0.5) * 2.0;
	couleur *= 1.0 + piece * ecart_des_pieces;
	couleur *= mix(vec3(1.0), vec3(1.0 + 0.10 * piece, 1.0, 1.0 - 0.14 * piece), ecart_des_pieces * 2.0);

	// Les grandes taches cassent la répétition de la photo.
	vec2 plat = vec2(p_monde.x + 0.6 * p_monde.z, p_monde.y + 0.8 * p_monde.z);
	vec4 large = texture(bruit, plat * 0.05);
	vec4 fin = texture(bruit, plat * 0.31);
	couleur *= 1.0 + (large.r * 0.65 + fin.b * 0.35 - 0.5) * 2.0 * taches;

	// D'une maison à l'autre, la teinte glisse doucement (chaude, claire, grise...).
	vec4 lieu = texture(bruit, p_monde.xz * 0.021);
	vec3 glisse = mix(vec3(1.08, 1.0, 0.87), vec3(0.9, 0.95, 1.03), lieu.g) * (0.9 + lieu.r * 0.2);
	couleur *= mix(vec3(1.0), glisse, variation);

	// La saleté et l'humidité au pied des murs.
	float dehors = 1.0 - COLOR.r;
	float sol = p_monde.z < BORD_DE_LA_TERRASSE && p_monde.y > HAUTEUR_DE_LA_TERRASSE - 0.3 ? HAUTEUR_DE_LA_TERRASSE : 0.0;
	float mur = 1.0 - smoothstep(0.35, 0.75, abs(n.y));
	float pied = 1.0 - smoothstep(0.0, hauteur_salete * (0.5 + fin.a), p_monde.y - sol);
	float sale = clamp(pied * mur * salete * (0.75 + creux * 0.5), 0.0, 1.0);
	couleur = mix(couleur, couleur * COULEUR_SALETE, sale);

	// Les traînées de pluie : des bandes verticales plus sombres.
	float trainees = texture(bruit, vec2(plat.x * 0.7, p_monde.y * 0.03)).b;
	couleur *= 1.0 - smoothstep(0.52, 0.78, trainees) * mur * coulures * 0.32 * dehors;

	// La mousse et le lichen.
	float dessus = smoothstep(0.35, 0.8, n.y + (n_detail.y - n.y) * 0.5);
	float plaques = smoothstep(0.44, 0.66, large.g * 0.55 + fin.b * 0.45);
	float ou = max(dessus * 0.85, pied * 0.8 * mur) * (0.45 + 0.55 * creux) + creux * 0.25;
	float m = clamp(ou * plaques * mousse * dehors * 1.7, 0.0, 0.9);
	couleur = mix(couleur, COULEUR_MOUSSE * (0.7 + 0.7 * fin.a), m);
	float lichen = smoothstep(0.62, 0.74, fin.a) * smoothstep(0.5, 0.65, large.b) * dehors * mousse * (1.0 - metal);
	couleur = mix(couleur, couleur * 0.5 + COULEUR_LICHEN * 0.5, lichen * 0.55);

	ALBEDO = couleur;
	ROUGHNESS = clamp(mix(r * rugosite, 0.95, m) - 0.08 * sale, 0.08, 1.0);
	METALLIC = metal * (1.0 - m);
	SPECULAR = 0.4;
	// Dans les creux de la photo, moins de lumière du ciel.
	AO = 1.0 - 0.45 * creux;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n_detail, n, m * 0.6)), 0.0)).xyz);
}
