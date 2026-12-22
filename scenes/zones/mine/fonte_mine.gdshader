// fonte_mine : le métal en fusion. Une croûte sombre qui se craquelle et dérive
// lentement sur un cœur orange.
shader_type spatial;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 chaud : source_color = vec3(1.0, 0.36, 0.06);
uniform float force = 1.7;

varying vec3 p_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(p_monde.x + p_monde.z, p_monde.y + p_monde.z * 0.6);
	float a = texture(bruit, p * 0.17 + vec2(0.0, TIME * 0.018)).r;
	float b = texture(bruit, p * 0.46 + vec2(0.13, TIME * 0.031)).r;
	float feu = smoothstep(0.36, 0.68, a * 0.6 + b * 0.4);
	ALBEDO = mix(vec3(0.05, 0.02, 0.015), vec3(0.4, 0.12, 0.03), feu);
	ROUGHNESS = 0.7;
	EMISSION = mix(chaud * vec3(0.5, 0.18, 0.1), chaud + vec3(0.0, 0.08, 0.0) * feu * feu, feu) * force * (0.18 + feu);
}
