shader_type spatial;
// Le givre au sol, peint sur ce qui se trouve dans une boîte (même un sol en
// pente) : des fougères de glace qui courent du centre vers le bord, et une
// pellicule de glace au milieu. Il n'a pas sa propre lumière : il blanchit le
// sol qu'il recouvre, et reste donc sombre dans l'ombre.
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D dessin : repeat_enable, filter_linear_mipmap;
uniform float front = 1.0;      // Où en est le givre (0 : au centre, 1 : au bord).
uniform float force = 1.0;      // Il fond quand ça baisse.
uniform float eclat = 0.0;      // Le bord brille pendant qu'il court.
uniform vec3 blanc : source_color = vec3(0.80, 0.93, 1.0);

varying flat mat4 vers_ici;

void vertex() {
	vers_ici = inverse(MODEL_MATRIX);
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
	float a_plat = smoothstep(0.55, 0.85, abs(normale.y));

	vec2 m = monde.xz;
	vec3 grand = texture(dessin, m * 0.21).rgb;
	vec3 petit = texture(dessin, m * 0.47 + 0.31).rgb;
	// Le bord avance par fougères, pas en rond.
	float r = length(ici.xz) * 2.0 + (grand.b - 0.5) * 0.35 - (grand.r - 0.4) * 0.16;
	float dedans = 1.0 - smoothstep(front - 0.10, front, r);
	float bord = 1.0 - smoothstep(0.60, 0.98, r);
	float fond = clamp(force * 1.6 - petit.b * 0.6, 0.0, 1.0);     // Il fond par plaques.

	float fougere = max(grand.r * 0.8, petit.r);
	float voile = smoothstep(0.35, 0.75, grand.b) * 0.35 + 0.30;
	float cassure = textureLod(dessin, m * 0.29 + 0.6, 0.0).g;
	float givre = clamp(voile + fougere * 0.62 + cassure * 0.45, 0.0, 1.0) * dedans * bord * fond * a_plat;

	vec3 sol = textureLod(ecran, SCREEN_UV, 0.0).rgb;
	float clarte = dot(sol, vec3(0.3, 0.55, 0.15));
	// La pellicule de glace est bleue et sombre, les fougères sont blanches.
	float clair = clamp(fougere * 1.1 + cassure * 0.6, 0.0, 1.0);
	vec3 lumiere = mix(vec3(0.28, 0.52, 0.62) * (clarte * 2.2 + 0.010) + sol * 0.35,
			blanc * (clarte * 4.6 + 0.045), clair * clair);
	float ligne = smoothstep(front - 0.14, front - 0.02, r) * (1.0 - smoothstep(front - 0.02, front + 0.02, r));
	ALBEDO = lumiere + blanc * vec3(0.55, 0.85, 1.0) * ligne * eclat * (0.3 + fougere) * bord;
	ALPHA = clamp(givre * 0.92 + ligne * eclat * bord * a_plat * 0.7, 0.0, 1.0);
}
