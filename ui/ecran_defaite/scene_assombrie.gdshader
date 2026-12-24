shader_type canvas_item;
// La scène où le héros est tombé, vue à travers l'écran de défaite : presque
// sans couleurs, sombre, et noire en haut et en bas, là où l'on lit.

uniform sampler2D image_du_jeu : hint_screen_texture, repeat_disable, filter_linear;
// 0 = la scène normale, 1 = l'écran de défaite.
uniform float part : hint_range(0.0, 1.0) = 0.0;
uniform float couleurs : hint_range(0.0, 1.0) = 0.22;
uniform float lumiere : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	vec3 scene = texture(image_du_jeu, SCREEN_UV).rgb;
	float gris = dot(scene, vec3(0.3, 0.59, 0.11));
	vec3 eteinte = mix(vec3(gris), scene, couleurs) * lumiere;
	float haut = smoothstep(0.0, 0.42, UV.y);
	float bas = 1.0 - smoothstep(0.62, 0.86, UV.y);
	eteinte *= mix(0.12, 1.0, haut) * mix(0.03, 1.0, bas);
	COLOR = vec4(mix(scene, eteinte, part), 1.0);
}
