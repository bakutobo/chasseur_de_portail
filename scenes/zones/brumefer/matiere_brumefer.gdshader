// matiere_brumefer : la pierre, le bois, l'ardoise, la roche et le fer de
// Brumefer, avec la neige, le givre et la crasse par-dessus.
//
// La texture se pose de deux façons :
//   - par le monde (« triplanaire ») pour la pierre et la roche : même taille
//     partout, sans déplier les modèles ;
//   - par les UV de Blender (`suit_les_uv`) pour le bois et l'ardoise : le fil
//     suit la longueur de chaque planche.
// Les couleurs des sommets viennent de `brumefer.py` : rouge = à l'abri (la
// neige ne s'y pose pas), vert = la teinte propre à la pièce.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D image_rugosite : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform bool suit_les_uv = false;
uniform float taille = 3.0;
uniform vec3 teinte = vec3(1.0);
// 0 : les couleurs de la photo ; 1 : gris.
uniform float gris : hint_range(0.0, 1.0) = 0.4;
uniform float plafond = 0.34;
uniform float relief = 1.0;
uniform float rugosite = 1.0;
uniform float metal : hint_range(0.0, 1.0) = 0.0;
// De combien deux pièces voisines peuvent différer.
uniform float ecart_des_pieces : hint_range(0.0, 1.0) = 0.25;
uniform float neige : hint_range(0.0, 1.0) = 1.0;
uniform vec3 couleur_neige : source_color = vec3(0.74, 0.78, 0.85);
// La crasse au pied des murs.
uniform float crasse : hint_range(0.0, 1.0) = 0.5;

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 deplier(vec3 t) {
	return t * 2.0 - 1.0;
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
		if (poids.x > 0.0) {
			couleur += textureGrad(image, q.zy, qx.zy, qy.zy).rgb * poids.x;
			r += textureGrad(image_rugosite, q.zy, qx.zy, qy.zy).r * poids.x;
			vec3 t = deplier(textureGrad(image_relief, q.zy, qx.zy, qy.zy).rgb) * relief;
			n_detail += vec3(0.0, -t.y, t.x) * poids.x;
		}
		if (poids.y > 0.0) {
			couleur += textureGrad(image, q.xz, qx.xz, qy.xz).rgb * poids.y;
			r += textureGrad(image_rugosite, q.xz, qx.xz, qy.xz).r * poids.y;
			vec3 t = deplier(textureGrad(image_relief, q.xz, qx.xz, qy.xz).rgb) * relief;
			n_detail += vec3(t.x, 0.0, -t.y) * poids.y;
		}
		if (poids.z > 0.0) {
			couleur += textureGrad(image, q.xy, qx.xy, qy.xy).rgb * poids.z;
			r += textureGrad(image_rugosite, q.xy, qx.xy, qy.xy).r * poids.z;
			vec3 t = deplier(textureGrad(image_relief, q.xy, qx.xy, qy.xy).rgb) * relief;
			n_detail += vec3(t.x, -t.y, 0.0) * poids.z;
		}
		n_detail = normalize(n + n_detail);
	}

	// Une pierre très claire se remarque, et on la verrait revenir à chaque
	// répétition de la photo : on la ramène au ton des autres.
	float clarte = max(dot(couleur, vec3(0.3, 0.59, 0.11)), 0.001);
	couleur *= min(1.0, (plafond + 0.25 * max(clarte - plafond, 0.0)) / clarte);
	couleur = mix(couleur, vec3(dot(couleur, vec3(0.3, 0.59, 0.11))), gris) * teinte;
	// Deux pièces voisines n'ont pas la même teinte, et de grandes taches
	// cassent la répétition de la photo.
	couleur *= 1.0 + (COLOR.g - 0.5) * 2.0 * ecart_des_pieces;
	vec3 grand = p_monde * 0.043;
	float tache = texture(bruit, grand.xz + grand.y * vec2(0.7, 0.4)).r;
	float tache_fine = texture(bruit, p_monde.xz * 0.21 + p_monde.y * vec2(0.17, 0.23)).r;
	couleur *= 0.72 + 0.56 * tache;

	// La crasse et l'humidité remontent au pied des murs ; les terrasses sont à
	// 0, 5 et 10 m.
	float pied = p_monde.z > 9.8 ? 0.0 : (p_monde.z > -37.8 ? 5.0 : 10.0);
	float bas = 1.0 - smoothstep(0.0, 1.5, p_monde.y - pied - tache_fine * 0.9);
	bas *= crasse * (1.0 - abs(n.y)) * step(pied - 0.6, p_monde.y);
	couleur *= 1.0 - 0.45 * bas;

	// La neige : sur tout ce qui regarde le ciel, un peu en poudre sur les
	// reliefs des murs exposés.
	float dehors = 1.0 - COLOR.r;
	float dessus = n.y + (n_detail.y - n.y) * 0.6;
	float pose = smoothstep(0.42, 0.72, dessus + (tache_fine - 0.5) * 0.55);
	float poudre = smoothstep(0.10, 0.34, n_detail.y - n.y) * smoothstep(0.55, 0.8, tache) * 0.3;
	float givre = bas * smoothstep(0.45, 0.7, tache_fine) * 0.4;
	float blanc = clamp(pose + poudre + givre, 0.0, 1.0) * dehors * neige;

	ALBEDO = mix(couleur, couleur_neige * (0.86 + 0.2 * tache_fine), blanc);
	ROUGHNESS = mix(clamp(r * rugosite - 0.18 * bas, 0.12, 1.0), 0.88, blanc);
	METALLIC = metal * (1.0 - blanc);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n_detail, n, blanc * 0.75)), 0.0)).xyz);
}
