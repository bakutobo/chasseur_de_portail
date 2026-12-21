// vitre_brumefer : les fenêtres et le verre des lanternes. Éteinte : un verre
// noir qui reflète le ciel. Allumée : une lueur chaude, plus forte au milieu,
// qui respire comme un feu, différente à chaque fenêtre (vert du sommet).
shader_type spatial;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float allumee : hint_range(0.0, 1.0) = 1.0;
uniform vec3 lueur : source_color = vec3(1.0, 0.47, 0.15);
uniform float force = 2.2;

varying vec3 p_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float g = COLOR.g;
	vec2 p = vec2(p_monde.x + p_monde.z, p_monde.y);
	float buee = texture(bruit, p * 0.16 + g).r;
	float fin = texture(bruit, p * 0.6 + g * 3.0).r;
	float souffle = 0.9 + 0.1 * sin(TIME * (1.7 + g * 2.0) + g * 40.0) * sin(TIME * 5.3 + g * 9.0);
	ALBEDO = mix(vec3(0.018, 0.022, 0.03), vec3(0.25, 0.14, 0.06), allumee);
	ROUGHNESS = 0.18 + 0.4 * fin;
	SPECULAR = 0.6;
	float dedans = smoothstep(0.15, 0.85, buee * 0.65 + fin * 0.35);
	EMISSION = lueur * force * (0.12 + 1.25 * dedans) * (0.55 + 0.75 * g) * souffle * allumee;
}
