// halo_protege : la lueur violette au bord du corps d'une créature protégée par
// un Porte-lanterne. Posée par-dessus ses matières, elle ne cache rien.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 couleur : source_color = vec3(0.608, 0.302, 1.0);
uniform float force = 0.62;

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.6);
	float souffle = 0.85 + 0.15 * sin(TIME * 2.6);
	ALBEDO = couleur * force * souffle;
	ALPHA = clamp(bord, 0.0, 1.0);
}
