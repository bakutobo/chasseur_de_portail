shader_type spatial;
// Posé par-dessus l'épée pendant la « Lame ardente » : le métal est chauffé au
// rouge, du manche (froid) vers la pointe. La chaleur bouge un peu.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 pied;       // Le bas et le haut de la lame, dans le repère du maillage.
uniform vec3 pointe;
uniform float force = 0.0;

varying float hauteur;

void vertex() {
	vec3 lame = pointe - pied;
	hauteur = dot(VERTEX - pied, lame) / max(dot(lame, lame), 0.0001);
}

void fragment() {
	float n = texture(bruit, vec2(hauteur * 0.8 - TIME * 0.25, 0.37)).r;
	float chaud = smoothstep(0.0, 0.18, hauteur) * (0.45 + n * 0.9);
	vec3 teinte = mix(vec3(0.7, 0.06, 0.005), vec3(1.0, 0.36, 0.06), clamp(chaud, 0.0, 1.0));
	ALBEDO = teinte * chaud * force;
}
