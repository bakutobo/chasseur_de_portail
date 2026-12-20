shader_type spatial;
// Une épine du Fruit de Ronce : du bois brûlé presque noir, avec des veines
// cramoisies qui brillent et qui battent comme un cœur. Les veines sont plus
// fortes vers le pied de l'épine (là où elle sort de terre).

uniform vec4 bois : source_color = vec4(0.045, 0.028, 0.024, 1.0);
uniform vec4 veines : source_color = vec4(0.769, 0.157, 0.247, 1.0);
uniform float force_veines = 3.0;

float hasard(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(c), hasard(c + vec2(1.0, 0.0)), f.x),
			mix(hasard(c + vec2(0.0, 1.0)), hasard(c + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float force = 0.5;
	for (int i = 0; i < 4; i++) {
		total += bruit(p) * force;
		p = p * 2.1 + vec2(3.1, 7.7);
		force *= 0.5;
	}
	return total;
}

void fragment() {
	// UV.x fait le tour de l'épine, UV.y va de la pointe (0) au pied (1).
	vec2 p = vec2(UV.x * 6.0, UV.y * 4.0);
	// L'écorce : des fibres dans la longueur.
	float fibres = fbm(vec2(p.x * 3.0, p.y * 0.6));
	ALBEDO = bois.rgb * (0.6 + 0.8 * fibres);
	ROUGHNESS = 0.85;
	// Les veines : des lignes fines (les crêtes d'un bruit).
	float crete = 1.0 - abs(2.0 * fbm(p + vec2(0.0, 1.7)) - 1.0);
	float veine = pow(crete, 28.0);
	float battement = 0.65 + 0.35 * sin(TIME * 5.0 + UV.y * 3.0);
	EMISSION = veines.rgb * veine * force_veines * battement * (0.2 + UV.y * 0.8);
}
