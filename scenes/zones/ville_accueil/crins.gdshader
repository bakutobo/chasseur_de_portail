// Les crins des chevaux (crinière, toupet, queue).
//
// Les crins sont des « cartes » : de fins rubans plats (voir `carte()` dans
// `animaux.py`), dessinés des deux côtés avec l'image à trous `crins.png`
// (des crins fins, gris clair, qui s'effilent vers le bas). Ce shader les
// teinte de la couleur des crins du cheval, un peu plus claire aux pointes
// (le soleil les décolore).
//
// De loin, Godot lit l'image en plus petit : les crins fins y deviennent à
// demi transparents et disparaîtraient sous le seuil. On renforce donc la
// transparence d'autant plus que l'image est lue petite.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D image_crins : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.05, 0.04, 0.035);
uniform vec3 couleur_pointes : source_color = vec3(0.09, 0.06, 0.04);
uniform float seuil : hint_range(0.0, 1.0) = 0.45;
uniform float taille_image = 1024.0;

void fragment() {
	vec4 crin = texture(image_crins, UV);
	vec2 pixels = UV * taille_image;
	float lod = 0.5 * log2(max(dot(dFdx(pixels), dFdx(pixels)), dot(dFdy(pixels), dFdy(pixels))));
	ALPHA = crin.a * (1.0 + max(lod, 0.0) * 0.3);
	ALPHA_SCISSOR_THRESHOLD = seuil;
	vec3 teinte = mix(couleur, couleur_pointes, smoothstep(0.2, 1.0, UV.y));
	ALBEDO = teinte * (0.55 + 0.65 * crin.r);
	ROUGHNESS = 0.5;
	SPECULAR = 0.35;
	BACKLIGHT = teinte * 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
