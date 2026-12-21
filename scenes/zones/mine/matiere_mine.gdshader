// matiere_mine : la roche, la terre, le bois et le fer de la mine.
//
// La texture se pose par le monde (« triplanaire ») pour la roche, ou par les
// UV de Blender (`suit_les_uv`) pour le bois : le fil suit chaque planche.
// Les couleurs des sommets viennent de `mine.py` :
//   rouge = humidité (plus sombre, plus lisse), seulement si `mouille` ;
//   vert = la teinte propre à la pièce ;
//   bleu = les filons du Néant, de fines veines violettes, si `veine`.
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
uniform float ecart_des_pieces : hint_range(0.0, 1.0) = 0.25;
uniform float mouille : hint_range(0.0, 1.0) = 0.0;
uniform float veine : hint_range(0.0, 1.0) = 0.0;
uniform vec3 couleur_veine : source_color = vec3(0.608, 0.302, 1.0);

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

	// Une pierre très claire se remarque et reviendrait à chaque répétition.
	float clarte = max(dot(couleur, vec3(0.3, 0.59, 0.11)), 0.001);
	couleur *= min(1.0, (plafond + 0.25 * max(clarte - plafond, 0.0)) / clarte);
	couleur = mix(couleur, vec3(dot(couleur, vec3(0.3, 0.59, 0.11))), gris) * teinte;
	couleur *= 1.0 + (COLOR.g - 0.5) * 2.0 * ecart_des_pieces;
	vec2 grand = p_monde.xz * 0.043 + p_monde.y * vec2(0.031, 0.017);
	float tache = texture(bruit, grand).r;
	couleur *= 0.72 + 0.56 * tache;

	// L'eau suinte : la roche fonce et se met à briller par plaques.
	float eau = 0.0;
	if (mouille > 0.0) {
		float plaque = texture(bruit, p_monde.xz * 0.13 + p_monde.y * vec2(0.05, 0.09)).r;
		eau = smoothstep(0.52, 0.72, plaque + COLOR.r * 0.35 - 0.08) * mouille;
		couleur *= 1.0 - 0.42 * eau;
	}
	vec3 lueur = vec3(0.0);
	if (veine > 0.0 && COLOR.b > 0.01) {
		// Une veine : la ligne où deux bruits se croisent, plus large au cœur.
		vec2 p1 = p_monde.xy * 0.11 + p_monde.z * vec2(0.083, 0.047);
		float a = texture(bruit, p1).r;
		float b = texture(bruit, p1 * 2.7 + 0.37).r;
		float ligne = abs(a - 0.5) + abs(b - 0.5) * 0.22;
		float coeur = 1.0 - smoothstep(0.0, 0.012 + 0.045 * COLOR.b, ligne);
		float halo = 1.0 - smoothstep(0.0, 0.06 + 0.14 * COLOR.b, ligne);
		float souffle = 0.85 + 0.15 * sin(TIME * 0.9 + p_monde.x * 0.3 + p_monde.z * 0.2);
		lueur = couleur_veine * (coeur * 1.1 + halo * halo * 0.12) * COLOR.b * veine * souffle;
		couleur = mix(couleur, vec3(0.12, 0.06, 0.22), coeur * COLOR.b);
	}

	ALBEDO = couleur;
	ROUGHNESS = clamp(mix(r * rugosite, 0.22, eau * 0.8), 0.12, 1.0);
	METALLIC = metal;
	SPECULAR = 0.4;
	EMISSION = lueur;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n_detail, n, eau * 0.35)), 0.0)).xyz);
}
