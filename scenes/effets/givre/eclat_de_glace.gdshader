shader_type spatial;
// Les morceaux de glace qui volent : chaque particule tourne sur elle-même.
render_mode cull_disabled, shadows_disabled;

uniform vec3 teinte : source_color = vec3(0.55, 0.83, 0.93);
uniform float lueur = 0.10;

varying float reste;

vec3 tourner(vec3 p, vec3 axe, float angle) {
	float c = cos(angle);
	return p * c + cross(axe, p) * sin(angle) + axe * dot(axe, p) * (1.0 - c);
}

void vertex() {
	float g = fract(float(INSTANCE_ID) * 0.6180339 + 0.17);
	vec3 axe = normalize(vec3(sin(g * 43.0), cos(g * 91.0), sin(g * 17.0 + 1.0)) + 0.01);
	float angle = g * 6.28 + INSTANCE_CUSTOM.y * (6.0 + g * 14.0);
	VERTEX = tourner(VERTEX * vec3(0.6 + g * 0.8, 0.5 + fract(g * 7.0), 1.0), axe, angle);
	NORMAL = tourner(NORMAL, axe, angle);
	reste = COLOR.a;
}

void fragment() {
	float face = abs(dot(NORMAL, VIEW));
	ALBEDO = mix(vec3(0.92, 0.97, 1.0), teinte, face);
	EMISSION = teinte * lueur * (1.4 - face);
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
	ALPHA = reste * mix(0.95, 0.6, face);
}
