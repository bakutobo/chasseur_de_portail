// cristal_mine : les cristaux du Néant. Sombres au pied, le cœur s'éclaire vers
// la pointe, les arêtes prennent la lumière. Le tout respire lentement.
// Couleurs des sommets (`mine.py`) : rouge = du pied (0) à la pointe (1),
// vert = au hasard, pour que deux faces ne se ressemblent pas.
shader_type spatial;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 violet : source_color = vec3(0.608, 0.302, 1.0);
uniform float force = 1.0;

varying vec3 p_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float nuage = texture(bruit, p_monde.xy * 0.09 + p_monde.z * vec2(0.07, 0.04)).r;
	float fil = texture(bruit, p_monde.xz * 0.9 + p_monde.y * vec2(0.4, 1.3)).r;
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.5);
	float souffle = 0.86 + 0.14 * sin(TIME * 1.1 + p_monde.x * 0.7 + p_monde.z * 0.5);
	ALBEDO = mix(vec3(0.02, 0.01, 0.04), vec3(0.1, 0.05, 0.2), COLOR.r);
	ROUGHNESS = 0.12 + 0.25 * fil;
	SPECULAR = 0.7;
	float coeur = smoothstep(0.05, 1.0, COLOR.r) * (0.6 + 0.6 * nuage) * (0.45 + 0.9 * COLOR.g);
	EMISSION = violet * force * souffle * (0.03 + 0.62 * coeur + 0.75 * bord + 0.25 * coeur * smoothstep(0.52, 0.62, fil));
}
