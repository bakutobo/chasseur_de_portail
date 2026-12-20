shader_type spatial;
// Le souffle d'un portail qui surgit : une bulle d'air qui grandit très vite.
// On ne la voit presque pas : seulement le décor derrière son bord, qui se
// tord un instant, et un mince liseré de lumière de la couleur du portail.
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;

uniform vec4 couleur : source_color = vec4(0.373, 0.784, 1.0, 1.0);
// 0 = la bulle naît, 1 = elle a fini de grandir (et s'est effacée).
uniform float progres = 0.0;
uniform float force = 0.06;
uniform sampler2D ecran : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	// Le bord de la bulle : là où on la regarde de biais.
	float biais = 1.0 - abs(dot(NORMAL, VIEW));
	float bord = pow(biais, 3.0);
	float vie = (1.0 - progres) * smoothstep(0.0, 0.08, progres);
	vec2 decalage = NORMAL.xy * bord * force * vie;
	vec3 decor = textureLod(ecran, SCREEN_UV - decalage, 0.0).rgb;
	ALBEDO = decor + couleur.rgb * pow(biais, 10.0) * vie * 0.25;
	ALPHA = clamp(bord, 0.0, 1.0) * vie;
}
