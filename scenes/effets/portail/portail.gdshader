shader_type spatial;
// La déchirure d'un portail : une fente dans l'air, en forme d'amande, aux bords
// dentelés comme du verre cassé. Dedans, un tunnel sombre qui aspire vers une
// lumière pâle, très loin. Autour : un bord brûlant, un halo, de fines fissures
// lumineuses dans l'air, et l'air qui ondule près du bord.
//
// Ce shader est posé sur un simple carré tourné vers la caméra ; il dessine
// tout lui-même. Tout est fabriqué avec du « bruit » : une fonction qui donne
// des taches floues au hasard, comme des nuages.
//
// Le mélange « premul_alpha » : là où ALPHA vaut 1 (l'intérieur), on voit
// seulement la déchirure ; là où il vaut 0 (autour), sa lumière s'ajoute au décor.
render_mode unshaded, cull_disabled, depth_draw_never, blend_premul_alpha, shadows_disabled, fog_disabled;

// C1 : la couleur de la magie (bleu voyage, violet Néant...). C2 : la même, plus sombre.
// Le calcul se fait avec les couleurs « telles qu'on les voit » (sRGB) ; on ne
// passe en lumière réelle qu'à la fin, comme dans l'aperçu validé.
uniform vec4 c1 = vec4(0.373, 0.784, 1.0, 1.0);
uniform vec4 c2 = vec4(0.05, 0.16, 0.30, 1.0);
// 0 = fermé, 0,35 = un simple trait de lumière, 1 = grand ouvert (un peu plus = rebond).
uniform float ouverture = 1.0;
// L'éclair blanc du moment où la fente s'ouvre (0 à 1).
uniform float eclair = 0.0;
// Un sursaut du bord, quand quelque chose passe (0 à 1).
uniform float sursaut = 0.0;
// Les fissures qui courent dans l'air AVANT que la fente s'ouvre (`surgir()`) :
// 0 = rien, 1 = elles ont gagné tout le tour.
uniform float fissures = 0.0;
// Des arcs de lumière qui claquent sur le bord (0 = calme, 1 = déchaîné).
uniform float arcs = 0.0;
// L'air autour est aspiré vers la fente (0 à 1) : les fissures et le halo
// glissent vers le centre.
uniform float aspiration = 0.0;
// Ce que le carré montre autour de la fente, dans les unités du dessin.
uniform vec2 etendue = vec2(0.62, 0.5);
uniform float intensite = 1.3;
// La force de l'ondulation de l'air près du bord.
uniform float distorsion = 1.0;
uniform sampler2D ecran : hint_screen_texture, filter_linear_mipmap;

float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(c), hasard(c + vec2(1.0, 0.0)), f.x),
			mix(hasard(c + vec2(0.0, 1.0)), hasard(c + vec2(1.0, 1.0)), f.x), f.y);
}

// Des nuages : cinq bruits de plus en plus fins, ajoutés.
float fbm(vec2 p) {
	float total = 0.0;
	float force = 0.5;
	for (int i = 0; i < 5; i++) {
		total += bruit(p) * force;
		p = p * 2.03 + vec2(7.3, 1.7);
		force *= 0.5;
	}
	return total;
}

// Des crêtes : 1 sur les lignes où le bruit passe par le milieu. Cela fait
// des fissures quand on les affine (avec pow).
float crete(vec2 p) {
	return 1.0 - abs(2.0 * fbm(p) - 1.0);
}

void fragment() {
	float T = TIME;
	// q : la position dans le carré (le centre de la fente est en 0, 0).
	vec2 q = (UV * 2.0 - 1.0) * etendue;
	q.y = -q.y;
	float O = ouverture;

	// La taille de la fente : elle grandit d'abord en hauteur (le trait),
	// puis s'écarte (et respire un peu).
	float hh = max(0.31 * smoothstep(0.0, 0.35, O), 0.0005);
	float ecart = smoothstep(0.3, 1.0, min(O, 1.0)) + max(O - 1.0, 0.0) * 1.5;
	float ww = 0.004 + 0.15 * ecart * (1.0 + 0.08 * sin(T * 1.3));
	vec2 e = q / vec2(ww, hh);
	// r = 1 sur le bord d'une amande (pointue en haut et en bas).
	float r = abs(e.x) + pow(abs(e.y), 1.7);
	float a = atan(e.y, e.x);
	vec2 dv = vec2(cos(a), sin(a));
	// Le bord dentelé, comme du verre cassé.
	float jag = 0.22 * (fbm(dv * 1.6 + vec2(T * 0.2, 0.0)) - 0.5)
			+ 0.3 * pow(fbm(dv * 5.0 + vec2(1.3, T * 0.05)), 3.0);
	// d : la distance au bord (négative dedans).
	float d = (r - 1.0 - jag) * min(ww, hh);

	vec3 c1r = c1.rgb;
	vec3 c2r = c2.rgb;
	float ouvert = smoothstep(0.3, 1.0, min(O, 1.0));

	// Le halo autour de la fente.
	vec3 col = c1r * exp(-max(d, 0.0) * 9.0) * 0.35 * smoothstep(0.0, 0.35, O);

	// Les pré-fissures : des lignes de lumière qui partent du centre et
	// gagnent du terrain, comme une vitre qui se fêle, avant l'ouverture.
	// Avec l'aspiration, le motif glisse vers le centre.
	vec2 qf = q * (1.0 + aspiration * 0.25 * fract(T * 0.6));
	float rq = length(qf * vec2(1.5, 1.0));
	float portee = fissures * 0.62;
	float dans_la_portee = 1.0 - smoothstep(portee - 0.08, portee, rq);
	float fines = pow(crete(qf * 5.5 + vec2(3.1, 0.7)), 26.0);
	float grosses = pow(crete(qf * 2.6 + vec2(-1.7, 4.2)), 16.0);
	float front = exp(-abs(rq - portee) * 40.0) * step(0.01, fissures) * (1.0 - ouvert);
	col += mix(c1r, vec3(1.0), 0.65) * (fines * 0.9 + grosses * 1.3) * dans_la_portee
			* fissures * (1.4 - 0.8 * ouvert) * (0.8 + 0.4 * bruit(vec2(T * 14.0, 0.0)));
	col += mix(c1r, vec3(1.0), 0.8) * front * (fines + grosses) * 3.0;

	float dedans = 1.0 - smoothstep(-0.004, 0.0, d);
	if (d > 0.0) {
		// Les fissures dans l'air, qui s'effacent avec la distance.
		float lignes_d_air = pow(crete(q * 7.0 + vec2(0.0, T * 0.05)), 14.0) * exp(-max(d, 0.0) * 9.0);
		col += mix(c1r, vec3(1.0), 0.5) * lignes_d_air * 0.55 * ouvert;
	} else {
		// Le tunnel : des nuages en coordonnées « log-polaires », qui défilent.
		float lr = log(max(r, 0.02));
		float s = fbm(dv * 1.8 + vec2(lr * 0.6, lr * 3.0 - T * 0.9));
		float s2 = fbm(dv * 3.5 + vec2(-lr, lr * 6.0 - T * 1.6));
		vec3 v = vec3(0.01)
				+ c2r * pow(s, 3.0) * 1.4 * smoothstep(0.0, 0.9, r)
				+ c1r * pow(s2, 5.0) * 1.2 * r
				+ mix(c1r, vec3(1.0), 0.6) * exp(-r * 5.0) * 0.9;
		// De petites étoiles qui filent vers le fond.
		vec2 g = vec2(a * 3.0, lr * 5.0 + T * 1.4);
		vec2 f = fract(g) - 0.5;
		float etoile = step(0.9, hasard(floor(g))) * exp(-dot(f, f) * 90.0);
		v += vec3(0.85, 0.9, 1.0) * etoile * smoothstep(0.05, 0.6, r) * 0.8;
		col = mix(col, v, dedans);
	}

	// Le bord brûlant, presque blanc, qui scintille.
	float scintille = 0.75 + 0.25 * bruit(dv * 8.0 + vec2(T * 3.0, -T * 2.0));
	col += mix(c1r, vec3(1.0), 0.55)
			* (exp(-abs(d) * 160.0) + 0.5 * exp(-abs(d) * 45.0)) * 1.6 * scintille
			* (1.0 + sursaut * 1.5) * smoothstep(0.0, 0.05, O);

	// Les arcs : de courts éclairs qui naissent sur le bord et filent vers
	// l'extérieur. Ils changent de place plusieurs fois par seconde.
	if (arcs > 0.0) {
		float saut = floor(T * 11.0);
		float qui = step(0.72, hasard(vec2(floor(a * 5.0), saut)));
		float trace = pow(crete(vec2(a * 9.0 + saut * 3.7, max(d, 0.0) * 22.0 - saut)), 34.0);
		float portee_arc = exp(-max(d, 0.0) * (14.0 - 6.0 * arcs));
		col += mix(c1r, vec3(1.0), 0.75) * trace * qui * portee_arc * arcs * 2.2 * step(0.0, d);
		col += mix(c1r, vec3(1.0), 0.5) * exp(-abs(d) * 90.0) * qui * arcs * 1.2;
	}

	// L'éclair de l'ouverture.
	col += vec3(1.0) * eclair * (exp(-abs(q.x) * 60.0) * smoothstep(hh + 0.12, 0.0, abs(q.y))
			+ 0.35 * exp(-length(q) * 5.0));

	// On adoucit les couleurs trop fortes (comme une pellicule).
	col = vec3(1.0) - exp(-col * 1.25);
	// Des couleurs « vues » à la lumière réelle (sinon tout paraît délavé).
	col = pow(col, vec3(2.2)) * intensite;

	// Rien ne doit toucher les bords du carré.
	vec2 bord_du_carre = abs(UV * 2.0 - 1.0);
	float fondu = (1.0 - smoothstep(0.75, 1.0, bord_du_carre.x)) * (1.0 - smoothstep(0.75, 1.0, bord_du_carre.y));
	col *= mix(fondu, 1.0, dedans);

	// L'air qui ondule juste autour du bord : on montre le décor un peu décalé.
	float ondule = exp(-max(d, 0.0) * 22.0) * (1.0 - dedans) * ouvert * distorsion * fondu;
	vec2 decalage = (vec2(bruit(q * 18.0 + T * 1.5), bruit(q * 18.0 - T * 1.3)) - 0.5) * 0.03 * ondule;
	vec3 decor = textureLod(ecran, SCREEN_UV + decalage, 0.0).rgb;

	ALBEDO = col + decor * ondule;
	ALPHA = clamp(max(dedans, ondule), 0.0, 1.0);
}
