shader_type spatial;
// La glace du Fruit de Givre : on voit le décor à travers, tordu et teinté,
// avec des cassures blanches prises à l'intérieur (elles glissent quand on
// tourne autour : elles ont de la profondeur) et du givre mat au pied.
//
// Chaque cristal pousse tout seul : son pied est rangé dans CUSTOM0, son
// retard dans UV2.y (0 = le premier à sortir, 1 = le dernier).
render_mode depth_draw_always, cull_back, specular_schlick_ggx;

uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D dessin : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 teinte : source_color = vec3(0.36, 0.74, 0.86);
uniform vec3 blanc : source_color = vec3(0.86, 0.95, 1.0);
// La lumière que la glace garde en elle : on la lit même dans le noir.
uniform float lueur = 0.13;
uniform float refraction = 0.05;
// Tout près de la caméra, elle s'efface (en pointillés) : elle ne bouche pas l'écran.
uniform float camera_pres = 0.6;
uniform float camera_loin = 1.5;

instance uniform float pousse = 1.0;   // 0 : sous terre, 1 : tout est sorti.
instance uniform float eclat = 0.0;    // Un éclair blanc, quand elle prend ou casse.

varying flat float graine;
varying float hauteur;

float sortie(float x) {
	// Elle jaillit, dépasse un peu, puis se pose.
	float y = clamp(x, 0.0, 1.0) - 1.0;
	return 1.0 + 2.2 * y * y * y + 1.2 * y * y;
}

void vertex() {
	graine = COLOR.r;
	hauteur = UV2.x;
	float k = sortie((pousse * 1.4 - UV2.y) / 0.4);
	VERTEX = CUSTOM0.xyz + (VERTEX - CUSTOM0.xyz) * max(k, 0.0001);
}

void fragment() {
	float seuil = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(camera_pres, camera_loin, -VERTEX.z) < seuil) {
		discard;
	}
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 fuite = vec2(dot(VIEW, TANGENT), dot(VIEW, BINORMAL)) / max(face, 0.35);
	vec2 ici = UV * 0.55 + graine * 7.3;
	float pres = texture(dessin, ici - fuite * 0.05).g;
	float loin = texture(dessin, ici * 0.7 - fuite * 0.17 + 0.37).g;
	float nuage = texture(dessin, ici * 0.6 - fuite * 0.10).b;
	float fougere = texture(dessin, UV * 0.8 + graine).r;

	// Le givre mat : au pied, et par plaques.
	float mat = clamp(smoothstep(0.42, 0.0, hauteur + (nuage - 0.5) * 0.35) * 0.75
			+ fougere * smoothstep(0.45, 0.75, nuage) * 0.35, 0.0, 1.0);
	float dedans = clamp(pres * 0.75 + loin * 0.55 + smoothstep(0.55, 0.9, nuage) * 0.28, 0.0, 1.0);
	float opaque = clamp(mat * 0.8 + dedans * 0.7 + 0.12, 0.0, 1.0);

	vec2 devie = NORMAL.xy * refraction + (vec2(pres, loin) - 0.2) * 0.02;
	vec3 derriere = textureLod(ecran, clamp(SCREEN_UV + devie, 0.002, 0.998), 1.0 + mat * 3.0).rgb;
	float epaisseur = mix(1.9, 0.5, face);
	vec3 fond = derriere * exp(-(vec3(1.0) - teinte) * epaisseur);

	float bord = pow(1.0 - face, 3.0);
	ALBEDO = mix(teinte * 0.35, blanc, clamp(mat + dedans * 0.6, 0.0, 1.0)) * opaque;
	EMISSION = fond * (1.0 - opaque)
			+ teinte * lueur * (0.35 + 1.5 * dedans + 0.8 * hauteur) + blanc * lueur * (bord * 2.2 + dedans * dedans * 1.5)
			+ blanc * eclat * (0.35 + dedans + bord);
	ROUGHNESS = mix(0.07, 0.75, mat);
	SPECULAR = 0.65;
	METALLIC = 0.0;
}
