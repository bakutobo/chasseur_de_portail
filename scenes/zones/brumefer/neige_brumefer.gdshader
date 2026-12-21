// neige_brumefer : la neige des toits, des murets et des congères. Un blanc
// bleuté, sale par endroits, bosselé, qui laisse passer un peu de lumière.
shader_type spatial;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.76, 0.8, 0.87);
uniform vec3 couleur_sale : source_color = vec3(0.5, 0.51, 0.54);

varying vec3 p_monde;
varying vec3 n_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n_monde = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(n_monde);
	vec2 p = p_monde.xz + p_monde.y * vec2(0.6, 0.35);
	float grand = texture(bruit, p * 0.07).r;
	float moyen = texture(bruit, p * 0.45).r;
	float pas = 0.05;
	float hx = texture(bruit, (p + vec2(pas, 0.0)) * 0.28).r - texture(bruit, (p - vec2(pas, 0.0)) * 0.28).r;
	float hz = texture(bruit, (p + vec2(0.0, pas)) * 0.28).r - texture(bruit, (p - vec2(0.0, pas)) * 0.28).r;
	float sale = smoothstep(0.55, 0.8, grand * 0.6 + moyen * 0.4 + (1.0 - n.y) * 0.12);
	ALBEDO = mix(couleur, couleur_sale, sale * 0.55) * (0.88 + 0.2 * moyen);
	ROUGHNESS = 0.86;
	SPECULAR = 0.35;
	BACKLIGHT = vec3(0.05, 0.06, 0.08);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n - vec3(hx, 0.0, hz) * 1.5), 0.0)).xyz);
}
