shader_type spatial;
// Le fantôme doré du Fruit d'Écho : un corps translucide d'or pâle dont les
// contours brillent (plus la surface est vue de biais, plus elle brille), avec
// de fines bandes qui descendent, comme un son qui vibre.
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back, shadows_disabled;

uniform vec4 couleur : source_color = vec4(0.91, 0.83, 0.54, 1.0);
uniform float force = 1.0;

void fragment() {
	float biais = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float contour = pow(biais, 2.0);
	float hauteur = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float bandes = 0.8 + 0.2 * sin(hauteur * 28.0 + TIME * 7.0);
	ALBEDO = couleur.rgb * (0.45 + contour * 1.3) * bandes;
	ALPHA = clamp((0.28 + contour * 0.7) * force, 0.0, 1.0);
}
