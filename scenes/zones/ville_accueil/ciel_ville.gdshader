// Le ciel du village : une fin d'après-midi dorée, avec de grands nuages.
//
// Les nuages sont calculés (un bruit replié plusieurs fois) et éclairés par le
// soleil de la scène : dorés d'un côté, bleutés de l'autre. Ils ne bougent
// pas : un ciel qui change à chaque image coûte cher (Godot doit refaire tous
// les reflets). Pendant la tempête, `ville_accueil.gd` change ses couleurs et
// `couverture` : le ciel se ferme.
shader_type sky;

uniform vec3 haut : source_color = vec3(0.2, 0.38, 0.68);
uniform vec3 horizon : source_color = vec3(0.86, 0.79, 0.68);
uniform vec3 bas : source_color = vec3(0.45, 0.42, 0.36);
uniform vec3 nuage_clair : source_color = vec3(1.0, 0.93, 0.82);
uniform vec3 nuage_sombre : source_color = vec3(0.56, 0.58, 0.68);
uniform float couverture : hint_range(0.0, 1.0) = 0.46;
uniform float lueur = 1.0;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

float nuages(vec2 p) {
	float n = texture(bruit, p * 0.11).r * 0.5;
	n += texture(bruit, p * 0.27 + 0.31).g * 0.26;
	n += texture(bruit, p * 0.45 + 0.13).b * 0.15;
	n += texture(bruit, p * 1.25 + 0.71).a * 0.09;
	return n;
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 soleil = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.5, 0.5, 0.5);
	float vers = max(dot(d, soleil), 0.0);

	vec3 c = mix(horizon, haut, pow(smoothstep(0.0, 0.75, h), 0.62));
	// Du côté du soleil, l'horizon est plus chaud ; à l'opposé, plus rose et bleu.
	vec2 plat = normalize(d.xz + 1e-5);
	float cote = dot(plat, normalize(soleil.xz + 1e-5));
	c *= mix(vec3(0.9, 0.95, 1.06), vec3(1.14, 1.02, 0.84), smoothstep(-1.0, 1.0, cote) * (1.0 - smoothstep(0.0, 0.5, h)));
	c += LIGHT0_COLOR * (0.28 * pow(vers, 7.0) + 0.5 * pow(vers, 60.0)) * lueur;

	if (d.y > 0.012) {
		// Un plafond de nuages un peu courbé : ils se tassent vers l'horizon.
		vec2 p = d.xz / (d.y + 0.16) * 0.55 + vec2(3.1, 1.7);
		float n = nuages(p);
		float seuil = mix(0.68, 0.34, couverture);
		float dense = smoothstep(seuil, seuil + 0.13, n);
		float vers_le_soleil = nuages(p + normalize(soleil.xz + 1e-5) * 0.09);
		float eclaire = clamp(0.55 + (n - vers_le_soleil) * 6.0 - (n - seuil) * 1.3, 0.0, 1.0);
		vec3 blanc = mix(nuage_sombre, nuage_clair, eclaire);
		blanc += LIGHT0_COLOR * pow(vers, 5.0) * (1.0 - dense * 0.7) * 0.5 * lueur;
		// Près de l'horizon, la brume les avale.
		float net = smoothstep(0.015, 0.2, d.y);
		c = mix(c, mix(mix(c, blanc, 0.55), blanc, net), dense * mix(0.45, 0.93, net));
	}
	// Des voiles très hauts et fins.
	if (d.y > 0.05) {
		vec2 p = d.xz / (d.y + 0.3) * vec2(0.5, 1.5);
		float voile = smoothstep(0.5, 0.75, texture(bruit, p * 0.23).g * 0.6 + texture(bruit, p * 0.61).b * 0.4);
		c = mix(c, nuage_clair, voile * 0.22 * smoothstep(0.05, 0.3, d.y));
	}
	c = mix(c, bas, smoothstep(0.0, -0.18, d.y));
	// Le disque du soleil, flou dans la brume.
	c += LIGHT0_COLOR * smoothstep(0.9994, 0.9999, vers) * 6.0 * lueur * (1.0 - smoothstep(0.5, 0.9, couverture));
	COLOR = c;
}
