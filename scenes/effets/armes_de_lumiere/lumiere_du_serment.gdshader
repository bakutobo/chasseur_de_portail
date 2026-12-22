shader_type spatial;
// Les armes de lumière du Fruit du Serment : un acier fantôme, argent pâle. On
// voit surtout les arêtes et les contours ; le plat reste presque transparent.
// `eclat` : un flash (un coup vient de taper dessus). `force` : 0 = effacée.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 couleur : source_color = vec4(0.79, 0.84, 0.9, 1.0);
uniform float force = 1.0;
uniform float eclat = 0.0;

void fragment() {
	float biais = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float contour = pow(biais, 1.8);
	vec3 monde = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float voile = 0.85 + 0.15 * sin(monde.y * 9.0 - TIME * 2.2 + monde.x * 4.0);
	// Une fausse lumière venue d'en haut : sans elle, l'arme n'a pas de relief.
	vec3 lampe = normalize((VIEW_MATRIX * vec4(0.35, 0.8, 0.45, 0.0)).xyz);
	float relief = 0.5 + 0.5 * dot(NORMAL, lampe);
	float reflet = pow(max(dot(NORMAL, normalize(lampe + VIEW)), 0.0), 24.0);
	float lumiere = 0.05 + 0.22 * relief * relief + contour * 0.6 + reflet * 0.5;
	ALBEDO = couleur.rgb * lumiere * (1.0 + eclat * 1.3) * voile * force;
}
