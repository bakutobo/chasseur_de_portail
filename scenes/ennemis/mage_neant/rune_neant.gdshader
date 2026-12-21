// La rune du néant : le cercle magique que le Mage dessine sous les pieds du
// héros avant que le pilier n'en jaillisse (voir `pilier_neant.gd`).
//
// Tout est dessiné par le calcul, sur un simple carré posé au sol :
//   - un grand cercle extérieur (OÙ le pilier va jaillir) ;
//   - une couronne de traits qui tourne, et un petit cercle intérieur ;
//   - un disque qui se remplit depuis le centre : quand il touche le bord,
//     le pilier jaillit (QUAND).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 couleur : source_color = vec4(0.55, 0.2, 1.0, 1.0);
// 0 = la rune vient d'apparaître, 1 = le pilier jaillit.
uniform float progression : hint_range(0.0, 1.0) = 0.0;
// Pour faire apparaître puis disparaître la rune en douceur.
uniform float opacite : hint_range(0.0, 1.0) = 1.0;

// Une bande lumineuse autour du rayon `r`, d'épaisseur `e`.
float bande(float d, float r, float e) {
	return smoothstep(r - e, r, d) * (1.0 - smoothstep(r, r + e, d));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	if (d > 1.0) {
		discard;
	}
	float angle = atan(p.y, p.x);

	float exterieur = bande(d, 0.95, 0.035);
	float interieur = bande(d, 0.55, 0.02);
	// La couronne de traits : 12 traits qui tournent lentement.
	float tour = fract((angle + TIME * 0.9) * 12.0 / 6.2831853);
	float traits = step(0.45, tour) * bande(d, 0.76, 0.06);
	// Six rayons pâles, comme une étoile.
	float rayons = (1.0 - smoothstep(0.0, 0.035, abs(sin((angle - TIME * 0.4) * 3.0)))) * step(0.55, d) * (1.0 - step(0.9, d)) * 0.35;
	// Le remplissage, avec un liseré plus vif à son bord.
	float rempli = (1.0 - smoothstep(progression - 0.02, progression, d)) * 0.22;
	float lisere = bande(d, progression, 0.03) * 0.8;
	float pulsation = 0.85 + 0.15 * sin(TIME * 14.0);

	float force = (exterieur + interieur + traits + rayons) * pulsation + rempli + lisere;
	ALBEDO = mix(couleur.rgb, vec3(0.9, 0.8, 1.0), lisere);
	ALPHA = clamp(force, 0.0, 1.0) * opacite;
}
