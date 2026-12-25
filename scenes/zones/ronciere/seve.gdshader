// La sève de la Roncière : de l'ambre épais qui luit et coule très lentement.
//
// Le milieu de la plaie est profond et brillant, ses bords sont sombres et
// presque secs. Des veines plus claires descendent dedans. `vie` baisse la
// lumière : 1 = l'arbre souffre, 0 = la sève est morte (boss vaincu).
// UV : x en travers de la plaie, y le long (en mètres).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 profond : source_color = vec3(0.42, 0.1, 0.01);
uniform vec3 ambre : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 clair : source_color = vec3(1.0, 0.8, 0.38);
uniform float force = 2.6;
uniform float vie : hint_range(0.0, 1.0) = 1.0;

varying vec3 p_monde;

void vertex() {
	p_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(p_monde.x + p_monde.z, p_monde.y);
	float coule = texture(bruit, p * vec2(0.45, 0.09) + vec2(0.0, TIME * 0.006)).r;
	float veine = texture(bruit, p * vec2(0.9, 0.05) + vec2(0.3, TIME * 0.011)).b;
	float grain = texture(bruit, p * 0.7).g;
	float regard = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float bat = 0.85 + 0.15 * sin(TIME * 0.9 + p_monde.y * 0.35);
	float lueur = smoothstep(0.3, 0.75, coule * 0.6 + veine * 0.5) * mix(0.35, 1.0, regard) * bat;
	vec3 couleur = mix(profond, ambre, lueur);
	couleur = mix(couleur, clair, smoothstep(0.62, 0.95, lueur));
	ALBEDO = couleur * 0.5;
	EMISSION = couleur * (0.12 + lueur) * force * vie;
	ROUGHNESS = 0.12 + 0.2 * grain;
	SPECULAR = 0.6;
}
