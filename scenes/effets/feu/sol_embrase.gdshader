shader_type spatial;
// Le sol brûlé, peint sur ce qui se trouve dans une boîte (le sol, même en
// pente ou en marches) : du noir de suie, des veines de braise qui refroidissent
// et, au début, un front de feu mince qui court vers l'extérieur.
render_mode unshaded, blend_premul_alpha, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform float rayon = 1.0;
uniform float front = 1.0;      // Où est le front (0 : au centre, 1 : au bord).
uniform float eclat = 0.0;      // La force du front de feu.
uniform float braise = 1.0;     // La chaleur des veines.
uniform float suie = 0.8;       // La noirceur.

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
	// Le sol seulement : pas les jambes ni les murs.
	vec3 normale = normalize(cross(dFdy(monde), dFdx(monde)));
	float a_plat = smoothstep(0.55, 0.85, abs(normale.y));

	vec2 p = ici.xz * 2.0;
	vec2 m = monde.xz;
	float gros = textureLod(bruit, m * 0.13, 0.0).r;
	float fin = textureLod(bruit, m * 0.47 + 0.3, 0.0).r;
	float r = length(p) + (gros - 0.5) * 0.2 + (fin - 0.5) * 0.12;
	float dedans = 1.0 - smoothstep(front - 0.16, front, r);
	float bord = 1.0 - smoothstep(0.62, 0.95, r);

	// Des veines : là où le bruit passe par sa valeur moyenne.
	float veine = 1.0 - smoothstep(0.0, 0.045, abs(textureLod(bruit, m * 0.31 + gros * 0.12, 0.0).r - 0.5));
	float veine_fine = 1.0 - smoothstep(0.0, 0.05, abs(textureLod(bruit, m * 0.83 + 0.7, 0.0).r - 0.5));
	float souffle = 0.65 + 0.35 * sin(TIME * 2.3 + gros * 19.0);
	// Par plaques seulement, surtout vers le bord : le reste est noir.
	float plaques = smoothstep(0.54, 0.74, textureLod(bruit, m * 0.09 + 0.45, 0.0).r + 0.10 * smoothstep(0.2, 0.8, r));
	float chaud = (veine + veine_fine * 0.5) * dedans * bord * braise * souffle * plaques;
	float anneau = smoothstep(front - 0.09, front - 0.01, r) * (1.0 - smoothstep(front - 0.01, front + 0.015, r));
	float feu = anneau * eclat * (0.35 + 1.3 * fin);

	vec3 lumiere = mix(vec3(0.9, 0.07, 0.004), vec3(1.0, 0.36, 0.06), clamp(chaud, 0.0, 1.0)) * chaud * 1.25
			+ mix(vec3(1.0, 0.16, 0.012), vec3(1.0, 0.36, 0.06), anneau) * feu * 1.1;
	float noir = suie * dedans * bord * (0.55 + 0.45 * fin);
	ALBEDO = (lumiere + vec3(0.006, 0.005, 0.005) * noir) * a_plat;
	ALPHA = clamp(noir, 0.0, 1.0) * a_plat;
}
