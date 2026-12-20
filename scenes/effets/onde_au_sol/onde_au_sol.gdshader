shader_type spatial;
// L'onde qui court sur le sol quand un portail surgit : un anneau de lumière
// qui s'agrandit et s'éteint. Posé sur un carré à plat ; `progres` va de 0 à 1.
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;

uniform vec4 couleur : source_color = vec4(0.373, 0.784, 1.0, 1.0);
uniform float progres = 0.0;

float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// L'anneau, un peu irrégulier (le sol n'est pas lisse).
	float angle = atan(p.y, p.x);
	float bosse = hasard(vec2(floor(angle * 9.0), 3.0)) * 0.04;
	float largeur = 0.05 + progres * 0.08;
	float anneau = exp(-pow((r - progres - bosse) / largeur, 2.0));
	// Une lueur qui reste un instant au centre.
	float centre = exp(-r * 6.0) * (1.0 - progres);
	float force = (anneau * (1.0 - progres) * 0.9 + centre * 0.35) * (1.0 - smoothstep(0.92, 1.0, r));
	ALBEDO = mix(couleur.rgb, vec3(1.0), 0.12) * force * 0.7;
}
