// La matière des murs, toits et sols de la ville (voir `matieres_ville.gd`).
//
// Une vraie texture (Poly Haven) posée sans UV, en « triplanaire » : l'image
// est projetée depuis les trois axes du monde et mélangée selon l'orientation
// de chaque face. Les toits ont leur propre projection : l'image suit la
// pente, les rangs de tuiles descendent toujours vers la gouttière.
//
// Par-dessus, ce qui fait qu'une ville a l'air vécue :
//   - des taches larges (la pierre n'est jamais d'une seule couleur) ;
//   - une teinte qui change doucement d'une maison à l'autre ;
//   - la saleté et l'humidité qui remontent au pied des murs, et les traînées
//     de pluie qui descendent le long des murs ;
//   - de la mousse dans les joints (les creux de la carte de hauteur), surtout
//     près du sol et sur ce qui regarde le ciel ;
//   - pour la terre battue : des plaques d'herbe, plus drues contre les remparts.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D carte_couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carte_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D carte_rugosite : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D carte_hauteur : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D carte_herbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carte_bruit : filter_linear_mipmap, repeat_enable;

// La couleur de Blender, ramenée à la moyenne de l'image (voir `matieres_ville.gd`).
uniform vec3 teinte = vec3(1.0);
// Combien de mètres couvre une image.
uniform float taille = 2.0;
uniform float relief = 1.0;
uniform float rugosite = 1.0;
uniform float metal = 0.0;
// Plus c'est grand, plus le passage d'une projection à l'autre est franc.
uniform float nettete = 6.0;
// La projection qui suit la pente (toits).
uniform bool en_toit = false;
// La carte de hauteur existe (sinon : les creux sont devinés par la couleur).
uniform bool a_hauteur = false;
// Les détails (0 = rien).
uniform float taches = 0.2;
uniform float variation = 0.0;
uniform float salete = 0.0;
uniform float hauteur_salete = 1.0;
uniform float coulures = 0.0;
uniform float mousse = 0.0;
uniform float herbe = 0.0;
uniform vec3 teinte_herbe = vec3(0.3, 0.33, 0.2);
// La clarté moyenne de l'image : sert à deviner les creux quand il n'y a pas de carte de hauteur.
uniform float clarte_moyenne = 0.4;

const vec3 COULEUR_MOUSSE = vec3(0.075, 0.10, 0.03);
const vec3 COULEUR_SALETE = vec3(0.50, 0.42, 0.33);

varying vec3 v_position;
varying vec3 v_normale;

void vertex() {
	v_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normale = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Quatre bruits doux dans une petite image (rouge, vert : grandes taches ;
// bleu, alpha : petites). `q` : une position du monde mise à plat, qui varie
// sur les murs comme sur les sols.
vec4 bruit(vec2 q) {
	return texture(carte_bruit, q);
}

vec3 relief_de(vec4 echantillon) {
	vec2 xy = echantillon.rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

// Ce qu'une projection donne : couleur, rugosité, hauteur, et la normale du monde.
struct Projection {
	vec3 couleur;
	float rugosite;
	float hauteur;
	vec3 normale;
};

// `ddx`, `ddy` : de combien `uv` change d'un pixel au voisin (calculé hors des
// branches : les dérivées n'y sont pas fiables).
Projection projeter(vec2 uv, vec2 ddx, vec2 ddy, vec3 cote, vec3 haut, vec3 n) {
	Projection p;
	p.couleur = textureGrad(carte_couleur, uv, ddx, ddy).rgb;
	p.rugosite = textureGrad(carte_rugosite, uv, ddx, ddy).r;
	p.hauteur = a_hauteur ? textureGrad(carte_hauteur, uv, ddx, ddy).r : 0.5;
	vec3 t = relief_de(textureGrad(carte_relief, uv, ddx, ddy));
	p.normale = normalize(n + (cote * t.x + haut * t.y) * relief);
	return p;
}

void fragment() {
	vec3 pos = v_position;
	vec3 n = normalize(v_normale);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 s = vec3(n.x < 0.0 ? -1.0 : 1.0, n.y < 0.0 ? -1.0 : 1.0, n.z < 0.0 ? -1.0 : 1.0);
	vec3 couleur = vec3(0.0);
	float rug = 0.0;
	float h = 0.0;
	vec3 normale = vec3(0.0);
	vec3 dpx = dFdx(pos);
	vec3 dpy = dFdy(pos);

	if (en_toit && n.y > 0.55 && n.y < 0.96) {
		// Le toit : l'image descend le long de la pente.
		vec3 aval = normalize(vec3(n.x, 0.0, n.z));
		vec3 travers = vec3(-aval.z, 0.0, aval.x);
		vec3 descente = normalize(cross(travers, n));
		if (descente.y > 0.0) {
			descente = -descente;
		}
		vec2 uv = vec2(dot(pos, travers), dot(pos, descente)) / taille;
		vec2 ddx = vec2(dot(dpx, travers), dot(dpx, descente)) / taille;
		vec2 ddy = vec2(dot(dpy, travers), dot(dpy, descente)) / taille;
		Projection p = projeter(uv, ddx, ddy, travers, -descente, n);
		couleur = p.couleur;
		rug = p.rugosite;
		h = p.hauteur;
		normale = p.normale;
	} else {
		// Les trois projections, chacune avec son poids.
		vec3 poids = pow(abs(n), vec3(nettete));
		poids /= (poids.x + poids.y + poids.z);
		vec2 uv_x = vec2(-pos.z * s.x, -pos.y) / taille;
		vec2 uv_y = vec2(pos.x, pos.z) / taille;
		vec2 uv_z = vec2(pos.x * s.z, -pos.y) / taille;
		if (poids.x > 0.02) {
			Projection p = projeter(uv_x, vec2(-dpx.z * s.x, -dpx.y) / taille, vec2(-dpy.z * s.x, -dpy.y) / taille, vec3(0.0, 0.0, -s.x), vec3(0.0, 1.0, 0.0), n);
			couleur += p.couleur * poids.x;
			rug += p.rugosite * poids.x;
			h += p.hauteur * poids.x;
			normale += p.normale * poids.x;
		}
		if (poids.y > 0.02) {
			Projection p = projeter(uv_y, dpx.xz / taille, dpy.xz / taille, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0), n);
			couleur += p.couleur * poids.y;
			rug += p.rugosite * poids.y;
			h += p.hauteur * poids.y;
			normale += p.normale * poids.y;
		}
		if (poids.z > 0.02) {
			Projection p = projeter(uv_z, vec2(dpx.x * s.z, -dpx.y) / taille, vec2(dpy.x * s.z, -dpy.y) / taille, vec3(s.z, 0.0, 0.0), vec3(0.0, 1.0, 0.0), n);
			couleur += p.couleur * poids.z;
			rug += p.rugosite * poids.z;
			h += p.hauteur * poids.z;
			normale += p.normale * poids.z;
		}
		float somme = (poids.x > 0.02 ? poids.x : 0.0) + (poids.y > 0.02 ? poids.y : 0.0)
				+ (poids.z > 0.02 ? poids.z : 0.0);
		couleur /= somme;
		rug /= somme;
		h /= somme;
	}
	normale = normalize(normale);
	float clarte_brute = dot(couleur, vec3(0.3, 0.5, 0.2));
	couleur *= teinte;

	// Les grandes taches : la même image ne se répète plus à l'identique.
	vec2 plat = vec2(pos.x + 0.6 * pos.z, pos.y + 0.8 * pos.z);
	vec4 large = bruit(plat * 0.05);
	vec4 fin = bruit(plat * 0.31);
	float grandes = large.r * 0.65 + fin.b * 0.35;
	couleur *= 1.0 + (grandes - 0.5) * 2.0 * taches;

	// D'une maison à l'autre, la teinte glisse doucement (chaude, claire, grise...).
	vec4 sol = bruit(pos.xz * 0.021);
	float maison = sol.g;
	float maison2 = sol.r;
	vec3 glisse = mix(vec3(1.07, 1.0, 0.88), vec3(0.9, 0.95, 1.03), maison);
	glisse *= 0.92 + maison2 * 0.16;
	couleur *= mix(vec3(1.0), glisse, variation);

	// Les creux : la carte de hauteur, ou, à défaut, ce qui est plus sombre.
	float creux = a_hauteur ? 1.0 - smoothstep(0.12, 0.42, h)
			: 1.0 - smoothstep(0.55, 0.85, clarte_brute / clarte_moyenne);

	// La saleté et l'humidité au pied des murs (les faces qui ne regardent pas le ciel).
	float mur = 1.0 - smoothstep(0.35, 0.75, n.y);
	float bord = hauteur_salete * (0.55 + 0.9 * fin.a);
	float sale = (1.0 - smoothstep(0.0, bord, pos.y)) * mur * salete;
	sale = clamp(sale * (0.8 + creux * 0.4), 0.0, 1.0);
	couleur = mix(couleur, couleur * COULEUR_SALETE, sale);

	// Les traînées de pluie : des bandes verticales plus sombres, sous le haut des murs.
	if (coulures > 0.0) {
		float trainees = bruit(vec2(plat.x * 0.7, pos.y * 0.03)).b;
		float c = smoothstep(0.52, 0.78, trainees) * mur * coulures;
		couleur *= 1.0 - c * 0.28;
	}
	rug = mix(rug, min(rug * 1.1, 1.0), sale);

	// La mousse : dans les joints, près du sol et sur ce qui regarde le ciel.
	if (mousse > 0.0) {
		float plaques = smoothstep(0.42, 0.72, large.g * 0.6 + fin.b * 0.4);
		float lieu = max(1.0 - smoothstep(0.0, 2.2, pos.y), smoothstep(0.4, 0.9, n.y) * 0.8);
		lieu = max(lieu, 0.35);
		float m = clamp(creux * plaques * lieu * mousse * 1.6, 0.0, 1.0);
		vec3 vert = COULEUR_MOUSSE * (0.7 + 0.6 * fin.a);
		couleur = mix(couleur, vert, m);
		rug = mix(rug, 1.0, m);
		normale = normalize(mix(normale, n, m * 0.5));
	}

	// La terre battue : des plaques d'herbe, plus drues contre les remparts.
	if (herbe > 0.0 && n.y > 0.7) {
		float contre_les_murs = smoothstep(25.5, 29.5, max(abs(pos.x), abs(pos.z)));
		vec4 touffes = bruit(pos.xz * 0.37);
		float plaques = bruit(pos.xz * 0.06).g * 0.7 + touffes.b * 0.3;
		float g = smoothstep(0.66, 0.86, plaques + contre_les_murs * 0.3) * herbe;
		g *= 0.55 + 0.45 * smoothstep(0.3, 0.7, touffes.a);
		vec3 brins = textureGrad(carte_herbe, pos.xz / 1.6, dpx.xz / 1.6, dpy.xz / 1.6).rgb * teinte_herbe;
		couleur = mix(couleur, brins, g);
		rug = mix(rug, 1.0, g);
	}

	ALBEDO = couleur;
	ROUGHNESS = clamp(rug * rugosite, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normale, 0.0)).xyz);
}
