shader_type spatial;
// Une bouffée de fumée sombre (une particule), déchirée par du bruit. Elle
// s'épaissit d'abord, puis se dissipe.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur : source_color = vec4(0.05, 0.045, 0.042, 1.0);
uniform float opacite = 0.55;

varying float age;
varying float graine;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	graine = fract(float(INSTANCE_ID) * 0.6180339);
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	face = face * mat4(vec4(c, -s, 0.0, 0.0), vec4(s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	vec3 taille = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(taille.x, 0.0, 0.0, 0.0),
			vec4(0.0, taille.y, 0.0, 0.0), vec4(0.0, 0.0, taille.z, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(bruit, UV * 0.4 + vec2(graine * 5.7, graine * 2.9 + TIME * 0.05)).r;
	float rond = 1.0 - length(p);
	float densite = smoothstep(0.0, 0.7, rond + (n - 0.5) * 0.9 - age * 0.35) * smoothstep(0.0, 0.3, rond);
	ALBEDO = couleur.rgb;
	ALPHA = densite * smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.35, 1.0, age)) * opacite * COLOR.a;
}
