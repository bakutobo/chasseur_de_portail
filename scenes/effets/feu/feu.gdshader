shader_type spatial;
// Une langue de feu, dessinée sur un petit carré tourné vers la caméra (une
// particule). La forme n'est pas une tache ronde : du bruit qui monte la ronge
// et la déchire, comme un vrai feu. Plus c'est dense, plus c'est chaud : rouge
// sombre au bord, orange, puis jaune pâle au cœur.
// Le feu ajoute sa lumière, mais cache aussi un peu ce qui est derrière lui :
// beaucoup de flammes l'une sur l'autre restent orange, sans virer au blanc.
// Pas de brouillard dessus : celui du château les teintait en violet.
render_mode unshaded, blend_premul_alpha, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform sampler2D profondeur : hint_depth_texture, repeat_disable, filter_nearest;
uniform float force = 2.2;
uniform float epaisseur = 0.55;
uniform float vitesse = 0.9;
// Le feu s'efface en douceur là où il touche le sol ou un corps (en mètres).
uniform float fondu = 0.25;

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
	vec2 lecture = UV * 0.42 + vec2(graine * 7.3, graine * 3.1 + TIME * vitesse * 0.45);
	float gros = texture(bruit, lecture).r;
	float fin = texture(bruit, lecture * 2.3 + vec2(0.0, TIME * vitesse * 0.5)).r;
	float n = gros * 0.65 + fin * 0.35;
	// Large en bas, pointue en haut.
	float largeur = mix(1.0, 2.1, 1.0 - smoothstep(-1.0, 0.6, p.y));
	float rond = 1.0 - length(vec2(p.x * largeur, p.y));
	float densite = rond + (n - 0.5) * 1.5 - age * 0.75;
	float masque = smoothstep(0.02, 0.3, densite) * smoothstep(0.0, 0.18, rond);
	float chaleur = clamp(densite * 1.15 - age * 0.35, 0.0, 1.0);
	vec3 teinte = mix(vec3(0.42, 0.035, 0.004), vec3(1.0, 0.24, 0.025), smoothstep(0.0, 0.35, chaleur));
	teinte = mix(teinte, vec3(1.0, 0.62, 0.2), smoothstep(0.4, 0.95, chaleur));

	float z = texture(profondeur, SCREEN_UV).r;
	vec4 derriere = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float ecart = VERTEX.z - derriere.z / derriere.w;
	float doux = clamp(ecart / fondu, 0.0, 1.0);

	float presence = masque * doux * COLOR.a;
	ALBEDO = teinte * presence * force;
	ALPHA = presence * epaisseur;
}
