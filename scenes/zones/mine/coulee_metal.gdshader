// coulee_metal : une flaque de métal en fusion qui s'étale sur le sol.
// `rayon` grandit pendant qu'elle coule ; `froid` la fige en croûte noire.
shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 chaud : source_color = vec3(1.0, 0.36, 0.06);
uniform float force = 1.7;
uniform float rayon = 0.0;
uniform float froid : hint_range(0.0, 1.0) = 0.0;

varying vec3 p_monde;
varying vec2 p_flaque;

void vertex() {
	p_flaque = VERTEX.xz;
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Le bord est irrégulier : le métal suit les creux des dalles.
	float d = length(p_flaque);
	float bosse = texture(bruit, p_monde.xz * 0.09).r + 0.5 * texture(bruit, p_monde.xz * 0.31).r - 0.75;
	float bord = rayon * (1.0 + 0.34 * bosse) - d;
	if (bord < 0.0) {
		discard;
	}
	float coule = TIME * 0.05 * (1.0 - froid);
	float a = texture(bruit, p_monde.xz * 0.15 + vec2(coule, 0.0)).r;
	float b = texture(bruit, p_monde.xz * 0.42 + vec2(0.13, coule * 1.7)).r;
	float feu = smoothstep(0.4, 0.68, a * 0.6 + b * 0.4);
	feu = max(feu, 0.8 - smoothstep(0.0, 0.35, bord));   // le bord, plus frais arrivé, brille
	// En refroidissant, la croûte gagne : le feu ne reste que dans les fentes,
	// là où deux bruits se croisent, puis elles s'éteignent aussi.
	float fente = abs(a - 0.5) + abs(b - 0.5) * 0.35;
	float lueur = (1.0 - smoothstep(0.0, 0.045, fente)) * (1.0 - smoothstep(0.55, 1.0, froid));
	feu = mix(feu, lueur, smoothstep(0.0, 0.45, froid));
	ALBEDO = mix(vec3(0.022, 0.02, 0.021), vec3(0.4, 0.12, 0.03), feu);
	ROUGHNESS = mix(0.92, 0.4, feu);
	SPECULAR = mix(0.15, 0.5, feu);
	EMISSION = mix(chaud * vec3(0.4, 0.14, 0.08), chaud + vec3(0.0, 0.05, 0.0) * feu, feu) * force * (0.1 * (1.0 - froid) + feu);
	// La croûte est bosselée, et creusée le long des fentes.
	float pas_de_bosse = 0.03;
	vec2 q = p_monde.xz * 0.9;
	float h0 = texture(bruit, q).r;
	vec3 creux = vec3(h0 - texture(bruit, q + vec2(pas_de_bosse, 0.0)).r, 0.35, h0 - texture(bruit, q + vec2(0.0, pas_de_bosse)).r);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(creux), 0.0)).xyz);
}
