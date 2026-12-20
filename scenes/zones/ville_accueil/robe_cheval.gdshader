// La robe d'un cheval : la couleur de son poil, peinte par le calcul.
//
// Le modèle (`animaux.py`) n'a pas de coordonnées de texture : on peint
// d'après la position de chaque point dans le morceau (`Corps`, `Encolure`,
// `Tete`). Dans le Corps, l'origine est au sol, entre les quatre sabots :
// Y = la hauteur, +Z = l'avant du cheval, +X = sa gauche.
//
// Ce qu'on peint :
//   - la couleur de la robe, avec de lentes nuances (le poil n'est jamais
//     d'une seule teinte) ;
//   - le dessous (ventre, entre les jambes, dessous du cou) plus sombre ;
//   - le bas des jambes, plus sombre (noir chez le bai) ;
//   - les pommelures du gris (des ronds clairs cernés de gris foncé) ;
//   - les balzanes (le blanc en bas des jambes) et la liste (le blanc sur le
//     chanfrein), qui changent d'un cheval à l'autre.
// `cheval.gd` règle tout ça pour chaque robe (bai, alezan, gris pommelé, noir).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 couleur_robe : source_color = vec3(0.45, 0.22, 0.1);
uniform vec3 couleur_sombre : source_color = vec3(0.24, 0.11, 0.05);
uniform vec3 couleur_bas : source_color = vec3(0.05, 0.04, 0.035);
// Le bas des jambes prend `couleur_bas` sous cette hauteur (en mètres).
uniform float hauteur_bas = 0.5;
uniform vec3 couleur_claire : source_color = vec3(0.8, 0.79, 0.77);
// 0 = pas de pommelures, 1 = un gris pommelé.
uniform float pommelure = 0.0;
// La hauteur du blanc de chaque jambe (0 = pas de balzane) :
// avant gauche, avant droite, arrière gauche, arrière droite.
uniform vec4 balzanes = vec4(0.0);
// 0 = rien, 1 = une étoile sur le front, 2 = une liste jusqu'au bout du nez.
uniform float liste = 0.0;
uniform vec3 couleur_blanc : source_color = vec3(0.86, 0.84, 0.8);
// Le bout du nez (la peau nue autour des naseaux et de la bouche).
uniform vec3 couleur_museau : source_color = vec3(0.12, 0.08, 0.06);
uniform float rugosite = 0.55;
// Quel morceau : 0 = le corps, 1 = l'encolure, 2 = la tête.
uniform int morceau = 0;

// La tête (repère du morceau `Tete`, origine à la nuque) : l'axe de la
// nuque au bout du nez, et le côté du front.
const vec3 AXE_TETE = vec3(0.0, -0.55, 0.345);
const vec3 FRONT = vec3(0.0, 0.531, 0.847);

varying vec3 position_objet;
varying vec3 normale_objet;

void vertex() {
	position_objet = VERTEX;
	normale_objet = NORMAL;
}

float hacher(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Un bruit doux en 3D (0 à 1).
float bruit(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hacher(i), hacher(i + vec3(1, 0, 0)), f.x),
			mix(hacher(i + vec3(0, 1, 0)), hacher(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hacher(i + vec3(0, 0, 1)), hacher(i + vec3(1, 0, 1)), f.x),
			mix(hacher(i + vec3(0, 1, 1)), hacher(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Des cellules (pour les pommelures) : distance au point le plus proche
// et au deuxième.
vec2 cellules(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int a = -1; a <= 1; a++) {
		for (int b = -1; b <= 1; b++) {
			for (int c = -1; c <= 1; c++) {
				vec3 g = vec3(float(a), float(b), float(c));
				vec3 o = vec3(hacher(i + g), hacher(i + g + 31.7), hacher(i + g + 71.3));
				float d = length(g + o * 0.85 - f);
				d2 = d < d1 ? d1 : min(d2, d);
				d1 = min(d1, d);
			}
		}
	}
	return vec2(d1, d2);
}

void fragment() {
	vec3 p = position_objet;
	vec3 n = normalize(normale_objet);
	// De lentes nuances, et un grain très léger.
	float nuance = bruit(p * 3.1) * 0.6 + bruit(p * 9.0) * 0.4;
	vec3 couleur = couleur_robe * (0.88 + 0.24 * nuance);

	// Le dessous, plus sombre.
	float dessous = smoothstep(0.15, -0.75, n.y);
	if (morceau == 0) {
		dessous *= smoothstep(0.35, 1.0, p.y);
		// Le haut des jambes, entre les cuisses et sous les coudes.
		dessous = max(dessous, (1.0 - smoothstep(0.55, 1.05, p.y)) * 0.45);
	} else if (morceau == 1) {
		dessous *= 0.6;
	} else {
		dessous *= 0.35;
	}

	// Les pommelures : des ronds clairs et flous, séparés par un gris plus
	// foncé, surtout sur la croupe et les flancs ; la tête et l'encolure sont
	// plus claires, les jambes plus foncées.
	if (pommelure > 0.0) {
		vec3 q = p * 7.5 + vec3(0.0, 0.0, 3.7) * float(morceau);
		q += vec3(bruit(p * 5.0), bruit(p * 5.0 + 5.0), bruit(p * 5.0 + 9.0)) * 0.5;
		vec2 c = cellules(q);
		float rond = 1.0 - smoothstep(0.08, 0.72, c.x);
		float entre = smoothstep(0.0, 0.35, c.y - c.x);
		float ou = morceau == 0 ? smoothstep(0.55, 1.1, p.y) : 1.0;
		float fond = morceau == 0 ? 0.3 : (morceau == 1 ? 0.45 : 0.55);
		float clair = clamp(fond + (1.0 - fond) * rond * (0.55 + 0.45 * entre), 0.0, 1.0) * ou;
		couleur = mix(couleur, couleur_claire * (0.92 + 0.16 * nuance), clair * pommelure);
	}
	couleur = mix(couleur, couleur_sombre * (0.9 + 0.2 * nuance), dessous);

	if (morceau == 0 && abs(p.x) > 0.05) {
		// Le bas des jambes : un passage doux, un peu irrégulier.
		float bord = hauteur_bas + (bruit(p * 14.0) - 0.5) * 0.06;
		couleur = mix(couleur, couleur_bas, 1.0 - smoothstep(bord - 0.1, bord + 0.06, p.y));
		// Les balzanes : quelle jambe ? (+X = gauche, +Z = avant)
		float hauteur_blanc = p.z > 0.0 ? (p.x > 0.0 ? balzanes.x : balzanes.y)
				: (p.x > 0.0 ? balzanes.z : balzanes.w);
		if (hauteur_blanc > 0.0) {
			float bord_blanc = hauteur_blanc + (bruit(p * 22.0) - 0.5) * 0.05;
			couleur = mix(couleur, couleur_blanc, 1.0 - smoothstep(bord_blanc - 0.012, bord_blanc + 0.012, p.y));
		}
	}

	// Sur la tête : t = 0 à la nuque, 1 au bout du nez.
	float t = dot(p, normalize(AXE_TETE)) / length(AXE_TETE);
	if (morceau == 2 && liste > 0.0) {
		float devant = smoothstep(0.15, 0.45, dot(n, FRONT));
		float largeur = 0.03 * exp(-pow((t - 0.31) / 0.045, 2.0));
		if (liste > 1.5) {
			largeur = max(largeur, (0.014 + 0.022 * smoothstep(0.55, 0.88, t)) * step(t, 0.9));
		}
		largeur += (bruit(p * 30.0) - 0.5) * 0.008;
		float blanc = (1.0 - smoothstep(largeur - 0.004, largeur + 0.004, abs(p.x)))
				* smoothstep(0.2, 0.25, t) * devant;
		couleur = mix(couleur, couleur_blanc, blanc);
	}

	if (morceau == 2) {
		// Le bout du nez, en fondu (pas de marche d'escalier entre les faces).
		float museau = smoothstep(0.8, 0.9, t + (bruit(p * 25.0) - 0.5) * 0.03);
		couleur = mix(couleur, couleur_museau * (0.85 + 0.3 * nuance), museau);
	}
	ALBEDO = couleur;
	ROUGHNESS = rugosite + (nuance - 0.5) * 0.1;
	SPECULAR = 0.4;
}
