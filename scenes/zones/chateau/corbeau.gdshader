// corbeau : une silhouette noire qui plane, et bat des ailes de temps en temps.
// INSTANCE_CUSTOM.x : un décalage au hasard, pour que les corbeaux ne
// battent pas des ailes ensemble.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 couleur : source_color = vec3(0.012, 0.012, 0.018);
uniform float vitesse_battement = 8.5;
uniform float amplitude = 0.32;


void vertex() {
	float decalage = INSTANCE_CUSTOM.x * 6.2831853;
	// Il bat des ailes par moments, sinon il plane.
	float bat = smoothstep(0.35, 0.8, sin(TIME * 0.55 + decalage * 3.0));
	float aile = UV.x;
	VERTEX.y += sin(TIME * vitesse_battement + decalage) * aile * amplitude * bat;
	// Les ailes un peu relevées (le « V » des grands oiseaux qui planent).
	VERTEX.y += aile * aile * 0.12 * (1.0 - bat);
}


void fragment() {
	ALBEDO = couleur;
}
