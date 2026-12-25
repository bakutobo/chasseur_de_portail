shader_type spatial;
// La terre crevée par les racines, peinte sur ce qui se trouve dans une boîte
// (même un sol en pente) : de l'humus soulevé par plaques, des fentes noires qui
// partent du centre, et la sève qui y court. Il prend la clarté du sol qu'il
// recouvre : il reste sombre dans l'ombre.
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D humus : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform sampler2D cassures : repeat_enable, filter_linear_mipmap;
uniform vec3 couleur_seve : source_color = vec3(0.85, 0.045, 0.08);
uniform float front = 1.0;      // Où en sont les fentes (0 : au centre, 1 : au bord).
uniform float force = 1.0;      // Tout s'efface quand ça baisse.
uniform float seve = 0.0;
uniform float rayon = 1.0;
uniform float graine = 0.0;

varying flat mat4 vers_ici;

void vertex() {
	vers_ici = inverse(MODEL_MATRIX);
}

// Des fentes en réseau (les cassures du dessin de la glace), plus larges et
// plus nombreuses près du centre.
float fentes(vec2 p, float r) {
	vec2 q = p + (textureLod(bruit, p * 0.21 + graine, 0.0).rg - 0.5) * 0.5;
	float grandes = textureLod(cassures, q * 0.23 + graine, 0.0).g;
	float petites = textureLod(cassures, q * 0.61 + graine * 3.0, 0.0).g;
	float seuil = mix(0.36, 0.66, smoothstep(0.1, 1.0, r));
	return max(smoothstep(seuil, seuil + 0.16, grandes), smoothstep(seuil + 0.22, seuil + 0.42, petites) * (1.0 - r));
}

void fragment() {
	float z = texture(profondeur, SCREEN_UV).r;
	vec4 vu = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vu.xyz /= vu.w;
	vec3 monde = (INV_VIEW_MATRIX * vec4(vu.xyz, 1.0)).xyz;
	vec3 ici = (vers_ici * vec4(monde, 1.0)).xyz;
	if (any(greaterThan(abs(ici), vec3(0.5)))) {
		discard;
	}
	vec3 normale = normalize(cross(dFdy(monde), dFdx(monde)));
	float a_plat = smoothstep(0.5, 0.8, abs(normale.y));
	float r = length(ici.xz) * 2.0;
	vec2 p = ici.xz * 2.0 * rayon;
	vec4 grand = textureLod(bruit, monde.xz * 0.17 + graine, 0.0);
	vec4 petit = textureLod(bruit, monde.xz * 0.61, 0.0);

	float ouvert = 1.0 - smoothstep(front - 0.12, front, r);
	float fente = fentes(p, r) * ouvert * (1.0 - smoothstep(0.75, 1.0, r));
	float tas = smoothstep(0.32, 0.58, (grand.r * 0.6 + petit.g * 0.4) + 0.26 * (1.0 - r * 2.0)) * (1.0 - smoothstep(0.45, 0.9, r)) * ouvert;
	float reste = clamp(force * 1.7 - petit.b * 0.7, 0.0, 1.0);     // Il s'efface par plaques.

	vec3 sol = textureLod(ecran, SCREEN_UV, 0.0).rgb;
	float clarte = dot(textureLod(ecran, SCREEN_UV, 3.0).rgb, vec3(0.3, 0.55, 0.15));
	vec3 terre = texture(humus, monde.xz * 0.55).rgb * vec3(1.0, 0.86, 0.72) * (clarte * 7.5 + 0.02);
	terre = mix(terre, sol, 0.25);
	vec3 couleur = mix(terre, terre * 0.1, fente);
	float vague = fract(r * 1.6 + TIME * 1.4 + grand.b * 0.4);
	vague = smoothstep(0.0, 0.3, vague) * (1.0 - smoothstep(0.4, 1.0, vague));
	// La sève suit de fines veines au fond des fentes : une large plaque ne s'allume pas.
	float veine = smoothstep(0.45, 0.8, textureLod(cassures, p * 1.35 + graine * 5.0, 0.0).g);
	couleur += couleur_seve * fente * veine * seve * (0.1 + 0.9 * vague) * (1.0 - 0.6 * r);
	ALBEDO = couleur;
	ALPHA = clamp(max(tas * 0.85, fente * 0.9), 0.0, 1.0) * reste * a_plat;
}
