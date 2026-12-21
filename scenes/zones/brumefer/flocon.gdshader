// flocon : un flocon de neige, un petit disque doux qui regarde la caméra. Il
// s'efface tout près de l'œil pour ne pas faire de grosses taches.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform vec3 couleur : source_color = vec3(0.82, 0.86, 0.93);

void vertex() {
	float t = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * t, INV_VIEW_MATRIX[1] * t, INV_VIEW_MATRIX[2] * t, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	ALBEDO = couleur;
	EMISSION = couleur * 0.05;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALPHA = smoothstep(0.5, 0.1, length(UV - 0.5)) * COLOR.a * smoothstep(0.8, 2.5, -VERTEX.z);
}
