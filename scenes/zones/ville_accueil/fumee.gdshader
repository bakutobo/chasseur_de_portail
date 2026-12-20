// La fumée des cheminées et de la forge : des bouffées douces, en billboard.
// Chaque bouffée est un disque flou mangé par un bruit qui bouge, pour
// qu'aucune ne ressemble à un rond parfait. La couleur et la transparence
// viennent des particules (COLOR), qui s'effacent en montant.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D image_profondeur : hint_depth_texture, filter_nearest;
uniform float douceur_au_contact = 0.6;

varying float graine;

void vertex() {
	// Toujours face à la caméra (comme un billboard de particules de Godot),
	// en gardant la taille et l'angle de la particule.
	float angle = INSTANCE_CUSTOM.x;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(cos(angle), -sin(angle), 0.0, 0.0),
			vec4(sin(angle), cos(angle), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	graine = fract(float(INSTANCE_ID) * 0.1379);
}

void fragment() {
	vec2 centre = UV - 0.5;
	float rond = smoothstep(0.5, 0.05, length(centre));
	float n = texture(bruit, UV * 0.8 + vec2(graine * 7.3, TIME * 0.03 + graine)).r;
	float n2 = texture(bruit, UV * 1.7 - vec2(TIME * 0.02, graine * 3.1)).r;
	float densite = rond * smoothstep(0.25, 0.75, n * 0.65 + n2 * 0.45);
	// La fumée s'adoucit là où elle touche un toit ou un mur.
	float profondeur = texture(image_profondeur, SCREEN_UV).r;
	vec4 monde = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, profondeur, 1.0);
	monde.xyz /= monde.w;
	float contact = clamp((VERTEX.z - monde.z) / douceur_au_contact, 0.0, 1.0);
	ALBEDO = COLOR.rgb * (0.85 + 0.15 * n);
	ALPHA = densite * COLOR.a * contact;
}
